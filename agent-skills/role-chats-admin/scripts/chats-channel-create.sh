#!/usr/bin/env bash
# version: 0.29.12
# Create a standalone Communications channel.
# File: chats-channel-create.sh
#
# Changes in v0.29.12:
# - Initial script: POST /api/communications/conversations/channels (201 COM-SUC-009).

set -euo pipefail

die() {
  printf '%s\n' "chats-channel-create: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-channel-create.sh <payload.json>
       chats-channel-create.sh -
       chats-channel-create.sh --topic "<text>" [--mode communications|announcements]
         [--access-file <access.json>]

POST /api/communications/conversations/channels
Success: 201 COM-SUC-009
data is the channel summary. The channel UUID is .data.id.
.data.channel_number is ch- plus 6 base36 characters. .data.title is empty.
The label is .data.topic.

A payload file is the first argument when it does not start with --.
"-" reads that same JSON object from stdin. A payload file takes no flags.
Body keys are camelCase: topic, optional channelMode, optional access.
Do not send channel_mode, allowed_groups, or allowed_users.

topic is required, 1..100 characters after trim. The server also allows
letters, digits, a single space, and - _ . , : ! ? ( ) / & + #. It rejects
control characters, "..", and < > " ' \ ; { } [ ] $ =. A duplicate topic
(case-insensitive) is 409 COM-ERR-005.

--mode and channelMode are communications (the default when omitted) or
announcements. communications requires comms:channels:create, or the public
setting Communications / allow.all.registered.to.create.channels, or
Communications / allow.staff.to.create.channels when the caller is_staff
is true. announcements requires comms:channels:announcements:create.
Those public settings do not grant announcements.

access is an object with read, update, deniedGroups, and deniedUsers.
read and update are {audience, allowedGroups, allowedUsers}.
audience is custom, staff, or registered. public is rejected here.
allowedUsers and deniedUsers are usernames. allowedGroups and deniedGroups
are group names. User UUIDs are rejected here.

Callers who are not a system account, are not in the system organization,
and do not hold comms:channels:manage_acl:all can create only communications
with read=registered, update=registered, and empty deny lists. Any other
shape, including announcements, is 403 COM-ERR-002. Omit access for that
open registered shape. A caller who can customize and omits access starts
the channel private (read=custom and update=custom, empty lists). The owner
still has access. Check role-chats scripts/chats-access-get.sh
(.data.can_customize_channel_access) before sending a custom draft.

audience staff matches staff standard accounts and staff bots.
On announcements, update must be audience custom or the server returns
400 VIS-ERR-400-AUDIENCE. The hub must be enabled (comms.module.enabled)
and the caller needs comms:module:access.
EOF
}

