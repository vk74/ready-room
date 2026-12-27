#!/usr/bin/env bash
# version: 0.29.19
# Search users for assignment and watcher pickers (GET /api/core/item-selector/search-users).
# File: core-search-users.sh
#
# Changes in v0.29.19:
# - Adds --only-bots, which sends only_bots=true. The server then lists bot
#   accounts and ignores include_bots and exclude_system.
#
# Changes in v0.28.13:
# - query is optional and defaults to empty, which lists the first page.
# - Adds --organization-id and --in-system-organization.
# - Resolves role-request.sh from REQUEST_SCRIPT, this directory, then scripts/_lib.

set -euo pipefail

die() {
  echo "core-search-users: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: core-search-users.sh [query] [--limit N] [--include-bots] [--only-bots] [--exclude-system]
                           [--organization-id UUID] [--in-system-organization]

query is optional. An empty query lists the first page. A non-empty query must
be at least 2 characters. limit is 1..100 (server default 20).
--include-bots sets include_bots=true. --only-bots sets only_bots=true.
When only_bots is true the server lists bot accounts and ignores include_bots
and exclude_system. --exclude-system sets exclude_system=true.
--organization-id limits results to members of that organization.
--in-system-organization limits results to the system organization. When both
organization flags are sent, the server applies the system-organization filter.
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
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
INCLUDE_BOTS="0"
ONLY_BOTS="0"
EXCLUDE_SYSTEM="0"
ORGANIZATION_ID=""
IN_SYSTEM_ORGANIZATION="0"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h) usage ;;
    --limit)
      shift
      [[ $# -gt 0 ]] || die "missing value after --limit"
      LIMIT="$(trim "$1")"
      ;;
    --include-bots) INCLUDE_BOTS="1" ;;
    --only-bots) ONLY_BOTS="1" ;;
    --exclude-system) EXCLUDE_SYSTEM="1" ;;
    --organization-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --organization-id"
      ORGANIZATION_ID="$(trim "$1")"
      ;;
    --in-system-organization) IN_SYSTEM_ORGANIZATION="1" ;;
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
if [[ -n "$ORGANIZATION_ID" ]]; then
  is_uuid "$ORGANIZATION_ID" || die "organization-id must be a UUID"
fi

resolve_auth
CURL_ARGS=(--get --data-urlencode "query=${QUERY}")
if [[ -n "$LIMIT" ]]; then
  CURL_ARGS+=(--data-urlencode "limit=${LIMIT}")
fi
if [[ "$INCLUDE_BOTS" == "1" ]]; then
  CURL_ARGS+=(--data-urlencode "include_bots=true")
fi
if [[ "$ONLY_BOTS" == "1" ]]; then
  CURL_ARGS+=(--data-urlencode "only_bots=true")
fi
if [[ "$EXCLUDE_SYSTEM" == "1" ]]; then
  CURL_ARGS+=(--data-urlencode "exclude_system=true")
fi
if [[ -n "$ORGANIZATION_ID" ]]; then
  CURL_ARGS+=(--data-urlencode "organization_id=${ORGANIZATION_ID}")
fi
if [[ "$IN_SYSTEM_ORGANIZATION" == "1" ]]; then
  CURL_ARGS+=(--data-urlencode "in_system_organization=true")
fi
bash "$AUTH_REQUEST_SCRIPT" GET /api/core/item-selector/search-users ${CURL_ARGS[@]+"${CURL_ARGS[@]}"}
