#!/usr/bin/env bash
# version: 0.29.18
# Preserve-and-upsert or delete one tax-region category binding.
# Fetches the current full set, keeps untouched ids, then POSTs the surviving set.
# File: reference-tax-region-upsert.sh
#
# Changes in v0.29.18:
# - Initial helper: GET /api/reference/tax-regions/fetchall, merge one change,
#   POST /api/reference/tax-regions/update with every surviving binding id.

set -euo pipefail

die() {
  echo "reference-tax-region-upsert: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-tax-region-upsert.sh --region-id <uuid> --category <name> --vat-rate <0..99|null>
       reference-tax-region-upsert.sh --region-id <uuid> --delete-category <name> --confirm
       reference-tax-region-upsert.sh --region-id <uuid> --delete-id <int> --confirm

Safe partial edit around the full-set replace at POST /api/reference/tax-regions/update.
Loads GET /api/reference/tax-regions/fetchall, keeps every other binding id for the region,
applies one upsert or one delete, then submits the surviving set.

--vat-rate is an integer 0..99, or null.
Deletes require --confirm.
EOF
}

REGION_ID=""
CATEGORY=""
VAT_RATE=""
VAT_RATE_SET=0
DELETE_CATEGORY=""
DELETE_ID=""
CONFIRM=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --region-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --region-id"
      REGION_ID="$(printf '%s' "$1" | xargs)"
      ;;
    --category)
      shift
      [[ $# -gt 0 ]] || die "missing value after --category"
      CATEGORY="$(printf '%s' "$1" | xargs)"
      ;;
    --vat-rate)
      shift
      [[ $# -gt 0 ]] || die "missing value after --vat-rate"
      VAT_RATE="$(printf '%s' "$1" | xargs)"
      VAT_RATE_SET=1
      ;;
    --delete-category)
      shift
      [[ $# -gt 0 ]] || die "missing value after --delete-category"
      DELETE_CATEGORY="$(printf '%s' "$1" | xargs)"
      ;;
    --delete-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --delete-id"
      DELETE_ID="$(printf '%s' "$1" | xargs)"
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

[[ -n "$REGION_ID" ]] || {
  usage >&2
  die "--region-id is required"
}
[[ "$REGION_ID" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]] \
  || die "region_id must be a UUID"
REGION_ID="$(printf '%s' "$REGION_ID" | tr '[:upper:]' '[:lower:]')"

UPSERT=0
DELETE=0
[[ -n "$CATEGORY" || "$VAT_RATE_SET" -eq 1 ]] && UPSERT=1
[[ -n "$DELETE_CATEGORY" || -n "$DELETE_ID" ]] && DELETE=1
[[ "$UPSERT" -eq 1 && "$DELETE" -eq 1 ]] && die "upsert flags and delete flags cannot be combined"
[[ "$UPSERT" -eq 1 || "$DELETE" -eq 1 ]] || {
  usage >&2
  die "pass --category and --vat-rate, or a delete flag"
}

if [[ "$UPSERT" -eq 1 ]]; then
  [[ -n "$CATEGORY" ]] || die "--category is required for upsert"
  [[ "$VAT_RATE_SET" -eq 1 ]] || die "--vat-rate is required for upsert"
  VAT_LOWER="$(printf '%s' "$VAT_RATE" | tr '[:upper:]' '[:lower:]')"
  if [[ "$VAT_LOWER" != "null" ]]; then
    [[ "$VAT_RATE" =~ ^[0-9]+$ ]] || die "--vat-rate must be an integer 0..99 or null"
    [[ "$VAT_RATE" -ge 0 && "$VAT_RATE" -le 99 ]] || die "--vat-rate must be an integer 0..99 or null"
  fi
fi

if [[ "$DELETE" -eq 1 ]]; then
  [[ -z "$DELETE_CATEGORY" || -z "$DELETE_ID" ]] || die "pass only one of --delete-category or --delete-id"
  if [[ -n "$DELETE_ID" ]]; then
    [[ "$DELETE_ID" =~ ^[0-9]+$ ]] || die "--delete-id must be a positive integer"
    [[ "$DELETE_ID" -ge 1 ]] || die "--delete-id must be a positive integer"
  fi
  [[ "$CONFIRM" -eq 1 ]] || die "refusing to delete a binding without --confirm. Re-run with --confirm after checking the current set"
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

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

LIST_BODY="$(bash "$AUTH_REQUEST_SCRIPT" GET "/api/reference/tax-regions/fetchall")" \
  || { printf '%s\n' "$LIST_BODY"; die "failed to list current tax region bindings"; }

printf '%s' "$LIST_BODY" | jq -e '.success == true and (.data.bindings | type == "array")' >/dev/null \
  || die "unexpected response shape from GET /api/reference/tax-regions/fetchall"

EXISTING_JSON="$(printf '%s' "$LIST_BODY" | jq -c --arg rid "$REGION_ID" '
  [.data.bindings[]?
    | select((.region_id | ascii_downcase) == $rid)
    | {id: .id, category_name: .category_name, vat_rate: .vat_rate}]
')" || die "failed to extract bindings for region ${REGION_ID}"

SURVIVING_JSON=""
if [[ "$UPSERT" -eq 1 ]]; then
  if [[ "$VAT_LOWER" == "null" ]]; then
    SURVIVING_JSON="$(jq -cn --argjson cur "$EXISTING_JSON" --arg cat "$CATEGORY" '
      ($cur | map(select(.category_name == $cat)) | .[0]) as $hit
      | if $hit == null then
          $cur + [{category_name: $cat, vat_rate: null}]
        else
          $cur | map(if .category_name == $cat then {id: .id, category_name: $cat, vat_rate: null} else {id: .id, category_name: .category_name, vat_rate: .vat_rate} end)
        end
    ')"
  else
    SURVIVING_JSON="$(jq -cn --argjson cur "$EXISTING_JSON" --arg cat "$CATEGORY" --argjson vat "$VAT_RATE" '
      ($cur | map(select(.category_name == $cat)) | .[0]) as $hit
      | if $hit == null then
          $cur + [{category_name: $cat, vat_rate: $vat}]
        else
          $cur | map(if .category_name == $cat then {id: .id, category_name: $cat, vat_rate: $vat} else {id: .id, category_name: .category_name, vat_rate: .vat_rate} end)
        end
    ')"
  fi
else
  if [[ -n "$DELETE_ID" ]]; then
    MATCH_COUNT="$(printf '%s' "$EXISTING_JSON" | jq --argjson id "$DELETE_ID" '[.[] | select(.id == $id)] | length')"
    [[ "$MATCH_COUNT" -eq 1 ]] || die "no binding id ${DELETE_ID} on region ${REGION_ID}"
    SURVIVING_JSON="$(printf '%s' "$EXISTING_JSON" | jq -c --argjson id "$DELETE_ID" \
      '[.[] | select(.id != $id) | {id: .id, category_name: .category_name, vat_rate: .vat_rate}]')"
  else
    MATCH_COUNT="$(printf '%s' "$EXISTING_JSON" | jq --arg cat "$DELETE_CATEGORY" '[.[] | select(.category_name == $cat)] | length')"
    [[ "$MATCH_COUNT" -eq 1 ]] || die "no binding category ${DELETE_CATEGORY} on region ${REGION_ID}"
    SURVIVING_JSON="$(printf '%s' "$EXISTING_JSON" | jq -c --arg cat "$DELETE_CATEGORY" \
      '[.[] | select(.category_name != $cat) | {id: .id, category_name: .category_name, vat_rate: .vat_rate}]')"
  fi
fi

echo "reference-tax-region-upsert: region ${REGION_ID}: keeping $(printf '%s' "$SURVIVING_JSON" | jq 'length') binding(s) after the edit" >&2

PAYLOAD="$(jq -cn --arg rid "$REGION_ID" --argjson bindings "$SURVIVING_JSON" \
  '{region_id: $rid, bindings: $bindings}')"

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/reference/tax-regions/update" \
  -H "Content-Type: application/json" \
  --data-binary @-
