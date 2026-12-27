#!/usr/bin/env bash
# version: 0.29.19
# Delete every instance of one process
# (DELETE /api/admin/app/processes/:id/instances, ADM_PRS-SUC-035).
# File: admin-processes-instances-delete-all.sh
#
# Changes in v0.29.19:
# - Initial script. Requires --confirm-delete-all.
# - Running instances are cancelled, then every instance is deleted.

set -euo pipefail

die() {
  echo "admin-processes-instances-delete-all: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-instances-delete-all.sh <process_uuid> --confirm-delete-all
       admin-processes-instances-delete-all.sh --help

DELETE /api/admin/app/processes/:id/instances
Success: 200 ADM_PRS-SUC-035
data.deleted_count is the number of deleted rows. meta.count matches.
Zero instances is a successful delete of nothing.

--confirm-delete-all is required. Without it this script does not call the API.
The handler reads no JSON body. The route requires
adminApp:processes:delete:all. The process row is locked first, then every
instance. Running instances are cancelled, then every instance of the
process is deleted, including completed and cancelled rows.
A missing process is 404 ADM_PRS-ERR-006. A lock conflict is
409 ADM_PRS-ERR-022. A cancel failure is 409 ADM_PRS-ERR-021.
Related records block with 409 ADM_PRS-ERR-023.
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
    --confirm-delete-all)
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
[[ "$CONFIRM" -eq 1 ]] || die "refusing to delete every instance without --confirm-delete-all"

printf '%s\n' "admin-processes-instances-delete-all: warning: destructive — cancels running instances and deletes every instance of process ${PROCESS_ID}" >&2

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/admin/app/processes/${PROCESS_ID}/instances"
