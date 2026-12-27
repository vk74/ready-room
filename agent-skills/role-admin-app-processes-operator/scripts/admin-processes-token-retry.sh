#!/usr/bin/env bash
# version: 0.29.19
# Retry one incident token so the executor runs the step again
# (POST /api/admin/app/processes/tokens/:tokenId/retry, ADM_PRS-SUC-025).
# File: admin-processes-token-retry.sh
#
# Changes in v0.29.19:
# - Initial script. The token must be incident and the instance must be running.

set -euo pipefail

die() {
  echo "admin-processes-token-retry: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-token-retry.sh <token_uuid>
       admin-processes-token-retry.sh --help

POST /api/admin/app/processes/tokens/:tokenId/retry
Success: 200 ADM_PRS-SUC-025
data.token_id echoes the retried token.

The handler reads no JSON body. Retry requires can_operate_instances.
The instance must be running (otherwise 409 ADM_PRS-ERR-013).
The token must be in state incident (otherwise 409 ADM_PRS-ERR-015).
A missing or invalid token UUID is 404 ADM_PRS-ERR-014.
A local denial is 403 AZN-ERR-403.
Retrying incident_code step_budget_exceeded hits the same budget again.
Cancel that instance instead.
EOF
}

require_uuid() {
  local label="$1"
  local value="$2"
  case "$value" in
    [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F])
      ;;
    *)
      die "${label} must be a UUID"
      ;;
  esac
}

resolve_auth() {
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
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi
[[ $# -eq 1 ]] || { usage >&2; exit 1; }

TOKEN_ID="$(printf '%s' "$1" | xargs)"
[[ -n "$TOKEN_ID" ]] || die "token_uuid must not be empty"
require_uuid "token_uuid" "$TOKEN_ID"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/app/processes/tokens/${TOKEN_ID}/retry"
