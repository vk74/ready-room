#!/usr/bin/env bash
# version: 0.29.12
# Update one Communications, Communications.Moderation, or Communications.Fs.Quotas setting.
# File: chats-settings-update.sh
#
# Changes in v0.29.12:
# - Initial script: POST /api/admin/settings/update. Rejects null, unknown keys, and any section other than the three Communications sections.
# - Application.* is rejected. Those keys need system:settings:update:all.
# - Value checks use jq -n and test the parsed value, so they do not read stdin.

set -euo pipefail

die() {
  printf '%s\n' "chats-settings-update: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: chats-settings-update.sh <sectionPath> <settingName> <jsonValue>

sectionPath (exactly one of):
  Communications
  Communications.Moderation
  Communications.Fs.Quotas

jsonValue is raw JSON, not a shell word for a stringified value:
  true, false, 60, 52428800
null is rejected. The server rejects null with ADM_STG-ERR-001.

Application.* is rejected. Application.System.Modules / comms.module.enabled
and Application.System.RetentionPolicies / retention.days.comm_direct and
retention.days.comm_channel require system:settings:update:all, not
comms:settings:update:all.

Communications keys (JSON boolean, public):
  allow.all.registered.to.create.channels
  allow.staff.to.create.channels

Communications.Moderation keys (not public):
  edit.window.minutes (integer 0..43200; 0 = unlimited)
  channel.moderation.enabled (boolean)

Communications.Fs.Quotas keys (integer, not public):
  entity.max.bytes (>= 0; 0 = unlimited)
  entity.max.count (1..200)
  user.per.day.max.bytes (>= 0; 0 = unlimited)
  module.total.storage.max.bytes (>= 0; 0 = unlimited)

POST /api/admin/settings/update
Success code: ADM_STG-SUC-001
Permission: comms:settings:update:all
Body: {"sectionPath":"...","settingName":"...","value":...}
Read current standard values with chats-settings-get.sh before changing a
non-public key. Public Communications booleans are absent from that envelope.
Read them with role-basic scripts/core-public-settings-get.sh.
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
  Communications|Communications.Moderation|Communications.Fs.Quotas) ;;
  Application|Application.*)
    die "sectionPath ${SECTION} requires system:settings:update:all, not comms:settings:update:all. Application.System.Modules / comms.module.enabled and Application.System.RetentionPolicies / retention.days.comm_direct and retention.days.comm_channel are not updated by this script"
    ;;
  *)
    die "sectionPath must be Communications, Communications.Moderation, or Communications.Fs.Quotas"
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
  Communications)
    case "$NAME" in
      allow.all.registered.to.create.channels|allow.staff.to.create.channels)
        require_boolean
        ;;
      *)
        die "unknown Communications key '${NAME}'. Allowed: allow.all.registered.to.create.channels, allow.staff.to.create.channels"
        ;;
    esac
    ;;
  Communications.Moderation)
    case "$NAME" in
      edit.window.minutes)
        require_integer 0 43200
        ;;
      channel.moderation.enabled)
        require_boolean
        ;;
      *)
        die "unknown Communications.Moderation key '${NAME}'. Allowed: edit.window.minutes, channel.moderation.enabled"
        ;;
    esac
    ;;
  Communications.Fs.Quotas)
    case "$NAME" in
      entity.max.bytes|user.per.day.max.bytes|module.total.storage.max.bytes)
        require_integer 0
        ;;
      entity.max.count)
        require_integer 1 200
        ;;
      *)
        die "unknown Communications.Fs.Quotas key '${NAME}'. Allowed: entity.max.bytes, entity.max.count, user.per.day.max.bytes, module.total.storage.max.bytes"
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
