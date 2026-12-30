#!/usr/bin/env bash
# version: 0.29.20
# Reopen a resolved service request (POST /api/work/requests/:id/reopen).
# File: work-requests-reopen.sh
#
# Changes in v0.29.20:
# - Initial script: POST /api/work/requests/:id/reopen. Status becomes in_progress
#   and reopen_count increments. An open acceptance is WORK-ERR-010.

set -euo pipefail

die() {
  echo "work-requests-reopen: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: work-requests-reopen.sh <request_uuid>

Reopens a resolved request. Read can_reopen on GET /api/work/requests/:id first.
The caller must be the requester or the beneficiary and hold
work:requests:cancel:own. work:requests:cancel:all does not grant this action.
Success moves resolved to in_progress, increments reopen_count, and stamps
last_reopened_at. An open acceptance is 409 WORK-ERR-010. There is no stored
status named reopened. A fulfiller may also PATCH status in_progress from
resolved when can_execute_work is true.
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

trim() {
  printf '%s' "$1" | xargs
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

[[ $# -eq 1 ]] || usage
case "$1" in
  --help|-h) usage ;;
esac
REQUEST_ID="$(trim "$1")"
[[ -n "$REQUEST_ID" ]] || usage
is_uuid "$REQUEST_ID" || die "not a UUID: $REQUEST_ID"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" POST "/api/work/requests/${REQUEST_ID}/reopen"
