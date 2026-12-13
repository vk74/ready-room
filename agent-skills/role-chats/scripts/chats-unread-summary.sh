#!/usr/bin/env bash
# version: 0.29.12
# Count unread top-level direct and channel messages.
# File: chats-unread-summary.sh
#
# Changes in v0.29.12:
# - Initial script: GET /api/communications/unread-summary.

set -euo pipefail

die() {
  printf '%s\n' "chats-unread-summary: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-unread-summary.sh

GET /api/communications/unread-summary
Success: 200 COM-SUC-019

data.unread_count
data.direct_unread
data.channel_unread

Counts unread top-level messages on the caller's shelf. The caller's own
messages and thread replies are not counted. Muted rows in
app.user_notification_mutes are excluded. Archived conversations are excluded.
A channel the caller can no longer read is excluded. Entity chats are excluded.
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

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET "/api/communications/unread-summary"
