#!/usr/bin/env bash
# version: 0.29.19
# Fetch a draft contract preview or a stored contract review
# (GET /api/admin/app/processes/versions/:versionId/contract).
# File: admin-processes-version-contract-get.sh
#
# Changes in v0.29.19:
# - Initial script. Argument is the version UUID.

set -euo pipefail

die() {
  echo "admin-processes-version-contract-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-version-contract-get.sh <version_uuid>
       admin-processes-version-contract-get.sh --help

GET /api/admin/app/processes/versions/:versionId/contract
Success: 200 ADM_PRS-SUC-039
data is ContractReviewView: process_id, process_code, process_name, version_id,
version_number, version_status, definition, diagram, contract_bounds,
optional bound_entity_labels, and contract.

For a draft version the server extracts a live preview. contract.status is "draft".
There is no mode field. Preview clauses start as pending; a self-approved clause
is status approved with approval_mode "self".
For pending_approval, active, paused, or retired stored versions the
server returns the stored contract and clause review state.
A missing stored contract is 404 ADM_PRS-ERR-025.
A caller who cannot read the process is 403 AZN-ERR-403.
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
bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/app/processes/versions/${VERSION_ID}/contract"
