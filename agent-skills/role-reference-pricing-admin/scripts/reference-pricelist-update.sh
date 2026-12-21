#!/usr/bin/env bash
# version: 0.29.18
# Update a price list header (POST /api/reference/pricing/pricelists/update).
# File: reference-pricelist-update.sh
#
# Changes in v0.29.18:
# - Initial script: snake_case update. Omitted region_ids preserves bindings.
#   --region-id replaces them. --clear-regions sends region_ids: [].

set -euo pipefail

die() {
  echo "reference-pricelist-update: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-pricelist-update.sh --id <int> [--name NAME] [--currency-code CODE] [--description TEXT] [--active true|false] [--owner USERNAME] [--region-id UUID]... [--clear-regions]
       reference-pricelist-update.sh --payload-file <path>
       reference-pricelist-update.sh --payload-json <json>

POST /api/reference/pricing/pricelists/update
Body (snake_case): price_list_id plus optional name, description, currency_code, is_active, owner, region_ids
Success: 200 ADM_PRC-SUC-003

region_ids tri-state:
  omitted or JSON null  preserve existing region bindings
  []                    clear every binding (--clear-regions)
  non-empty array       replace bindings (--region-id, repeatable)
EOF
}

PRICE_LIST_ID=""
NAME=""
NAME_SET=0
CURRENCY_CODE=""
CURRENCY_SET=0
DESCRIPTION=""
DESCRIPTION_SET=0
ACTIVE=""
OWNER=""
OWNER_SET=0
REGION_IDS=()
CLEAR_REGIONS=0
PAYLOAD_FILE=""
PAYLOAD_JSON=""
SEEN_PAYLOAD_FILE=0
SEEN_PAYLOAD_JSON=0
FLAG_MODE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --id"
      PRICE_LIST_ID="$(printf '%s' "$1" | xargs)"
      FLAG_MODE=1
      ;;
    --name)
      shift
      [[ $# -gt 0 ]] || die "missing value after --name"
      NAME="$(printf '%s' "$1" | xargs)"
      NAME_SET=1
      FLAG_MODE=1
      ;;
    --currency-code)
      shift
      [[ $# -gt 0 ]] || die "missing value after --currency-code"
      CURRENCY_CODE="$(printf '%s' "$1" | xargs)"
      CURRENCY_SET=1
      FLAG_MODE=1
      ;;
    --description)
      shift
      [[ $# -gt 0 ]] || die "missing value after --description"
      DESCRIPTION="$1"
      DESCRIPTION_SET=1
      FLAG_MODE=1
      ;;
    --active)
      shift
      [[ $# -gt 0 ]] || die "missing value after --active"
      ACTIVE="$(printf '%s' "$1" | xargs | tr '[:upper:]' '[:lower:]')"
      FLAG_MODE=1
      ;;
    --owner)
      shift
      [[ $# -gt 0 ]] || die "missing value after --owner"
      OWNER="$(printf '%s' "$1" | xargs)"
      OWNER_SET=1
      FLAG_MODE=1
      ;;
    --region-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --region-id"
      REGION_IDS+=("$(printf '%s' "$1" | xargs)")
      FLAG_MODE=1
      ;;
    --clear-regions)
      CLEAR_REGIONS=1
      FLAG_MODE=1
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

PAYLOAD_MODE=0
[[ "$SEEN_PAYLOAD_FILE" -eq 1 || "$SEEN_PAYLOAD_JSON" -eq 1 ]] && PAYLOAD_MODE=1
[[ "$FLAG_MODE" -eq 1 && "$PAYLOAD_MODE" -eq 1 ]] && die "flags cannot be combined with --payload-file or --payload-json"
[[ "$SEEN_PAYLOAD_FILE" -eq 1 && "$SEEN_PAYLOAD_JSON" -eq 1 ]] && die "pass only one of --payload-file or --payload-json"
[[ "$CLEAR_REGIONS" -eq 1 && ${#REGION_IDS[@]} -gt 0 ]] && die "--clear-regions cannot be combined with --region-id"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

require_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]] \
    || die "region_id must be a UUID: $1"
}

PAYLOAD=""
if [[ "$SEEN_PAYLOAD_FILE" -eq 1 ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"
  PAYLOAD="$(cat "$PAYLOAD_FILE")"
elif [[ "$SEEN_PAYLOAD_JSON" -eq 1 ]]; then
  PAYLOAD="$PAYLOAD_JSON"
elif [[ "$FLAG_MODE" -eq 1 ]]; then
  [[ -n "$PRICE_LIST_ID" ]] || die "--id is required"
  [[ "$PRICE_LIST_ID" =~ ^[0-9]+$ ]] || die "--id must be an integer >= 1"
  [[ "$PRICE_LIST_ID" -ge 1 ]] || die "--id must be an integer >= 1"
  if [[ -n "$ACTIVE" ]]; then
    case "$ACTIVE" in
      true|false) ;;
      *) die "--active must be true or false" ;;
    esac
  fi
  REGION_JSON='[]'
  REGION_SET=0
  if [[ "$CLEAR_REGIONS" -eq 1 ]]; then
    REGION_SET=1
    REGION_JSON='[]'
  elif [[ ${#REGION_IDS[@]} -gt 0 ]]; then
    REGION_SET=1
    for rid in "${REGION_IDS[@]+"${REGION_IDS[@]}"}"; do
      require_uuid "$rid"
    done
    REGION_JSON="$(printf '%s\n' "${REGION_IDS[@]+"${REGION_IDS[@]}"}" | jq -R . | jq -cs .)"
  fi
  PAYLOAD="$(jq -cn \
    --argjson id "$PRICE_LIST_ID" \
    --arg name "$NAME" \
    --argjson name_set "$NAME_SET" \
    --arg currency "$CURRENCY_CODE" \
    --argjson currency_set "$CURRENCY_SET" \
    --arg description "$DESCRIPTION" \
    --argjson description_set "$DESCRIPTION_SET" \
    --arg active "$ACTIVE" \
    --arg owner "$OWNER" \
    --argjson owner_set "$OWNER_SET" \
    --argjson region_ids "$REGION_JSON" \
    --argjson region_set "$REGION_SET" \
    '{price_list_id: $id}
     + (if $name_set == 1 then {name: $name} else {} end)
     + (if $currency_set == 1 then {currency_code: $currency} else {} end)
     + (if $description_set == 1 then {description: $description} else {} end)
     + (if $active == "true" then {is_active: true} elif $active == "false" then {is_active: false} else {} end)
     + (if $owner_set == 1 then {owner: $owner} else {} end)
     + (if $region_set == 1 then {region_ids: $region_ids} else {} end)')"
else
  usage >&2
  die "provide --id, or --payload-file / --payload-json"
fi

printf '%s' "$PAYLOAD" | jq -e 'type == "object" and (.price_list_id | type == "number")' >/dev/null \
  || die "payload must be a JSON object with numeric price_list_id"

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

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/reference/pricing/pricelists/update" \
  -H "Content-Type: application/json" \
  --data-binary @-
