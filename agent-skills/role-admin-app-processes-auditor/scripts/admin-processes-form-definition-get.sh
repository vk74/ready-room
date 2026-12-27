#!/usr/bin/env bash
# version: 0.29.19
# Fetch the current published definition of one global form
# (GET /api/admin/app/processes/forms/:id/active-definition).
# File: admin-processes-form-definition-get.sh
#
# Changes in v0.29.19:
# - Initial script. Argument is the form UUID.

set -euo pipefail

die() {
  echo "admin-processes-form-definition-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-form-definition-get.sh <form_uuid>
       admin-processes-form-definition-get.sh --help

GET /api/admin/app/processes/forms/:id/active-definition
Success: 200 ADM_PRS-SUC-042
data: form_id, version_id, version_number, definition.
A missing, non-global, never-published, or invalid UUID is 404 ADM_PRS-ERR-028.
Requires processes section access.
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

FORM_ID="$(printf '%s' "$1" | xargs)"
[[ -n "$FORM_ID" ]] || die "form_uuid must not be empty"
require_uuid "form_uuid" "$FORM_ID"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/app/processes/forms/${FORM_ID}/active-definition"
