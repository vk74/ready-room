#!/usr/bin/env bash
# version: 0.29.20
# Destructive-safe PATCH of service-request work fields. Reads the current row, merges the caller's patch, and sends the full overwrite set.
# File: work-requests-update-work.sh
#
# Changes in v0.29.20:
# - patch.json may include claim. A 1-click claim also sets assigned_user_id to the caller.
#   Prefer work-requests-assign.sh --claim for that path.
# - Payload status check accepts the eight stored statuses and rejects reopened.
#   resolved to closed is not a work-tab write. Drop uses drop_reason of at least 10 characters.
#
# Changes in v0.29.8:
# - Effort keys are estimated_effort_minutes and actual_effort_minutes.
# - Optional omit-preserves planning fields: wbs_path, wbs_billing_code, phase,
#   work_stream, the execution calendar window, and actual_start_at.
#
# Changes in v0.28.18:
# - Leave support_attachment_file_ids off the baseline so an ordinary PATCH preserves support files.
# - Reject work_notes longer than 4000 characters and validate an optional support_attachment_file_ids array.
# - Warn on camelCase supportAttachmentFileIds, and when support_attachment_file_ids replaces the whole set.
#
# Changes in v0.28.13:
# - Preserve kb_article_id from the GET payload unless --kb-article sets or clears it.
# - Resolve role-request.sh through role-basic instead of role-auth.
#
# Changes in v0.28.3:
# - Initial script: GET the request, merge patch.json over priority, status, pause_reason, assignment, and work_notes, then PATCH /work.
# - Maps response group_id onto request assigned_group_id so an omitted group is not cleared.

set -euo pipefail

