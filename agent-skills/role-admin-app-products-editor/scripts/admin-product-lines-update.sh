#!/usr/bin/env bash
# version: 0.28.13
# Update an admin product line.
# File: admin-product-lines-update.sh
#
# Changes in v0.28.13:
# - Monorepo auth fallback is ../../role-basic/scripts/role-request.sh.
# - Calls live routes under /api/admin/app/products or /api/admin/app/product-lines.
# - Optional --owner, --technical-owner, --commercial-owner, --specialists-groups, and --specialists-users merge into the JSON body.
#
# Changes in v1.0.1:
# - Auth wrapper resolution: REQUEST_SCRIPT / role-request.sh / ../../role-auth/scripts/ (renamed from evi-*).
#
# Changes in v1.0.0:
# - Initial script: POST /api/admin/app/product-lines/update with JSON payload file.

set -euo pipefail

die() {
  echo "admin-product-lines-update: $*" >&2
  exit 1
}

usage() {
  echo "Usage: admin-product-lines-update.sh <payload.json> [--owner <username>] [--technical-owner <username>] [--commercial-owner <username>] [--specialists-groups <name,name>] [--specialists-users <username,username>]" >&2
  exit 1
}

split_csv() {
  local raw="$1" part trimmed encoded first=1
  command -v jq >/dev/null 2>&1 || die "required command not found: jq"
  local IFS=','
  CSV_JSON="["
  for part in $raw; do
    trimmed="$(printf '%s' "$part" | xargs)"
    [[ -n "$trimmed" ]] || die "empty list entry"
    encoded="$(printf '%s' "$trimmed" | jq -R .)"
    if [[ "$first" -eq 0 ]]; then
      CSV_JSON="${CSV_JSON},"
    fi
    first=0
    CSV_JSON="${CSV_JSON}${encoded}"
  done
  [[ "$first" -eq 0 ]] || die "empty list"
  CSV_JSON="${CSV_JSON}]"
}

PAYLOAD_FILE=""
OWNER=""
TECHNICAL_OWNER=""
COMMERCIAL_OWNER=""
SEEN_OWNER=0
SEEN_TECH=0
SEEN_COM=0
SEEN_GROUPS=0
SEEN_USERS=0
GROUPS_JSON=""
USERS_JSON=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --owner)
      [[ $# -ge 2 ]] || usage
      OWNER="$(printf '%s' "$2" | xargs)"
      [[ -n "$OWNER" ]] || die "empty --owner"
      SEEN_OWNER=1
      shift 2
      ;;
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
    --specialists-groups)
      [[ $# -ge 2 ]] || usage
      split_csv "$2"
      GROUPS_JSON="$CSV_JSON"
      SEEN_GROUPS=1
      shift 2
      ;;
    --specialists-users)
      [[ $# -ge 2 ]] || usage
      split_csv "$2"
      USERS_JSON="$CSV_JSON"
      SEEN_USERS=1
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
  if jq -e 'has("specialistsGroups") or has("specialistsUsers")' "$PAYLOAD_FILE" >/dev/null 2>&1; then
    echo "admin-product-lines-update: warning: specialistsGroups and specialistsUsers replace the full set when present" >&2
  fi
fi
if [[ "$SEEN_GROUPS" -eq 1 || "$SEEN_USERS" -eq 1 ]]; then
  echo "admin-product-lines-update: warning: --specialists-groups and --specialists-users replace the full set" >&2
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

if [[ "$SEEN_OWNER" -eq 1 || "$SEEN_TECH" -eq 1 || "$SEEN_COM" -eq 1 || "$SEEN_GROUPS" -eq 1 || "$SEEN_USERS" -eq 1 ]]; then
  command -v jq >/dev/null 2>&1 || die "required command not found: jq"
  BODY_TMP="$(mktemp)"
  SEND_FILE="$BODY_TMP"
  jq_args=()
  filter='.'
  if [[ "$SEEN_OWNER" -eq 1 ]]; then
    jq_args+=(--arg owner "$OWNER")
    filter="$filter | .owner = \$owner"
  fi
  if [[ "$SEEN_TECH" -eq 1 ]]; then
    jq_args+=(--arg technicalOwner "$TECHNICAL_OWNER")
    filter="$filter | .technicalOwner = \$technicalOwner"
  fi
  if [[ "$SEEN_COM" -eq 1 ]]; then
    jq_args+=(--arg commercialOwner "$COMMERCIAL_OWNER")
    filter="$filter | .commercialOwner = \$commercialOwner"
  fi
  if [[ "$SEEN_GROUPS" -eq 1 ]]; then
    jq_args+=(--argjson specialistsGroups "$GROUPS_JSON")
    filter="$filter | .specialistsGroups = \$specialistsGroups"
  fi
  if [[ "$SEEN_USERS" -eq 1 ]]; then
    jq_args+=(--argjson specialistsUsers "$USERS_JSON")
    filter="$filter | .specialistsUsers = \$specialistsUsers"
  fi
  jq "${jq_args[@]+"${jq_args[@]}"}" "$filter" "$PAYLOAD_FILE" > "$SEND_FILE"
fi

bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/app/product-lines/update \
  -H "Content-Type: application/json" \
  --data-binary "@${SEND_FILE}"
