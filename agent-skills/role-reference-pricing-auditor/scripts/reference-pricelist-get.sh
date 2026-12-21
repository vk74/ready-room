#!/usr/bin/env bash
# version: 0.29.18
# Fetch one price list and a page of its items (GET /api/reference/pricing/pricelists/fetch).
# File: reference-pricelist-get.sh
#
# Changes in v0.29.18:
# - Initial script: GET /api/reference/pricing/pricelists/fetch with id and item pagination.

set -euo pipefail

die() {
  echo "reference-pricelist-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-pricelist-get.sh --id <int> [--page N] [--items-per-page N] [--search TEXT] [--sort-by itemCode|itemType|itemName|listPrice] [--sort-desc]

GET /api/reference/pricing/pricelists/fetch?id=<priceListId>
  --id               price list id (required, integer >= 1)
  --page             item page (server default 1)
  --items-per-page   1..100 (server default 25 when omitted or out of range)
  --search           searchQuery; the server applies it only when length >= 2
  --sort-by          itemCode, itemType, itemName, or listPrice
  --sort-desc        send sortDesc=true
Success: 200 ADM_PRC-SUC-001
data.priceList, data.items, data.rounding_precision, data.itemsPagination
EOF
}

PRICE_LIST_ID=""
PAGE=""
ITEMS_PER_PAGE=""
SEARCH=""
SORT_BY=""
SORT_DESC=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --id"
      PRICE_LIST_ID="$(printf '%s' "$1" | xargs)"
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
    --sort-by)
      shift
      [[ $# -gt 0 ]] || die "missing value after --sort-by"
      SORT_BY="$(printf '%s' "$1" | xargs)"
      ;;
    --sort-desc)
      SORT_DESC=1
      ;;
    *)
      usage >&2
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$PRICE_LIST_ID" ]] || {
  usage >&2
  die "--id is required"
}
[[ "$PRICE_LIST_ID" =~ ^[0-9]+$ ]] || die "--id must be an integer >= 1"
[[ "$PRICE_LIST_ID" -ge 1 ]] || die "--id must be an integer >= 1"

if [[ -n "$PAGE" ]]; then
  [[ "$PAGE" =~ ^[0-9]+$ ]] || die "--page must be a positive integer"
  [[ "$PAGE" -ge 1 ]] || die "--page must be a positive integer"
fi
if [[ -n "$ITEMS_PER_PAGE" ]]; then
  [[ "$ITEMS_PER_PAGE" =~ ^[0-9]+$ ]] || die "--items-per-page must be an integer 1..100"
  [[ "$ITEMS_PER_PAGE" -ge 1 && "$ITEMS_PER_PAGE" -le 100 ]] || die "--items-per-page must be an integer 1..100"
fi
if [[ -n "$SORT_BY" ]]; then
  case "$SORT_BY" in
    itemCode|itemType|itemName|listPrice) ;;
    *) die "--sort-by must be itemCode, itemType, itemName, or listPrice" ;;
  esac
fi

if [[ -n "$SEARCH" ]]; then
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

QUERY="id=${PRICE_LIST_ID}"
append_q() {
  local key="$1"
  local val="$2"
  local enc
  enc="$(printf '%s' "$val" | jq -sRr @uri)"
  QUERY="${QUERY}&${key}=${enc}"
}
append_raw() {
  local key="$1"
  local val="$2"
  QUERY="${QUERY}&${key}=${val}"
}

[[ -n "$PAGE" ]] && append_raw "page" "$PAGE"
[[ -n "$ITEMS_PER_PAGE" ]] && append_raw "itemsPerPage" "$ITEMS_PER_PAGE"
[[ -n "$SEARCH" ]] && append_q "searchQuery" "$SEARCH"
[[ -n "$SORT_BY" ]] && append_raw "sortBy" "$SORT_BY"
[[ "$SORT_DESC" -eq 1 ]] && append_raw "sortDesc" "true"

bash "$AUTH_REQUEST_SCRIPT" GET "/api/reference/pricing/pricelists/fetch?${QUERY}"
