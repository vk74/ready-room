#!/usr/bin/env bash
# version: 0.29.19
# Replace designer, operator, and viewer assignments
# (PUT /api/admin/app/processes/:id/roles, ADM_PRS-SUC-044).
# File: admin-processes-roles-update.sh
#
# Changes in v0.29.19:
# - Initial script. Authoritative full-set replace. Requires --replace-all.
# - Request buckets use camelCase userIds and groupIds.

set -euo pipefail

die() {
  echo "admin-processes-roles-update: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-roles-update.sh <process_uuid> <payload.json> --replace-all
       admin-processes-roles-update.sh --help

PUT /api/admin/app/processes/:id/roles
Content-Type: application/json
Body:
  {
    "designer": {"userIds":["<uuid>",...],"groupIds":["<uuid>",...]},
    "operator": {"userIds":["<uuid>",...],"groupIds":["<uuid>",...]},
    "viewer":   {"userIds":["<uuid>",...],"groupIds":["<uuid>",...]}
  }
Success: 200 ADM_PRS-SUC-044
data is the stored roles payload in snake_case.

--replace-all is required. PUT deletes every current assignment and writes
the payload as the full set. Omitting a bucket or an id removes it.
For additive or subtractive edits use admin-processes-roles-modify.sh.
Users must be active staff standard or bot accounts (400 ADM_PRS-ERR-029).
Groups must be active non-system groups (400 ADM_PRS-ERR-030).
Update requires can_manage_roles. A local denial is 403 AZN-ERR-403.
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

PROCESS_ID=""
PAYLOAD_FILE=""
REPLACE_ALL=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --replace-all)
      REPLACE_ALL=1
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      if [[ -z "$PROCESS_ID" ]]; then
        PROCESS_ID="$(printf '%s' "$1" | xargs)"
      elif [[ -z "$PAYLOAD_FILE" ]]; then
        PAYLOAD_FILE="$1"
      else
        die "unexpected argument: $1"
      fi
      ;;
  esac
  shift
done

[[ "$REPLACE_ALL" -eq 1 ]] || die "refusing to replace process roles without --replace-all; use admin-processes-roles-modify.sh for additive or subtractive updates"
[[ -n "$PROCESS_ID" ]] || die "process_uuid is required"
require_uuid "process_uuid" "$PROCESS_ID"
[[ -n "$PAYLOAD_FILE" ]] || die "payload.json is required"
[[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
jq -e '
  type == "object"
  and (.designer | type) == "object"
  and (.operator | type) == "object"
  and (.viewer | type) == "object"
  and (.designer.userIds | type) == "array"
  and (.designer.groupIds | type) == "array"
  and (.operator.userIds | type) == "array"
  and (.operator.groupIds | type) == "array"
  and (.viewer.userIds | type) == "array"
  and (.viewer.groupIds | type) == "array"
' "$PAYLOAD_FILE" >/dev/null || die "payload must contain designer, operator, and viewer buckets with userIds and groupIds arrays"

UUID_RE='^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
jq -e --arg re "$UUID_RE" '
  [.designer.userIds[], .designer.groupIds[],
   .operator.userIds[], .operator.groupIds[],
   .viewer.userIds[], .viewer.groupIds[]]
  | all(type == "string" and test($re))
' "$PAYLOAD_FILE" >/dev/null || die "every userIds and groupIds entry must be a UUID"

BODY="$(jq -c '{
  designer: {userIds: .designer.userIds, groupIds: .designer.groupIds},
  operator: {userIds: .operator.userIds, groupIds: .operator.groupIds},
  viewer: {userIds: .viewer.userIds, groupIds: .viewer.groupIds}
}' "$PAYLOAD_FILE")"

printf '%s\n' "admin-processes-roles-update: warning — PUT replaces every designer, operator, and viewer assignment on ${PROCESS_ID}" >&2

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/admin/app/processes/${PROCESS_ID}/roles" \
  -H "Content-Type: application/json" \
  --data-stdin
