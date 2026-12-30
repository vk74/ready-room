#!/usr/bin/env bash
# version: 0.29.20
# Remove requester files on a service request by reconciling the remaining set.
# File: work-requests-requester-attachments-remove.sh
#
# Changes in v0.29.20:
# - Requester-file edits stop at resolved, closed, cancelled, dropped, and failed.
#
# Changes in v0.28.18:
# - Initial script: GET /api/fs for entity_type=service_request, drop the named ids, then PATCH attachmentFileIds.

set -euo pipefail

die() {
  echo "work-requests-requester-attachments-remove: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: work-requests-requester-attachments-remove.sh <request_uuid> <file_uuid> [<file_uuid>...]

Loads the active service_request file ids (GET /api/fs, data.items[].file_id)
and PATCHes /api/work/requests/<request_uuid>/requester-attachments with the
ids that remain: {"attachmentFileIds": [...]} (camelCase). Success code
WORK-SUC-003. The array may be empty when the last file is removed.

The caller needs capabilities.can_edit_requester_attachments. The request must
be open: status must not be resolved, closed, cancelled, dropped, or failed.

If none of the named ids are in the active set, the script exits non-zero and
does not PATCH. A reconcile is used instead of DELETE /api/fs/:id because the
work route records Work history and sends notifications for the attachment change.
Deleting the file row directly skips that history and those notifications.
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

LIST_BODY="$(bash "$AUTH_REQUEST_SCRIPT" GET "/api/fs?entity_type=service_request&entity_id=${REQUEST_ID}")" \
  || { printf '%s\n' "$LIST_BODY"; die "failed to list current files for request ${REQUEST_ID}"; }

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
  echo "work-requests-requester-attachments-remove: none of these ids are active:" >&2
  printf '%s\n' "${REMOVE_IDS[@]}" >&2
  die "refusing to PATCH because no named file is in the active set"
fi
unmatched="$(printf '%s' "$PLAN_JSON" | jq -r '.unmatched[]?')"
if [[ -n "$unmatched" ]]; then
  echo "work-requests-requester-attachments-remove: warning: not in the active set, left unchanged:" >&2
  printf '%s\n' "$unmatched" >&2
fi

REMAINING_JSON="$(printf '%s' "$PLAN_JSON" | jq -c '.remaining')" || die "could not read the remaining file ids"
PAYLOAD="$(jq -cn --argjson ids "$REMAINING_JSON" '{attachmentFileIds: $ids}')" || die "could not build the attachment payload"
current_count="$(printf '%s' "$CURRENT_IDS_JSON" | jq 'length')"
final_count="$(printf '%s' "$REMAINING_JSON" | jq 'length')"
echo "work-requests-requester-attachments-remove: active ${current_count}, removing ${matched_count} match(es), remaining ${final_count}" >&2

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/work/requests/${REQUEST_ID}/requester-attachments" \
  -H "Content-Type: application/json" \
  --data-binary @-
