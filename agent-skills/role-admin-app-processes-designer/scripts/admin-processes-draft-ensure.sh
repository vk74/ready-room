#!/usr/bin/env bash
# version: 0.29.19
# Open or return the draft version of a process
# (POST /api/admin/app/processes/:id/draft).
# File: admin-processes-draft-ensure.sh
#
# Changes in v0.29.19:
# - Initial script. Argument is the process UUID.

set -euo pipefail

die() {
  echo "admin-processes-draft-ensure: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-draft-ensure.sh <process_uuid>
       admin-processes-draft-ensure.sh --help

POST /api/admin/app/processes/:id/draft
Success: 200 ADM_PRS-SUC-018
data: draft_version_id, versions (newest first).
If a draft already exists, the server returns it unchanged.
If no draft exists, the server creates version max+1:
- when current_version_id is set, the new draft clones that version's
  definition, diagram, and contract_bounds;
- when current_version_id is null, the new draft is the start-to-end
  skeleton with diagram {} and contract_bounds {}.
The clone source is current_version_id, not the newest version by number.
Requires can_edit_draft. A denial is 403 AZN-ERR-403.
A missing or invalid UUID is 404 ADM_PRS-ERR-006.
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
bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/app/processes/${PROCESS_ID}/draft"
