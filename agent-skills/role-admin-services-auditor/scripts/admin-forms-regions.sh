#!/usr/bin/env bash
# version: 0.28.18
# List system regions-dictionary items and the organization form bound to each item.
# File: admin-forms-regions.sh
#
# GET /api/admin/app/forms/regions reads the system regions tree dictionary.
# data.regions[] uses region_id (the dictionary item UUID, column item_id),
# region_name, and bound_form_id. The response has no id or item_id field.
#
# Changes in v0.28.18:
# - Regions are items of the system regions tree dictionary. region_id is the item UUID.
#
# Changes in v0.28.13:
# - Resolve role-request.sh through role-basic instead of role-auth.
#
# Changes in v0.28.3:
# - Initial script: GET /api/admin/app/forms/regions.

set -euo pipefail

die() {
  echo "admin-forms-regions: $*" >&2
  exit 1
}

usage() {
  echo "Usage: admin-forms-regions.sh" >&2
  echo "Lists system regions-dictionary items. Each region_id is the item UUID (item_id)." >&2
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

bash "$AUTH_REQUEST_SCRIPT" GET /api/admin/app/forms/regions
