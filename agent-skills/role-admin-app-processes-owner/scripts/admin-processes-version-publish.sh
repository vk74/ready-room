#!/usr/bin/env bash
# version: 0.29.19
# Submit a draft process version for publish
# (POST /api/admin/app/processes/versions/:versionId/publish).
# File: admin-processes-version-publish.sh
#
# Changes in v0.29.19:
# - Initial script. Optional --change-note. Empty body is allowed.
# - Success is ADM_PRS-SUC-020 when active, or ADM_PRS-SUC-038 when pending_approval.

set -euo pipefail

die() {
  echo "admin-processes-version-publish: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-version-publish.sh <version_uuid> [--change-note "<text>"]
       admin-processes-version-publish.sh --help

POST /api/admin/app/processes/versions/:versionId/publish
Content-Type: application/json
Body: {} or {"changeNote":"<text>"}
Success: 200 ADM_PRS-SUC-020 when the version becomes active
Success: 200 ADM_PRS-SUC-038 when the execution contract needs external
         approvals and the version is parked as pending_approval
data is the process detail.

Publish requires can_manage_lifecycle. The version must be draft
(otherwise 409 ADM_PRS-ERR-007). An invalid definition is 400 ADM_PRS-ERR-008
with meta.problems. changeNote is optional and at most 500 Unicode
characters after trim (otherwise 400 VAL-ERR-001 with meta.field changeNote).
A missing or invalid version UUID is 404 ADM_PRS-ERR-006.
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

VERSION_ID=""
CHANGE_NOTE=""
CHANGE_NOTE_SET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --change-note)
      shift
      [[ $# -gt 0 ]] || die "missing value after --change-note"
      CHANGE_NOTE="$(trim_text "$1")"
      CHANGE_NOTE_SET=1
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      if [[ -n "$VERSION_ID" ]]; then
        die "unexpected argument: $1"
      fi
      VERSION_ID="$(printf '%s' "$1" | xargs)"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
[[ -n "$VERSION_ID" ]] || die "version_uuid is required"
require_uuid "version_uuid" "$VERSION_ID"

if [[ "$CHANGE_NOTE_SET" -eq 1 ]]; then
  NOTE_LEN="$(rune_len "$CHANGE_NOTE")"
  [[ "$NOTE_LEN" -le 500 ]] || die "changeNote must be at most 500 Unicode characters"
  BODY="$(jq -nc --arg note "$CHANGE_NOTE" '{changeNote:$note}')"
else
  BODY='{}'
fi

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/app/processes/versions/${VERSION_ID}/publish" \
  -H "Content-Type: application/json" \
  --data-stdin
