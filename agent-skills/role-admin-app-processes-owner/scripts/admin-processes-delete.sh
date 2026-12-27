#!/usr/bin/env bash
# version: 0.29.19
# Delete one process that has zero instances
# (DELETE /api/admin/app/processes/:id, ADM_PRS-SUC-017).
# File: admin-processes-delete.sh
#
# Changes in v0.29.19:
# - Initial script. Requires --confirm.
# - Owner can_delete is limited to a never-published process.

set -euo pipefail

die() {
  echo "admin-processes-delete: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-delete.sh <process_uuid> --confirm
       admin-processes-delete.sh --help

DELETE /api/admin/app/processes/:id
Success: 200 ADM_PRS-SUC-017
data.id and data.name echo the deleted process.

--confirm is required. Without it this script does not call the API.
can_delete is adminApp:processes:delete:all, or the owner of a
never-published process (no current version, no non-draft version, no
instances). A process that still has instances is 409 ADM_PRS-ERR-010
with meta name, count, and runningCount. Delete those instances first
with role-admin-app-processes-admin. A local denial is 403 AZN-ERR-403.
A missing or invalid process UUID is 404 ADM_PRS-ERR-006.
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

PROCESS_ID=""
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
      if [[ -n "$PROCESS_ID" ]]; then
        die "unexpected argument: $1"
      fi
      PROCESS_ID="$(printf '%s' "$1" | xargs)"
      ;;
  esac
  shift
done

[[ -n "$PROCESS_ID" ]] || die "process_uuid is required"
require_uuid "process_uuid" "$PROCESS_ID"
[[ "$CONFIRM" -eq 1 ]] || die "refusing to delete without --confirm"

printf '%s\n' "admin-processes-delete: warning: destructive — deletes process ${PROCESS_ID} when it has zero instances" >&2

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/admin/app/processes/${PROCESS_ID}"
