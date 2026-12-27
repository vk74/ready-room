#!/usr/bin/env bash
# version: 0.29.19
# Delete selected instances of one process
# (POST /api/admin/app/processes/:id/instances/delete, ADM_PRS-SUC-034).
# File: admin-processes-instances-delete.sh
#
# Changes in v0.29.19:
# - Initial script. Body is camelCase instanceIds. Batch size 1..100.
# - Requires --confirm. Running instances are cancelled, then deleted.

set -euo pipefail

die() {
  echo "admin-processes-instances-delete: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-instances-delete.sh <process_uuid>
         (--id <instance_uuid> [--id <instance_uuid>...] | --ids-file <path>)
         --confirm
       admin-processes-instances-delete.sh --help

POST /api/admin/app/processes/:id/instances/delete
Content-Type: application/json
Body: {"instanceIds":["<uuid>",...]}
Success: 200 ADM_PRS-SUC-034
data.deleted_count is the number of deleted rows. meta.count matches.

--confirm is required. Without it this script does not call the API.
instanceIds must contain 1..100 UUIDs. The route requires
adminApp:processes:delete:all. Running instances are cancelled, then deleted.
An empty list is 400 ADM_PRS-ERR-018. More than 100 ids is 400 ADM_PRS-ERR-019
with meta.max 100. A malformed id is 400 ADM_PRS-ERR-020.
No matching instance is 404 ADM_PRS-ERR-012. A missing process is
404 ADM_PRS-ERR-006. A lock conflict is 409 ADM_PRS-ERR-022.
A cancel failure is 409 ADM_PRS-ERR-021. Related records block with
409 ADM_PRS-ERR-023.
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

PROCESS_ID=""
IDS_FILE=""
CONFIRM=0
IDS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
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
[[ ${#IDS[@]} -ge 1 ]] || die "at least one instance UUID is required"
[[ ${#IDS[@]} -le 100 ]] || die "at most 100 instance UUIDs are allowed"
for id in "${IDS[@]}"; do
  require_uuid "instance id" "$id"
done
[[ "$CONFIRM" -eq 1 ]] || die "refusing to delete instances without --confirm"

printf '%s\n' "admin-processes-instances-delete: warning: destructive — cancels running instances if needed, then deletes ${#IDS[@]} instance(s) of process ${PROCESS_ID}" >&2

IDS_JSON="$(printf '%s\n' "${IDS[@]}" | jq -R . | jq -s .)"
BODY="$(jq -nc --argjson ids "$IDS_JSON" '{instanceIds:$ids}')"

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/app/processes/${PROCESS_ID}/instances/delete" \
  -H "Content-Type: application/json" \
  --data-stdin
