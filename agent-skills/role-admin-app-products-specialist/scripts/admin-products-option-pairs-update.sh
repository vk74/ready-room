#!/usr/bin/env bash
# version: 0.28.13
# Update option-product pairs for a main product.
# File: admin-products-option-pairs-update.sh
#
# Changes in v0.28.13:
# - Monorepo auth fallback is ../../role-basic/scripts/role-request.sh.
# - Calls live routes under /api/admin/app/products or /api/admin/app/product-lines.
# - relationKind accepts optional, required, incompatible, or list. Optional --max-units-count sets maxUnitsCount on every pair.
#
# Changes in v1.0.1:
# - Auth wrapper resolution: REQUEST_SCRIPT / role-request.sh / ../../role-auth/scripts/ (renamed from evi-*).
#
# Changes in v1.0.0:
# - Initial script: POST /api/admin/app/products/update-product-option-pairs with JSON payload file.

set -euo pipefail

die() {
  echo "admin-products-option-pairs-update: $*" >&2
  exit 1
}

usage() {
  echo "Usage: admin-products-option-pairs-update.sh <payload.json> [--max-units-count <int>]" >&2
  exit 1
}

PAYLOAD_FILE=""
MAX_UNITS=""
SEEN_MAX=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --max-units-count)
      [[ $# -ge 2 ]] || usage
      MAX_UNITS="$(printf '%s' "$2" | xargs)"
      [[ "$MAX_UNITS" =~ ^[1-9][0-9]*$ ]] || die "--max-units-count must be a positive integer"
      SEEN_MAX=1
      shift 2
      ;;
    --)
      shift
      while [[ $# -gt 0 ]]; do
        [[ -z "$PAYLOAD_FILE" ]] || usage
        PAYLOAD_FILE="$1"
        shift
      done
      break
      ;;
    -*)
      die "unknown option: $1"
      ;;
    *)
      [[ -z "$PAYLOAD_FILE" ]] || usage
      PAYLOAD_FILE="$1"
      shift
      ;;
  esac
done
[[ -n "$PAYLOAD_FILE" ]] || usage
[[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
jq -e '
  (.pairs // [])
  | all(
      (.relationKind == null)
      or (
        (.relationKind | type) == "string"
        and (
          .relationKind == "optional"
          or .relationKind == "required"
          or .relationKind == "incompatible"
          or .relationKind == "list"
        )
      )
    )
' "$PAYLOAD_FILE" >/dev/null || die "relationKind must be optional, required, incompatible, or list"
list_count="$(jq '[.pairs[]? | select(.relationKind == "list")] | length' "$PAYLOAD_FILE")"
if [[ "$list_count" -eq 1 ]]; then
  die "relationKind list requires at least two list pairs in one request"
fi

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

SEND_FILE="$PAYLOAD_FILE"
BODY_TMP=""
cleanup() {
  if [[ -n "$BODY_TMP" && -f "$BODY_TMP" ]]; then
    rm -f "$BODY_TMP"
  fi
}
trap cleanup EXIT

if [[ "$SEEN_MAX" -eq 1 ]]; then
  pair_count="$(jq '(.pairs // []) | length' "$PAYLOAD_FILE")"
  [[ "$pair_count" -ge 1 ]] || die "payload has no pairs"
  BODY_TMP="$(mktemp)"
  SEND_FILE="$BODY_TMP"
  jq --argjson maxUnitsCount "$MAX_UNITS" '.pairs |= map(. + {maxUnitsCount: $maxUnitsCount})' "$PAYLOAD_FILE" > "$SEND_FILE"
fi

bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/app/products/update-product-option-pairs \
  -H "Content-Type: application/json" \
  --data-binary "@${SEND_FILE}"
