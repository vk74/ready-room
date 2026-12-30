#!/usr/bin/env bash
# version: 0.29.20
# Assign a service request's group, user, and priority without clearing the fields you leave out.
# File: work-requests-assign.sh
#
# Changes in v0.29.20:
# - --claim assigns the caller and sends claim true. The caller id comes from
#   GET /api/admin/org/bot/self/keys because GET /api/auth/profile is 403 for a bot.
# - --unassign clears the assigned user. --user-id none still does the same.
# - The preserved status check accepts the eight stored statuses and rejects reopened.
#
# Changes in v0.29.8:
# - The merged work payload checks estimated_effort_minutes and actual_effort_minutes.
#
# Changes in v0.28.13:
# - Preserve kb_article_id from the GET payload on every work-tab PATCH.
# - Resolve role-request.sh through role-basic instead of role-auth.
#
# Changes in v0.28.3:
# - Initial script: GET the request, overlay group, user, and priority, then PATCH /work.
# - none clears that assignee. An omitted flag keeps the current value.

set -euo pipefail

die() {
  echo "work-requests-assign: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: work-requests-assign.sh <request_uuid> [--group-id <uuid>|none]
       [--user-id <uuid>|none] [--unassign] [--claim] [--priority 1..5]

At least one flag is required.
--group-id none and --user-id none store null. --unassign is the same as --user-id none.
--claim assigns the calling bot and sends claim true. It cannot be combined with --unassign
or with --user-id of a different account. Omitting a flag keeps the current value.
Other work fields, including kb_article_id, are sent from the current row so this PATCH does not clear them.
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

require_jq() {
  command -v jq >/dev/null 2>&1 || die "required command not found: jq"
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

require_uuid() {
  is_uuid "$1" || die "not a UUID: $1"
}

cleanup() {
  if [[ -n "${TMP_BODY:-}" && -f "$TMP_BODY" ]]; then
    rm -f "$TMP_BODY"
  fi
}

fetch_request() {
  local id="$1" body
  body="$(bash "$AUTH_REQUEST_SCRIPT" GET "/api/work/requests/${id}")" || {
    printf '%s\n' "$body"
    die "failed to read request ${id}"
  }
  printf '%s' "$body"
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

# GET detail returns the assigned group as data.group_id. The PATCH key is
# assigned_group_id. Copy group_id into the baseline so an omitted group is kept.
request_work_baseline() {
  printf '%s' "$1" | jq -c '
    if .success != true or (.data | type) != "object" then
      error("request detail envelope is missing data")
    elif (.data.status | type) != "string" or .data.status == "" then
      error("request detail has no status")
    else
      {
        priority: (.data.priority // 3),
        status: .data.status,
        pause_reason: .data.pause_reason,
        assigned_group_id: (if .data.group_id != null then .data.group_id else .data.assigned_group_id end),
        assigned_user_id: .data.assigned_user_id,
        work_notes: .data.work_notes,
        kb_article_id: .data.kb_article_id
      }
    end
  '
}

assert_work_payload() {
  printf '%s' "$1" | jq -e '
    def uuid: test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
    (.priority | type) == "number" and .priority >= 1 and .priority <= 5 and .priority == (.priority | floor)
    and (.status == "new" or .status == "in_progress" or .status == "paused" or .status == "resolved" or .status == "closed" or .status == "cancelled" or .status == "dropped" or .status == "failed")
    and (if .status == "paused" then
          (.pause_reason == "awaiting_requester" or .pause_reason == "awaiting_third_party" or .pause_reason == "scheduled" or .pause_reason == "other")
        else true end)
    and ((.assigned_group_id == null) or ((.assigned_group_id | type) == "string" and (.assigned_group_id | uuid)))
    and ((.assigned_user_id == null) or ((.assigned_user_id | type) == "string" and (.assigned_user_id | uuid)))
    and ((.work_notes == null) or (.work_notes | type) == "string")
    and ((.kb_article_id == null) or (.kb_article_id == "") or ((.kb_article_id | type) == "string" and (.kb_article_id | uuid)))
    and ((has("estimated_effort_minutes") | not) or .estimated_effort_minutes == null or ((.estimated_effort_minutes | type) == "number" and .estimated_effort_minutes >= 0 and .estimated_effort_minutes == (.estimated_effort_minutes | floor)))
    and ((has("actual_effort_minutes") | not) or .actual_effort_minutes == null or ((.actual_effort_minutes | type) == "number" and .actual_effort_minutes >= 0 and .actual_effort_minutes == (.actual_effort_minutes | floor)))
    and ((has("watch_list") | not) or ((.watch_list | type) == "array" and all(.watch_list[]; type == "string" and uuid)))
    and ((has("claim") | not) or (.claim | type) == "boolean")
  ' >/dev/null || die "merged work payload is invalid (priority 1..5, status, pause_reason when paused, assignment, watch_list)"
}

send_work() {
  local id="$1" payload="$2"
  assert_work_payload "$payload"
  TMP_BODY="$(mktemp)"
  printf '%s' "$payload" > "$TMP_BODY"
  bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/work/requests/${id}/work" \
    -H "Content-Type: application/json" \
    --data-binary "@${TMP_BODY}"
}

[[ $# -ge 1 ]] || usage
case "$1" in
  --help|-h) usage ;;
esac
REQUEST_ID="$(trim "$1")"
shift
is_uuid "$REQUEST_ID" || die "not a UUID: $REQUEST_ID"

GROUP_MODE="keep"
GROUP_VALUE=""
USER_MODE="keep"
USER_VALUE=""
PRIORITY=""
CLAIM="0"
UNASSIGN="0"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage ;;
    --group-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --group-id"
      raw="$(trim "$1")"
      lowered="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')"
      if [[ "$lowered" == "none" ]]; then
        GROUP_MODE="set"
        GROUP_VALUE=""
      else
        is_uuid "$raw" || die "group-id must be a UUID or none"
        GROUP_MODE="set"
        GROUP_VALUE="$raw"
      fi
      ;;
    --user-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --user-id"
      raw="$(trim "$1")"
      lowered="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')"
      if [[ "$lowered" == "none" || -z "$raw" ]]; then
        USER_MODE="set"
        USER_VALUE=""
      else
        is_uuid "$raw" || die "user-id must be a UUID or none"
        USER_MODE="set"
        USER_VALUE="$raw"
      fi
      ;;
    --unassign)
      UNASSIGN="1"
      USER_MODE="set"
      USER_VALUE=""
      ;;
    --claim)
      CLAIM="1"
      ;;
    --priority)
      shift
      [[ $# -gt 0 ]] || die "missing value after --priority"
      PRIORITY="$(trim "$1")"
      [[ "$PRIORITY" =~ ^[1-5]$ ]] || die "priority must be an integer 1..5"
      ;;
    *) die "unknown argument: $1" ;;
  esac
  shift
done

[[ "$GROUP_MODE" == "set" || "$USER_MODE" == "set" || -n "$PRIORITY" || "$CLAIM" == "1" ]] || usage
if [[ "$CLAIM" == "1" && "$UNASSIGN" == "1" ]]; then
  die "--claim cannot be combined with --unassign"
fi
if [[ "$CLAIM" == "1" && "$USER_MODE" == "set" && -z "$USER_VALUE" ]]; then
  die "--claim cannot be combined with --user-id none"
fi

require_jq
resolve_auth
trap cleanup EXIT
if [[ "$CLAIM" == "1" ]]; then
  CALLER_ID="$(resolve_caller_user_id)"
  if [[ "$USER_MODE" == "set" && -n "$USER_VALUE" && "$USER_VALUE" != "$CALLER_ID" ]]; then
    die "--claim assigns the calling bot; --user-id must be that bot or omitted"
  fi
  USER_MODE="set"
  USER_VALUE="$CALLER_ID"
fi
BODY="$(fetch_request "$REQUEST_ID")" || die "failed to read request ${REQUEST_ID}"
BASELINE="$(request_work_baseline "$BODY")" || die "could not build the work baseline from GET /api/work/requests/${REQUEST_ID}"
OVERLAY="$(jq -n \
  --arg group_mode "$GROUP_MODE" \
  --arg group_value "$GROUP_VALUE" \
  --arg user_mode "$USER_MODE" \
  --arg user_value "$USER_VALUE" \
  --arg priority "$PRIORITY" \
  --arg claim "$CLAIM" \
  '{}
   | if $group_mode == "set" then .assigned_group_id = (if $group_value == "" then null else $group_value end) else . end
   | if $user_mode == "set" then .assigned_user_id = (if $user_value == "" then null else $user_value end) else . end
   | if $priority != "" then .priority = ($priority | tonumber) else . end
   | if $claim == "1" then .claim = true else . end')" || die "could not build the assignment overlay"
MERGED="$(jq -nc --argjson base "$BASELINE" --argjson overlay "$OVERLAY" '$base * $overlay')" || die "could not merge the assignment"
send_work "$REQUEST_ID" "$MERGED"