resolve_auth() {
  local script_dir candidate
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${script_dir}/_lib/role-request.sh" "${script_dir}/../../role-basic/scripts/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

UUID_RE='^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
PAYLOAD_TMP=""

cleanup() {
  if [[ -n "${PAYLOAD_TMP:-}" && -f "$PAYLOAD_TMP" ]]; then
    rm -f "$PAYLOAD_TMP"
  fi
}
trap cleanup EXIT

trim_topic() {
  printf '%s' "$1" | jq -rRs 'gsub("^\\s+|\\s+$"; "")'
}

require_topic() {
  local trimmed len
  trimmed="$(trim_topic "$1")"
  len="$(printf '%s' "$trimmed" | jq -rRs 'length')"
  [[ "$len" -ge 1 && "$len" -le 100 ]] || die "topic must be 1..100 characters after trim"
  printf '%s' "$trimmed"
}

validate_access_doc() {
  local doc="$1"
  jq -en --argjson a "$doc" '$a | type == "object"' >/dev/null \
    || die "access must be a JSON object with read, update, deniedGroups, and deniedUsers"
  if jq -en --argjson a "$doc" '
    def snake:
      if type == "object" then
        has("allowed_users") or has("allowed_groups") or has("denied_users") or has("denied_groups")
      else
        false
      end;
    ($a | snake) or (($a.read // null) | snake) or (($a.update // null) | snake)
  ' >/dev/null; then
    die "access lists are camelCase: allowedGroups, allowedUsers, deniedGroups, deniedUsers"
  fi
  if jq -en --argjson a "$doc" '
    [($a.read.audience? // empty), ($a.update.audience? // empty)] | any(. == "public")
  ' >/dev/null; then
    die "audience public is forbidden on a channel. Use custom, staff, or registered"
  fi
  if jq -en --argjson a "$doc" --arg re "$UUID_RE" '
    [($a.read.allowedUsers // []), ($a.update.allowedUsers // []), ($a.deniedUsers // [])]
    | flatten
    | map(select(type == "string" and test($re)))
    | length > 0
  ' >/dev/null; then
    die "allowedUsers and deniedUsers require usernames (logins), not user UUIDs; allowedGroups and deniedGroups take group names, not group UUIDs"
  fi
  jq -en --argjson a "$doc" --arg re "$UUID_RE" '
    def names: type == "array" and all(type == "string");
    def users: names and all(test($re) | not);
    def section:
      type == "object"
      and (.audience == "custom" or .audience == "staff" or .audience == "registered")
      and ((.allowedGroups // []) | names)
      and ((.allowedUsers // []) | users);
    ($a.read | section)
    and ($a.update | section)
    and (($a.deniedGroups // []) | names)
    and (($a.deniedUsers // []) | users)
  ' >/dev/null \
    || die "access requires read and update objects with audience custom, staff, or registered, and string name lists"
}

validate_create_file() {
  local file="$1" tlen access_doc
  jq -e 'type == "object"' "$file" >/dev/null || die "payload must be a JSON object"
  if jq -e 'has("channel_mode") or has("denied_groups") or has("denied_users") or has("allowed_users") or has("allowed_groups")' "$file" >/dev/null; then
    die "create body is camelCase: topic, channelMode, and access with read, update, deniedGroups, deniedUsers"
  fi
  tlen="$(jq -r 'if (.topic | type) == "string" then (.topic | gsub("^\\s+|\\s+$"; "") | length) else -1 end' "$file")"
  [[ "$tlen" -ge 1 && "$tlen" -le 100 ]] || die "topic must be 1..100 characters after trim"
  jq -e '(has("channelMode") | not) or (.channelMode == "communications" or .channelMode == "announcements")' "$file" >/dev/null \
    || die "channelMode must be communications or announcements when set"
  if jq -e 'has("access") and .access != null' "$file" >/dev/null; then
    access_doc="$(jq -c '.access' "$file")"
    validate_access_doc "$access_doc"
  elif jq -e 'has("access") and .access == null' "$file" >/dev/null; then
    die "access must be a JSON object, not null. Omit access for the default"
  fi
}

post_payload() {
  resolve_auth
  bash "$AUTH_REQUEST_SCRIPT" POST /api/communications/conversations/channels \
    -H "Content-Type: application/json" \
    --data-stdin < "$1"
}

if [[ $# -lt 1 ]]; then
  die "expected a payload file, -, or --topic (see --help)"
fi
if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi
case "$1" in
  --help|-h) die "--help does not take other arguments" ;;
esac

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ "$1" == "-" ]]; then
  [[ $# -eq 1 ]] || die "stdin payload does not take extra arguments"
  PAYLOAD_TMP="$(mktemp "${TMPDIR:-/tmp}/channel-create.XXXXXX")"
  cat > "$PAYLOAD_TMP"
  validate_create_file "$PAYLOAD_TMP"
  post_payload "$PAYLOAD_TMP"
  exit 0
fi

if [[ "$1" != --* ]]; then
  [[ $# -eq 1 ]] || die "a payload file does not take extra arguments"
  [[ -f "$1" ]] || die "payload file not found: $1"
  validate_create_file "$1"
  post_payload "$1"
  exit 0
fi

TOPIC=""
TOPIC_SET=0
MODE=""
MODE_SET=0
ACCESS_FILE=""
ACCESS_SET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --topic)
      [[ "$TOPIC_SET" -eq 0 ]] || die "--topic was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --topic"
      TOPIC="$(require_topic "$1")"
      TOPIC_SET=1
      ;;
    --mode)
      [[ "$MODE_SET" -eq 0 ]] || die "--mode was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --mode"
      case "$1" in
        communications|announcements) MODE="$1" ;;
        *) die "mode must be communications or announcements" ;;
      esac
      MODE_SET=1
      ;;
    --access-file)
      [[ "$ACCESS_SET" -eq 0 ]] || die "--access-file was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --access-file"
      [[ -f "$1" ]] || die "access file not found: $1"
      jq -e 'type == "object"' "$1" >/dev/null || die "access file must be a JSON object"
      validate_access_doc "$(jq -c '.' "$1")"
      ACCESS_FILE="$1"
      ACCESS_SET=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ "$TOPIC_SET" -eq 1 ]] || die "--topic is required when flags are used"

ACCESS_JSON="null"
if [[ "$ACCESS_SET" -eq 1 ]]; then
  ACCESS_JSON="$(jq -c '.' "$ACCESS_FILE")"
fi

PAYLOAD_TMP="$(mktemp "${TMPDIR:-/tmp}/channel-create.XXXXXX")"
jq -nc \
  --arg topic "$TOPIC" \
  --arg mode "$MODE" \
  --argjson include_mode "$MODE_SET" \
  --argjson access "$ACCESS_JSON" \
  --argjson include_access "$ACCESS_SET" \
  '{topic: $topic}
   + (if $include_mode == 1 then {channelMode: $mode} else {} end)
   + (if $include_access == 1 then {access: $access} else {} end)' \
  > "$PAYLOAD_TMP"

validate_create_file "$PAYLOAD_TMP"
post_payload "$PAYLOAD_TMP"
