#!/usr/bin/env bash
# version: 0.29.12
# Search messages and conversation names the caller can read.
# File: chats-messages-search.sh
#
# Changes in v0.29.12:
# - Initial script: GET /api/communications/messages/search.

set -euo pipefail

die() {
  printf '%s\n' "chats-messages-search: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-messages-search.sh --query "<text>"
       [--scope all|direct|channel|entity] [--conversation <uuid>]
       [--include-archived] [--page N] [--items-per-page N]

GET /api/communications/messages/search
Success: 200 COM-SUC-022
data.results and data.pagination.

--query is required. The query key is q. After trim it must be 2..120 characters.
scope is all, direct, channel, or entity. Omitted scope is all.
--conversation is a UUID only. A channel number is not accepted. It limits hits
to that conversation.
--include-archived includes archived directs and channels the caller can read.
It does not bypass access checks. Channel hits include channels the caller has
not joined. Entity hits use the parent module's own visibility.
items-per-page is 1..50. The server cap is 50. page is an integer >= 1.
Omitted page and itemsPerPage use the server defaults 1 and 25.
The merged window is at most 500 hits, so a deep page can be short.
A name hit omits message_id when there is no message to open.
Open a body hit with chats-conversation-get.sh --around <message_id>.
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

require_page() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]] || die "page must be an integer >= 1"
}

require_items_per_page() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]] || die "items-per-page must be an integer 1..50"
  [[ "$1" -le 50 ]] || die "items-per-page must be an integer 1..50"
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

QUERY_TEXT=""
QUERY_SET=0
SCOPE=""
SCOPE_SET=0
CONVERSATION=""
CONVERSATION_SET=0
INCLUDE_ARCHIVED=0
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
    --query)
      [[ "$QUERY_SET" -eq 0 ]] || die "--query was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --query"
      QUERY_TEXT="$(trim_text "$1")"
      QUERY_SET=1
      ;;
    --scope)
      [[ "$SCOPE_SET" -eq 0 ]] || die "--scope was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --scope"
      SCOPE="$(printf '%s' "$(trim_text "$1")" | tr '[:upper:]' '[:lower:]')"
      case "$SCOPE" in
        all|direct|channel|entity) ;;
        *) die "scope must be all, direct, channel, or entity" ;;
      esac
      SCOPE_SET=1
      ;;
    --conversation)
      [[ "$CONVERSATION_SET" -eq 0 ]] || die "--conversation was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --conversation"
      CONVERSATION="$(trim_text "$1")"
      is_uuid "$CONVERSATION" || die "conversation must be a UUID, not a channel number: $CONVERSATION"
      is_nil_uuid "$CONVERSATION" && die "conversation must be a UUID, not a channel number: $CONVERSATION"
      CONVERSATION_SET=1
      ;;
    --include-archived)
      [[ "$INCLUDE_ARCHIVED" -eq 0 ]] || die "--include-archived was given twice"
      INCLUDE_ARCHIVED=1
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

[[ "$QUERY_SET" -eq 1 ]] || die "--query is required"
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
QUERY_LEN="$(printf '%s' "$QUERY_TEXT" | jq -Rs 'length')"
[[ "$QUERY_LEN" -ge 2 && "$QUERY_LEN" -le 120 ]] || die "query must be 2..120 characters"
resolve_auth

QUERY=""
append_query "q=$(uri_encode "$QUERY_TEXT")"
if [[ "$SCOPE_SET" -eq 1 ]]; then
  append_query "scope=$(uri_encode "$SCOPE")"
fi
if [[ "$CONVERSATION_SET" -eq 1 ]]; then
  append_query "conversationId=$(uri_encode "$CONVERSATION")"
fi
if [[ "$INCLUDE_ARCHIVED" -eq 1 ]]; then
  append_query "includeArchived=true"
fi
if [[ "$PAGE_SET" -eq 1 ]]; then
  append_query "page=$(uri_encode "$PAGE")"
fi
if [[ "$ITEMS_PER_PAGE_SET" -eq 1 ]]; then
  append_query "itemsPerPage=$(uri_encode "$ITEMS_PER_PAGE")"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "/api/communications/messages/search?${QUERY}"
