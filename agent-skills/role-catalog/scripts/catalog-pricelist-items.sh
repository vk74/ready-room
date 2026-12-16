#!/usr/bin/env bash
# version: 0.29.14
# Resolve regional prices for product item codes (POST /api/catalog/pricelist/items).
# File: catalog-pricelist-items.sh
#
# Changes in v0.29.14:
# - Initial script. Body is {"itemCodes":[...]}. Success code is CAT-SUC-004.
# - Unset location_id is HTTP 428 CAT-ERR-002. No active price list is HTTP 404 CAT-ERR-001.

set -euo pipefail

die() {
  printf '%s\n' "catalog-pricelist-items: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: catalog-pricelist-items.sh <item_code> [item_code...]
       catalog-pricelist-items.sh --file <json>
       catalog-pricelist-items.sh --help

POST /api/catalog/pricelist/items
Content-Type: application/json
Body: {"itemCodes":["SKU-1"]}
Success: 200 CAT-SUC-004

--file is a JSON array of codes, or {"itemCodes":[...]}. At least one code.
Unknown codes are omitted. Unset location_id is HTTP 428 CAT-ERR-002.
A region with no active price list is HTTP 404 CAT-ERR-001.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in \
      "${SCRIPT_DIR}/role-request.sh" \
      "${SCRIPT_DIR}/_lib/role-request.sh" \
      "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"
    do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

FILE=""
CODES=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help must be the only argument"
      ;;
    --file)
      shift
      [[ $# -gt 0 ]] || die "missing value after --file"
      [[ -z "$FILE" ]] || die "--file was given twice"
      FILE="$(trim "$1")"
      [[ -n "$FILE" ]] || die "--file is empty"
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      code="$(trim "$1")"
      [[ -n "$code" ]] || die "item code is empty"
      CODES+=("$code")
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ -n "$FILE" ]]; then
  [[ ${#CODES[@]} -eq 0 ]] || die "--file does not take item codes on the command line"
  [[ -f "$FILE" && -r "$FILE" ]] || die "file not found: $FILE"
  BODY="$(jq -ce '
    def strings:
      if type == "array" and length > 0 and all(.[]; type == "string" and (gsub("^\\s+|\\s+$"; "") | length) > 0)
      then map(gsub("^\\s+|\\s+$"; ""))
      else empty end;
    if type == "array" then {itemCodes: strings}
    elif type == "object" and has("itemCodes") then {itemCodes: (.itemCodes | strings)}
    else empty end
  ' "$FILE")" || die "file must be a JSON array of codes or {\"itemCodes\":[...]}"
else
  [[ ${#CODES[@]} -gt 0 ]] || { usage >&2; exit 1; }
  BODY="$(printf '%s\n' "${CODES[@]}" | jq -R . | jq -sc '{itemCodes: .}')"
fi

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/catalog/pricelist/items \
  -H "Content-Type: application/json" \
  --data-stdin
