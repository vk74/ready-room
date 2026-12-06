#!/usr/bin/env bash
# version: 0.28.18
# Remove files from an acceptance by reconciling the remaining attachment set.
# File: work-acceptances-attachments-remove.sh
#
# Changes in v0.28.18:
# - Initial script: GET /api/fs for entity_type=acceptance, drop the named ids, PATCH attachmentFileIds.

set -euo pipefail

die() {
  echo "work-acceptances-attachments-remove: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: work-acceptances-attachments-remove.sh <acceptance_uuid> <file_uuid> [file_uuid ...]

Removes the named files from an acceptance and keeps every other active file.
The script loads GET /api/fs?entity_type=acceptance&entity_id=<acceptance_uuid>,
drops the named ids (case-insensitive), and PATCHes
{"attachmentFileIds":[...]} . An empty array is sent when the last file is
removed. Order of the remaining ids is preserved.

Reconcile through this PATCH is required. Do not call DELETE /api/fs/:id.
A direct file delete does not write the Work history row for the attachment
change. The activity PATCH does, because the server reconciles the set inside
the acceptance update.

The script refuses to PATCH when none of the named ids are in the active set,
so a typo cannot look like a successful no-op. Ids that are absent are
reported on stderr when at least one named id does match.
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

if [[ "${1:-}" == "--help" || "${1:-}" == "-h" ]]; then
  usage
fi
[[ $# -ge 2 ]] || usage
ACCEPTANCE_ID="$(trim "$1")"
shift
[[ -n "$ACCEPTANCE_ID" ]] || usage
is_uuid "$ACCEPTANCE_ID" || die "not a UUID: $ACCEPTANCE_ID"

REMOVE_IDS=()
for raw in "$@"; do
  item="$(trim "$raw")"
  [[ -n "$item" ]] || die "empty file uuid"
  is_uuid "$item" || die "not a UUID: $item"
  REMOVE_IDS+=("$item")
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

LIST_BODY="$(bash "$AUTH_REQUEST_SCRIPT" GET "/api/fs?entity_type=acceptance&entity_id=${ACCEPTANCE_ID}")" \
  || { printf '%s\n' "$LIST_BODY"; die "failed to list current files for acceptance ${ACCEPTANCE_ID}"; }

CURRENT_IDS_JSON="$(printf '%s' "$LIST_BODY" | jq -c '
  def uuid: test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
  if .success != true or (.data | type) != "object" then
    error("file list envelope is missing data")
  else
    [(.data.items // [])[]?.file_id | select(type == "string" and uuid)]
  end
')" || die "unexpected response shape from GET /api/fs"

REMOVE_IDS_JSON="$(printf '%s\n' "${REMOVE_IDS[@]}" | jq -R . | jq -cs .)" || die "could not encode the file ids to remove"
PLAN_JSON="$(jq -cn --argjson cur "$CURRENT_IDS_JSON" --argjson drop "$REMOVE_IDS_JSON" '
  def norm: ascii_downcase;
  def is_dropped($id): any($drop[]; norm == ($id | norm));
  def was_active($id): any($cur[]; norm == ($id | norm));
  {
    kept: [ $cur[] | select(is_dropped(.) | not) ],
    matched: [ $drop[] | select(was_active(.)) ],
    missing: [ $drop[] | select(was_active(.) | not) ]
  }
')" || die "could not plan the attachment removal"

matched_count="$(printf '%s' "$PLAN_JSON" | jq '.matched | length')"
if [[ "$matched_count" -eq 0 ]]; then
  die "none of the file ids are active on acceptance ${ACCEPTANCE_ID}; refusing to PATCH"
fi

missing_count="$(printf '%s' "$PLAN_JSON" | jq '.missing | length')"
kept_count="$(printf '%s' "$PLAN_JSON" | jq '.kept | length')"
if [[ "$missing_count" -gt 0 ]]; then
  missing_list="$(printf '%s' "$PLAN_JSON" | jq -r '.missing | join(", ")')"
  echo "work-acceptances-attachments-remove: ${missing_count} file id(s) were not active and are ignored: ${missing_list}" >&2
fi
echo "work-acceptances-attachments-remove: removing ${matched_count} file id(s), keeping ${kept_count}" >&2

PAYLOAD="$(printf '%s' "$PLAN_JSON" | jq -c '{attachmentFileIds: .kept}')" || die "could not build the attachment payload"
printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/work/activities/acceptances/${ACCEPTANCE_ID}" \
  -H "Content-Type: application/json" \
  --data-binary @-
