#!/usr/bin/env bash
# version: 0.29.19
# Search catalog services for process authoring
# (GET /api/admin/app/services/services/search with writable=false).
# File: admin-processes-services-search.sh
#
# Changes in v0.29.19:
# - Initial script. Always sends writable=false. Query params: q, limit, language.

set -euo pipefail

die() {
  echo "admin-processes-services-search: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-services-search.sh [<query>] [--limit N] [--language english|russian]
       admin-processes-services-search.sh --help

GET /api/admin/app/services/services/search
Success: 200 ADM_SVC-SUC-016
Query: q (name, service_id, or translation_key; empty returns the first page),
limit (default 20, max 100), language (default english).
This script always sends writable=false. Processes access opens read-only
catalog search. There is no --writable flag and no excludeIds query.
data.items[]: uuid, name, service_id.
The services module must be enabled (ADM_SRV-ERR-403-MODULE-DISABLED).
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

QUERY=""
LIMIT=""
LANGUAGE=""

if [[ $# -gt 0 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --*)
      ;;
    *)
      QUERY="$(printf '%s' "$1" | xargs)"
      shift
      ;;
  esac
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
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
      LANGUAGE="$1"
      one_of language "$LANGUAGE" english russian
      ;;
    --writable)
      die "writable search is not allowed; processes access is read-only"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

resolve_auth

CURL_ARGS=(--get --data-urlencode "writable=false")
if [[ -n "$QUERY" ]]; then
  CURL_ARGS+=(--data-urlencode "q=${QUERY}")
fi
if [[ -n "$LIMIT" ]]; then
  CURL_ARGS+=(--data-urlencode "limit=${LIMIT}")
fi
if [[ -n "$LANGUAGE" ]]; then
  CURL_ARGS+=(--data-urlencode "language=${LANGUAGE}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET /api/admin/app/services/services/search ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
