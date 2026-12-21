#!/usr/bin/env bash
# version: 0.29.18
# List tax regions and category-VAT bindings (GET /api/reference/tax-regions/fetchall).
# File: reference-tax-regions-list.sh
#
# Changes in v0.29.18:
# - Initial script: GET /api/reference/tax-regions/fetchall via role-request.sh.

set -euo pipefail

die() {
  echo "reference-tax-regions-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-tax-regions-list.sh

GET /api/reference/tax-regions/fetchall
Success: 200 REF_TAX-SUC-001
data.regions, data.categories (always []), data.bindings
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

bash "$AUTH_REQUEST_SCRIPT" GET "/api/reference/tax-regions/fetchall"
