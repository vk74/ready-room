#!/usr/bin/env bash
# version: 0.29.19
# List externalActivity procedure catalog rows
# (GET /api/admin/app/processes/external-procedures/fetch-all).
# File: admin-processes-external-procedures-list.sh
#
# Changes in v0.29.19:
# - Initial script. The catalog has no query parameters.

set -euo pipefail

die() {
  echo "admin-processes-external-procedures-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-external-procedures-list.sh
       admin-processes-external-procedures-list.sh --help

GET /api/admin/app/processes/external-procedures/fetch-all
Success: 200 ADM_PRS-SUC-032
data.procedures[]: id, procedure_key, connector, resource, method, connector_name,
resource_name, name, description, input_schema, output_schema.
The route requires an active user. It does not require processes section access.
EOF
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
[[ $# -eq 0 ]] || { usage >&2; exit 1; }

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET /api/admin/app/processes/external-procedures/fetch-all
