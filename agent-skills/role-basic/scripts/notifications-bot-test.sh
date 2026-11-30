#!/usr/bin/env bash
# version: 0.28.13
# Send a bot webhook test or read its delivery status (NTF-SUC-007 / NTF-SUC-008).
# File: notifications-bot-test.sh
#
# Changes in v0.28.13:
# - Initial script. Without --status, POST send-test. With --status, GET test-status.

set -euo pipefail

die() {
  echo "notifications-bot-test: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: notifications-bot-test.sh <bot_user_id> [--status <idempotency_key>] [--self-owner]

Without --status: POST .../notifications/send-test (NTF-SUC-007, data.idempotency_key).
With --status: GET .../notifications/test-status?idempotencyKey=... (NTF-SUC-008).
Default route prefix is /api/admin/org/bot/<id> (adminOrg:bots:update for send, adminOrg:bots:read for status).
--self-owner uses /api/auth/bots/<id>.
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

STATUS_KEY=""
SELF_OWNER=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage ;;
    --status)
      shift
      [[ $# -gt 0 ]] || die "missing value after --status"
      STATUS_KEY="$1"
      ;;
    --self-owner) SELF_OWNER=1 ;;
    *) die "unknown argument: $1" ;;
  esac
  shift
done

if [[ "$SELF_OWNER" -eq 1 ]]; then
  PREFIX="/api/auth/bots/${BOT_ID}/notifications"
else
  PREFIX="/api/admin/org/bot/${BOT_ID}/notifications"
fi

resolve_auth
if [[ -n "$STATUS_KEY" ]]; then
  bash "$AUTH_REQUEST_SCRIPT" GET "${PREFIX}/test-status" \
    --get --data-urlencode "idempotencyKey=${STATUS_KEY}"
else
  bash "$AUTH_REQUEST_SCRIPT" POST "${PREFIX}/send-test"
fi
