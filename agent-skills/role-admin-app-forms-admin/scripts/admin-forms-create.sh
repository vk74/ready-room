#!/usr/bin/env bash
# version: 0.29.19
# Create a work item form and its first draft from the kind skeleton.
# File: admin-forms-create.sh
#
# Changes in v0.29.19:
# - Accept workItemKind product and omit regionId for product.
#
# Changes in v0.28.18:
# - Accept workItemKind bot and omit regionId for user and bot.
#
# Changes in v0.28.13:
# - Accept workItemKind user and omit regionId for that kind.
# - Resolve role-request.sh through role-basic instead of role-auth.
#
# Changes in v0.28.3:
# - Initial script: POST /api/admin/app/forms/create with a JSON body.
# - Sends Content-Type: application/json.

set -euo pipefail

die() {
  echo "admin-forms-create: $*" >&2
  exit 1
}

usage() {
  echo "Usage: admin-forms-create.sh <payload.json>" >&2
  echo 'Payload: { "workItemKind": "service_request"|"organization"|"user"|"bot"|"product", "name": "..." }' >&2
  echo "regionId is a regions-dictionary item UUID and is for workItemKind organization. This script drops regionId when the kind is user, bot, or product." >&2
  exit 1
}

[[ $# -eq 1 ]] || usage
PAYLOAD_FILE="$1"
[[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"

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

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
jq -e 'type == "object" and (.workItemKind | type) == "string"' "$PAYLOAD_FILE" >/dev/null || die "payload must be a JSON object with workItemKind"
KIND="$(jq -r '.workItemKind' "$PAYLOAD_FILE")"
BODY_FILE="$PAYLOAD_FILE"
cleanup() {
  if [[ -n "${TMP_BODY:-}" && -f "$TMP_BODY" ]]; then
    rm -f "$TMP_BODY"
  fi
}
if [[ "$KIND" == "user" || "$KIND" == "bot" || "$KIND" == "product" ]]; then
  if jq -e 'has("regionId") and .regionId != null' "$PAYLOAD_FILE" >/dev/null; then
    echo "admin-forms-create: warning: workItemKind ${KIND} does not take regionId; omitting it" >&2
  fi
  TMP_BODY="$(mktemp)"
  trap cleanup EXIT
  jq 'del(.regionId)' "$PAYLOAD_FILE" > "$TMP_BODY" || die "could not omit regionId"
  BODY_FILE="$TMP_BODY"
fi

bash "$AUTH_REQUEST_SCRIPT" POST /api/admin/app/forms/create \
  -H "Content-Type: application/json" \
  --data-binary "@${BODY_FILE}"
