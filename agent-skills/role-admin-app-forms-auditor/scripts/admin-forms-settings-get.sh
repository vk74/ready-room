#!/usr/bin/env bash
# version: 0.29.16
# Fetch standard settings the caller may read. AdminApp.Forms uses adminApp:settings:forms.
# File: admin-forms-settings-get.sh
#
# Usage: admin-forms-settings-get.sh
# AdminApp.Forms belongs to adminApp:settings:forms. The bulk read can also
# include standard Work rows (Work.Retention, Work.Fs.Quotas) via
# settings:read:common. Updating Work.Visibility, Work.Retention, and
# Work.Fs.Quotas belongs to role-work-admin.
#
# Changes in v0.29.16:
# - Initial script for role-admin-app-forms-auditor: GET /api/core/settings.

set -euo pipefail

die() {
  echo "admin-forms-settings-get: $*" >&2
  exit 1
}

usage() {
  echo "Usage: admin-forms-settings-get.sh" >&2
  exit 1
}

if [[ $# -gt 0 ]]; then
  case "$1" in
    --help|-h) usage ;;
    *) die "unexpected argument: $1" ;;
  esac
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

bash "$AUTH_REQUEST_SCRIPT" GET /api/core/settings
