#!/usr/bin/env bash
# version: 0.29.7
# Read the staff-tree root and the system organization (GET /api/admin/org/users/manager-root).
# File: org-users-manager-root-get.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/users/manager-root.

set -euo pipefail

die() {
  echo "org-users-manager-root-get: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-users-manager-root-get.sh

GET /api/admin/org/users/manager-root
Success code: ADM_ORG-SUC-012
Permission: adminOrg:users:read (stored key adminOrg:users:read:all)

data.root is the standard staff account with no manager, or null.
data.system_organization is {org_id, org_name}, or null.
This script does not transfer the hierarchy root.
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

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi
if [[ $# -ne 0 ]]; then
  die "this script takes no arguments"
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_request
bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/users/manager-root"
