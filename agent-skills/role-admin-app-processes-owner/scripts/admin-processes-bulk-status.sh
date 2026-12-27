#!/usr/bin/env bash
# version: 0.29.19
# Set one or more processes to active or paused
# (POST /api/admin/app/processes/bulk-status, ADM_PRS-SUC-030).
# File: admin-processes-bulk-status.sh
#
# Changes in v0.29.19:
# - Initial script. Body is camelCase processIds and status. Max 100 ids.
# - Requires --confirm. Item failures stay in data.errors; HTTP status is 200.

set -euo pipefail

die() {
  echo "admin-processes-bulk-status: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-bulk-status.sh --status active|paused
         (--id <uuid> [--id <uuid>...] | --ids-file <path>) --confirm
       admin-processes-bulk-status.sh --help

POST /api/admin/app/processes/bulk-status
Content-Type: application/json
Body: {"processIds":["<uuid>",...],"status":"active"|"paused"}
Success: 200 ADM_PRS-SUC-030
data.updatedProcesses, data.errors, data.totalRequested, data.totalUpdated,
data.totalErrors. HTTP stays 200 when some items fail.

--confirm is required. Without it this script does not call the API.
processIds must contain 1..100 UUIDs. status must be active or paused.
Without adminApp:processes:update:all the caller must own every matched
process, otherwise 403 AZN-ERR-403.
paused pauses the current active version. active resumes a paused current
version, or publishes a draft-only process when every contract clause is
self-approved. External approvals on that draft report ADM_PRS-ERR-026
for that item. A paused version whose contract is not active also reports
ADM_PRS-ERR-026. A draft-only name that is blank, overlong, or equal to
"new process" (any case) reports VAL-ERR-001 for that item.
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

STATUS=""
IDS_FILE=""
CONFIRM=0
IDS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --status)
      shift
      [[ $# -gt 0 ]] || die "missing value after --status"
      STATUS="$(trim_text "$1")"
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
    --confirm)
      CONFIRM=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
[[ -n "$STATUS" ]] || die "--status is required"
case "$STATUS" in
  active|paused) ;;
  *) die "status must be active or paused" ;;
esac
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
[[ ${#IDS[@]} -le 100 ]] || die "at most 100 process UUIDs are allowed"
for id in "${IDS[@]}"; do
  require_uuid "process id" "$id"
done
[[ "$CONFIRM" -eq 1 ]] || die "refusing to change process status without --confirm"

printf '%s\n' "admin-processes-bulk-status: warning — sets ${#IDS[@]} process(es) to ${STATUS}" >&2

IDS_JSON="$(printf '%s\n' "${IDS[@]}" | jq -R . | jq -s .)"
BODY="$(jq -nc --arg status "$STATUS" --argjson ids "$IDS_JSON" '{processIds:$ids,status:$status}')"

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/app/processes/bulk-status \
  -H "Content-Type: application/json" \
  --data-stdin
