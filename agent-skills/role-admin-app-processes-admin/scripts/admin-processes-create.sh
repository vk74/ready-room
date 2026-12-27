#!/usr/bin/env bash
# version: 0.29.19
# Create a process identity and its first draft
# (POST /api/admin/app/processes/create, ADM_PRS-SUC-015).
# File: admin-processes-create.sh
#
# Changes in v0.29.19:
# - Initial script. Body is camelCase name only. Max 250 runes after trim.

set -euo pipefail

die() {
  echo "admin-processes-create: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-create.sh --name "<text>"
       admin-processes-create.sh --help

POST /api/admin/app/processes/create
Content-Type: application/json
Body: {"name":"<text>"}
Success: 200 ADM_PRS-SUC-015
data is the process detail, including the first draft version and capabilities.

Create requires adminApp:processes:create:all. The route gate is
adminApp:processes:create, which matches the :all grant.
The actor becomes owner_user_id and must pass owners.ValidateForCreate
(OWN-ERR-400-*). name must be non-blank after trim and at most 250 Unicode
characters (otherwise 400 VAL-ERR-001 with meta.field name).
A process_id collision after retries is 409 ADM_PRS-ERR-009.
The first draft is seeded from the engine skeleton (start to end).
EOF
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
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
[[ "$NAME_SET" -eq 1 ]] || die "--name is required"
[[ -n "$NAME" ]] || die "name must not be blank"
NAME_LEN="$(rune_len "$NAME")"
[[ "$NAME_LEN" -le 250 ]] || die "name must be at most 250 Unicode characters"

BODY="$(jq -nc --arg name "$NAME" '{name:$name}')"

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/app/processes/create \
  -H "Content-Type: application/json" \
  --data-stdin
