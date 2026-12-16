#!/usr/bin/env bash
# version: 0.29.14
# Load catalog sections and the caller's region context (GET /api/catalog/init).
# File: catalog-init.sh
#
# Changes in v0.29.14:
# - Initial script. Optional --language maps to the language query. Success code is CAT-SUC-001.
# - region_set false means location_id is unset. This route does not return CAT-ERR-002.

set -euo pipefail

die() {
  printf '%s\n' "catalog-init: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: catalog-init.sh [--language LANG]
       catalog-init.sh --help

GET /api/catalog/init
Success: 200 CAT-SUC-001

--language maps to the language query. An unknown language falls back to the
instance fallback language. data.region_set is false when location_id is unset.
data.sections lists only catalog sections the caller may read.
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

trim() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

LANG_VALUE=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help must be the only argument"
      ;;
    --language)
      shift
      [[ $# -gt 0 ]] || die "missing value after --language"
      [[ -z "$LANG_VALUE" ]] || die "--language was given twice"
      LANG_VALUE="$(trim "$1")"
      [[ -n "$LANG_VALUE" ]] || die "--language is empty"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

PATH_PART="/api/catalog/init"
if [[ -n "$LANG_VALUE" ]]; then
  ENC="$(printf '%s' "$LANG_VALUE" | jq -sRr @uri)"
  PATH_PART="${PATH_PART}?language=${ENC}"
fi
bash "$AUTH_REQUEST_SCRIPT" GET "$PATH_PART"
