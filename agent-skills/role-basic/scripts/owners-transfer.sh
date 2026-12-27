#!/usr/bin/env bash
# version: 0.29.19
# Transfer ownership of one entity the caller owns
# (POST /api/core/owners/transfer, OWN-SUC-002).
# File: owners-transfer.sh
#
# Changes in v0.29.19:
# - Initial script. Requires --confirm. Body is camelCase entityType,
#   entityId, and newOwnerId. price_list entityId is a decimal id.

set -euo pipefail

die() {
  echo "owners-transfer: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: owners-transfer.sh --entity-type <type> --entity-id <id> --new-owner-id <uuid> --confirm
       owners-transfer.sh --help

POST /api/core/owners/transfer
Content-Type: application/json
Body: {"entityType":"<type>","entityId":"<id>","newOwnerId":"<uuid>"}
Success: 200 OWN-SUC-002
data.entity_type, data.entity_id, and data.new_owner_id echo the transfer.

--confirm is required. Without it this script does not call the API.
The caller must be the current owner. System rows, product rows managed by
a product line, and bot rows cannot be self-transferred.

entity-type must be one of: organization, product, product_line,
reference_dictionary, catalog_section, price_list, service, work_item_form,
process, group, kb_tree, comm_channel, bot.
entity-id is a UUID, except price_list which uses a decimal id.
new-owner-id is a UUID. The new owner must satisfy that type's staff, bot,
system, and active rules.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${SCRIPT_DIR}/role-request.sh" "${SCRIPT_DIR}/_lib/role-request.sh"; do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim() {
  printf '%s' "$1" | xargs
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

is_entity_type() {
  case "$1" in
    organization|product|product_line|reference_dictionary|catalog_section|price_list|service|work_item_form|process|group|kb_tree|comm_channel|bot)
      return 0
      ;;
    *)
      return 1
      ;;
  esac
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi

ENTITY_TYPE=""
ENTITY_ID=""
NEW_OWNER_ID=""
CONFIRM=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --entity-type)
      shift
      [[ $# -gt 0 ]] || die "missing value after --entity-type"
      ENTITY_TYPE="$(trim "$1")"
      ;;
    --entity-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --entity-id"
      ENTITY_ID="$(trim "$1")"
      ;;
    --new-owner-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --new-owner-id"
      NEW_OWNER_ID="$(trim "$1")"
      ;;
    --confirm)
      [[ "$CONFIRM" -eq 0 ]] || die "--confirm was given twice"
      CONFIRM=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$ENTITY_TYPE" ]] || die "--entity-type is required"
[[ -n "$ENTITY_ID" ]] || die "--entity-id is required"
[[ -n "$NEW_OWNER_ID" ]] || die "--new-owner-id is required"
is_entity_type "$ENTITY_TYPE" || die "entity-type must be one of: organization, product, product_line, reference_dictionary, catalog_section, price_list, service, work_item_form, process, group, kb_tree, comm_channel, bot"
if [[ "$ENTITY_TYPE" == "price_list" ]]; then
  [[ "$ENTITY_ID" =~ ^[0-9]+$ ]] || die "price_list entity-id must be a decimal id"
else
  is_uuid "$ENTITY_ID" || die "entity-id must be a UUID"
fi
is_uuid "$NEW_OWNER_ID" || die "new-owner-id must be a UUID"
if [[ "$CONFIRM" -eq 0 ]]; then
  die "refusing to transfer without --confirm. Re-run with --confirm after checking the entity and the new owner"
fi

printf '%s\n' "owners-transfer: transferring ${ENTITY_TYPE} ${ENTITY_ID} to ${NEW_OWNER_ID}" >&2

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
BODY="$(jq -n --arg entityType "$ENTITY_TYPE" --arg entityId "$ENTITY_ID" --arg newOwnerId "$NEW_OWNER_ID" \
  '{entityType: $entityType, entityId: $entityId, newOwnerId: $newOwnerId}')"

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/core/owners/transfer \
  -H "Content-Type: application/json" \
  --data-stdin
