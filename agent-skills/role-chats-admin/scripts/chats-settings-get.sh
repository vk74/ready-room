#!/usr/bin/env bash
# version: 0.29.12
# Read standard settings, including non-public Communications.Moderation and Communications.Fs.Quotas.
# File: chats-settings-get.sh
#
# Changes in v0.29.12:
# - Initial script: GET /api/core/settings (STG-SUC-002). Public Communications keys are not in this response.

set -euo pipefail

die() {
  printf '%s\n' "chats-settings-get: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: chats-settings-get.sh

GET /api/core/settings (success code STG-SUC-002). Prints the standard-settings
envelope: data.settings and data.defaults for sections this account may read.

Communications.Moderation and Communications.Fs.Quotas are non-public
(is_public=false), so they appear here when the caller may read the
Communications prefix. Readable with comms:settings:read:all or
settings:read:common. role.comms.auditor and role.comms.admin hold
comms:settings:read:all.

Keys in this envelope:
  Communications.Moderation / edit.window.minutes
  Communications.Moderation / channel.moderation.enabled
  Communications.Fs.Quotas / entity.max.bytes
  Communications.Fs.Quotas / entity.max.count
  Communications.Fs.Quotas / user.per.day.max.bytes
  Communications.Fs.Quotas / module.total.storage.max.bytes

Public Communications keys (allow.all.registered.to.create.channels,
allow.staff.to.create.channels) are is_public=true, so they are not in this
response. Application.System.Modules / comms.module.enabled is public too.
Read those with role-basic scripts/core-public-settings-get.sh
(GET /api/public/settings).

This script does not filter the envelope to Communications. Other readable
sections are included when the caller may read them. Updating a Communications
key uses chats-settings-update.sh.
EOF
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi
if [[ $# -ne 0 ]]; then
  print_usage >&2
  die "unexpected arguments"
fi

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

if bash "$AUTH_REQUEST_SCRIPT" GET /api/core/settings; then
  printf '%s\n' "chats-settings-get: public Communications keys (allow.all.registered.to.create.channels, allow.staff.to.create.channels) and Application.System.Modules / comms.module.enabled are not in this envelope; use role-basic scripts/core-public-settings-get.sh" >&2
  exit 0
fi
exit 1
