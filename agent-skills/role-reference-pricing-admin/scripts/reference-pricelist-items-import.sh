#!/usr/bin/env bash
# version: 0.29.18
# Bulk-import price-list items in sequential batches
# (POST /api/reference/pricing/pricelists/:priceListId/importItems).
# File: reference-pricelist-items-import.sh
#
# Changes in v0.29.18:
# - Initial script: camelCase items + overwriteExisting. Default batch size 300.
#   ADM_PRC-ERR-011 is treated as a fully skipped batch. Stops on other errors.

set -euo pipefail

die() {
  echo "reference-pricelist-items-import: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-pricelist-items-import.sh --price-list-id <int> --items-file <path> [--overwrite] [--batch-size 300]
       reference-pricelist-items-import.sh --price-list-id <int> --payload-file <path> [--overwrite] [--batch-size 300]
       reference-pricelist-items-import.sh --price-list-id <int> [--overwrite] [--batch-size 300]   # JSON on stdin

POST /api/reference/pricing/pricelists/:priceListId/importItems
Body (camelCase): {"items":[{"itemCode":"...","itemName":"...","listPrice":0,"itemType":"..."}],"overwriteExisting":false}
Success: 200 ADM_PRC-SUC-010 with imported_count and skipped_count
All-skipped batch: 422 ADM_PRC-ERR-011 (counted as skipped; import continues)

--items-file is a JSON array of item objects.
--payload-file or stdin is either that array or {"items":[...],"overwriteExisting":bool}.
Default --batch-size is 300.
Prints one aggregated JSON summary: batches, imported, updated, skipped, errors.
The API folds overwrite updates into imported_count, so updated stays 0.
EOF
}

PRICE_LIST_ID=""
ITEMS_FILE=""
PAYLOAD_FILE=""
OVERWRITE=0
OVERWRITE_SET=0
BATCH_SIZE=300
SEEN_ITEMS_FILE=0
SEEN_PAYLOAD_FILE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --price-list-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --price-list-id"
      PRICE_LIST_ID="$(printf '%s' "$1" | xargs)"
      ;;
    --items-file)
      shift
      [[ $# -gt 0 ]] || die "missing value after --items-file"
      ITEMS_FILE="$(printf '%s' "$1" | xargs)"
      SEEN_ITEMS_FILE=1
      ;;
    --payload-file)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload-file"
      PAYLOAD_FILE="$(printf '%s' "$1" | xargs)"
      SEEN_PAYLOAD_FILE=1
      ;;
    --overwrite)
      OVERWRITE=1
      OVERWRITE_SET=1
      ;;
    --batch-size)
      shift
      [[ $# -gt 0 ]] || die "missing value after --batch-size"
      BATCH_SIZE="$(printf '%s' "$1" | xargs)"
      ;;
    *)
      usage >&2
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$PRICE_LIST_ID" ]] || {
  usage >&2
  die "--price-list-id is required"
}
[[ "$PRICE_LIST_ID" =~ ^[0-9]+$ ]] || die "--price-list-id must be an integer >= 1"
[[ "$PRICE_LIST_ID" -ge 1 ]] || die "--price-list-id must be an integer >= 1"
[[ "$SEEN_ITEMS_FILE" -eq 1 && "$SEEN_PAYLOAD_FILE" -eq 1 ]] && die "pass only one of --items-file or --payload-file"
[[ "$BATCH_SIZE" =~ ^[0-9]+$ ]] || die "--batch-size must be a positive integer"
[[ "$BATCH_SIZE" -ge 1 ]] || die "--batch-size must be a positive integer"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

RAW=""
if [[ "$SEEN_ITEMS_FILE" -eq 1 ]]; then
  [[ -f "$ITEMS_FILE" ]] || die "items file not found: ${ITEMS_FILE}"
  RAW="$(cat "$ITEMS_FILE")"
