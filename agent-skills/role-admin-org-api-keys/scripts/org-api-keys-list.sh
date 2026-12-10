#!/usr/bin/env bash
# version: 0.29.7
# List bot API key metadata across bots, one page at a time.
# File: org-api-keys-list.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/api-keys (AKEY-SUC-001). Sends page and itemsPerPage because the server requires both.

set -euo pipefail

die() {
  echo "org-api-keys-list: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-api-keys-list.sh [--page N] [--items-per-page N] [--sort-by FIELD]
       [--sort-desc] [--search "<text>"] [--status active|expired|revoked]

GET /api/admin/org/api-keys (success code AKEY-SUC-001).
Permission: adminOrg:apikeys:read:all.

page and itemsPerPage are required by the server. Defaults are page=1 and
itemsPerPage=20. itemsPerPage must be 1..100. --status may be repeated.
Unknown status values are rejected here (the server returns VAL-ERR-001).

--sort-by accepts the server sort keys:
  name, token_prefix, bot, bot_username, accountable_user_name, status,
  created_at, last_used_at, expires_at, issued_by_name, last_used_ip, revoked_at
Omitted --sort-by sorts by created_at. --sort-desc sorts descending.
The response never includes the secret. data.token is not on this route.
EOF
}

# Sets NORMALIZED to the canonical integer. die() runs in the main shell.
require_int_range() {
  local label="$1"
  local value="$2"
  local min="$3"
  local max="$4"
  local stripped
  case "$value" in
    ''|*[!0-9]*)
      die "${label} must be an integer from ${min} to ${max}"
      ;;
  esac
  stripped="$value"
  while [[ "$stripped" == 0* ]]; do
    stripped="${stripped#0}"
  done
  [[ -n "$stripped" ]] || die "${label} must be an integer from ${min} to ${max}"
  if [[ ${#stripped} -gt 7 ]]; then
    die "${label} is too large"
  fi
  if [[ "$stripped" -lt "$min" || "$stripped" -gt "$max" ]]; then
    die "${label} must be an integer from ${min} to ${max}"
  fi
  NORMALIZED="$stripped"
}

trim_edges() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi

PAGE="1"
ITEMS_PER_PAGE="20"
SORT_BY=""
SORT_DESC=""
SEARCH=""
STATUSES=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --page"
      require_int_range "--page" "$1" 1 9999999
      PAGE="$NORMALIZED"
      ;;
    --items-per-page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --items-per-page"
      require_int_range "--items-per-page" "$1" 1 100
      ITEMS_PER_PAGE="$NORMALIZED"
      ;;
    --sort-by)
      shift
      [[ $# -gt 0 ]] || die "missing value after --sort-by"
      SORT_BY="$(trim_edges "$1")"
      case "$SORT_BY" in
        name|token_prefix|bot|bot_username|accountable_user_name|status|created_at|last_used_at|expires_at|issued_by_name|last_used_ip|revoked_at)
          ;;
        *)
          die "invalid --sort-by: ${SORT_BY}"
          ;;
      esac
      ;;
    --sort-desc)
      SORT_DESC="true"
      ;;
    --search)
      shift
      [[ $# -gt 0 ]] || die "missing value after --search"
      SEARCH="$(trim_edges "$1")"
      ;;
    --status)
      shift
      [[ $# -gt 0 ]] || die "missing value after --status"
      case "$1" in
        active|expired|revoked)
          STATUSES+=("$1")
          ;;
        *)
          die "invalid --status: $1 (allowed: active, expired, revoked)"
          ;;
      esac
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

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

CURL_ARGS=(--get)
CURL_ARGS+=(--data-urlencode "page=${PAGE}")
CURL_ARGS+=(--data-urlencode "itemsPerPage=${ITEMS_PER_PAGE}")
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
  for status in "${STATUSES[@]}"; do
    CURL_ARGS+=(--data-urlencode "status=${status}")
  done
fi

bash "$AUTH_REQUEST_SCRIPT" GET /api/admin/org/api-keys ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
