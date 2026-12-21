#!/usr/bin/env bash
# version: 0.29.18
# Load one reference dictionary editor payload.
# File: reference-dictionary-editor-get.sh
#
# Changes in v0.29.18:
# - Initial script: GET /api/reference/dictionaries/:id/editor (REF_DCT-SUC-001).

set -euo pipefail

die() {
  printf '%s\n' "reference-dictionary-editor-get: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionary-editor-get.sh --id <uuid>

GET /api/reference/dictionaries/:id/editor
Success: 200 REF_DCT-SUC-001
Permission: reference:dictionaries:read.
Own-scope callers receive 403 AZN-ERR-403 when they do not own the dictionary.

data.dictionary uses snake_case. items[] is the stored static set, or a
preview page for an entity dictionary (preview_total, preview_has_more).
Do not copy those response keys into a PUT body. Writes use camelCase.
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

DICTIONARY_ID=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --id"
      DICTIONARY_ID="$(trim_text "$1")"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$DICTIONARY_ID" ]] || die "--id is required"
is_uuid "$DICTIONARY_ID" || die "dictionary id must be a UUID"

resolve_auth
bash "$AUTH_REQUEST_SCRIPT" GET "/api/reference/dictionaries/${DICTIONARY_ID}/editor"
