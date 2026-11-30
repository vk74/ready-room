#!/usr/bin/env bash
# version: 0.28.13
# Fetch one Knowledge Base tree (nodes and translations) by id.
# File: kb-trees-get.sh
#
# Changes in v0.28.13:
# - Initial script: GET /api/kb/trees/:id. Success KB-SUC-001 with data.tree and data.trees.
# - Auth wrapper monorepo fallback is ../../role-basic/scripts/role-request.sh.

set -euo pipefail

die() {
  echo "kb-trees-get: $*" >&2
  exit 1
}

usage() {
  echo "Usage: kb-trees-get.sh <tree_id>" >&2
  exit 1
}

[[ $# -eq 1 ]] || usage
TREE_ID="$(printf '%s' "$1" | xargs)"
[[ -n "$TREE_ID" ]] || usage
[[ "$TREE_ID" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]] || die "tree_id must be a UUID"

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

bash "$AUTH_REQUEST_SCRIPT" GET "/api/kb/trees/${TREE_ID}"
