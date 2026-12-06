#!/usr/bin/env bash
# version: 0.28.18
# Read Work module queue membership for the signed-in account.
# File: work-access-get.sh
#
# Changes in v0.28.18:
# - Initial script: GET /api/work/access (WORK-SUC-007).

set -euo pipefail

die() {
  echo "work-access-get: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: work-access-get.sh

GET /api/work/access. Success code WORK-SUC-007. Requires work:module:access.
Returns has_service_support_role, has_assigned_requests, has_manual_tasks,
has_approvals, and has_acceptances.
These flags are membership facts for the caller. They do not grant permissions.
has_service_support_role is true for a service owner, a technical owner, a
dispatcher, a support tier 1, 2, or 3 group member, or the owner of a group
that is currently assigned on a service request or a manual task.
The company head is not a membership fact.
EOF
  exit 1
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

case "${1:-}" in
  --help|-h) usage ;;
esac
[[ $# -eq 0 ]] || usage

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET /api/work/access
