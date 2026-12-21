#!/usr/bin/env bash
# version: 0.29.18
# Delete price-list items by code (POST /api/reference/pricing/pricelists/:priceListId/deleteItems).
# File: reference-pricelist-items-delete.sh
#
# Changes in v0.29.18:
# - Initial script: camelCase itemCodes. Requires --confirm.

set -euo pipefail

die() {
  echo "reference-pricelist-items-delete: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-pricelist-items-delete.sh --price-list-id <int> --item-code <code> [--item-code <code>]... --confirm

POST /api/reference/pricing/pricelists/:priceListId/deleteItems
Body (camelCase): {"itemCodes":["SKU-1","SKU-2"]}
Success: 200 ADM_PRC-SUC-006
data.totalDeleted, data.totalErrors, data.deletedItems, data.errorItems

--confirm is required.
EOF
}

PRICE_LIST_ID=""
ITEM_CODES=()
CONFIRM=0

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
    --item-code)
      shift
      [[ $# -gt 0 ]] || die "missing value after --item-code"
      ITEM_CODES+=("$(printf '%s' "$1" | xargs)")
      ;;
    --confirm)
      CONFIRM=1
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
[[ ${#ITEM_CODES[@]} -gt 0 ]] || die "at least one --item-code is required"
[[ "$CONFIRM" -eq 1 ]] || die "refusing to delete items without --confirm. Re-run with --confirm"

for code in "${ITEM_CODES[@]+"${ITEM_CODES[@]}"}"; do
  [[ -n "$code" ]] || die "empty --item-code"
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

CODES_JSON="$(printf '%s\n' "${ITEM_CODES[@]+"${ITEM_CODES[@]}"}" | jq -R . | jq -cs .)"
PAYLOAD="$(jq -cn --argjson codes "$CODES_JSON" '{itemCodes: $codes}')"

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

echo "reference-pricelist-items-delete: warning: deleting ${#ITEM_CODES[@]} item code(s) from price list ${PRICE_LIST_ID}" >&2

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/reference/pricing/pricelists/${PRICE_LIST_ID}/deleteItems" \
  -H "Content-Type: application/json" \
  --data-binary @-
