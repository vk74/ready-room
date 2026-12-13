#!/usr/bin/env bash
# version: 0.29.12
# Transfer ownership of a standalone channel.
# File: chats-channel-change-owner.sh
#
# Changes in v0.29.12:
# - Initial script: POST /api/communications/conversations/:conversationId/change-owner (COM-SUC-024).

set -euo pipefail

die() {
  printf '%s\n' "chats-channel-change-owner: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-channel-change-owner.sh <conversation_id> <new_owner_uuid>

POST /api/communications/conversations/:conversationId/change-owner
Success: 200 COM-SUC-024
Body: {"newOwnerId":"<uuid>"}
data is the channel summary. The owner is .data.owner_user_id.

conversation_id is a UUID or a channel number ch-XXXXXX (any letter case).
A channel number is sent in lowercase. new_owner_uuid must be a non-nil UUID.

Requires the current owner or comms:channels:change_owner:all.
The new owner must be an active account that holds comms:module:access.
Otherwise the response is 400 COM-ERR-400-OWNER-NO-ACCESS.
This call does not add the new owner to the shelf. Join stays in
role-chats scripts/chats-channel-join.sh.
A direct or group conversation is 409 COM-ERR-003.
A missing channel is 404 COM-ERR-001.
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

require_owner() {
  local raw
  raw="$(trim_text "$1")"
  is_uuid "$raw" || die "new owner must be a non-nil UUID"
  is_nil_uuid "$raw" && die "new owner must be a non-nil UUID"
  NEW_OWNER="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')"
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi
if [[ $# -gt 0 ]]; then
  case "$1" in
    --help|-h) die "--help does not take other arguments" ;;
  esac
fi
if [[ $# -ne 2 ]]; then
  usage >&2
  die "expected conversation_id and new_owner_uuid"
fi

set_conversation_ref "$1"
require_owner "$2"
resolve_auth

printf '%s' "{\"newOwnerId\":\"${NEW_OWNER}\"}" | bash "$AUTH_REQUEST_SCRIPT" \
  POST "/api/communications/conversations/${CONVERSATION_REF}/change-owner" \
  -H "Content-Type: application/json" \
  --data-stdin
