#!/usr/bin/env bash
# version: 0.29.19
# Pause the active process version
# (POST /api/admin/app/processes/versions/:versionId/pause, ADM_PRS-SUC-029).
# File: admin-processes-version-pause.sh
#
# Changes in v0.29.19:
# - Initial script. Requires --confirm. The handler binds no request body.

set -euo pipefail

die() {
  echo "admin-processes-version-pause: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-version-pause.sh <version_uuid> --confirm
       admin-processes-version-pause.sh --help

POST /api/admin/app/processes/versions/:versionId/pause
Success: 200 ADM_PRS-SUC-029
data is the process detail. The paused version stays current_version_id.

--confirm is required. Without it this script does not call the API.
The handler reads no JSON body. Only an active version can be paused
(otherwise 409 ADM_PRS-ERR-017). Pause requires can_manage_lifecycle.
A missing or invalid version UUID is 404 ADM_PRS-ERR-006.
A local denial is 403 AZN-ERR-403.
A paused process cannot start a new instance (409 ADM_PRS-ERR-011).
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

VERSION_ID=""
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
      if [[ -n "$VERSION_ID" ]]; then
        die "unexpected argument: $1"
      fi
      VERSION_ID="$(printf '%s' "$1" | xargs)"
      ;;
  esac
  shift
done

[[ -n "$VERSION_ID" ]] || die "version_uuid is required"
require_uuid "version_uuid" "$VERSION_ID"
[[ "$CONFIRM" -eq 1 ]] || die "refusing to pause without --confirm"

printf '%s\n' "admin-processes-version-pause: warning — pauses version ${VERSION_ID}; new instances cannot start until resume" >&2

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/app/processes/versions/${VERSION_ID}/pause"
