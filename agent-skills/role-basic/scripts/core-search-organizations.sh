#!/usr/bin/env bash
# version: 0.28.13
# Search organizations (GET /api/core/item-selector/search-organizations).
# File: core-search-organizations.sh
#
# Changes in v0.28.13:
# - Initial script. Optional query lists the first page when empty. Success code is ISL-SUC-001.

set -euo pipefail

die() {
  echo "core-search-organizations: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: core-search-organizations.sh [query] [--limit N]

query is optional. An empty query lists the first page. A non-empty query must
be at least 2 characters. limit is 1..100 (server default 20).
The query parameter name is query. Do not send q.
EOF
  exit 1
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${SCRIPT_DIR}/role-request.sh" "${SCRIPT_DIR}/_lib/role-request.sh"; do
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

QUERY=""
if [[ $# -gt 0 && "$1" != --* ]]; then
  case "$1" in
    --help|-h) usage ;;
  esac
  QUERY="$(trim_text "$1")"
  shift
fi

LIMIT=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage ;;
    --limit)
      shift
      [[ $# -gt 0 ]] || die "missing value after --limit"
      LIMIT="$(trim "$1")"
      ;;
    *) die "unknown argument: $1" ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
if [[ -n "$QUERY" ]]; then
  chars="$(printf '%s' "$QUERY" | jq -Rr 'length')"
  [[ "$chars" -ge 2 ]] || die "query must be empty or at least 2 characters"
fi
if [[ -n "$LIMIT" ]]; then
  [[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || die "limit must be an integer 1..100"
  [[ "$LIMIT" -le 100 ]] || die "limit must be an integer 1..100"
fi

resolve_auth
CURL_ARGS=(--get --data-urlencode "query=${QUERY}")
if [[ -n "$LIMIT" ]]; then
  CURL_ARGS+=(--data-urlencode "limit=${LIMIT}")
fi
bash "$AUTH_REQUEST_SCRIPT" GET /api/core/item-selector/search-organizations ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
