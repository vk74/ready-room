#!/usr/bin/env bash
# version: 0.29.19
# Read App Management section visibility (GET /api/admin/app/access, ADM_APP-SUC-001).
# File: admin-app-access-get.sh
#
# Changes in v0.29.19:
# - Initial script. data reports services.canViewSection, forms.canViewSection,
#   forms.canCreateServiceRequest, and products.canViewSection.
# - Usage and comments now list catalogSections.canViewSection and
#   processes.canViewSection, which the same probe also returns.

set -euo pipefail

die() {
  echo "admin-app-access-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-app-access-get.sh
       admin-app-access-get.sh --help

GET /api/admin/app/access
Success: 200 ADM_APP-SUC-001
data.services.canViewSection, data.forms.canViewSection,
data.forms.canCreateServiceRequest, data.products.canViewSection,
data.catalogSections.canViewSection, and data.processes.canViewSection
report which App Management sections this active account or bot may open.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${SCRIPT_DIR}/role-request.sh" "${SCRIPT_DIR}/_lib/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi
[[ $# -eq 0 ]] || { usage >&2; exit 1; }

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET /api/admin/app/access
