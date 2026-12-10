#!/usr/bin/env bash
# version: 0.29.7
# Load one standard or system account (GET /api/admin/org/user/<uuid>).
# File: org-user-get.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/user/<user_uuid>.

set -euo pipefail

die() {
  echo "org-user-get: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-user-get.sh <user_uuid>

GET /api/admin/org/user/<user_uuid>
Success code: ADM_ORG-SUC-012
Permission: adminOrg:users:read (stored key adminOrg:users:read:all)

Loads a standard or system account. A bot id is 404 ADM_ORG-ERR-005.
data.user includes profile, organization, manager, form, and expires_at.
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
  die "expected one user uuid"
fi

USER_ID="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
is_uuid "$USER_ID" || die "user uuid must be a UUID"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_request
bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/user/${USER_ID}"
