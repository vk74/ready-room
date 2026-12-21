#!/usr/bin/env bash
# version: 0.29.18
# Replace reference_dictionary Visibility ACL for the read action.
# File: reference-dictionary-acl-update.sh
#
# Changes in v0.29.18:
# - Initial script: POST /api/core/visibility/update for entity_type
#   reference_dictionary, action read (VIS-SUC-002).
# - Reject audience public. Lists are usernames and group names, not UUIDs.

set -euo pipefail

die() {
  printf '%s\n' "reference-dictionary-acl-update: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: reference-dictionary-acl-update.sh --id <uuid> --audience custom|staff|registered
         [--allowed-user NAME] [--allowed-group NAME]
         [--denied-user NAME] [--denied-group NAME]
         [--allow-user-id NAME] [--allow-group-id NAME]
       reference-dictionary-acl-update.sh --id <uuid>
         (--payload-file <path> | --payload-json <json> | stdin)

POST /api/core/visibility/update
Success: 200 VIS-SUC-002
The script sends entity_type reference_dictionary, entity_id, action read,
audience, and the snake_case lists.

audience must be custom, staff, or registered. public is rejected here.
reference_dictionary uses authenticated audiences only.

allowed_users and denied_users are usernames. allowed_groups and
denied_groups are group names. UUID-shaped user or group values are rejected.
Visibility has no organization list. --allow-org-id is rejected.

--allow-user-id and --allow-group-id are aliases for --allowed-user and
--allowed-group. Pass a username or group name, not a UUID.

Requires the dictionary owner or reference:dictionaries:manage_acl:all.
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

is_nil_uuid() {
  local lower
  lower="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
  [[ "$lower" == "00000000-0000-0000-0000-000000000000" ]]
}

append_name() {
  local current="$1"
  local value="$2"
  if [[ -n "$current" ]]; then
    printf '%s\n%s' "$current" "$value"
  else
    printf '%s' "$value"
  fi
}

names_to_json() {
  local raw="$1"
  if [[ -z "$raw" ]]; then
    printf '%s' '[]'
    return 0
  fi
  printf '%s\n' "$raw" | jq -R . | jq -cs .
}

if [[ $# -eq 1 && ( "$1" == "--help" || "$1" == "-h" ) ]]; then
  usage
  exit 0
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

DICTIONARY_ID=""
AUDIENCE=""
PAYLOAD_FILE=""
PAYLOAD_JSON=""
PAYLOAD_JSON_SET=0
ALLOWED_USERS=""
ALLOWED_GROUPS=""
DENIED_USERS=""
DENIED_GROUPS=""
FLAG_LISTS=0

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
    --audience)
      shift
      [[ $# -gt 0 ]] || die "missing value after --audience"
      AUDIENCE="$(trim_text "$1" | tr '[:upper:]' '[:lower:]')"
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
    --allowed-user|--allow-user|--allow-user-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after user allow flag"
      token="$(trim_text "$1")"
      [[ -n "$token" ]] || die "allowed user must not be empty"
      is_uuid "$token" && die "allowed_users require usernames, not user UUIDs"
      ALLOWED_USERS="$(append_name "$ALLOWED_USERS" "$token")"
      FLAG_LISTS=1
      ;;
    --allowed-group|--allow-group|--allow-group-id)
      shift
      [[ $# -gt 0 ]] || die "missing value after group allow flag"
      token="$(trim_text "$1")"
      [[ -n "$token" ]] || die "allowed group must not be empty"
      is_uuid "$token" && die "allowed_groups require group names, not group UUIDs"
      ALLOWED_GROUPS="$(append_name "$ALLOWED_GROUPS" "$token")"
      FLAG_LISTS=1
      ;;
    --denied-user|--deny-user)
      shift
      [[ $# -gt 0 ]] || die "missing value after user deny flag"
      token="$(trim_text "$1")"
      [[ -n "$token" ]] || die "denied user must not be empty"
      is_uuid "$token" && die "denied_users require usernames, not user UUIDs"
      DENIED_USERS="$(append_name "$DENIED_USERS" "$token")"
      FLAG_LISTS=1
      ;;
    --denied-group|--deny-group)
      shift
      [[ $# -gt 0 ]] || die "missing value after group deny flag"
      token="$(trim_text "$1")"
      [[ -n "$token" ]] || die "denied group must not be empty"
      is_uuid "$token" && die "denied_groups require group names, not group UUIDs"
      DENIED_GROUPS="$(append_name "$DENIED_GROUPS" "$token")"
      FLAG_LISTS=1
      ;;
    --allow-org-id|--allowed-org|--allowed-org-id)
      die "Visibility ACL has no organization list; use allowed_groups, allowed_users, denied_groups, and denied_users"
      ;;
    *)
      die "unknown argument: $1"
      ;;
  esac
  shift
done

[[ -n "$DICTIONARY_ID" ]] || die "--id is required"
is_uuid "$DICTIONARY_ID" || die "dictionary id must be a UUID"
is_nil_uuid "$DICTIONARY_ID" && die "dictionary id must be a non-nil UUID"

PAYLOAD_SOURCES=0
[[ -n "$PAYLOAD_FILE" ]] && PAYLOAD_SOURCES=$((PAYLOAD_SOURCES + 1))
[[ "$PAYLOAD_JSON_SET" -eq 1 ]] && PAYLOAD_SOURCES=$((PAYLOAD_SOURCES + 1))
[[ "$PAYLOAD_SOURCES" -le 1 ]] || die "use only one of --payload-file or --payload-json"
if [[ "$PAYLOAD_SOURCES" -gt 0 && ( -n "$AUDIENCE" || "$FLAG_LISTS" -eq 1 ) ]]; then
  die "do not mix payload input with --audience or allow/deny flags"
fi

PAYLOAD_OBJECT=""
if [[ -n "$PAYLOAD_FILE" ]]; then
  [[ -f "$PAYLOAD_FILE" ]] || die "payload file not found: ${PAYLOAD_FILE}"
  PAYLOAD_OBJECT="$(cat "$PAYLOAD_FILE")"
elif [[ "$PAYLOAD_JSON_SET" -eq 1 ]]; then
  PAYLOAD_OBJECT="$PAYLOAD_JSON"
elif [[ -n "$AUDIENCE" || "$FLAG_LISTS" -eq 1 ]]; then
  [[ -n "$AUDIENCE" ]] || die "--audience is required with allow/deny flags"
  PAYLOAD_OBJECT="$(jq -cn \
    --arg audience "$AUDIENCE" \
    --argjson allowed_users "$(names_to_json "$ALLOWED_USERS")" \
    --argjson allowed_groups "$(names_to_json "$ALLOWED_GROUPS")" \
    --argjson denied_users "$(names_to_json "$DENIED_USERS")" \
    --argjson denied_groups "$(names_to_json "$DENIED_GROUPS")" \
    '{
      audience: $audience,
      allowed_users: $allowed_users,
      allowed_groups: $allowed_groups,
      denied_users: $denied_users,
      denied_groups: $denied_groups
    }')"
else
  if [[ -t 0 ]]; then
    usage >&2
    die "provide --audience flags, --payload-file, --payload-json, or stdin JSON"
  fi
  PAYLOAD_OBJECT="$(cat)"
fi

printf '%s' "$PAYLOAD_OBJECT" | jq -e 'type == "object"' >/dev/null || die "payload must be a JSON object"

if printf '%s' "$PAYLOAD_OBJECT" | jq -e 'has("allowedUsers") or has("allowedGroups") or has("deniedUsers") or has("deniedGroups")' >/dev/null; then
  die "visibility lists are snake_case: allowed_users, allowed_groups, denied_users, denied_groups"
fi

if [[ -z "$AUDIENCE" ]]; then
  AUDIENCE="$(printf '%s' "$PAYLOAD_OBJECT" | jq -r '.audience // empty')"
fi
case "$AUDIENCE" in
  public)
    die "audience public is forbidden on a reference dictionary. Use custom, staff, or registered"
    ;;
  custom|staff|registered) ;;
  *) die "audience must be custom, staff, or registered" ;;
esac

UUID_RE='^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$'
if printf '%s' "$PAYLOAD_OBJECT" | jq -e --arg re "$UUID_RE" '
  [(.allowed_users // []), (.denied_users // []), (.allowed_groups // []), (.denied_groups // [])]
  | flatten
  | map(select(type == "string" and test($re)))
  | length > 0
' >/dev/null; then
  die "allowed_users and denied_users require usernames; allowed_groups and denied_groups require group names; UUIDs are rejected"
fi

if ! printf '%s' "$PAYLOAD_OBJECT" | jq -e --arg re "$UUID_RE" '
  def names: type == "array" and all(type == "string");
  ((.allowed_groups // []) | names)
  and ((.allowed_users // []) | names)
  and ((.denied_groups // []) | names)
  and ((.denied_users // []) | names)
' >/dev/null; then
  die "allowed_groups, allowed_users, denied_groups, and denied_users must be arrays of strings when present"
fi

REQUEST_BODY="$(printf '%s' "$PAYLOAD_OBJECT" | jq -c --arg entityId "$DICTIONARY_ID" --arg audience "$AUDIENCE" '
  {
    entity_id: $entityId,
    entity_type: "reference_dictionary",
    action: "read",
    audience: $audience,
    allowed_groups: (.allowed_groups // []),
    allowed_users: (.allowed_users // []),
    denied_groups: (.denied_groups // []),
    denied_users: (.denied_users // [])
  }
')"

resolve_auth
printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST /api/core/visibility/update \
  -H "Content-Type: application/json" \
  --data-stdin
