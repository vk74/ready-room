#!/usr/bin/env bash
# version: 0.29.20
# Remove support files on a service request by reconciling the remaining set through the work PATCH.
# File: work-requests-support-attachments-remove.sh
#
# Changes in v0.29.20:
# - The preserved status check accepts the eight stored statuses and rejects reopened.
# - Support-file edits stop at resolved, closed, cancelled, dropped, and failed.
#
# Changes in v0.28.18:
# - Initial script: drop named service_request_support file ids, then PATCH /work with the remaining set and the current work baseline.

set -euo pipefail

die() {
  echo "work-requests-support-attachments-remove: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: work-requests-support-attachments-remove.sh <request_uuid> <file_uuid> [<file_uuid>...]

Loads the active service_request_support file ids (GET /api/fs, data.items[].file_id),
reads the request, and PATCHes /api/work/requests/<request_uuid>/work.
The work body keeps priority, status, pause_reason, assigned_group_id (from group_id),
assigned_user_id, work_notes, and kb_article_id, and sets support_attachment_file_ids
to the ids that remain (snake_case). The array may be empty when the last support
file is removed. Success code WORK-SUC-003.

The caller needs capabilities.can_edit_support_attachments and must be able to read
the request. The request must be open: status must not be resolved, closed,
cancelled, dropped, or failed.

If none of the named ids are in the active set, the script exits non-zero and
does not PATCH. A reconcile through the work route is used instead of
DELETE /api/fs/:id because the work route records Work history and sends
notifications for the attachment change. Deleting the file row directly skips
that history and those notifications.

If capabilities.can_view_work_notes is false, the GET hides work_notes. This script
then sends null. When stored notes are non-empty the server refuses the PATCH
with WORK-ERR-002 and writes nothing.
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

cleanup() {
  if [[ -n "${TMP_BODY:-}" && -f "$TMP_BODY" ]]; then
    rm -f "$TMP_BODY"
  fi
}

# GET detail returns the assigned group as data.group_id. The PATCH key is
# assigned_group_id. support_attachment_file_ids stays off this object so the
# caller can set the remaining set explicitly. An empty array clears the zone.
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
    and ((.support_attachment_file_ids | type) == "array" and all(.support_attachment_file_ids[]; type == "string" and uuid))
  ' >/dev/null || die "merged work payload is invalid (priority 1..5, status, pause_reason when paused, assignment, work_notes at most 4000 characters, support_attachment_file_ids)"
}

[[ $# -ge 2 ]] || usage
case "$1" in
  --help|-h) usage ;;
esac
REQUEST_ID="$(trim "$1")"
shift
[[ -n "$REQUEST_ID" ]] || usage
is_uuid "$REQUEST_ID" || die "not a UUID: $REQUEST_ID"

REMOVE_IDS=()
for raw in "$@"; do
  item="$(trim "$raw")"
  [[ -n "$item" ]] || die "empty file uuid"
  is_uuid "$item" || die "not a UUID: $item"
  REMOVE_IDS+=("$item")
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth
trap cleanup EXIT

LIST_BODY="$(bash "$AUTH_REQUEST_SCRIPT" GET "/api/fs?entity_type=service_request_support&entity_id=${REQUEST_ID}")" \
  || { printf '%s\n' "$LIST_BODY"; die "failed to list current support files for request ${REQUEST_ID}"; }

CURRENT_IDS_JSON="$(printf '%s' "$LIST_BODY" | jq -c '
  def uuid: test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
  if .success != true or (.data | type) != "object" then
    error("file list envelope is missing data")
  else
    [(.data.items // [])[]?.file_id | select(type == "string" and uuid)]
  end
')" || die "unexpected response shape from GET /api/fs"

REMOVE_IDS_JSON="$(printf '%s\n' "${REMOVE_IDS[@]}" | jq -R . | jq -cs .)" || die "could not encode the file ids to remove"
# select emits its input, which is null under jq -n. Pipe $id so the arrays keep the UUIDs.
PLAN_JSON="$(jq -cn --argjson cur "$CURRENT_IDS_JSON" --argjson rm "$REMOVE_IDS_JSON" '
  def norm: ascii_downcase;
  {
    remaining: [ $cur[] as $id | select(any($rm[]; (. | norm) == ($id | norm)) | not) | $id ],
    matched: [ $rm[] as $id | select(any($cur[]; (. | norm) == ($id | norm))) | $id ],
    unmatched: [ $rm[] as $id | select(any($cur[]; (. | norm) == ($id | norm)) | not) | $id ]
  }
')" || die "could not compute the remaining file ids"

matched_count="$(printf '%s' "$PLAN_JSON" | jq '.matched | length')"
if [[ "$matched_count" -eq 0 ]]; then
  echo "work-requests-support-attachments-remove: none of these ids are active:" >&2
  printf '%s\n' "${REMOVE_IDS[@]}" >&2
  die "refusing to PATCH because no named file is in the active set"
fi
unmatched="$(printf '%s' "$PLAN_JSON" | jq -r '.unmatched[]?')"
if [[ -n "$unmatched" ]]; then
  echo "work-requests-support-attachments-remove: warning: not in the active set, left unchanged:" >&2
  printf '%s\n' "$unmatched" >&2
fi
REMAINING_JSON="$(printf '%s' "$PLAN_JSON" | jq -c '.remaining')" || die "could not read the remaining file ids"

BODY="$(bash "$AUTH_REQUEST_SCRIPT" GET "/api/work/requests/${REQUEST_ID}")" \
  || { printf '%s\n' "$BODY"; die "failed to read request ${REQUEST_ID}"; }
printf '%s' "$BODY" | jq -e '.success == true and (.data | type) == "object"' >/dev/null \
  || { printf '%s\n' "$BODY"; die "request detail envelope is missing data"; }
can_edit="$(printf '%s' "$BODY" | jq -r 'if .data.capabilities.can_edit_support_attachments == true then "true" else "false" end')"
status="$(printf '%s' "$BODY" | jq -r '.data.status // empty')"
if [[ "$can_edit" != "true" ]]; then
  die "capabilities.can_edit_support_attachments is false (status ${status:-unknown}). Support files stay unchanged unless that flag is true and status is not resolved, closed, cancelled, dropped, or failed."
fi

BASELINE="$(request_work_baseline "$BODY")" || die "could not build the work baseline from GET /api/work/requests/${REQUEST_ID}"
PAYLOAD="$(jq -nc --argjson base "$BASELINE" --argjson ids "$REMAINING_JSON" '$base + {support_attachment_file_ids: $ids}')" || die "could not build the work payload"
assert_work_payload "$PAYLOAD"

current_count="$(printf '%s' "$CURRENT_IDS_JSON" | jq 'length')"
final_count="$(printf '%s' "$REMAINING_JSON" | jq 'length')"
echo "work-requests-support-attachments-remove: active ${current_count}, removing ${matched_count} match(es), remaining ${final_count}" >&2

TMP_BODY="$(mktemp)"
printf '%s' "$PAYLOAD" > "$TMP_BODY"
bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/work/requests/${REQUEST_ID}/work" \
  -H "Content-Type: application/json" \
  --data-binary "@${TMP_BODY}"
