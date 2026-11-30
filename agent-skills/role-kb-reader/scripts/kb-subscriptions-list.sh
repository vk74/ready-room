#!/usr/bin/env bash
# version: 0.28.13
# List the caller's Knowledge Base watch subscriptions still visible to them.
# File: kb-subscriptions-list.sh
#
# Changes in v0.28.13:
# - Initial script: GET /api/kb/subscriptions. Success KB-SUC-032; data is an array.
# - Auth wrapper monorepo fallback is ../../role-basic/scripts/role-request.sh.

set -euo pipefail

die() {
  echo "kb-subscriptions-list: $*" >&2
  exit 1
}

usage() {
  echo "Usage: kb-subscriptions-list.sh" >&2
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

bash "$AUTH_REQUEST_SCRIPT" GET "/api/kb/subscriptions"
