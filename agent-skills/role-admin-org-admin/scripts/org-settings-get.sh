#!/usr/bin/env bash
# version: 0.29.7
# Read standard settings, including non-public AdminOrgMgmt keys.
# File: org-settings-get.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/core/settings (STG-SUC-002). registration.page.enabled is public and is not in this response.

set -euo pipefail

die() {
  echo "org-settings-get: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-settings-get.sh

GET /api/core/settings (success code STG-SUC-002). Prints the standard-settings
envelope: data.settings and data.defaults for sections this account may read.

AdminOrgMgmt is included when the caller has adminOrg:settings:read:all.
These two keys are is_public=false:
  add.only.active.users.to.groups
  users.change.username.enabled
On a fresh database the first key's current value is false and its catalog
default is true. The second key's current value and catalog default are false.

registration.page.enabled is is_public=true, so it is not in this response.
Read it with role-basic scripts/core-public-settings-get.sh
(GET /api/public/settings).

This script does not filter the envelope to AdminOrgMgmt. Other readable
sections are included. Updating an AdminOrgMgmt key uses org-settings-update.sh.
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

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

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
  echo "org-settings-get: registration.page.enabled is public and is not in this envelope; use role-basic scripts/core-public-settings-get.sh" >&2
  exit 0
fi
exit 1
