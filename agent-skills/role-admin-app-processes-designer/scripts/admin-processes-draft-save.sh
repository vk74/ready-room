#!/usr/bin/env bash
# version: 0.29.19
# Save definition, optional diagram, change note, and contract bounds into a
# draft process version (PUT /api/admin/app/processes/versions/:versionId).
# File: admin-processes-draft-save.sh
#
# Changes in v0.29.19:
# - Initial script. Mode A payload file and Mode B split files.
# - --preserve-from-process copies omitted diagram and contractBounds from the draft.

set -euo pipefail

die() {
  echo "admin-processes-draft-save: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: admin-processes-draft-save.sh <version_uuid> <payload.json> [--preserve-from-process <process_uuid>]
       admin-processes-draft-save.sh <version_uuid> --definition-file <path>
         [--diagram-file <path>] [--contract-bounds-file <path>]
         [--change-note "<text>"] [--preserve-from-process <process_uuid>]
       admin-processes-draft-save.sh --help

PUT /api/admin/app/processes/versions/:versionId
Success: 200 ADM_PRS-SUC-019
Request keys are camelCase: definition (required JSON object), diagram,
changeNote, contractBounds. Responses stay snake_case.

The server stores a missing or null diagram as {} and a missing or null
contractBounds as {}. An omitted changeNote is stored as SQL NULL.
Pass --preserve-from-process <process_uuid> to copy the current draft's
diagram and/or contract_bounds (sent as contractBounds) when those keys
were not supplied. The version must belong to that process and be draft.

Without preserve and without an explicit diagram or contractBounds, the
script warns on stderr that the omitted field will be wiped to {}.

Protective limits checked locally: definition 1 MB, diagram 512 KB,
changeNote 500 runes. Level A+B validation failures are 400 ADM_PRS-ERR-008
with meta.problems. A non-draft version is 409 ADM_PRS-ERR-007.
EOF
}

require_uuid() {
  local label="$1"
  local value="$2"
  case "$value" in
    [0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F]-[0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F][0-9a-fA-F])
      ;;
    *)
      die "${label} must be a UUID"
      ;;
  esac
}

resolve_auth() {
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
}

byte_size() {
  wc -c < "$1" | tr -d ' '
}

require_json_file() {
  local label="$1"
  local path="$2"
  [[ -f "$path" ]] || die "${label} not found: ${path}"
  jq -e . "$path" >/dev/null 2>&1 || die "${label} is not valid JSON"
}

