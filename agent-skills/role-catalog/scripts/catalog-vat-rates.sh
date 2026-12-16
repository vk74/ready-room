#!/usr/bin/env bash
# version: 0.29.14
# Resolve regional VAT rates for product ids (POST /api/catalog/vat-rates).
# File: catalog-vat-rates.sh
#
# Changes in v0.29.14:
# - Initial script. Body is {"productIds":[...]}. Success code is CAT-SUC-006.
# - Every requested id is returned. A missing rate is JSON null. Unset location_id is HTTP 428 CAT-ERR-002.

set -euo pipefail

die() {
  printf '%s\n' "catalog-vat-rates: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: catalog-vat-rates.sh <product_uuid> [product_uuid...]
       catalog-vat-rates.sh --file <json>
       catalog-vat-rates.sh --help

POST /api/catalog/vat-rates
Content-Type: application/json
Body: {"productIds":["<uuid>"]}
Success: 200 CAT-SUC-006

--file is a JSON array of product UUIDs, or {"productIds":[...]}.
At least one id. data.vat_rates maps each id to an integer or null.
Unset location_id is HTTP 428 CAT-ERR-002.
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

require_uuid() {
  local value
  value="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  is_uuid "$value" || die "not a UUID: $1"
  [[ "$value" == "00000000-0000-0000-0000-000000000000" ]] && die "not a UUID: $1"
  printf '%s' "$value"
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

FILE=""
IDS=()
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
      IDS+=("$(require_uuid "$(trim "$1")")")
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ -n "$FILE" ]]; then
  [[ ${#IDS[@]} -eq 0 ]] || die "--file does not take product ids on the command line"
  [[ -f "$FILE" && -r "$FILE" ]] || die "file not found: $FILE"
  BODY="$(jq -ce '
    def uuid: test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
    def ids:
      if type == "array" and length > 0 and all(.[]; type == "string" and uuid and (ascii_downcase != "00000000-0000-0000-0000-000000000000"))
      then map(ascii_downcase)
      else empty end;
    if type == "array" then {productIds: ids}
    elif type == "object" and has("productIds") then {productIds: (.productIds | ids)}
    else empty end
  ' "$FILE")" || die "file must be a JSON array of product UUIDs or {\"productIds\":[...]}"
else
  [[ ${#IDS[@]} -gt 0 ]] || { usage >&2; exit 1; }
  BODY="$(printf '%s\n' "${IDS[@]}" | jq -R . | jq -sc '{productIds: .}')"
fi

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/catalog/vat-rates \
  -H "Content-Type: application/json" \
  --data-stdin
