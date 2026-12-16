#!/usr/bin/env bash
# version: 0.29.14
# Look up catalog items by item code (POST /api/catalog/items/by-codes).
# File: catalog-items-by-codes.sh
#
# Changes in v0.29.14:
# - Initial script. Body is {"itemCodes":[...]}. Optional --language maps to the language query.
# - Success code is CAT-SUC-007. Unmatched codes are omitted. Unset location_id is HTTP 428 CAT-ERR-002.

set -euo pipefail

die() {
  printf '%s\n' "catalog-items-by-codes: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: catalog-items-by-codes.sh <item_code> [item_code...] [--language LANG]
       catalog-items-by-codes.sh --file <json> [--language LANG]
       catalog-items-by-codes.sh --help

POST /api/catalog/items/by-codes
Content-Type: application/json
Body: {"itemCodes":["SKU-1"]}
Success: 200 CAT-SUC-007

--file is a JSON array of codes, or {"itemCodes":[...]}. At least one code.
--language maps to the language query. Codes that are not active in the
caller's region and a readable section are omitted. item_type is "product".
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

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

FILE=""
LANG_VALUE=""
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
    --language)
      shift
      [[ $# -gt 0 ]] || die "missing value after --language"
      [[ -z "$LANG_VALUE" ]] || die "--language was given twice"
      LANG_VALUE="$(trim "$1")"
      [[ -n "$LANG_VALUE" ]] || die "--language is empty"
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
PATH_PART="/api/catalog/items/by-codes"
if [[ -n "$LANG_VALUE" ]]; then
  ENC_LANG="$(printf '%s' "$LANG_VALUE" | jq -sRr @uri)"
  PATH_PART="${PATH_PART}?language=${ENC_LANG}"
fi
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "$PATH_PART" \
  -H "Content-Type: application/json" \
  --data-stdin
