#!/usr/bin/env bash
# version: 0.28.13
# List Knowledge Base trees visible to the caller (shelf, accessible, or one tree id).
# File: kb-trees-list.sh
#
# Changes in v0.28.13:
# - Optional --tree-id <uuid> calls GET /api/kb/trees?tree_id=<uuid> (one tree, shelf filter skipped).
# - Auth wrapper monorepo fallback is ../../role-basic/scripts/role-request.sh.
#
# Changes in v1.2.1:
# - Auth wrapper resolution: REQUEST_SCRIPT / role-request.sh / ../../role-auth/scripts/ (renamed from evi-*).
#
# Changes in v1.2.0:
# - Optional first arg shelf|accessible (default shelf). accessible loads
#   GET /api/kb/trees?scope=accessible (all readable trees, no shelf filter).
#
# Changes in v1.1.0:
# - Self-contained auth wrapper resolution: REQUEST_SCRIPT override,
#   vendored scripts/_lib copy, then monorepo role-auth path.
#
# Changes in v1.0.0:
# - Initial script: GET /api/kb/trees via shared auth request wrapper.

set -euo pipefail

die() {
  echo "kb-trees-list: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: kb-trees-list.sh [shelf|accessible] [--tree-id <uuid>]
  shelf (default): trees on the caller personal shelf
  accessible: all ACL-readable trees with every node (large; prefer library + kb-trees-get.sh)
  --tree-id: one tree via GET /api/kb/trees?tree_id=<uuid> (shelf filter skipped)
EOF
  exit 1
}

SCOPE="shelf"
TREE_ID=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      ;;
    --tree-id)
      shift
      [[ $# -gt 0 ]] || usage
      TREE_ID="$(printf '%s' "$1" | xargs)"
      ;;
    shelf|accessible)
      SCOPE="$1"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done
case "$SCOPE" in
  shelf|accessible) ;;
  *) die "scope must be shelf or accessible" ;;
esac
if [[ -n "$TREE_ID" ]]; then
  [[ "$TREE_ID" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]] || die "tree_id must be a UUID"
fi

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

REQUEST_PATH="/api/kb/trees"
QUERY=""
if [[ "$SCOPE" == "accessible" ]]; then
  QUERY="scope=accessible"
fi
if [[ -n "$TREE_ID" ]]; then
  if [[ -n "$QUERY" ]]; then
    QUERY="${QUERY}&tree_id=${TREE_ID}"
  else
    QUERY="tree_id=${TREE_ID}"
  fi
fi
if [[ -n "$QUERY" ]]; then
  REQUEST_PATH="${REQUEST_PATH}?${QUERY}"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH"
