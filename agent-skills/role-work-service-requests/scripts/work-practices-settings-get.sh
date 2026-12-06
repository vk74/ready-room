#!/usr/bin/env bash
# version: 0.28.18
# Read standard settings the caller may see, including AdminApp.Practices and the standard Work sections.
# File: work-practices-settings-get.sh
#
# Changes in v0.28.18:
# - Document Work.Retention and Work.Fs.Quotas on this route, and that Work.Visibility is public.
#
# Changes in v0.28.13:
# - Resolve role-request.sh through role-basic instead of role-auth.
#
# Changes in v0.28.3:
# - Initial script: GET /api/core/settings.

set -euo pipefail

die() {
  echo "work-practices-settings-get: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: work-practices-settings-get.sh

Returns data.settings and data.defaults for standard sections this account may read.
Standard means not public and not confidential. Success code STG-SUC-002.
AdminApp.Practices is included with settings:read:common. It holds
escalation.practice_manager.policy, escalation.company_head.policy,
priority.matrix, and time_tracking.require_actual_on_close.
Work.Retention and Work.Fs.Quotas are standard. They are included when the
account holds work:settings:read:all (role.work.auditor,
role.work.servicePracticeManager, role.work.admin) or settings:read:common.
The Work prefix is one section, so settings:read:common also returns the quota keys.
Work.Visibility is public, so this route does not return it.
This script does not update settings. Writes of Work.* settings belong to role-work-admin.
EOF
  exit 1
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

trim() {
  printf '%s' "$1" | xargs
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

[[ $# -eq 0 ]] || usage
resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET /api/core/settings
