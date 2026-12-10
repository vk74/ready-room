#!/usr/bin/env bash
# version: 0.29.7
# List staff of one organization (GET /api/admin/org/organization/:id/staff).
# File: org-organization-staff-list.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/organization/:id/staff with paging, sort, and search.
# - page and itemsPerPage default to 1 and 20 because the server requires both.

set -euo pipefail

die() {
  echo "org-organization-staff-list: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-organization-staff-list.sh <org_uuid> [--page N] [--items-per-page N]
       [--sort-by <key>] [--sort-desc [true|false]] [--search "<text>"]

GET /api/admin/org/organization/<org_uuid>/staff
Success code: ADM_ORG-SUC-025
Permission: adminOrg:organizations:read

page and itemsPerPage are required by the server. This script always sends
them. Defaults: page=1, itemsPerPage=20. items-per-page is 1..100.

sort-by: user_id, username, account_status, added_at.
The server default is username. Unknown sort keys are refused here; the server
would fall back to username.

An unknown organization id returns an empty page, not ADM_ORG-ERR-012.
Use org-organization-get.sh to confirm the organization exists.
Response rows are snake_case. Staff writes use camelCase userIds.
EOF
}

usage() {
  print_usage
  exit 0
}

resolve_request() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    local candidate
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

is_bool_token() {
  case "$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')" in
    1|0|true|false|yes|no|on|off) return 0 ;;
    *) return 1 ;;
  esac
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h) usage ;;
  esac
fi

PAGE="1"
ITEMS_PER_PAGE="20"
SORT_BY=""
SORT_DESC=""
SEARCH=""
POSITIONALS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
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
      SORT_BY="$(trim "$1")"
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
    *)
      POSITIONALS+=("$(trim "$1")")
      ;;
  esac
  shift
done

[[ ${#POSITIONALS[@]} -eq 1 ]] || die "expected one organization UUID"
ORG_ID="$(printf '%s' "${POSITIONALS[0]}" | tr '[:upper:]' '[:lower:]')"
is_uuid "$ORG_ID" || die "not a UUID: ${ORG_ID}"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_request

[[ "$PAGE" =~ ^[1-9][0-9]*$ ]] || die "page must be an integer >= 1"
[[ "$ITEMS_PER_PAGE" =~ ^[1-9][0-9]*$ ]] || die "items-per-page must be an integer 1..100"
[[ "$ITEMS_PER_PAGE" -le 100 ]] || die "items-per-page must be an integer 1..100"

if [[ -n "$SORT_DESC" ]]; then
  case "$SORT_DESC" in
    1|true|yes|on) SORT_DESC="true" ;;
    0|false|no|off) SORT_DESC="false" ;;
    *) die "sort-desc must be true or false" ;;
  esac
fi

if [[ -n "$SORT_BY" ]]; then
  case "$SORT_BY" in
    user_id|username|account_status|added_at) ;;
    *) die "sort-by must be one of: user_id, username, account_status, added_at" ;;
  esac
fi

CURL_ARGS=(--get
  --data-urlencode "page=${PAGE}"
  --data-urlencode "itemsPerPage=${ITEMS_PER_PAGE}"
)
if [[ -n "$SORT_BY" ]]; then
  CURL_ARGS+=(--data-urlencode "sortBy=${SORT_BY}")
fi
if [[ -n "$SORT_DESC" ]]; then
  CURL_ARGS+=(--data-urlencode "sortDesc=${SORT_DESC}")
fi
if [[ -n "$SEARCH" ]]; then
  CURL_ARGS+=(--data-urlencode "search=${SEARCH}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/organization/${ORG_ID}/staff" ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
