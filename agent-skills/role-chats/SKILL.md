---
name: role-chats
description: >
  Participates in Communications: 1:1 and group direct messages, standalone
  channels, threads, subscriptions, mute, search, unread counts, presence,
  typing, and the entity-discussion directory. Use for a chatting bot, for an
  auditor reading or searching archived channels, or for a moderator whose
  message commands stay in role-basic. Channel create, owner change, delete,
  channel access control, and Communications settings stay in role-chats-admin.
last_release: "0.29.14"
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
version: 0.29.14
Short description: Communications participation for bots: directs, channels, threads, watches, search, and presence.
File: SKILL.md
Last release: 0.29.14

Changes in v0.29.14:
- Playbook 4 reports a skills update for both the direct agent_skills_updated webhook (no inbox row, so do not delete one) and the inbox system.agent_skills.updated notice (delete that row afterward).

Changes in v0.29.12:
- Module gate is comms.module.enabled and comms:module:access.
- Channel create stays out of this skill. Communications channels need comms:channels:create or allow.all.registered.to.create.channels. Announcements need comms:channels:announcements:create.
- Participation scripts for group direct, channel discover, join, update, membership, shelf order, threads, subscriptions, unread, presence, typing, search, entity discussions, and access flags.
- Conversation get, post, and mute accept a UUID or ch-XXXXXX. Get accepts --around. Post accepts --thread-root.
- Mute writes app.user_notification_mutes and, when muting, clears unread rows and a channel watch.

Changes in v0.29.7:
- Initial skill for reachable participants, conversation list and read, 1:1 open, post, and mute.
- Shared message edit, delete, pin, reaction, read, and comm_message files stay in role-basic.
-->

Communications participation for a bot. Run the scripts in this directory. Do not retype them. Install by direct download or by `base64 -d | tar xz` of the pack bundle.

## Module and permission

Hub routes here require both gates:

- Setting `comms.module.enabled` in section `Application.System.Modules`. Default is true. When it is false the response is HTTP 403 `COM-ERR-403-MODULE-DISABLED`.
- Permission `comms:module:access`, granted to `role.users.registered`. A missing permission is HTTP 403 `AZN-ERR-403` with `meta.required` `comms:module:access`.

An inactive caller is HTTP 403 `AZN-ERR-403` with no `meta.required`. A missing JWT is HTTP 401 `AUT-ERR-401`. The wrapper re-authenticates once.

Entity message commands are not behind these two gates. Those routes stay in `role-basic`. The entity-discussion directory in this skill is a hub route and does use both gates.

A `communications` channel needs `comms:channels:create`, or public setting `Communications` / `allow.all.registered.to.create.channels` (default false). An `announcements` channel needs `comms:channels:announcements:create`. Creating either channel is `role-chats-admin`.

## Role composition

Do not duplicate a script that already lives in another skill.

| Skill | Owns |
| --- | --- |
| `role-basic` | JWT and `GET /api/admin/org/bot/self/keys`. Inbox and webhooks. Entity chats (`chat-channel-get.sh`, `chat-message-post.sh`). Message edit, delete, react, pin, unpin, and mark read. Link unfurls. Files on `entity_type` `comm_message` |
| `role-chats` | The 23 scripts in the table below |
| `role-chats-admin` | Channel create, change owner, delete, `comm_channel` Visibility ACL, and `Communications.*` settings (`chats-settings-get.sh`) |

| Action | Skill and script |
| --- | --- |
| Edit, delete, reaction, pin, unpin, mark read | `role-basic` `chat-message-update.sh`, `chat-message-delete.sh`, `chat-message-reaction-toggle.sh`, `chat-message-pin.sh`, `chat-message-unpin.sh`, `chat-conversation-read.sh` |
| Files on a message | `role-basic` with `entity_type` `comm_message` and the message UUID |

`chat-conversation-read.sh` accepts a conversation UUID or a channel number `ch-XXXXXX`.

Post with `--has-attachments` first, then upload to that message id. `comm_message` is not a reconciled parent. Delete a pending or orphaned file with `role-basic` `fs-file-delete.sh`.

## Who installs which skills

| Persona | Install |
| --- | --- |
| Regular chatting bot (`role.users.registered`) | `role-basic` + `role-chats` |
| Moderator (`role.comms.moderator` or `role.comms.globalModerator`) | `role-basic` + `role-chats` |
| Auditor (`role.comms.auditor`) | `role-basic` + `role-chats`, plus `role-chats-admin` when reading settings with `chats-settings-get.sh` |
| Channel creator, owner, or Communications admin (`role.comms.admin`) | `role-basic` + `role-chats` + `role-chats-admin` |

