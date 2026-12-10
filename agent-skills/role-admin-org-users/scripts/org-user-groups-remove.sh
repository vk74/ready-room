#!/usr/bin/env bash
# version: 0.29.7
# Remove a user from groups (POST /api/admin/org/user/<uuid>/groups/remove).
# File: org-user-groups-remove.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/user/<user_uuid>/groups/remove from UUIDs or a JSON payload.

set -euo pipefail

die() {
  echo "org-user-groups-remove: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-user-groups-remove.sh <user_uuid> <group_uuid> [group_uuid ...]
       org-user-groups-remove.sh <user_uuid> --payload <payload.json>
       org-user-groups-remove.sh <user_uuid> --payload -

POST /api/admin/org/user/<user_uuid>/groups/remove
Success code: ADM_ORG-SUC-003
Permission: adminOrg:users:manage_groups or adminOrg:users:manage_roles
Content-Type: application/json
Body: {"group_ids":["<uuid>", ...]}

DESTRUCTIVE for membership. There is no wildcard (do not pass * or all).
Removing role.users.registered, or removing the owner of a regular group or
of sysadmins, fails the whole call with ADM_ORG-ERR-004.
Regular groups need users:manage_groups. System groups need users:manage_roles.
The sysadmins group also requires the actor to be in sysadmins (ADM_ORG-ERR-037).
data.removed is how many membership rows were deleted.
EOF
}

# Locate role-request.sh: REQUEST_SCRIPT, vendored _lib, then the monorepo role-basic copy.
resolve_request() {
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

# group_ids must be one or more UUIDs. The body is not printed.
validate_group_payload() {
  printf '%s' "$PAYLOAD" | jq -e '
    def is_uuid:
      type == "string"
      and test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
    type == "object"
    and (.group_ids | type == "array" and length >= 1 and all(is_uuid))
  ' >/dev/null 2>&1 || die "payload must be {\"group_ids\":[uuid, ...]} with at least one UUID"
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi
if [[ $# -lt 2 ]]; then
  print_usage >&2
  die "expected a user uuid and at least one group uuid, or --payload"
fi
case "$1" in
  --help|-h) die "--help does not take other arguments" ;;
esac

USER_ID="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
is_uuid "$USER_ID" || die "user uuid must be a UUID"
shift

PAYLOAD_SRC=""
GROUP_IDS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --payload)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload"
      [[ -z "$PAYLOAD_SRC" ]] || die "--payload was given twice"
      PAYLOAD_SRC="$1"
      ;;
    *)
      GROUP_IDS+=("$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')")
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ -n "$PAYLOAD_SRC" ]]; then
  [[ ${#GROUP_IDS[@]} -eq 0 ]] || die "--payload does not take group uuid arguments"
  if [[ "$PAYLOAD_SRC" == "-" ]]; then
    PAYLOAD="$(cat)"
  else
    [[ -f "$PAYLOAD_SRC" ]] || die "payload file not found: ${PAYLOAD_SRC}"
    PAYLOAD="$(cat -- "$PAYLOAD_SRC")"
  fi
  [[ -n "$PAYLOAD" ]] || die "payload is empty"
  validate_group_payload
  REQUEST_BODY="$PAYLOAD"
else
  [[ ${#GROUP_IDS[@]} -ge 1 ]] || die "expected at least one group uuid"
  DEDUPED=()
  SEEN="|"
  for id in "${GROUP_IDS[@]}"; do
    [[ -n "$id" ]] || die "empty group uuid"
    if [[ "$id" == "all" || "$id" == "*" ]]; then
      die "refusing '${id}': pass explicit group UUIDs, not a wildcard or all"
    fi
    is_uuid "$id" || die "not a UUID: ${id}"
    case "$SEEN" in
      *"|${id}|"*) continue ;;
    esac
    SEEN="${SEEN}|${id}|"
    DEDUPED+=("$id")
  done
  REQUEST_BODY="$(printf '%s\n' "${DEDUPED[@]+"${DEDUPED[@]}"}" | jq -Rsc '
    split("\n") | map(select(length > 0)) | {group_ids: .}
  ')"
fi

resolve_request
printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/user/${USER_ID}/groups/remove" \
  -H "Content-Type: application/json" \
  --data-binary @-
