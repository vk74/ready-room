#!/usr/bin/env bash
# version: 0.29.18
# Preserve existing static dictionary items and upsert one or more items.
# File: reference-dictionary-items-upsert.sh
#
# Changes in v0.29.18:
# - Initial helper: GET editor, merge items by id then code, PUT the full set.
# - Maps snake_case editor fields to camelCase save fields.
# - jq reduce result is parenthesized before binding. Incoming items may omit code when matching by id.
# - Helper defs return null instead of empty so normalize_incoming cannot drop the item object.

set -euo pipefail

die() {
  printf '%s\n' "reference-dictionary-items-upsert: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionary-items-upsert.sh --id <uuid> --item-json <json>
       reference-dictionary-items-upsert.sh --id <uuid> --items-file <path>

Safe preserve-and-upsert for a static dictionary.
GET /api/reference/dictionaries/:id/editor then
PUT /api/reference/dictionaries/:id/editor with every existing item kept.

Match an incoming item by itemId / item_id when present, otherwise by code.
An existing match is updated in place. A new code is appended.

Incoming item keys may be camelCase (itemId, parentItemId, sortOrder, isActive)
or the editor snake_case (item_id, parent_item_id, sort_order, is_active).
The PUT body is camelCase.

An entity dictionary is refused. Use editor-save --entity-config-only.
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
ITEM_JSON=""
ITEM_JSON_SET=0
ITEMS_FILE=""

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
    --item-json)
      shift
      [[ $# -gt 0 ]] || die "missing value after --item-json"
      ITEM_JSON="$1"
      ITEM_JSON_SET=1
      ;;
    --items-file)
      shift
      [[ $# -gt 0 ]] || die "missing value after --items-file"
      ITEMS_FILE="$1"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$DICTIONARY_ID" ]] || die "--id is required"
is_uuid "$DICTIONARY_ID" || die "dictionary id must be a UUID"
if [[ "$ITEM_JSON_SET" -eq 1 && -n "$ITEMS_FILE" ]]; then
  die "use --item-json or --items-file, not both"
fi
if [[ "$ITEM_JSON_SET" -eq 0 && -z "$ITEMS_FILE" ]]; then
  die "provide --item-json or --items-file"
fi

INCOMING_JSON=""
if [[ "$ITEM_JSON_SET" -eq 1 ]]; then
  printf '%s' "$ITEM_JSON" | jq -e 'type == "object" or type == "array"' >/dev/null || die "--item-json must be an object or an array of objects"
  INCOMING_JSON="$(printf '%s' "$ITEM_JSON" | jq -c 'if type == "array" then . else [.] end')"
else
  [[ -f "$ITEMS_FILE" ]] || die "items file not found: ${ITEMS_FILE}"
  jq -e 'type == "object" or type == "array"' "$ITEMS_FILE" >/dev/null || die "--items-file must contain an object or an array"
  INCOMING_JSON="$(jq -c 'if type == "array" then . else [.] end' "$ITEMS_FILE")"
fi
printf '%s' "$INCOMING_JSON" | jq -e 'length >= 1 and all(type == "object")' >/dev/null || die "incoming items must be one or more JSON objects"

resolve_auth

EDITOR_BODY="$(bash "$AUTH_REQUEST_SCRIPT" GET "/api/reference/dictionaries/${DICTIONARY_ID}/editor")" \
  || { printf '%s\n' "$EDITOR_BODY"; die "failed to load editor for ${DICTIONARY_ID}"; }
printf '%s' "$EDITOR_BODY" | jq -e '.success == true and (.data.dictionary | type) == "object"' >/dev/null \
  || { printf '%s\n' "$EDITOR_BODY"; die "unexpected editor response for ${DICTIONARY_ID}"; }

SOURCE_TYPE="$(printf '%s' "$EDITOR_BODY" | jq -r '.data.dictionary.source_type // empty')"
if [[ "$SOURCE_TYPE" == "entity" ]]; then
  die "dictionary ${DICTIONARY_ID} is source_type entity; items are not stored. Use reference-dictionary-editor-save.sh --entity-config-only"
fi
[[ "$SOURCE_TYPE" == "static" ]] || die "unexpected source_type: ${SOURCE_TYPE}"

PUT_BODY="$(printf '%s' "$EDITOR_BODY" | jq -c --argjson incoming "$INCOMING_JSON" '
  def item_id:
    (.itemId // .item_id // null) | if . == "" then null else . end;
  def parent_id:
    if has("parentItemId") then .parentItemId
    elif has("parent_item_id") then .parent_item_id
    else null end;
  def sort_order:
    if has("sortOrder") then .sortOrder
    elif has("sort_order") then .sort_order
    else null end;
  def is_active:
    if has("isActive") then .isActive
    elif has("is_active") then .is_active
    else null end;
  def to_put_item:
    {
      code: .code,
      translations: .translations,
      sortOrder: (.sort_order // 0),
      isActive: (.is_active // false)
    }
    + (if .item_id then {itemId: .item_id} else {} end)
    + (if .parent_item_id then {parentItemId: .parent_item_id} else {} end);
  def normalize_incoming:
    . as $in
    | {}
    + (if $in.code then {code: $in.code} else {} end)
    + (if $in.translations then {translations: $in.translations} else {} end)
    + (if ($in | item_id) != null then {itemId: ($in | item_id)} else {} end)
    + (if ($in | parent_id) != null and ($in | parent_id) != "" then {parentItemId: ($in | parent_id)}
       elif ($in | parent_id) == null and (($in | has("parentItemId")) or ($in | has("parent_item_id"))) then {parentItemId: null}
       else {} end)
    + (if ($in | sort_order) != null then {sortOrder: ($in | sort_order)} else {} end)
    + (if ($in | is_active) != null then {isActive: ($in | is_active)} else {} end)
    + (if $in.clientKey then {clientKey: $in.clientKey} elif $in.client_key then {clientKey: $in.client_key} else {} end)
    + (if $in.parentClientKey then {parentClientKey: $in.parentClientKey} elif $in.parent_client_key then {parentClientKey: $in.parent_client_key} else {} end);
  def merge_item($cur; $in):
    $cur
    + (if $in.code then {code: $in.code} else {} end)
    + (if $in.translations then {translations: $in.translations} else {} end)
    + (if $in | has("sortOrder") then {sortOrder: $in.sortOrder} else {} end)
    + (if $in | has("isActive") then {isActive: $in.isActive} else {} end)
    + (if $in | has("parentItemId") then
         (if $in.parentItemId == null or $in.parentItemId == "" then del(.parentItemId) else {parentItemId: $in.parentItemId} end)
       else {} end)
    + (if $in.itemId then {itemId: $in.itemId} else {} end)
    + (if $in.clientKey then {clientKey: $in.clientKey} else {} end)
    + (if $in.parentClientKey then {parentClientKey: $in.parentClientKey} else {} end);

  .data.dictionary as $d
  | ($d.items // []) as $existing
  | ($existing | map(to_put_item)) as $base
  | (
      reduce ($incoming | map(normalize_incoming))[] as $in (
        $base;
        ($in.itemId // "") as $id
        | ($in.code // "") as $code
        | if $id != "" then
            (map(.itemId == $id) | index(true)) as $idx
            | if $idx == null then
                error("unknown item id: " + $id)
              else
                .[$idx] = merge_item(.[$idx]; $in)
              end
          elif $code != "" then
            (map(.code == $code) | index(true)) as $idx
            | if $idx == null then
                . + [$in + {sortOrder: ($in.sortOrder // 0), isActive: (if $in | has("isActive") then $in.isActive else true end)}]
              else
                .[$idx] = merge_item(.[$idx]; $in)
              end
          else
            error("incoming item needs itemId or code")
          end
      )
    ) as $merged
  | {
      code: $d.code,
      structureType: $d.structure_type,
      selectionMode: $d.selection_mode,
      sortMode: $d.sort_mode,
      isActive: $d.is_active,
      translations: $d.translations,
      items: $merged
    }
')" || die "failed to merge dictionary items"

EXISTING_COUNT="$(printf '%s' "$EDITOR_BODY" | jq '.data.dictionary.items | length')"
MERGED_COUNT="$(printf '%s' "$PUT_BODY" | jq '.items | length')"
printf '%s\n' "reference-dictionary-items-upsert: keeping dictionary metadata, merging into ${EXISTING_COUNT} existing item(s); PUT will send ${MERGED_COUNT} item(s)" >&2

printf '%s' "$PUT_BODY" | bash "$AUTH_REQUEST_SCRIPT" PUT "/api/reference/dictionaries/${DICTIONARY_ID}/editor" \
  -H "Content-Type: application/json" \
  --data-stdin
