#!/usr/bin/env bash
# version: 0.29.14
# Create a catalog service order
# (POST /api/catalog/services/:serviceId/offerings/:offeringId/orders).
# File: catalog-order-create.sh
#
# Changes in v0.29.14:
# - Initial script. Body is {"answers":{...},"deferSubmit":bool}. requested_for is an answers key.
# - --defer-submit forces deferSubmit true (CAT-SUC-012). Immediate create is CAT-SUC-011.

set -euo pipefail

die() {
  printf '%s\n' "catalog-order-create: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: catalog-order-create.sh <service_id> <offering_uuid> <payload.json>
         [--defer-submit] [--requested-for <user_uuid>]
       catalog-order-create.sh <service_id> <offering_uuid> --payload-file <body.json>
         [--defer-submit] [--requested-for <user_uuid>]
       catalog-order-create.sh <service_id> <offering_uuid> --answers-file <answers.json>
         [--defer-submit] [--requested-for <user_uuid>]
       catalog-order-create.sh <service_id> <offering_uuid> -
         [--defer-submit] [--requested-for <user_uuid>]
       catalog-order-create.sh --help

POST /api/catalog/services/:serviceId/offerings/:offeringId/orders
Content-Type: application/json
Body: {"answers":{...},"deferSubmit":false}
Success: 200 CAT-SUC-011 when deferSubmit is false, CAT-SUC-012 when true.

service_id is svc- plus 5 hex characters, or the row UUID. offering_uuid is data.offerings[].id.
A payload file or "-" (stdin) is the request body when it has an answers object.
Otherwise that object is used as answers. --answers-file is always the answers object.
--defer-submit sets deferSubmit true. --requested-for sets answers.requested_for.
answers.title must be a non-empty string. Do not put attachments in answers.
EOF
}

resolve_auth() {
  SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in \
      "${SCRIPT_DIR}/role-request.sh" \
      "${SCRIPT_DIR}/_lib/role-request.sh" \
      "${SCRIPT_DIR}/../../role-basic/scripts/role-request.sh"
    do
      if [[ -f "$candidate" ]]; then
        AUTH_REQUEST_SCRIPT="$candidate"
        break
      fi
    done
  fi
  [[ -n "$AUTH_REQUEST_SCRIPT" && -f "$AUTH_REQUEST_SCRIPT" ]] || die "cannot locate role-request.sh (set REQUEST_SCRIPT or restore scripts/_lib/)"
}

trim() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

require_uuid() {
  local value
  value="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  is_uuid "$value" || die "not a UUID: $1"
  [[ "$value" == "00000000-0000-0000-0000-000000000000" ]] && die "not a UUID: $1"
  printf '%s' "$value"
}

require_service_ref() {
  local value
  value="$(printf '%s' "$(trim "$1")" | tr '[:upper:]' '[:lower:]')"
  if is_uuid "$value"; then
    [[ "$value" == "00000000-0000-0000-0000-000000000000" ]] && die "not a service id: $1"
    printf '%s' "$value"
    return 0
  fi
  if [[ "$value" =~ ^svc-[0-9a-f]{5}$ ]]; then
    printf '%s' "$value"
    return 0
  fi
  die "service id must be a UUID or svc- plus 5 hex characters: $1"
}

