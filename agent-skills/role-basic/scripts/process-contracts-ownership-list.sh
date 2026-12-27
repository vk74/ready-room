#!/usr/bin/env bash
# version: 0.29.19
# List owned or signed entities with process-contract clauses
# (GET /api/core/process-contracts/ownership, PRC-SUC-001).
# File: process-contracts-ownership-list.sh
#
# Changes in v0.29.19:
# - Initial script. Optional --entity-type, --filter, and --mode map to
#   entity_type, filter, and mode.

set -euo pipefail

die() {
  echo "process-contracts-ownership-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: process-contracts-ownership-list.sh [--entity-type <type>] [--filter all|in_processes|pending] [--mode owned|signed_by_me]
       process-contracts-ownership-list.sh --help

GET /api/core/process-contracts/ownership
Success: 200 PRC-SUC-001
data.items is the owned-entity list plus a contracts rollup.

Query keys are snake_case:
  entity_type   optional. One owned type. Omitted lists every type.
  filter        all (default), in_processes, or pending. Applied when mode is owned.
  mode          owned (default) or signed_by_me.

An unknown filter or mode is 400 VAL-ERR-001.
When mode is signed_by_me the server lists entities this caller has decided
and does not apply filter.
EOF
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

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi

ENTITY_TYPE=""
FILTER=""
MODE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --entity-type)
      shift
      [[ $# -gt 0 ]] || die "missing value after --entity-type"
      ENTITY_TYPE="$(trim "$1")"
      ;;
    --filter)
      shift
      [[ $# -gt 0 ]] || die "missing value after --filter"
      FILTER="$(trim "$1")"
      ;;
    --mode)
      shift
      [[ $# -gt 0 ]] || die "missing value after --mode"
      MODE="$(trim "$1")"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

if [[ -n "$FILTER" ]]; then
  case "$FILTER" in
    all|in_processes|pending) ;;
    *) die "filter must be all, in_processes, or pending" ;;
  esac
fi
if [[ -n "$MODE" ]]; then
  case "$MODE" in
    owned|signed_by_me) ;;
    *) die "mode must be owned or signed_by_me" ;;
  esac
fi

resolve_auth
CURL_ARGS=(--get)
if [[ -n "$ENTITY_TYPE" ]]; then
  CURL_ARGS+=(--data-urlencode "entity_type=${ENTITY_TYPE}")
fi
if [[ -n "$FILTER" ]]; then
  CURL_ARGS+=(--data-urlencode "filter=${FILTER}")
fi
if [[ -n "$MODE" ]]; then
  CURL_ARGS+=(--data-urlencode "mode=${MODE}")
fi
bash "$AUTH_REQUEST_SCRIPT" GET /api/core/process-contracts/ownership ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
