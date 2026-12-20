#!/usr/bin/env bash
# version: 0.29.16
# Update one Work.Visibility, Work.Retention, or Work.Fs.Quotas setting.
# File: work-settings-update.sh
#
# Changes in v0.29.16:
# - AdminApp.Services and AdminApp.Practices rejection names role-admin-app-services-admin.
# - AdminApp.Forms rejection names role-admin-app-forms-admin.
# - AdminApp.Products rejection names role-admin-app-products-admin.
#
# Changes in v0.28.18:
# - Initial script: POST /api/admin/settings/update. Rejects null, unknown keys, and any section other than the three Work sections.
# - Value checks use jq -n and test the parsed value, so they do not read stdin.

set -euo pipefail

die() {
  echo "work-settings-update: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: work-settings-update.sh <sectionPath> <settingName> <jsonValue>

sectionPath (exactly one of):
  Work.Visibility
  Work.Retention
  Work.Fs.Quotas

jsonValue is raw JSON, not a shell word for a stringified value:
  true, false, 365, 104857600
null is rejected. The server rejects null with ADM_STG-ERR-001.

AdminApp.* is rejected. AdminApp.Services and AdminApp.Practices belong to
role-admin-app-services-admin. AdminApp.Forms belongs to role-admin-app-forms-admin.
AdminApp.Products belongs to role-admin-app-products-admin.

Work.Visibility keys (JSON boolean, public):
  work-items, quotations, service-requests, incidents, problems, changes, activities

Work.Retention keys (integer 1..3650, not public):
  retention.days.service_request, retention.days.manual_task,
  retention.days.approval, retention.days.acceptance

Work.Fs.Quotas keys (integer, not public):
  entity.max.bytes (>= 0; 0 = unlimited)
  entity.max.count (1..200)
  user.per.day.max.bytes (>= 0; 0 = unlimited)
  module.total.storage.max.bytes (>= 0; 0 = unlimited)

POST /api/admin/settings/update
Success code: ADM_STG-SUC-001
Permission: work:settings:update:all
Body: {"sectionPath":"...","settingName":"...","value":...}
Read current standard values with work-settings-get.sh before changing one key.
This call updates a single key. It does not replace the section.
EOF
}

require_boolean() {
  if ! jq -en --argjson v "$VALUE_JSON" '$v | type == "boolean"' >/dev/null; then
    die "${NAME} requires a JSON boolean (true or false)"
  fi
}

require_integer() {
  local min="$1"
  local max="${2:-}"
  local filter
  if [[ -n "$max" ]]; then
    filter='($v | type) == "number" and ($v == ($v | floor)) and $v >= $min and $v <= $max'
  else
    filter='($v | type) == "number" and ($v == ($v | floor)) and $v >= $min'
  fi
  if [[ -n "$max" ]]; then
    if ! jq -en --argjson v "$VALUE_JSON" --argjson min "$min" --argjson max "$max" "$filter" >/dev/null; then
      die "${NAME} requires an integer from ${min} to ${max}"
    fi
    return 0
  fi
  if ! jq -en --argjson v "$VALUE_JSON" --argjson min "$min" "$filter" >/dev/null; then
    die "${NAME} requires an integer >= ${min}"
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
if [[ $# -ne 3 ]]; then
  print_usage >&2
  die "expected sectionPath, settingName, and jsonValue"
fi

SECTION="$(printf '%s' "$1" | xargs)"
NAME="$(printf '%s' "$2" | xargs)"
RAW_VALUE="$3"
[[ -n "$SECTION" && -n "$NAME" && -n "$RAW_VALUE" ]] || {
  print_usage >&2
  die "expected sectionPath, settingName, and jsonValue"
}

case "$SECTION" in
  Work.Visibility|Work.Retention|Work.Fs.Quotas) ;;
  AdminApp.Services|AdminApp.Services.*|AdminApp.Practices|AdminApp.Practices.*)
    die "sectionPath ${SECTION} belongs to role-admin-app-services-admin, not this skill"
    ;;
  AdminApp.Forms|AdminApp.Forms.*)
    die "sectionPath ${SECTION} belongs to role-admin-app-forms-admin, not this skill"
    ;;
  AdminApp.Products|AdminApp.Products.*)
    die "sectionPath ${SECTION} belongs to role-admin-app-products-admin, not this skill"
    ;;
  *)
    die "sectionPath must be Work.Visibility, Work.Retention, or Work.Fs.Quotas"
    ;;
esac

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if ! VALUE_JSON="$(jq -cn --arg raw "$RAW_VALUE" '$raw | fromjson')"; then
  die "jsonValue must be valid JSON"
fi
if [[ "$VALUE_JSON" == "null" ]]; then
  die "jsonValue must not be null; the server rejects null with ADM_STG-ERR-001"
fi

case "$SECTION" in
  Work.Visibility)
    case "$NAME" in
      work-items|quotations|service-requests|incidents|problems|changes|activities)
        require_boolean
        ;;
      *)
        die "unknown Work.Visibility key '${NAME}'. Allowed: work-items, quotations, service-requests, incidents, problems, changes, activities"
        ;;
    esac
    ;;
  Work.Retention)
    case "$NAME" in
      retention.days.service_request|retention.days.manual_task|retention.days.approval|retention.days.acceptance)
        require_integer 1 3650
        ;;
      *)
        die "unknown Work.Retention key '${NAME}'. Allowed: retention.days.service_request, retention.days.manual_task, retention.days.approval, retention.days.acceptance"
        ;;
    esac
    ;;
  Work.Fs.Quotas)
    case "$NAME" in
      entity.max.bytes|user.per.day.max.bytes|module.total.storage.max.bytes)
        require_integer 0
        ;;
      entity.max.count)
        require_integer 1 200
        ;;
      *)
        die "unknown Work.Fs.Quotas key '${NAME}'. Allowed: entity.max.bytes, entity.max.count, user.per.day.max.bytes, module.total.storage.max.bytes"
        ;;
    esac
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
