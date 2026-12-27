#!/usr/bin/env bash
# version: 0.29.19
# List processes visible to the caller (GET /api/admin/app/processes/fetch-all).
# File: admin-processes-list.sh
#
# Changes in v0.29.19:
# - Initial script. Query params match FetchAll: page, itemsPerPage, search, sortBy, sortDesc.

set -euo pipefail

die() {
  echo "admin-processes-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-list.sh [--page N] [--items-per-page N] [--search "<text>"]
       [--sort-by name|process_id|updated_at|created_at] [--sort-desc]
       admin-processes-list.sh --help

GET /api/admin/app/processes/fetch-all
Success: 200 ADM_PRS-SUC-013
Query: page (default 1), itemsPerPage (default 25, max 100), search (name or process_id),
sortBy (name|process_id|updated_at|created_at, default name), sortDesc=true.
The handler has no status or language query. Each row includes capabilities.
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

PAGE=""
ITEMS_PER_PAGE=""
SEARCH=""
SORT_BY=""
SORT_DESC=""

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
    --search)
      shift
      [[ $# -gt 0 ]] || die "missing value after --search"
      SEARCH="$1"
      ;;
    --sort-by)
      shift
      [[ $# -gt 0 ]] || die "missing value after --sort-by"
      SORT_BY="$1"
      one_of sort-by "$SORT_BY" name process_id updated_at created_at
      ;;
    --sort-desc)
      SORT_DESC="true"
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
if [[ -n "$SEARCH" ]]; then
  CURL_ARGS+=(--data-urlencode "search=${SEARCH}")
fi
if [[ -n "$SORT_BY" ]]; then
  CURL_ARGS+=(--data-urlencode "sortBy=${SORT_BY}")
fi
if [[ -n "$SORT_DESC" ]]; then
  CURL_ARGS+=(--data-urlencode "sortDesc=${SORT_DESC}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET /api/admin/app/processes/fetch-all ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
