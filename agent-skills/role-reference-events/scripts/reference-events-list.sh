#!/usr/bin/env bash
# version: 0.29.19
# List events-library domains, objects, and event types.
# File: reference-events-list.sh
#
# Changes in v0.29.19:
# - Initial script: GET /api/reference/events/fetch-all (ADM_PRS-SUC-027).

set -euo pipefail

die() {
  printf '%s\n' "reference-events-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-events-list.sh

GET /api/reference/events/fetch-all
Success: 200 ADM_PRS-SUC-027
Access: any active standard account or bot (RequireActiveUser). No RBAC permission.

data.domains[], data.objects[], and data.event_types[] are snake_case.
The three arrays are empty when the library tables have no rows.
This route takes no query parameters.
EOF
}

resolve_auth() {
  local script_dir candidate
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${script_dir}/_lib/role-request.sh" "${script_dir}/../../role-basic/scripts/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

if [[ $# -gt 0 ]]; then
  die "unknown argument: $1"
fi

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET /api/reference/events/fetch-all