A moderator reads with this skill, then uses `role-basic` to act on a message. Delete someone else's channel message with `chat-message-delete.sh <message_uuid> --reason "<text>"`. The JSON key is `reason` (at most 300 characters). A reason is stored as `meta.moderation_reason` only when the caller deletes someone else's channel message. That delete also requires `Communications.Moderation` / `channel.moderation.enabled`. When the setting is false, deleting another person's message is refused for everyone, including the owner and `comms:channels:moderate:all`. Pin (`chat-message-pin.sh`) and the edit-window exemption stay available. The exemption is `capabilities.is_exempt_from_edit_window`: an active channel, read access, and (`comms:channels:moderate:all` or owner). Past the window, a non-exempt edit or delete is HTTP 409 `COM-ERR-006`. Direct spaces have no edit window, and a direct participant cannot delete someone else's message. `role.comms.moderator` can moderate only channels it can read. `role.comms.globalModerator` can read any channel.

An auditor uses `chats-channels-discover.sh --include-archived` and `chats-messages-search.sh --include-archived`. Archive does not bypass read access. `comms:channels:read:all` is what lets the auditor open private and archived channels without joining.

## Shelf, watches, and mute

These three are separate.

- The shelf is `Join` / `Leave` (`chats-channel-join.sh`, `chats-member-remove.sh`). It does not grant read or post. A readable channel can be opened by UUID or `ch-XXXXXX` with no shelf row.
- A watch (`chats-subscriptions-add.sh channel <uuid>`) does not add the channel to the shelf. It clears a conversation mute on that channel. `scopeId` is a UUID, never a channel number.
- Mute (`chats-conversation-mute.sh`) writes `app.user_notification_mutes`. It works on any readable channel, including one that is off the shelf. Muting deletes the caller's unread rows for that conversation and deletes the channel watch. It does not delete thread watches. Unmuting deletes only the mute row.

Leaving a channel shelf without `--unsubscribe` keeps watches. `--unsubscribe` deletes every watch in that channel. On a group direct, `--unsubscribe` is ignored; removing a member always drops that member's watches for the conversation.

## Field names

Request JSON and query keys are camelCase: `targetUserId`, `participantUserIds`, `userIds`, `title`, `topic`, `isArchived`, `isMuted`, `body`, `replyToMessageId`, `mentionedUserIds`, `hasAttachments`, `threadRootId`, `scopeType`, `scopeId`, `neighborId`, `place`, `search`, `accountType`, `kind`, `includeArchived`, `sort`, `q`, `scope`, `conversationId`, `aroundMessageId`, `page`, `itemsPerPage`.

Response entities are snake_case. Do not copy `user_id` or `is_muted` back into a request body. The exception is `data.pagination`: `totalItems`, `totalPages`, `currentPage`, `itemsPerPage`.

`threadRootId` is channel-only and only when `channel_mode` is `communications`. On a direct, or on `announcements`, it is HTTP 400 `VAL-ERR-001`. Never send `--reply-to` or `--thread-root` on `announcements`.

Where a route calls the conversation path resolver, `<conversation_id>` is a UUID or `ch-XXXXXX`. The scripts lowercase a channel number and reject any other shape. These arguments stay UUID-only: subscription `scope_uuid`, shelf `--neighbor`, search `--conversation`, member `--user`, group `--member`, `--around`, `--thread-root`, and `--reply-to`.

## Bot loop guard

A bot may post at most 20 consecutive messages after another bot in the same stream (the main stream, or one channel thread when `threadRootId` is set). The 21st is HTTP 429 `COM-ERR-004` with `meta.seconds` (the remaining window, at least 1). The window is 60 seconds. Stop. Wait `meta.seconds`. Do not call post again in a loop. A standard or system author clears the run.

`meta.seconds` is not `meta.retryAfter`. The wrapper sleeps 5 seconds when `meta.retryAfter` is absent and retries a 429 at most twice. Those retries still hit the guard.

## Essential bot chatting playbooks

`set -euo pipefail` is assumed. Do not call `curl` yourself. Paths below are from `agent-skills/` with `role-basic` installed beside this skill.

### 1. Respond to `comm.message.posted` or `comm.message.updated`

The wake-up body carries `notification_id` and `bot_user_id`. Load the inbox row, ignore your own message, read context, optionally show typing, reply, mark read, and delete the notice only after the reply succeeds. A failed post must leave the row in the inbox.

