#!/usr/bin/env bash
# version: 0.29.18
# List currencies (GET /api/reference/currencies/fetchall).
# File: reference-currencies-list.sh
#
# Changes in v0.29.18:
# - Initial script: GET /api/reference/currencies/fetchall with optional --active-only.

set -euo pipefail

die() {
  echo "reference-currencies-list: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-currencies-list.sh [--active-only]

GET /api/reference/currencies/fetchall
  --active-only  send activeOnly=true (active currencies only)
Success: 200 REF_CUR-SUC-001
data.currencies[]: code, name, symbol, active, rounding_precision
EOF
}

ACTIVE_ONLY=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --active-only)
      ACTIVE_ONLY=1
      ;;
    *)
      usage >&2
      die "unknown argument: $1"
      ;;
  esac
  shift
done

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

REQUEST_PATH="/api/reference/currencies/fetchall"
if [[ "$ACTIVE_ONLY" -eq 1 ]]; then
  REQUEST_PATH="${REQUEST_PATH}?activeOnly=true"
fi

bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH"
