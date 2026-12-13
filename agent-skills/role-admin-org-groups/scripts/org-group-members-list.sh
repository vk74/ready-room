#!/usr/bin/env bash
# version: 0.29.12
# List active members of one group (GET /api/admin/org/group/<group_uuid>/members).
# File: org-group-members-list.sh
#
# Changes in v0.29.12:
# - email, first_name, last_name, and middle_name are null for bot members
#   (from users_standard_profiles). is_staff comes from
#   COALESCE(sp.is_staff, bp.is_staff) and is a boolean for standard, system,
#   and bot accounts.
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/group/<group_uuid>/members with page, itemsPerPage, sortBy, sortDesc, and search.

set -euo pipefail

die() {
  printf '%s\n' "org-group-members-list: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-group-members-list.sh <group_uuid> [--page N] [--items-per-page N]
       [--sort-by <key>] [--sort-desc [true|false]] [--search "<text>"]

GET /api/admin/org/group/<group_uuid>/members
Success code: ADM_ORG-SUC-014
Permission: adminOrg:groups:read:all

Query names are camelCase: page, itemsPerPage, sortBy, sortDesc, search.
Only active memberships are returned. data.members is the page and data.total
is the match count. Omit page and items-per-page to use the server defaults
(page 1, 25 rows). When set, page is an integer >= 1 and items-per-page is
an integer 1..100.
sort-by: username, email, first_name, last_name, account_type, is_staff,
account_status. Omitted sort-by orders by username. sort-desc with no value
means true. Null sort values are ordered last.
search has no minimum length. Any non-empty value is a case-insensitive
substring match on username, email, first_name, or last_name.
email, first_name, last_name, and middle_name are null for bot members
(from users_standard_profiles), while is_staff comes from
COALESCE(sp.is_staff, bp.is_staff) (boolean for standard, system, and bot
accounts). A missing group still returns an empty page.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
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
}

trim() {
  printf '%s' "$1" | xargs
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_bool_token() {
  case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
    1|0|true|false|yes|no|on|off) return 0 ;;
    *) return 1 ;;
  esac
}

GROUP_ID=""
PAGE=""
ITEMS_PER_PAGE=""
SORT_BY=""
SORT_DESC=""
SEARCH=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
    --page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --page"
      PAGE="$(trim "$1")"
      ;;
    --items-per-page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --items-per-page"
      ITEMS_PER_PAGE="$(trim "$1")"
      ;;
    --sort-by)
      shift
      [[ $# -gt 0 ]] || die "missing value after --sort-by"
      SORT_BY="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
      ;;
    --sort-desc)
      if [[ $# -ge 2 ]] && is_bool_token "$2"; then
        shift
        SORT_DESC="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
      else
        SORT_DESC="true"
      fi
      ;;
    --search)
      shift
      [[ $# -gt 0 ]] || die "missing value after --search"
      SEARCH="$(trim_text "$1")"
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      [[ -z "$GROUP_ID" ]] || die "unexpected argument: $1"
      GROUP_ID="$1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

[[ -n "$GROUP_ID" ]] || die "expected a group UUID"
GROUP_ID="$(printf '%s' "$GROUP_ID" | xargs | tr '[:upper:]' '[:lower:]')"
if [[ ! "$GROUP_ID" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
  die "not a UUID: ${GROUP_ID}"
fi
if [[ -n "$PAGE" ]]; then
  [[ "$PAGE" =~ ^[1-9][0-9]*$ ]] || die "page must be an integer >= 1"
fi
if [[ -n "$ITEMS_PER_PAGE" ]]; then
  [[ "$ITEMS_PER_PAGE" =~ ^[1-9][0-9]*$ ]] || die "items-per-page must be an integer 1..100"
  [[ "$ITEMS_PER_PAGE" -le 100 ]] || die "items-per-page must be an integer 1..100"
fi
if [[ -n "$SORT_BY" ]]; then
  case "$SORT_BY" in
    username|email|first_name|last_name|account_type|is_staff|account_status) ;;
    *) die "sort-by must be one of: username, email, first_name, last_name, account_type, is_staff, account_status" ;;
  esac
fi
if [[ -n "$SORT_DESC" ]]; then
  case "$SORT_DESC" in
    1|true|yes|on) SORT_DESC="true" ;;
    0|false|no|off) SORT_DESC="false" ;;
    *) die "sort-desc must be true or false" ;;
  esac
fi

resolve_auth

CURL_ARGS=(--get)
if [[ -n "$PAGE" ]]; then
  CURL_ARGS+=(--data-urlencode "page=${PAGE}")
fi
if [[ -n "$ITEMS_PER_PAGE" ]]; then
  CURL_ARGS+=(--data-urlencode "itemsPerPage=${ITEMS_PER_PAGE}")
fi
if [[ -n "$SORT_BY" ]]; then
  CURL_ARGS+=(--data-urlencode "sortBy=${SORT_BY}")
fi
if [[ -n "$SORT_DESC" ]]; then
  CURL_ARGS+=(--data-urlencode "sortDesc=${SORT_DESC}")
fi
if [[ -n "$SEARCH" ]]; then
  CURL_ARGS+=(--data-urlencode "search=${SEARCH}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/group/${GROUP_ID}/members" ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
