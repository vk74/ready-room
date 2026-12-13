#!/usr/bin/env bash
# version: 0.29.12
# Watch a channel or a channel thread.
# File: chats-subscriptions-add.sh
#
# Changes in v0.29.12:
# - Initial script: POST /api/communications/subscriptions.

set -euo pipefail

die() {
  printf '%s\n' "chats-subscriptions-add: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-subscriptions-add.sh <channel|thread> <scope_uuid>

POST /api/communications/subscriptions
Body: {"scopeType":"channel"|"thread","scopeId":"<uuid>"}
Success: 200 COM-SUC-017
data.scope_type, data.scope_id, data.conversation_id, data.subscribed.

scope_uuid is a UUID only. A channel number is not accepted.
channel watches the conversation id. thread watches the root message id.
Watching a channel does not add it to the shelf, and it clears any conversation
mute on that channel. A thread watch does not clear a mute.
An archived channel is 409 COM-ERR-003. A thread watch on announcements is
400 VAL-ERR-001. The caller must be able to read the channel.
Adding the same watch again is success.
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

if [[ $# -lt 1 ]]; then
  die "scope type is required (see --help)"
fi
case "$1" in
  --help|-h)
    usage
    exit 0
    ;;
esac
[[ $# -eq 2 ]] || die "expected <channel|thread> <scope_uuid> (see --help)"

SCOPE_TYPE="$(printf '%s' "$(trim_text "$1")" | tr '[:upper:]' '[:lower:]')"
case "$SCOPE_TYPE" in
  channel|thread) ;;
  *) die "scope type must be channel or thread" ;;
esac
SCOPE_ID="$(trim_text "$2")"
is_uuid "$SCOPE_ID" || die "scope id must be a UUID, not a channel number: $SCOPE_ID"
is_nil_uuid "$SCOPE_ID" && die "scope id must be a UUID, not a channel number: $SCOPE_ID"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

jq -n --arg scopeType "$SCOPE_TYPE" --arg scopeId "$SCOPE_ID" '{scopeType: $scopeType, scopeId: $scopeId}' \
  | bash "$AUTH_REQUEST_SCRIPT" POST "/api/communications/subscriptions" \
      -H "Content-Type: application/json" \
      --data-stdin
