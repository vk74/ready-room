#!/usr/bin/env bash
# version: 0.29.18
# Batch-update price-list items (POST /api/reference/pricing/pricelists/:priceListId/updateItems).
# File: reference-pricelist-items-update.sh
#
# Changes in v0.29.18:
# - Initial script: camelCase updates payload from --payload-file, --payload-json, or stdin.

set -euo pipefail

die() {
  echo "reference-pricelist-items-update: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-pricelist-items-update.sh --price-list-id <int> --payload-file <path>
       reference-pricelist-items-update.sh --price-list-id <int> --payload-json <json>
       reference-pricelist-items-update.sh --price-list-id <int>   # JSON body on stdin

POST /api/reference/pricing/pricelists/:priceListId/updateItems
Body (camelCase): {"updates":[{"itemCode":"SKU-1","changes":{"itemName":"...","listPrice":10}}]}
changes fields: itemType, itemCode, itemName, listPrice, wholesalePrice
Success: 200 ADM_PRC-SUC-005
EOF
}

PRICE_LIST_ID=""
PAYLOAD_FILE=""
PAYLOAD_JSON=""
SEEN_PAYLOAD_FILE=0
SEEN_PAYLOAD_JSON=0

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
    --payload-file)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload-file"
      PAYLOAD_FILE="$(printf '%s' "$1" | xargs)"
      SEEN_PAYLOAD_FILE=1
      ;;
    --payload-json)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload-json"
      PAYLOAD_JSON="$1"
      SEEN_PAYLOAD_JSON=1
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
[[ "$SEEN_PAYLOAD_FILE" -eq 1 && "$SEEN_PAYLOAD_JSON" -eq 1 ]] && die "pass only one of --payload-file or --payload-json"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

PAYLOAD=""
if [[ "$SEEN_PAYLOAD_FILE" -eq 1 ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"
  PAYLOAD="$(cat "$PAYLOAD_FILE")"
elif [[ "$SEEN_PAYLOAD_JSON" -eq 1 ]]; then
  PAYLOAD="$PAYLOAD_JSON"
elif [[ ! -t 0 ]]; then
  PAYLOAD="$(cat)"
else
  usage >&2
  die "provide --payload-file, --payload-json, or stdin"
fi

printf '%s' "$PAYLOAD" | jq -e 'type == "object" and (.updates | type == "array") and (.updates | length >= 1)' >/dev/null \
  || die "payload must be a JSON object with a non-empty updates array"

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

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/reference/pricing/pricelists/${PRICE_LIST_ID}/updateItems" \
  -H "Content-Type: application/json" \
  --data-binary @-
