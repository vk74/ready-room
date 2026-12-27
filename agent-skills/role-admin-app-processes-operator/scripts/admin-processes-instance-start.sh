#!/usr/bin/env bash
# version: 0.29.19
# Start one process instance on the current active version
# (POST /api/admin/app/processes/:id/instances, ADM_PRS-SUC-022).
# File: admin-processes-instance-start.sh
#
# Changes in v0.29.19:
# - Initial script. The handler binds no request body. Success data is instance_id.

set -euo pipefail

die() {
  echo "admin-processes-instance-start: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-instance-start.sh <process_uuid>
       admin-processes-instance-start.sh --help

POST /api/admin/app/processes/:id/instances
Success: 200 ADM_PRS-SUC-022
data.instance_id is the new instance UUID.

The handler reads no JSON body. Do not send context or initialContext.
Start requires can_operate_instances: adminApp:processes:update:all, the
process owner, or a staff local operator. The current version must be
active. A missing active version is 409 ADM_PRS-ERR-011.
A missing or invalid process UUID is 404 ADM_PRS-ERR-006.
A local denial is 403 AZN-ERR-403.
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
bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/app/processes/${PROCESS_ID}/instances"
