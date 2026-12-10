#!/usr/bin/env bash
# version: 0.29.7
# Issue one API key for a bot. The plaintext token is returned once.
# File: org-bot-key-issue.sh
#
# Changes in v0.29.7:
# - Initial script: POST /api/admin/org/bot/<bot_uuid>/keys (AKEY-SUC-002).
# - Builds {name, expires_at} from --name/--expires-at or from a payload file. Warns that data.token must not be logged or pasted into chat.

set -euo pipefail

die() {
  echo "org-bot-key-issue: $*" >&2
  exit 1
}

print_usage() {
  cat <<'EOF'
Usage: org-bot-key-issue.sh <bot_uuid> --name "<label>" [--expires-at "<RFC3339>"]
       org-bot-key-issue.sh <bot_uuid> --payload <payload.json>

POST /api/admin/org/bot/<bot_uuid>/keys (success code AKEY-SUC-002).
Permission: adminOrg:apikeys:create:all for a non-privileged bot.
A privileged bot (active member of any active system group other than
role.users.registered) requires adminOrg:apikeys:manage_privileged:all.
A bot in the active sysadmins group also requires the actor to be a sysadmins
member (AKEY-ERR-007).

Body fields are snake_case: {"name":"<label>","expires_at":"<RFC3339>"}.
name is required, at most 255 characters. expires_at is optional. When it is
omitted, the server uses Application.Security.ApiKeys default.key.lifetime.days
(seeded 90), clamped to max.key.lifetime.days (seeded 365). A timestamp that
is not after the server clock is AKEY-ERR-005. A timestamp past the max
lifetime is clamped; read data.key.expires_at from the response.
--payload and --name cannot be combined. payload.json is an object with
name and an optional expires_at string (or null). The field name is
expires_at, not expiresAt.

The active-key cap is max.active.keys.per.bot (seeded 2). Over the cap is
HTTP 409 AKEY-ERR-003 with meta.max. Issue does not bump token_version.

data.token (bkey_...) is returned once. Do not log it, write it to a file,
or paste it into chat. The response key object does not include bot_username;
bot_user_id and bot_is_privileged are set.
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

trim_edges() {
  local s="$1"
  s="${s#"${s%%[![:space:]]*}"}"
  s="${s%"${s##*[![:space:]]}"}"
  printf '%s' "$s"
}

require_rfc3339() {
  local value="$1"
  local re='^[0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}(\.[0-9]+)?(Z|[+-][0-9]{2}:[0-9]{2})$'
  if [[ ! "$value" =~ $re ]]; then
    die "expires_at must be RFC3339, for example 2027-06-01T00:00:00Z"
  fi
}

require_name() {
  local value="$1"
  [[ -n "$value" ]] || die "name must be a non-empty string of at most 255 characters"
  case "$value" in
    *$'\n'*) die "name must be a single line" ;;
  esac
  if [[ ${#value} -gt 255 ]]; then
    die "name must be at most 255 characters"
  fi
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      print_usage
      exit 0
      ;;
  esac
fi

BOT_ID=""
NAME=""
EXPIRES=""
PAYLOAD=""
SEEN_NAME=0
SEEN_EXPIRES=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      die "--help does not take other arguments"
      ;;
    --name)
      shift
      [[ $# -gt 0 ]] || die "missing value after --name"
      NAME="$(trim_edges "$1")"
      SEEN_NAME=1
      ;;
    --expires-at)
      shift
      [[ $# -gt 0 ]] || die "missing value after --expires-at"
      EXPIRES="$(trim_edges "$1")"
      SEEN_EXPIRES=1
      ;;
    --payload)
      shift
      [[ $# -gt 0 ]] || die "missing value after --payload"
      PAYLOAD="$1"
      ;;
    --)
      die "unknown argument: --"
      ;;
    -*)
      die "unknown argument: $1"
      ;;
    *)
      if [[ -n "$BOT_ID" ]]; then
        die "unexpected argument: $1"
      fi
      BOT_ID="$(printf '%s' "$1" | xargs)"
      BOT_ID="$(printf '%s' "$BOT_ID" | tr '[:upper:]' '[:lower:]')"
      ;;
  esac
  shift
done

[[ -n "$BOT_ID" ]] || {
  print_usage >&2
  die "expected bot_uuid"
}
require_uuid "bot_uuid" "$BOT_ID"

if [[ -n "$PAYLOAD" ]]; then
  if [[ "$SEEN_NAME" -eq 1 || "$SEEN_EXPIRES" -eq 1 ]]; then
    die "--payload cannot be combined with --name or --expires-at"
  fi
  [[ -f "$PAYLOAD" ]] || die "payload file not found: ${PAYLOAD}"
else
  [[ "$SEEN_NAME" -eq 1 ]] || {
    print_usage >&2
    die "expected --name or --payload"
  }
  require_name "$NAME"
  if [[ "$SEEN_EXPIRES" -eq 1 ]]; then
    [[ -n "$EXPIRES" ]] || die "expires_at must be RFC3339, for example 2027-06-01T00:00:00Z"
    require_rfc3339 "$EXPIRES"
  fi
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

if [[ -n "$PAYLOAD" ]]; then
  if ! jq -e 'type == "object"' "$PAYLOAD" >/dev/null; then
    die "payload must be a JSON object"
  fi
  if jq -e 'has("expiresAt")' "$PAYLOAD" >/dev/null; then
    die "payload field is expires_at, not expiresAt"
  fi
  NAME="$(jq -er '.name | strings' "$PAYLOAD")" || die "payload.name must be a string"
  NAME="$(trim_edges "$NAME")"
  require_name "$NAME"
  EXP_TYPE="$(jq -r 'if has("expires_at") then (.expires_at | type) else "absent" end' "$PAYLOAD")"
  case "$EXP_TYPE" in
    absent|null)
      EXPIRES=""
      ;;
    string)
      EXPIRES="$(jq -er '.expires_at' "$PAYLOAD")"
      EXPIRES="$(trim_edges "$EXPIRES")"
      require_rfc3339 "$EXPIRES"
      ;;
    *)
      die "payload.expires_at must be an RFC3339 string or null"
      ;;
  esac
fi

if [[ -n "$EXPIRES" ]]; then
  REQUEST_BODY="$(jq -cn --arg name "$NAME" --arg exp "$EXPIRES" '{name: $name, expires_at: $exp}')"
else
  REQUEST_BODY="$(jq -cn --arg name "$NAME" '{name: $name}')"
fi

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

echo "org-bot-key-issue: data.token is returned once. Do not log it, write it to a file, or paste it into chat." >&2

printf '%s' "$REQUEST_BODY" | bash "$AUTH_REQUEST_SCRIPT" POST "/api/admin/org/bot/${BOT_ID}/keys" \
  -H "Content-Type: application/json" \
  --data-binary @-
