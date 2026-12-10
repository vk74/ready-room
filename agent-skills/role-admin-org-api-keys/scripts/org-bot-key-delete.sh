#!/usr/bin/env bash
# version: 0.29.7
# Permanently delete a revoked or expired bot API key.
# File: org-bot-key-delete.sh
#
# Changes in v0.29.7:
# - Initial script: DELETE /api/admin/org/bot/<bot_uuid>/keys/<key_uuid> (AKEY-SUC-005).
# - --help states that an active key is refused with AKEY-ERR-006 and that the row is removed permanently.

set -euo pipefail

die() {
  echo "org-bot-key-delete: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-bot-key-delete.sh <bot_uuid> <key_uuid>

WARNING: This permanently deletes the key row. There is no undo.
Only a revoked or expired key can be deleted. An active key is HTTP 409
AKEY-ERR-006. Revoke it first with org-bot-key-revoke.sh, or wait until it
expires. A missing key is AKEY-ERR-002.

DELETE /api/admin/org/bot/<bot_uuid>/keys/<key_uuid>
Success code: AKEY-SUC-005
Permission: adminOrg:apikeys:revoke:all for a non-privileged bot.
A privileged bot requires adminOrg:apikeys:manage_privileged:all.
A bot in the active sysadmins group also requires the actor to be a sysadmins
member (AKEY-ERR-007).

No request body. Delete does not bump token_version. It drops the L1 authz
cache after commit and publishes users.bot.api_key_deleted. The success
envelope omits data. Confirm the key id with org-bot-keys-list.sh first.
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

echo "org-bot-key-delete: permanent delete of a revoked or expired key. An active key returns AKEY-ERR-006." >&2

bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/admin/org/bot/${BOT_ID}/keys/${KEY_ID}"
