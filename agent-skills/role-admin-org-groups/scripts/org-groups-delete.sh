#!/usr/bin/env bash
# version: 0.29.7
# Bulk-delete organization groups by explicit UUID (POST /api/admin/org/groups/delete).
# File: org-groups-delete.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/groups/delete with {"group_ids":[...]}.
# - Refuses a wildcard, validates UUIDs, and sends each id once.

set -euo pipefail

die() {
  printf '%s\n' "org-groups-delete: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-groups-delete.sh <group_uuid> [group_uuid ...]
       org-groups-delete.sh --payload <payload.json>

DESTRUCTIVE. Deletes the named groups. There is no undo and no wildcard
(do not pass * or all). Confirm each id with org-group-get.sh before calling
this script. One system group (is_system true) rejects the whole batch with
HTTP 403 ADM_ORG-ERR-004 and deletes nothing. An id that is not a group does
not fail the call. data.deleted is how many rows were removed.

POST /api/admin/org/groups/delete
Success code: ADM_ORG-SUC-009
Permission: adminOrg:groups:delete:all
Body: {"group_ids":["<uuid>", ...]}

Duplicate UUIDs are sent once, in first-seen order. --payload must be a JSON
object whose group_ids array is non-empty. Do not combine --payload with
positional UUIDs. Each deleted group publishes groups.group.deleted. Each
active member publishes users.user.removed_from_group or
users.bot.removed_from_group.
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
      POSITIONAL+=("$1")
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ -n "$PAYLOAD" && ${#POSITIONAL[@]} -gt 0 ]]; then
  die "pass positional UUIDs or --payload, not both"
fi

if [[ -n "$PAYLOAD" ]]; then
  [[ -f "$PAYLOAD" ]] || die "payload file not found: ${PAYLOAD}"
  PAYLOAD_BODY="$(cat -- "$PAYLOAD")"
  [[ -n "$PAYLOAD_BODY" ]] || die "payload is empty"
  printf '%s' "$PAYLOAD_BODY" | jq -e -s '
    length == 1
    and (.[0] | type == "object")
    and (.[0].group_ids | type == "array")
    and (.[0].group_ids | length) >= 1
  ' >/dev/null || die "payload must be one JSON object with a non-empty group_ids array"
  while IFS= read -r raw; do
    append_uuid "$raw"
  done < <(printf '%s' "$PAYLOAD_BODY" | jq -r -s '.[0].group_ids[]')
elif [[ ${#POSITIONAL[@]} -gt 0 ]]; then
  for raw in ${POSITIONAL[@]+"${POSITIONAL[@]}"}; do
    append_uuid "$raw"
  done
else
  print_usage >&2
  die "expected at least one group UUID, or --payload"
fi

[[ ${#DEDUPED[@]} -ge 1 ]] || die "expected at least one group UUID"

REQUEST_BODY="$(printf '%s\n' "${DEDUPED[@]+"${DEDUPED[@]}"}" | jq -Rsc 'split("\n") | map(select(length > 0)) | {group_ids: .}')"

resolve_auth
printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/org/groups/delete \
  -H "Content-Type: application/json" \
  --data-binary @-
