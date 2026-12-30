#!/usr/bin/env bash
# version: 0.29.20
# Update a manual task (PATCH /api/work/activities/manual-tasks/:id). Omit attachmentFileIds to keep current files.
# File: work-manual-tasks-update.sh
#
# Changes in v0.29.20:
# - Optional flags --assigned-group, --assigned-user, --claim, and --work-notes.
#   --claim assigns the caller and sends claim true. Flags win over the payload file.
#   A flag-only call is allowed. Existing --kb-article and payload keys stay.
# - --outcome-notes writes outcomeNotes. HTTP outcome cancelled is refused by the
#   server (WORK_MT-ERR-006). skipped and failed need outcomeNotes of at least 10 characters.
#
# Changes in v0.29.8:
# - PATCH keys use estimatedEffortMinutes, actualEffortMinutes, wbsPath,
#   wbsBillingCode, executionCalendarWindowStartAt, executionCalendarWindowEndAt,
#   and actualStartAt.
#
# Changes in v0.28.13:
# - Accept --kb-article <uuid|none> and send kbArticleId. An empty string clears the link.
# - Resolve role-request.sh through role-basic instead of role-auth.
#
# Changes in v0.28.3:
# - Initial script: PATCH /api/work/activities/manual-tasks/:id with a JSON object.
# - Warns when attachmentFileIds is present because that key replaces attachments.

set -euo pipefail

