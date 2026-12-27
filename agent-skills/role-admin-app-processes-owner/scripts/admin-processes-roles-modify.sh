#!/usr/bin/env bash
# version: 0.29.19
# Preserve-and-merge helper for process role assignments.
# GET /api/admin/app/processes/:id/roles, merge, then PUT the full set.
# File: admin-processes-roles-modify.sh
#
# Changes in v0.29.19:
# - Initial helper. Maps GET snake_case user_id/group_id to PUT camelCase
#   userIds/groupIds. Preserves designer, operator, and viewer buckets.

set -euo pipefail

die() {
  echo "admin-processes-roles-modify: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-roles-modify.sh <process_uuid> --role designer|operator|viewer
         [--add-user <uuid>]... [--remove-user <uuid>]...
         [--add-group <uuid>]... [--remove-group <uuid>]...
       admin-processes-roles-modify.sh --help

Safe preserve-and-merge for process roles.
GET /api/admin/app/processes/:id/roles then
PUT /api/admin/app/processes/:id/roles with every other assignment kept.

At least one --add-user, --remove-user, --add-group, or --remove-group is
required. Removals run first, then additions. GET response keys are
snake_case (user_id, group_id). The PUT body is camelCase (userIds, groupIds).
Users must be active staff standard or bot accounts (400 ADM_PRS-ERR-029).
Groups must be active non-system groups (400 ADM_PRS-ERR-030).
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

json_array_from_list() {
  if [[ $# -eq 0 ]]; then
    printf '%s' '[]'
    return 0
  fi
  printf '%s\n' "$@" | jq -R . | jq -s .
}

PROCESS_ID=""
ROLE=""
ADD_USERS=()
REMOVE_USERS=()
ADD_GROUPS=()
REMOVE_GROUPS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --role)
      shift
      [[ $# -gt 0 ]] || die "missing value after --role"
      ROLE="$(trim_text "$1")"
      ;;
    --add-user)
      shift
      [[ $# -gt 0 ]] || die "missing value after --add-user"
      ADD_USERS+=("$(trim_text "$1")")
      ;;
    --remove-user)
      shift
      [[ $# -gt 0 ]] || die "missing value after --remove-user"
      REMOVE_USERS+=("$(trim_text "$1")")
      ;;
    --add-group)
      shift
      [[ $# -gt 0 ]] || die "missing value after --add-group"
      ADD_GROUPS+=("$(trim_text "$1")")
      ;;
    --remove-group)
      shift
      [[ $# -gt 0 ]] || die "missing value after --remove-group"
      REMOVE_GROUPS+=("$(trim_text "$1")")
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
[[ -n "$ROLE" ]] || die "--role is required"
case "$ROLE" in
  designer|operator|viewer) ;;
  *) die "role must be designer, operator, or viewer" ;;
esac
MUTATIONS=$(( ${#ADD_USERS[@]} + ${#REMOVE_USERS[@]} + ${#ADD_GROUPS[@]} + ${#REMOVE_GROUPS[@]} ))
[[ "$MUTATIONS" -ge 1 ]] || die "provide at least one --add-user, --remove-user, --add-group, or --remove-group"

for id in ${ADD_USERS[@]+"${ADD_USERS[@]}"}; do
  require_uuid "add-user" "$id"
done
for id in ${REMOVE_USERS[@]+"${REMOVE_USERS[@]}"}; do
  require_uuid "remove-user" "$id"
done
for id in ${ADD_GROUPS[@]+"${ADD_GROUPS[@]}"}; do
  require_uuid "add-group" "$id"
done
for id in ${REMOVE_GROUPS[@]+"${REMOVE_GROUPS[@]}"}; do
  require_uuid "remove-group" "$id"
done

ADD_USERS_JSON="$(json_array_from_list ${ADD_USERS[@]+"${ADD_USERS[@]}"})"
REMOVE_USERS_JSON="$(json_array_from_list ${REMOVE_USERS[@]+"${REMOVE_USERS[@]}"})"
ADD_GROUPS_JSON="$(json_array_from_list ${ADD_GROUPS[@]+"${ADD_GROUPS[@]}"})"
REMOVE_GROUPS_JSON="$(json_array_from_list ${REMOVE_GROUPS[@]+"${REMOVE_GROUPS[@]}"})"

resolve_auth

ROLES_BODY="$(bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/app/processes/${PROCESS_ID}/roles")" \
  || { printf '%s\n' "$ROLES_BODY"; die "failed to load roles for ${PROCESS_ID}"; }
printf '%s' "$ROLES_BODY" | jq -e '
  .success == true
  and (.data.designer | type) == "object"
  and (.data.operator | type) == "object"
  and (.data.viewer | type) == "object"
' >/dev/null || { printf '%s\n' "$ROLES_BODY"; die "unexpected roles response for ${PROCESS_ID}"; }

PUT_BODY="$(printf '%s' "$ROLES_BODY" | jq -c \
  --arg role "$ROLE" \
  --argjson addUsers "$ADD_USERS_JSON" \
  --argjson removeUsers "$REMOVE_USERS_JSON" \
  --argjson addGroups "$ADD_GROUPS_JSON" \
  --argjson removeGroups "$REMOVE_GROUPS_JSON" '
  def ids_from_users:
    [(.users // [])[] | .user_id] | map(select(. != null and . != ""));
  def ids_from_groups:
    [(.groups // [])[] | .group_id] | map(select(. != null and . != ""));
  def uniq:
    reduce .[] as $id ([]; if index($id) then . else . + [$id] end);
  def apply($ids; $remove; $add):
    (($ids - $remove) + $add) | uniq;
  def bucket($name):
    {
      userIds: (.data[$name] | ids_from_users | uniq),
      groupIds: (.data[$name] | ids_from_groups | uniq)
    };
  {
    designer: bucket("designer"),
    operator: bucket("operator"),
    viewer: bucket("viewer")
  }
  | .[$role].userIds = apply(.[$role].userIds; $removeUsers; $addUsers)
  | .[$role].groupIds = apply(.[$role].groupIds; $removeGroups; $addGroups)
')" || die "failed to merge process roles"

printf '%s\n' "admin-processes-roles-modify: keeping the other role buckets; PUT sends the merged full set for ${PROCESS_ID}" >&2

printf '%s' "$PUT_BODY" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/admin/app/processes/${PROCESS_ID}/roles" \
  -H "Content-Type: application/json" \
  --data-stdin
