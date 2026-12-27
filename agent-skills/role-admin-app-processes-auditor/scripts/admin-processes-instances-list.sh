#!/usr/bin/env bash
# version: 0.29.19
# List instances of one process (GET /api/admin/app/processes/:id/instances).
# File: admin-processes-instances-list.sh
#
# Changes in v0.29.19:
# - Initial script. Query params: page, itemsPerPage, status.

set -euo pipefail

die() {
  echo "admin-processes-instances-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-instances-list.sh <process_uuid> [--page N] [--items-per-page N]
       [--status running|completed|cancelled]
       admin-processes-instances-list.sh --help

GET /api/admin/app/processes/:id/instances
Success: 200 ADM_PRS-SUC-026
Query: page (default 1), itemsPerPage (default 25, max 100),
status (running|completed|cancelled). The handler ignores an unknown status;
this script rejects it locally.
Requires CanReadInstances. A local viewer gets 403 AZN-ERR-403 because
can_read_instances is false.
EOF
}

one_of() {
  local label="$1"
  local value="$2"
  shift 2
  local allowed
  for allowed in "$@"; do
    [[ "$value" == "$allowed" ]] && return 0
  done
  die "invalid ${label}: ${value}"
}

positive_int() {
  local label="$1"
  local value="$2"
  local max="${3:-}"
  [[ "$value" =~ ^[1-9][0-9]{0,8}$ ]] || die "${label} must be a positive integer"
  if [[ -n "$max" ]] && [[ "$value" -gt "$max" ]]; then
    die "${label} must be <= ${max}"
  fi
}

require_uuid() {
  local label="$1"
  local value="$2"
  case "$value" in
    [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F])
      ;;
    *)
      die "${label} must be a UUID"
      ;;
  esac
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

if [[ $# -ge 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi
[[ $# -ge 1 ]] || { usage >&2; exit 1; }

PROCESS_ID="$(printf '%s' "$1" | xargs)"
shift
[[ -n "$PROCESS_ID" ]] || die "process_uuid must not be empty"
require_uuid "process_uuid" "$PROCESS_ID"

PAGE=""
ITEMS_PER_PAGE=""
STATUS=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --page"
      PAGE="$1"
      positive_int page "$PAGE"
      ;;
    --items-per-page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --items-per-page"
      ITEMS_PER_PAGE="$1"
      positive_int items-per-page "$ITEMS_PER_PAGE" 100
      ;;
    --status)
      shift
      [[ $# -gt 0 ]] || die "missing value after --status"
      STATUS="$1"
      one_of status "$STATUS" running completed cancelled
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

resolve_auth

CURL_ARGS=(--get)
if [[ -n "$PAGE" ]]; then
  CURL_ARGS+=(--data-urlencode "page=${PAGE}")
fi
if [[ -n "$ITEMS_PER_PAGE" ]]; then
  CURL_ARGS+=(--data-urlencode "itemsPerPage=${ITEMS_PER_PAGE}")
fi
if [[ -n "$STATUS" ]]; then
  CURL_ARGS+=(--data-urlencode "status=${STATUS}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/app/processes/${PROCESS_ID}/instances" ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
