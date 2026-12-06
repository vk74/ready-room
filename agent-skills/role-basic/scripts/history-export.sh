#!/usr/bin/env bash
# version: 0.28.18
# Download a Work audit-history file (CSV or JSON) through role-request.sh -o.
# File: history-export.sh
#
# Changes in v0.28.18:
# - Initial script. GET /api/work/history/export writes the raw attachment.
#   Knowledge Base types are rejected. A non-2xx body is printed and removed.

set -euo pipefail

die() {
  echo "history-export: $*" >&2
  exit 1
}

usage() {
  cat >&2 <<'EOF'
Usage: history-export.sh --entity-type <service_request|manual_task|approval|acceptance>
       --entity-id <uuid> --output <file>
       [--format csv|json] [--include-children] [--category <cat>] [--actor-id <uuid>]

GET /api/work/history/export. The body is raw text/csv or application/json
(not the {success,code,data} envelope), at most 5000 events.
--format defaults to csv. --include-children is valid only for service_request.
Knowledge Base entity types are not supported.
On success, stdout is {"path","format","bytes"}. The audit bytes are in --output.
EOF
  exit 1
}

trim() {
  printf '%s' "$1" | xargs
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

lower() {
  printf '%s' "$1" | tr '[:upper:]' '[:lower:]'
}

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

is_work_type() {
  case "$1" in
    service_request|manual_task|approval|acceptance) return 0 ;;
    *) return 1 ;;
  esac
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

ENTITY_TYPE=""
ENTITY_ID=""
OUTPUT=""
FORMAT="csv"
INCLUDE_CHILDREN=0
CATEGORY=""
ACTOR_ID=""

[[ $# -gt 0 ]] || usage

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      ;;
    --entity-type)
      shift
      [[ $# -gt 0 ]] || die "missing value after --entity-type"
      ENTITY_TYPE="$(lower "$(trim "$1")")"
      ;;
    --entity-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --entity-id"
      ENTITY_ID="$(trim "$1")"
      ;;
    --output)
      shift
      [[ $# -gt 0 ]] || die "missing value after --output"
      OUTPUT="$(trim_text "$1")"
      ;;
    --format)
      shift
      [[ $# -gt 0 ]] || die "missing value after --format"
      FORMAT="$(lower "$(trim "$1")")"
      ;;
    --include-children)
      INCLUDE_CHILDREN=1
      ;;
    --category)
      shift
      [[ $# -gt 0 ]] || die "missing value after --category"
      CATEGORY="$(lower "$(trim "$1")")"
      ;;
    --actor-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --actor-id"
      ACTOR_ID="$(trim "$1")"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$ENTITY_TYPE" ]] || die "--entity-type is required"
case "$ENTITY_TYPE" in
  kb_*)
    die "KB history does not have an export endpoint on the server; export is supported for Work entity types only"
    ;;
esac
is_work_type "$ENTITY_TYPE" || die "entity type must be service_request, manual_task, approval, or acceptance"
if [[ "$INCLUDE_CHILDREN" -eq 1 && "$ENTITY_TYPE" != "service_request" ]]; then
  die "--include-children is only valid for entity type service_request"
fi
case "$CATEGORY" in
  ""|all|lifecycle|assignment|decision|attributes|attachments|children) ;;
  *) die "category must be all, lifecycle, assignment, decision, attributes, attachments, or children" ;;
esac
case "$FORMAT" in
  csv|json) ;;
  *) die "format must be csv or json" ;;
esac
if [[ -n "$ACTOR_ID" ]]; then
  is_uuid "$ACTOR_ID" || die "not a UUID: $ACTOR_ID"
fi
[[ -n "$ENTITY_ID" ]] || die "--entity-id is required"
is_uuid "$ENTITY_ID" || die "not a UUID: $ENTITY_ID"
[[ -n "$OUTPUT" ]] || die "--output is required"
[[ "$OUTPUT" != */ ]] || die "output must be a file path, not a directory"
[[ ! -d "$OUTPUT" ]] || die "output is a directory: $OUTPUT"
DEST_DIR="$(dirname "$OUTPUT")"
[[ -d "$DEST_DIR" ]] || die "output directory not found: $DEST_DIR"

command -v jq >/dev/null 2>&1 || die "required command not found: jq"
resolve_auth

QUERY="$(jq -nr \
  --arg entity_type "$ENTITY_TYPE" \
  --arg entity_id "$ENTITY_ID" \
  --arg format "$FORMAT" \
  --arg include_children "$INCLUDE_CHILDREN" \
  --arg category "$CATEGORY" \
  --arg actor_id "$ACTOR_ID" \
  '
  [
    "entity_type=\($entity_type|@uri)",
    "entity_id=\($entity_id|@uri)",
    "format=\($format|@uri)",
    (if $include_children == "1" then "include_children=true" else empty end),
    (if $category != "" then "category=\($category|@uri)" else empty end),
    (if $actor_id != "" then "actor_id=\($actor_id|@uri)" else empty end)
  ] | join("&")
  ')"
REQUEST_PATH="/api/work/history/export?${QUERY}"

TMPFILE="$(mktemp "${DEST_DIR}/history-export.XXXXXX")"
cleanup() {
  if [[ -n "${TMPFILE:-}" && -f "$TMPFILE" ]]; then
    rm -f "$TMPFILE"
  fi
}
trap cleanup EXIT

set +e
bash "$AUTH_REQUEST_SCRIPT" GET "$REQUEST_PATH" -o "$TMPFILE" >/dev/null
REQ_RC=$?
set -e

if [[ "$REQ_RC" -ne 0 ]]; then
  if [[ -f "$TMPFILE" && -s "$TMPFILE" ]]; then
    if jq -e 'type == "object"' "$TMPFILE" >/dev/null 2>&1; then
      cat "$TMPFILE"
      printf '\n'
    fi
  fi
  exit "$REQ_RC"
fi

[[ -f "$TMPFILE" ]] || die "export request failed (no response body written)"

if [[ "$FORMAT" == "json" ]]; then
  jq -e 'type == "object" and has("events")' "$TMPFILE" >/dev/null \
    || die "export file is not a JSON object with an events field"
else
  [[ -s "$TMPFILE" ]] || die "export file is empty"
fi

mv -f "$TMPFILE" "$OUTPUT"
TMPFILE=""
BYTES="$(wc -c < "$OUTPUT" | tr -d '[:space:]')"
[[ "$BYTES" =~ ^[0-9]+$ ]] || die "cannot determine exported file size"
jq -nc --arg path "$OUTPUT" --arg format "$FORMAT" --argjson bytes "$BYTES" '{path:$path,format:$format,bytes:$bytes}'
