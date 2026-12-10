#!/usr/bin/env bash
# version: 0.29.7
# List API key metadata for one bot. The secret is never included.
# File: org-bot-keys-list.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/bot/<bot_uuid>/keys (AKEY-SUC-001).

set -euo pipefail

die() {
  echo "org-bot-keys-list: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-bot-keys-list.sh <bot_uuid>

GET /api/admin/org/bot/<bot_uuid>/keys (success code AKEY-SUC-001).
Permission: adminOrg:apikeys:read:all.

Returns every key for that bot, newest created_at first. There is no page
query. data.total is the number of keys in data.keys. Each item has
bot_is_privileged. The secret is not returned.

A bot with zero keys still returns an empty keys array. is_privileged on the
bot profile is GET /api/admin/org/bot/<bot_uuid> in role-admin-org-users
(data.bot.is_privileged). A missing bot, or an id that is not a bot, is
ADM_ORG-ERR-005.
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
if [[ $# -ne 1 ]]; then
  print_usage >&2
  die "expected bot_uuid"
fi

BOT_ID="$(printf '%s' "$1" | xargs)"
BOT_ID="$(printf '%s' "$BOT_ID" | tr '[:upper:]' '[:lower:]')"
require_uuid "bot_uuid" "$BOT_ID"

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

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/bot/${BOT_ID}/keys"
