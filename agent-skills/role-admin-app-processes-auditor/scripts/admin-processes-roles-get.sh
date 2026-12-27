#!/usr/bin/env bash
# version: 0.29.19
# Fetch designer, operator, and viewer assignments (GET /api/admin/app/processes/:id/roles).
# File: admin-processes-roles-get.sh
#
# Changes in v0.29.19:
# - Initial script. Argument is the process UUID.

set -euo pipefail

die() {
  echo "admin-processes-roles-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-roles-get.sh <process_uuid>
       admin-processes-roles-get.sh --help

GET /api/admin/app/processes/:id/roles
Success: 200 ADM_PRS-SUC-043
data: process_id, designer, operator, viewer. Each bucket has users[] and groups[].
Requires CanReadProcess. A local denial is 403 AZN-ERR-403.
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

resolve_auth() {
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
      usage
      exit 0
      ;;
  esac
fi
[[ $# -eq 1 ]] || { usage >&2; exit 1; }

PROCESS_ID="$(printf '%s' "$1" | xargs)"
[[ -n "$PROCESS_ID" ]] || die "process_uuid must not be empty"
require_uuid "process_uuid" "$PROCESS_ID"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/app/processes/${PROCESS_ID}/roles"
