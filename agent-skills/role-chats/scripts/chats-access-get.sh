#!/usr/bin/env bash
# version: 0.29.12
# Read the caller's channel create and customize flags.
# File: chats-access-get.sh
#
# Changes in v0.29.12:
# - Initial script: GET /api/communications/access.

set -euo pipefail

die() {
  printf '%s\n' "chats-access-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-access-get.sh

GET /api/communications/access
Success: 200 COM-SUC-023

data.can_create_channel
data.can_create_announcement_channel
data.can_customize_channel_access

No query and no body. Creating a channel is role-chats-admin.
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
bash "$AUTH_REQUEST_SCRIPT" GET "/api/communications/access"
