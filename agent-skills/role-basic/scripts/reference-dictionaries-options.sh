#!/usr/bin/env bash
# version: 0.28.13
# List active reference dictionaries for form fields (GET /api/reference/dictionaries/options).
# File: reference-dictionaries-options.sh
#
# Changes in v0.28.13:
# - Initial script. Success code is REF_DCT-SUC-007. Does not send includeId.

set -euo pipefail

die() {
  echo "reference-dictionaries-options: $*" >&2
  exit 1
}

usage() {
  echo "Usage: reference-dictionaries-options.sh" >&2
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
bash "$AUTH_REQUEST_SCRIPT" GET /api/reference/dictionaries/options
