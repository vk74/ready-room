#!/usr/bin/env bash
# version: 0.29.19
# Resume the paused current process version
# (POST /api/admin/app/processes/versions/:versionId/resume, ADM_PRS-SUC-020).
# File: admin-processes-version-resume.sh
#
# Changes in v0.29.19:
# - Initial script. Resume requires an active approved execution contract.

set -euo pipefail

die() {
  echo "admin-processes-version-resume: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-version-resume.sh <version_uuid>
       admin-processes-version-resume.sh --help

POST /api/admin/app/processes/versions/:versionId/resume
Success: 200 ADM_PRS-SUC-020
data is the process detail.

The handler reads no JSON body. Resume requires can_manage_lifecycle.
The version must be paused and must still be current_version_id
(otherwise 409 ADM_PRS-ERR-017). The definition must still pass publish
validation (otherwise 400 ADM_PRS-ERR-008).
Resume also requires an active approved contract. A paused version whose
contract is missing, revoked, rejected, or otherwise not active is
409 ADM_PRS-ERR-026. Re-approve or publish a new draft; do not retry resume
until the contract is active again.
A missing or invalid version UUID is 404 ADM_PRS-ERR-006.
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

VERSION_ID="$(printf '%s' "$1" | xargs)"
[[ -n "$VERSION_ID" ]] || die "version_uuid must not be empty"
require_uuid "version_uuid" "$VERSION_ID"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/app/processes/versions/${VERSION_ID}/resume"
