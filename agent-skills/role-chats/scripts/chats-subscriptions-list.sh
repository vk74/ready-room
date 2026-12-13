#!/usr/bin/env bash
# version: 0.29.12
# List the caller's channel and thread watches.
# File: chats-subscriptions-list.sh
#
# Changes in v0.29.12:
# - Initial script: GET /api/communications/subscriptions.

set -euo pipefail

die() {
  printf '%s\n' "chats-subscriptions-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-subscriptions-list.sh

GET /api/communications/subscriptions
Success: 200 COM-SUC-016
data.subscriptions[]

Each row: id, scope_type (channel or thread), scope_id, conversation_id, title, created_at.
A channel watch uses the channel topic as title. A thread watch uses the root body,
or the topic when the body is blank.
Archived channels, deleted thread roots, and announcements thread watches are omitted.
A watch on a channel the caller can no longer read is omitted.
Watching a channel does not put it on the shelf.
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
bash "$AUTH_REQUEST_SCRIPT" GET "/api/communications/subscriptions"
