#!/usr/bin/env bash
# version: 0.29.12
# Rename a group direct, or set a channel topic or archive flag.
# File: chats-conversation-update.sh
#
# Changes in v0.29.12:
# - Initial script: PATCH /api/communications/conversations/:conversationId.

set -euo pipefail

die() {
  printf '%s\n' "chats-conversation-update: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-conversation-update.sh <conversation_id> <payload.json>
       chats-conversation-update.sh <conversation_id> --title "<text>"
       chats-conversation-update.sh <conversation_id>
         [--topic "<text>"] [--archived true|false]

PATCH /api/communications/conversations/:conversationId
Success: 200 COM-SUC-010
data is the conversation summary.

conversation_id is a UUID or a channel number ch-XXXXXX (any letter case).
--title is group direct only, and only the owner may set it.
title is trimmed and may be empty. It must be at most 250 characters.
--topic and --archived are channel only. The caller must be the owner or hold
comms:channels:update:all. topic is 1..100 characters after trim.
Do not mix --title with --topic or --archived. At least one flag is required.
A payload file uses the same rule: title alone, or topic and/or isArchived.
Channel mode cannot be changed. A duplicate topic is 409 COM-ERR-005.
Changing the topic of a channel that stays archived is 409 COM-ERR-003.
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

validate_update_payload() {
  jq -e '
    type == "object"
    and (
      (
        has("title") and (.title | type == "string")
        and (has("topic") | not) and (has("isArchived") | not)
        and ((.title | gsub("^\\s+|\\s+$"; "") | length) <= 250)
      )
      or
      (
        (has("title") | not)
        and (has("topic") or has("isArchived"))
        and ((has("topic") | not) or (
          .topic | type == "string" and (gsub("^\\s+|\\s+$"; "") | length) >= 1
          and (gsub("^\\s+|\\s+$"; "") | length) <= 100
        ))
        and ((has("isArchived") | not) or (.isArchived | type == "boolean"))
      )
    )
  ' "$1" >/dev/null \
    || die "payload must set title alone, or topic and/or isArchived, with no mix of title and channel fields"
}

patch_payload() {
  resolve_auth
  bash "$AUTH_REQUEST_SCRIPT" PATCH "/api/communications/conversations/$(printf '%s' "$CONVERSATION_REF" | jq -sRr @uri)" \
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
[[ $# -ge 2 ]] || die "expected a payload file or at least one flag (see --help)"

set_conversation_ref "$1"
shift
command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ "$1" != --* ]]; then
  [[ $# -eq 1 ]] || die "a payload file does not take extra arguments"
  [[ -f "$1" ]] || die "payload file not found: $1"
  validate_update_payload "$1"
  patch_payload "$1"
  exit 0
fi

TITLE=""
TITLE_SET=0
TOPIC=""
TOPIC_SET=0
ARCHIVED=""
ARCHIVED_SET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --title)
      [[ "$TITLE_SET" -eq 0 ]] || die "--title was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --title"
      TITLE="$(trim_text "$1")"
      TITLE_SET=1
      ;;
    --topic)
      [[ "$TOPIC_SET" -eq 0 ]] || die "--topic was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --topic"
      TOPIC="$(trim_text "$1")"
      TOPIC_SET=1
      ;;
    --archived)
      [[ "$ARCHIVED_SET" -eq 0 ]] || die "--archived was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --archived"
      ARCHIVED="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
      case "$ARCHIVED" in
        true|false) ;;
        *) die "--archived must be true or false" ;;
      esac
      ARCHIVED_SET=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

if [[ "$TITLE_SET" -eq 1 && ( "$TOPIC_SET" -eq 1 || "$ARCHIVED_SET" -eq 1 ) ]]; then
  die "do not mix --title with --topic or --archived"
fi
if [[ "$TITLE_SET" -eq 0 && "$TOPIC_SET" -eq 0 && "$ARCHIVED_SET" -eq 0 ]]; then
  die "pass --title, or --topic, or --archived"
fi
if [[ "$TITLE_SET" -eq 1 ]]; then
  TITLE_LEN="$(printf '%s' "$TITLE" | jq -Rs 'length')"
  [[ "$TITLE_LEN" -le 250 ]] || die "title must be at most 250 characters"
fi
if [[ "$TOPIC_SET" -eq 1 ]]; then
  TOPIC_LEN="$(printf '%s' "$TOPIC" | jq -Rs 'length')"
  [[ "$TOPIC_LEN" -ge 1 && "$TOPIC_LEN" -le 100 ]] || die "topic must be 1..100 characters"
fi

GENERATED_PAYLOAD="$(mktemp "${TMPDIR:-/tmp}/chat-update.XXXXXX")"
cleanup() {
  if [[ -n "${GENERATED_PAYLOAD:-}" && -f "$GENERATED_PAYLOAD" ]]; then
    rm -f "$GENERATED_PAYLOAD"
  fi
}
trap cleanup EXIT

if [[ "$TITLE_SET" -eq 1 ]]; then
  jq -n --arg title "$TITLE" '{title: $title}' > "$GENERATED_PAYLOAD"
else
  jq -n \
    --arg topic "$TOPIC" \
    --argjson include_topic "$TOPIC_SET" \
    --argjson archived "${ARCHIVED:-false}" \
    --argjson include_archived "$ARCHIVED_SET" \
    '
    (if $include_topic == 1 then {topic: $topic} else {} end)
    + (if $include_archived == 1 then {isArchived: $archived} else {} end)
    ' > "$GENERATED_PAYLOAD"
fi

validate_update_payload "$GENERATED_PAYLOAD"
patch_payload "$GENERATED_PAYLOAD"
