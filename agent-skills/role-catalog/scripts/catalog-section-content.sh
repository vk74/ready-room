#!/usr/bin/env bash
# version: 0.29.14
# List products, product lines, and services in one catalog section
# (GET /api/catalog/sections/:sectionId/content).
# File: catalog-section-content.sh
#
# Changes in v0.29.14:
# - Initial script. Query keys are language, search, page, itemsPerPage, sortBy, and sortDesc.
# - sectionId is a required UUID. The route is /api/catalog/sections/<uuid>/content.

set -euo pipefail

die() {
  printf '%s\n' "catalog-section-content: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: catalog-section-content.sh <section_uuid>
         [--language LANG] [--search TEXT] [--page N]
         [--items-per-page N] [--sort-by name|product_code|price] [--sort-desc]
       catalog-section-content.sh --help

GET /api/catalog/sections/:sectionId/content
Success: 200 CAT-SUC-002

section_uuid is required. The URL is /api/catalog/sections/<uuid>/content.
Query: language, search, page (default 1), itemsPerPage (1..100, default 25),
sortBy (name, product_code, or price; default name), sortDesc=true with --sort-desc.
Search matches product code, name, and short description only.
Unset location_id is HTTP 428 CAT-ERR-002.
A section the caller cannot read is still CAT-SUC-002 with empty arrays.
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

is_nil_uuid() {
  local lower
  lower="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  [[ "$lower" == "00000000-0000-0000-0000-000000000000" ]]
}

require_uuid() {
  local value
  value="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  is_uuid "$value" || die "not a UUID: $1"
  is_nil_uuid "$value" && die "not a UUID: $1"
  printf '%s' "$value"
}

is_pos_int() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]]
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

SECTION_ID=""
LANG_VALUE=""
SEARCH=""
PAGE=""
PER_PAGE=""
SORT_BY=""
SORT_DESC="0"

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
    --search)
      shift
      [[ $# -gt 0 ]] || die "missing value after --search"
      [[ -z "$SEARCH" ]] || die "--search was given twice"
      SEARCH="$(trim "$1")"
      [[ -n "$SEARCH" ]] || die "--search is empty"
      ;;
    --page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --page"
      [[ -z "$PAGE" ]] || die "--page was given twice"
      PAGE="$(trim "$1")"
      is_pos_int "$PAGE" || die "--page must be an integer >= 1"
      ;;
    --items-per-page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --items-per-page"
      [[ -z "$PER_PAGE" ]] || die "--items-per-page was given twice"
      PER_PAGE="$(trim "$1")"
      is_pos_int "$PER_PAGE" || die "--items-per-page must be an integer 1..100"
      [[ "$PER_PAGE" -le 100 ]] || die "--items-per-page must be an integer 1..100"
      ;;
    --sort-by)
      shift
      [[ $# -gt 0 ]] || die "missing value after --sort-by"
      [[ -z "$SORT_BY" ]] || die "--sort-by was given twice"
      SORT_BY="$(trim "$1")"
      case "$SORT_BY" in
        name|product_code|price) ;;
        *) die "--sort-by must be name, product_code, or price" ;;
      esac
      ;;
    --sort-desc)
      [[ "$SORT_DESC" == "0" ]] || die "--sort-desc was given twice"
      SORT_DESC="1"
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      [[ -z "$SECTION_ID" ]] || die "unexpected argument: $1"
      SECTION_ID="$(require_uuid "$(trim "$1")")"
      ;;
  esac
  shift
done

[[ -n "$SECTION_ID" ]] || { usage >&2; exit 1; }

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
[[ -n "$SEARCH" ]] && append_query search "$SEARCH"
[[ -n "$PAGE" ]] && append_query page "$PAGE"
[[ -n "$PER_PAGE" ]] && append_query itemsPerPage "$PER_PAGE"
[[ -n "$SORT_BY" ]] && append_query sortBy "$SORT_BY"
[[ "$SORT_DESC" == "1" ]] && append_query sortDesc true

ENC_ID="$(printf '%s' "$SECTION_ID" | jq -sRr @uri)"
bash "$AUTH_REQUEST_SCRIPT" GET "/api/catalog/sections/${ENC_ID}/content${QUERY}"
