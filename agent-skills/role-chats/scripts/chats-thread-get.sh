#!/usr/bin/env bash
# version: 0.29.12
# Read one channel thread: the root message and one page of replies.
# File: chats-thread-get.sh
#
# Changes in v0.29.12:
# - Initial script: GET /api/communications/conversations/:conversationId/messages/:messageId/thread.

set -euo pipefail

die() {
  printf '%s\n' "chats-thread-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-thread-get.sh <conversation_id> <root_message_uuid>
       [--page N] [--items-per-page N]

GET /api/communications/conversations/:conversationId/messages/:messageId/thread
Success: 200 COM-SUC-013

conversation_id is a UUID or a channel number ch-XXXXXX (any letter case).
root_message_uuid is the thread root. It must be a top-level message UUID.
Threads exist only on a channel whose channel_mode is communications.
A direct is 400 VAL-ERR-001. An announcements channel is 400 VAL-ERR-001.
Reading a thread also marks the caller's unread notifications for that thread read.
Query keys: page, itemsPerPage. Omitted values use server defaults 1 and 25.
page is an integer >= 1. items-per-page is an integer 1..100.
Replies are oldest first. data.root_message, data.replies, data.can_post,
data.is_subscribed, data.pagination.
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

is_nil_uuid() {
  local lower
  lower="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  [[ "$lower" == "00000000-0000-0000-0000-000000000000" ]]
}

set_conversation_ref() {
  local raw
  raw="$(trim_text "$1")"
  if is_uuid "$raw"; then
    is_nil_uuid "$raw" && die "not a UUID: $raw"
    CONVERSATION_REF="$raw"
    return 0
  fi
  if [[ "$raw" =~ ^[cC][hH]-[0-9a-zA-Z]{6}$ ]]; then
    CONVERSATION_REF="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')"
    return 0
  fi
  die "conversation id must be a UUID or a channel number ch-XXXXXX"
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

if [[ $# -lt 1 ]]; then
  die "conversation_id is required (see --help)"
fi
case "$1" in
  --help|-h)
    usage
    exit 0
    ;;
esac
[[ $# -ge 2 ]] || die "root message UUID is required (see --help)"

set_conversation_ref "$1"
shift
case "$1" in
  --help|-h)
    usage
    exit 0
    ;;
  --*)
    die "root message UUID is required before flags"
    ;;
esac
ROOT_ID="$(trim_text "$1")"
is_uuid "$ROOT_ID" || die "not a UUID: $ROOT_ID"
is_nil_uuid "$ROOT_ID" && die "not a UUID: $ROOT_ID"
shift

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
if [[ "$PAGE_SET" -eq 1 ]]; then
  append_query "page=$(uri_encode "$PAGE")"
fi
if [[ "$ITEMS_PER_PAGE_SET" -eq 1 ]]; then
  append_query "itemsPerPage=$(uri_encode "$ITEMS_PER_PAGE")"
fi

REQUEST_PATH="/api/communications/conversations/$(uri_encode "$CONVERSATION_REF")/messages/$(uri_encode "$ROOT_ID")/thread"
if [[ -n "$QUERY" ]]; then
  REQUEST_PATH="${REQUEST_PATH}?${QUERY}"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH"
