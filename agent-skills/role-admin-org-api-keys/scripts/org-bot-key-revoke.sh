#!/usr/bin/env bash
# version: 0.29.7
# Revoke one bot API key and invalidate that bot's active JWTs.
# File: org-bot-key-revoke.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/bot/<bot_uuid>/keys/<key_uuid>/revoke (AKEY-SUC-004).

set -euo pipefail

die() {
  echo "org-bot-key-revoke: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-bot-key-revoke.sh <bot_uuid> <key_uuid>

POST /api/admin/org/bot/<bot_uuid>/keys/<key_uuid>/revoke
Success code: AKEY-SUC-004
Permission: adminOrg:apikeys:revoke:all for a non-privileged bot.
A privileged bot requires adminOrg:apikeys:manage_privileged:all.
A bot in the active sysadmins group also requires the actor to be a sysadmins
member (AKEY-ERR-007).

No request body. The first revoke sets revoked_at, bumps the bot
token_version in that transaction, publishes users.bot.api_key_revoked, and
drops the L1 authz cache after commit. Every active JWT for that bot then
fails with AUT-ERR-401. Other still-active keys can exchange a new JWT.
Revoking a key that is already revoked is success and does not bump
token_version again. A missing key is AKEY-ERR-002.

The success envelope omits data. This does not delete the row. Delete of a
revoked or expired key is org-bot-key-delete.sh.
EOF
}

require_uuid() {
  local label="$1"
  local value="$2"
  case "$value" in
    [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F])
      ;;
    *)
      die "${label} must be a UUID"
      ;;
  esac
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi
if [[ $# -gt 0 ]]; then
  case "$1" in
    --help|-h) die "--help does not take other arguments" ;;
  esac
fi
if [[ $# -ne 2 ]]; then
  print_usage >&2
  die "expected bot_uuid and key_uuid"
fi

BOT_ID="$(printf '%s' "$1" | xargs)"
KEY_ID="$(printf '%s' "$2" | xargs)"
BOT_ID="$(printf '%s' "$BOT_ID" | tr '[:upper:]' '[:lower:]')"
KEY_ID="$(printf '%s' "$KEY_ID" | tr '[:upper:]' '[:lower:]')"
require_uuid "bot_uuid" "$BOT_ID"
require_uuid "key_uuid" "$KEY_ID"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
  for candidate in "${SCRIPT_DIR}/_lib/role-request.sh" "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"; do
    if [[ -f "$candidate" ]]; then
      AUTH_REQUEST_SCRIPT="$candidate"
      break
    fi
  done
fi
[[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"

bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/bot/${BOT_ID}/keys/${KEY_ID}/revoke"
