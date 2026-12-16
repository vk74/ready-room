#!/usr/bin/env bash
# version: 0.29.14
# Read one catalog product (GET /api/catalog/products/:productId).
# File: catalog-product-get.sh
#
# Changes in v0.29.14:
# - Initial script. productId is a UUID. Optional --language maps to the language query.
# - Success code is CAT-SUC-003. Unset location_id is HTTP 428 CAT-ERR-002.

set -euo pipefail

die() {
  printf '%s\n' "catalog-product-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: catalog-product-get.sh <product_uuid> [--language LANG]
       catalog-product-get.sh --help

GET /api/catalog/products/:productId
Success: 200 CAT-SUC-003

product_uuid is the product id from section content or a product line.
Unset location_id is HTTP 428 CAT-ERR-002.
A product outside the caller's region or a readable section is HTTP 404 CAT-ERR-001.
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

PRODUCT_ID=""
LANG_VALUE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help must be the only argument"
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
      [[ -z "$PRODUCT_ID" ]] || die "unexpected argument: $1"
      PRODUCT_ID="$(require_uuid "$(trim "$1")")"
      ;;
  esac
  shift
done

[[ -n "$PRODUCT_ID" ]] || { usage >&2; exit 1; }

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

ENC_ID="$(printf '%s' "$PRODUCT_ID" | jq -sRr @uri)"
PATH_PART="/api/catalog/products/${ENC_ID}"
if [[ -n "$LANG_VALUE" ]]; then
  ENC_LANG="$(printf '%s' "$LANG_VALUE" | jq -sRr @uri)"
  PATH_PART="${PATH_PART}?language=${ENC_LANG}"
fi
bash "$AUTH_REQUEST_SCRIPT" GET "$PATH_PART"
