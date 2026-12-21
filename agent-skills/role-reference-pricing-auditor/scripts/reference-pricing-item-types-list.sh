#!/usr/bin/env bash
# version: 0.29.18
# List active price-list item types (GET /api/reference/pricing/item-types).
# File: reference-pricing-item-types-list.sh
#
# Changes in v0.29.18:
# - Initial script: GET /api/reference/pricing/item-types via role-request.sh.

set -euo pipefail

die() {
  echo "reference-pricing-item-types-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-pricing-item-types-list.sh

GET /api/reference/pricing/item-types
Success: 200 ADM_PRC-SUC-009
data.types[]: type_code, type_name, description, is_active, created_at, updated_at
Only active types are returned, ordered by type_name.
EOF
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi
[[ $# -eq 0 ]] || {
  usage >&2
  die "this script takes no arguments"
}

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Resolve the shared auth wrapper: env override, vendored copy, monorepo path.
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

bash "$AUTH_REQUEST_SCRIPT" GET "/api/reference/pricing/item-types"
