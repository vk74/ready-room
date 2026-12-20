#!/usr/bin/env bash
# version: 0.29.16
# Update one AdminOrgMgmt boolean setting.
# File: org-settings-update.sh
#
# Changes in v0.29.16:
# - AdminApp.Products rejection names role-admin-app-products-admin.
# - AdminApp.Services and AdminApp.Practices rejection names role-admin-app-services-admin.
# - AdminApp.Forms rejection names role-admin-app-forms-admin.
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/settings/update. Accepts <settingName> <json boolean> or AdminOrgMgmt <settingName> <json boolean>.
# - Rejects null, unknown keys, non-booleans, and any section other than AdminOrgMgmt.
# - Value checks use jq -n and test the parsed value, so they do not read stdin.

set -euo pipefail

die() {
  echo "org-settings-update: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-settings-update.sh <settingName> <true|false>
       org-settings-update.sh AdminOrgMgmt <settingName> <true|false>
       org-settings-update.sh <sectionPath> <settingName> <jsonValue>

sectionPath must be AdminOrgMgmt. The two-argument form uses that section.

jsonValue is raw JSON, not a shell word for a stringified value:
  true
  false
null is rejected. The server rejects null with ADM_STG-ERR-001.
A JSON string such as "true" is rejected here.

Keys (all JSON booleans):
  add.only.active.users.to.groups       standard, is_public=false
  users.change.username.enabled         standard, is_public=false
  registration.page.enabled             public, is_public=true

registration.page.enabled is not returned by org-settings-get.sh. Read it
with role-basic scripts/core-public-settings-get.sh before changing it.

POST /api/admin/settings/update
Success code: ADM_STG-SUC-001
Permission: adminOrg:settings:update:all
Body: {"sectionPath":"AdminOrgMgmt","settingName":"...","value":true}
This call updates a single key. It does not replace the section.
EOF
}

require_boolean() {
  if ! jq -en --argjson v "$VALUE_JSON" '$v | type == "boolean"' >/dev/null; then
    die "${NAME} requires a JSON boolean (true or false)"
  fi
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
if [[ $# -ne 2 && $# -ne 3 ]]; then
  print_usage >&2
  die "expected settingName and jsonValue, or sectionPath, settingName, and jsonValue"
fi

if [[ $# -eq 2 ]]; then
  SECTION="AdminOrgMgmt"
  NAME="$(printf '%s' "$1" | xargs)"
  RAW_VALUE="$2"
else
  SECTION="$(printf '%s' "$1" | xargs)"
  NAME="$(printf '%s' "$2" | xargs)"
  RAW_VALUE="$3"
fi

[[ -n "$SECTION" && -n "$NAME" && -n "$RAW_VALUE" ]] || {
  print_usage >&2
  die "expected settingName and jsonValue, or sectionPath, settingName, and jsonValue"
}

if [[ $# -eq 2 && "$NAME" == "AdminOrgMgmt" ]]; then
  die "two-argument form is <settingName> <true|false>. To pass the section: AdminOrgMgmt <settingName> <true|false>"
fi

case "$SECTION" in
  AdminOrgMgmt) ;;
  Work|Work.*)
    die "sectionPath ${SECTION} belongs to role-work-admin, not this skill"
    ;;
  AdminApp.Services|AdminApp.Services.*|AdminApp.Practices|AdminApp.Practices.*)
    die "sectionPath ${SECTION} belongs to role-admin-app-services-admin, not this skill"
    ;;
  AdminApp.Forms|AdminApp.Forms.*)
    die "sectionPath ${SECTION} belongs to role-admin-app-forms-admin, not this skill"
    ;;
  AdminApp.Products|AdminApp.Products.*)
    die "sectionPath ${SECTION} belongs to role-admin-app-products-admin, not this skill"
    ;;
  Application|Application.*)
    die "sectionPath ${SECTION} is not AdminOrgMgmt. Application settings require system:settings:update:all and are not wrapped here"
    ;;
  *)
    die "sectionPath must be AdminOrgMgmt"
    ;;
esac

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if ! VALUE_JSON="$(jq -cn --arg raw "$RAW_VALUE" '$raw | fromjson')"; then
  die "jsonValue must be valid JSON"
fi
if [[ "$VALUE_JSON" == "null" ]]; then
  die "jsonValue must not be null; the server rejects null with ADM_STG-ERR-001"
fi

case "$NAME" in
  add.only.active.users.to.groups|users.change.username.enabled|registration.page.enabled)
    require_boolean
    ;;
  *)
    die "unknown AdminOrgMgmt key '${NAME}'. Allowed: add.only.active.users.to.groups, users.change.username.enabled, registration.page.enabled"
    ;;
esac

REQUEST_BODY="$(jq -cn --arg section "$SECTION" --arg name "$NAME" --argjson value "$VALUE_JSON" \
  '{sectionPath: $section, settingName: $name, value: $value}')"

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

printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/settings/update \
  -H "Content-Type: application/json" \
  --data-binary @-
