#!/usr/bin/env bash
# version: 0.29.19
# Rename one process (PUT /api/admin/app/processes/:id, ADM_PRS-SUC-016).
# File: admin-processes-rename.sh
#
# Changes in v0.29.19:
# - Initial script. Body is camelCase name. Max 250 runes after trim.

set -euo pipefail

die() {
  echo "admin-processes-rename: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-rename.sh <process_uuid> --name "<text>"
       admin-processes-rename.sh --help

PUT /api/admin/app/processes/:id
Content-Type: application/json
Body: {"name":"<text>"}
Success: 200 ADM_PRS-SUC-016
data is the process list row, including capabilities.

Rename requires can_rename: adminApp:processes:update:all or the process owner.
name must be non-blank after trim and at most 250 Unicode characters.
A blank or overlong name is 400 VAL-ERR-001 with meta.field name.
A missing or invalid process UUID is 404 ADM_PRS-ERR-006.
A local denial is 403 AZN-ERR-403.
EOF
}

require_uuid() {
  local label="$1"
  local value="$2"
  case "$value" in
    [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F])
      ;;
    *)
      die "${label} must be a UUID"
      ;;
  esac
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

rune_len() {
  printf '%s' "$1" | jq -Rs 'explode | length'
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

PROCESS_ID=""
NAME=""
NAME_SET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --name)
      shift
      [[ $# -gt 0 ]] || die "missing value after --name"
      NAME="$(trim_text "$1")"
      NAME_SET=1
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      if [[ -n "$PROCESS_ID" ]]; then
        die "unexpected argument: $1"
      fi
      PROCESS_ID="$(printf '%s' "$1" | xargs)"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
[[ -n "$PROCESS_ID" ]] || die "process_uuid is required"
require_uuid "process_uuid" "$PROCESS_ID"
[[ "$NAME_SET" -eq 1 ]] || die "--name is required"
[[ -n "$NAME" ]] || die "name must not be blank"
NAME_LEN="$(rune_len "$NAME")"
[[ "$NAME_LEN" -le 250 ]] || die "name must be at most 250 Unicode characters"

BODY="$(jq -nc --arg name "$NAME" '{name:$name}')"

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/admin/app/processes/${PROCESS_ID}" \
  -H "Content-Type: application/json" \
  --data-stdin
