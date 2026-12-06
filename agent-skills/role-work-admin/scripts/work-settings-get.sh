#!/usr/bin/env bash
# version: 0.28.18
# Read standard settings, including non-public Work.Retention and Work.Fs.Quotas.
# File: work-settings-get.sh
#
# Changes in v0.28.18:
# - Initial script: GET /api/core/settings (STG-SUC-002). Work.Visibility is public and is not in this response.

set -euo pipefail

die() {
  echo "work-settings-get: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: work-settings-get.sh

GET /api/core/settings (success code STG-SUC-002). Prints the standard-settings
envelope: data.settings and data.defaults for sections this account may read.

Work.Retention and Work.Fs.Quotas are non-public (is_public=false), so they
appear here when the caller may read the Work prefix. Work.Visibility keys are
is_public=true, so they are not in this response. Read them with role-basic
scripts/core-public-settings-get.sh (GET /api/public/settings).

This script does not filter the envelope to Work. Other readable sections are
included (for example Application and AdminApp.Practices when
settings:read:common applies). Updating a Work key uses work-settings-update.sh.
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
  echo "work-settings-get: Work.Visibility is public and is not in this envelope; use role-basic scripts/core-public-settings-get.sh" >&2
  exit 0
fi
exit 1
