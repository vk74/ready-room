#!/usr/bin/env bash
# version: 0.29.7
# Delete organizations by explicit UUID (POST /api/admin/org/organizations/delete).
# File: org-organizations-delete.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/organizations/delete with {"org_ids":[...]}.
# - Refuses a wildcard or all. Duplicate UUIDs are sent once.

set -euo pipefail

die() {
  echo "org-organizations-delete: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-organizations-delete.sh <org_uuid> [org_uuid ...]
       org-organizations-delete.sh --payload <payload.json>
       org-organizations-delete.sh --payload -

DESTRUCTIVE. Deletes the named organizations. There is no undo and no wildcard
(do not pass * or all). Read each id with org-organization-get.sh and confirm
it before calling this script. The system organization cannot be deleted
(ADM_ORG-ERR-010). If any id is the system organization, the whole call is
refused and nothing is deleted.

Ids that are not in the table do not fail the call. data.deleted is how many
rows were removed. Duplicate UUIDs are sent once. Deletion removes staff
memberships and publishes organizations.organization.deleted.

POST /api/admin/org/organizations/delete
Success code: ADM_ORG-SUC-021
Permission: adminOrg:organizations:delete
Body: {"org_ids":["<uuid>", ...]}
The field name is snake_case. orgIds is rejected.
EOF
}

usage() {
  print_usage
  exit 0
}

resolve_request() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    local candidate
    for candidate in "${SCRIPT_DIR}/_lib/role-request.sh" "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

collect_uuids() {
  DEDUPED=()
  local seen="|" raw id
  for raw in "$@"; do
    id="$(printf '%s' "$raw" | xargs | tr '[:upper:]' '[:lower:]')"
    [[ -n "$id" ]] || die "empty UUID argument"
    if [[ "$id" == "all" || "$id" == "*" ]]; then
      die "refusing '${id}': pass explicit UUIDs, not a wildcard or all"
    fi
    if [[ ! "$id" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
      die "not a UUID: ${id}"
    fi
    case "$seen" in
      *"|${id}|"*) continue ;;
    esac
    seen="${seen}|${id}|"
    DEDUPED+=("$id")
  done
  [[ ${#DEDUPED[@]} -ge 1 ]] || die "expected at least one UUID"
}

read_payload() {
  local src="$1"
  if [[ "$src" == "-" ]]; then
    PAYLOAD="$(cat)"
  else
    [[ -f "$src" ]] || die "payload file not found: ${src}"
    PAYLOAD="$(cat -- "$src")"
  fi
  [[ -n "${PAYLOAD}" ]] || die "payload is empty"
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h) usage ;;
  esac
fi

PAYLOAD_SRC=""
POSITIONALS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --payload)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload"
      [[ -z "$PAYLOAD_SRC" ]] || die "--payload specified more than once"
      PAYLOAD_SRC="$1"
      ;;
    *)
      POSITIONALS+=("$1")
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ -n "$PAYLOAD_SRC" ]]; then
  [[ ${#POSITIONALS[@]} -eq 0 ]] || die "--payload does not take organization UUID arguments"
  read_payload "$PAYLOAD_SRC"
  LINES="$(printf '%s' "$PAYLOAD" | jq -r '
    if type != "object" then error("payload must be a JSON object") else . end
    | reduce (keys[]) as $k (.;
        if $k != "org_ids" then
          error("delete body field is org_ids (snake_case), not " + $k)
        else . end)
    | if (.org_ids | type) != "array" or (.org_ids | length) < 1 then
        error("org_ids must be a non-empty array of UUIDs")
      else . end
    | .org_ids[]
    | if type != "string" then error("org_ids entries must be strings") else . end
  ')" || die "payload rejected"
  RAW_IDS=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -n "$line" ]] || continue
    RAW_IDS+=("$line")
  done < <(printf '%s\n' "$LINES")
  collect_uuids ${RAW_IDS[@]+"${RAW_IDS[@]}"}
else
  [[ ${#POSITIONALS[@]} -ge 1 ]] || die "expected at least one organization UUID, or --payload"
  collect_uuids ${POSITIONALS[@]+"${POSITIONALS[@]}"}
fi

REQUEST_BODY="$(printf '%s\n' ${DEDUPED[@]+"${DEDUPED[@]}"} | jq -Rsc 'split("\n") | map(select(length > 0)) | {org_ids: .}')"

resolve_request

printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/organizations/delete" \
  -H "Content-Type: application/json" \
  --data-binary @-
