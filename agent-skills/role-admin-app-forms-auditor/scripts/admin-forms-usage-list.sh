#!/usr/bin/env bash
# version: 0.29.19
# List products that assign one global form or pin one of its versions.
# File: admin-forms-usage-list.sh
#
# Changes in v0.29.19:
# - Initial script: GET /api/admin/app/forms/<form_uuid>/usage (ADM_FRM-SUC-012).
# - Optional --limit (1..200) and --offset (>= 0). Omitted flags leave the
#   server defaults (limit 50, offset 0).

set -euo pipefail

die() {
  echo "admin-forms-usage-list: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: admin-forms-usage-list.sh <form_uuid> [--limit N] [--offset N]
EOF
  exit 1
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

positive_int() {
  local label="$1"
  local value="$2"
  local max="${3:-}"
  [[ "$value" =~ ^[1-9][0-9]{0,8}$ ]] || die "${label} must be a positive integer"
  if [[ -n "$max" ]] && [[ "$value" -gt "$max" ]]; then
    die "${label} must be <= ${max}"
  fi
}

non_negative_int() {
  local label="$1"
  local value="$2"
  [[ "$value" =~ ^[0-9][0-9]{0,8}$ ]] || die "${label} must be a non-negative integer"
}

[[ $# -ge 1 ]] || usage
if [[ "$1" == "--help" || "$1" == "-h" ]]; then
  usage
fi
FORM_ID="$(printf '%s' "$1" | xargs)"
shift
[[ -n "$FORM_ID" ]] || die "form_uuid must not be empty"
require_uuid "form_uuid" "$FORM_ID"

LIMIT=""
OFFSET=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --limit)
      shift
      [[ $# -gt 0 ]] || die "missing value after --limit"
      LIMIT="$1"
      positive_int limit "$LIMIT" 200
      ;;
    --offset)
      shift
      [[ $# -gt 0 ]] || die "missing value after --offset"
      OFFSET="$1"
      non_negative_int offset "$OFFSET"
      ;;
    --help|-h)
      usage
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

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

CURL_ARGS=(--get)
if [[ -n "$LIMIT" ]]; then
  CURL_ARGS+=(--data-urlencode "limit=${LIMIT}")
fi
if [[ -n "$OFFSET" ]]; then
  CURL_ARGS+=(--data-urlencode "offset=${OFFSET}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/app/forms/${FORM_ID}/usage" ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
