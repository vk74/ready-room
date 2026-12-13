#!/usr/bin/env bash
# version: 0.29.12
# Update one bot account (PUT /api/admin/org/bot/<uuid>).
# File: org-bot-update.sh
#
# Changes in v0.29.12:
# - Documents optional boolean is_staff. The body is still sent unchanged, so the key is not rejected.
#
# Changes in v0.29.7:
# - Initial script: PUT /api/admin/org/bot/<bot_uuid> from a JSON file or stdin.
# - Sends the body unchanged so an omitted expires_at stays omitted and JSON null stays null.

set -euo pipefail

die() {
  echo "org-bot-update: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-bot-update.sh <bot_uuid> <payload.json>
       org-bot-update.sh <bot_uuid> -

PUT /api/admin/org/bot/<bot_uuid>
Success code: ADM_ORG-SUC-029 (data is omitted)
Permission: adminOrg:bots:update or adminOrg:bots:manage_status
Content-Type: application/json

Partial update. An empty object is ADM_ORG-ERR-001.
expires_at: omitted preserves, JSON null clears, a timestamp sets.
Optional is_staff is a boolean. Omitted leaves the stored flag. false clears it.
true is allowed only when the bot's organization is the system organization
(the accountable user's organization). Otherwise HTTP 400 ADM_ORG-ERR-048.
Moving the accountable user out of the system organization without sending
is_staff true lets the database clear the flag. is_staff needs bots:update.
The body is sent unchanged. This script does not reject is_staff.
accountable_user_name is a username and cannot name a bot.
Status-only bodies are allowed with bots:manage_status. Other fields need bots:update.
There is no organization_id on this body. The script does not print the body.
EOF
}

# Locate role-request.sh: REQUEST_SCRIPT, vendored _lib, then the monorepo role-basic copy.
resolve_request() {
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
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

# Read a JSON object from a file path or from stdin when the source is "-".
read_json_object() {
  local src="$1"
  if [[ "$src" == "-" ]]; then
    PAYLOAD="$(cat)"
  else
    [[ -f "$src" ]] || die "payload file not found: ${src}"
    PAYLOAD="$(cat -- "$src")"
  fi
  [[ -n "$PAYLOAD" ]] || die "payload is empty"
  printf '%s' "$PAYLOAD" | jq -e 'type == "object"' >/dev/null 2>&1 || die "payload must be a JSON object"
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi
if [[ $# -ne 2 ]]; then
  print_usage >&2
  die "expected <bot_uuid> and a JSON file or -"
fi
case "$1" in
  --help|-h) die "--help does not take other arguments" ;;
esac

BOT_ID="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
is_uuid "$BOT_ID" || die "bot uuid must be a UUID"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
read_json_object "$2"
resolve_request

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/admin/org/bot/${BOT_ID}" \
  -H "Content-Type: application/json" \
  --data-binary @-
