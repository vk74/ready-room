#!/usr/bin/env bash
# version: 0.29.7
# Create an organization from a camelCase JSON body (POST /api/admin/org/organization).
# File: org-organization-create.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/organization with Content-Type application/json.
# - Rejects snake_case response keys and formVersionId before the request is sent.

set -euo pipefail

die() {
  echo "org-organization-create: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-organization-create.sh <payload.json>
       org-organization-create.sh -

POST /api/admin/org/organization
Success code: ADM_ORG-SUC-022
Permission: adminOrg:organizations:create
Body is camelCase. Required: orgName (2..255), orgStatus (active|inactive|suspended).
Optional: regionId, address, contactEmail, contactPhone, website, notes, answers.

regionId is required when any region exists. answers holds custom form keys only.
Do not send formVersionId. The server pins the region's active form.
Do not copy GET keys (org_name, org_status, region_id, contact_email, ...).

Example:
{"orgName":"North Office","orgStatus":"active","regionId":"<uuid>","answers":{}}

Success data is {"org_id":"<uuid>"}. Read the pin with org-organization-get.sh.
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

if [[ $# -ne 1 ]]; then
  print_usage >&2
  die "expected a payload file or -"
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
read_payload "$1"

BODY="$(printf '%s' "$PAYLOAD" | jq -c '
def is_uuid: type == "string" and test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
def opt_string($key; $max):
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
    if ["orgName","orgStatus","regionId","address","contactEmail","contactPhone","website","notes","answers"] | index($k) == null then
      if ($k | test("_")) or $k == "formVersionId" then
        error("field " + $k + " is not a create field; use camelCase orgName, orgStatus, regionId, address, contactEmail, contactPhone, website, notes, answers. create does not accept formVersionId")
      else
        error("unsupported field " + $k)
      end
    else . end)
| if (.orgName | type) != "string" then error("orgName is required and must be a string")
  elif (.orgName | length) < 2 or (.orgName | length) > 255 then error("orgName must be 2..255 characters")
  else . end
| if (.orgStatus != "active" and .orgStatus != "inactive" and .orgStatus != "suspended") then
    error("orgStatus must be active, inactive, or suspended")
  else . end
| opt_uuid("regionId")
| opt_string("address"; 500)
| opt_string("contactEmail"; 255)
| opt_string("contactPhone"; 50)
| opt_string("website"; 255)
| opt_string("notes"; 2000)
| if has("answers") and .answers != null and (.answers | type) != "object" then error("answers must be an object")
  else . end
')" || die "payload rejected"

resolve_request

printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/organization" \
  -H "Content-Type: application/json" \
  --data-binary @-