load_object() {
  local path="$1"
  local raw
  if [[ "$path" == "-" ]]; then
    raw="$(cat)" || return 1
  else
    [[ -f "$path" && -r "$path" ]] || return 1
    raw="$(cat "$path")" || return 1
  fi
  printf '%s' "$raw" | jq -ce 'select(type == "object")'
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

SERVICE_ID=""
OFFERING_ID=""
PAYLOAD_PATH=""
ANSWERS_PATH=""
DEFER="0"
REQUESTED_FOR=""
POSITIONAL=()

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help must be the only argument"
      ;;
    --defer-submit)
      [[ "$DEFER" == "0" ]] || die "--defer-submit was given twice"
      DEFER="1"
      ;;
    --requested-for)
      shift
      [[ $# -gt 0 ]] || die "missing value after --requested-for"
      [[ -z "$REQUESTED_FOR" ]] || die "--requested-for was given twice"
      REQUESTED_FOR="$(require_uuid "$(trim "$1")")"
      ;;
    --answers-file)
      shift
      [[ $# -gt 0 ]] || die "missing value after --answers-file"
      [[ -z "$ANSWERS_PATH" ]] || die "--answers-file was given twice"
      ANSWERS_PATH="$(trim "$1")"
      [[ -n "$ANSWERS_PATH" ]] || die "--answers-file is empty"
      ;;
    --payload-file)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload-file"
      [[ -z "$PAYLOAD_PATH" ]] || die "--payload-file was given twice"
      PAYLOAD_PATH="$(trim "$1")"
      [[ -n "$PAYLOAD_PATH" ]] || die "--payload-file is empty"
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      POSITIONAL+=("$(trim "$1")")
      ;;
  esac
  shift
done

[[ ${#POSITIONAL[@]} -ge 2 ]] || { usage >&2; exit 1; }
[[ ${#POSITIONAL[@]} -le 3 ]] || die "unexpected argument: ${POSITIONAL[3]}"
SERVICE_ID="$(require_service_ref "${POSITIONAL[0]}")"
OFFERING_ID="$(require_uuid "${POSITIONAL[1]}")"
if [[ ${#POSITIONAL[@]} -eq 3 ]]; then
  [[ -z "$PAYLOAD_PATH" && -z "$ANSWERS_PATH" ]] || die "a positional payload cannot be combined with --payload-file or --answers-file"
  PAYLOAD_PATH="${POSITIONAL[2]}"
  [[ -n "$PAYLOAD_PATH" ]] || die "payload path is empty"
fi
[[ -n "$PAYLOAD_PATH" || -n "$ANSWERS_PATH" ]] || die "pass a payload file, --payload-file, --answers-file, or -"
[[ -z "$PAYLOAD_PATH" || -z "$ANSWERS_PATH" ]] || die "--payload-file and --answers-file are mutually exclusive"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

FILE_DEFER=""
if [[ -n "$ANSWERS_PATH" ]]; then
  if [[ "$ANSWERS_PATH" != "-" && ! -f "$ANSWERS_PATH" ]]; then
    die "file not found: $ANSWERS_PATH"
  fi
  ANSWERS="$(load_object "$ANSWERS_PATH")" || die "answers must be a JSON object"
else
  if [[ "$PAYLOAD_PATH" != "-" && ! -f "$PAYLOAD_PATH" ]]; then
    die "file not found: $PAYLOAD_PATH"
  fi
  OBJ="$(load_object "$PAYLOAD_PATH")" || die "payload must be a JSON object"
  HAS_ANSWERS="$(printf '%s' "$OBJ" | jq -r 'has("answers")')"
  HAS_DEFER="$(printf '%s' "$OBJ" | jq -r 'has("deferSubmit")')"
  if [[ "$HAS_ANSWERS" == "true" ]]; then
    ANSWERS="$(printf '%s' "$OBJ" | jq -ce '.answers | select(type == "object")')" || die "payload answers must be a JSON object"
    FILE_DEFER="$(printf '%s' "$OBJ" | jq -r 'if has("deferSubmit") then (if (.deferSubmit | type) == "boolean" then (.deferSubmit | tostring) else "bad" end) else "" end')"
    [[ "$FILE_DEFER" != "bad" ]] || die "deferSubmit must be a boolean"
  elif [[ "$HAS_DEFER" == "true" ]]; then
    die "payload has deferSubmit and no answers object"
  else
    ANSWERS="$OBJ"
  fi
fi

if [[ -n "$REQUESTED_FOR" ]]; then
  ANSWERS="$(printf '%s' "$ANSWERS" | jq -ce --arg id "$REQUESTED_FOR" '.requested_for = $id')"
fi

printf '%s' "$ANSWERS" | jq -e '
  def uuid: test("^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$");
  (.title | type == "string")
  and ((.title | gsub("^\\s+|\\s+$"; "") | length) > 0)
  and (
    (.requested_for == null)
    or (
      (.requested_for | type == "string")
      and (.requested_for | uuid)
      and ((.requested_for | ascii_downcase) != "00000000-0000-0000-0000-000000000000")
    )
  )
' >/dev/null || die "answers.title must be a non-empty string, and requested_for must be a UUID when set"

DEFER_JSON="false"
if [[ "$FILE_DEFER" == "true" || "$DEFER" == "1" ]]; then
  DEFER_JSON="true"
fi

BODY="$(jq -nc --argjson answers "$ANSWERS" --argjson defer "$DEFER_JSON" '{answers: $answers, deferSubmit: $defer}')"

resolve_auth
ENC_SVC="$(printf '%s' "$SERVICE_ID" | jq -sRr @uri)"
ENC_OFF="$(printf '%s' "$OFFERING_ID" | jq -sRr @uri)"
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" POST \
  "/api/catalog/services/${ENC_SVC}/offerings/${ENC_OFF}/orders" \
  -H "Content-Type: application/json" \
  --data-stdin
