#!/usr/bin/env bash
# version: 0.29.7
# Set the caller's mute flag on a direct space or channel.
# File: chats-conversation-mute.sh
#
# Changes in v0.29.7:
# - Initial script: PATCH /api/communications/conversations/:conversationId/mute.
# - Body is {"isMuted": true|false}. The flag is required so an omitted bool cannot unmute.

set -euo pipefail

die() {
  echo "chats-conversation-mute: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-conversation-mute.sh <conversation_id> --muted true|false

PATCH /api/communications/conversations/:conversationId/mute
Body: {"isMuted": true} or {"isMuted": false}
Success: 200 COM-SUC-011
data.conversation_id and data.is_muted echo the stored flag.

conversation_id is a UUID. --muted is required.
true mutes. false unmutes. A bare positional true or false is not accepted.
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

if [[ $# -lt 1 ]]; then
  die "conversation_id is required (see --help)"
fi
case "$1" in
  --help|-h)
    usage
    exit 0
    ;;
esac

CONVERSATION_ID="$(trim "$1")"
shift
is_uuid "$CONVERSATION_ID" || die "not a UUID: $CONVERSATION_ID"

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
  | bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/communications/conversations/${CONVERSATION_ID}/mute" \
      -H "Content-Type: application/json" \
      --data-stdin
