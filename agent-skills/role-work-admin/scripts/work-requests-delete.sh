#!/usr/bin/env bash
# version: 0.28.18
# Bulk-delete service requests by explicit UUID.
# File: work-requests-delete.sh
#
# Changes in v0.28.18:
# - Initial script: POST /api/work/requests/delete with {"ids":[...]} (1 to 100 UUIDs).

set -euo pipefail

die() {
  echo "work-requests-delete: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: work-requests-delete.sh <uuid> [uuid ...]

DESTRUCTIVE. Deletes the named service request rows. There is no undo and no
wildcard (do not pass * or all). Pass 1 to 100 explicit UUIDs. Inspect each id
with role-work-service-requests scripts/work-requests-get.sh and confirm the
ids before calling this script.

Deleting a service request also deletes its entity chats and schedules removal
of service_request files, service_request_support files, and comm_message files
from those chats. Each row that existed publishes work.service_request.deleted.
Ids that are not in the table do not fail the call; data.deleted_count is the
number of rows removed. Duplicate UUIDs are sent once.

POST /api/work/requests/delete
Success code: WORK-SUC-005
Permission: work:requests:delete:all
Body: {"ids":["<uuid>", ...]}
EOF
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi
if [[ $# -gt 1 ]]; then
  case "$1" in
    --help|-h) die "--help does not take other arguments" ;;
  esac
fi
if [[ $# -lt 1 || $# -gt 100 ]]; then
  print_usage >&2
  die "expected 1 to 100 UUIDs, got $#"
fi

# Collect unique lowercase UUIDs in first-seen order. The server also drops
# duplicates, but it counts the raw array against the 1..100 limit first.
DEDUPED=()
SEEN="|"
for raw in "$@"; do
  id="$(printf '%s' "$raw" | xargs | tr '[:upper:]' '[:lower:]')"
  [[ -n "$id" ]] || die "empty UUID argument"
  if [[ "$id" == "all" || "$id" == "*" ]]; then
    die "refusing '${id}': pass explicit UUIDs, not a wildcard or all"
  fi
  if [[ ! "$id" =~ ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$ ]]; then
    die "not a UUID: ${id}"
  fi
  case "$SEEN" in
    *"|${id}|"*) continue ;;
  esac
  SEEN="${SEEN}|${id}|"
  DEDUPED+=("$id")
done

[[ ${#DEDUPED[@]} -ge 1 && ${#DEDUPED[@]} -le 100 ]] || die "expected 1 to 100 unique UUIDs"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

REQUEST_BODY="$(printf '%s\n' "${DEDUPED[@]+"${DEDUPED[@]}"}" | jq -Rsc 'split("\n") | map(select(length > 0)) | {ids: .}')"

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

printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/work/requests/delete \
  -H "Content-Type: application/json" \
  --data-binary @-
