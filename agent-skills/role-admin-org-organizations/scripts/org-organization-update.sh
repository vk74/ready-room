#!/usr/bin/env bash
# version: 0.29.7
# Update an organization from a camelCase JSON body (PUT /api/admin/org/organization/:id).
# File: org-organization-update.sh
#
# Changes in v0.29.7:
# - Initial script: PUT /api/admin/org/organization/:id with Content-Type application/json.
# - Rejects snake_case response keys, including head_user_id, before the request is sent.

set -euo pipefail

die() {
  echo "org-organization-update: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-organization-update.sh <org_uuid> <payload.json>
       org-organization-update.sh <org_uuid> -

PUT /api/admin/org/organization/<org_uuid>
Success code: ADM_ORG-SUC-024 (no data object)
Permission: adminOrg:organizations:update, or adminOrg:organizations:manage_system
for the system organization.

Body is camelCase. Every field is optional:
orgName, orgStatus, regionId, address, contactEmail, contactPhone, website,
notes, answers, formVersionId.
Absent or JSON null keeps the stored value, except that sending answers
replaces custom answers. An empty object still rewrites updated_by.

formVersionId moves forward onto the active form. Copy it from the GET field
active_form_version_id, not from a response key named form_version_id.
This route does not change the hierarchy head. Use org-organization-head-change.sh.

Do not copy GET keys (org_name, region_id, contact_email, head_user_id, ...).
Read is_system first. An operator cannot update the system organization.
EOF
}

usage() {
  print_usage
  exit 0
}

resolve_request() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    local candidate
    for candidate in "${SCRIPT_DIR}/_lib/role-request.sh" "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim() {
  printf '%s' "$1" | xargs
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

read_payload() {
  local src="$1"
  if [[ "$src" == "-" ]]; then
    PAYLOAD="$(cat)"
  else
    [[ -f "$src" ]] || die "payload file not found: ${src}"
    PAYLOAD="$(cat -- "$src")"
  fi
  [[ -n "${PAYLOAD}" ]] || die "payload is empty"
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h) usage ;;
  esac
fi

if [[ $# -ne 2 ]]; then
  print_usage >&2
  die "expected an organization UUID and a payload file or -"
fi

ORG_ID="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
is_uuid "$ORG_ID" || die "not a UUID: ${ORG_ID}"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
read_payload "$2"

BODY="$(printf '%s' "$PAYLOAD" | jq -c '
def is_uuid: type == "string" and test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
def opt_string($key; $min; $max):
  if has($key) and .[$key] != null then
    if (.[$key] | type) != "string" then error($key + " must be a string")
    elif (.[$key] | length) < $min or (.[$key] | length) > $max then error($key + " length must be " + ($min | tostring) + ".." + ($max | tostring))
    else . end
  else . end;
def opt_string_max($key; $max):
  if has($key) and .[$key] != null then
    if (.[$key] | type) != "string" then error($key + " must be a string")
    elif (.[$key] | length) > $max then error($key + " exceeds " + ($max | tostring) + " characters")
    else . end
  else . end;
def opt_uuid($key):
  if has($key) and .[$key] != null then
    if (.[$key] | is_uuid) then . else error($key + " must be a UUID") end
  else . end;
if type != "object" or type == "array" then error("payload must be a JSON object") else . end
| reduce (keys[]) as $k (.;
    if ["orgName","orgStatus","regionId","address","contactEmail","contactPhone","website","notes","answers","formVersionId"] | index($k) == null then
      if ($k | test("_")) or $k == "newHeadId" or $k == "headUserId" then
        error("field " + $k + " is not an update field; use camelCase. head changes use new_head_id on PUT .../head")
      else
        error("unsupported field " + $k)
      end
    else . end)
| opt_string("orgName"; 2; 255)
| if has("orgStatus") and .orgStatus != null and (.orgStatus != "active" and .orgStatus != "inactive" and .orgStatus != "suspended") then
    error("orgStatus must be active, inactive, or suspended")
  else . end
| opt_uuid("regionId")
| opt_uuid("formVersionId")
| opt_string_max("address"; 500)
| opt_string_max("contactEmail"; 255)
| opt_string_max("contactPhone"; 50)
| opt_string_max("website"; 255)
| opt_string_max("notes"; 2000)
| if has("answers") and .answers != null and (.answers | type) != "object" then error("answers must be an object")
  else . end
')" || die "payload rejected"

resolve_request

printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/admin/org/organization/${ORG_ID}" \
  -H "Content-Type: application/json" \
  --data-binary @-
