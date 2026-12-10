#!/usr/bin/env bash
# version: 0.29.8
# Update a manual task (PATCH /api/work/activities/manual-tasks/:id). Omit attachmentFileIds to keep current files.
# File: work-manual-tasks-update.sh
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

JSON keys are camelCase: status, outcome, pauseReason, description, kbArticleId,
estimatedEffortMinutes, actualEffortMinutes, wbsPath, wbsBillingCode, phase, workStream,
executionCalendarWindowStartAt, executionCalendarWindowEndAt, actualStartAt, predecessorIds.
Pass a payload file, --kb-article, or both. --kb-article wins over kbArticleId in the file.
--kb-article <uuid> sends that id. --kb-article none, or an empty value, sends ""
which stores null. A JSON null would leave the link unchanged, so this flag does not send null.
Omit kbArticleId to leave the current article in place.
Omit attachmentFileIds unless you intend to replace the attachment set.
An omitted attachmentFileIds key keeps the current files. A present key, including [], replaces them.
status: new, in_progress, paused, complete.
outcome: succeeded, cancelled, failed, skipped.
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

cleanup() {
  if [[ -n "${TMP_BODY:-}" && -f "$TMP_BODY" ]]; then
    rm -f "$TMP_BODY"
  fi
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

[[ -n "$PAYLOAD_FILE" || "$KB_MODE" != "keep" ]] || usage
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
if [[ -n "$PAYLOAD_FILE" ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: $PAYLOAD_FILE"
  jq -e 'type == "object"' "$PAYLOAD_FILE" >/dev/null || die "payload must be a JSON object"
  if jq -e 'has("attachmentFileIds")' "$PAYLOAD_FILE" >/dev/null; then
    echo "work-manual-tasks-update: warning: attachmentFileIds replaces the attachment set. Omit attachmentFileIds to keep the current files." >&2
  fi
fi

resolve_auth
trap cleanup EXIT
if [[ "$KB_MODE" == "keep" ]]; then
  bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/work/activities/manual-tasks/${ENTITY_ID}" \
    -H "Content-Type: application/json" \
    --data-binary "@${PAYLOAD_FILE}"
else
  TMP_BODY="$(mktemp)"
  if [[ -n "$PAYLOAD_FILE" ]]; then
    jq -c --arg mode "$KB_MODE" --arg value "$KB_VALUE" \
      '.kbArticleId = (if $mode == "clear" then "" else $value end)' \
      "$PAYLOAD_FILE" > "$TMP_BODY" || die "could not apply --kb-article"
  elif [[ "$KB_MODE" == "clear" ]]; then
    printf '%s' '{"kbArticleId":""}' > "$TMP_BODY"
  else
    jq -nc --arg value "$KB_VALUE" '{kbArticleId: $value}' > "$TMP_BODY" || die "could not build kbArticleId"
  fi
  bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/work/activities/manual-tasks/${ENTITY_ID}" \
    -H "Content-Type: application/json" \
    --data-binary "@${TMP_BODY}"
fi
