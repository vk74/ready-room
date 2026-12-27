#!/usr/bin/env bash
# version: 0.29.19
# Cancel one running process instance
# (POST /api/admin/app/processes/instances/:instanceId/cancel, ADM_PRS-SUC-024).
# File: admin-processes-instance-cancel.sh
#
# Changes in v0.29.19:
# - Initial script. Requires --confirm. The handler binds no request body.

set -euo pipefail

die() {
  echo "admin-processes-instance-cancel: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-instance-cancel.sh <instance_uuid> --confirm
       admin-processes-instance-cancel.sh --help

POST /api/admin/app/processes/instances/:instanceId/cancel
Success: 200 ADM_PRS-SUC-024
data.instance_id echoes the cancelled instance.

--confirm is required. Without it this script does not call the API.
The handler reads no JSON body and accepts no cancel reason.
Cancel requires can_operate_instances. The instance must be running.
A completed or cancelled instance is 409 ADM_PRS-ERR-013.
A missing or invalid instance UUID is 404 ADM_PRS-ERR-012.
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

INSTANCE_ID=""
CONFIRM=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --confirm)
      CONFIRM=1
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      if [[ -n "$INSTANCE_ID" ]]; then
        die "unexpected argument: $1"
      fi
      INSTANCE_ID="$(printf '%s' "$1" | xargs)"
      ;;
  esac
  shift
done

[[ -n "$INSTANCE_ID" ]] || die "instance_uuid is required"
require_uuid "instance_uuid" "$INSTANCE_ID"
[[ "$CONFIRM" -eq 1 ]] || die "refusing to cancel without --confirm"

printf '%s\n' "admin-processes-instance-cancel: warning: destructive — cancels running instance ${INSTANCE_ID} and its active tokens" >&2

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/app/processes/instances/${INSTANCE_ID}/cancel"
