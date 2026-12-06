#!/usr/bin/env bash
# version: 0.28.18
# Fetch standard settings the caller may read. AdminApp sections use adminServices:settings.
# File: admin-services-settings-get.sh
#
# Usage: admin-services-settings-get.sh
# AdminApp.Services, AdminApp.Services.Fs.Quotas, AdminApp.Forms, and
# AdminApp.Practices belong to adminServices:settings. The bulk read can also
# include standard Work rows (Work.Retention, Work.Fs.Quotas) via
# settings:read:common. Updating Work.Visibility, Work.Retention, and
# Work.Fs.Quotas belongs to role-work-admin.
#
# Changes in v0.28.18:
# - Document the adminServices:settings sections and the Work settings boundary.
#
# Changes in v0.28.13:
# - Resolve role-request.sh through role-basic instead of role-auth.
#
# Changes in v0.28.3:
# - Initial script: GET /api/core/settings.

set -euo pipefail

die() {
  echo "admin-services-settings-get: $*" >&2
  exit 1
}

[[ $# -eq 0 ]] || die "unexpected argument: $1"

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
