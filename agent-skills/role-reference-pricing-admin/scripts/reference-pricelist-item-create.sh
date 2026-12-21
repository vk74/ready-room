#!/usr/bin/env bash
# version: 0.29.18
# Create one price-list item (POST /api/reference/pricing/pricelists/:priceListId/createItem).
# File: reference-pricelist-item-create.sh
#
# Changes in v0.29.18:
# - Initial script: snake_case item create body from flags or a JSON payload.

set -euo pipefail

die() {
  echo "reference-pricelist-item-create: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-pricelist-item-create.sh --price-list-id <int> --item-type TYPE --item-code CODE --item-name NAME --list-price N [--wholesale-price N]
       reference-pricelist-item-create.sh --price-list-id <int> --payload-file <path>
       reference-pricelist-item-create.sh --price-list-id <int> --payload-json <json>

POST /api/reference/pricing/pricelists/:priceListId/createItem
Body (snake_case): item_type, item_code, item_name, list_price, wholesale_price
Success: 200 ADM_PRC-SUC-004
EOF
}

PRICE_LIST_ID=""
ITEM_TYPE=""
ITEM_CODE=""
ITEM_NAME=""
LIST_PRICE=""
WHOLESALE_PRICE=""
WHOLESALE_SET=0
PAYLOAD_FILE=""
PAYLOAD_JSON=""
SEEN_PAYLOAD_FILE=0
SEEN_PAYLOAD_JSON=0
FLAG_MODE=0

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
    --item-type)
      shift
      [[ $# -gt 0 ]] || die "missing value after --item-type"
      ITEM_TYPE="$(printf '%s' "$1" | xargs)"
      FLAG_MODE=1
      ;;
    --item-code)
      shift
      [[ $# -gt 0 ]] || die "missing value after --item-code"
      ITEM_CODE="$(printf '%s' "$1" | xargs)"
      FLAG_MODE=1
      ;;
    --item-name)
      shift
      [[ $# -gt 0 ]] || die "missing value after --item-name"
      ITEM_NAME="$(printf '%s' "$1" | xargs)"
      FLAG_MODE=1
      ;;
    --list-price)
      shift
      [[ $# -gt 0 ]] || die "missing value after --list-price"
      LIST_PRICE="$(printf '%s' "$1" | xargs)"
      FLAG_MODE=1
      ;;
    --wholesale-price)
      shift
      [[ $# -gt 0 ]] || die "missing value after --wholesale-price"
      WHOLESALE_PRICE="$(printf '%s' "$1" | xargs)"
      WHOLESALE_SET=1
      FLAG_MODE=1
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

PAYLOAD_MODE=0
[[ "$SEEN_PAYLOAD_FILE" -eq 1 || "$SEEN_PAYLOAD_JSON" -eq 1 ]] && PAYLOAD_MODE=1
[[ "$FLAG_MODE" -eq 1 && "$PAYLOAD_MODE" -eq 1 ]] && die "item flags cannot be combined with --payload-file or --payload-json"
[[ "$SEEN_PAYLOAD_FILE" -eq 1 && "$SEEN_PAYLOAD_JSON" -eq 1 ]] && die "pass only one of --payload-file or --payload-json"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

PAYLOAD=""
if [[ "$SEEN_PAYLOAD_FILE" -eq 1 ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"
  PAYLOAD="$(cat "$PAYLOAD_FILE")"
elif [[ "$SEEN_PAYLOAD_JSON" -eq 1 ]]; then
  PAYLOAD="$PAYLOAD_JSON"
elif [[ "$FLAG_MODE" -eq 1 ]]; then
  [[ -n "$ITEM_TYPE" ]] || die "--item-type is required"
  [[ -n "$ITEM_CODE" ]] || die "--item-code is required"
  [[ -n "$ITEM_NAME" ]] || die "--item-name is required"
  [[ -n "$LIST_PRICE" ]] || die "--list-price is required"
  printf '%s' "$LIST_PRICE" | jq -e 'tonumber | . >= 0' >/dev/null 2>&1 \
    || die "--list-price must be a number >= 0"
  if [[ "$WHOLESALE_SET" -eq 1 ]]; then
    printf '%s' "$WHOLESALE_PRICE" | jq -e 'tonumber | . >= 0' >/dev/null 2>&1 \
      || die "--wholesale-price must be a number >= 0"
  fi
  PAYLOAD="$(jq -cn \
    --arg item_type "$ITEM_TYPE" \
    --arg item_code "$ITEM_CODE" \
    --arg item_name "$ITEM_NAME" \
    --argjson list_price "$LIST_PRICE" \
    --arg wholesale "$WHOLESALE_PRICE" \
    --argjson wholesale_set "$WHOLESALE_SET" \
    '{item_type: $item_type, item_code: $item_code, item_name: $item_name, list_price: $list_price}
     + (if $wholesale_set == 1 then {wholesale_price: ($wholesale | tonumber)} else {} end)')"
else
  usage >&2
  die "provide item flags, or --payload-file / --payload-json"
fi

printf '%s' "$PAYLOAD" | jq -e 'type == "object"' >/dev/null \
  || die "payload must be a JSON object"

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

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/reference/pricing/pricelists/${PRICE_LIST_ID}/createItem" \
  -H "Content-Type: application/json" \
  --data-binary @-
