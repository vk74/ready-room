#!/usr/bin/env bash
# version: 0.29.12
# Delete one discussion message. An optional reason is sent only when it is non-empty.
# File: chat-message-delete.sh
#
# Changes in v0.29.12:
# - Optional --reason sends {"reason":"..."} for a channel moderation delete.
# - A call with only the message id still sends no body.
# - --help prints usage and exits 0.
#
# Changes in v0.28.13:
# - Moved into role-basic. Resolves role-request.sh from REQUEST_SCRIPT, this directory, then scripts/_lib.
#
# Changes in v0.28.3:
# - Initial script: DELETE /api/communications/messages/:id.

set -euo pipefail

die() {
  echo "chat-message-delete: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chat-message-delete.sh <message_uuid> [--reason "<text>"]
       chat-message-delete.sh --help

DELETE /api/communications/messages/:messageId
Success: 200 COM-SUC-004

A call with only the message id sends no body.
--reason, when the text is non-empty after trimming, sends {"reason":"..."}
with Content-Type application/json. The reason is at most 300 characters.
The server stores it when a channel owner, or a moderator with
comms:channels:moderate:all, deletes another member's message and
channel.moderation.enabled is true. That row's meta then includes
moderated, moderated_by, moderated_at, and moderation_reason.
A reason on the author's own delete is not stored.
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

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

MESSAGE_ID=""
REASON=""
REASON_SET=0

if [[ $# -eq 0 ]]; then
  usage >&2
  exit 1
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --reason)
      [[ "$REASON_SET" -eq 0 ]] || die "--reason was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --reason"
      REASON="$(trim_text "$1")"
      REASON_SET=1
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      [[ -z "$MESSAGE_ID" ]] || die "unexpected argument: $1"
      MESSAGE_ID="$(trim "$1")"
      ;;
  esac
  shift
done

[[ -n "$MESSAGE_ID" ]] || die "message id is required (see --help)"
is_uuid "$MESSAGE_ID" || die "not a UUID: $MESSAGE_ID"

if [[ -n "$REASON" ]]; then
  command -v jq >/dev/null 2>&1 || die "required command not found: jq"
  jq -ne --arg reason "$REASON" '($reason | length) <= 300' >/dev/null \
    || die "reason must be at most 300 characters"
fi

resolve_auth
if [[ -z "$REASON" ]]; then
  bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/communications/messages/${MESSAGE_ID}"
  exit 0
fi

jq -cn --arg reason "$REASON" '{reason: $reason}' \
  | bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/communications/messages/${MESSAGE_ID}" \
    -H "Content-Type: application/json" \
    --data-stdin
