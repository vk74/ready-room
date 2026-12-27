#!/usr/bin/env bash
# version: 0.29.19
# List published global forms for the process editor
# (GET /api/admin/app/processes/forms/active).
# File: admin-processes-forms-active-list.sh
#
# Changes in v0.29.19:
# - Initial script. Optional query: kind, limit, language.

set -euo pipefail

die() {
  echo "admin-processes-forms-active-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-forms-active-list.sh [--kind KIND] [--limit N] [--language LANG]
       admin-processes-forms-active-list.sh --help

GET /api/admin/app/processes/forms/active
Success: 200 ADM_PRS-SUC-041
Query: kind (repeatable or comma-separated; allow-list service_request, incident,
problem, change, organization, user, bot, product), limit (default 100, clamped 1..100),
language (default english). An unknown kind token is dropped. If every supplied
kind is unknown, the list is empty.
Requires processes section access.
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

LIMIT=""
LANGUAGE=""
KINDS=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --kind)
      shift
      [[ $# -gt 0 ]] || die "missing value after --kind"
      one_of kind "$1" service_request incident problem change organization user bot product
      KINDS+=("$1")
      ;;
    --limit)
      shift
      [[ $# -gt 0 ]] || die "missing value after --limit"
      LIMIT="$1"
      positive_int limit "$LIMIT" 100
      ;;
    --language)
      shift
      [[ $# -gt 0 ]] || die "missing value after --language"
      LANGUAGE="$(printf '%s' "$1" | xargs)"
      [[ -n "$LANGUAGE" ]] || die "language must not be empty"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

resolve_auth

CURL_ARGS=(--get)
if [[ ${#KINDS[@]} -gt 0 ]]; then
  for kind in "${KINDS[@]}"; do
    CURL_ARGS+=(--data-urlencode "kind=${kind}")
  done
fi
if [[ -n "$LIMIT" ]]; then
  CURL_ARGS+=(--data-urlencode "limit=${LIMIT}")
fi
if [[ -n "$LANGUAGE" ]]; then
  CURL_ARGS+=(--data-urlencode "language=${LANGUAGE}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET /api/admin/app/processes/forms/active ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
