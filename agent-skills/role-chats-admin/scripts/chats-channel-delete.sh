#!/usr/bin/env bash
# version: 0.29.12
# Permanently delete a standalone channel.
# File: chats-channel-delete.sh
#
# Changes in v0.29.12:
# - Initial script: DELETE /api/communications/conversations/:conversationId (COM-SUC-025).
# - Refuses to run unless --confirm is present.

set -euo pipefail

die() {
  printf '%s\n' "chats-channel-delete: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-channel-delete.sh <conversation_id> --confirm

DELETE /api/communications/conversations/:conversationId
Success: 200 COM-SUC-025
data.conversation_id is the channel UUID.

--confirm is required. Without it this script does not call the API.
The delete is permanent. It removes the channel, its messages, attachments,
subscriptions, notifications, mutes, and Visibility ACL rows.
This is not a shelf leave. To leave a shelf row, use role-chats
scripts/chats-member-remove.sh.

conversation_id is a UUID or a channel number ch-XXXXXX (any letter case).
A channel number is sent in lowercase.

Requires the owner or comms:channels:delete:all.
A missing channel is 404 COM-ERR-001.
A direct or group conversation is 409 COM-ERR-003.
A caller who is not the owner and lacks the permission is 403 COM-ERR-002.
The hub must be enabled (comms.module.enabled) and the caller needs
comms:module:access.
EOF
}

resolve_auth() {
  local script_dir candidate
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${script_dir}/_lib/role-request.sh" "${script_dir}/../../role-basic/scripts/role-request.sh"; do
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
    CONVERSATION_REF="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')"
    return 0
  fi
  if [[ "$raw" =~ ^[cC][hH]-[0-9a-zA-Z]{6}$ ]]; then
    CONVERSATION_REF="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')"
    return 0
  fi
  die "conversation id must be a UUID or a channel number ch-XXXXXX"
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

REF=""
CONFIRM=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --confirm)
      [[ "$CONFIRM" -eq 0 ]] || die "--confirm was given twice"
      CONFIRM=1
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      [[ -z "$REF" ]] || die "unexpected argument: $1"
      REF="$1"
      ;;
  esac
  shift
done

[[ -n "$REF" ]] || {
  usage >&2
  die "conversation_id is required"
}
if [[ "$CONFIRM" -eq 0 ]]; then
  die "refusing to delete without --confirm. This permanently deletes the channel, its messages, attachments, subscriptions, notifications, mutes, and Visibility ACL rows. Re-run: chats-channel-delete.sh <conversation_id> --confirm"
fi

set_conversation_ref "$REF"
resolve_auth

bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/communications/conversations/${CONVERSATION_REF}"
