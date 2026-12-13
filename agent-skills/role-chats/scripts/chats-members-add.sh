#!/usr/bin/env bash
# version: 0.29.12
# Add members to a group direct conversation.
# File: chats-members-add.sh
#
# Changes in v0.29.12:
# - Initial script: POST /api/communications/conversations/:conversationId/members.

set -euo pipefail

die() {
  printf '%s\n' "chats-members-add: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-members-add.sh <conversation_id> <payload.json>
       chats-members-add.sh <conversation_id> --user <uuid> [--user <uuid>]...

POST /api/communications/conversations/:conversationId/members
Body: {"userIds":["<uuid>", ...]}
Success: 200 COM-SUC-011
data.conversation_id and data.members.

conversation_id is a UUID or a channel number ch-XXXXXX.
This route is group direct only. A channel returns 409 COM-ERR-003.
The owner adds members. On a 1:1, only the user who opened it may add people;
that turns the pair into a group and makes the opener the owner.
The caller is dropped from userIds. At least one other user is required.
The conversation cannot exceed 50 members. An archived direct is 409 COM-ERR-003.
A payload file takes no flags.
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

add_user() {
  local id norm existing
  id="$(trim_text "$1")"
  is_uuid "$id" || die "not a UUID: $id"
  is_nil_uuid "$id" && die "not a UUID: $id"
  norm="$(printf '%s' "$id" | tr '[:upper:]' '[:lower:]')"
  for existing in ${USERS[@]+"${USERS[@]}"}; do
    if [[ "$existing" == "$norm" ]]; then
      die "duplicate user: $norm"
    fi
  done
  USERS+=("$norm")
}

validate_members_payload() {
  jq -e '
    def uuid: test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
    type == "object"
    and (.userIds | type == "array" and length >= 1 and length <= 50)
    and (.userIds | all(
      type == "string" and uuid and (ascii_downcase != "00000000-0000-0000-0000-000000000000")
    ))
    and ((.userIds | map(ascii_downcase) | unique | length) >= 1)
  ' "$1" >/dev/null \
    || die "payload must be an object with 1..50 userIds UUIDs"
}

post_payload() {
  resolve_auth
  bash "$AUTH_REQUEST_SCRIPT" POST "/api/communications/conversations/$(printf '%s' "$CONVERSATION_REF" | jq -sRr @uri)/members" \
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
[[ $# -ge 2 ]] || die "expected a payload file or --user (see --help)"

set_conversation_ref "$1"
shift
command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ "$1" != --* ]]; then
  [[ $# -eq 1 ]] || die "a payload file does not take extra arguments"
  [[ -f "$1" ]] || die "payload file not found: $1"
  validate_members_payload "$1"
  post_payload "$1"
  exit 0
fi

USERS=()
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --user)
      shift
      [[ $# -gt 0 ]] || die "missing value after --user"
      add_user "$1"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ ${#USERS[@]} -ge 1 ]] || die "at least one --user UUID is required"
[[ ${#USERS[@]} -le 50 ]] || die "at most 50 --user UUIDs are accepted"

GENERATED_PAYLOAD="$(mktemp "${TMPDIR:-/tmp}/chat-members.XXXXXX")"
cleanup() {
  if [[ -n "${GENERATED_PAYLOAD:-}" && -f "$GENERATED_PAYLOAD" ]]; then
    rm -f "$GENERATED_PAYLOAD"
  fi
}
trap cleanup EXIT

USERS_JSON="$(printf '%s\n' ${USERS[@]+"${USERS[@]}"} | jq -Rs 'split("\n") | map(select(length > 0))')"
jq -n --argjson ids "$USERS_JSON" '{userIds: $ids}' > "$GENERATED_PAYLOAD"
validate_members_payload "$GENERATED_PAYLOAD"
post_payload "$GENERATED_PAYLOAD"
