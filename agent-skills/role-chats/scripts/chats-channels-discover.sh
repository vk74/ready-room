#!/usr/bin/env bash
# version: 0.29.12
# List channels the caller can read, including channels not on the shelf.
# File: chats-channels-discover.sh
#
# Changes in v0.29.12:
# - Initial script: GET /api/communications/channels/discover.

set -euo pipefail

die() {
  printf '%s\n' "chats-channels-discover: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chats-channels-discover.sh [--search TEXT] [--include-archived]
       [--sort createdDesc|topicAsc|topicDesc|createdAsc|ownerAsc|messagesDesc]
       [--page N] [--items-per-page N]

GET /api/communications/channels/discover
Success: 200 COM-SUC-008
data.channels and data.pagination.

Lists channels that pass read access. Shelf membership is not required.
Omitting --include-archived leaves archived channels out.
--include-archived includes archived channels the caller can read.
An auditor, admin, or global moderator can use it without joining.
sort is case-sensitive. Omitted sort is createdDesc (created_at descending).
Any other sort is 400 VAL-ERR-001.
search matches topic and channel_number. page >= 1. items-per-page is 1..100.
Omitted page and itemsPerPage use the server defaults 1 and 25.
A bot with is_staff true in the system organization can see audience staff channels.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in \
      "${SCRIPT_DIR}/role-request.sh" \
      "${SCRIPT_DIR}/_lib/role-request.sh" \
      "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"
    do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

require_page() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]] || die "page must be an integer >= 1"
}

require_items_per_page() {
  [[ "$1" =~ ^[1-9][0-9]*$ ]] || die "items-per-page must be an integer 1..100"
  [[ "$1" -le 100 ]] || die "items-per-page must be an integer 1..100"
}

uri_encode() {
  printf '%s' "$1" | jq -sRr @uri
}

append_query() {
  local part="$1"
  if [[ -n "$QUERY" ]]; then
    QUERY="${QUERY}&${part}"
  else
    QUERY="$part"
  fi
}

SEARCH=""
SEARCH_SET=0
INCLUDE_ARCHIVED=0
SORT=""
SORT_SET=0
PAGE=""
PAGE_SET=0
ITEMS_PER_PAGE=""
ITEMS_PER_PAGE_SET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --search)
      [[ "$SEARCH_SET" -eq 0 ]] || die "--search was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --search"
      SEARCH="$(trim_text "$1")"
      SEARCH_SET=1
      ;;
    --include-archived)
      [[ "$INCLUDE_ARCHIVED" -eq 0 ]] || die "--include-archived was given twice"
      INCLUDE_ARCHIVED=1
      ;;
    --sort)
      [[ "$SORT_SET" -eq 0 ]] || die "--sort was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --sort"
      SORT="$(trim_text "$1")"
      case "$SORT" in
        createdDesc|topicAsc|topicDesc|createdAsc|ownerAsc|messagesDesc) ;;
        *) die "sort must be createdDesc, topicAsc, topicDesc, createdAsc, ownerAsc, or messagesDesc" ;;
      esac
      SORT_SET=1
      ;;
    --page)
      [[ "$PAGE_SET" -eq 0 ]] || die "--page was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --page"
      PAGE="$(trim_text "$1")"
      require_page "$PAGE"
      PAGE_SET=1
      ;;
    --items-per-page)
      [[ "$ITEMS_PER_PAGE_SET" -eq 0 ]] || die "--items-per-page was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --items-per-page"
      ITEMS_PER_PAGE="$(trim_text "$1")"
      require_items_per_page "$ITEMS_PER_PAGE"
      ITEMS_PER_PAGE_SET=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

QUERY=""
if [[ "$SEARCH_SET" -eq 1 && -n "$SEARCH" ]]; then
  append_query "search=$(uri_encode "$SEARCH")"
fi
if [[ "$INCLUDE_ARCHIVED" -eq 1 ]]; then
  append_query "includeArchived=true"
fi
if [[ "$SORT_SET" -eq 1 ]]; then
  append_query "sort=$(uri_encode "$SORT")"
fi
if [[ "$PAGE_SET" -eq 1 ]]; then
  append_query "page=$(uri_encode "$PAGE")"
fi
if [[ "$ITEMS_PER_PAGE_SET" -eq 1 ]]; then
  append_query "itemsPerPage=$(uri_encode "$ITEMS_PER_PAGE")"
fi

REQUEST_PATH="/api/communications/channels/discover"
if [[ -n "$QUERY" ]]; then
  REQUEST_PATH="${REQUEST_PATH}?${QUERY}"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH"
