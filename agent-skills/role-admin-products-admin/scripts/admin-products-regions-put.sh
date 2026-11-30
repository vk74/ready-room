#!/usr/bin/env bash
# version: 0.28.13
# Replace all region bindings for a product (authoritative full set).
# File: admin-products-regions-put.sh
#
# Changes in v0.28.13:
# - Monorepo auth fallback is ../../role-basic/scripts/role-request.sh.
# - Calls live routes under /api/admin/app/products or /api/admin/app/product-lines.
#
# Changes in v1.0.1:
# - Auth wrapper resolution: REQUEST_SCRIPT / role-request.sh / ../../role-auth/scripts/ (renamed from evi-*).
#
# Changes in v1.0.0:
# - Initial script: PUT /api/admin/app/products/:productId/regions with JSON payload file.
# - Warns that PUT is authoritative full replace; prefer admin-products-regions-set-category.sh.

set -euo pipefail

die() {
  echo "admin-products-regions-put: $*" >&2
  exit 1
}

usage() {
  echo "Usage: admin-products-regions-put.sh <product_id> <payload.json>" >&2
  echo "Payload: { \"regions\": [{ \"region_id\": 1, \"category_id\": 2 }] }" >&2
  exit 1
}

[[ $# -eq 2 ]] || usage
PRODUCT_ID="$(printf '%s' "$1" | xargs)"
PAYLOAD_FILE="$2"
[[ -n "$PRODUCT_ID" ]] || usage
[[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"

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

echo "admin-products-regions-put: warning: authoritative full replace — all existing region bindings are deleted first; prefer admin-products-regions-set-category.sh to change one region" >&2

bash "$AUTH_REQUEST_SCRIPT" PUT "/api/admin/app/products/${PRODUCT_ID}/regions" \
  -H "Content-Type: application/json" \
  --data-binary "@${PAYLOAD_FILE}"
