#!/usr/bin/env bash
# version: 0.29.12
# Add, replace, or remove the caller's one reaction on a message.
# File: chat-message-reaction-toggle.sh
#
# Changes in v0.29.12:
# - Documents the 14-glyph allow-list and one-reaction replace or remove.
#   The same glyph still removes a stored reaction, including a glyph no longer allowed.
# - --help prints usage and exits 0.
#
# Changes in v0.28.13:
# - Moved into role-basic. Resolves role-request.sh from REQUEST_SCRIPT, this directory, then scripts/_lib.
#
# Changes in v0.28.3:
# - Initial script: POST /api/communications/messages/:id/reactions.

set -euo pipefail

die() {
  echo "chat-message-reaction-toggle: $*" >&2
  exit 1
}

usage() {
  cat <<'EOF'
Usage: chat-message-reaction-toggle.sh <message_uuid> <emoji>
       chat-message-reaction-toggle.sh --help

POST /api/communications/messages/:messageId/reactions
Success: 200 COM-SUC-005
Body: {"emoji":"..."}

One reaction per caller per message. emoji is 1..32 characters.

Allowed glyphs for an insert or a replacement:
👍 👎 ❤️ 🔥 🥰 👏 😁 🤔 🤯 😱 😢 🎉 🤩 🙏
The red heart is U+2764 followed by U+FE0F. A bare U+2764 is rejected.

The same glyph as the caller's current reaction removes it, including a glyph
that is no longer on the allow-list. A different allowed glyph replaces it.
Any other glyph on insert or replace is HTTP 400 VAL-ERR-001.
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

trim() {
  printf '%s' "$1" | xargs
}

trim_text() {
  printf '%s' "$1" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

if [[ $# -eq 1 ]]; then
  case "$1" in
    --help|-h)
      usage
      exit 0
      ;;
  esac
fi
[[ $# -eq 2 ]] || { usage >&2; exit 1; }
case "$1" in
  --help|-h)
    usage
    exit 0
    ;;
esac
MESSAGE_ID="$(trim "$1")"
EMOJI="$(trim_text "$2")"
[[ "$MESSAGE_ID" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]] || die "not a UUID: $MESSAGE_ID"
[[ -n "$EMOJI" ]] || die "emoji is required"
command -v jq >/dev/null 2>&1 || die "required command not found: jq"
jq -ne --arg emoji "$EMOJI" '($emoji | length) >= 1 and ($emoji | length) <= 32' >/dev/null \
  || die "emoji must be 1..32 characters"
resolve_auth
TMP_BODY="$(mktemp)"
cleanup() {
  [[ -n "${TMP_BODY:-}" && -f "$TMP_BODY" ]] && rm -f "$TMP_BODY"
}
trap cleanup EXIT
jq -cn --arg emoji "$EMOJI" '{emoji: $emoji}' > "$TMP_BODY"
bash "$AUTH_REQUEST_SCRIPT" POST "/api/communications/messages/${MESSAGE_ID}/reactions" \
  -H "Content-Type: application/json" \
  --data-binary "@${TMP_BODY}"
