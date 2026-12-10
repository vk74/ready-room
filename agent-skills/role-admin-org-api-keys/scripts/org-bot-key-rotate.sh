#!/usr/bin/env bash
# version: 0.29.7
# Rotate one bot API key. The server copies the existing name and ignores any body.
# File: org-bot-key-rotate.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/bot/<bot_uuid>/keys/<key_uuid>/rotate (AKEY-SUC-003).
# - Sends no body. RotateBotKey does not bind one: it copies the stored name and applies the default lifetime.
# - Refuses --name, --expires-at, and --payload so a caller cannot think those fields were applied.

set -euo pipefail

die() {
  echo "org-bot-key-rotate: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-bot-key-rotate.sh <bot_uuid> <key_uuid>

POST /api/admin/org/bot/<bot_uuid>/keys/<key_uuid>/rotate
Success code: AKEY-SUC-003
Permission: adminOrg:apikeys:create:all for a non-privileged bot.
A privileged bot requires adminOrg:apikeys:manage_privileged:all.
A bot in the active sysadmins group also requires the actor to be a sysadmins
member (AKEY-ERR-007).

RotateBotKey does not read a request body. The replacement keeps the existing
key's name. Expiry is the default lifetime (Application.Security.ApiKeys
default.key.lifetime.days, seeded 90), clamped to max.key.lifetime.days
(seeded 365). --name, --expires-at, and --payload are refused. This script
sends no body.

The named key is revoked when it is still active, then a new key is inserted.
An already-revoked key is still replaced. Rotate does not check
max.active.keys.per.bot (AKEY-ERR-003 applies to issue, not rotate).
After commit the server bumps the bot token_version and drops the L1 authz
cache, which invalidates every active JWT for that bot. A missing key is
AKEY-ERR-002.

data.token (bkey_...) is returned once on the new key. Do not log it, write
it to a file, or paste it into chat. data.key.id is the new key, not the
key you passed.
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

BOT_ID=""
KEY_ID=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --name|--expires-at|--payload)
      die "rotate does not read a body. The server copies the existing key name and applies the default lifetime. Do not pass --name, --expires-at, or --payload."
      ;;
    -*)
      die "unknown argument: $1"
      ;;
    *)
      if [[ -z "$BOT_ID" ]]; then
        BOT_ID="$(printf '%s' "$1" | xargs)"
        BOT_ID="$(printf '%s' "$BOT_ID" | tr '[:upper:]' '[:lower:]')"
      elif [[ -z "$KEY_ID" ]]; then
        KEY_ID="$(printf '%s' "$1" | xargs)"
        KEY_ID="$(printf '%s' "$KEY_ID" | tr '[:upper:]' '[:lower:]')"
      else
        die "unexpected argument: $1"
      fi
      ;;
  esac
  shift
done

[[ -n "$BOT_ID" && -n "$KEY_ID" ]] || {
  print_usage >&2
  die "expected bot_uuid and key_uuid"
}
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

echo "org-bot-key-rotate: data.token is returned once. Do not log it, write it to a file, or paste it into chat." >&2
echo "org-bot-key-rotate: the new key keeps the previous name and uses the default lifetime. This call sends no body." >&2

bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/bot/${BOT_ID}/keys/${KEY_ID}/rotate"
