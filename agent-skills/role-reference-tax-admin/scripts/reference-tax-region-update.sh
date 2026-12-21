#!/usr/bin/env bash
# version: 0.29.18
# Replace the full category-VAT binding set for one tax region
# (POST /api/reference/tax-regions/update). Omitted existing ids are deleted.
# File: reference-tax-region-update.sh
#
# Changes in v0.29.18:
# - Initial script: authoritative full-set replace. Requires --replace-all.
#   Partial edits belong in reference-tax-region-upsert.sh.

set -euo pipefail

die() {
  echo "reference-tax-region-update: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-tax-region-update.sh --replace-all --region-id <uuid> --bindings-json <json>
       reference-tax-region-update.sh --replace-all --region-id <uuid> --bindings-file <path>
       reference-tax-region-update.sh --replace-all --payload-file <path>
       reference-tax-region-update.sh --replace-all --payload-json <json>
       reference-tax-region-update.sh --replace-all   # JSON body on stdin

POST /api/reference/tax-regions/update
Body (snake_case): {"region_id":"<uuid>","bindings":[{"id":1,"category_name":"...","vat_rate":20}]}
Success: 200 REF_TAX-SUC-002

--replace-all is required. This call is an authoritative full-set replace:
any existing binding id omitted from bindings is deleted.
For a partial edit, use reference-tax-region-upsert.sh.
EOF
}

REPLACE_ALL=0
REGION_ID=""
BINDINGS_JSON=""
BINDINGS_FILE=""
PAYLOAD_FILE=""
PAYLOAD_JSON=""
SEEN_BINDINGS_JSON=0
SEEN_BINDINGS_FILE=0
SEEN_PAYLOAD_FILE=0
SEEN_PAYLOAD_JSON=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --replace-all)
      REPLACE_ALL=1
      ;;
    --region-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --region-id"
      REGION_ID="$(printf '%s' "$1" | xargs)"
      ;;
    --bindings-json)
      shift
      [[ $# -gt 0 ]] || die "missing value after --bindings-json"
      BINDINGS_JSON="$1"
      SEEN_BINDINGS_JSON=1
      ;;
    --bindings-file)
      shift
      [[ $# -gt 0 ]] || die "missing value after --bindings-file"
      BINDINGS_FILE="$(printf '%s' "$1" | xargs)"
      SEEN_BINDINGS_FILE=1
      ;;
    --payload-file)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload-file"
      PAYLOAD_FILE="$(printf '%s' "$1" | xargs)"
      SEEN_PAYLOAD_FILE=1
      ;;
    --payload-json)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload-json"
      PAYLOAD_JSON="$1"
      SEEN_PAYLOAD_JSON=1
      ;;
    *)
      usage >&2
      die "unknown argument: $1"
      ;;
  esac
  shift
done

if [[ "$REPLACE_ALL" -ne 1 ]]; then
  die "refusing to update without --replace-all. POST /api/reference/tax-regions/update replaces the full binding set for the region; omitted existing ids are deleted. For a partial edit, use reference-tax-region-upsert.sh"
fi

SOURCE_COUNT=$((SEEN_BINDINGS_JSON + SEEN_BINDINGS_FILE + SEEN_PAYLOAD_FILE + SEEN_PAYLOAD_JSON))
[[ "$SOURCE_COUNT" -le 1 ]] || die "pass only one of --bindings-json, --bindings-file, --payload-file, or --payload-json"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

require_uuid() {
  local value="$1"
  [[ "$value" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]] \
    || die "region_id must be a UUID"
}

PAYLOAD=""
if [[ "$SEEN_PAYLOAD_FILE" -eq 1 ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"
  PAYLOAD="$(cat "$PAYLOAD_FILE")"
elif [[ "$SEEN_PAYLOAD_JSON" -eq 1 ]]; then
  PAYLOAD="$PAYLOAD_JSON"
elif [[ "$SEEN_BINDINGS_JSON" -eq 1 || "$SEEN_BINDINGS_FILE" -eq 1 ]]; then
  [[ -n "$REGION_ID" ]] || die "--region-id is required with --bindings-json or --bindings-file"
  require_uuid "$REGION_ID"
  if [[ "$SEEN_BINDINGS_FILE" -eq 1 ]]; then
    [[ -f "$BINDINGS_FILE" ]] || die "bindings file not found: ${BINDINGS_FILE}"
    BINDINGS_JSON="$(cat "$BINDINGS_FILE")"
  fi
  printf '%s' "$BINDINGS_JSON" | jq -e 'type == "array"' >/dev/null \
    || die "bindings must be a JSON array"
  PAYLOAD="$(jq -cn --arg rid "$REGION_ID" --argjson bindings "$BINDINGS_JSON" \
    '{region_id: $rid, bindings: $bindings}')"
elif [[ ! -t 0 ]]; then
  PAYLOAD="$(cat)"
else
  usage >&2
  die "provide --bindings-json, --bindings-file, --payload-file, --payload-json, or stdin"
fi

printf '%s' "$PAYLOAD" | jq -e 'type == "object"' >/dev/null \
  || die "payload must be a JSON object"
PAYLOAD_REGION="$(printf '%s' "$PAYLOAD" | jq -r '.region_id // empty')"
[[ -n "$PAYLOAD_REGION" ]] || die "payload.region_id is required"
require_uuid "$PAYLOAD_REGION"
if [[ -n "$REGION_ID" ]]; then
  require_uuid "$REGION_ID"
  LEFT="$(printf '%s' "$REGION_ID" | tr '[:upper:]' '[:lower:]')"
  RIGHT="$(printf '%s' "$PAYLOAD_REGION" | tr '[:upper:]' '[:lower:]')"
  [[ "$LEFT" == "$RIGHT" ]] || die "--region-id does not match payload.region_id"
fi
printf '%s' "$PAYLOAD" | jq -e '.bindings | type == "array"' >/dev/null \
  || die "payload.bindings must be a JSON array"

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

echo "reference-tax-region-update: warning: --replace-all submits the full binding set; omitted existing ids are deleted" >&2

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/reference/tax-regions/update" \
  -H "Content-Type: application/json" \
  --data-binary @-
