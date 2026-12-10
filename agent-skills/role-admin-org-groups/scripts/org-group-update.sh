#!/usr/bin/env bash
# version: 0.29.7
# Update one organization group from a JSON body (PUT /api/admin/org/group/<group_uuid>).
# File: org-group-update.sh
#
# Changes in v0.29.7:
# - Initial script: PUT /api/admin/org/group/<group_uuid> with a partial JSON object.
# - Omitted keys are left unchanged. Keys outside the four profile fields are warned and still sent.

set -euo pipefail

die() {
  printf '%s\n' "org-group-update: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-group-update.sh <group_uuid> <payload.json>
       org-group-update.sh <group_uuid> -

PUT /api/admin/org/group/<group_uuid>
Success code: ADM_ORG-SUC-007
Route permission: adminOrg:groups:update or adminOrg:groups:manage_system.
A regular group then requires adminOrg:groups:update. A system group requires
adminOrg:groups:manage_system. Editing the sysadmins group also requires the
caller to be an active member of the active sysadmins group (ADM_ORG-ERR-037).

Body fields are snake_case and all optional: group_name, group_status
(active, disabled, or archived), group_description, group_email.
An omitted key, or JSON null, is left unchanged. group_email set to "" or
whitespace clears the email. group_description set to "" stores an empty
description. A system group's name and status cannot change (ADM_ORG-ERR-004);
description and email can. Owner changes use org-group-owner-change.sh.
display_name and max_members are not writable here.

Read the group with org-group-get.sh before sending a rename or a status
change. Pass - to read the JSON object from stdin.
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

[[ $# -eq 2 ]] || die "expected a group UUID and a payload file or -"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

GROUP_ID="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
[[ -n "$GROUP_ID" ]] || die "empty UUID argument"
if [[ ! "$GROUP_ID" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
  die "not a UUID: ${GROUP_ID}"
fi

if [[ "$2" == "-" ]]; then
  PAYLOAD_BODY="$(cat)"
else
  [[ -f "$2" ]] || die "payload file not found: $2"
  PAYLOAD_BODY="$(cat -- "$2")"
fi
[[ -n "$PAYLOAD_BODY" ]] || die "payload is empty"

printf '%s' "$PAYLOAD_BODY" | jq -e -s '
  length == 1
  and (.[0] | type == "object")
  and (.[0].group_name == null or (.[0].group_name | type == "string"))
  and (.[0].group_status == null or .[0].group_status == "active" or .[0].group_status == "disabled" or .[0].group_status == "archived")
  and (.[0].group_description == null or (.[0].group_description | type == "string"))
  and (.[0].group_email == null or (.[0].group_email | type == "string"))
' >/dev/null || die "payload must be one JSON object; group_name, group_description, and group_email must be strings or null; group_status must be active, disabled, archived, or null"

ignored="$(printf '%s' "$PAYLOAD_BODY" | jq -r -s '[.[0] | keys[] | select(. != "group_name" and . != "group_status" and . != "group_description" and . != "group_email")] | join(", ")')"
if [[ -n "$ignored" ]]; then
  printf '%s\n' "org-group-update: these keys are not applied by PUT /api/admin/org/group/<id>: ${ignored}" >&2
fi

resolve_auth
printf '%s' "$PAYLOAD_BODY" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/admin/org/group/${GROUP_ID}" \
  -H "Content-Type: application/json" \
  --data-binary @-
