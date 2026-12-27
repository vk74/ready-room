#!/usr/bin/env bash
# version: 0.29.19
# Discard a draft process version
# (DELETE /api/admin/app/processes/versions/:versionId).
# File: admin-processes-draft-discard.sh
#
# Changes in v0.29.19:
# - Initial script. Requires --confirm before the DELETE.

set -euo pipefail

die() {
  echo "admin-processes-draft-discard: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-draft-discard.sh <version_uuid> --confirm
       admin-processes-draft-discard.sh --help

DELETE /api/admin/app/processes/versions/:versionId
Success: 200 ADM_PRS-SUC-021
data: process_id, versions.
--confirm is required. The script prints a stderr warning before the request.
A missing version or a version that is not draft is 409 ADM_PRS-ERR-007.
Requires can_edit_draft. A denial is 403 AZN-ERR-403.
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

if [[ $# -ge 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi
[[ $# -ge 1 ]] || { usage >&2; exit 1; }

VERSION_ID="$(printf '%s' "$1" | xargs)"
shift
[[ -n "$VERSION_ID" ]] || die "version_uuid must not be empty"
require_uuid "version_uuid" "$VERSION_ID"

CONFIRM=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --confirm)
      CONFIRM="1"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$CONFIRM" ]] || die "refusing to discard without --confirm"

resolve_auth
echo "admin-processes-draft-discard: warning: destructive — deletes draft version ${VERSION_ID}. A non-draft version is refused with ADM_PRS-ERR-007." >&2
bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/admin/app/processes/versions/${VERSION_ID}"
