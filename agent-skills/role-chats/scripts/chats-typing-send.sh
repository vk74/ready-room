#!/usr/bin/env bash
# version: 0.29.12
# Send a typing signal in a direct space or a channel.
# File: chats-typing-send.sh
#
# Changes in v0.29.12:
# - Initial script: POST /api/communications/conversations/:conversationId/typing.

set -euo pipefail

die() {
  printf '%s\n' "chats-typing-send: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-typing-send.sh <conversation_id> [--thread-root <uuid>]

POST /api/communications/conversations/:conversationId/typing
Body: {} or {"threadRootId":"<uuid>"}
Success: 200 COM-SUC-021
data.published is true when the signal was sent, false when it was not.

conversation_id is a UUID or a channel number ch-XXXXXX (any letter case).
--thread-root is optional. On a direct, or on announcements, a thread root is
400 VAL-ERR-001. The signal is throttled for 3 seconds per conversation,
stream, and caller. A held lease, an empty audience, or more than 200 other
members returns published false and HTTP 200. Do not retry immediately.
Typing does not change unread counts. Listeners must ignore it.
A channel requires post access. A direct requires membership. Archived is
409 COM-ERR-003.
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

THREAD_ROOT=""
THREAD_SET=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --thread-root)
      [[ "$THREAD_SET" -eq 0 ]] || die "--thread-root was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --thread-root"
      THREAD_ROOT="$(trim_text "$1")"
      is_uuid "$THREAD_ROOT" || die "not a UUID: $THREAD_ROOT"
      is_nil_uuid "$THREAD_ROOT" && die "not a UUID: $THREAD_ROOT"
      THREAD_SET=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

if [[ "$THREAD_SET" -eq 1 ]]; then
  jq -n --arg threadRootId "$THREAD_ROOT" '{threadRootId: $threadRootId}'
else
  printf '%s' '{}'
fi | bash "$AUTH_REQUEST_SCRIPT" POST "/api/communications/conversations/$(printf '%s' "$CONVERSATION_REF" | jq -sRr @uri)/typing" \
    -H "Content-Type: application/json" \
    --data-stdin
