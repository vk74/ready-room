#!/usr/bin/env bash
# version: 0.29.12
# Create a bot account (POST /api/admin/org/bot).
# File: org-bot-create.sh
#
# Changes in v0.29.12:
# - Documents optional boolean is_staff. The body is still sent unchanged, so the key is not rejected.
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/bot from a JSON file or stdin.

set -euo pipefail

die() {
  echo "org-bot-create: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-bot-create.sh <payload.json>
       org-bot-create.sh -

POST /api/admin/org/bot
Success code: ADM_ORG-SUC-028
Permission: adminOrg:bots:create (stored key has no :all suffix)
Content-Type: application/json

Required JSON: username, display_name, accountable_user_name (a username, not a UUID).
Optional: description, account_status (default active), expires_at, answers, is_staff.
is_staff is a boolean. Omitted means false. true is allowed only when the
accountable user belongs to the system organization. Otherwise the server
returns HTTP 400 ADM_ORG-ERR-048. A staff bot is granted audience staff
Visibility on Communications channels, Knowledge Base, and Catalog.
The body is sent unchanged. This script does not reject is_staff.
The accountable user cannot be a bot. The new bot joins role.users.registered.
Its organization follows the accountable user. The script does not print the body.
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
if [[ $# -ne 1 ]]; then
  print_usage >&2
  die "pass a JSON file or - for stdin"
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
read_json_object "$1"
resolve_request

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/bot" \
  -H "Content-Type: application/json" \
  --data-binary @-
