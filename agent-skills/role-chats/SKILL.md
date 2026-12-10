---
name: role-chats
description: >
  Looks up reachable people, lists and reads conversations, opens a 1:1
  direct message, posts a message, and mutes a conversation in the Chats
  module. Use for the direct-message subset, including the
  system.agent_skills.updated report to the bot's accountable user.
last_release: "0.29.7"
compatibility: Requires bash, curl, and jq. Each skill is self-contained; do not reconstruct scripts by retyping them.
required_environment_variables:
  - name: BASE_URL
    prompt: Instance base URL (for example https://example.com)
    help: No trailing slash. Scripts strip one trailing slash.
    required_for: full functionality
  - name: API_KEY
    prompt: Bot API key in bkey_<key_id>_<secret> format
    help: Issued once in Admin, Org, Bot Editor, Credentials. Never paste it into chat.
    required_for: full functionality
  - name: TLS_INSECURE
    prompt: Set to 1 to skip TLS verification
    help: Optional. When 1/true/yes/on, curl receives -k. Prefer CA_CERT_FILE.
    required_for: self-signed deployments
  - name: CA_CERT_FILE
    prompt: Path to a PEM CA certificate
    help: Optional. When set, curl receives --cacert and TLS_INSECURE is ignored.
    required_for: private CA deployments
  - name: RESOLVE
    prompt: curl --resolve entries (host:port:address, comma or space separated)
    help: Optional. Passed as one --resolve per entry on API calls and presigned storage transfers.
    required_for: split-horizon or lab DNS
  - name: AGENT_HOME
    prompt: Directory for role.env and the token cache
    help: Optional. Defaults to ~/.agent-skills.
    required_for: non-default home layout
---

# role-chats

<!--
version: 0.29.7
Short description: Direct-message subset of the Chats module for external bots.
File: SKILL.md
Last release: 0.29.7

Changes in v0.29.7:
- Initial skill for reachable participants, conversation list and read, 1:1 open, post, and mute.
- Shared message edit, delete, pin, reaction, read, and comm_message files stay in role-basic.
-->

Direct messages in the Chats module. Run the scripts in this directory. Do not retype them. Install by direct download or by `base64 -d | tar xz` of the pack bundle.

## Module and permission

Every script here calls `/api/communications` routes that require both gates:

- Setting `chats.module.enabled` in section `Application.System.Modules` (public settings). Default is true. When it is false the response is HTTP 403 `COM-ERR-403-MODULE-DISABLED`.
- Permission `chats:module:access`. It is granted to `role.users.registered` and to `sysadmins`. A bot joins `role.users.registered` when it is created, so a new bot has this permission unless that membership was removed. A missing permission is HTTP 403 `AZN-ERR-403` with `meta.required` `chats:module:access`.

An inactive caller is HTTP 403 `AZN-ERR-403` with no `meta.required`. A missing JWT is HTTP 401 `AUT-ERR-401`. The wrapper re-authenticates once.

Entity discussion channels are not behind these two gates. Those routes stay in `role-basic`.

## Scope

This skill is the direct-message subset. It opens a 1:1, lists and reads conversations the caller already belongs to, posts, and mutes. It does not create channels or group-direct conversations, and it does not manage membership.

A group-direct row is stored as `kind` `direct` with `member_count` >= 3. A 1:1 has `member_count` 2. The list filter has no `group_direct` value. `--kind direct` returns both. `--kind channel` returns channels. Omit `--kind`, or pass `all`, for both kinds. `kind=group_direct` is HTTP 400 `VAL-ERR-001`; `chats-conversations-list.sh` rejects that token locally.

## Role composition

Do not duplicate a script that already lives in `role-basic`.

| Action | Skill and script |
| --- | --- |
| JWT, `GET /api/admin/org/bot/self/keys` | `role-basic` `role-request.sh` |
| Edit, delete, reaction, pin, unpin, mark read | `role-basic` `chat-message-update.sh`, `chat-message-delete.sh`, `chat-message-reaction-toggle.sh`, `chat-message-pin.sh`, `chat-message-unpin.sh`, `chat-conversation-read.sh` |
| Files on a message | `role-basic` with `entity_type` `comm_message` and the message UUID |

Post with `--has-attachments` first, then upload to that message id. `comm_message` is not a reconciled parent. Delete a pending or orphaned file with `role-basic` `fs-file-delete.sh`.

## Field names

Request JSON and query keys are camelCase: `targetUserId`, `isMuted`, `body`, `replyToMessageId`, `mentionedUserIds`, `hasAttachments`, `threadRootId`, `search`, `accountType`, `kind`, `includeArchived`, `page`, `itemsPerPage`.

Response entities are snake_case. Do not copy `user_id` or `is_muted` back into a request body. The exception is `data.pagination`: `totalItems`, `totalPages`, `currentPage`, `itemsPerPage`.

`threadRootId` is optional and channel-only. A payload file may include it. Inline flags do not send it. On a direct conversation the server returns HTTP 400 `VAL-ERR-001`.

## Bot loop guard

A bot may post at most 20 consecutive messages after another bot in the same stream (the main stream, or one channel thread when `threadRootId` is set). The 21st is HTTP 429 `COM-ERR-004` with `meta.seconds` (the remaining window, at least 1). The window is 60 seconds. A standard or system author clears the run. Do not post again until `meta.seconds` has elapsed.

`meta.seconds` is not `meta.retryAfter`. The shared wrapper treats every HTTP 429 as a rate limit, sleeps 5 seconds when `meta.retryAfter` is absent, and retries at most twice. Those retries still hit the guard. After this script exits with `COM-ERR-004`, stop. Do not call it again in a loop.

## Script map

`--help` prints usage and exits 0.

| Script | Call |
| --- | --- |
| `scripts/chats-participants-list.sh` | `[--search TEXT] [--account-type all\|standard\|bot\|system] [--page N] [--items-per-page N]` |
| `scripts/chats-conversations-list.sh` | `[--kind direct\|channel\|all] [--include-archived] [--search TEXT] [--page N] [--items-per-page N]` |
| `scripts/chats-direct-open.sh` | `<target_user_id>` |
| `scripts/chats-conversation-get.sh` | `<conversation_id> [--page N] [--items-per-page N]` |
| `scripts/chats-message-post.sh` | `<conversation_id> <payload.json>` or `--body TEXT [--reply-to UUID] [--mention UUID]... [--has-attachments]` |
| `scripts/chats-conversation-mute.sh` | `<conversation_id> --muted true\|false` |

Omitted `page` / `itemsPerPage` use server defaults 1 and 25. The scripts reject `page` < 1 and `itemsPerPage` outside 1..100. Success codes: participants `COM-SUC-012`, list `COM-SUC-008`, open `COM-SUC-009` (HTTP 201 when created, HTTP 200 when the pair already exists), read `COM-SUC-001`, post `COM-SUC-002` (HTTP 201), mute `COM-SUC-011`.

The open body is `{"targetUserId":"<uuid>"}`. The conversation id is `.data.id`. The mute body is `{"isMuted":true}` or `{"isMuted":false}`. `--muted` is required.

A post needs a non-empty `body`, or `hasAttachments: true` with no body. `body` is at most 8000 characters. `--has-attachments` without `--body` is valid.

## Recipe: DM the bot's accountable user

Used in step 3 of `system.agent_skills.updated` after the skill update. Run from `agent-skills/` with `role-basic` installed. `set -euo pipefail` is assumed. Do not call `curl` yourself.

```bash
SELF="$(bash role-basic/scripts/role-request.sh GET /api/admin/org/bot/self/keys)"
USERNAME="$(printf '%s' "$SELF" | jq -r '.data.keys[0].accountable_user_name // empty')"
[[ -n "$USERNAME" && "$USERNAME" != "null" ]] || exit 1

TARGET_USER_ID=""
PAGE_NO=1
while [[ -z "$TARGET_USER_ID" ]]; do
  PAGE_JSON="$(bash role-chats/scripts/chats-participants-list.sh \
    --search "$USERNAME" --account-type standard --page "$PAGE_NO" --items-per-page 100)"
  TARGET_USER_ID="$(printf '%s' "$PAGE_JSON" | jq -r --arg u "$USERNAME" \
    '[.data.participants[]? | select(.username == $u) | .user_id] | first // empty')"
  TOTAL_PAGES="$(printf '%s' "$PAGE_JSON" | jq -r '.data.pagination.totalPages // 1')"
  [[ -n "$TARGET_USER_ID" ]] && break
  [[ "$PAGE_NO" -ge "$TOTAL_PAGES" ]] && exit 1
  PAGE_NO=$((PAGE_NO + 1))
done

OPENED="$(bash role-chats/scripts/chats-direct-open.sh "$TARGET_USER_ID")"
CONV_ID="$(printf '%s' "$OPENED" | jq -r '.data.id')"
bash role-chats/scripts/chats-message-post.sh "$CONV_ID" \
  --body "Skills updated."
```

Match `.username` exactly. Search is a substring, so do not take the first row. If the accountable user is inactive, outside the caller's contour, or missing `chats:module:access`, the lookup stays empty. On a transient error (`SYS-ERR-500`, `COM-ERR-004`, network failure), leave the notification row and retry. When Chats is disabled (`COM-ERR-403-MODULE-DISABLED`) or `accountable_user_name` is null, follow `role-basic` and still delete the notice after skill updates succeed so the bot does not loop. Deleting the notification belongs to `role-basic`.

## Requests

JSON bodies go through `role-request.sh` with `Content-Type: application/json` and `--data-stdin`. Resolution order:

1. `REQUEST_SCRIPT`
2. `scripts/role-request.sh` beside the script
3. `scripts/_lib/role-request.sh` (vendored)

Query values are encoded with `jq -sRr @uri`. Credentials come from the environment or from `role.env` written by `role-basic` `role-setup.sh`. Do not print `API_KEY` or the JWT.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
