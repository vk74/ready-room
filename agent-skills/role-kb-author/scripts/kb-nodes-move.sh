#!/usr/bin/env bash
# version: 0.28.13
# Move a KB node under a new parent/order.
# File: kb-nodes-move.sh
#
# Changes in v0.28.13:
# - Auth wrapper monorepo fallback is ../../role-basic/scripts/role-request.sh.
#
# Changes in v1.1.1:
# - Auth wrapper resolution: REQUEST_SCRIPT / role-request.sh / ../../role-auth/scripts/ (renamed from evi-*).
#
# Changes in v1.1.0:
# - Self-contained auth wrapper resolution: REQUEST_SCRIPT override,
#   vendored scripts/_lib copy, then monorepo role-auth path.
#
# Changes in v1.0.0:
# - Initial script: PUT /api/kb/nodes/:id/move with JSON payload file.

set -euo pipefail

die() {
  echo "kb-nodes-move: $*" >&2
  exit 1
}

usage() {
  echo "Usage: kb-nodes-move.sh <node_id> <payload.json>" >&2
  exit 1
}

[[ $# -eq 2 ]] || usage
NODE_ID="$(printf '%s' "$1" | xargs)"
PAYLOAD_FILE="$2"
[[ -n "$NODE_ID" ]] || usage
[[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"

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

bash "$AUTH_REQUEST_SCRIPT" PUT "/api/kb/nodes/${NODE_ID}/move" \
  -H "Content-Type: application/json" \
  --data-binary "@${PAYLOAD_FILE}"