die() {
  echo "work-manual-tasks-update: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: work-manual-tasks-update.sh <task_uuid> [<payload.json>] [--kb-article <uuid>|none]
       [--assigned-group <uuid>|clear] [--assigned-user <uuid>|clear] [--claim]
       [--work-notes <text>|clear] [--outcome-notes <text>]

JSON keys are camelCase: status, outcome, outcomeNotes, pauseReason, description, kbArticleId,
estimatedEffortMinutes, actualEffortMinutes, wbsPath, wbsBillingCode, phase, workStream,
executionCalendarWindowStartAt, executionCalendarWindowEndAt, actualStartAt, predecessorIds,
assignedGroupId, assignedUserId, claim, workNotes.
Pass a payload file, one of the flags, or both. Flags win over the matching payload keys.
--kb-article <uuid> sends that id. --kb-article none, or an empty value, sends ""
which stores null. A JSON null would leave the link unchanged, so this flag does not send null.
Omit kbArticleId to leave the current article in place.
--assigned-group and --assigned-user accept a UUID, or clear / none / "" to store null.
--claim assigns the calling bot and sends claim true. It cannot be combined with
--assigned-user clear or with a different assigned user.
--work-notes <text> sends workNotes. --work-notes clear, none, or "" stores null.
workNotes, when a string, must be at most 4000 characters.
--outcome-notes <text> sends outcomeNotes. skipped and failed require at least 10 characters.
Omit attachmentFileIds unless you intend to replace the attachment set.
An omitted attachmentFileIds key keeps the current files. A present key, including [], replaces them.
status: new, in_progress, paused, complete. in_progress or paused cannot return to new.
HTTP outcome: succeeded, failed, skipped. cancelled is refused (WORK_MT-ERR-006).
succeeded and failed require Start work first.
pauseReason when paused: awaiting_requester, awaiting_third_party, awaiting_parts, scheduled.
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
KB_MODE="keep"
KB_VALUE=""
GROUP_MODE="keep"
GROUP_VALUE=""
USER_MODE="keep"
USER_VALUE=""
CLAIM="0"
NOTES_MODE="keep"
NOTES_VALUE=""
OUTCOME_NOTES_SET="0"
OUTCOME_NOTES_VALUE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage ;;
    --kb-article)
      shift
      [[ $# -gt 0 ]] || die "missing value after --kb-article"
      raw="$(trim "$1")"
      lowered="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')"
      if [[ -z "$raw" || "$lowered" == "none" ]]; then
        KB_MODE="clear"
        KB_VALUE=""
      else
        is_uuid "$raw" || die "kb-article must be a UUID, none, or empty"
        KB_MODE="set"
        KB_VALUE="$raw"
      fi
      ;;
    --assigned-group)
      shift
      [[ $# -gt 0 ]] || die "missing value after --assigned-group"
      raw="$(trim "$1")"
      if is_clear_token "$raw"; then
        GROUP_MODE="clear"
        GROUP_VALUE=""
      else
        is_uuid "$raw" || die "assigned-group must be a UUID, clear, none, or empty"
        GROUP_MODE="set"
        GROUP_VALUE="$raw"
      fi
      ;;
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
    --work-notes)
      shift
      [[ $# -gt 0 ]] || die "missing value after --work-notes"
      raw="$(trim_text "$1")"
      if is_clear_token "$raw"; then
        NOTES_MODE="clear"
        NOTES_VALUE=""
      else
        NOTES_MODE="set"
        NOTES_VALUE="$raw"
      fi
      ;;
    --outcome-notes)
      shift
      [[ $# -gt 0 ]] || die "missing value after --outcome-notes"
      OUTCOME_NOTES_SET="1"
      OUTCOME_NOTES_VALUE="$(trim_text "$1")"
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

[[ -n "$PAYLOAD_FILE" || "$KB_MODE" != "keep" || "$GROUP_MODE" != "keep" || "$USER_MODE" != "keep" || "$CLAIM" == "1" || "$NOTES_MODE" != "keep" || "$OUTCOME_NOTES_SET" == "1" ]] || usage
if [[ "$CLAIM" == "1" && "$USER_MODE" == "clear" ]]; then
  die "--claim cannot be combined with --assigned-user clear"
fi
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
if [[ -n "$PAYLOAD_FILE" ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: $PAYLOAD_FILE"
  jq -e 'type == "object"' "$PAYLOAD_FILE" >/dev/null || die "payload must be a JSON object"
  if jq -e 'has("attachmentFileIds")' "$PAYLOAD_FILE" >/dev/null; then
    echo "work-manual-tasks-update: warning: attachmentFileIds replaces the attachment set. Omit attachmentFileIds to keep the current files." >&2
  fi
fi
if [[ "$NOTES_MODE" == "set" ]]; then
  printf '%s' "$NOTES_VALUE" | jq -e -R 'length <= 4000' >/dev/null || die "work-notes must be at most 4000 characters"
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
if [[ "$KB_MODE" != "keep" ]]; then
  jq -c --arg mode "$KB_MODE" --arg value "$KB_VALUE" \
    '.kbArticleId = (if $mode == "clear" then "" else $value end)' \
    "$TMP_BODY" > "${TMP_BODY}.next" || die "could not apply --kb-article"
  mv "${TMP_BODY}.next" "$TMP_BODY"
fi
if [[ "$GROUP_MODE" != "keep" ]]; then
  jq -c --arg mode "$GROUP_MODE" --arg value "$GROUP_VALUE" \
    '.assignedGroupId = (if $mode == "clear" then "" else $value end)' \
    "$TMP_BODY" > "${TMP_BODY}.next" || die "could not apply --assigned-group"
  mv "${TMP_BODY}.next" "$TMP_BODY"
fi
if [[ "$USER_MODE" != "keep" ]]; then
  jq -c --arg mode "$USER_MODE" --arg value "$USER_VALUE" \
    '.assignedUserId = (if $mode == "clear" then "" else $value end)' \
    "$TMP_BODY" > "${TMP_BODY}.next" || die "could not apply --assigned-user"
  mv "${TMP_BODY}.next" "$TMP_BODY"
fi
if [[ "$NOTES_MODE" != "keep" ]]; then
  jq -c --arg mode "$NOTES_MODE" --arg value "$NOTES_VALUE" \
    '.workNotes = (if $mode == "clear" then "" else $value end)' \
    "$TMP_BODY" > "${TMP_BODY}.next" || die "could not apply --work-notes"
  mv "${TMP_BODY}.next" "$TMP_BODY"
fi
if [[ "$CLAIM" == "1" ]]; then
  jq -c '.claim = true' "$TMP_BODY" > "${TMP_BODY}.next" || die "could not apply --claim"
  mv "${TMP_BODY}.next" "$TMP_BODY"
fi
if [[ "$OUTCOME_NOTES_SET" == "1" ]]; then
  jq -c --arg notes "$OUTCOME_NOTES_VALUE" '.outcomeNotes = $notes' "$TMP_BODY" > "${TMP_BODY}.next" || die "could not apply --outcome-notes"
  mv "${TMP_BODY}.next" "$TMP_BODY"
fi
outcome="$(jq -r '.outcome // empty' "$TMP_BODY")" || die "could not read outcome"
if [[ "$outcome" == "cancelled" ]]; then
  die "HTTP cannot complete a manual task as cancelled (WORK_MT-ERR-006)"
fi
if [[ "$outcome" == "skipped" || "$outcome" == "failed" ]]; then
  notes="$(jq -r '.outcomeNotes // empty' "$TMP_BODY")" || die "could not read outcomeNotes"
  printf '%s' "$notes" | jq -e -R 'length >= 10' >/dev/null || die "skipped and failed require outcomeNotes of at least 10 characters (WORK_MT-ERR-007)"
fi
bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/work/activities/manual-tasks/${ENTITY_ID}" \
  -H "Content-Type: application/json" \
  --data-binary "@${TMP_BODY}"