elif [[ "$SEEN_PAYLOAD_FILE" -eq 1 ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"
  RAW="$(cat "$PAYLOAD_FILE")"
elif [[ ! -t 0 ]]; then
  RAW="$(cat)"
else
  usage >&2
  die "provide --items-file, --payload-file, or stdin"
fi

ITEMS_JSON=""
if printf '%s' "$RAW" | jq -e 'type == "array"' >/dev/null 2>&1; then
  ITEMS_JSON="$(printf '%s' "$RAW" | jq -c '.')"
elif printf '%s' "$RAW" | jq -e 'type == "object" and (.items | type == "array")' >/dev/null 2>&1; then
  ITEMS_JSON="$(printf '%s' "$RAW" | jq -c '.items')"
  if [[ "$OVERWRITE_SET" -eq 0 ]]; then
    PAYLOAD_OVERWRITE="$(printf '%s' "$RAW" | jq -r 'if .overwriteExisting == true then "true" else "false" end')"
    if [[ "$PAYLOAD_OVERWRITE" == "true" ]]; then
      OVERWRITE=1
    fi
  fi
else
  die "input must be a JSON array of items or an object with an items array"
fi

ITEM_COUNT="$(printf '%s' "$ITEMS_JSON" | jq 'length')"
[[ "$ITEM_COUNT" -ge 1 ]] || die "items array must contain at least one item"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Resolve the shared auth wrapper: env override, vendored copy, monorepo path.
AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
  for candidate in "${SCRIPT_DIR}/_lib/role-request.sh" "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"; do
    if [[ -f "$candidate" ]]; then
      AUTH_REQUEST_SCRIPT="$candidate"
      break
    fi
  done
fi
[[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"

OVERWRITE_JSON=false
[[ "$OVERWRITE" -eq 1 ]] && OVERWRITE_JSON=true

BATCHES=0
IMPORTED=0
UPDATED=0
SKIPPED=0
ERRORS_JSON='[]'
OFFSET=0
FAILED=0

while [[ "$OFFSET" -lt "$ITEM_COUNT" ]]; do
  CHUNK="$(printf '%s' "$ITEMS_JSON" | jq -c --argjson off "$OFFSET" --argjson n "$BATCH_SIZE" '.[$off:$off+$n]')"
  CHUNK_LEN="$(printf '%s' "$CHUNK" | jq 'length')"
  BODY="$(jq -cn --argjson items "$CHUNK" --argjson overwrite "$OVERWRITE_JSON" \
    '{items: $items, overwriteExisting: $overwrite}')"
  BATCHES=$((BATCHES + 1))

  set +e
  RESP="$(printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/reference/pricing/pricelists/${PRICE_LIST_ID}/importItems" \
    -H "Content-Type: application/json" \
    --data-binary @-)"
  RC=$?
  set -e

  CODE="$(printf '%s' "$RESP" | jq -r '.code // empty' 2>/dev/null || true)"
  SUCCESS="$(printf '%s' "$RESP" | jq -r '.success // empty' 2>/dev/null || true)"

  if [[ "$RC" -eq 0 && "$SUCCESS" == "true" ]]; then
    BATCH_IMPORTED="$(printf '%s' "$RESP" | jq '.data.imported_count // 0')"
    BATCH_SKIPPED="$(printf '%s' "$RESP" | jq '.data.skipped_count // 0')"
    IMPORTED=$((IMPORTED + BATCH_IMPORTED))
    SKIPPED=$((SKIPPED + BATCH_SKIPPED))
  elif [[ "$CODE" == "ADM_PRC-ERR-011" ]]; then
    SKIPPED=$((SKIPPED + CHUNK_LEN))
    echo "reference-pricelist-items-import: batch ${BATCHES} imported nothing (ADM_PRC-ERR-011); counted ${CHUNK_LEN} skipped" >&2
  else
    FAILED=1
    ERR_ENTRY="$(jq -cn --argjson batch "$BATCHES" --arg code "${CODE:-transport}" --arg body "$RESP" \
      '{batch: $batch, code: $code, body: $body}')"
    ERRORS_JSON="$(jq -cn --argjson cur "$ERRORS_JSON" --argjson add "$ERR_ENTRY" '$cur + [$add]')"
    echo "reference-pricelist-items-import: stopping after batch ${BATCHES} (${CODE:-transport error})" >&2
    break
  fi

  OFFSET=$((OFFSET + BATCH_SIZE))
done

SUMMARY="$(jq -cn \
  --argjson batches "$BATCHES" \
  --argjson imported "$IMPORTED" \
  --argjson updated "$UPDATED" \
  --argjson skipped "$SKIPPED" \
  --argjson errors "$ERRORS_JSON" \
  --argjson overwrite "$OVERWRITE_JSON" \
  --argjson failed "$FAILED" \
  '{success: ($failed == 0), batches: $batches, imported: $imported, updated: $updated, skipped: $skipped, errors: $errors, overwriteExisting: $overwrite}')"

printf '%s\n' "$SUMMARY"
[[ "$FAILED" -eq 0 ]]
