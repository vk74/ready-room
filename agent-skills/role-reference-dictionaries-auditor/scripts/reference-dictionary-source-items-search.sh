#!/usr/bin/env bash
# version: 0.29.18
# Search items of one registered entity source.
# File: reference-dictionary-source-items-search.sh
#
# Changes in v0.29.18:
# - Initial script: GET /api/reference/dictionaries/sources/:key/items (REF_DCT-SUC-009).

set -euo pipefail

die() {
  printf '%s\n' "reference-dictionary-source-items-search: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionary-source-items-search.sh --source-key groups|organizations
       [--q TEXT] [--limit N] [--include-ids UUID,UUID] [--include-system true|false]

GET /api/reference/dictionaries/sources/:key/items
Success: 200 REF_DCT-SUC-009
Permission: reference:dictionaries:read.

Query names: q, limit, includeIds, includeSystem.
--limit is 1..100. Omitted, the server uses 50.
--include-ids is a comma-separated list of at most 50 UUIDs.
includeSystem defaults to true on this admin search. Only the value false hides
system rows. Inactive rows are included.
An unknown source key is 404 REF_DCT-ERR-002.
data: items[], has_more, total_count.
EOF
}

resolve_auth() {
  local script_dir candidate
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${script_dir}/_lib/role-request.sh" "${script_dir}/../../role-basic/scripts/role-request.sh"; do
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

SOURCE_KEY=""
QUERY_TEXT=""
QUERY_SET=0
LIMIT=""
LIMIT_SET=0
INCLUDE_RAW=""
INCLUDE_SET=0
INCLUDE_SYSTEM=""
INCLUDE_SYSTEM_SET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --source-key)
      shift
      [[ $# -gt 0 ]] || die "missing value after --source-key"
      SOURCE_KEY="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      ;;
    --q)
      shift
      [[ $# -gt 0 ]] || die "missing value after --q"
      QUERY_TEXT="$(trim_text "$1")"
      QUERY_SET=1
      ;;
    --limit)
      shift
      [[ $# -gt 0 ]] || die "missing value after --limit"
      LIMIT="$(trim_text "$1")"
      [[ "$LIMIT" =~ ^[1-9][0-9]*$ ]] || die "--limit must be an integer 1..100"
      [[ "$LIMIT" -le 100 ]] || die "--limit must be an integer 1..100"
      LIMIT_SET=1
      ;;
    --include-ids)
      shift
      [[ $# -gt 0 ]] || die "missing value after --include-ids"
      INCLUDE_RAW="$(trim_text "$1")"
      [[ -n "$INCLUDE_RAW" ]] || die "--include-ids must list at least one UUID"
      INCLUDE_SET=1
      ;;
    --include-system)
      shift
      [[ $# -gt 0 ]] || die "missing value after --include-system"
      INCLUDE_SYSTEM="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      case "$INCLUDE_SYSTEM" in
        true|false) ;;
        *) die "--include-system must be true or false" ;;
      esac
      INCLUDE_SYSTEM_SET=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$SOURCE_KEY" ]] || die "--source-key is required"
case "$SOURCE_KEY" in
  groups|organizations) ;;
  *) die "--source-key must be groups or organizations" ;;
esac

INCLUDE_IDS=""
if [[ "$INCLUDE_SET" -eq 1 ]]; then
  IFS=',' read -r -a INCLUDE_PARTS <<< "$INCLUDE_RAW"
  INCLUDE_COUNT=0
  for part in ${INCLUDE_PARTS[@]+"${INCLUDE_PARTS[@]}"}; do
    token="$(trim_text "$part")"
    [[ -n "$token" ]] || continue
    is_uuid "$token" || die "include-ids entry must be a UUID: $token"
    if [[ -n "$INCLUDE_IDS" ]]; then
      INCLUDE_IDS="${INCLUDE_IDS},${token}"
    else
      INCLUDE_IDS="$token"
    fi
    INCLUDE_COUNT=$((INCLUDE_COUNT + 1))
  done
  [[ "$INCLUDE_COUNT" -ge 1 ]] || die "--include-ids must list at least one UUID"
  [[ "$INCLUDE_COUNT" -le 50 ]] || die "--include-ids accepts at most 50 UUIDs"
fi

resolve_auth

CURL_ARGS=(--get)
if [[ "$QUERY_SET" -eq 1 && -n "$QUERY_TEXT" ]]; then
  CURL_ARGS+=(--data-urlencode "q=${QUERY_TEXT}")
fi
if [[ "$LIMIT_SET" -eq 1 ]]; then
  CURL_ARGS+=(--data-urlencode "limit=${LIMIT}")
fi
if [[ "$INCLUDE_SET" -eq 1 ]]; then
  CURL_ARGS+=(--data-urlencode "includeIds=${INCLUDE_IDS}")
fi
if [[ "$INCLUDE_SYSTEM_SET" -eq 1 ]]; then
  CURL_ARGS+=(--data-urlencode "includeSystem=${INCLUDE_SYSTEM}")
fi

bash "$AUTH_REQUEST_SCRIPT" GET "/api/reference/dictionaries/sources/${SOURCE_KEY}/items" ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
