#!/usr/bin/env bash
# version: 0.29.7
# Delete standard accounts and bots by explicit UUID (POST /api/admin/org/users/delete).
# File: org-users-delete.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/users/delete from a JSON file or from explicit UUIDs.
# - Refuses "*" and "all". Optional successor_user_id for the staff-tree root.

set -euo pipefail

die() {
  echo "org-users-delete: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-users-delete.sh <payload.json>
       org-users-delete.sh -
       org-users-delete.sh [--successor-user-id <uuid>] <user_uuid> [user_uuid ...]

DESTRUCTIVE. Deletes the named accounts. There is no undo and no wildcard
(do not pass * or all). Pass explicit UUIDs. Read each id with org-user-get.sh
or org-bot-get.sh and confirm it before calling this script.

A system account in the selection fails the whole call (ADM_ORG-ERR-007) and
deletes nothing. Deleting the staff-tree root that still has direct reports
requires --successor-user-id (or successor_user_id in the JSON). An external
organization head cannot be deleted while other standard members remain
(ADM_ORG-ERR-045).

POST /api/admin/org/users/delete
Success code: ADM_ORG-SUC-005
Permission: adminOrg:users:delete or adminOrg:bots:delete
Body: {"user_ids":["<uuid>", ...], "successor_user_id":"<uuid>"}
The key is user_ids, not ids. data.deleted is how many rows were removed.
Ids that are not in the table do not fail the call. Duplicate UUIDs are sent once.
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

# Reject a wildcard token before it can be sent.
refuse_wildcard() {
  local token="$1"
  if [[ "$token" == "all" || "$token" == "*" ]]; then
    die "refusing '${token}': pass explicit UUIDs, not a wildcard or all"
  fi
}

# Validate a delete body without printing it. user_ids are UUIDs, not wildcards.
validate_delete_payload() {
  printf '%s' "$PAYLOAD" | jq -e '
    def is_uuid:
      type == "string"
      and test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
    def banned:
      type == "string" and ((ascii_downcase == "all") or . == "*");
    type == "object"
    and (.user_ids | type == "array" and length >= 1)
    and all(.user_ids[]; (banned | not) and is_uuid)
    and (
      (has("successor_user_id") | not)
      or .successor_user_id == null
      or (.successor_user_id | is_uuid)
    )
  ' >/dev/null 2>&1 || die "payload must be {\"user_ids\":[uuid, ...]} with an optional successor_user_id UUID; wildcards are refused"
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi
if [[ $# -lt 1 ]]; then
  print_usage >&2
  die "expected a JSON file, -, or at least one user uuid"
fi
case "$1" in
  --help|-h) die "--help does not take other arguments" ;;
esac

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

MODE="cli"
if [[ "$1" == "-" ]]; then
  MODE="payload"
elif [[ "$1" != --* ]] && [[ -f "$1" ]] && ! is_uuid "$(printf '%s' "$1" | xargs)"; then
  MODE="payload"
elif [[ "$1" == *.json || "$1" == */* ]]; then
  [[ -f "$1" ]] || die "payload file not found: $1"
  MODE="payload"
fi

if [[ "$MODE" == "payload" ]]; then
  [[ $# -eq 1 ]] || die "payload mode does not take extra arguments"
  if [[ "$1" == "-" ]]; then
    PAYLOAD="$(cat)"
  else
    PAYLOAD="$(cat -- "$1")"
  fi
  [[ -n "$PAYLOAD" ]] || die "payload is empty"
  validate_delete_payload
  REQUEST_BODY="$PAYLOAD"
else
  SUCCESSOR=""
  DEDUPED=()
  SEEN="|"
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --successor-user-id)
        shift
        [[ $# -gt 0 ]] || die "missing value after --successor-user-id"
        SUCCESSOR="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
        refuse_wildcard "$SUCCESSOR"
        is_uuid "$SUCCESSOR" || die "successor-user-id must be a UUID"
        ;;
      *)
        id="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
        [[ -n "$id" ]] || die "empty UUID argument"
        refuse_wildcard "$id"
        is_uuid "$id" || die "not a UUID: ${id}"
        case "$SEEN" in
          *"|${id}|"*) ;;
          *)
            SEEN="${SEEN}|${id}|"
            DEDUPED+=("$id")
            ;;
        esac
        ;;
    esac
    shift
  done
  [[ ${#DEDUPED[@]} -ge 1 ]] || die "expected at least one user uuid"
  if [[ -n "$SUCCESSOR" ]]; then
    REQUEST_BODY="$(printf '%s\n' "${DEDUPED[@]+"${DEDUPED[@]}"}" | jq -Rsc --arg successor "$SUCCESSOR" '
      split("\n") | map(select(length > 0)) | {user_ids: ., successor_user_id: $successor}
    ')"
  else
    REQUEST_BODY="$(printf '%s\n' "${DEDUPED[@]+"${DEDUPED[@]}"}" | jq -Rsc '
      split("\n") | map(select(length > 0)) | {user_ids: .}
    ')"
  fi
fi

resolve_request
printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/users/delete" \
  -H "Content-Type: application/json" \
  --data-binary @-
