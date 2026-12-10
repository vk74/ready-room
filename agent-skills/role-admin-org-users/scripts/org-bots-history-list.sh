#!/usr/bin/env bash
# version: 0.29.7
# Read one bot's change history (GET /api/admin/org/bots/history).
# File: org-bots-history-list.sh
#
# Changes in v0.29.7:
# - Initial script: GET /api/admin/org/bots/history with category, actor, limit, and keyset cursor.

set -euo pipefail

die() {
  echo "org-bots-history-list: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-bots-history-list.sh <bot_uuid>
       [--category all|lifecycle|profile|organization|accountable|notifications|groups]
       [--actor-id <uuid>] [--limit N] [--before-at <iso> --before-id <uuid>]

GET /api/admin/org/bots/history
Success code: ADM_ORG-SUC-037
Permission: adminOrg:bots:history:read (stored key adminOrg:bots:history:read:all)

Query names are snake_case: bot_id, category, actor_id, limit, before_at, before_id.
limit defaults to 50 and the server clamps it to 200. Pass --before-at and
--before-id together, from the previous page's next_cursor. A one-sided cursor
is rejected here. History of a deleted bot stays readable.
A standard or system id with no bot history is 404 ADM_ORG-ERR-005. There is no export.
actors is present on the first page only.
EOF
}

# Locate role-request.sh: REQUEST_SCRIPT, vendored _lib, then the monorepo role-basic copy.
resolve_request() {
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi
if [[ $# -lt 1 ]]; then
  print_usage >&2
  die "bot uuid is required"
fi

BOT_ID=""
CATEGORY=""
ACTOR_ID=""
LIMIT=""
BEFORE_AT=""
BEFORE_ID=""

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
    --*)
      die "unknown argument: $1"
      ;;
    *)
      if [[ -n "$BOT_ID" ]]; then
        die "unknown argument: $1"
      fi
      BOT_ID="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
      ;;
  esac
  shift
done

[[ -n "$BOT_ID" ]] || die "bot uuid is required"
is_uuid "$BOT_ID" || die "bot uuid must be a UUID"

if [[ -n "$CATEGORY" ]]; then
  case "$CATEGORY" in
    all|lifecycle|profile|organization|accountable|notifications|groups) ;;
    *) die "category must be one of: all, lifecycle, profile, organization, accountable, notifications, groups" ;;
  esac
fi
if [[ -n "$ACTOR_ID" ]]; then
  is_uuid "$ACTOR_ID" || die "actor-id must be a UUID"
fi
if [[ -n "$LIMIT" ]]; then
  [[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || die "limit must be an integer >= 1"
fi
if [[ -n "$BEFORE_AT" || -n "$BEFORE_ID" ]]; then
  [[ -n "$BEFORE_AT" && -n "$BEFORE_ID" ]] || die "pass --before-at and --before-id together"
  [[ "$BEFORE_AT" =~ ^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2} ]] || die "before-at must be an RFC3339 timestamp"
  is_uuid "$BEFORE_ID" || die "before-id must be a UUID"
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_request

CURL_ARGS=(--get --data-urlencode "bot_id=${BOT_ID}")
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

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/org/bots/history" ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
