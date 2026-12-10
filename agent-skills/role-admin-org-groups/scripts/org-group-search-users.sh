#!/usr/bin/env bash
# version: 0.29.7
# Search standard and system accounts for group membership or ownership (GET /api/admin/org/group/search-users).
# File: org-group-search-users.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/group/search-users with search (min 2 characters) and limit 1..50.

set -euo pipefail

die() {
  printf '%s\n' "org-group-search-users: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-group-search-users.sh <search_query> [--limit N]

GET /api/admin/org/group/search-users
Success code: ADM_ORG-SUC-016
Permission: adminOrg:groups:read:all

Query names: search (required, at least 2 characters) and limit (integer 1..50).
Omit --limit to use the server default of 10. data is an array of
user_id, username, and email, ordered by username. The match is a
case-insensitive substring of username or email.

Only standard and system accounts are returned. Bots are excluded. The
result is not filtered by account_status or is_staff. Owner and member rules
are enforced by the add and owner-change calls, not by this search.
This is not the directory search in role-basic.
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

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

SEARCH=""
LIMIT=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
    --limit)
      shift
      [[ $# -gt 0 ]] || die "missing value after --limit"
      LIMIT="$(printf '%s' "$1" | xargs)"
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      [[ -z "$SEARCH" ]] || die "unexpected argument: $1"
      SEARCH="$(trim_text "$1")"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

[[ -n "$SEARCH" ]] || die "expected a search query of at least 2 characters"
search_chars="$(printf '%s' "$SEARCH" | jq -Rr 'length')"
[[ "$search_chars" -ge 2 ]] || die "search must be at least 2 characters"
if [[ -n "$LIMIT" ]]; then
  [[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || die "limit must be an integer 1..50"
  [[ "$LIMIT" -le 50 ]] || die "limit must be an integer 1..50"
fi

resolve_auth

CURL_ARGS=(--get --data-urlencode "search=${SEARCH}")
if [[ -n "$LIMIT" ]]; then
  CURL_ARGS+=(--data-urlencode "limit=${LIMIT}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/group/search-users" ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
