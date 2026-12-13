#!/usr/bin/env bash
# version: 0.29.12
# Post one message in a direct space or a channel the caller can post in.
# File: chats-message-post.sh
#
# Changes in v0.29.12:
# - conversation_id accepts a UUID or a channel number ch-XXXXXX.
# - Inline --thread-root sends threadRootId. A payload file may still include it.
#
# Changes in v0.29.7:
# - Initial script: POST /api/communications/conversations/:conversationId/messages.
# - Inline flags match chat-message-post.sh: --body, --reply-to, --mention, --has-attachments.

set -euo pipefail

die() {
  printf '%s\n' "chats-message-post: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-message-post.sh <conversation_id> <payload.json>
       chats-message-post.sh <conversation_id>
         --body "<text>" [--reply-to <uuid>] [--thread-root <uuid>]
         [--mention <uuid>]... [--has-attachments]
       chats-message-post.sh <conversation_id> --has-attachments

POST /api/communications/conversations/:conversationId/messages
Success: 201 COM-SUC-002

conversation_id is a UUID or a channel number ch-XXXXXX (any letter case).
A channel number is sent in lowercase.
payload.json is an object. body must be a non-empty string after trimming whitespace,
unless hasAttachments is true. If body is present it must be a string of at most 8000 characters.
Optional keys: replyToMessageId, mentionedUserIds, threadRootId.
threadRootId is channel-only and only when channel_mode is communications.
On a direct conversation, or on announcements, the server returns 400 VAL-ERR-001.
Do not send --reply-to or --thread-root on an announcements channel.
Inline flags build that same object. --has-attachments may be used without --body.
A second argument that does not start with -- is a payload file and takes no other arguments.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in \
      "${SCRIPT_DIR}/role-request.sh" \
      "${SCRIPT_DIR}/_lib/role-request.sh" \
      "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"
    do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

is_nil_uuid() {
  local lower
  lower="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  [[ "$lower" == "00000000-0000-0000-0000-000000000000" ]]
}

require_uuid() {
  local value="$1"
  is_uuid "$value" || die "not a UUID: $value"
  if is_nil_uuid "$value"; then
    die "not a UUID: $value"
  fi
}

set_conversation_ref() {
  local raw
  raw="$(trim_text "$1")"
  if is_uuid "$raw"; then
    is_nil_uuid "$raw" && die "not a UUID: $raw"
    CONVERSATION_REF="$raw"
    return 0
  fi
  if [[ "$raw" =~ ^[cC][hH]-[0-9a-zA-Z]{6}$ ]]; then
    CONVERSATION_REF="$(printf '%s' "$raw" | tr '[:upper:]' '[:lower:]')"
    return 0
  fi
  die "conversation id must be a UUID or a channel number ch-XXXXXX"
}

validate_post_payload() {
  jq -e '
    def uuid: test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
    type == "object"
    and (((.body | type == "string" and (gsub("^\\s+|\\s+$"; "") | length > 0))) or (.hasAttachments == true))
    and ((has("body") | not) or (.body | type == "string" and length <= 8000))
    and ((has("threadRootId") | not) or .threadRootId == null or (
      .threadRootId | type == "string" and uuid and (ascii_downcase != "00000000-0000-0000-0000-000000000000")
    ))
  ' "$1" >/dev/null \
    || die "payload must be a JSON object with a non-empty body or hasAttachments true, body length <= 8000, and threadRootId a UUID when set"
}

post_payload() {
  resolve_auth
  bash "$AUTH_REQUEST_SCRIPT" POST "/api/communications/conversations/$(printf '%s' "$CONVERSATION_REF" | jq -sRr @uri)/messages" \
    -H "Content-Type: application/json" \
    --data-stdin < "$1"
}

if [[ $# -lt 1 ]]; then
  die "conversation_id is required (see --help)"
fi
case "$1" in
  --help|-h)
    usage
    exit 0
    ;;
esac
[[ $# -ge 2 ]] || die "expected a payload file or inline flags (see --help)"

set_conversation_ref "$1"
shift
command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ "$1" != --* ]]; then
  [[ $# -eq 1 ]] || die "a payload file does not take extra arguments"
  PAYLOAD_FILE="$1"
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: $PAYLOAD_FILE"
  validate_post_payload "$PAYLOAD_FILE"
  post_payload "$PAYLOAD_FILE"
  exit 0
fi

BODY=""
BODY_SET=0
REPLY_TO=""
THREAD_ROOT=""
HAS_ATTACHMENTS=0
MENTIONS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --body)
      [[ "$BODY_SET" -eq 0 ]] || die "--body was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --body"
      BODY="$1"
      BODY_SET=1
      ;;
    --reply-to)
      [[ -z "$REPLY_TO" ]] || die "--reply-to was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --reply-to"
      REPLY_TO="$(trim_text "$1")"
      require_uuid "$REPLY_TO"
      ;;
    --thread-root)
      [[ -z "$THREAD_ROOT" ]] || die "--thread-root was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --thread-root"
      THREAD_ROOT="$(trim_text "$1")"
      require_uuid "$THREAD_ROOT"
      ;;
    --mention)
      shift
      [[ $# -gt 0 ]] || die "missing value after --mention"
      MENTION_ID="$(trim_text "$1")"
      require_uuid "$MENTION_ID"
      MENTIONS+=("$MENTION_ID")
      ;;
    --has-attachments)
      [[ "$HAS_ATTACHMENTS" -eq 0 ]] || die "--has-attachments was given twice"
      HAS_ATTACHMENTS=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

MENTIONS_JSON='[]'
if [[ ${#MENTIONS[@]} -gt 0 ]]; then
  MENTIONS_JSON="$(printf '%s\n' ${MENTIONS[@]+"${MENTIONS[@]}"} | jq -Rs 'split("\n") | map(select(length > 0))')"
fi

GENERATED_PAYLOAD="$(mktemp "${TMPDIR:-/tmp}/chat-post.XXXXXX")"
cleanup() {
  if [[ -n "${GENERATED_PAYLOAD:-}" && -f "$GENERATED_PAYLOAD" ]]; then
    rm -f "$GENERATED_PAYLOAD"
  fi
}
trap cleanup EXIT

jq -n \
  --arg body "$BODY" \
  --argjson include_body "$BODY_SET" \
  --arg reply "$REPLY_TO" \
  --arg thread_root "$THREAD_ROOT" \
  --argjson mentions "$MENTIONS_JSON" \
  --argjson has_attachments "$HAS_ATTACHMENTS" \
  '
  (if $include_body == 1 then {body: $body} else {} end)
  + (if $reply != "" then {replyToMessageId: $reply} else {} end)
  + (if $thread_root != "" then {threadRootId: $thread_root} else {} end)
  + (if ($mentions | length) > 0 then {mentionedUserIds: $mentions} else {} end)
  + (if $has_attachments == 1 then {hasAttachments: true} else {} end)
  ' > "$GENERATED_PAYLOAD"

validate_post_payload "$GENERATED_PAYLOAD"
post_payload "$GENERATED_PAYLOAD"
