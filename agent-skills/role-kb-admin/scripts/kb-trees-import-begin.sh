#!/usr/bin/env bash
# version: 0.28.13
# Start a KB tree import session.
# File: kb-trees-import-begin.sh
#
# Changes in v0.28.13:
# - Auth wrapper monorepo fallback is ../../role-basic/scripts/role-request.sh.
#
# Changes in v1.0.2:
# - Success data is {session_id, expires_in_seconds}. The package has no max_bytes field.
#
# Changes in v1.0.1:
# - Auth wrapper resolution: REQUEST_SCRIPT / role-request.sh / ../../role-auth/scripts/ (renamed from evi-*).
#
# Changes in v1.0.0:
# - Initial script: POST /api/kb/trees/import/begin with empty JSON body.
#   Success KB-SUC-026, data {session_id, expires_in_seconds, max_bytes}.

set -euo pipefail

die() {
  echo "kb-trees-import-begin: $*" >&2
  exit 1
}

usage() {
  echo "Usage: kb-trees-import-begin.sh" >&2
  exit 1
}

[[ $# -eq 0 ]] || usage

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

bash "$AUTH_REQUEST_SCRIPT" POST /api/kb/trees/import/begin \
  -H "Content-Type: application/json" \
  --data '{}'
