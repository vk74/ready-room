#!/usr/bin/env bash
# version: 0.29.7
# Add staff to an organization (POST /api/admin/org/organization/:id/staff).
# File: org-organization-staff-add.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/organization/:id/staff with camelCase userIds.
# - Warns when replaceExisting is true. Refuses a wildcard or all.

set -euo pipefail

die() {
  echo "org-organization-staff-add: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-organization-staff-add.sh <org_uuid> [--replace-existing] <user_uuid> [user_uuid ...]
       org-organization-staff-add.sh <org_uuid> --payload <payload.json>
       org-organization-staff-add.sh <org_uuid> --payload -

POST /api/admin/org/organization/<org_uuid>/staff
Success code: ADM_ORG-SUC-026
Permission: adminOrg:organizations:manage_staff, or adminOrg:organizations:manage_system
for the system organization and when moving a staff user or a system-organization
member into another organization.
Body: {"userIds":["<uuid>", ...], "replaceExisting": false}
Field names are camelCase. user_ids and replace_existing are rejected.

replaceExisting=true removes each user's other organization membership and can
change is_staff. Bots are rejected (ADM_ORG-ERR-043). A system account or a
hierarchy root cannot join a non-system organization (ADM_ORG-ERR-039). An
external hierarchy head is blocked while other standard members remain
(ADM_ORG-ERR-045). Without the flag, a user who is already in another
organization, or whose staff flag would change, returns HTTP 409
ADM_ORG-ERR-041 and nothing is written. Do not set the flag to bypass 043 or 039.

data.added counts newly inserted rows. A user already in this organization adds 0.
There is no wildcard (do not pass * or all). Duplicate UUIDs are sent once.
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
  [[ ${#DEDUPED[@]} -ge 1 ]] || die "expected at least one user UUID"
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

warn_replace() {
  printf '%s\n' "org-organization-staff-add: replaceExisting=true removes each user's other organization membership and can change is_staff. Bots stay rejected (ADM_ORG-ERR-043). Protected accounts stay rejected (ADM_ORG-ERR-039). An external hierarchy head stays blocked while other standard members remain (ADM_ORG-ERR-045)." >&2
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h) usage ;;
  esac
fi

REPLACE="false"
PAYLOAD_SRC=""
POSITIONALS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --replace-existing)
      REPLACE="true"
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

[[ ${#POSITIONALS[@]} -ge 1 ]] || die "expected an organization UUID"
ORG_ID="$(printf '%s' "${POSITIONALS[0]}" | xargs | tr '[:upper:]' '[:lower:]')"
[[ "$ORG_ID" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]] || die "organization id is not a UUID: ${ORG_ID}"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ -n "$PAYLOAD_SRC" ]]; then
  [[ "$REPLACE" == "false" ]] || die "--replace-existing cannot be combined with --payload; set replaceExisting in the payload"
  [[ ${#POSITIONALS[@]} -eq 1 ]] || die "--payload does not take user UUID arguments"
  read_payload "$PAYLOAD_SRC"
  LINES="$(printf '%s' "$PAYLOAD" | jq -r '
    if type != "object" then error("payload must be a JSON object") else . end
    | reduce (keys[]) as $k (.;
        if ["userIds","replaceExisting"] | index($k) == null then
          error("staff body fields are camelCase userIds and replaceExisting, not " + $k)
        else . end)
    | if (.userIds | type) != "array" or (.userIds | length) < 1 then
        error("userIds must be a non-empty array of UUIDs")
      else . end
    | if has("replaceExisting") and (.replaceExisting | type) != "boolean" then
        error("replaceExisting must be a boolean")
      else . end
    | .userIds[]
    | if type != "string" then error("userIds entries must be strings") else . end
  ')" || die "payload rejected"
  RAW_IDS=()
  while IFS= read -r line || [[ -n "$line" ]]; do
    [[ -n "$line" ]] || continue
    RAW_IDS+=("$line")
  done < <(printf '%s\n' "$LINES")
  collect_uuids ${RAW_IDS[@]+"${RAW_IDS[@]}"}
  if printf '%s' "$PAYLOAD" | jq -e '.replaceExisting == true' >/dev/null; then
    REPLACE="true"
  fi
else
  [[ ${#POSITIONALS[@]} -ge 2 ]] || die "expected at least one user UUID, or --payload"
  collect_uuids "${POSITIONALS[@]:1}"
fi

if [[ "$REPLACE" == "true" ]]; then
  warn_replace
  REQUEST_BODY="$(printf '%s\n' ${DEDUPED[@]+"${DEDUPED[@]}"} | jq -Rsc 'split("\n") | map(select(length > 0)) | {userIds: ., replaceExisting: true}')"
else
  REQUEST_BODY="$(printf '%s\n' ${DEDUPED[@]+"${DEDUPED[@]}"} | jq -Rsc 'split("\n") | map(select(length > 0)) | {userIds: .}')"
fi

resolve_request

printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/organization/${ORG_ID}/staff" \
  -H "Content-Type: application/json" \
  --data-binary @-