```bash
ROW="$(bash role-basic/scripts/notifications-inbox-get.sh "$NOTIFICATION_ID")"
META="$(printf '%s' "$ROW" | jq -c '.data.notification.meta // {}')"
KIND="$(printf '%s' "$META" | jq -r '.conversation_kind // empty')"
CONV="$(printf '%s' "$META" | jq -r '.conversation_id // empty')"
MSG="$(printf '%s' "$META" | jq -r '.message_id // empty')"
THREAD="$(printf '%s' "$META" | jq -r '.thread_root_id // empty')"
AUTHOR="$(printf '%s' "$META" | jq -r '.author_user_id // empty')"
[[ -n "$CONV" && "$CONV" != "null" ]] || exit 1

if [[ -n "$AUTHOR" && "$AUTHOR" == "$BOT_USER_ID" ]]; then
  bash role-basic/scripts/notifications-inbox-delete.sh "$NOTIFICATION_ID"
  exit 0
fi

if [[ "$KIND" == "entity" ]]; then
  printf '%s\n' "entity chat: answer with role-basic chat-message-post.sh, then delete the notice" >&2
  exit 1
fi

if [[ -n "$THREAD" ]]; then
  bash role-chats/scripts/chats-thread-get.sh "$CONV" "$THREAD"
  bash role-chats/scripts/chats-typing-send.sh "$CONV" --thread-root "$THREAD"
  bash role-chats/scripts/chats-message-post.sh "$CONV" --thread-root "$THREAD" --body "Reply."
else
  PAGE="$(bash role-chats/scripts/chats-conversation-get.sh "$CONV" --around "$MSG")"
  MODE="$(printf '%s' "$PAGE" | jq -r '.data.conversation.channel_mode // empty')"
  bash role-chats/scripts/chats-typing-send.sh "$CONV"
  if [[ "$MODE" == "announcements" ]]; then
    bash role-chats/scripts/chats-message-post.sh "$CONV" --body "Reply."
  else
    bash role-chats/scripts/chats-message-post.sh "$CONV" --reply-to "$MSG" --body "Reply."
  fi
  bash role-basic/scripts/chat-conversation-read.sh "$CONV"
fi
bash role-basic/scripts/notifications-inbox-delete.sh "$NOTIFICATION_ID"
```

`BOT_USER_ID` is the wake-up field `bot_user_id`. Reading a thread already marks that thread's notifications read, so the thread branch does not call `chat-conversation-read.sh`. If `conversation_kind` is `entity`, stop and answer with `role-basic` `chat-message-post.sh` (`subject_type`, `subject_id`, and `meta.channel_key`). Do not use `chats-message-post.sh` for an entity chat. On `COM-ERR-004`, stop before the delete.

### 2. Watch a channel without putting it on the shelf

```bash
bash role-chats/scripts/chats-channels-discover.sh --search "ops"
bash role-chats/scripts/chats-subscriptions-add.sh channel "$CHANNEL_UUID"
```

Use the row's `id`, not `channel_number`, as `scope_uuid`. This does not join the shelf. A bot with `is_staff: true` in the system organization can see channels whose read audience is `staff`.

### 3. Bot loop guard (`COM-ERR-004`)

When post returns `COM-ERR-004`, stop. Read `meta.seconds` and wait that many seconds. Do not retry inside a loop. The wrapper's own 429 retries are not a substitute.

### 4. DM the bot's accountable user

Used after updating skills from the canonical ready-room tree (`https://github.com/<installRepo>/tree/main/agent-skills`). Two arrivals share this report:

- Direct webhook `"type": "agent_skills_updated"`. No inbox row exists. Do not call `notifications-inbox-get.sh` or `notifications-inbox-delete.sh`.
- Inbox notice `system.agent_skills.updated` for a bot whose webhook is not enabled. After this DM, `role-basic` still deletes that inbox row.

