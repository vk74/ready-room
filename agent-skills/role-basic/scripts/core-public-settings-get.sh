#!/usr/bin/env bash
# version: 0.28.13
# Read anonymous bootstrap settings (GET /api/public/settings, STG-SUC-001).
# File: core-public-settings-get.sh
#
# Changes in v0.28.13:
# - Initial script. The payload is data.settings and data.defaults, nested by section path.

set -euo pipefail

die() {
  echo "core-public-settings-get: $*" >&2
  exit 1
}

usage() {
  echo "Usage: core-public-settings-get.sh" >&2
  exit 1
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

[[ $# -eq 0 ]] || usage
resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET /api/public/settings
