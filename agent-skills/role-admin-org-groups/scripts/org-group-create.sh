#!/usr/bin/env bash
# version: 0.29.7
# Create one organization group from a JSON body (POST /api/admin/org/group).
# File: org-group-create.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/group with a JSON object body.
# - group_owner is warned and still sent only when it is a UUID; the server stores the caller as owner.

set -euo pipefail

die() {
  printf '%s\n' "org-group-create: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-group-create.sh <payload.json>
       org-group-create.sh -

POST /api/admin/org/group
Success code: ADM_ORG-SUC-019
Permission: adminOrg:groups:create:all
Body fields are snake_case. Required: group_name (string), group_status
(active, disabled, or archived). Optional: group_description (string, at most
2000 characters), group_email (string; blank is stored as null).

group_owner is not applied. The server stores the caller as group_owner and
group_created_by, and does not insert a membership row. Omit group_owner.
A non-UUID group_owner rejects the whole body (ADM_ORG-ERR-001). is_system,
display_name, and max_members cannot be set here. A new group is not a system
group.

Name length is the public DataValidation groupName min and max (seeded 1 and
30 runes after trim). A duplicate group_name is HTTP 409 ADM_ORG-ERR-003.
Pass - to read the JSON object from stdin. The body is sent unchanged when
it validates.
EOF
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

for arg in "$@"; do
  case "$arg" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
done

[[ $# -eq 1 ]] || die "expected a payload file or -"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ "$1" == "-" ]]; then
  PAYLOAD_BODY="$(cat)"
else
  [[ -f "$1" ]] || die "payload file not found: $1"
  PAYLOAD_BODY="$(cat -- "$1")"
fi
[[ -n "$PAYLOAD_BODY" ]] || die "payload is empty"

printf '%s' "$PAYLOAD_BODY" | jq -e -s '
  length == 1
  and (.[0] | type == "object")
  and (.[0].group_name | type == "string")
  and (.[0].group_status == "active" or .[0].group_status == "disabled" or .[0].group_status == "archived")
  and (.[0].group_description == null or (.[0].group_description | type == "string"))
  and (.[0].group_email == null or (.[0].group_email | type == "string"))
  and ((.[0] | has("group_owner") | not) or (.[0].group_owner | type == "string"))
' >/dev/null || die "payload must be one JSON object with string group_name and group_status active, disabled, or archived; optional group_description and group_email must be strings; omit group_owner or pass a UUID string"

if printf '%s' "$PAYLOAD_BODY" | jq -e -s '.[0] | has("group_owner")' >/dev/null; then
  owner="$(printf '%s' "$PAYLOAD_BODY" | jq -r -s '.[0].group_owner' | tr '[:upper:]' '[:lower:]')"
  if [[ ! "$owner" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
    die "group_owner must be omitted or be a UUID. The server stores the caller as owner. A non-UUID group_owner rejects the whole body"
  fi
  printf '%s\n' "org-group-create: group_owner is not applied; the server stores the caller as owner" >&2
fi

ignored="$(printf '%s' "$PAYLOAD_BODY" | jq -r -s '[.[0] | keys[] | select(. != "group_name" and . != "group_status" and . != "group_owner" and . != "group_description" and . != "group_email")] | join(", ")')"
if [[ -n "$ignored" ]]; then
  printf '%s\n' "org-group-create: these keys are not applied by POST /api/admin/org/group: ${ignored}" >&2
fi

resolve_auth
printf '%s' "$PAYLOAD_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/org/group \
  -H "Content-Type: application/json" \
  --data-binary @-
