#!/usr/bin/env bash
# version: 0.29.12
# Stop watching a channel or a channel thread.
# File: chats-subscriptions-remove.sh
#
# Changes in v0.29.12:
# - Initial script: DELETE /api/communications/subscriptions/:scopeType/:scopeId.

set -euo pipefail

die() {
  printf '%s\n' "chats-subscriptions-remove: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-subscriptions-remove.sh <channel|thread> <scope_uuid>

DELETE /api/communications/subscriptions/:scopeType/:scopeId
Success: 200 COM-SUC-018
data.removed is true.

scope_uuid is a UUID only. A channel number is not accepted.
channel uses the conversation id. thread uses the root message id.
A missing watch is still success. This does not remove the channel from the shelf.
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

uri_encode() {
  printf '%s' "$1" | jq -sRr @uri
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

bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/communications/subscriptions/$(uri_encode "$SCOPE_TYPE")/$(uri_encode "$SCOPE_ID")"
