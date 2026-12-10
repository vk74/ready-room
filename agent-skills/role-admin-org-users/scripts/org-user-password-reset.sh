#!/usr/bin/env bash
# version: 0.29.7
# Reset a standard-account password (POST /api/core/users/admin-change-password).
# File: org-user-password-reset.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/core/users/admin-change-password from a JSON file or stdin.
# - The password is never a command argument and is never printed.

set -euo pipefail

die() {
  echo "org-user-password-reset: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-user-password-reset.sh <payload.json>
       org-user-password-reset.sh -

POST /api/core/users/admin-change-password
Success code: PWD-SUC-001 (data is omitted)
Permission: adminOrg:users:reset_password (stored key adminOrg:users:reset_password:all)
Content-Type: application/json

Body is camelCase: {"uuid":"<user uuid>","newPassword":"<secret>"}
Pass the JSON file or - for stdin. Do not pass the password as a shell
argument. This script never prints newPassword.

A bot target is 403 PWD-ERR-403. A system account is PWD-ERR-403 unless the
actor is in the sysadmins group. A password that fails policy is VAL-ERR-001.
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

# Confirm uuid and a non-empty newPassword without echoing the secret.
validate_password_payload() {
  printf '%s' "$PAYLOAD" | jq -e '
    type == "object"
    and (.uuid | type == "string" and test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$"))
    and (.newPassword | type == "string" and length > 0)
  ' >/dev/null 2>&1 || die "payload must be a JSON object with uuid (a UUID) and newPassword (a non-empty string)"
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
  die "pass a JSON file or - for stdin. Do not pass the password as an argument."
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ "$1" == "-" ]]; then
  PAYLOAD="$(cat)"
elif [[ -f "$1" ]]; then
  PAYLOAD="$(cat -- "$1")"
else
  die "pass a JSON file or - for stdin. Do not pass the password as an argument."
fi
[[ -n "$PAYLOAD" ]] || die "payload is empty"
validate_password_payload
resolve_request

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/core/users/admin-change-password" \
  -H "Content-Type: application/json" \
  --data-binary @-
