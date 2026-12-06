#!/usr/bin/env bash
# version: 0.28.18
# Edit one discussion message.
# File: chat-message-update.sh
#
# Changes in v0.28.18:
# - Inline flags: --body and repeatable --mention. A payload.json file in the
#   second position still works. hasAttachments stays a payload-file field.
#
# Changes in v0.28.13:
# - Moved into role-basic. Resolves role-request.sh from REQUEST_SCRIPT, this directory, then scripts/_lib.
#
# Changes in v0.28.3:
# - Initial script: PATCH /api/communications/messages/:id with a JSON body.

set -euo pipefail

die() {
  echo "chat-message-update: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: chat-message-update.sh <message_uuid> <payload.json>
       chat-message-update.sh <message_uuid> --body "<text>" [--mention <uuid>]...

payload.json is an object with at least one of body, mentionedUserIds, or hasAttachments.
A key that is omitted is left unchanged.
Inline flags send body and/or mentionedUserIds only. To set hasAttachments, pass a payload file.
A second argument that does not start with -- is still a payload file.
body, when present, must be a string of at most 8000 characters.
EOF
  exit 1
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${SCRIPT_DIR}/role-request.sh" "${SCRIPT_DIR}/_lib/role-request.sh"; do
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

[[ $# -ge 1 ]] || usage
case "$1" in
  --help|-h) usage ;;
esac
[[ $# -ge 2 ]] || usage

MESSAGE_ID="$(trim "$1")"
shift
is_uuid "$MESSAGE_ID" || die "not a UUID: $MESSAGE_ID"
command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ "$1" != --* ]]; then
  [[ $# -eq 1 ]] || usage
  PAYLOAD_FILE="$1"
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: $PAYLOAD_FILE"
  jq -e 'type == "object" and (has("body") or has("mentionedUserIds") or has("hasAttachments"))' "$PAYLOAD_FILE" >/dev/null \
    || die "payload must be a JSON object with at least one of body, mentionedUserIds, or hasAttachments"
  resolve_auth
  bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/communications/messages/${MESSAGE_ID}" \
    -H "Content-Type: application/json" \
    --data-binary "@${PAYLOAD_FILE}"
  exit 0
fi

BODY=""
BODY_SET=0
MENTIONS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      ;;
    --body)
      [[ "$BODY_SET" -eq 0 ]] || die "--body was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --body"
      BODY="$1"
      BODY_SET=1
      ;;
    --mention)
      shift
      [[ $# -gt 0 ]] || die "missing value after --mention"
      MENTION_ID="$(trim "$1")"
      is_uuid "$MENTION_ID" || die "not a UUID: $MENTION_ID"
      MENTIONS+=("$MENTION_ID")
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

MENTIONS_JSON='[]'
if [[ ${#MENTIONS[@]} -gt 0 ]]; then
  MENTIONS_JSON="$(printf '%s\n' "${MENTIONS[@]}" | jq -Rs 'split("\n") | map(select(length > 0))')"
fi

GENERATED_PAYLOAD="$(mktemp "${TMPDIR:-/tmp}/chat-update.XXXXXX")"
cleanup() {
  if [[ -n "${GENERATED_PAYLOAD:-}" && -f "$GENERATED_PAYLOAD" ]]; then
    rm -f "$GENERATED_PAYLOAD"
  fi
}
trap cleanup EXIT

jq -n \
  --arg body "$BODY" \
  --argjson include_body "$BODY_SET" \
  --argjson mentions "$MENTIONS_JSON" \
  '
  (if $include_body == 1 then {body: $body} else {} end)
  + (if ($mentions | length) > 0 then {mentionedUserIds: $mentions} else {} end)
  ' > "$GENERATED_PAYLOAD"

jq -e 'type == "object" and (has("body") or has("mentionedUserIds")) and ((has("body") | not) or (.body | type == "string" and length <= 8000))' "$GENERATED_PAYLOAD" >/dev/null \
  || die "update needs --body and/or at least one --mention, and body length must be <= 8000"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/communications/messages/${MESSAGE_ID}" \
  -H "Content-Type: application/json" \
  --data-binary "@${GENERATED_PAYLOAD}"
