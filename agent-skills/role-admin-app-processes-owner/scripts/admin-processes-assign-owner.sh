#!/usr/bin/env bash
# version: 0.29.19
# Assign one owner to one or more processes
# (POST /api/admin/app/processes/assign-owner).
# File: admin-processes-assign-owner.sh
#
# Changes in v0.29.19:
# - Initial script. Body is camelCase processIds and newOwnerUsername.
# - No --confirm: matches admin-forms-assign-owner.sh house convention.

set -euo pipefail

die() {
  echo "admin-processes-assign-owner: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-assign-owner.sh --new-owner-username "<username>"
         (--id <uuid> [--id <uuid>...] | --ids-file <path>)
       admin-processes-assign-owner.sh --help

POST /api/admin/app/processes/assign-owner
Content-Type: application/json
Body: {"processIds":["<uuid>",...],"newOwnerUsername":"<username>"}
Success: 200 ADM_PRS-SUC-036 when every unique id was updated
Success: 200 ADM_PRS-SUC-037 when some ids were updated
None updated: 200 ADM_PRS-ERR-024
data.updated, data.failed, data.totalRequested, data.totalUpdated,
data.totalFailed. Totals are camelCase.

Without adminApp:processes:change_owner:all the caller must own every
matched process, otherwise 403 AZN-ERR-403.
The new owner must be an active staff account. Bots are allowed.
A missing username is 400 OWN-ERR-400-NOT-FOUND. A non-staff account is
OWN-ERR-400-NOT-STAFF. An inactive account is OWN-ERR-400-NOT-ACTIVE.
A system account is OWN-ERR-400-SYSTEM-DISALLOWED.
Self-service transfer of one owned process is role-basic
owners-transfer.sh --entity-type process.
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

USERNAME=""
IDS_FILE=""
IDS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --new-owner-username)
      shift
      [[ $# -gt 0 ]] || die "missing value after --new-owner-username"
      USERNAME="$(trim_text "$1")"
      ;;
    --id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --id"
      IDS+=("$(trim_text "$1")")
      ;;
    --ids-file)
      shift
      [[ $# -gt 0 ]] || die "missing value after --ids-file"
      IDS_FILE="$1"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
[[ -n "$USERNAME" ]] || die "--new-owner-username is required"
if [[ ${#IDS[@]} -gt 0 && -n "$IDS_FILE" ]]; then
  die "use --id or --ids-file, not both"
fi
if [[ ${#IDS[@]} -eq 0 && -z "$IDS_FILE" ]]; then
  die "provide --id or --ids-file"
fi
if [[ -n "$IDS_FILE" ]]; then
  [[ -f "$IDS_FILE" ]] || die "ids file not found: ${IDS_FILE}"
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="$(trim_text "$line")"
    [[ -z "$line" ]] && continue
    IDS+=("$line")
  done < "$IDS_FILE"
fi
[[ ${#IDS[@]} -ge 1 ]] || die "at least one process UUID is required"
for id in "${IDS[@]}"; do
  require_uuid "process id" "$id"
done

IDS_JSON="$(printf '%s\n' "${IDS[@]}" | jq -R . | jq -s .)"
BODY="$(jq -nc --arg username "$USERNAME" --argjson ids "$IDS_JSON" '{processIds:$ids,newOwnerUsername:$username}')"

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/app/processes/assign-owner \
  -H "Content-Type: application/json" \
  --data-stdin
