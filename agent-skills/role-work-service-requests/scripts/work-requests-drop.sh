#!/usr/bin/env bash
# version: 0.29.20
# Drop a service request when can_drop is true (POST /api/work/requests/:id/drop).
# File: work-requests-drop.sh
#
# Changes in v0.29.20:
# - Initial script: POST /api/work/requests/:id/drop with a reason of at least 10 characters.

set -euo pipefail

die() {
  echo "work-requests-drop: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: work-requests-drop.sh <request_uuid> --reason "<text>"

Drops an open service request. Read can_drop on GET /api/work/requests/:id first.
Allowed from new, in_progress, or paused. resolved, closed, cancelled, dropped,
and failed refuse the call. --reason is required and must be at least 10
characters after trim. A short reason is WORK-ERR-011. A caller without
can_drop receives WORK-ERR-002.
EOF
  exit 1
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
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

cleanup() {
  if [[ -n "${TMP_BODY:-}" && -f "$TMP_BODY" ]]; then
    rm -f "$TMP_BODY"
  fi
}

[[ $# -ge 1 ]] || usage
case "$1" in
  --help|-h) usage ;;
esac
REQUEST_ID="$(trim "$1")"
shift
[[ -n "$REQUEST_ID" ]] || usage
is_uuid "$REQUEST_ID" || die "not a UUID: $REQUEST_ID"

REASON=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage ;;
    --reason)
      shift
      [[ $# -gt 0 ]] || die "missing value after --reason"
      REASON="$(trim_text "$1")"
      ;;
    *) die "unknown argument: $1" ;;
  esac
  shift
done

[[ -n "$REASON" ]] || die "drop requires --reason of at least 10 characters"
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
printf '%s' "$REASON" | jq -e -R 'length >= 10' >/dev/null || die "reason must be at least 10 characters"

resolve_auth
trap cleanup EXIT
TMP_BODY="$(mktemp)"
jq -nc --arg reason "$REASON" '{reason: $reason}' > "$TMP_BODY" || die "could not build the drop body"
bash "$AUTH_REQUEST_SCRIPT" POST "/api/work/requests/${REQUEST_ID}/drop" \
  -H "Content-Type: application/json" \
  --data-binary "@${TMP_BODY}"
