#!/usr/bin/env bash
# version: 0.28.13
# Update an admin product (partial merge; see api-contract for authoritative fields).
# File: admin-products-update.sh
#
# Changes in v0.28.13:
# - Monorepo auth fallback is ../../role-basic/scripts/role-request.sh.
# - Calls live routes under /api/admin/app/products or /api/admin/app/product-lines.
# - Optional --technical-owner and --commercial-owner set technicalOwner and commercialOwner on the JSON body.
#
# Changes in v1.0.1:
# - Auth wrapper resolution: REQUEST_SCRIPT / role-request.sh / ../../role-auth/scripts/ (renamed from evi-*).
#
# Changes in v1.0.0:
# - Initial script: POST /api/admin/app/products/update with JSON payload file.
# - Warns when specialistsGroups or image file ids are present (authoritative side effects).

set -euo pipefail

die() {
  echo "admin-products-update: $*" >&2
  exit 1
}

usage() {
  echo "Usage: admin-products-update.sh <payload.json> [--technical-owner <username>] [--commercial-owner <username>]" >&2
  exit 1
}

PAYLOAD_FILE=""
TECHNICAL_OWNER=""
COMMERCIAL_OWNER=""
SEEN_TECH=0
SEEN_COM=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --technical-owner)
      [[ $# -ge 2 ]] || usage
      TECHNICAL_OWNER="$(printf '%s' "$2" | xargs)"
      [[ -n "$TECHNICAL_OWNER" ]] || die "empty --technical-owner"
      SEEN_TECH=1
      shift 2
      ;;
    --commercial-owner)
      [[ $# -ge 2 ]] || usage
      COMMERCIAL_OWNER="$(printf '%s' "$2" | xargs)"
      [[ -n "$COMMERCIAL_OWNER" ]] || die "empty --commercial-owner"
      SEEN_COM=1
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

if command -v jq >/dev/null 2>&1; then
  if jq -e 'has("specialistsGroups")' "$PAYLOAD_FILE" >/dev/null 2>&1; then
    echo "admin-products-update: warning: specialistsGroups is an authoritative full replace — unlisted groups are removed; use admin-products-specialists-add.sh to add without dropping existing groups" >&2
  fi
  if jq -e 'has("detailImageFileId") or has("thumbnailImageFileId")' "$PAYLOAD_FILE" >/dev/null 2>&1; then
    echo "admin-products-update: note: image file id fields trigger FS reconcile on both image slots; upload files via role-basic first (entity_type=product)" >&2
  fi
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

if [[ "$SEEN_TECH" -eq 1 || "$SEEN_COM" -eq 1 ]]; then
  command -v jq >/dev/null 2>&1 || die "required command not found: jq"
  BODY_TMP="$(mktemp)"
  SEND_FILE="$BODY_TMP"
  jq_args=()
  filter='.'
  if [[ "$SEEN_TECH" -eq 1 ]]; then
    jq_args+=(--arg technicalOwner "$TECHNICAL_OWNER")
    filter="$filter | .technicalOwner = \$technicalOwner"
  fi
  if [[ "$SEEN_COM" -eq 1 ]]; then
    jq_args+=(--arg commercialOwner "$COMMERCIAL_OWNER")
    filter="$filter | .commercialOwner = \$commercialOwner"
  fi
  jq "${jq_args[@]+"${jq_args[@]}"}" "$filter" "$PAYLOAD_FILE" > "$SEND_FILE"
fi

bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/app/products/update \
  -H "Content-Type: application/json" \
  --data-binary "@${SEND_FILE}"
