#!/usr/bin/env bash
# version: 0.29.7
# Open or create a 1:1 direct conversation with one user.
# File: chats-direct-open.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/communications/conversations/direct.

set -euo pipefail

die() {
  echo "chats-direct-open: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-direct-open.sh <target_user_id>

POST /api/communications/conversations/direct
Body: {"targetUserId":"<uuid>"}
Success code: COM-SUC-009
HTTP 201 when the 1:1 is created. HTTP 200 when that pair already exists.
data is the conversation summary. The conversation id is .data.id.

target_user_id is a UUID and must not be the caller.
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

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi
[[ $# -eq 1 ]] || die "expected one target_user_id (see --help)"

TARGET_USER_ID="$(trim "$1")"
is_uuid "$TARGET_USER_ID" || die "not a UUID: $TARGET_USER_ID"
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

jq -n --arg targetUserId "$TARGET_USER_ID" '{targetUserId: $targetUserId}' \
  | bash "$AUTH_REQUEST_SCRIPT" POST "/api/communications/conversations/direct" \
      -H "Content-Type: application/json" \
      --data-stdin
