#!/usr/bin/env bash
# version: 0.29.19
# Fetch one events-library event type with schemas and sibling types.
# File: reference-event-get.sh
#
# Changes in v0.29.19:
# - Initial script: GET /api/reference/events/:eventType (ADM_PRS-SUC-028).
# - Local event_type check matches the server regex and 150-character cap.

set -euo pipefail

die() {
  printf '%s\n' "reference-event-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-event-get.sh <event_type>

GET /api/reference/events/:eventType
Success: 200 ADM_PRS-SUC-028
Access: any active standard account or bot (RequireActiveUser). No RBAC permission.

event_type must match:
  ^[a-z][A-Za-z0-9]*\.[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$
and must be at most 150 characters. Example: work.manual_task.completed

A malformed event_type is rejected here. The server answers 400 VAL-ERR-001
with meta.field eventType. An unknown type is 404 ADM_PRS-ERR-016.

data.event_type, data.object, data.domain, data.schemas[], and
data.sibling_event_types[] are snake_case. schemas[] is newest first.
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

# Same pattern and length as validEventTypeParam in reference_events.go.
EVENT_TYPE_PATTERN='^[a-z][A-Za-z0-9]*\.[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$'
EVENT_TYPE_MAX_LEN=150

valid_event_type() {
  local value="$1"
  [[ -n "$value" ]] || return 1
  [[ "${#value}" -le "$EVENT_TYPE_MAX_LEN" ]] || return 1
  [[ "$value" =~ $EVENT_TYPE_PATTERN ]]
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

if [[ $# -eq 0 ]]; then
  die "event_type is required"
fi

if [[ $# -gt 1 ]]; then
  die "unknown argument: $2"
fi

case "$1" in
  --help|-h)
    die "--help does not take other arguments"
    ;;
esac

EVENT_TYPE="$(trim_text "$1")"
[[ -n "$EVENT_TYPE" ]] || die "event_type is required"
valid_event_type "$EVENT_TYPE" || die "event_type must match ${EVENT_TYPE_PATTERN} and be at most ${EVENT_TYPE_MAX_LEN} characters"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET "/api/reference/events/${EVENT_TYPE}"
