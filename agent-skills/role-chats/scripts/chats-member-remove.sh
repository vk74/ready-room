#!/usr/bin/env bash
# version: 0.29.12
# Remove a group-direct member, or leave a channel shelf.
# File: chats-member-remove.sh
#
# Changes in v0.29.12:
# - Initial script: DELETE /api/communications/conversations/:conversationId/members/:userId.

set -euo pipefail

die() {
  printf '%s\n' "chats-member-remove: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-member-remove.sh <conversation_id> <user_uuid|me> [--unsubscribe]

DELETE /api/communications/conversations/:conversationId/members/:userId
Success: 200 COM-SUC-011
data.removed_user_id and data.conversation_id (the resolved UUID).

conversation_id is a UUID or a channel number ch-XXXXXX (any letter case).
user_uuid or me. me is the caller.

On a channel this removes only the caller's shelf row. Another user's id is
409 COM-ERR-003. The owner id is unchanged. Without --unsubscribe, channel and
thread watches stay. --unsubscribe sends ?unsubscribe=true and also deletes
every watch the caller has in that channel.
On a group direct, the caller may remove themselves, or the owner may remove
another member. A 1:1 returns 409 COM-ERR-003. --unsubscribe is ignored on a
direct; leaving always drops that member's watches for the conversation.
When the last owner leaves, the earliest remaining member becomes owner.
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

set_member_ref() {
  local raw lower
  raw="$(trim_text "$1")"
  lower="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')"
  if [[ "$lower" == "me" ]]; then
    MEMBER_REF="me"
    return 0
  fi
  is_uuid "$raw" || die "user id must be a UUID or me"
  is_nil_uuid "$raw" && die "not a UUID: $raw"
  MEMBER_REF="$raw"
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
[[ $# -ge 2 ]] || die "user id is required (see --help)"

set_conversation_ref "$1"
shift
case "$1" in
  --help|-h)
    usage
    exit 0
    ;;
  --*)
    die "user id is required before flags"
    ;;
esac
set_member_ref "$1"
shift

UNSUBSCRIBE=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --unsubscribe)
      [[ "$UNSUBSCRIBE" -eq 0 ]] || die "--unsubscribe was given twice"
      UNSUBSCRIBE=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

REQUEST_PATH="/api/communications/conversations/$(printf '%s' "$CONVERSATION_REF" | jq -sRr @uri)/members/$(printf '%s' "$MEMBER_REF" | jq -sRr @uri)"
if [[ "$UNSUBSCRIBE" -eq 1 ]]; then
  REQUEST_PATH="${REQUEST_PATH}?unsubscribe=true"
fi

bash "$AUTH_REQUEST_SCRIPT" DELETE "$REQUEST_PATH"
