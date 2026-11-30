#!/usr/bin/env bash
# version: 0.28.13
# Search catalog participants (GET /api/core/item-selector/search-participants).
# File: core-search-participants.sh
#
# Changes in v0.28.13:
# - Initial script. Optional query and entity_kind. Success code is ISL-SUC-001.

set -euo pipefail

die() {
  echo "core-search-participants: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: core-search-participants.sh [query] [--entity-kind order|service|product|catalog|process] [--limit N]

query is optional and may be shorter than 2 characters. An empty query lists
the first page. limit is 1..100 (server default 50).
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
ENTITY_KIND=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage ;;
    --limit)
      shift
      [[ $# -gt 0 ]] || die "missing value after --limit"
      LIMIT="$(trim "$1")"
      ;;
    --entity-kind)
      shift
      [[ $# -gt 0 ]] || die "missing value after --entity-kind"
      ENTITY_KIND="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | xargs)"
      ;;
    *) die "unknown argument: $1" ;;
  esac
  shift
done

if [[ -n "$ENTITY_KIND" ]]; then
  case "$ENTITY_KIND" in
    order|service|product|catalog|process) ;;
    *) die "entity-kind must be order, service, product, catalog, or process" ;;
  esac
fi
if [[ -n "$LIMIT" ]]; then
  [[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || die "limit must be an integer 1..100"
  [[ "$LIMIT" -le 100 ]] || die "limit must be an integer 1..100"
fi

resolve_auth
CURL_ARGS=(--get --data-urlencode "query=${QUERY}")
if [[ -n "$ENTITY_KIND" ]]; then
  CURL_ARGS+=(--data-urlencode "entity_kind=${ENTITY_KIND}")
fi
if [[ -n "$LIMIT" ]]; then
  CURL_ARGS+=(--data-urlencode "limit=${LIMIT}")
fi
bash "$AUTH_REQUEST_SCRIPT" GET /api/core/item-selector/search-participants ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
