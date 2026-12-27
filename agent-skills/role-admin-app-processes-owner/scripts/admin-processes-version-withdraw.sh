#!/usr/bin/env bash
# version: 0.29.19
# Withdraw a pending_approval process version
# (POST /api/admin/app/processes/versions/:versionId/withdraw, ADM_PRS-SUC-040).
# File: admin-processes-version-withdraw.sh
#
# Changes in v0.29.19:
# - Initial script. Requires --confirm. Withdraw retires the pending version.

set -euo pipefail

die() {
  echo "admin-processes-version-withdraw: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-version-withdraw.sh <version_uuid> --confirm
       admin-processes-version-withdraw.sh --help

POST /api/admin/app/processes/versions/:versionId/withdraw
Success: 200 ADM_PRS-SUC-040
data.version_id echoes the withdrawn version.

--confirm is required. Without it this script does not call the API.
The handler reads no JSON body. The version must be pending_approval
(otherwise 409 ADM_PRS-ERR-027). Withdraw requires can_manage_lifecycle.
The process owner, adminApp:processes:update:all, or a sysadmin may withdraw.
Withdraw supersedes the pending contract, cancels open Work approvals, and
sets the version status to retired. It does not return the version to draft.
Open a new draft with role-admin-app-processes-designer
admin-processes-draft-ensure.sh before submitting again.
A missing version is 404 ADM_PRS-ERR-006.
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
[[ "$CONFIRM" -eq 1 ]] || die "refusing to withdraw without --confirm"

printf '%s\n' "admin-processes-version-withdraw: warning — withdraws pending version ${VERSION_ID}, retires it, and cancels open contract approvals" >&2

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/app/processes/versions/${VERSION_ID}/withdraw"
