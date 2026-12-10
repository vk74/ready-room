#!/usr/bin/env bash
# version: 0.29.7
# Read change history for one group (GET /api/admin/org/groups/history).
# File: org-groups-history-list.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/groups/history with group_id and the keyset filters.
# - search is sent when provided and is not applied by the server.

set -euo pipefail

die() {
  printf '%s\n' "org-groups-history-list: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-groups-history-list.sh <group_uuid>
       [--category all|lifecycle|profile|owner|members]
       [--actor-id <uuid>] [--search <text>] [--limit N]
       [--before-at <iso> --before-id <uuid>]

GET /api/admin/org/groups/history
Success code: ADM_ORG-SUC-034
Permission: adminOrg:groups:history:read:all

Query names are snake_case: group_id, category, actor_id, search, limit,
before_at, before_id. group_id is required. History of a deleted group stays
readable when events exist. An id that is neither a live group nor present
in group history is HTTP 404 ADM_ORG-ERR-002.

category: all (no filter; the same as omitting it), lifecycle
(groups.group.created, groups.group.status_changed, groups.group.deleted),
profile (groups.group.updated), owner (groups.group.owner_changed), members
(groups.group.members_added, groups.group.members_removed).

Omit --limit to use the server default of 50. --limit is an integer 1..200;
the server clamps a higher value to 200. Pass the next page with both
--before-at and --before-id from data.next_cursor.at and data.next_cursor.id.
before_at is RFC3339 or RFC3339Nano. One of the two cursor flags alone is
refused. data.actors is present on the first page only.

--search is sent as search (at most 120 characters). The server accepts it
and does not filter the feed with it. There is no history export.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${SCRIPT_DIR}/_lib/role-request.sh" "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"; do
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

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]
}

is_rfc3339() {
  [[ "$1" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})$ ]]
}

GROUP_ID=""
CATEGORY=""
ACTOR_ID=""
SEARCH=""
LIMIT=""
BEFORE_AT=""
BEFORE_ID=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
    --category)
      shift
      [[ $# -gt 0 ]] || die "missing value after --category"
      CATEGORY="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
      ;;
    --actor-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --actor-id"
      ACTOR_ID="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
      ;;
    --search)
      shift
      [[ $# -gt 0 ]] || die "missing value after --search"
      SEARCH="$(trim_text "$1")"
      ;;
    --limit)
      shift
      [[ $# -gt 0 ]] || die "missing value after --limit"
      LIMIT="$(trim "$1")"
      ;;
    --before-at)
      shift
      [[ $# -gt 0 ]] || die "missing value after --before-at"
      BEFORE_AT="$(trim_text "$1")"
      ;;
    --before-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --before-id"
      BEFORE_ID="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      [[ -z "$GROUP_ID" ]] || die "unexpected argument: $1"
      GROUP_ID="$1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

[[ -n "$GROUP_ID" ]] || die "expected a group UUID"
GROUP_ID="$(printf '%s' "$GROUP_ID" | xargs | tr '[:upper:]' '[:lower:]')"
is_uuid "$GROUP_ID" || die "not a UUID: ${GROUP_ID}"

if [[ -n "$CATEGORY" ]]; then
  case "$CATEGORY" in
    all|lifecycle|profile|owner|members) ;;
    *) die "category must be one of: all, lifecycle, profile, owner, members" ;;
  esac
fi
if [[ -n "$ACTOR_ID" ]]; then
  is_uuid "$ACTOR_ID" || die "actor-id must be a UUID"
fi
if [[ -n "$SEARCH" ]]; then
  search_chars="$(printf '%s' "$SEARCH" | jq -Rr 'length')"
  [[ "$search_chars" -le 120 ]] || die "search must be at most 120 characters"
fi
if [[ -n "$LIMIT" ]]; then
  [[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || die "limit must be an integer 1..200"
  [[ "$LIMIT" -le 200 ]] || die "limit must be an integer 1..200"
fi
if [[ -n "$BEFORE_AT" || -n "$BEFORE_ID" ]]; then
  [[ -n "$BEFORE_AT" && -n "$BEFORE_ID" ]] || die "before-at and before-id must both be set, or both be omitted"
  is_rfc3339 "$BEFORE_AT" || die "before-at must be RFC3339 or RFC3339Nano"
  is_uuid "$BEFORE_ID" || die "before-id must be a UUID"
fi

resolve_auth

CURL_ARGS=(--get --data-urlencode "group_id=${GROUP_ID}")
if [[ -n "$CATEGORY" ]]; then
  CURL_ARGS+=(--data-urlencode "category=${CATEGORY}")
fi
if [[ -n "$ACTOR_ID" ]]; then
  CURL_ARGS+=(--data-urlencode "actor_id=${ACTOR_ID}")
fi
if [[ -n "$SEARCH" ]]; then
  CURL_ARGS+=(--data-urlencode "search=${SEARCH}")
fi
if [[ -n "$LIMIT" ]]; then
  CURL_ARGS+=(--data-urlencode "limit=${LIMIT}")
fi
if [[ -n "$BEFORE_AT" ]]; then
  CURL_ARGS+=(--data-urlencode "before_at=${BEFORE_AT}")
  CURL_ARGS+=(--data-urlencode "before_id=${BEFORE_ID}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/groups/history" ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