if [[ $# -ge 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi
[[ $# -ge 2 ]] || { usage >&2; exit 1; }

command -v jq >/dev/null 2>&1 || die "jq is required"

VERSION_ID="$(printf '%s' "$1" | xargs)"
shift
[[ -n "$VERSION_ID" ]] || die "version_uuid must not be empty"
require_uuid "version_uuid" "$VERSION_ID"

MODE=""
PAYLOAD_FILE=""
DEFINITION_FILE=""
DIAGRAM_FILE=""
BOUNDS_FILE=""
CHANGE_NOTE=""
CHANGE_NOTE_SET=""
PRESERVE_PROCESS=""
HAS_DIAGRAM=""
HAS_BOUNDS=""
HAS_CHANGE_NOTE=""

if [[ $# -ge 1 ]]; then
  case "$1" in
    --definition-file)
      MODE="B"
      ;;
    --*)
      die "unknown argument: $1"
      ;;
    *)
      MODE="A"
      PAYLOAD_FILE="$1"
      shift
      ;;
  esac
fi

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --definition-file)
      [[ "$MODE" == "B" ]] || die "--definition-file is Mode B only"
      shift
      [[ $# -gt 0 ]] || die "missing value after --definition-file"
      DEFINITION_FILE="$1"
      ;;
    --diagram-file)
      [[ "$MODE" == "B" ]] || die "--diagram-file is Mode B only"
      shift
      [[ $# -gt 0 ]] || die "missing value after --diagram-file"
      DIAGRAM_FILE="$1"
      HAS_DIAGRAM="1"
      ;;
    --contract-bounds-file)
      [[ "$MODE" == "B" ]] || die "--contract-bounds-file is Mode B only"
      shift
      [[ $# -gt 0 ]] || die "missing value after --contract-bounds-file"
      BOUNDS_FILE="$1"
      HAS_BOUNDS="1"
      ;;
    --change-note)
      [[ "$MODE" == "B" ]] || die "--change-note is Mode B only"
      shift
      [[ $# -gt 0 ]] || die "missing value after --change-note"
      CHANGE_NOTE="$1"
      CHANGE_NOTE_SET="1"
      HAS_CHANGE_NOTE="1"
      ;;
    --preserve-from-process)
      shift
      [[ $# -gt 0 ]] || die "missing value after --preserve-from-process"
      PRESERVE_PROCESS="$(printf '%s' "$1" | xargs)"
      require_uuid "process_uuid" "$PRESERVE_PROCESS"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

TMPDIR_SAVE="$(mktemp -d "${TMPDIR:-/tmp}/admin-processes-draft-save.XXXXXX")"
cleanup_save() {
  rm -rf "$TMPDIR_SAVE"
}
trap cleanup_save EXIT

DEFINITION_JSON="${TMPDIR_SAVE}/definition.json"
DIAGRAM_JSON="${TMPDIR_SAVE}/diagram.json"
BOUNDS_JSON="${TMPDIR_SAVE}/bounds.json"
PAYLOAD_JSON="${TMPDIR_SAVE}/payload.json"
PROCESS_JSON="${TMPDIR_SAVE}/process.json"

if [[ "$MODE" == "A" ]]; then
  require_json_file "payload" "$PAYLOAD_FILE"
  jq -e 'type == "object"' "$PAYLOAD_FILE" >/dev/null || die "payload must be a JSON object"
  jq -e 'has("definition")' "$PAYLOAD_FILE" >/dev/null || die "payload must include definition"
  jq -e '.definition | type == "object"' "$PAYLOAD_FILE" >/dev/null || die "definition must be a JSON object"
  jq '.definition' "$PAYLOAD_FILE" > "$DEFINITION_JSON"
  if jq -e 'has("diagram")' "$PAYLOAD_FILE" >/dev/null; then
    HAS_DIAGRAM="1"
    jq -e '.diagram == null or (.diagram | type == "object")' "$PAYLOAD_FILE" >/dev/null || die "diagram must be a JSON object or null"
    jq 'if .diagram == null then {} else .diagram end' "$PAYLOAD_FILE" > "$DIAGRAM_JSON"
  fi
  if jq -e 'has("contractBounds")' "$PAYLOAD_FILE" >/dev/null; then
    HAS_BOUNDS="1"
    jq -e '.contractBounds == null or (.contractBounds | type == "object")' "$PAYLOAD_FILE" >/dev/null || die "contractBounds must be a JSON object or null"
    jq 'if .contractBounds == null then {} else .contractBounds end' "$PAYLOAD_FILE" > "$BOUNDS_JSON"
  fi
  if jq -e 'has("changeNote")' "$PAYLOAD_FILE" >/dev/null; then
    HAS_CHANGE_NOTE="1"
    jq -e '.changeNote == null or (.changeNote | type == "string")' "$PAYLOAD_FILE" >/dev/null || die "changeNote must be a string or null"
    if jq -e '.changeNote != null' "$PAYLOAD_FILE" >/dev/null; then
      CHANGE_NOTE="$(jq -r '.changeNote' "$PAYLOAD_FILE")"
      CHANGE_NOTE_SET="1"
    fi
  fi
elif [[ "$MODE" == "B" ]]; then
  [[ -n "$DEFINITION_FILE" ]] || die "Mode B requires --definition-file"
  require_json_file "definition" "$DEFINITION_FILE"
  jq -e 'type == "object"' "$DEFINITION_FILE" >/dev/null || die "definition must be a JSON object"
  jq '.' "$DEFINITION_FILE" > "$DEFINITION_JSON"
  if [[ -n "$HAS_DIAGRAM" ]]; then
    require_json_file "diagram" "$DIAGRAM_FILE"
    jq -e 'type == "object"' "$DIAGRAM_FILE" >/dev/null || die "diagram must be a JSON object"
    jq '.' "$DIAGRAM_FILE" > "$DIAGRAM_JSON"
  fi
  if [[ -n "$HAS_BOUNDS" ]]; then
    require_json_file "contractBounds" "$BOUNDS_FILE"
    jq -e 'type == "object"' "$BOUNDS_FILE" >/dev/null || die "contractBounds must be a JSON object"
    jq '.' "$BOUNDS_FILE" > "$BOUNDS_JSON"
  fi
else
  usage >&2
  exit 1
fi

DEF_BYTES="$(byte_size "$DEFINITION_JSON")"
[[ "$DEF_BYTES" -le 1048576 ]] || die "definition exceeds MaxDefinitionBytes (1 MB)"

if [[ -n "$HAS_CHANGE_NOTE" && -n "$CHANGE_NOTE_SET" ]]; then
  NOTE_RUNES="$(printf '%s' "$CHANGE_NOTE" | jq -Rs 'explode | length')"
  [[ "$NOTE_RUNES" -le 500 ]] || die "changeNote exceeds MaxChangeNoteLength (500 runes)"
fi

resolve_auth

if [[ -n "$PRESERVE_PROCESS" ]]; then
  bash "$AUTH_REQUEST_SCRIPT" GET "/api/admin/app/processes/${PRESERVE_PROCESS}" > "$PROCESS_JSON"
  jq -e '.success == true' "$PROCESS_JSON" >/dev/null || die "failed to fetch process ${PRESERVE_PROCESS}"
  MATCH="$(jq -r --arg id "$VERSION_ID" '
    [.data.versions[]? | select(.id == $id)] | length
  ' "$PROCESS_JSON")"
  [[ "$MATCH" == "1" ]] || die "version ${VERSION_ID} was not found on process ${PRESERVE_PROCESS}"
  STATUS="$(jq -r --arg id "$VERSION_ID" '
    .data.versions[] | select(.id == $id) | .status
  ' "$PROCESS_JSON")"
  [[ "$STATUS" == "draft" ]] || die "version ${VERSION_ID} is ${STATUS}, not draft"
  if [[ -z "$HAS_DIAGRAM" ]]; then
    jq --arg id "$VERSION_ID" '
      (.data.versions[] | select(.id == $id) | .diagram) // {}
    ' "$PROCESS_JSON" > "$DIAGRAM_JSON"
    HAS_DIAGRAM="1"
  fi
  if [[ -z "$HAS_BOUNDS" ]]; then
    jq --arg id "$VERSION_ID" '
      (.data.versions[] | select(.id == $id) | .contract_bounds) // {}
    ' "$PROCESS_JSON" > "$BOUNDS_JSON"
    HAS_BOUNDS="1"
  fi
fi

if [[ -z "$HAS_DIAGRAM" ]]; then
  echo "admin-processes-draft-save: warning: diagram omitted; the server stores {}. Pass --diagram-file, include diagram in the payload, or use --preserve-from-process." >&2
fi
if [[ -z "$HAS_BOUNDS" ]]; then
  echo "admin-processes-draft-save: warning: contractBounds omitted; the server stores {}. Pass --contract-bounds-file, include contractBounds in the payload, or use --preserve-from-process." >&2
fi
if [[ -z "$HAS_CHANGE_NOTE" ]]; then
  echo "admin-processes-draft-save: warning: changeNote omitted; the server stores SQL NULL." >&2
fi

if [[ -n "$HAS_DIAGRAM" ]]; then
  jq -e 'type == "object"' "$DIAGRAM_JSON" >/dev/null || die "preserved or supplied diagram must be a JSON object"
  DIAG_BYTES="$(byte_size "$DIAGRAM_JSON")"
  [[ "$DIAG_BYTES" -le 524288 ]] || die "diagram exceeds MaxDiagramBytes (512 KB)"
fi

if [[ -n "$HAS_DIAGRAM" && -n "$HAS_BOUNDS" && -n "$HAS_CHANGE_NOTE" && -n "$CHANGE_NOTE_SET" ]]; then
  jq -n \
    --slurpfile definition "$DEFINITION_JSON" \
    --slurpfile diagram "$DIAGRAM_JSON" \
    --slurpfile bounds "$BOUNDS_JSON" \
    --arg note "$CHANGE_NOTE" \
    '{definition: $definition[0], diagram: $diagram[0], contractBounds: $bounds[0], changeNote: $note}' \
    > "$PAYLOAD_JSON"
elif [[ -n "$HAS_DIAGRAM" && -n "$HAS_BOUNDS" ]]; then
  jq -n \
    --slurpfile definition "$DEFINITION_JSON" \
    --slurpfile diagram "$DIAGRAM_JSON" \
    --slurpfile bounds "$BOUNDS_JSON" \
    '{definition: $definition[0], diagram: $diagram[0], contractBounds: $bounds[0]}' \
    > "$PAYLOAD_JSON"
elif [[ -n "$HAS_DIAGRAM" && -n "$HAS_CHANGE_NOTE" && -n "$CHANGE_NOTE_SET" ]]; then
  jq -n \
    --slurpfile definition "$DEFINITION_JSON" \
    --slurpfile diagram "$DIAGRAM_JSON" \
    --arg note "$CHANGE_NOTE" \
    '{definition: $definition[0], diagram: $diagram[0], changeNote: $note}' \
    > "$PAYLOAD_JSON"
elif [[ -n "$HAS_BOUNDS" && -n "$HAS_CHANGE_NOTE" && -n "$CHANGE_NOTE_SET" ]]; then
  jq -n \
    --slurpfile definition "$DEFINITION_JSON" \
    --slurpfile bounds "$BOUNDS_JSON" \
    --arg note "$CHANGE_NOTE" \
    '{definition: $definition[0], contractBounds: $bounds[0], changeNote: $note}' \
    > "$PAYLOAD_JSON"
elif [[ -n "$HAS_DIAGRAM" ]]; then
  jq -n \
    --slurpfile definition "$DEFINITION_JSON" \
    --slurpfile diagram "$DIAGRAM_JSON" \
    '{definition: $definition[0], diagram: $diagram[0]}' \
    > "$PAYLOAD_JSON"
elif [[ -n "$HAS_BOUNDS" ]]; then
  jq -n \
    --slurpfile definition "$DEFINITION_JSON" \
    --slurpfile bounds "$BOUNDS_JSON" \
    '{definition: $definition[0], contractBounds: $bounds[0]}' \
    > "$PAYLOAD_JSON"
elif [[ -n "$HAS_CHANGE_NOTE" && -n "$CHANGE_NOTE_SET" ]]; then
  jq -n \
    --slurpfile definition "$DEFINITION_JSON" \
    --arg note "$CHANGE_NOTE" \
    '{definition: $definition[0], changeNote: $note}' \
    > "$PAYLOAD_JSON"
else
  jq -n \
    --slurpfile definition "$DEFINITION_JSON" \
    '{definition: $definition[0]}' \
    > "$PAYLOAD_JSON"
fi

jq -e . "$PAYLOAD_JSON" >/dev/null || die "assembled payload is not valid JSON"

bash "$AUTH_REQUEST_SCRIPT" PUT "/api/admin/app/processes/versions/${VERSION_ID}" \
  -H "Content-Type: application/json" \
  --data-stdin < "$PAYLOAD_JSON"