die() {
  echo "work-requests-update-work: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: work-requests-update-work.sh <request_uuid> <patch.json> [--kb-article <uuid>|none]

patch.json is a JSON object of snake_case work fields merged over the current row:
  priority, status, pause_reason, assigned_group_id, assigned_user_id, work_notes,
  kb_article_id, watch_list, estimated_effort_minutes, actual_effort_minutes,
  wbs_path, wbs_billing_code, phase, work_stream,
  execution_calendar_window_start_at, execution_calendar_window_end_at, actual_start_at,
  support_attachment_file_ids, claim.
claim, when true, marks a 1-click self-claim. The patch must also set assigned_user_id
to the calling bot. Prefer work-requests-assign.sh --claim for that path.
Omitted assigned_group_id, assigned_user_id, work_notes, and kb_article_id are filled from the current request.
Omitting kb_article_id from both the patch and --kb-article keeps the current article.
--kb-article <uuid> sets kb_article_id. --kb-article none, or an empty value, sets kb_article_id to null.
The flag wins over kb_article_id in the patch.
Omitted watch_list, estimated_effort_minutes, actual_effort_minutes, wbs_path,
wbs_billing_code, phase, work_stream, execution_calendar_window_start_at,
execution_calendar_window_end_at, actual_start_at, and support_attachment_file_ids
stay omitted so the server keeps them.
wbs_path and wbs_billing_code are null or a string of at most 64 characters.
phase and work_stream are null or a string of at most 250 characters.
The three timestamps are null or a non-empty string.
watch_list, when present, replaces the whole watcher set.
support_attachment_file_ids, when present as an array, replaces the whole support attachment set.
An empty array clears it. null leaves the set unchanged.
Use work-requests-support-attachments-add.sh or work-requests-support-attachments-remove.sh
to add or remove files without listing every remaining id.
work_notes, when a string, must be at most 4000 characters.
status paused requires pause_reason: awaiting_requester, awaiting_third_party, scheduled, or other.
priority is 1..5. Writable status: new, in_progress, paused, resolved, dropped.
A drop needs drop_reason of at least 10 characters. Prefer work-requests-drop.sh.
resolved to closed is auto-close or BPMN only. Reopen is work-requests-reopen.sh
or PATCH in_progress from resolved.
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

# GET detail returns the assigned group as data.group_id. The PATCH key is
# assigned_group_id. Copy group_id into the baseline so an omitted group is kept.
# support_attachment_file_ids is not part of the baseline. Omitting it preserves
# the support files. A patch that includes the key replaces the set.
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
    and ((.work_notes == null) or ((.work_notes | type) == "string" and (.work_notes | length) <= 4000))
    and ((.kb_article_id == null) or (.kb_article_id == "") or ((.kb_article_id | type) == "string" and (.kb_article_id | uuid)))
    and ((has("estimated_effort_minutes") | not) or .estimated_effort_minutes == null or ((.estimated_effort_minutes | type) == "number" and .estimated_effort_minutes >= 0 and .estimated_effort_minutes == (.estimated_effort_minutes | floor)))
    and ((has("actual_effort_minutes") | not) or .actual_effort_minutes == null or ((.actual_effort_minutes | type) == "number" and .actual_effort_minutes >= 0 and .actual_effort_minutes == (.actual_effort_minutes | floor)))
    and ((has("wbs_path") | not) or .wbs_path == null or ((.wbs_path | type) == "string" and (.wbs_path | length) <= 64))
    and ((has("wbs_billing_code") | not) or .wbs_billing_code == null or ((.wbs_billing_code | type) == "string" and (.wbs_billing_code | length) <= 64))
    and ((has("phase") | not) or .phase == null or ((.phase | type) == "string" and (.phase | length) <= 250))
    and ((has("work_stream") | not) or .work_stream == null or ((.work_stream | type) == "string" and (.work_stream | length) <= 250))
    and ((has("execution_calendar_window_start_at") | not) or .execution_calendar_window_start_at == null or ((.execution_calendar_window_start_at | type) == "string" and .execution_calendar_window_start_at != ""))
    and ((has("execution_calendar_window_end_at") | not) or .execution_calendar_window_end_at == null or ((.execution_calendar_window_end_at | type) == "string" and .execution_calendar_window_end_at != ""))
    and ((has("actual_start_at") | not) or .actual_start_at == null or ((.actual_start_at | type) == "string" and .actual_start_at != ""))
    and ((has("watch_list") | not) or ((.watch_list | type) == "array" and all(.watch_list[]; type == "string" and uuid)))
    and ((has("support_attachment_file_ids") | not) or .support_attachment_file_ids == null or ((.support_attachment_file_ids | type) == "array" and all(.support_attachment_file_ids[]; type == "string" and uuid)))
    and ((has("claim") | not) or (.claim | type) == "boolean")
  ' >/dev/null || die "merged work payload is invalid (priority 1..5, status, pause_reason when paused, assignment, work_notes at most 4000 characters, watch_list, support_attachment_file_ids)"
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

[[ $# -ge 2 ]] || usage
case "$1" in
  --help|-h) usage ;;
esac
REQUEST_ID="$(trim "$1")"
PATCH_FILE="$2"
shift 2
[[ -n "$REQUEST_ID" ]] || usage
is_uuid "$REQUEST_ID" || die "not a UUID: $REQUEST_ID"
[[ -f "$PATCH_FILE" ]] || die "patch file not found: $PATCH_FILE"

KB_MODE="keep"
KB_VALUE=""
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
    *) die "unknown argument: $1" ;;
  esac
  shift
done

require_jq
jq -e 'type == "object"' "$PATCH_FILE" >/dev/null || die "patch must be a JSON object"
if jq -e 'has("assignedGroupId") or has("assignedUserId") or has("workNotes") or has("pauseReason") or has("watchList") or has("estimatedEffortMinutes") or has("actualEffortMinutes") or has("wbsPath") or has("wbsBillingCode") or has("workStream") or has("executionCalendarWindowStartAt") or has("executionCalendarWindowEndAt") or has("actualStartAt") or has("kbArticleId") or has("supportAttachmentFileIds")' "$PATCH_FILE" >/dev/null; then
  echo "work-requests-update-work: warning: work PATCH keys are snake_case. camelCase keys are ignored by the server." >&2
fi
if jq -e 'has("watch_list")' "$PATCH_FILE" >/dev/null; then
  echo "work-requests-update-work: warning: watch_list replaces the whole watcher set. Use work-requests-watchers-add.sh to add without dropping current watchers." >&2
fi
if jq -e 'has("support_attachment_file_ids")' "$PATCH_FILE" >/dev/null; then
  echo "work-requests-update-work: warning: support_attachment_file_ids replaces the whole support attachment set. Use work-requests-support-attachments-add.sh or work-requests-support-attachments-remove.sh to add or remove without listing every remaining file." >&2
fi
if jq -e 'length == 0' "$PATCH_FILE" >/dev/null && [[ "$KB_MODE" == "keep" ]]; then
  echo "work-requests-update-work: warning: an empty patch still rewrites the current work fields and the server records an update." >&2
fi

resolve_auth
trap cleanup EXIT
BODY="$(fetch_request "$REQUEST_ID")" || die "failed to read request ${REQUEST_ID}"
BASELINE="$(request_work_baseline "$BODY")" || die "could not build the work baseline from GET /api/work/requests/${REQUEST_ID}"
MERGED="$(jq -nc --argjson base "$BASELINE" --slurpfile patch "$PATCH_FILE" '$base * $patch[0]')" || die "could not merge the patch"
if [[ "$KB_MODE" != "keep" ]]; then
  MERGED="$(jq -nc --argjson base "$MERGED" --arg mode "$KB_MODE" --arg value "$KB_VALUE" \
    '$base | .kb_article_id = (if $mode == "clear" then null else $value end)')" || die "could not apply --kb-article"
fi
send_work "$REQUEST_ID" "$MERGED"
