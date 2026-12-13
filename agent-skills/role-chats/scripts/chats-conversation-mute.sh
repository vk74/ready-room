#!/usr/bin/env bash
# version: 0.29.12
# Mute or unmute a direct space or any channel the caller can read.
# File: chats-conversation-mute.sh
#
# Changes in v0.29.12:
# - conversation_id accepts a UUID or a channel number ch-XXXXXX.
# - Mute writes app.user_notification_mutes. Muting clears unread rows and a channel watch.
#
# Changes in v0.29.7:
# - Initial script: PATCH /api/communications/conversations/:conversationId/mute.
# - Body is {"isMuted": true|false}. The flag is required so an omitted bool cannot unmute.

set -euo pipefail

die() {
  printf '%s\n' "chats-conversation-mute: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-conversation-mute.sh <conversation_id> --muted true|false

PATCH /api/communications/conversations/:conversationId/mute
Body: {"isMuted": true} or {"isMuted": false}
Success: 200 COM-SUC-011
data.conversation_id is the resolved UUID. data.is_muted echoes the stored flag.

conversation_id is a UUID or a channel number ch-XXXXXX (any letter case).
A channel number is sent in lowercase. --muted is required.
true mutes. false unmutes. A bare positional true or false is not accepted.

This works on any direct the caller belongs to, and on any channel the caller
can read, including a channel that is not on the personal shelf.
The row is stored in app.user_notification_mutes (subject_type conversation).
Muting deletes the caller's unread notification rows for that conversation.
Muting a channel also deletes the caller's channel watch. It does not delete
thread watches. Unmuting deletes only the mute row. It does not restore a watch.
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

MUTED=""
MUTED_SET=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --muted)
      [[ "$MUTED_SET" -eq 0 ]] || die "--muted was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --muted"
      MUTED="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
      case "$MUTED" in
        true|false) ;;
        *) die "--muted must be true or false" ;;
      esac
      MUTED_SET=1
      ;;
    true|false)
      die "pass --muted true|false; a positional true or false is not accepted"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ "$MUTED_SET" -eq 1 ]] || die "--muted true|false is required"
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

jq -n --argjson isMuted "$MUTED" '{isMuted: $isMuted}' \
  | bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/communications/conversations/$(printf '%s' "$CONVERSATION_REF" | jq -sRr @uri)/mute" \
      -H "Content-Type: application/json" \
      --data-stdin
