#!/usr/bin/env bash
# version: 0.28.13
# Read a bot's outbound notification channel (NTF-SUC-005).
# File: notifications-bot-get.sh
#
# Changes in v0.28.13:
# - Initial script. Default route is the admin bot editor. --self-owner uses the accountable-user route.

set -euo pipefail

die() {
  echo "notifications-bot-get: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: notifications-bot-get.sh <bot_user_id> [--self-owner]

Default: GET /api/admin/org/bot/<bot_user_id>/notifications
         (adminOrg:bots:read).
--self-owner: GET /api/auth/bots/<bot_user_id>/notifications
         (standard account that is the bot's accountable user).
EOF
  exit 1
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

[[ $# -ge 1 ]] || usage
case "$1" in
  --help|-h) usage ;;
esac
BOT_ID="$(printf '%s' "$1" | xargs)"
shift
is_uuid "$BOT_ID" || die "bot user id must be a UUID"

SELF_OWNER="0"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage ;;
    --self-owner) SELF_OWNER="1" ;;
    *) die "unknown argument: $1" ;;
  esac
  shift
done

if [[ "$SELF_OWNER" == "1" ]]; then
  PATH_PART="/api/auth/bots/${BOT_ID}/notifications"
else
  PATH_PART="/api/admin/org/bot/${BOT_ID}/notifications"
fi

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET "$PATH_PART"
