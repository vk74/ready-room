#!/usr/bin/env bash
# version: 0.28.13
# Watch a Knowledge Base tree, folder, or article for the caller.
# File: kb-subscriptions-add.sh
#
# Changes in v0.28.13:
# - Initial script: POST /api/kb/subscriptions with scopeType and scopeId.
#   Success KB-SUC-033. Allowed scopeType values: tree, folder, article.
# - Auth wrapper monorepo fallback is ../../role-basic/scripts/role-request.sh.

set -euo pipefail

die() {
  echo "kb-subscriptions-add: $*" >&2
  exit 1
}

usage() {
  echo "Usage: kb-subscriptions-add.sh <tree|folder|article> <scope_id>" >&2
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

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

REQUEST_BODY="$(jq -nc --arg scopeType "$SCOPE_TYPE" --arg scopeId "$SCOPE_ID" '{scopeType:$scopeType,scopeId:$scopeId}')"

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

bash "$AUTH_REQUEST_SCRIPT" POST "/api/kb/subscriptions" \
  -H "Content-Type: application/json" \
  --data-binary "$REQUEST_BODY"
