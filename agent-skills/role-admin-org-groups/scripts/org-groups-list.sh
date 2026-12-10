#!/usr/bin/env bash
# version: 0.29.7
# List organization groups (GET /api/admin/org/groups).
# File: org-groups-list.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/groups with page, itemsPerPage, sortBy, sortDesc, search, and repeatable status.

set -euo pipefail

die() {
  printf '%s\n' "org-groups-list: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-groups-list.sh [--page N] [--items-per-page N]
       [--sort-by <key>] [--sort-desc [true|false]]
       [--search "<text>"] [--status active|disabled|archived]...

GET /api/admin/org/groups
Success code: ADM_ORG-SUC-013
Permission: adminOrg:groups:read:all

Query names are camelCase: page, itemsPerPage, sortBy, sortDesc, search, status.
Omit page and items-per-page to use the server defaults (page 1, 25 rows).
When set, page is an integer >= 1 and items-per-page is an integer 1..100.
sort-by: group_id, group_name, display_name, group_status, is_system,
owner_username, member_count, created_at.
created_at selects the server default column group_created_at, which is also
the order when sort-by is omitted. sort-desc with no value means true.
search has no minimum length. Any non-empty value is a case-insensitive
substring match on group_name or display_name.
Repeat --status to match any listed value. member_count counts active
memberships only. data.groups is an array and data.total is the match count.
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

PAGE=""
ITEMS_PER_PAGE=""
SORT_BY=""
SORT_DESC=""
SEARCH=""
STATUSES=()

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
    --status)
      shift
      [[ $# -gt 0 ]] || die "missing value after --status"
      STATUSES+=("$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')")
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ -n "$PAGE" ]]; then
  [[ "$PAGE" =~ ^[1-9][0-9]*$ ]] || die "page must be an integer >= 1"
fi
if [[ -n "$ITEMS_PER_PAGE" ]]; then
  [[ "$ITEMS_PER_PAGE" =~ ^[1-9][0-9]*$ ]] || die "items-per-page must be an integer 1..100"
  [[ "$ITEMS_PER_PAGE" -le 100 ]] || die "items-per-page must be an integer 1..100"
fi
if [[ -n "$SORT_BY" ]]; then
  case "$SORT_BY" in
    group_id|group_name|display_name|group_status|is_system|owner_username|member_count|created_at) ;;
    *) die "sort-by must be one of: group_id, group_name, display_name, group_status, is_system, owner_username, member_count, created_at" ;;
  esac
fi
if [[ -n "$SORT_DESC" ]]; then
  case "$SORT_DESC" in
    1|true|yes|on) SORT_DESC="true" ;;
    0|false|no|off) SORT_DESC="false" ;;
    *) die "sort-desc must be true or false" ;;
  esac
fi
if [[ ${#STATUSES[@]} -gt 0 ]]; then
  for item in ${STATUSES[@]+"${STATUSES[@]}"}; do
    case "$item" in
      active|disabled|archived) ;;
      *) die "status must be one of: active, disabled, archived" ;;
    esac
  done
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
if [[ ${#STATUSES[@]} -gt 0 ]]; then
  for item in ${STATUSES[@]+"${STATUSES[@]}"}; do
    CURL_ARGS+=(--data-urlencode "status=${item}")
  done
fi

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/groups" ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
