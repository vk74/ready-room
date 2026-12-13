#!/usr/bin/env bash
# version: 0.29.12
# List standard, bot, and system accounts (GET /api/admin/org/users).
# File: org-users-list.sh
#
# Changes in v0.29.12:
# - --staff yes matches is_staff true, including staff bots. --staff no matches
#   is_staff false, including non-staff bots. Both together keeps every account
#   with a standard, system, or bot profile.
#
# Changes in v0.29.7:
# - Initial script: page and itemsPerPage default to 1 and 20 because the server requires both.
# - Repeatable status and staff filters, plus sort, search, and sort direction.

set -euo pipefail

die() {
  echo "org-users-list: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-users-list.sh [--page N] [--items-per-page N] [--sort-by <key>]
       [--sort-desc [true|false]] [--search "<text>"] [--status <status>]...
       [--staff yes|no]...

GET /api/admin/org/users
Success code: ADM_ORG-SUC-017
Permission: adminOrg:users:read (stored key adminOrg:users:read:all)

page and itemsPerPage are required by the server. This script sends page=1
and itemsPerPage=20 when those flags are omitted. items-per-page is 1..100.

sort-by: user_id, username, email, display_name, is_staff, account_type,
is_bot, account_status, manager_display_name, direct_reports_count,
organization_name, created_at. Omitted sort-by orders by created_at.
sort-desc defaults to ascending when omitted. With no value it means true.

Repeat --status: active, disabled, requires_user_action, expired, pending,
awaiting_activation.
Repeat --staff: yes (is_staff true), no (is_staff false), or both (all
accounts with a standard, system, or bot profile). Staff bots match --staff
yes; non-staff bots match --staff no. Omitting --staff applies no staff filter.

Search matches username, email, and display name. There is no minimum length.
EOF
}

# Locate role-request.sh: REQUEST_SCRIPT, vendored _lib, then the monorepo role-basic copy.
resolve_request() {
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

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi

PAGE=""
ITEMS_PER_PAGE=""
SORT_BY=""
SORT_DESC=""
SEARCH=""
STATUSES=()
STAFF=()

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
    --staff)
      shift
      [[ $# -gt 0 ]] || die "missing value after --staff"
      STAFF+=("$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')")
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_request

if [[ -z "$PAGE" ]]; then
  PAGE="1"
fi
if [[ -z "$ITEMS_PER_PAGE" ]]; then
  ITEMS_PER_PAGE="20"
fi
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
    user_id|username|email|display_name|is_staff|account_type|is_bot|account_status|manager_display_name|direct_reports_count|organization_name|created_at) ;;
    *) die "sort-by must be one of: user_id, username, email, display_name, is_staff, account_type, is_bot, account_status, manager_display_name, direct_reports_count, organization_name, created_at" ;;
  esac
fi

if [[ ${#STATUSES[@]} -gt 0 ]]; then
  for item in "${STATUSES[@]}"; do
    case "$item" in
      active|disabled|requires_user_action|expired|pending|awaiting_activation) ;;
      *) die "status must be one of: active, disabled, requires_user_action, expired, pending, awaiting_activation" ;;
    esac
  done
fi

if [[ ${#STAFF[@]} -gt 0 ]]; then
  for item in "${STAFF[@]}"; do
    case "$item" in
      yes|no) ;;
      *) die "staff must be yes or no" ;;
    esac
  done
fi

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
  for item in "${STATUSES[@]}"; do
    CURL_ARGS+=(--data-urlencode "status=${item}")
  done
fi
if [[ ${#STAFF[@]} -gt 0 ]]; then
  for item in "${STAFF[@]}"; do
    CURL_ARGS+=(--data-urlencode "staff=${item}")
  done
fi

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/users" ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
