#!/usr/bin/env bash
# version: 0.29.12
# Fetch comm_channel Visibility ACL for the read or update action.
# File: chats-channel-acl-fetch.sh
#
# Changes in v0.29.12:
# - Initial script: GET /api/core/visibility/fetch for entity_type comm_channel (VIS-SUC-001).

set -euo pipefail

die() {
  printf '%s\n' "chats-channel-acl-fetch: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-channel-acl-fetch.sh <channel_uuid> [read|update]

GET /api/core/visibility/fetch
Success: 200 VIS-SUC-001
Query: entity_type=comm_channel, entity_id=<uuid>, action=read|update.
The default action is read.

channel_uuid must be a UUID. /api/core/visibility/fetch does not accept
ch-XXXXXX. Resolve a channel number with role-chats
scripts/chats-conversation-get.sh and use data.conversation.id.

read is the readers row, including entity-wide denied_groups and
denied_users. update is the authors row. Denied lists are stored on read.
Response names are snake_case: audience, allowed_groups, allowed_users,
denied_groups, denied_users. Users are usernames. Groups are group names.

Requires the channel owner or comms:channels:manage_acl:all.
A missing channel is 404 VIS-ERR-404.
A caller who cannot manage this channel is 403 AZN-ERR-403.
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
if [[ $# -lt 1 || $# -gt 2 ]]; then
  usage >&2
  die "expected channel_uuid and an optional action read or update"
fi
case "$1" in
  --help|-h) die "--help does not take other arguments" ;;
esac

require_channel_uuid "$1"
ACTION="${2:-read}"
case "$ACTION" in
  read|update) ;;
  *) die "action must be read or update" ;;
esac

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET /api/core/visibility/fetch \
  --get \
  --data-urlencode "entity_id=${CHANNEL_ID}" \
  --data-urlencode "entity_type=comm_channel" \
  --data-urlencode "action=${ACTION}"
