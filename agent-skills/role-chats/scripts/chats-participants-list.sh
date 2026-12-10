#!/usr/bin/env bash
# version: 0.29.7
# List people the caller may open a direct conversation with.
# File: chats-participants-list.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/communications/participants.

set -euo pipefail

die() {
  echo "chats-participants-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-participants-list.sh [--search TEXT] [--account-type all|standard|bot|system]
       [--page N] [--items-per-page N]

GET /api/communications/participants
Success: 200 COM-SUC-012

Query keys are camelCase: search, accountType, page, itemsPerPage.
Omitted keys are not sent. The server then uses page 1 and itemsPerPage 25.
page is an integer >= 1. items-per-page is an integer 1..100.
account-type all is the same filter as omitting the flag.
search matches username, first name, last name, bot display name, and organization name.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${SCRIPT_DIR}/role-request.sh" "${SCRIPT_DIR}/_lib/role-request.sh"; do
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

require_page() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]] || die "page must be an integer >= 1"
}

require_items_per_page() {
  [[ "$1" =~ ^([1-9][0-9]?|100)$ ]] || die "items-per-page must be an integer 1..100"
}

uri_encode() {
  printf '%s' "$1" | jq -sRr @uri
}

SEARCH=""
SEARCH_SET=0
ACCOUNT_TYPE=""
ACCOUNT_TYPE_SET=0
PAGE=""
PAGE_SET=0
ITEMS_PER_PAGE=""
ITEMS_PER_PAGE_SET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --search)
      [[ "$SEARCH_SET" -eq 0 ]] || die "--search was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --search"
      SEARCH="$(trim_text "$1")"
      SEARCH_SET=1
      ;;
    --account-type)
      [[ "$ACCOUNT_TYPE_SET" -eq 0 ]] || die "--account-type was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --account-type"
      ACCOUNT_TYPE="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
      case "$ACCOUNT_TYPE" in
        all|standard|bot|system) ;;
        *) die "account-type must be all, standard, bot, or system" ;;
      esac
      ACCOUNT_TYPE_SET=1
      ;;
    --page)
      [[ "$PAGE_SET" -eq 0 ]] || die "--page was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --page"
      PAGE="$(trim_text "$1")"
      require_page "$PAGE"
      PAGE_SET=1
      ;;
    --items-per-page)
      [[ "$ITEMS_PER_PAGE_SET" -eq 0 ]] || die "--items-per-page was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --items-per-page"
      ITEMS_PER_PAGE="$(trim_text "$1")"
      require_items_per_page "$ITEMS_PER_PAGE"
      ITEMS_PER_PAGE_SET=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

QUERY=""
if [[ "$SEARCH_SET" -eq 1 && -n "$SEARCH" ]]; then
  QUERY="search=$(uri_encode "$SEARCH")"
fi
if [[ "$ACCOUNT_TYPE_SET" -eq 1 ]]; then
  PART="accountType=$(uri_encode "$ACCOUNT_TYPE")"
  if [[ -n "$QUERY" ]]; then
    QUERY="${QUERY}&${PART}"
  else
    QUERY="$PART"
  fi
fi
if [[ "$PAGE_SET" -eq 1 ]]; then
  PART="page=$(uri_encode "$PAGE")"
  if [[ -n "$QUERY" ]]; then
    QUERY="${QUERY}&${PART}"
  else
    QUERY="$PART"
  fi
fi
if [[ "$ITEMS_PER_PAGE_SET" -eq 1 ]]; then
  PART="itemsPerPage=$(uri_encode "$ITEMS_PER_PAGE")"
  if [[ -n "$QUERY" ]]; then
    QUERY="${QUERY}&${PART}"
  else
    QUERY="$PART"
  fi
fi

REQUEST_PATH="/api/communications/participants"
if [[ -n "$QUERY" ]]; then
  REQUEST_PATH="${REQUEST_PATH}?${QUERY}"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH"
