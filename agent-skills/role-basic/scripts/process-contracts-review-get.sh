#!/usr/bin/env bash
# version: 0.29.19
# Read the stored process-contract review for one version
# (GET /api/core/process-contracts/versions/:versionId/review, PRC-SUC-002).
# File: process-contracts-review-get.sh
#
# Changes in v0.29.19:
# - Initial script. Argument is the process version UUID.

set -euo pipefail

die() {
  echo "process-contracts-review-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: process-contracts-review-get.sh <version_uuid>
       process-contracts-review-get.sh --help

GET /api/core/process-contracts/versions/:versionId/review
Success: 200 PRC-SUC-002
data is the review view: process_id, process_code, process_name, version_id,
version_number, version_status, definition, diagram, contract_bounds,
optional bound_entity_labels, and contract with clauses.

The version UUID is checked before the request.
A missing version or a version with no stored contract is 404 PRC-ERR-001.
A caller who may not review is 403 PRC-ERR-002.
A draft with no stored contract row is 404 PRC-ERR-001.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${SCRIPT_DIR}/role-request.sh" "${SCRIPT_DIR}/_lib/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

if [[ $# -ge 1 ]]; then
  case "$1" in
    --help|-h)
      if [[ $# -ne 1 ]]; then
        die "--help does not take other arguments"
      fi
      usage
      exit 0
      ;;
  esac
fi
[[ $# -eq 1 ]] || { usage >&2; exit 1; }

VERSION_ID="$(printf '%s' "$1" | xargs)"
is_uuid "$VERSION_ID" || die "version id must be a UUID"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET "/api/core/process-contracts/versions/${VERSION_ID}/review"
