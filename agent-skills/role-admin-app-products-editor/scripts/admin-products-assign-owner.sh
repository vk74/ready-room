#!/usr/bin/env bash
# version: 0.29.19
# Assign a new owner to one or more products.
# File: admin-products-assign-owner.sh
#
# Changes in v0.29.19:
# - Added to role-admin-app-products-editor. POST /api/admin/app/products/assign-owner.
#
# Changes in v0.28.13:
# - Monorepo auth fallback is ../../role-basic/scripts/role-request.sh.
# - Calls live routes under /api/admin/app/products or /api/admin/app/product-lines.
#
# Changes in v1.0.1:
# - Auth wrapper resolution: REQUEST_SCRIPT / role-request.sh / ../../role-auth/scripts/ (renamed from evi-*).
#
# Changes in v1.0.0:
# - Initial script: POST /api/admin/app/products/assign-owner with JSON payload file.

set -euo pipefail

die() {
  echo "admin-products-assign-owner: $*" >&2
  exit 1
}

usage() {
  echo "Usage: admin-products-assign-owner.sh <payload.json>" >&2
  echo "Payload: { \"productIds\": [\"uuid\"], \"newOwnerUsername\": \"username\" }" >&2
  exit 1
}

[[ $# -eq 1 ]] || usage
PAYLOAD_FILE="$1"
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

bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/app/products/assign-owner \
  -H "Content-Type: application/json" \
  --data-binary "@${PAYLOAD_FILE}"
