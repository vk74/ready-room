#!/usr/bin/env bash
# version: 0.28.13
# Stop watching a Knowledge Base tree, folder, or article.
# File: kb-subscriptions-remove.sh
#
# Changes in v0.28.13:
# - Initial script: DELETE /api/kb/subscriptions/:scopeType/:scopeId. Success KB-SUC-034.
# - Auth wrapper monorepo fallback is ../../role-basic/scripts/role-request.sh.

set -euo pipefail

die() {
  echo "kb-subscriptions-remove: $*" >&2
  exit 1
}

usage() {
  echo "Usage: kb-subscriptions-remove.sh <tree|folder|article> <scope_id>" >&2
  exit 1
}

[[ $# -eq 2 ]] || usage
SCOPE_TYPE="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | xargs)"
SCOPE_ID="$(printf '%s' "$2" | xargs)"
[[ -n "$SCOPE_TYPE" && -n "$SCOPE_ID" ]] || usage
case "$SCOPE_TYPE" in
  tree|folder|article) ;;
  *) die "scope type must be tree, folder, or article" ;;
esac
[[ "$SCOPE_ID" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]] || die "scope_id must be a UUID"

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

bash "$AUTH_REQUEST_SCRIPT" DELETE "/api/kb/subscriptions/${SCOPE_TYPE}/${SCOPE_ID}"
