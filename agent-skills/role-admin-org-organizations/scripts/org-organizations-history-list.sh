#!/usr/bin/env bash
# version: 0.29.7
# Read one organization's change history (GET /api/admin/org/organizations/history).
# File: org-organizations-history-list.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/organizations/history with snake_case query params.
# - Requires before-at and before-id together. Limit is 1..200.

set -euo pipefail

die() {
  echo "org-organizations-history-list: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-organizations-history-list.sh <org_uuid>
       [--category all|lifecycle|profile|head|staff]
       [--actor-id <uuid>] [--limit N]
       [--before-at <iso> --before-id <uuid>]

GET /api/admin/org/organizations/history
Success code: ADM_ORG-SUC-035
Permission: adminOrg:organizations:history:read

Query names are snake_case: org_id, category, actor_id, limit, before_at, before_id.
There is no history export.

category: all (no filter), lifecycle (created, status_changed, deleted),
profile (updated), head (head_changed), staff (staff_added, staff_removed).
limit is 1..200. Omitted uses the server default of 50. The server clamps
above 200; this script refuses that.

--before-at and --before-id must be passed together. before-at is RFC3339 or
RFC3339Nano. Take both from data.next_cursor (at, id). The first page includes
actors when any exist. A deleted organization stays readable. An id with no
row and no events is ADM_ORG-ERR-012.
EOF
}

usage() {
  print_usage
  exit 0
}

resolve_request() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    local candidate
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h) usage ;;
  esac
fi

CATEGORY=""
ACTOR_ID=""
LIMIT=""
BEFORE_AT=""
BEFORE_ID=""
POSITIONALS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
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
    --limit)
      shift
      [[ $# -gt 0 ]] || die "missing value after --limit"
      LIMIT="$(trim "$1")"
      ;;
    --before-at)
      shift
      [[ $# -gt 0 ]] || die "missing value after --before-at"
      BEFORE_AT="$(trim "$1")"
      ;;
    --before-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --before-id"
      BEFORE_ID="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
      ;;
    *)
      POSITIONALS+=("$(trim "$1")")
      ;;
  esac
  shift
done

[[ ${#POSITIONALS[@]} -eq 1 ]] || die "expected one organization UUID"
ORG_ID="$(printf '%s' "${POSITIONALS[0]}" | tr '[:upper:]' '[:lower:]')"
is_uuid "$ORG_ID" || die "not a UUID: ${ORG_ID}"

if [[ -n "$CATEGORY" ]]; then
  case "$CATEGORY" in
    all|lifecycle|profile|head|staff) ;;
    *) die "category must be one of: all, lifecycle, profile, head, staff" ;;
  esac
fi

if [[ -n "$ACTOR_ID" ]]; then
  is_uuid "$ACTOR_ID" || die "actor-id must be a UUID"
fi

if [[ -n "$LIMIT" ]]; then
  [[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || die "limit must be an integer 1..200"
  [[ "$LIMIT" -le 200 ]] || die "limit must be an integer 1..200"
fi

if [[ -n "$BEFORE_AT" || -n "$BEFORE_ID" ]]; then
  [[ -n "$BEFORE_AT" && -n "$BEFORE_ID" ]] || die "before-at and before-id must be passed together"
  rfc3339='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})$'
  [[ "$BEFORE_AT" =~ $rfc3339 ]] || die "before-at must be RFC3339 or RFC3339Nano"
  is_uuid "$BEFORE_ID" || die "before-id must be a UUID"
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_request

CURL_ARGS=(--get --data-urlencode "org_id=${ORG_ID}")
if [[ -n "$CATEGORY" ]]; then
  CURL_ARGS+=(--data-urlencode "category=${CATEGORY}")
fi
if [[ -n "$ACTOR_ID" ]]; then
  CURL_ARGS+=(--data-urlencode "actor_id=${ACTOR_ID}")
fi
if [[ -n "$LIMIT" ]]; then
  CURL_ARGS+=(--data-urlencode "limit=${LIMIT}")
fi
if [[ -n "$BEFORE_AT" ]]; then
  CURL_ARGS+=(--data-urlencode "before_at=${BEFORE_AT}")
  CURL_ARGS+=(--data-urlencode "before_id=${BEFORE_ID}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/organizations/history" ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
