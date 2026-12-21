#!/usr/bin/env bash
# version: 0.29.18
# List reference dictionaries visible to the caller.
# File: reference-dictionaries-list.sh
#
# Changes in v0.29.18:
# - Initial script: GET /api/reference/dictionaries (REF_DCT-SUC-001).
# - Query names are camelCase. statusFilter uses disabled, not inactive.
#   sortModeFilter uses alphabetical, not alpha.

set -euo pipefail

die() {
  printf '%s\n' "reference-dictionaries-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionaries-list.sh [--page N] [--items-per-page N]
       [--search TEXT] [--status all|active|disabled]
       [--structure-type all|flat|tree] [--source-type all|static|entity]
       [--sort-mode all|alphabetical|manual]
       [--sort-by code|name|is_active|created_at|updated_at|structure_type|source_type|selection_mode|sort_mode|is_system|items_count|usage_count|owner]
       [--sort-desc] [--name-lang LANG] [--name-fallback-lang LANG]

GET /api/reference/dictionaries
Success: 200 REF_DCT-SUC-001
Permission: reference:dictionaries:read (:all lists every dictionary; :own lists owned rows only).

Query names sent to the server:
  page, itemsPerPage, searchQuery, statusFilter, structureTypeFilter,
  sourceTypeFilter, sortModeFilter, sortBy, sortDesc, nameLang, nameFallbackLang

--status disabled maps to is_active false. The server does not accept inactive.
--sort-mode alphabetical is the stored value. The server does not accept alpha.
searchQuery is applied only when it has at least 2 characters.
itemsPerPage defaults to 25 and is capped at 100 by the server.
--sort-by name requires --name-lang and --name-fallback-lang matching ^[a-z]{2,32}$.
EOF
}

resolve_auth() {
  local script_dir candidate
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${script_dir}/_lib/role-request.sh" "${script_dir}/../../role-basic/scripts/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

require_positive_int() {
  local label="$1"
  local value="$2"
  [[ "$value" =~ ^[1-9][0-9]*$ ]] || die "${label} must be a positive integer"
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

PAGE=""
ITEMS_PER_PAGE=""
SEARCH=""
STATUS=""
STRUCTURE_TYPE=""
SOURCE_TYPE=""
SORT_MODE=""
SORT_BY=""
SORT_DESC=""
NAME_LANG=""
NAME_FALLBACK_LANG=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --page"
      PAGE="$(trim_text "$1")"
      require_positive_int "--page" "$PAGE"
      ;;
    --items-per-page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --items-per-page"
      ITEMS_PER_PAGE="$(trim_text "$1")"
      require_positive_int "--items-per-page" "$ITEMS_PER_PAGE"
      ;;
    --search)
      shift
      [[ $# -gt 0 ]] || die "missing value after --search"
      SEARCH="$(trim_text "$1")"
      ;;
    --status)
      shift
      [[ $# -gt 0 ]] || die "missing value after --status"
      STATUS="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      case "$STATUS" in
        all|active|disabled) ;;
        inactive) die "--status inactive is not accepted; use disabled" ;;
        *) die "--status must be all, active, or disabled" ;;
      esac
      ;;
    --structure-type)
      shift
      [[ $# -gt 0 ]] || die "missing value after --structure-type"
      STRUCTURE_TYPE="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      case "$STRUCTURE_TYPE" in
        all|flat|tree) ;;
        *) die "--structure-type must be all, flat, or tree" ;;
      esac
      ;;
    --source-type)
      shift
      [[ $# -gt 0 ]] || die "missing value after --source-type"
      SOURCE_TYPE="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      case "$SOURCE_TYPE" in
        all|static|entity) ;;
        *) die "--source-type must be all, static, or entity" ;;
      esac
      ;;
    --sort-mode)
      shift
      [[ $# -gt 0 ]] || die "missing value after --sort-mode"
      SORT_MODE="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      case "$SORT_MODE" in
        all|alphabetical|manual) ;;
        alpha) die "--sort-mode alpha is not accepted; use alphabetical" ;;
        *) die "--sort-mode must be all, alphabetical, or manual" ;;
      esac
      ;;
    --sort-by)
      shift
      [[ $# -gt 0 ]] || die "missing value after --sort-by"
      SORT_BY="$(trim_text "$1")"
      case "$SORT_BY" in
        code|name|is_active|created_at|updated_at|structure_type|source_type|selection_mode|sort_mode|is_system|items_count|usage_count|owner) ;;
        *) die "invalid --sort-by: ${SORT_BY}" ;;
      esac
      ;;
    --sort-desc)
      SORT_DESC="true"
      ;;
    --name-lang)
      shift
      [[ $# -gt 0 ]] || die "missing value after --name-lang"
      NAME_LANG="$(trim_text "$1")"
      [[ "$NAME_LANG" =~ ^[a-z]{2,32}$ ]] || die "--name-lang must match ^[a-z]{2,32}$"
      ;;
    --name-fallback-lang)
      shift
      [[ $# -gt 0 ]] || die "missing value after --name-fallback-lang"
      NAME_FALLBACK_LANG="$(trim_text "$1")"
      [[ "$NAME_FALLBACK_LANG" =~ ^[a-z]{2,32}$ ]] || die "--name-fallback-lang must match ^[a-z]{2,32}$"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

if [[ "$SORT_BY" == "name" ]]; then
  [[ -n "$NAME_LANG" && -n "$NAME_FALLBACK_LANG" ]] || die "--sort-by name requires --name-lang and --name-fallback-lang"
fi

resolve_auth

CURL_ARGS=(--get)
if [[ -n "$PAGE" ]]; then
  CURL_ARGS+=(--data-urlencode "page=${PAGE}")
fi
if [[ -n "$ITEMS_PER_PAGE" ]]; then
  CURL_ARGS+=(--data-urlencode "itemsPerPage=${ITEMS_PER_PAGE}")
fi
if [[ -n "$SEARCH" ]]; then
  CURL_ARGS+=(--data-urlencode "searchQuery=${SEARCH}")
fi
if [[ -n "$STATUS" ]]; then
  CURL_ARGS+=(--data-urlencode "statusFilter=${STATUS}")
fi
if [[ -n "$STRUCTURE_TYPE" ]]; then
  CURL_ARGS+=(--data-urlencode "structureTypeFilter=${STRUCTURE_TYPE}")
fi
if [[ -n "$SOURCE_TYPE" ]]; then
  CURL_ARGS+=(--data-urlencode "sourceTypeFilter=${SOURCE_TYPE}")
fi
if [[ -n "$SORT_MODE" ]]; then
  CURL_ARGS+=(--data-urlencode "sortModeFilter=${SORT_MODE}")
fi
if [[ -n "$SORT_BY" ]]; then
  CURL_ARGS+=(--data-urlencode "sortBy=${SORT_BY}")
fi
if [[ -n "$SORT_DESC" ]]; then
  CURL_ARGS+=(--data-urlencode "sortDesc=${SORT_DESC}")
fi
if [[ -n "$NAME_LANG" ]]; then
  CURL_ARGS+=(--data-urlencode "nameLang=${NAME_LANG}")
fi
if [[ -n "$NAME_FALLBACK_LANG" ]]; then
  CURL_ARGS+=(--data-urlencode "nameFallbackLang=${NAME_FALLBACK_LANG}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET /api/reference/dictionaries ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
