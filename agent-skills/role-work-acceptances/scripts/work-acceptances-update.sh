#!/usr/bin/env bash
# version: 0.29.20
# Decide or update an acceptance (PATCH /api/work/activities/acceptances/:id).
# File: work-acceptances-update.sh
#
# Changes in v0.29.20:
# - Optional flags --assigned-user and --claim. --claim assigns the caller and
#   sends claim true. The assigned group is immutable, so there is no --assigned-group.
#   A flag-only call is allowed. Existing payload keys stay.
# - Status is new or complete. There is no in_progress and no actualStartAt.
#   An unassigned group member may claim and decide in one PATCH.
#
# Changes in v0.29.8:
# - PATCH keys use wbsPath, executionCalendarWindowStartAt,
#   executionCalendarWindowEndAt, and actualStartAt.
#
# Changes in v0.28.18:
# - Usage notes that role.work.admin (work:acceptances:update:all) sets can_manage alongside the assigned user or an assigned-group member.
#
# Changes in v0.28.13:
# - Resolve role-request.sh through role-basic instead of role-auth.
#
# Changes in v0.28.3:
# - Initial script: PATCH /api/work/activities/acceptances/:id with a camelCase JSON object.
# - Warns when attachmentFileIds is present because that key replaces attachments.

set -euo pipefail

die() {
  echo "work-acceptances-update: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: work-acceptances-update.sh <acceptance_uuid> [<payload.json>]
       [--assigned-user <uuid>|clear] [--claim]

JSON keys are camelCase: status, outcome, acceptanceNotes, rejectionNotes, description,
attachmentFileIds, wbsPath, phase, workStream, executionCalendarWindowStartAt,
executionCalendarWindowEndAt, predecessorIds, assignedUserId, claim.
Pass a payload file, one of the flags, or both. Flags win over the matching payload keys.
--assigned-user accepts a UUID, or clear / none / "" to store null.
--claim assigns the calling bot and sends claim true. It cannot be combined with
--assigned-user clear or with a different assigned user.
Do not send assignedGroupId. The assigned group is immutable on an acceptance.
Omit attachmentFileIds unless you intend to replace the attachment set.
status: new, complete. outcome: accepted, rejected.
rejected requires rejectionNotes of at least 10 characters.
Execution requires can_execute (the assigned user, or role.work.admin with work:acceptances:update:all).
An unassigned group member with can_claim may complete in the same PATCH.
Claim, unassign, and in-group handoff use can_claim, can_unassign, and can_assign_user.
EOF
  exit 1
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

trim() {
  printf '%s' "$1" | xargs
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

is_clear_token() {
  local lowered
  lowered="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  [[ -z "$1" || "$lowered" == "clear" || "$lowered" == "none" ]]
}

cleanup() {
  if [[ -n "${TMP_BODY:-}" ]]; then
    rm -f "$TMP_BODY" "${TMP_BODY}.next"
  fi
}

# GET /api/auth/profile is 403 for a bot. Self keys carry bot_user_id.
resolve_caller_user_id() {
  local body uid
  body="$(bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/bot/self/keys")" || {
    printf '%s\n' "$body"
    die "failed to read bot_user_id from GET /api/admin/org/bot/self/keys"
  }
  uid="$(printf '%s' "$body" | jq -r '
    if .success != true then empty
    else ([.data.keys[]?.bot_user_id] | map(select(type == "string" and . != "")) | unique | .[0] // empty)
    end
  ')" || die "could not parse bot_user_id"
  is_uuid "$uid" || die "bot_user_id is missing from GET /api/admin/org/bot/self/keys"
  printf '%s' "$uid"
}

[[ $# -ge 1 ]] || usage
case "$1" in
  --help|-h) usage ;;
esac
ENTITY_ID="$(trim "$1")"
shift
[[ -n "$ENTITY_ID" ]] || usage
is_uuid "$ENTITY_ID" || die "not a UUID: $ENTITY_ID"

PAYLOAD_FILE=""
USER_MODE="keep"
USER_VALUE=""
CLAIM="0"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage ;;
    --assigned-user)
      shift
      [[ $# -gt 0 ]] || die "missing value after --assigned-user"
      raw="$(trim "$1")"
      if is_clear_token "$raw"; then
        USER_MODE="clear"
        USER_VALUE=""
      else
        is_uuid "$raw" || die "assigned-user must be a UUID, clear, none, or empty"
        USER_MODE="set"
        USER_VALUE="$raw"
      fi
      ;;
    --claim)
      CLAIM="1"
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      [[ -z "$PAYLOAD_FILE" ]] || die "unexpected argument: $1"
      PAYLOAD_FILE="$1"
      ;;
  esac
  shift
done

[[ -n "$PAYLOAD_FILE" || "$USER_MODE" != "keep" || "$CLAIM" == "1" ]] || usage
if [[ "$CLAIM" == "1" && "$USER_MODE" == "clear" ]]; then
  die "--claim cannot be combined with --assigned-user clear"
fi
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
if [[ -n "$PAYLOAD_FILE" ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: $PAYLOAD_FILE"
  jq -e 'type == "object"' "$PAYLOAD_FILE" >/dev/null || die "payload must be a JSON object"
  if jq -e 'has("attachmentFileIds")' "$PAYLOAD_FILE" >/dev/null; then
    echo "work-acceptances-update: warning: attachmentFileIds replaces the attachment set. Omit attachmentFileIds to keep the current files." >&2
  fi
  if jq -e 'has("assignedGroupId")' "$PAYLOAD_FILE" >/dev/null; then
    echo "work-acceptances-update: warning: assignedGroupId is immutable on an acceptance. A changed group is WORK_AC-ERR-002." >&2
  fi
fi

resolve_auth
trap cleanup EXIT
if [[ "$CLAIM" == "1" ]]; then
  CALLER_ID="$(resolve_caller_user_id)"
  if [[ "$USER_MODE" == "set" && "$USER_VALUE" != "$CALLER_ID" ]]; then
    die "--claim assigns the calling bot; --assigned-user must be that bot or omitted"
  fi
  USER_MODE="set"
  USER_VALUE="$CALLER_ID"
fi

TMP_BODY="$(mktemp)"
if [[ -n "$PAYLOAD_FILE" ]]; then
  jq -c '.' "$PAYLOAD_FILE" > "$TMP_BODY" || die "could not read the payload"
else
  printf '%s' '{}' > "$TMP_BODY"
fi
if [[ "$USER_MODE" != "keep" ]]; then
  jq -c --arg mode "$USER_MODE" --arg value "$USER_VALUE" \
    '.assignedUserId = (if $mode == "clear" then "" else $value end)' \
    "$TMP_BODY" > "${TMP_BODY}.next" || die "could not apply --assigned-user"
  mv "${TMP_BODY}.next" "$TMP_BODY"
fi
if [[ "$CLAIM" == "1" ]]; then
  jq -c '.claim = true' "$TMP_BODY" > "${TMP_BODY}.next" || die "could not apply --claim"
  mv "${TMP_BODY}.next" "$TMP_BODY"
fi
bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/work/activities/acceptances/${ENTITY_ID}" \
  -H "Content-Type: application/json" \
  --data-binary "@${TMP_BODY}"
