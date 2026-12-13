#!/usr/bin/env bash
# version: 0.29.12
# Read one direct space or channel, plus one main-stream message page.
# File: chats-conversation-get.sh
#
# Changes in v0.29.12:
# - conversation_id accepts a UUID or a channel number ch-XXXXXX.
# - Optional --around selects the page that contains that top-level message.
#
# Changes in v0.29.7:
# - Initial script: GET /api/communications/conversations/:conversationId.

set -euo pipefail

die() {
  printf '%s\n' "chats-conversation-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-conversation-get.sh <conversation_id> [--around <message_uuid>]
       [--page N] [--items-per-page N]

GET /api/communications/conversations/:conversationId
Success: 200 COM-SUC-001

conversation_id is a UUID or a channel number ch-XXXXXX (any letter case).
A channel number is sent in lowercase. Shelf membership is not required to
read a channel the caller can already read.
Query keys are camelCase: aroundMessageId, page, itemsPerPage.
--around names a top-level message. The server opens the page that contains it.
An unknown id keeps the requested page. Omitted page and itemsPerPage use
the server defaults 1 and 25. page is an integer >= 1.
items-per-page is an integer 1..100.
Page 1 is the newest main-stream messages. Thread replies are not in this page.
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

set_conversation_ref "$1"
shift

AROUND=""
AROUND_SET=0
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
    --around)
      [[ "$AROUND_SET" -eq 0 ]] || die "--around was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --around"
      AROUND="$(trim_text "$1")"
      is_uuid "$AROUND" || die "not a UUID: $AROUND"
      is_nil_uuid "$AROUND" && die "not a UUID: $AROUND"
      AROUND_SET=1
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
if [[ "$AROUND_SET" -eq 1 ]]; then
  append_query "aroundMessageId=$(uri_encode "$AROUND")"
fi
if [[ "$PAGE_SET" -eq 1 ]]; then
  append_query "page=$(uri_encode "$PAGE")"
fi
if [[ "$ITEMS_PER_PAGE_SET" -eq 1 ]]; then
  append_query "itemsPerPage=$(uri_encode "$ITEMS_PER_PAGE")"
fi

REQUEST_PATH="/api/communications/conversations/$(uri_encode "$CONVERSATION_REF")"
if [[ -n "$QUERY" ]]; then
  REQUEST_PATH="${REQUEST_PATH}?${QUERY}"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH"
