#!/usr/bin/env bash
# version: 0.29.12
# Replace comm_channel Visibility ACL for the read or update action.
# File: chats-channel-acl-update.sh
#
# Changes in v0.29.12:
# - Initial script: POST /api/core/visibility/update for entity_type comm_channel (VIS-SUC-002).
# - Reject audience public. Reject UUID-shaped allowed_users and denied_users.

set -euo pipefail

die() {
  printf '%s\n' "chats-channel-acl-update: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-channel-acl-update.sh <channel_uuid> <read|update> <payload.json>

POST /api/core/visibility/update
Success: 200 VIS-SUC-002
The script sends entity_type comm_channel, entity_id, action, and the
payload lists. audience is required in the file.

channel_uuid must be a UUID. This route does not accept ch-XXXXXX.
Resolve a channel number with role-chats scripts/chats-conversation-get.sh
and use data.conversation.id.

audience must be custom, staff, or registered. public is rejected here.
comm_channel uses authenticated audiences only. Anonymous public is forbidden.
allowed_users and denied_users are usernames. allowed_groups and
denied_groups are group names. User UUIDs are rejected here.
Lists are snake_case. camelCase allowedUsers is rejected so it is not dropped.

read replaces readers. Put entity-wide denied_groups and denied_users on read.
update replaces authors. On an announcements channel, update accepts only
audience custom. Any other update audience is 400 VIS-ERR-400-AUDIENCE.

Requires the channel owner or comms:channels:manage_acl:all.
Callers who cannot customize access (not comms:channels:manage_acl:all,
not a system account, and not in the system organization) may store only
audience registered with empty lists. Any other shape is 403 AZN-ERR-403.
A missing channel is 404 VIS-ERR-404.
audience staff matches staff standard accounts and staff bots.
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

require_channel_uuid() {
  local raw
  raw="$(trim_text "$1")"
  if [[ "$raw" =~ ^[cC][hH]-[0-9a-zA-Z]{6}$ ]]; then
    die "visibility requires the channel UUID, not ch-XXXXXX. Resolve it with role-chats scripts/chats-conversation-get.sh and use data.conversation.id"
  fi
  is_uuid "$raw" || die "channel id must be a UUID, not ch-XXXXXX. Resolve a channel number with role-chats scripts/chats-conversation-get.sh and use data.conversation.id"
  is_nil_uuid "$raw" && die "channel id must be a non-nil UUID"
  CHANNEL_ID="$raw"
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi
if [[ $# -ne 3 ]]; then
  usage >&2
  die "expected channel_uuid, action, and payload.json"
fi
case "$1" in
  --help|-h) die "--help does not take other arguments" ;;
esac

require_channel_uuid "$1"
ACTION="$(trim_text "$2")"
PAYLOAD_FILE="$3"
case "$ACTION" in
  read|update) ;;
  *) die "action must be read or update" ;;
esac
[[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
jq -e 'type == "object"' "$PAYLOAD_FILE" >/dev/null || die "payload must be a JSON object"

if jq -e 'has("allowedUsers") or has("allowedGroups") or has("deniedUsers") or has("deniedGroups")' "$PAYLOAD_FILE" >/dev/null; then
  die "visibility lists are snake_case: allowed_users, allowed_groups, denied_users, denied_groups"
fi

AUDIENCE="$(jq -r '.audience // empty' "$PAYLOAD_FILE")"
case "$AUDIENCE" in
  public)
    die "audience public is forbidden on a channel. Use custom, staff, or registered"
    ;;
  custom|staff|registered) ;;
  *) die "payload audience must be custom, staff, or registered" ;;
esac

UUID_RE='^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
if jq -e --arg re "$UUID_RE" '
  [(.allowed_users // []), (.denied_users // [])]
  | flatten
  | map(select(type == "string" and test($re)))
  | length > 0
' "$PAYLOAD_FILE" >/dev/null; then
  die "allowed_users and denied_users require usernames (logins), not user UUIDs; allowed_groups and denied_groups take group names, not group UUIDs"
fi

if ! jq -e --arg re "$UUID_RE" '
  def names: type == "array" and all(type == "string");
  ((.allowed_groups // []) | names)
  and ((.allowed_users // []) | names)
  and ((.denied_groups // []) | names)
  and ((.denied_users // []) | names)
' "$PAYLOAD_FILE" >/dev/null; then
  die "allowed_groups, allowed_users, denied_groups, and denied_users must be arrays of strings when present"
fi

REQUEST_BODY="$(jq -c --arg entityId "$CHANNEL_ID" --arg action "$ACTION" --arg audience "$AUDIENCE" '
  {
    entity_id: $entityId,
    entity_type: "comm_channel",
    action: $action,
    audience: $audience,
    allowed_groups: (.allowed_groups // []),
    allowed_users: (.allowed_users // []),
    denied_groups: (.denied_groups // []),
    denied_users: (.denied_users // [])
  }
' "$PAYLOAD_FILE")"

resolve_auth
printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/core/visibility/update \
  -H "Content-Type: application/json" \
  --data-stdin
