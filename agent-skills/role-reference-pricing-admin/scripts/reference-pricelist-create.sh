#!/usr/bin/env bash
# version: 0.29.18
# Create a price list (POST /api/reference/pricing/pricelists/create).
# File: reference-pricelist-create.sh
#
# Changes in v0.29.18:
# - Initial script: snake_case create body from flags or a JSON payload.

set -euo pipefail

die() {
  echo "reference-pricelist-create: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-pricelist-create.sh --name NAME --currency-code CODE [--description TEXT] [--active true|false] [--owner USERNAME] [--region-id UUID]...
       reference-pricelist-create.sh --payload-file <path>
       reference-pricelist-create.sh --payload-json <json>

POST /api/reference/pricing/pricelists/create
Body (snake_case): name, currency_code, description, is_active, owner, region_ids
Success: 200 ADM_PRC-SUC-002
EOF
}

NAME=""
CURRENCY_CODE=""
DESCRIPTION=""
DESCRIPTION_SET=0
ACTIVE=""
OWNER=""
OWNER_SET=0
REGION_IDS=()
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
    --name)
      shift
      [[ $# -gt 0 ]] || die "missing value after --name"
      NAME="$(printf '%s' "$1" | xargs)"
      FLAG_MODE=1
      ;;
    --currency-code)
      shift
      [[ $# -gt 0 ]] || die "missing value after --currency-code"
      CURRENCY_CODE="$(printf '%s' "$1" | xargs)"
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
  [[ -n "$NAME" ]] || die "--name is required"
  [[ -n "$CURRENCY_CODE" ]] || die "--currency-code is required"
  if [[ -n "$ACTIVE" ]]; then
    case "$ACTIVE" in
      true|false) ;;
      *) die "--active must be true or false" ;;
    esac
  fi
  REGION_JSON='[]'
  if [[ ${#REGION_IDS[@]} -gt 0 ]]; then
    for rid in "${REGION_IDS[@]+"${REGION_IDS[@]}"}"; do
      require_uuid "$rid"
    done
    REGION_JSON="$(printf '%s\n' "${REGION_IDS[@]+"${REGION_IDS[@]}"}" | jq -R . | jq -cs .)"
  fi
  PAYLOAD="$(jq -cn \
    --arg name "$NAME" \
    --arg currency "$CURRENCY_CODE" \
    --arg description "$DESCRIPTION" \
    --argjson description_set "$DESCRIPTION_SET" \
    --arg active "$ACTIVE" \
    --arg owner "$OWNER" \
    --argjson owner_set "$OWNER_SET" \
    --argjson region_ids "$REGION_JSON" \
    --argjson region_set "$([[ ${#REGION_IDS[@]} -gt 0 ]] && echo 1 || echo 0)" \
    '{name: $name, currency_code: $currency}
     + (if $description_set == 1 then {description: $description} else {} end)
     + (if $active == "true" then {is_active: true} elif $active == "false" then {is_active: false} else {} end)
     + (if $owner_set == 1 then {owner: $owner} else {} end)
     + (if $region_set == 1 then {region_ids: $region_ids} else {} end)')"
else
  usage >&2
  die "provide --name and --currency-code, or --payload-file / --payload-json"
fi

printf '%s' "$PAYLOAD" | jq -e 'type == "object"' >/dev/null \
  || die "payload must be a JSON object"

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

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/reference/pricing/pricelists/create" \
  -H "Content-Type: application/json" \
  --data-binary @-
