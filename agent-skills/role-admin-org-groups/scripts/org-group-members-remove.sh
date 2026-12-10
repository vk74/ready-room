#!/usr/bin/env bash
# version: 0.29.7
# Remove users from one group (POST /api/admin/org/group/<group_uuid>/members/delete).
# File: org-group-members-remove.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/group/<group_uuid>/members/delete with {"user_ids":[...]}.
# - Validates UUIDs, refuses a wildcard, and sends each user id once.

set -euo pipefail

die() {
  printf '%s\n' "org-group-members-remove: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-group-members-remove.sh <group_uuid> <user_uuid> [user_uuid ...]
       org-group-members-remove.sh <group_uuid> --payload <payload.json>

POST /api/admin/org/group/<group_uuid>/members/delete
Success code: ADM_ORG-SUC-006
Route permission: adminOrg:groups:manage_members or adminOrg:users:manage_roles.
A regular group then requires adminOrg:groups:manage_members. A system group
requires adminOrg:users:manage_roles. The sysadmins group also requires the
caller to be an active member of the active sysadmins group (ADM_ORG-ERR-037).

Body: {"user_ids":["<uuid>", ...]}. Duplicate UUIDs are sent once.
data.removed is how many membership rows were deleted, including inactive
rows. groups.group.members_removed, and users.user.removed_from_group or
users.bot.removed_from_group, are published only for rows that were active.

role.users.registered rejects every removal with HTTP 403 ADM_ORG-ERR-004.
A regular group and the sysadmins group also reject the call when any listed
user is the group owner (ADM_ORG-ERR-004). Other system groups allow removing
the owner, because ownership is independent of membership. One protected id
rejects the whole call; nothing is removed. * and all are refused here.
Do not combine --payload with positional user UUIDs.
EOF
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

SEEN="|"
DEDUPED=()

append_uuid() {
  local id
  id="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
  [[ -n "$id" ]] || die "empty UUID argument"
  if [[ "$id" == "all" || "$id" == "*" ]]; then
    die "refusing '${id}': pass explicit UUIDs, not a wildcard or all"
  fi
  if [[ ! "$id" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
    die "not a UUID: ${id}"
  fi
  case "$SEEN" in
    *"|${id}|"*) return 0 ;;
  esac
  SEEN="${SEEN}|${id}|"
  DEDUPED+=("$id")
}

GROUP_ID=""
PAYLOAD=""
POSITIONAL=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
    --payload)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload"
      [[ -z "$PAYLOAD" ]] || die "--payload was given twice"
      PAYLOAD="$1"
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      if [[ -z "$GROUP_ID" ]]; then
        GROUP_ID="$1"
      else
        POSITIONAL+=("$1")
      fi
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

[[ -n "$GROUP_ID" ]] || die "expected a group UUID"
GROUP_ID="$(printf '%s' "$GROUP_ID" | xargs | tr '[:upper:]' '[:lower:]')"
if [[ "$GROUP_ID" == "all" || "$GROUP_ID" == "*" ]]; then
  die "refusing '${GROUP_ID}': pass an explicit group UUID, not a wildcard or all"
fi
if [[ ! "$GROUP_ID" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
  die "group id is not a UUID: ${GROUP_ID}"
fi

if [[ -n "$PAYLOAD" && ${#POSITIONAL[@]} -gt 0 ]]; then
  die "pass positional user UUIDs or --payload, not both"
fi

if [[ -n "$PAYLOAD" ]]; then
  [[ -f "$PAYLOAD" ]] || die "payload file not found: ${PAYLOAD}"
  PAYLOAD_BODY="$(cat -- "$PAYLOAD")"
  [[ -n "$PAYLOAD_BODY" ]] || die "payload is empty"
  printf '%s' "$PAYLOAD_BODY" | jq -e -s '
    length == 1
    and (.[0] | type == "object")
    and (.[0].user_ids | type == "array")
    and (.[0].user_ids | length) >= 1
  ' >/dev/null || die "payload must be one JSON object with a non-empty user_ids array"
  while IFS= read -r raw; do
    append_uuid "$raw"
  done < <(printf '%s' "$PAYLOAD_BODY" | jq -r -s '.[0].user_ids[]')
elif [[ ${#POSITIONAL[@]} -gt 0 ]]; then
  for raw in ${POSITIONAL[@]+"${POSITIONAL[@]}"}; do
    append_uuid "$raw"
  done
else
  die "expected at least one user UUID, or --payload"
fi

[[ ${#DEDUPED[@]} -ge 1 ]] || die "expected at least one user UUID"

REQUEST_BODY="$(printf '%s\n' "${DEDUPED[@]+"${DEDUPED[@]}"}" | jq -Rsc 'split("\n") | map(select(length > 0)) | {user_ids: .}')"

resolve_auth
printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/group/${GROUP_ID}/members/delete" \
  -H "Content-Type: application/json" \
  --data-binary @-
