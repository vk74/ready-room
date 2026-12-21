#!/usr/bin/env bash
# version: 0.29.18
# List registered entity sources for reference dictionaries.
# File: reference-dictionary-sources-list.sh
#
# Changes in v0.29.18:
# - Initial script: GET /api/reference/dictionaries/sources (REF_DCT-SUC-009).

set -euo pipefail

die() {
  printf '%s\n' "reference-dictionary-sources-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionary-sources-list.sh

GET /api/reference/dictionaries/sources
Success: 200 REF_DCT-SUC-009
Permission: reference:dictionaries:read.

data.sources[] descriptors use snake_case: source_key, structure_type,
selection_mode, sort_mode, default_config, filters[].
Registered keys today: groups, organizations.
EOF
}

resolve_auth() {
  local script_dir candidate
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${script_dir}/_lib/role-request.sh" "${script_dir}/../../role-basic/scripts/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi
if [[ $# -ne 0 ]]; then
  usage >&2
  die "this script takes no arguments"
fi

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET /api/reference/dictionaries/sources
