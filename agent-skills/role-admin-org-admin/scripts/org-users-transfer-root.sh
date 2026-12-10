#!/usr/bin/env bash
# version: 0.29.7
# Transfer the staff hierarchy root to a successor standard staff account.
# File: org-users-transfer-root.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/users/transfer-root (ADM_ORG-SUC-031).
# - Refuses identical UUIDs and non-UUIDs before the request. --help includes the governance warning.

set -euo pipefail

die() {
  echo "org-users-transfer-root: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-users-transfer-root.sh <current_root_uuid> <successor_uuid>

WARNING: This is a hierarchy takeover. The successor becomes the sole
standard-staff root (manager_user_id cleared) and the system organization
head. The current root, and that root's other direct reports, then report to
the successor. Confirm both ids before you run this. There is no undo flag.
Identical UUIDs are refused here. *, all, and any non-UUID are refused here.

POST /api/admin/org/users/transfer-root
Success code: ADM_ORG-SUC-031
Permission: adminOrg:users:transfer_root:all
Body: {"user_id":"<current>","successor_user_id":"<successor>"}

The current id must be the staff root: account_type standard, is_staff, and
manager_user_id null. Otherwise the server returns ADM_ORG-ERR-036.
The successor must be a different standard staff account. Otherwise
ADM_ORG-ERR-035. A result that is not exactly one staff root is
ADM_ORG-ERR-033.

Read the current root with GET /api/admin/org/users/manager-root before this
call. That route is not wrapped here.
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

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi
if [[ $# -gt 0 ]]; then
  case "$1" in
    --help|-h) die "--help does not take other arguments" ;;
  esac
fi
if [[ $# -ne 2 ]]; then
  print_usage >&2
  die "expected current_root_uuid and successor_uuid"
fi

ROOT_ID="$(printf '%s' "$1" | xargs)"
SUCCESSOR_ID="$(printf '%s' "$2" | xargs)"
ROOT_ID="$(printf '%s' "$ROOT_ID" | tr '[:upper:]' '[:lower:]')"
SUCCESSOR_ID="$(printf '%s' "$SUCCESSOR_ID" | tr '[:upper:]' '[:lower:]')"
require_uuid "current_root_uuid" "$ROOT_ID"
require_uuid "successor_uuid" "$SUCCESSOR_ID"
if [[ "$ROOT_ID" == "$SUCCESSOR_ID" ]]; then
  die "current_root_uuid and successor_uuid must be different"
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

REQUEST_BODY="$(jq -cn --arg root "$ROOT_ID" --arg successor "$SUCCESSOR_ID" \
  '{user_id: $root, successor_user_id: $successor}')"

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

echo "org-users-transfer-root: governance takeover. The successor becomes the staff root and the system organization head." >&2

printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/org/users/transfer-root \
  -H "Content-Type: application/json" \
  --data-binary @-
