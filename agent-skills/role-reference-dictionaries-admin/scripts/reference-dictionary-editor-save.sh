#!/usr/bin/env bash
# version: 0.29.18
# Save a dictionary editor payload. Static items are a full-set replace.
# File: reference-dictionary-editor-save.sh
#
# Changes in v0.29.18:
# - Initial script: PUT /api/reference/dictionaries/:id/editor (REF_DCT-SUC-002).
# - Requires --replace-items for a static dictionary. Points additive edits at
#   reference-dictionary-items-upsert.sh.

set -euo pipefail

die() {
  printf '%s\n' "reference-dictionary-editor-save: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionary-editor-save.sh --id <uuid> --replace-items
         (--payload-file <path> | --payload-json <json> | stdin)
       reference-dictionary-editor-save.sh --id <uuid> --entity-config-only
         (--payload-file <path> | --payload-json <json> | stdin)

PUT /api/reference/dictionaries/:id/editor
Success: 200 REF_DCT-SUC-002
Permission: reference:dictionaries:update (:all or :own).

This script GETs the editor first. Request body is camelCase:
  code, structureType, selectionMode, sortMode, isActive, translations,
  items, sourceConfig

Static dictionary: items is an authoritative full-set replace. Omitting an
existing itemId deletes that item. Omitting items deletes every item.
--replace-items is required. Prefer reference-dictionary-items-upsert.sh
for additive or incremental item edits.

Entity dictionary: a non-empty items array is 400 REF_DCT-ERR-003.
Use --entity-config-only. The save updates sourceConfig and dictionary
metadata. Structure, selection, and sort stay on the source descriptor.

Own-scope and system dictionaries cannot change code.
EOF
}

resolve_auth() {
  local script_dir candidate
  script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
  AUTH_REQUEST_SCRIPT="${REQUEST_SCRIPT:-}"
  if [[ -z "$AUTH_REQUEST_SCRIPT" ]]; then
    for candidate in "${script_dir}/_lib/role-request.sh" "${script_dir}/../../role-basic/scripts/role-request.sh"; do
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

DICTIONARY_ID=""
PAYLOAD_FILE=""
PAYLOAD_JSON=""
PAYLOAD_JSON_SET=0
REPLACE_ITEMS=0
ENTITY_CONFIG_ONLY=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --id)
      shift
      [[ $# -gt 0 ]] || die "missing value after --id"
      DICTIONARY_ID="$(trim_text "$1")"
      ;;
    --payload-file)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload-file"
      PAYLOAD_FILE="$1"
      ;;
    --payload-json)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload-json"
      PAYLOAD_JSON="$1"
      PAYLOAD_JSON_SET=1
      ;;
    --replace-items)
      REPLACE_ITEMS=1
      ;;
    --entity-config-only)
      ENTITY_CONFIG_ONLY=1
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$DICTIONARY_ID" ]] || die "--id is required"
is_uuid "$DICTIONARY_ID" || die "dictionary id must be a UUID"
if [[ "$REPLACE_ITEMS" -eq 1 && "$ENTITY_CONFIG_ONLY" -eq 1 ]]; then
  die "use --replace-items or --entity-config-only, not both"
fi

PAYLOAD_SOURCES=0
[[ -n "$PAYLOAD_FILE" ]] && PAYLOAD_SOURCES=$((PAYLOAD_SOURCES + 1))
[[ "$PAYLOAD_JSON_SET" -eq 1 ]] && PAYLOAD_SOURCES=$((PAYLOAD_SOURCES + 1))
[[ "$PAYLOAD_SOURCES" -le 1 ]] || die "use only one of --payload-file or --payload-json"

REQUEST_BODY=""
if [[ -n "$PAYLOAD_FILE" ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"
  REQUEST_BODY="$(cat "$PAYLOAD_FILE")"
elif [[ "$PAYLOAD_JSON_SET" -eq 1 ]]; then
  REQUEST_BODY="$PAYLOAD_JSON"
else
  if [[ -t 0 ]]; then
    usage >&2
    die "provide --payload-file, --payload-json, or stdin JSON"
  fi
  REQUEST_BODY="$(cat)"
fi

printf '%s' "$REQUEST_BODY" | jq -e 'type == "object"' >/dev/null || die "payload must be a JSON object"
if printf '%s' "$REQUEST_BODY" | jq -e 'has("structure_type") or has("sort_mode") or has("is_active") or has("source_config")' >/dev/null; then
  die "editor save keys are camelCase: structureType, selectionMode, sortMode, isActive, sourceConfig"
fi

resolve_auth

EDITOR_BODY="$(bash "$AUTH_REQUEST_SCRIPT" GET "/api/reference/dictionaries/${DICTIONARY_ID}/editor")" \
  || { printf '%s\n' "$EDITOR_BODY"; die "failed to load editor for ${DICTIONARY_ID}"; }
printf '%s' "$EDITOR_BODY" | jq -e '.success == true and (.data.dictionary | type) == "object"' >/dev/null \
  || { printf '%s\n' "$EDITOR_BODY"; die "unexpected editor response for ${DICTIONARY_ID}"; }

SOURCE_TYPE="$(printf '%s' "$EDITOR_BODY" | jq -r '.data.dictionary.source_type // empty')"
HAS_ITEMS=0
if printf '%s' "$REQUEST_BODY" | jq -e 'has("items")' >/dev/null; then
  HAS_ITEMS=1
fi

if [[ "$SOURCE_TYPE" == "entity" ]]; then
  if [[ "$REPLACE_ITEMS" -eq 1 ]]; then
    die "entity dictionaries do not store items; use --entity-config-only"
  fi
  if [[ "$HAS_ITEMS" -eq 1 ]]; then
    ITEM_COUNT="$(printf '%s' "$REQUEST_BODY" | jq '.items | if type == "array" then length else -1 end')"
    if [[ "$ITEM_COUNT" != "0" ]]; then
      die "entity dictionaries reject a non-empty items array; omit items and use --entity-config-only"
    fi
  fi
  if [[ "$ENTITY_CONFIG_ONLY" -eq 0 ]]; then
    die "entity dictionary save requires --entity-config-only"
  fi
  REQUEST_BODY="$(printf '%s' "$REQUEST_BODY" | jq -c 'del(.items)')"
elif [[ "$SOURCE_TYPE" == "static" ]]; then
  if [[ "$ENTITY_CONFIG_ONLY" -eq 1 ]]; then
    die "--entity-config-only applies to an entity dictionary"
  fi
  if [[ "$REPLACE_ITEMS" -eq 0 ]]; then
    die "static editor save replaces the full item set and deletes omitted item IDs. Pass --replace-items with the complete items array, or use reference-dictionary-items-upsert.sh for additive edits"
  fi
  if [[ "$HAS_ITEMS" -eq 0 ]]; then
    die "static --replace-items requires an items array. Omitting items deletes every stored item. Use reference-dictionary-items-upsert.sh to add or change items without dropping the rest"
  fi
  printf '%s' "$REQUEST_BODY" | jq -e '.items | type == "array"' >/dev/null || die "items must be an array"
  printf '%s\n' "reference-dictionary-editor-save: warning: static items is a full-set replace. Existing item IDs omitted from items are deleted. For additive edits use reference-dictionary-items-upsert.sh" >&2
else
  die "unexpected source_type: ${SOURCE_TYPE}"
fi

printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/reference/dictionaries/${DICTIONARY_ID}/editor" \
  -H "Content-Type: application/json" \
  --data-stdin
