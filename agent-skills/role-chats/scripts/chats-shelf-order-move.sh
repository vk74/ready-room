#!/usr/bin/env bash
# version: 0.29.12
# Move one shelf row relative to a neighbor of the same kind.
# File: chats-shelf-order-move.sh
#
# Changes in v0.29.12:
# - Initial script: PUT /api/communications/conversations/:conversationId/shelf-order.

set -euo pipefail

die() {
  printf '%s\n' "chats-shelf-order-move: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-shelf-order-move.sh <conversation_id> --neighbor <uuid> --place before|after

PUT /api/communications/conversations/:conversationId/shelf-order
Body: {"neighborId":"<uuid>","place":"before"|"after"}
Success: 200 COM-SUC-026

conversation_id is a UUID or a channel number ch-XXXXXX (any letter case).
neighborId is a UUID only. A channel number is not accepted for the neighbor.
The neighbor must already be on the caller's shelf and must be the same kind
as the conversation being moved (channel with channel, direct with direct).
place is before or after. Moving a row beside itself is 400 VAL-ERR-001.
Both flags are required.
data.conversation_id, data.shelf_order, data.neighbor_id, data.neighbor_shelf_order.
A direct move also returns data.orders for every row whose shelf_order changed.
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

if [[ $# -lt 1 ]]; then
  die "conversation_id is required (see --help)"
fi
case "$1" in
  --help|-h)
    usage
    exit 0
    ;;
esac

set_conversation_ref "$1"
shift

NEIGHBOR=""
NEIGHBOR_SET=0
PLACE=""
PLACE_SET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --neighbor)
      [[ "$NEIGHBOR_SET" -eq 0 ]] || die "--neighbor was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --neighbor"
      NEIGHBOR="$(trim_text "$1")"
      is_uuid "$NEIGHBOR" || die "neighbor must be a UUID, not a channel number: $NEIGHBOR"
      is_nil_uuid "$NEIGHBOR" && die "neighbor must be a UUID, not a channel number: $NEIGHBOR"
      NEIGHBOR_SET=1
      ;;
    --place)
      [[ "$PLACE_SET" -eq 0 ]] || die "--place was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --place"
      PLACE="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
      case "$PLACE" in
        before|after) ;;
        *) die "--place must be before or after" ;;
      esac
      PLACE_SET=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ "$NEIGHBOR_SET" -eq 1 ]] || die "--neighbor <uuid> is required"
[[ "$PLACE_SET" -eq 1 ]] || die "--place before|after is required"
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

jq -n --arg neighborId "$NEIGHBOR" --arg place "$PLACE" '{neighborId: $neighborId, place: $place}' \
  | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/communications/conversations/$(printf '%s' "$CONVERSATION_REF" | jq -sRr @uri)/shelf-order" \
      -H "Content-Type: application/json" \
      --data-stdin
