#!/usr/bin/env bash
# version: 0.29.18
# Batch create, update, and delete currencies (POST /api/reference/currencies/update).
# File: reference-currencies-update.sh
#
# Changes in v0.29.18:
# - Initial script: batch delta created/updated/deleted. Requires --confirm when deleted is non-empty.

set -euo pipefail

die() {
  echo "reference-currencies-update: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-currencies-update.sh --payload-file <path> [--confirm]
       reference-currencies-update.sh --payload-json <json> [--confirm]
       reference-currencies-update.sh [--confirm]   # JSON body on stdin
       reference-currencies-update.sh [--create-json <json>] [--update-json <json>] [--delete-code CODE]... [--confirm]

POST /api/reference/currencies/update
Body (snake_case): {"created":[...],"updated":[...],"deleted":["USD"]}
Success: 200 REF_CUR-SUC-002

--confirm is required whenever deleted is a non-empty array.
--create-json is one currency object or an array of them.
--update-json is one update object or an array of them.
--delete-code may be repeated.
EOF
}

PAYLOAD_FILE=""
PAYLOAD_JSON=""
CREATE_JSON=""
UPDATE_JSON=""
DELETE_CODES=()
CONFIRM=0
SEEN_PAYLOAD_FILE=0
SEEN_PAYLOAD_JSON=0
SEEN_CREATE=0
SEEN_UPDATE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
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
    --create-json)
      shift
      [[ $# -gt 0 ]] || die "missing value after --create-json"
      CREATE_JSON="$1"
      SEEN_CREATE=1
      ;;
    --update-json)
      shift
      [[ $# -gt 0 ]] || die "missing value after --update-json"
      UPDATE_JSON="$1"
      SEEN_UPDATE=1
      ;;
    --delete-code)
      shift
      [[ $# -gt 0 ]] || die "missing value after --delete-code"
      DELETE_CODES+=("$(printf '%s' "$1" | xargs)")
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

FLAG_MODE=0
[[ "$SEEN_CREATE" -eq 1 || "$SEEN_UPDATE" -eq 1 || ${#DELETE_CODES[@]} -gt 0 ]] && FLAG_MODE=1
PAYLOAD_MODE=0
[[ "$SEEN_PAYLOAD_FILE" -eq 1 || "$SEEN_PAYLOAD_JSON" -eq 1 ]] && PAYLOAD_MODE=1
[[ "$FLAG_MODE" -eq 1 && "$PAYLOAD_MODE" -eq 1 ]] && die "convenience flags cannot be combined with --payload-file or --payload-json"
[[ "$SEEN_PAYLOAD_FILE" -eq 1 && "$SEEN_PAYLOAD_JSON" -eq 1 ]] && die "pass only one of --payload-file or --payload-json"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

as_array() {
  local raw="$1"
  local label="$2"
  printf '%s' "$raw" | jq -e 'type == "object" or type == "array"' >/dev/null \
    || die "${label} must be a JSON object or array"
  printf '%s' "$raw" | jq -c 'if type == "array" then . else [.] end'
}

PAYLOAD=""
if [[ "$SEEN_PAYLOAD_FILE" -eq 1 ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"
  PAYLOAD="$(cat "$PAYLOAD_FILE")"
elif [[ "$SEEN_PAYLOAD_JSON" -eq 1 ]]; then
  PAYLOAD="$PAYLOAD_JSON"
elif [[ "$FLAG_MODE" -eq 1 ]]; then
  CREATED_JSON='[]'
  UPDATED_JSON='[]'
  DELETED_JSON='[]'
  if [[ "$SEEN_CREATE" -eq 1 ]]; then
    CREATED_JSON="$(as_array "$CREATE_JSON" "--create-json")"
  fi
  if [[ "$SEEN_UPDATE" -eq 1 ]]; then
    UPDATED_JSON="$(as_array "$UPDATE_JSON" "--update-json")"
  fi
  if [[ ${#DELETE_CODES[@]} -gt 0 ]]; then
    DELETED_JSON="$(printf '%s\n' "${DELETE_CODES[@]+"${DELETE_CODES[@]}"}" | jq -R . | jq -cs 'map(select(. != ""))')"
  fi
  PAYLOAD="$(jq -cn --argjson created "$CREATED_JSON" --argjson updated "$UPDATED_JSON" --argjson deleted "$DELETED_JSON" \
    '{created: $created, updated: $updated, deleted: $deleted}')"
elif [[ ! -t 0 ]]; then
  PAYLOAD="$(cat)"
else
  usage >&2
  die "provide --payload-file, --payload-json, convenience flags, or stdin"
fi

printf '%s' "$PAYLOAD" | jq -e 'type == "object"' >/dev/null \
  || die "payload must be a JSON object"

DELETED_LEN="$(printf '%s' "$PAYLOAD" | jq '(.deleted // []) | if type == "array" then length else -1 end')"
[[ "$DELETED_LEN" -ge 0 ]] || die "payload.deleted must be a JSON array when present"
if [[ "$DELETED_LEN" -gt 0 && "$CONFIRM" -ne 1 ]]; then
  die "refusing to delete currencies without --confirm. Re-run with --confirm after checking that no price list uses those codes"
fi

CREATED_LEN="$(printf '%s' "$PAYLOAD" | jq '(.created // []) | if type == "array" then length else -1 end')"
UPDATED_LEN="$(printf '%s' "$PAYLOAD" | jq '(.updated // []) | if type == "array" then length else -1 end')"
[[ "$CREATED_LEN" -ge 0 ]] || die "payload.created must be a JSON array when present"
[[ "$UPDATED_LEN" -ge 0 ]] || die "payload.updated must be a JSON array when present"
[[ $((CREATED_LEN + UPDATED_LEN + DELETED_LEN)) -gt 0 ]] || die "payload must include at least one created, updated, or deleted entry"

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

if [[ "$DELETED_LEN" -gt 0 ]]; then
  echo "reference-currencies-update: warning: deleting ${DELETED_LEN} currency code(s)" >&2
fi

printf '%s' "$PAYLOAD" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/reference/currencies/update" \
  -H "Content-Type: application/json" \
  --data-binary @-
