#!/usr/bin/env bash
# version: 0.29.14
# Delete an unsubmitted catalog service order draft (DELETE /api/catalog/orders/:orderId).
# File: catalog-order-draft-delete.sh
#
# Changes in v0.29.14:
# - Initial script. Success code is CAT-SUC-013. Deletes the draft and its service_order files.
# - An already submitted order is HTTP 409 CAT-ERR-003.

set -euo pipefail

die() {
  printf '%s\n' "catalog-order-draft-delete: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: catalog-order-draft-delete.sh <order_uuid>
       catalog-order-draft-delete.sh --help

DELETE /api/catalog/orders/:orderId
Success: 200 CAT-SUC-013

order_uuid is data.id from a deferred catalog-order-create.sh.
Only the requester can delete. Another caller is HTTP 404 CAT-ERR-001.
An already submitted order is HTTP 409 CAT-ERR-003.
data.deleted_id is the removed order. Draft files are deleted with the row.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in \
      "${SCRIPT_DIR}/role-request.sh" \
      "${SCRIPT_DIR}/_lib/role-request.sh" \
      "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"
    do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

[[ $# -eq 1 ]] || { usage >&2; exit 1; }
ORDER_ID="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
is_uuid "$ORDER_ID" || die "not a UUID: $1"
[[ "$ORDER_ID" == "00000000-0000-0000-0000-000000000000" ]] && die "not a UUID: $1"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth
ENC_ID="$(printf '%s' "$ORDER_ID" | jq -sRr @uri)"
bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/catalog/orders/${ENC_ID}"
