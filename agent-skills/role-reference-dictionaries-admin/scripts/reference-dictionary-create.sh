#!/usr/bin/env bash
# version: 0.29.18
# Create a reference dictionary. The caller becomes the owner.
# File: reference-dictionary-create.sh
#
# Changes in v0.29.18:
# - Initial script: POST /api/reference/dictionaries (REF_DCT-SUC-001).
# - Body is camelCase. POST does not accept an owner field.

set -euo pipefail

die() {
  printf '%s\n' "reference-dictionary-create: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionary-create.sh --payload-file <path>
       reference-dictionary-create.sh --payload-json <json>
       reference-dictionary-create.sh   # JSON object on stdin
       reference-dictionary-create.sh --code CODE --name-en TEXT [--name-ru TEXT]
         [--description TEXT] [--structure-type flat|tree]
         [--selection-mode any|leaf_only] [--sort-mode alphabetical|manual]
         [--status active|disabled] [--source-type static|entity]
         [--source-key groups|organizations] [--source-config-json JSON]

POST /api/reference/dictionaries
Success: 200 REF_DCT-SUC-001
Permission: reference:dictionaries:create (create:all). A dictionary owner
without that grant receives 403 AZN-ERR-403.

Request body is camelCase:
  code, structureType, selectionMode, sortMode, isActive, translations,
  sourceType, sourceKey, sourceConfig

The caller becomes the owner. POST has no owner field. Assign a different
owner later with reference-dictionary-owner-set.sh.

code must match ^[a-z0-9][a-z0-9_-]{0,63}$. translations must include at
least one non-empty name in an allowed module language.
Static defaults: sourceType static, structureType flat, selectionMode any,
sortMode alphabetical, isActive true. A static dictionary rejects sourceKey
and a non-empty sourceConfig.
An entity dictionary requires sourceKey groups or organizations. Structure,
selection, and sort come from the source descriptor.
Create inserts a read ACL row: static audience registered, entity audience custom.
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

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

PAYLOAD_FILE=""
PAYLOAD_JSON=""
PAYLOAD_JSON_SET=0
CODE=""
NAME_EN=""
NAME_RU=""
DESCRIPTION=""
STRUCTURE_TYPE=""
SELECTION_MODE=""
SORT_MODE=""
STATUS=""
SOURCE_TYPE=""
SOURCE_KEY=""
SOURCE_CONFIG_JSON=""
FLAG_MODE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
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
    --code)
      shift
      [[ $# -gt 0 ]] || die "missing value after --code"
      CODE="$(trim_text "$1")"
      FLAG_MODE=1
      ;;
    --name-en)
      shift
      [[ $# -gt 0 ]] || die "missing value after --name-en"
      NAME_EN="$(trim_text "$1")"
      FLAG_MODE=1
      ;;
    --name-ru)
      shift
      [[ $# -gt 0 ]] || die "missing value after --name-ru"
      NAME_RU="$(trim_text "$1")"
      FLAG_MODE=1
      ;;
    --description)
      shift
      [[ $# -gt 0 ]] || die "missing value after --description"
      DESCRIPTION="$(trim_text "$1")"
      FLAG_MODE=1
      ;;
    --structure-type)
      shift
      [[ $# -gt 0 ]] || die "missing value after --structure-type"
      STRUCTURE_TYPE="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      FLAG_MODE=1
      ;;
    --selection-mode)
      shift
      [[ $# -gt 0 ]] || die "missing value after --selection-mode"
      SELECTION_MODE="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      FLAG_MODE=1
      ;;
    --sort-mode)
      shift
      [[ $# -gt 0 ]] || die "missing value after --sort-mode"
      SORT_MODE="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      FLAG_MODE=1
      ;;
    --status)
      shift
      [[ $# -gt 0 ]] || die "missing value after --status"
      STATUS="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      FLAG_MODE=1
      ;;
    --source-type)
      shift
      [[ $# -gt 0 ]] || die "missing value after --source-type"
      SOURCE_TYPE="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      FLAG_MODE=1
      ;;
    --source-key)
      shift
      [[ $# -gt 0 ]] || die "missing value after --source-key"
      SOURCE_KEY="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
      FLAG_MODE=1
      ;;
    --source-config-json)
      shift
      [[ $# -gt 0 ]] || die "missing value after --source-config-json"
      SOURCE_CONFIG_JSON="$1"
      FLAG_MODE=1
      ;;
    --owner|--owner-id|--owner-username)
      die "POST /api/reference/dictionaries has no owner field; the caller becomes the owner. Use reference-dictionary-owner-set.sh after create"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

PAYLOAD_SOURCES=0
[[ -n "$PAYLOAD_FILE" ]] && PAYLOAD_SOURCES=$((PAYLOAD_SOURCES + 1))
[[ "$PAYLOAD_JSON_SET" -eq 1 ]] && PAYLOAD_SOURCES=$((PAYLOAD_SOURCES + 1))
if [[ "$PAYLOAD_SOURCES" -gt 1 ]]; then
  die "use only one of --payload-file or --payload-json"
fi
if [[ "$PAYLOAD_SOURCES" -gt 0 && "$FLAG_MODE" -eq 1 ]]; then
  die "do not mix payload input with convenience flags"
fi

REQUEST_BODY=""
if [[ -n "$PAYLOAD_FILE" ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"
  REQUEST_BODY="$(cat "$PAYLOAD_FILE")"
elif [[ "$PAYLOAD_JSON_SET" -eq 1 ]]; then
  REQUEST_BODY="$PAYLOAD_JSON"
elif [[ "$FLAG_MODE" -eq 1 ]]; then
  [[ -n "$CODE" ]] || die "--code is required with convenience flags"
  [[ "$CODE" =~ ^[a-z0-9][a-z0-9_-]{0,63}$ ]] || die "code must match ^[a-z0-9][a-z0-9_-]{0,63}$"
  [[ -n "$NAME_EN" || -n "$NAME_RU" ]] || die "at least one of --name-en or --name-ru is required"
  if [[ -n "$STRUCTURE_TYPE" ]]; then
    case "$STRUCTURE_TYPE" in
      flat|tree) ;;
      *) die "--structure-type must be flat or tree" ;;
    esac
  fi
  if [[ -n "$SELECTION_MODE" ]]; then
    case "$SELECTION_MODE" in
      any|leaf_only) ;;
      *) die "--selection-mode must be any or leaf_only" ;;
    esac
  fi
  if [[ -n "$SORT_MODE" ]]; then
    case "$SORT_MODE" in
      alphabetical|manual) ;;
      alpha) die "--sort-mode alpha is not accepted; use alphabetical" ;;
      *) die "--sort-mode must be alphabetical or manual" ;;
    esac
  fi
  IS_ACTIVE_JSON="true"
  if [[ -n "$STATUS" ]]; then
    case "$STATUS" in
      active) IS_ACTIVE_JSON="true" ;;
      disabled) IS_ACTIVE_JSON="false" ;;
      inactive) die "--status inactive is not accepted; use disabled" ;;
      *) die "--status must be active or disabled" ;;
    esac
  fi
  if [[ -n "$SOURCE_TYPE" ]]; then
    case "$SOURCE_TYPE" in
      static|entity) ;;
      *) die "--source-type must be static or entity" ;;
    esac
  fi
  if [[ -n "$SOURCE_KEY" ]]; then
    case "$SOURCE_KEY" in
      groups|organizations) ;;
      *) die "--source-key must be groups or organizations" ;;
    esac
  fi
  if [[ -n "$SOURCE_CONFIG_JSON" ]]; then
    printf '%s' "$SOURCE_CONFIG_JSON" | jq -e 'type == "object"' >/dev/null || die "--source-config-json must be a JSON object"
  fi
  REQUEST_BODY="$(jq -cn \
    --arg code "$CODE" \
    --arg nameEn "$NAME_EN" \
    --arg nameRu "$NAME_RU" \
    --arg description "$DESCRIPTION" \
    --arg structureType "$STRUCTURE_TYPE" \
    --arg selectionMode "$SELECTION_MODE" \
    --arg sortMode "$SORT_MODE" \
    --argjson isActive "$IS_ACTIVE_JSON" \
    --arg sourceType "$SOURCE_TYPE" \
    --arg sourceKey "$SOURCE_KEY" \
    --arg sourceConfig "$SOURCE_CONFIG_JSON" \
    '
    def maybe($k; $v): if $v == "" then {} else {($k): $v} end;
    {
      code: $code,
      isActive: $isActive,
      translations: (
        (if $nameEn == "" then {} else {english: ({name: $nameEn} + (if $description == "" then {} else {description: $description} end))} end)
        + (if $nameRu == "" then {} else {russian: ({name: $nameRu} + (if $description == "" then {} else {description: $description} end))} end)
      )
    }
    + maybe("structureType"; $structureType)
    + maybe("selectionMode"; $selectionMode)
    + maybe("sortMode"; $sortMode)
    + maybe("sourceType"; $sourceType)
    + maybe("sourceKey"; $sourceKey)
    + (if $sourceConfig == "" then {} else {sourceConfig: ($sourceConfig | fromjson)} end)
    ')"
else
  if [[ -t 0 ]]; then
    usage >&2
    die "provide --payload-file, --payload-json, stdin JSON, or convenience flags"
  fi
  REQUEST_BODY="$(cat)"
fi

printf '%s' "$REQUEST_BODY" | jq -e 'type == "object"' >/dev/null || die "payload must be a JSON object"
if printf '%s' "$REQUEST_BODY" | jq -e 'has("owner") or has("ownerId") or has("ownerUsername") or has("owner_id")' >/dev/null; then
  die "create body has no owner field; the caller becomes the owner"
fi
if printf '%s' "$REQUEST_BODY" | jq -e 'has("structure_type") or has("source_type") or has("sort_mode") or has("is_active")' >/dev/null; then
  die "create body keys are camelCase: structureType, sourceType, sortMode, isActive, sourceKey, sourceConfig, selectionMode"
fi

resolve_auth
printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/reference/dictionaries \
  -H "Content-Type: application/json" \
  --data-stdin
