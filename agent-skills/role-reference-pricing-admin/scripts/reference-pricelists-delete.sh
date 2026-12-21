#!/usr/bin/env bash
# version: 0.29.18
# Delete one or more price lists (POST /api/reference/pricing/pricelists/delete).
# File: reference-pricelists-delete.sh
#
# Changes in v0.29.18:
# - Initial script: camelCase priceListIds. Requires --confirm.

set -euo pipefail

die() {
  echo "reference-pricelists-delete: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-pricelists-delete.sh --id <int> [--id <int>]... --confirm

POST /api/reference/pricing/pricelists/delete
Body (camelCase): {"priceListIds":[1,2]}
Success: 200 ADM_PRC-SUC-008
data.totalDeleted, data.totalErrors

--confirm is required. Deleting a price list also removes its items and region bindings.
EOF
}

IDS=()
CONFIRM=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --id"
      IDS+=("$(printf '%s' "$1" | xargs)")
      ;;
    --confirm)
      CONFIRM=1
      ;;
    *)
      usage >&2
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ ${#IDS[@]} -gt 0 ]] || {
  usage >&2
  die "at least one --id is required"
}
[[ "$CONFIRM" -eq 1 ]] || die "refusing to delete price lists without --confirm. Re-run with --confirm"

for id in "${IDS[@]+"${IDS[@]}"}"; do
  [[ "$id" =~ ^[0-9]+$ ]] || die "--id must be an integer >= 1: ${id}"
  [[ "$id" -ge 1 ]] || die "--id must be an integer >= 1: ${id}"
done

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

IDS_JSON="$(printf '%s\n' "${IDS[@]+"${IDS[@]}"}" | jq -cs 'map(tonumber)')"
PAYLOAD="$(jq -cn --argjson ids "$IDS_JSON" '{priceListIds: $ids}')"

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

echo "reference-pricelists-delete: warning: deleting ${#IDS[@]} price list(s) and their items" >&2

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/reference/pricing/pricelists/delete" \
  -H "Content-Type: application/json" \
  --data-binary @-
