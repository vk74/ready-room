#!/usr/bin/env bash
# version: 0.29.8
# Decide or update an acceptance when can_manage is true (PATCH /api/work/activities/acceptances/:id).
# File: work-acceptances-update.sh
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
Usage: work-acceptances-update.sh <acceptance_uuid> <payload.json>

JSON keys are camelCase: status, outcome, acceptanceNotes, rejectionNotes, description,
attachmentFileIds, wbsPath, phase, workStream, executionCalendarWindowStartAt,
executionCalendarWindowEndAt, actualStartAt, predecessorIds.
Omit attachmentFileIds unless you intend to replace the attachment set.
status: new, in_progress, complete. outcome: accepted, rejected.
rejected requires rejectionNotes of at least 10 characters.
The server allows the PATCH only when can_manage is true (the assigned user, a member of the assigned group, or role.work.admin, whose work:acceptances:update:all grant is an admin decision override).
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

[[ $# -eq 2 ]] || usage
case "$1" in
  --help|-h) usage ;;
esac
ENTITY_ID="$(trim "$1")"
PAYLOAD_FILE="$2"
[[ -n "$ENTITY_ID" ]] || usage
[[ "$ENTITY_ID" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]] || die "not a UUID: $ENTITY_ID"
[[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: $PAYLOAD_FILE"
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
jq -e 'type == "object"' "$PAYLOAD_FILE" >/dev/null || die "payload must be a JSON object"

if jq -e 'has("attachmentFileIds")' "$PAYLOAD_FILE" >/dev/null; then
  echo "work-acceptances-update: warning: attachmentFileIds replaces the attachment set. Omit attachmentFileIds to keep the current files." >&2
fi
resolve_auth
bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/work/activities/acceptances/${ENTITY_ID}" \
  -H "Content-Type: application/json" \
  --data-binary "@${PAYLOAD_FILE}"
