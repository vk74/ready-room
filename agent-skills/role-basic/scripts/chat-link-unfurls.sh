#!/usr/bin/env bash
# version: 0.29.12
# Resolve ACL-aware internal link cards.
# File: chat-link-unfurls.sh
#
# Changes in v0.29.12:
# - Initial script: POST /api/communications/link-unfurls from a payload file or --ref flags.
# - Active-user route. Success is COM-SUC-015. At most 20 refs.

set -euo pipefail

die() {
  echo "chat-link-unfurls: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chat-link-unfurls.sh <payload.json>
       chat-link-unfurls.sh --ref <token> [--ref <token>]... [--language <lang>]
       chat-link-unfurls.sh --help

POST /api/communications/link-unfurls
Success: 200 COM-SUC-015
Body: {"refs":["..."],"language":"english"}
language is optional. english and russian are kept. Any other value is treated as english.

Active-user gate. The call works when the communications module is disabled.
refs holds at most 20 strings. A ref is a short code (sr-, ma-, ap-, ac-, kba-, svc-)
or an internal path (and an http(s) URL reduced to that path):
  /kb/<tree_uuid>/article/<article_uuid>
  /catalog/<section_uuid>/product/<product_uuid>
  /catalog/<section_uuid>/line/<line_uuid>
  /communications/work/service_request/<uuid>/requester
  /communications/work/service_request/<uuid>/internal
Query, fragment, and a trailing slash are ignored. Each ref is at most 512 bytes.

data.cards[] follows the first occurrence of each parsed ref. Unparseable refs
are omitted. Duplicates collapse to one card.
An ok card may include entity_id, code, title, subtitle, state, and route_meta.
An unavailable card has only ref, module, entity_type, and status "unavailable".
That shape is the same for a missing target and a target the caller cannot read.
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

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

ref_byte_len() {
  printf '%s' "$1" | wc -c | tr -d '[:space:]'
}

validate_payload_file() {
  local ref bytes
  jq -e 'type == "object" and (.refs | type == "array") and ((.refs | length) <= 20) and all(.refs[]; type == "string") and ((has("language") | not) or (.language | type == "string"))' "$1" >/dev/null \
    || die "payload must be a JSON object with refs (at most 20 strings) and an optional language string"
  while IFS= read -r -d '' ref; do
    bytes="$(ref_byte_len "$ref")"
    [[ "$bytes" -le 512 ]] || die "each ref must be at most 512 bytes"
  done < <(jq -j '.refs[] | . + "\u0000"' "$1")
}

post_body() {
  resolve_auth
  bash "$AUTH_REQUEST_SCRIPT" POST "/api/communications/link-unfurls" \
    -H "Content-Type: application/json" \
    --data-stdin
}

if [[ $# -eq 0 ]]; then
  usage >&2
  exit 1
fi
case "$1" in
  --help|-h)
    if [[ $# -ne 1 ]]; then
      die "--help does not take other arguments"
    fi
    usage
    exit 0
    ;;
esac

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ "$1" != --* ]]; then
  [[ $# -eq 1 ]] || die "expected one payload file (see --help)"
  PAYLOAD_FILE="$1"
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: $PAYLOAD_FILE"
  validate_payload_file "$PAYLOAD_FILE"
  post_body < "$PAYLOAD_FILE"
  exit 0
fi

REFS=()
LANGUAGE=""
LANGUAGE_SET=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --ref)
      shift
      [[ $# -gt 0 ]] || die "missing value after --ref"
      ref="$(trim_text "$1")"
      [[ -n "$ref" ]] || die "ref is empty"
      ref_len="$(ref_byte_len "$ref")"
      [[ "$ref_len" -le 512 ]] || die "ref must be at most 512 bytes"
      REFS+=("$ref")
      ;;
    --language)
      [[ "$LANGUAGE_SET" -eq 0 ]] || die "--language was given twice"
      shift
      [[ $# -gt 0 ]] || die "missing value after --language"
      LANGUAGE="$(trim_text "$1")"
      [[ -n "$LANGUAGE" ]] || die "language is empty"
      LANGUAGE_SET=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

if [[ ${#REFS[@]} -eq 0 ]]; then
  die "at least one --ref is required (see --help)"
fi
if [[ ${#REFS[@]} -gt 20 ]]; then
  die "at most 20 refs"
fi

BODY='{"refs":[]}'
for ref in ${REFS[@]+"${REFS[@]}"}; do
  BODY="$(printf '%s' "$BODY" | jq -c --arg ref "$ref" '.refs += [$ref]')"
done
if [[ "$LANGUAGE_SET" -eq 1 ]]; then
  BODY="$(printf '%s' "$BODY" | jq -c --arg language "$LANGUAGE" '. + {language: $language}')"
fi
printf '%s' "$BODY" | post_body
