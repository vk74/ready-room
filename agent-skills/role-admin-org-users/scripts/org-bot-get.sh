#!/usr/bin/env bash
# version: 0.29.7
# Load one bot account (GET /api/admin/org/bot/<uuid>).
# File: org-bot-get.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/bot/<bot_uuid>.

set -euo pipefail

die() {
  echo "org-bot-get: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-bot-get.sh <bot_uuid>

GET /api/admin/org/bot/<bot_uuid>
Success code: ADM_ORG-SUC-030
Permission: adminOrg:bots:read (stored key adminOrg:bots:read:all)

Loads a bot. A standard or system id is 404 ADM_ORG-ERR-005.
data.bot includes accountable_user_name, is_privileged, form fields, and expires_at.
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
  die "expected one bot uuid"
fi

BOT_ID="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
is_uuid "$BOT_ID" || die "bot uuid must be a UUID"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_request
bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/bot/${BOT_ID}"
