#!/usr/bin/env bash
# version: 0.29.19
# Fetch one process instance (GET /api/admin/app/processes/instances/:instanceId).
# File: admin-processes-instance-get.sh
#
# Changes in v0.29.19:
# - Initial script. Argument is the instance UUID.

set -euo pipefail

die() {
  echo "admin-processes-instance-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-instance-get.sh <instance_uuid>
       admin-processes-instance-get.sh --help

GET /api/admin/app/processes/instances/:instanceId
Success: 200 ADM_PRS-SUC-023
data includes tokens, redacted context, started_by_user, and resolved_assignees.
Requires CanReadInstances. A local viewer gets 403 AZN-ERR-403 because
can_read_instances is false.
A missing or invalid UUID is 404 ADM_PRS-ERR-012.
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

INSTANCE_ID="$(printf '%s' "$1" | xargs)"
[[ -n "$INSTANCE_ID" ]] || die "instance_uuid must not be empty"
require_uuid "instance_uuid" "$INSTANCE_ID"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/app/processes/instances/${INSTANCE_ID}"
