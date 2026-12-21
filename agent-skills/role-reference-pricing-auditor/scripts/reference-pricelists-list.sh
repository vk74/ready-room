#!/usr/bin/env bash
# version: 0.29.18
# List price lists with pagination and filters (GET /api/reference/pricing/pricelists/fetchall).
# File: reference-pricelists-list.sh
#
# Changes in v0.29.18:
# - Initial script: GET /api/reference/pricing/pricelists/fetchall with page, itemsPerPage,
#   searchQuery, statusFilter, and currencyFilter.

set -euo pipefail

die() {
  echo "reference-pricelists-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-pricelists-list.sh [--page N] [--items-per-page N] [--search TEXT] [--status active|disabled] [--currency CODE]

GET /api/reference/pricing/pricelists/fetchall
  --page             page (server default 1)
  --items-per-page   1..100 (server default 25 when omitted or out of range)
  --search           searchQuery; the server applies it only when length >= 2
  --status           statusFilter: active or disabled
  --currency         currencyFilter: exact currency_code
Success: 200 ADM_PRC-SUC-007
data.priceLists, data.occupiedRegions, data.pagination
EOF
}

PAGE=""
ITEMS_PER_PAGE=""
SEARCH=""
STATUS=""
CURRENCY=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --page"
      PAGE="$(printf '%s' "$1" | xargs)"
      ;;
    --items-per-page)
      shift
      [[ $# -gt 0 ]] || die "missing value after --items-per-page"
      ITEMS_PER_PAGE="$(printf '%s' "$1" | xargs)"
      ;;
    --search)
      shift
      [[ $# -gt 0 ]] || die "missing value after --search"
      SEARCH="$(printf '%s' "$1" | xargs)"
      ;;
    --status)
      shift
      [[ $# -gt 0 ]] || die "missing value after --status"
      STATUS="$(printf '%s' "$1" | xargs)"
      ;;
    --currency)
      shift
      [[ $# -gt 0 ]] || die "missing value after --currency"
      CURRENCY="$(printf '%s' "$1" | xargs)"
      ;;
    *)
      usage >&2
      die "unknown argument: $1"
      ;;
  esac
  shift
done

if [[ -n "$PAGE" ]]; then
  [[ "$PAGE" =~ ^[0-9]+$ ]] || die "--page must be a positive integer"
  [[ "$PAGE" -ge 1 ]] || die "--page must be a positive integer"
fi
if [[ -n "$ITEMS_PER_PAGE" ]]; then
  [[ "$ITEMS_PER_PAGE" =~ ^[0-9]+$ ]] || die "--items-per-page must be an integer 1..100"
  [[ "$ITEMS_PER_PAGE" -ge 1 && "$ITEMS_PER_PAGE" -le 100 ]] || die "--items-per-page must be an integer 1..100"
fi
if [[ -n "$STATUS" ]]; then
  case "$STATUS" in
    active|disabled) ;;
    *) die "--status must be active or disabled" ;;
  esac
fi

NEED_JQ=0
[[ -n "$SEARCH" || -n "$CURRENCY" ]] && NEED_JQ=1
if [[ "$NEED_JQ" -eq 1 ]]; then
  command -v jq >/dev/null 2>&1 || die "required command not found: jq"
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Resolve the shared auth wrapper: env override, vendored copy, monorepo path.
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

QUERY=""
append_q() {
  local key="$1"
  local val="$2"
  local enc
  enc="$(printf '%s' "$val" | jq -sRr @uri)"
  if [[ -n "$QUERY" ]]; then
    QUERY="${QUERY}&${key}=${enc}"
  else
    QUERY="${key}=${enc}"
  fi
}
append_raw() {
  local key="$1"
  local val="$2"
  if [[ -n "$QUERY" ]]; then
    QUERY="${QUERY}&${key}=${val}"
  else
    QUERY="${key}=${val}"
  fi
}

[[ -n "$PAGE" ]] && append_raw "page" "$PAGE"
[[ -n "$ITEMS_PER_PAGE" ]] && append_raw "itemsPerPage" "$ITEMS_PER_PAGE"
[[ -n "$SEARCH" ]] && append_q "searchQuery" "$SEARCH"
[[ -n "$STATUS" ]] && append_raw "statusFilter" "$STATUS"
[[ -n "$CURRENCY" ]] && append_q "currencyFilter" "$CURRENCY"

REQUEST_PATH="/api/reference/pricing/pricelists/fetchall"
if [[ -n "$QUERY" ]]; then
  REQUEST_PATH="${REQUEST_PATH}?${QUERY}"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH"
