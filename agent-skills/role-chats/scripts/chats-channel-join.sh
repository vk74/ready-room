#!/usr/bin/env bash
# version: 0.29.12
# Add a channel to the caller's personal shelf.
# File: chats-channel-join.sh
#
# Changes in v0.29.12:
# - Initial script: POST /api/communications/conversations/:conversationId/join.

set -euo pipefail

die() {
  printf '%s\n' "chats-channel-join: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-channel-join.sh <conversation_id>

POST /api/communications/conversations/:conversationId/join
Success: 200 COM-SUC-011
data is the conversation summary.

conversation_id is a UUID or a channel number ch-XXXXXX (any letter case).
Adds the channel to the personal shelf with last_read_at = NOW(), so older
history is not unread. An existing shelf row is left in place.
Joining does not create a watch. An archived channel is 409 COM-ERR-003.
A direct conversation is 409 COM-ERR-003. A channel the caller cannot read
is 403 COM-ERR-002.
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
[[ $# -eq 1 ]] || die "expected one conversation_id (see --help)"

set_conversation_ref "$1"
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

bash "$AUTH_REQUEST_SCRIPT" POST "/api/communications/conversations/$(printf '%s' "$CONVERSATION_REF" | jq -sRr @uri)/join"
