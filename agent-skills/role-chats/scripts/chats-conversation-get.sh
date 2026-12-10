#!/usr/bin/env bash
# version: 0.29.7
# Read one direct space or channel the caller belongs to, plus one message page.
# File: chats-conversation-get.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/communications/conversations/:conversationId.

set -euo pipefail

die() {
  echo "chats-conversation-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-conversation-get.sh <conversation_id> [--page N] [--items-per-page N]

GET /api/communications/conversations/:conversationId
Success: 200 COM-SUC-001

conversation_id is a UUID.
Query keys are camelCase: page, itemsPerPage.
Omitted keys use the server defaults page 1 and itemsPerPage 25.
page is an integer >= 1. items-per-page is an integer 1..100.
Page 1 is the newest main-stream messages.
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

trim() {
  printf '%s' "$1" | xargs
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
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

if [[ $# -lt 1 ]]; then
  die "conversation_id is required (see --help)"
fi
case "$1" in
  --help|-h)
    usage
    exit 0
    ;;
esac

CONVERSATION_ID="$(trim "$1")"
shift
is_uuid "$CONVERSATION_ID" || die "not a UUID: $CONVERSATION_ID"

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
  QUERY="page=$(uri_encode "$PAGE")"
fi
if [[ "$ITEMS_PER_PAGE_SET" -eq 1 ]]; then
  PART="itemsPerPage=$(uri_encode "$ITEMS_PER_PAGE")"
  if [[ -n "$QUERY" ]]; then
    QUERY="${QUERY}&${PART}"
  else
    QUERY="$PART"
  fi
fi

REQUEST_PATH="/api/communications/conversations/${CONVERSATION_ID}"
if [[ -n "$QUERY" ]]; then
  REQUEST_PATH="${REQUEST_PATH}?${QUERY}"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH"