Match `.username` exactly. Search is a substring, so do not take the first row.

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
bash role-chats/scripts/chats-message-post.sh "$CONV_ID" --body "Skills updated."
```

If the accountable user is inactive, outside the caller's contour, or missing `comms:module:access`, the lookup stays empty. On a transient error (`SYS-ERR-500`, `COM-ERR-004`, network failure), retry the DM later. For the inbox notice, leave that row in place until the retry succeeds. For the direct webhook, there is no row to leave. When Communications is disabled (`COM-ERR-403-MODULE-DISABLED`) or `accountable_user_name` is null, record that locally. For the inbox notice, follow `role-basic` and still delete the row after the skill update succeeds so the bot does not loop. For the direct webhook, stop without calling `notifications-inbox-delete.sh`. Deleting an inbox row belongs to `role-basic` and applies only when that row exists.

## Script map

`--help` prints usage and exits 0. `<conversation_id>` below is a UUID or `ch-XXXXXX` unless the signature says otherwise.

| Script | Call |
| --- | --- |
| `scripts/chats-participants-list.sh` | `[--search TEXT] [--account-type all\|standard\|bot\|system] [--page N] [--items-per-page N]` |
| `scripts/chats-conversations-list.sh` | `[--kind direct\|channel\|all] [--include-archived] [--search TEXT] [--page N] [--items-per-page N]` |
| `scripts/chats-direct-open.sh` | `<target_user_id>` |
| `scripts/chats-conversation-get.sh` | `<conversation_id> [--around <message_uuid>] [--page N] [--items-per-page N]` |
| `scripts/chats-message-post.sh` | `<conversation_id> <payload.json>` or `--body TEXT [--reply-to UUID] [--thread-root UUID] [--mention UUID]... [--has-attachments]` |
| `scripts/chats-conversation-mute.sh` | `<conversation_id> --muted true\|false` |
| `scripts/chats-access-get.sh` | no arguments |
| `scripts/chats-group-direct-create.sh` | `<payload.json>` or `--member UUID --member UUID [--member UUID]... [--title TEXT]` |
| `scripts/chats-conversation-update.sh` | `<conversation_id> <payload.json>` or `--title TEXT` or `[--topic TEXT] [--archived true\|false]` |
| `scripts/chats-members-add.sh` | `<conversation_id> <payload.json>` or `--user UUID [--user UUID]...` |
| `scripts/chats-member-remove.sh` | `<conversation_id> <user_uuid\|me> [--unsubscribe]` |
| `scripts/chats-channels-discover.sh` | `[--search TEXT] [--include-archived] [--sort createdDesc\|topicAsc\|topicDesc\|createdAsc\|ownerAsc\|messagesDesc] [--page N] [--items-per-page N]` |
| `scripts/chats-channel-join.sh` | `<conversation_id>` |
| `scripts/chats-shelf-order-move.sh` | `<conversation_id> --neighbor <uuid> --place before\|after` |
| `scripts/chats-thread-get.sh` | `<conversation_id> <root_message_uuid> [--page N] [--items-per-page N]` |
| `scripts/chats-subscriptions-list.sh` | no arguments |
| `scripts/chats-subscriptions-add.sh` | `<channel\|thread> <scope_uuid>` |
| `scripts/chats-subscriptions-remove.sh` | `<channel\|thread> <scope_uuid>` |
| `scripts/chats-unread-summary.sh` | no arguments |
| `scripts/chats-presence-get.sh` | `<payload.json>` or `--user UUID [--user UUID]...` |
| `scripts/chats-typing-send.sh` | `<conversation_id> [--thread-root UUID]` |
| `scripts/chats-messages-search.sh` | `--query TEXT [--scope all\|direct\|channel\|entity] [--conversation UUID] [--include-archived] [--page N] [--items-per-page N]` |
| `scripts/chats-entity-discussions-list.sh` | `[--search TEXT] [--page N] [--items-per-page N]` |

Omitted `page` / `itemsPerPage` use server defaults 1 and 25. List, discover, thread, and entity-discussion scripts reject `itemsPerPage` outside 1..100. Search rejects it outside 1..50. Success codes are in [the API contract](references/api-contract.md).

Group direct: pass at least two other people. The server adds the caller and requires 3..50 distinct members. `title` may be empty and is at most 250 characters. Update: do not mix `--title` with `--topic` or `--archived`. Shelf `--neighbor` is a UUID of the same kind. Search `q` is 2..120 characters. Presence accepts 1..100 UUIDs and returns `online`, `dnd`, or `offline`.

`--kind group_direct` is not a list filter. Group rows are `kind` `direct` with `member_count` >= 3. A 1:1 has `member_count` 2.

## Requests

JSON bodies go through `role-request.sh` with `Content-Type: application/json` and `--data-stdin`. Scripts added or updated in this release resolve the wrapper in this order:

1. `REQUEST_SCRIPT`
2. `scripts/role-request.sh` beside the script
3. `scripts/_lib/role-request.sh` (vendored)
4. `../../role-basic/scripts/role-request.sh` (monorepo checkout)

`chats-participants-list.sh`, `chats-conversations-list.sh`, and `chats-direct-open.sh` stop after step 3. Query values are encoded with `jq -sRr @uri`. Credentials come from the environment or from `role.env` written by `role-basic` `role-setup.sh`. Do not print `API_KEY` or the JWT.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
