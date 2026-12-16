#!/usr/bin/env bash
# version: 0.29.14
# Read one reference dictionary and its items (GET /api/reference/dictionaries/:id/items).
# File: reference-dictionary-items.sh
#
# Changes in v0.29.14:
# - Optional --query, --limit, and --include-ids map to q, limit, and includeIds. The dictionary UUID stays the first argument.
#
# Changes in v0.28.13:
# - Initial script. Success code is REF_DCT-SUC-008. Items include inactive rows; filter is_active when needed.

set -euo pipefail

die() {
  echo "reference-dictionary-items: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionary-items.sh <dictionary_uuid>
       [--query TEXT] [--limit N] [--include-ids CSV]
Usage: reference-dictionary-items.sh --help

GET /api/reference/dictionaries/:id/items
Success: 200 REF_DCT-SUC-008

<dictionary_uuid> is required and stays the first argument.

--query, --limit, and --include-ids apply to an entity-backed dictionary
(source_type entity, source_key groups or organizations). They map to the
query parameters q, limit, and includeIds. A static dictionary ignores them
and returns every stored item, including inactive rows, with has_more false.

--limit is an integer 1..100. Omitted, the server uses 50. The server clamps
a larger value to 100; this script refuses it. --include-ids is a
comma-separated list of at most 50 UUIDs. The server merges those ids onto
the page, including an inactive row that still matches the source config,
and skips a blank or invalid id. This script refuses an invalid id and a
list longer than 50.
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

uri_encode() {
  printf '%s' "$1" | jq -sRr @uri
}

if [[ $# -ge 1 ]]; then
  case "$1" in
    --help|-h)
      if [[ $# -ne 1 ]]; then
        die "--help does not take other arguments"
      fi
      usage
      exit 0
      ;;
  esac
fi
[[ $# -ge 1 ]] || { usage >&2; exit 1; }

DICTIONARY_ID="$(printf '%s' "$1" | xargs)"
shift
case "$DICTIONARY_ID" in
  --*) die "dictionary uuid is the first argument (see --help)" ;;
esac
is_uuid "$DICTIONARY_ID" || die "dictionary id must be a UUID"

QUERY_TEXT=""
QUERY_SET=0
LIMIT=""
LIMIT_SET=0
INCLUDE_RAW=""
INCLUDE_SET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      if [[ $# -ne 1 ]]; then
        die "--help does not take other arguments"
      fi
      usage
      exit 0
      ;;
    --query)
      [[ "$QUERY_SET" -eq 0 ]] || die "--query was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --query"
      QUERY_TEXT="$(trim_text "$1")"
      QUERY_SET=1
      ;;
    --limit)
      [[ "$LIMIT_SET" -eq 0 ]] || die "--limit was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --limit"
      LIMIT="$(trim_text "$1")"
      [[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || die "limit must be an integer 1..100"
      [[ "$LIMIT" -le 100 ]] || die "limit must be an integer 1..100"
      LIMIT_SET=1
      ;;
    --include-ids)
      [[ "$INCLUDE_SET" -eq 0 ]] || die "--include-ids was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --include-ids"
      INCLUDE_RAW="$(trim_text "$1")"
      [[ -n "$INCLUDE_RAW" ]] || die "include-ids must list at least one UUID"
      INCLUDE_SET=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

INCLUDE_IDS=""
if [[ "$INCLUDE_SET" -eq 1 ]]; then
  IFS=',' read -r -a INCLUDE_PARTS <<< "$INCLUDE_RAW"
  INCLUDE_COUNT=0
  for part in ${INCLUDE_PARTS[@]+"${INCLUDE_PARTS[@]}"}; do
    token="$(printf '%s' "$part" | xargs)"
    [[ -n "$token" ]] || continue
    is_uuid "$token" || die "include-ids entry must be a UUID: $token"
    if [[ -n "$INCLUDE_IDS" ]]; then
      INCLUDE_IDS="${INCLUDE_IDS},${token}"
    else
      INCLUDE_IDS="$token"
    fi
    INCLUDE_COUNT=$((INCLUDE_COUNT + 1))
  done
  [[ "$INCLUDE_COUNT" -ge 1 ]] || die "include-ids must list at least one UUID"
  [[ "$INCLUDE_COUNT" -le 50 ]] || die "include-ids accepts at most 50 UUIDs"
fi

QUERY_STRING=""
append_query() {
  if [[ -n "$QUERY_STRING" ]]; then
    QUERY_STRING="${QUERY_STRING}&$1"
  else
    QUERY_STRING="$1"
  fi
}

NEED_ENCODE=0
if [[ "$QUERY_SET" -eq 1 && -n "$QUERY_TEXT" ]]; then
  NEED_ENCODE=1
fi
if [[ "$LIMIT_SET" -eq 1 || "$INCLUDE_SET" -eq 1 ]]; then
  NEED_ENCODE=1
fi
if [[ "$NEED_ENCODE" -eq 1 ]]; then
  command -v jq >/dev/null 2>&1 || die "required command not found: jq"
fi
if [[ "$QUERY_SET" -eq 1 && -n "$QUERY_TEXT" ]]; then
  append_query "q=$(uri_encode "$QUERY_TEXT")"
fi
if [[ "$LIMIT_SET" -eq 1 ]]; then
  append_query "limit=$(uri_encode "$LIMIT")"
fi
if [[ "$INCLUDE_SET" -eq 1 ]]; then
  append_query "includeIds=$(uri_encode "$INCLUDE_IDS")"
fi

PATH_PART="/api/reference/dictionaries/${DICTIONARY_ID}/items"
if [[ -n "$QUERY_STRING" ]]; then
  PATH_PART="${PATH_PART}?${QUERY_STRING}"
fi

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET "$PATH_PART"
