#!/usr/bin/env bash
# version: 0.29.12
# Advance the caller read cursor on a discussion conversation.
# File: chat-conversation-read.sh
#
# Changes in v0.29.12:
# - conversation_id accepts a UUID or a channel number ch-XXXXXX.
# - On a channel this marks main-stream notifications read (thread_root_id empty).
#   Opening a thread marks that thread's notifications read.
# - --help prints usage and exits 0.
#
# Changes in v0.28.13:
# - Moved into role-basic. Resolves role-request.sh from REQUEST_SCRIPT, this directory, then scripts/_lib.
#
# Changes in v0.28.3:
# - Initial script: POST /api/communications/conversations/:id/read.

set -euo pipefail

die() {
  echo "chat-conversation-read: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chat-conversation-read.sh <conversation_id> [<last_read_message_uuid>]
       chat-conversation-read.sh --help

POST /api/communications/conversations/:conversationId/read
Success: 200 COM-SUC-007

conversation_id is a UUID or a channel number ch-XXXXXX
(ch- plus 6 letters or digits, any case).
Omit the message id to mark the conversation read through its latest message.

On a channel, this marks main-stream notifications read (thread_root_id empty).
Reading a thread marks that thread's notifications read. This script does not
open a thread.
On an entity chat, unread comm notifications for that entity are marked read.
On a direct conversation, unread comm notifications for that conversation are marked read.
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

is_conversation_ref() {
  is_uuid "$1" && return 0
  [[ "$1" =~ ^[cC][hH]-[0-9a-zA-Z]{6}$ ]]
}

if [[ $# -lt 1 || $# -gt 2 ]]; then
  usage >&2
  exit 1
fi
case "$1" in
  --help|-h)
    if [[ $# -ne 1 ]]; then
      die "--help does not take other arguments"
    fi
    usage
    exit 0
    ;;
esac

CONVERSATION_ID="$(trim "$1")"
is_conversation_ref "$CONVERSATION_ID" || die "not a UUID or channel number: $CONVERSATION_ID"
LAST_ID=""
if [[ $# -eq 2 ]]; then
  case "$2" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
  LAST_ID="$(trim "$2")"
  is_uuid "$LAST_ID" || die "not a UUID: $LAST_ID"
fi
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth
TMP_BODY="$(mktemp)"
cleanup() {
  [[ -n "${TMP_BODY:-}" && -f "$TMP_BODY" ]] && rm -f "$TMP_BODY"
}
trap cleanup EXIT
if [[ -n "$LAST_ID" ]]; then
  jq -cn --arg id "$LAST_ID" '{lastReadMessageId: $id}' > "$TMP_BODY"
else
  printf '%s' '{}' > "$TMP_BODY"
fi
bash "$AUTH_REQUEST_SCRIPT" POST "/api/communications/conversations/${CONVERSATION_ID}/read" \
  -H "Content-Type: application/json" \
  --data-binary "@${TMP_BODY}"
