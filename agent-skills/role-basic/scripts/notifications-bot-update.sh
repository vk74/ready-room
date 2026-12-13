#!/usr/bin/env bash
# version: 0.29.12
# Update a bot's outbound notification channel with a strict camelCase body (NTF-SUC-006).
# File: notifications-bot-update.sh
#
# Changes in v0.29.12:
# - Documents NTF-ERR-007: webhookEnabled true requires inAppEnabled true on the resulting pair.
# - --help prints usage and exits 0.
#
# Changes in v0.28.13:
# - Initial script. Sends only the flags that were passed. The webhook secret goes through --data-stdin.

set -euo pipefail

die() {
  echo "notifications-bot-update: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: notifications-bot-update.sh <bot_user_id>
       [--preset grok|hermes|custom] [--url <url>] [--secret <secret>]
       [--clear-secret] [--webhook-enabled true|false] [--in-app-enabled true|false]
       [--self-owner]
Usage: notifications-bot-update.sh --help

The JSON body contains only the flags passed on the command line:
inAppEnabled, webhookEnabled, preset, webhookUrl, webhookSecret, clearSecret.
Default route is PUT /api/admin/org/bot/<id>/notifications (adminOrg:bots:update).
--self-owner uses PUT /api/auth/bots/<id>/notifications.

Since 0.29.12, webhookEnabled true requires inAppEnabled true on the resulting
stored pair. The server merges omitted flags with the stored channel. When the
result has the webhook on and in-app off, the response is HTTP 400 NTF-ERR-007.
send-test returns NTF-ERR-007 when the stored in-app channel is off.
A webhook with in-app off is invalid because Strict Inbox Ping wakes the bot
to fetch the inbox row.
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

is_uuid() {
  [[ "$1" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]
}

if [[ $# -lt 1 ]]; then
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
BOT_ID="$(printf '%s' "$1" | xargs)"
shift
is_uuid "$BOT_ID" || die "bot user id must be a UUID"

PRESET=""
URL=""
SECRET=""
SECRET_SET=0
CLEAR_SECRET=0
WEBHOOK_ENABLED=""
IN_APP_ENABLED=""
SELF_OWNER=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
    --preset)
      shift
      [[ $# -gt 0 ]] || die "missing value after --preset"
      PRESET="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]' | xargs)"
      ;;
    --url)
      shift
      [[ $# -gt 0 ]] || die "missing value after --url"
      URL="$1"
      ;;
    --secret)
      shift
      [[ $# -gt 0 ]] || die "missing value after --secret"
      SECRET="$1"
      SECRET_SET=1
      ;;
    --clear-secret) CLEAR_SECRET=1 ;;
    --webhook-enabled)
      shift
      [[ $# -gt 0 ]] || die "missing value after --webhook-enabled"
      WEBHOOK_ENABLED="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
      ;;
    --in-app-enabled)
      shift
      [[ $# -gt 0 ]] || die "missing value after --in-app-enabled"
      IN_APP_ENABLED="$(printf '%s' "$1" | tr '[:upper:]' '[:lower:]')"
      ;;
    --self-owner) SELF_OWNER=1 ;;
    *) die "unknown argument: $1" ;;
  esac
  shift
done

if [[ -n "$PRESET" ]]; then
  case "$PRESET" in
    grok|hermes|custom) ;;
    *) die "preset must be grok, hermes, or custom" ;;
  esac
fi
if [[ -n "$WEBHOOK_ENABLED" ]]; then
  case "$WEBHOOK_ENABLED" in
    true|false) ;;
    *) die "webhook-enabled must be true or false" ;;
  esac
fi
if [[ -n "$IN_APP_ENABLED" ]]; then
  case "$IN_APP_ENABLED" in
    true|false) ;;
    *) die "in-app-enabled must be true or false" ;;
  esac
fi
if [[ "$SECRET_SET" -eq 1 && "$CLEAR_SECRET" -eq 1 ]]; then
  die "pass either --secret or --clear-secret, not both"
fi
if [[ -z "$PRESET" && -z "$URL" && "$SECRET_SET" -eq 0 && "$CLEAR_SECRET" -eq 0 && -z "$WEBHOOK_ENABLED" && -z "$IN_APP_ENABLED" ]]; then
  die "at least one of --preset, --url, --secret, --clear-secret, --webhook-enabled, --in-app-enabled is required"
fi

command -v jq >/dev/null 2>&1 || die "required command not found: jq"

BODY='{}'
if [[ -n "$IN_APP_ENABLED" ]]; then
  BODY="$(printf '%s' "$BODY" | jq --argjson v "$IN_APP_ENABLED" '. + {inAppEnabled: $v}')"
fi
if [[ -n "$WEBHOOK_ENABLED" ]]; then
  BODY="$(printf '%s' "$BODY" | jq --argjson v "$WEBHOOK_ENABLED" '. + {webhookEnabled: $v}')"
fi
if [[ -n "$PRESET" ]]; then
  BODY="$(printf '%s' "$BODY" | jq --arg v "$PRESET" '. + {preset: $v}')"
fi
if [[ -n "$URL" ]]; then
  BODY="$(printf '%s' "$BODY" | jq --arg v "$URL" '. + {webhookUrl: $v}')"
fi
if [[ "$SECRET_SET" -eq 1 ]]; then
  BODY="$(printf '%s' "$BODY" | jq --arg v "$SECRET" '. + {webhookSecret: $v}')"
fi
if [[ "$CLEAR_SECRET" -eq 1 ]]; then
  BODY="$(printf '%s' "$BODY" | jq '. + {clearSecret: true}')"
fi

if [[ "$SELF_OWNER" -eq 1 ]]; then
  PATH_PART="/api/auth/bots/${BOT_ID}/notifications"
else
  PATH_PART="/api/admin/org/bot/${BOT_ID}/notifications"
fi

resolve_auth
printf '%s' "$BODY" | bash "$AUTH_REQUEST_SCRIPT" PUT "$PATH_PART" \
  -H "Content-Type: application/json" \
  --data-stdin
