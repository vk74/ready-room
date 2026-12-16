#!/usr/bin/env bash
# version: 0.29.14
# Read one catalog product line and its member cards
# (GET /api/catalog/product-lines/:lineId).
# File: catalog-product-line-get.sh
#
# Changes in v0.29.14:
# - Initial script. lineId is a UUID. Optional --section-id maps to sectionId.
# - Success code is CAT-SUC-008. Unset location_id is HTTP 428 CAT-ERR-002.

set -euo pipefail

die() {
  printf '%s\n' "catalog-product-line-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: catalog-product-line-get.sh <line_uuid> [--section-id UUID] [--language LANG]
       catalog-product-line-get.sh --help

GET /api/catalog/product-lines/:lineId
Success: 200 CAT-SUC-008

--section-id maps to the sectionId query. With it, the line must be placed in
that readable section. Without it, the line must sit in some readable active section.
Unset location_id is HTTP 428 CAT-ERR-002. A miss is HTTP 404 CAT-ERR-001.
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

LINE_ID=""
SECTION_ID=""
LANG_VALUE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help must be the only argument"
      ;;
    --section-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --section-id"
      [[ -z "$SECTION_ID" ]] || die "--section-id was given twice"
      SECTION_ID="$(require_uuid "$(trim "$1")")"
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
      [[ -z "$LINE_ID" ]] || die "unexpected argument: $1"
      LINE_ID="$(require_uuid "$(trim "$1")")"
      ;;
  esac
  shift
done

[[ -n "$LINE_ID" ]] || { usage >&2; exit 1; }

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

QUERY=""
append_query() {
  local key="$1"
  local value="$2"
  local enc
  enc="$(printf '%s' "$value" | jq -sRr @uri)"
  if [[ -z "$QUERY" ]]; then
    QUERY="?${key}=${enc}"
  else
    QUERY="${QUERY}&${key}=${enc}"
  fi
}
[[ -n "$LANG_VALUE" ]] && append_query language "$LANG_VALUE"
[[ -n "$SECTION_ID" ]] && append_query sectionId "$SECTION_ID"

ENC_ID="$(printf '%s' "$LINE_ID" | jq -sRr @uri)"
bash "$AUTH_REQUEST_SCRIPT" GET "/api/catalog/product-lines/${ENC_ID}${QUERY}"
