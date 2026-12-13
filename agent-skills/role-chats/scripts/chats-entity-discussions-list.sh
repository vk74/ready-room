#!/usr/bin/env bash
# version: 0.29.12
# List contextual entity discussions the caller can read.
# File: chats-entity-discussions-list.sh
#
# Changes in v0.29.12:
# - Initial script: GET /api/communications/entity-discussions.

set -euo pipefail

die() {
  printf '%s\n' "chats-entity-discussions-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-entity-discussions-list.sh [--search TEXT] [--page N] [--items-per-page N]

GET /api/communications/entity-discussions
Success: 200 COM-SUC-014
data.discussions and data.pagination.

This is the hub directory of contextual entity chats, not the shelf.
Each row: conversation_id, entity_type, entity_id, channel_key, subject_number,
subject_title, status, message_count, unread_count, last_message_at,
last_preview, can_post.
Open one discussion with role-basic chat-channel-get.sh.
Query keys are search, page, and itemsPerPage.
page is an integer >= 1. items-per-page is an integer 1..100.
Omitted page and itemsPerPage use the server defaults 1 and 25.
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

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

require_page() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]] || die "page must be an integer >= 1"
}

require_items_per_page() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]] || die "items-per-page must be an integer 1..100"
  [[ "$1" -le 100 ]] || die "items-per-page must be an integer 1..100"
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
if [[ "$SEARCH_SET" -eq 1 && -n "$SEARCH" ]]; then
  append_query "search=$(uri_encode "$SEARCH")"
fi
if [[ "$PAGE_SET" -eq 1 ]]; then
  append_query "page=$(uri_encode "$PAGE")"
fi
if [[ "$ITEMS_PER_PAGE_SET" -eq 1 ]]; then
  append_query "itemsPerPage=$(uri_encode "$ITEMS_PER_PAGE")"
fi

REQUEST_PATH="/api/communications/entity-discussions"
if [[ -n "$QUERY" ]]; then
  REQUEST_PATH="${REQUEST_PATH}?${QUERY}"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH"
