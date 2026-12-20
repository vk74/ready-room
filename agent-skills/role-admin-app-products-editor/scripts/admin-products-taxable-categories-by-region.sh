#!/usr/bin/env bash
# version: 0.28.13
# List taxable categories available for a region.
# File: admin-products-taxable-categories-by-region.sh
#
# Changes in v0.28.13:
# - Monorepo auth fallback is ../../role-basic/scripts/role-request.sh.
# - Calls live routes under /api/admin/app/products or /api/admin/app/product-lines.
#
# Changes in v1.0.1:
# - Auth wrapper resolution: REQUEST_SCRIPT / role-request.sh / ../../role-auth/scripts/ (renamed from evi-*).
#
# Changes in v1.0.0:
# - Initial script: GET /api/admin/app/products/taxable-categories/by-region/:regionId.

set -euo pipefail

die() {
  echo "admin-products-taxable-categories-by-region: $*" >&2
  exit 1
}

usage() {
  echo "Usage: admin-products-taxable-categories-by-region.sh <region_id>" >&2
  exit 1
}

[[ $# -eq 1 ]] || usage
REGION_ID="$(printf '%s' "$1" | xargs)"
[[ -n "$REGION_ID" ]] || die "region_id must not be empty"
case "$REGION_ID" in
  *[!0-9]*)
    die "region_id must be a positive integer"
    ;;
esac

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

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/app/products/taxable-categories/by-region/${REGION_ID}"
