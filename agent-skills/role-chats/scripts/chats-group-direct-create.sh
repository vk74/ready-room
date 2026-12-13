#!/usr/bin/env bash
# version: 0.29.12
# Create a group direct conversation.
# File: chats-group-direct-create.sh
#
# Changes in v0.29.12:
# - Initial script: POST /api/communications/conversations/group-direct.

set -euo pipefail

die() {
  printf '%s\n' "chats-group-direct-create: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-group-direct-create.sh <payload.json>
       chats-group-direct-create.sh --member <uuid> --member <uuid> [--member <uuid>]...
         [--title "<text>"]

POST /api/communications/conversations/group-direct
Success: 201 COM-SUC-009
data is the conversation summary. The conversation id is .data.id.

Body keys: participantUserIds (string UUIDs), optional title.
The server adds the caller. Distinct members including the caller must be 3..50.
Pass at least two other people. Passing your own id does not count twice.
More than 49 people besides you is 400 VAL-ERR-001.
title is optional. After trim it may be empty and must be at most 250 characters.
A payload file is the first argument when it does not start with --, and it takes no flags.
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

add_member() {
  local id norm existing
  id="$(trim_text "$1")"
  is_uuid "$id" || die "not a UUID: $id"
  is_nil_uuid "$id" && die "not a UUID: $id"
  norm="$(printf '%s' "$id" | tr '[:upper:]' '[:lower:]')"
  for existing in ${MEMBERS[@]+"${MEMBERS[@]}"}; do
    if [[ "$existing" == "$norm" ]]; then
      die "duplicate member: $norm"
    fi
  done
  MEMBERS+=("$norm")
}

validate_group_payload() {
  jq -e '
    def uuid: test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
    type == "object"
    and (.participantUserIds | type == "array" and length >= 2 and length <= 50)
    and (.participantUserIds | all(
      type == "string" and uuid and (ascii_downcase != "00000000-0000-0000-0000-000000000000")
    ))
    and ((.participantUserIds | map(ascii_downcase) | unique | length) >= 2)
    and ((has("title") | not) or (.title | type == "string" and (gsub("^\\s+|\\s+$"; "") | length) <= 250))
  ' "$1" >/dev/null \
    || die "payload must be an object with 2..50 distinct participantUserIds and an optional title of at most 250 characters"
}

post_payload() {
  resolve_auth
  bash "$AUTH_REQUEST_SCRIPT" POST "/api/communications/conversations/group-direct" \
    -H "Content-Type: application/json" \
    --data-stdin < "$1"
}

if [[ $# -lt 1 ]]; then
  die "expected a payload file or --member flags (see --help)"
fi
case "$1" in
  --help|-h)
    usage
    exit 0
    ;;
esac

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ "$1" != --* ]]; then
  [[ $# -eq 1 ]] || die "a payload file does not take extra arguments"
  [[ -f "$1" ]] || die "payload file not found: $1"
  validate_group_payload "$1"
  post_payload "$1"
  exit 0
fi

MEMBERS=()
TITLE=""
TITLE_SET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --member)
      shift
      [[ $# -gt 0 ]] || die "missing value after --member"
      add_member "$1"
      ;;
    --title)
      [[ "$TITLE_SET" -eq 0 ]] || die "--title was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --title"
      TITLE="$(trim_text "$1")"
      TITLE_SET=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ ${#MEMBERS[@]} -ge 2 ]] || die "at least two --member UUIDs are required"
[[ ${#MEMBERS[@]} -le 50 ]] || die "at most 50 --member UUIDs are accepted"
if [[ "$TITLE_SET" -eq 1 ]]; then
  TITLE_LEN="$(printf '%s' "$TITLE" | jq -Rs 'length')"
  [[ "$TITLE_LEN" -le 250 ]] || die "title must be at most 250 characters"
fi

GENERATED_PAYLOAD="$(mktemp "${TMPDIR:-/tmp}/chat-group.XXXXXX")"
cleanup() {
  if [[ -n "${GENERATED_PAYLOAD:-}" && -f "$GENERATED_PAYLOAD" ]]; then
    rm -f "$GENERATED_PAYLOAD"
  fi
}
trap cleanup EXIT

MEMBERS_JSON="$(printf '%s\n' ${MEMBERS[@]+"${MEMBERS[@]}"} | jq -Rs 'split("\n") | map(select(length > 0))')"
jq -n \
  --argjson ids "$MEMBERS_JSON" \
  --arg title "$TITLE" \
  --argjson include_title "$TITLE_SET" \
  '{participantUserIds: $ids} + (if $include_title == 1 then {title: $title} else {} end)' \
  > "$GENERATED_PAYLOAD"

validate_group_payload "$GENERATED_PAYLOAD"
post_payload "$GENERATED_PAYLOAD"
