#!/usr/bin/env bash
# version: 0.29.7
# List the caller's direct spaces and channels.
# File: chats-conversations-list.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/communications/conversations.
# - kind accepts direct, channel, or all. group_direct is refused locally:
#   the server kind filter has no such value, and group-direct rows are kind direct.

set -euo pipefail

die() {
  echo "chats-conversations-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-conversations-list.sh [--kind direct|channel|all] [--include-archived]
       [--search TEXT] [--page N] [--items-per-page N]

GET /api/communications/conversations
Success: 200 COM-SUC-008

Query keys are camelCase: kind, includeArchived, search, page, itemsPerPage.
--include-archived sends includeArchived=true. Omitting it leaves archived rows out.
Omitted page and itemsPerPage use the server defaults 1 and 25.
page is an integer >= 1. items-per-page is an integer 1..100.

kind direct, channel, or all. Omitted and all both list direct spaces and channels.
Group-direct conversations are stored as kind direct (member_count >= 3).
There is no group_direct query value. This script rejects it.
Sending it to the server returns 400 VAL-ERR-001.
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

append_query() {
  local part="$1"
  if [[ -n "$QUERY" ]]; then
    QUERY="${QUERY}&${part}"
  else
    QUERY="$part"
  fi
}

KIND=""
KIND_SET=0
INCLUDE_ARCHIVED=0
SEARCH=""
SEARCH_SET=0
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
    --kind)
      [[ "$KIND_SET" -eq 0 ]] || die "--kind was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --kind"
      KIND="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
      case "$KIND" in
        direct|channel|all) ;;
        group_direct|group-direct)
          die "kind group_direct is not a server filter; group-direct rows are kind direct"
          ;;
        *) die "kind must be direct, channel, or all" ;;
      esac
      KIND_SET=1
      ;;
    --include-archived)
      [[ "$INCLUDE_ARCHIVED" -eq 0 ]] || die "--include-archived was given twice"
      INCLUDE_ARCHIVED=1
      ;;
    --search)
      [[ "$SEARCH_SET" -eq 0 ]] || die "--search was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --search"
      SEARCH="$(trim_text "$1")"
      SEARCH_SET=1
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
if [[ "$KIND_SET" -eq 1 ]]; then
  append_query "kind=$(uri_encode "$KIND")"
fi
if [[ "$INCLUDE_ARCHIVED" -eq 1 ]]; then
  append_query "includeArchived=true"
fi
if [[ "$SEARCH_SET" -eq 1 && -n "$SEARCH" ]]; then
  append_query "search=$(uri_encode "$SEARCH")"
fi
if [[ "$PAGE_SET" -eq 1 ]]; then
  append_query "page=$(uri_encode "$PAGE")"
fi
if [[ "$ITEMS_PER_PAGE_SET" -eq 1 ]]; then
  append_query "itemsPerPage=$(uri_encode "$ITEMS_PER_PAGE")"
fi

REQUEST_PATH="/api/communications/conversations"
if [[ -n "$QUERY" ]]; then
  REQUEST_PATH="${REQUEST_PATH}?${QUERY}"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH"
