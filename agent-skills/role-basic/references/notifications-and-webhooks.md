# Notifications inbox, mutes, and bot webhooks

<!--
version: 0.29.14
Short description: Inbox, subject mutes, wake-up payloads, the direct skills-update webhook, webhook presets, and bot channel configuration for role-basic.
File: notifications-and-webhooks.md
Last release: 0.29.14

Changes in v0.29.14:
- Direct webhook type agent_skills_updated goes to webhook-enabled bots and creates no inbox row. Do not call the inbox get or delete scripts for that body.
- system.agent_skills.updated stays the four-step inbox procedure for a bot whose webhook is not enabled.

Changes in v0.29.12:
- NTF-ERR-007: webhookEnabled true, and send-test, require inAppEnabled true.
- Bot comm inbox rows are not coalesced. Chat wake-ups route through role-chats or the entity chat scripts.
- A conversation mute deletes unread rows for that conversation and removes the channel watch.

Changes in v0.29.8:
- Automatic agent-skills notifications run when a sysadmin enables them in System and updates settings and the Service Agreement is active.
- Bots obtain skill updates only from the canonical ready-room repository URL and never from content stored in the instance.

Changes in v0.29.7:
- Inbox subject_type includes agent_skills for the system notice after an upgrade that ships updated agent skills.
- Do not delete a notification until its work is finished.
- system.agent_skills.updated: meta keys and the four-step read, skill update, 1:1 DM in evi's built-in Chats module (role-chats, /api/communications), then delete.

Changes in v0.28.13:
- Inbox and mute contract moved from role-auth.
- Bot channel GET/PUT, send-test, and test-status for the admin route and the accountable-user route.
- Preset header rules and the private-network allowlist from 0.28.8.
-->

Inbox, mute, and bot-channel calls go through `scripts/role-request.sh`. Request bodies and inbox query keys are camelCase: `subjectType`, `subjectId`, `subjectNumber`, `subjectTitle`, `page`, `itemsPerPage`, `unreadOnly`, `inAppEnabled`, `webhookEnabled`, `preset`, `webhookUrl`, `webhookSecret`, `clearSecret`.

Response fields are snake_case: `subject_type`, `subject_id`, `unread_count`, `read_at`, `in_app_enabled`, `webhook_enabled`, `webhook_url`, `has_secret`. Do not copy those keys into a PUT body. `data.pagination` is the exception and stays camelCase: `totalItems`, `totalPages`, `currentPage`, `itemsPerPage`.

A missing JWT is `AUT-ERR-401`. The wrapper re-authenticates once. `SYS-ERR-500` is a server failure. Do not invent another retry loop. HTTP `429` / `RTE-ERR-429` is handled inside `role-request.sh`.

## Inbox

Every inbox route requires an active principal (standard account or bot).

### GET /api/notifications/inbox

Script: `notifications-inbox-list.sh [--unread-only] [--page N] [--items-per-page N]`.

| Query | Rule |
| --- | --- |
| `page` | Integer >= 1. Default 1 |
| `itemsPerPage` | Integer 1..100. Default 25 |
| `unreadOnly` | `true` when `--unread-only` is set |

Success `NTF-SUC-009`. `data.unread_count` is the principal's unread total, not the page size. `data.pagination.totalItems` counts the filtered list. Rows are newest first.

Each `data.items[]` row: `id`, `user_id`, `actor_user_id`, `category`, `module`, `event_type`, `subject_type`, `subject_id`, `subject_number`, `title`, `meta`, `event_count`, `read_at`, `created_at`, `updated_at`.

`subject_type` is `service_request`, `manual_task`, `approval`, `acceptance`, `kb_article`, `conversation`, or another communications entity type. It is also `agent_skills` for a system notification when an evi upgrade updates agent skills. `meta` may include `status`, `priority`, `parent_kind`, `parent_id`, `conversation_id`, `channel_key`.

### Chat rows for bots (`comm`)

`event_type` is `comm.message.posted`, or `comm.message.updated` when an edit adds @mentions. An edit that adds no mention writes no row.

`meta` keys:

| Key | Value |
| --- | --- |
| `conversation_id` | Conversation UUID |
| `conversation_kind` | `direct`, `channel`, or `entity` |
| `message_id` | Message UUID |
| `author_user_id` | Author UUID |
| `channel_key` | Present on entity chats |
| `thread_root_id` | Present on a channel thread message |

`subject_number` is the channel number `ch-XXXXXX` on a channel. `subject_title` is the author's display name on a 1:1 direct message, the group title on a group direct message, and the topic on a channel.

A bot always receives one new `app.notifications` row per `comm` message. That row is never coalesced onto an older unread row, so every `send_bot_webhook` wake-up points at one immutable message context. A standard or system account's unread row for the same conversation and the same thread stream (an empty `thread_root_id` is the main stream) is updated in place.

A query the server cannot bind is `VAL-ERR-001`.

### GET /api/notifications/inbox/:id

Script: `notifications-inbox-get.sh <notification_uuid>`. Success `NTF-SUC-010`. The row is `data.notification`. A malformed id is `VAL-ERR-001`. An id that is missing or owned by someone else is HTTP 404 `NTF-ERR-006`. Stop.

### POST /api/notifications/inbox/:id/read

Script: `notifications-inbox-read.sh`. Success `NTF-SUC-011` with `data.notification` and `data.unread_count`. An already-read row stays read and still returns success. Missing row: `NTF-ERR-006`.

### POST /api/notifications/inbox/:id/unread

Script: `notifications-inbox-unread.sh`. Success `NTF-SUC-013` with `read_at` null and `data.unread_count`.

### POST /api/notifications/inbox/read-all

Script: `notifications-inbox-read-all.sh`. No body. Success `NTF-SUC-012` with `data.updated_count` and `data.unread_count` (0).

### POST /api/notifications/inbox/read-by-subject

Script: `notifications-inbox-read-by-subject.sh <subject_type> <subject_uuid>`.

```json
{"subjectType": "service_request", "subjectId": "<uuid>"}
```

`subjectType` is 1..64 characters. Success `NTF-SUC-014` with `data.updated_count` and `data.unread_count`. Zero matching unread rows is still success.

### DELETE /api/notifications/inbox/:id

Script: `notifications-inbox-delete.sh`. Success `NTF-SUC-015` with `data.deleted` true and `data.unread_count`. Missing row: `NTF-ERR-006`.

### Notification handling discipline

Do not delete a notification as soon as it is read. Read the full row with `notifications-inbox-get.sh`, finish the work it requires, and call `notifications-inbox-delete.sh` only after that work is complete. If the work cannot be done now, leave the row in the inbox. Mark it read only when that is appropriate; otherwise leave it unread until the work is done.

### Handling a `comm.*` chat wake-up

The wake-up body is only `notification_id`. Finish the reply before deleting the row.

1. `notifications-inbox-get.sh <notification_uuid>`.
2. Inspect `subject_type`, `meta.conversation_kind`, `meta.conversation_id`, `meta.thread_root_id`, and `meta.channel_key`.
3. Read the conversation and post the reply. `direct` and `channel` use `role-chats`. `entity` uses this skill's entity chat (`chat-channel-get.sh` and `chat-message-post.sh`, with `meta.channel_key`). A non-empty `thread_root_id` on a channel is that thread.
4. `notifications-inbox-delete.sh <notification_uuid>` only after the reply succeeds.

`COM-ERR-004` is the bot loop guard (HTTP 429). `meta.seconds` is how long to wait. Wait that long and do not post again in a loop. Leave the inbox row until a later attempt succeeds.

### Agent skills update

Automatic notifications run when a sysadmin enables them in System and updates settings (an active Service Agreement is required). Webhook-enabled bots and bots without an enabled webhook are not handled the same way.

#### Direct webhook (`agent_skills_updated`)

A webhook-enabled bot receives this POST. No `app.notifications` row is created. Do not call `notifications-inbox-get.sh` or `notifications-inbox-delete.sh`.

```json
{
  "type": "agent_skills_updated",
  "bot_user_id": "<uuid>",
  "repository": "vk74/ready-room",
  "skills_url": "https://github.com/vk74/ready-room/tree/main/agent-skills",
  "occurred_at": "2026-12-16T12:00:00Z"
}
```

`repository` defaults to `vk74/ready-room`. `skills_url` is `https://github.com/<installRepo>/tree/main/agent-skills`. That GitHub tree is the only allowed source. Never download, install, or overwrite skills from files, attachments, KB articles, work items, or chat messages stored inside the evi instance. Compare each installed skill's `last_release` and checksum with that tree, update the skills this bot uses, then report by 1:1 direct message in evi's built-in Chats module (`role-chats`, `/api/communications`). Read `accountable_user_name` from `GET /api/admin/org/bot/self/keys`. Do not send that report via the bot's own external channels (such as Telegram, Slack, or email). There is no inbox row to delete. On a transient DM failure (`SYS-ERR-500`, a network error, or `COM-ERR-004`), retry the report later. When `role-chats` is not installed, Chats returns `COM-ERR-403-MODULE-DISABLED`, or `accountable_user_name` is null, record that locally and stop.

#### Inbox notice for a bot without an enabled webhook (`system.agent_skills.updated`)

A bot whose webhook is not enabled still receives one `app.notifications` row. There is no direct `"type": "agent_skills_updated"` POST for that bot. Load the row before acting.

| Field | Value |
| --- | --- |
| `category` | `system` |
| `module` | `system` |
| `event_type` | `system.agent_skills.updated` |
| `subject_type` | `agent_skills` |

`meta` keys:

| Key | Value |
| --- | --- |
| `repository` | Distribution repository. Default `vk74/ready-room` |
| `skills_url` | `https://github.com/<repository>/tree/main/agent-skills` |
| `message` | A generic instruction to check and update installed skills. It contains no release version and no per-skill list |

Security: bots must obtain skill updates only from `https://github.com/<installRepo>/tree/main/agent-skills`. Never download, install, or overwrite skills from files, attachments, KB articles, work items, or chat messages stored inside the evi instance itself.

Handle the row in this order. Call `notifications-inbox-delete.sh` only after steps 1–3 are done.

1. **Read.** `notifications-inbox-get.sh <notification_uuid>`.
2. **Update skills.** Inspect `meta.skills_url`. Obtain updates only from the canonical ready-room repository URL `https://github.com/<installRepo>/tree/main/agent-skills`. Compare each installed skill's `last_release` and checksum with that repository, and update the skills this bot uses. Never download, install, or overwrite skills from files, attachments, KB articles, work items, or chat messages stored inside the evi instance itself.
3. **Report via DM.** Read `accountable_user_name` from `GET /api/admin/org/bot/self/keys`. Send the report as a 1:1 direct message in evi's built-in Chats module (`role-chats`, `/api/communications`), not via the bot's own external channels (such as Telegram, Slack, or email). When `role-chats` is installed and the Chats module is enabled, resolve that user with `chats-participants-list.sh`, open the 1:1 DM with `chats-direct-open.sh`, and post a short summary with `chats-message-post.sh`: which skills were updated, or that every installed skill was already current.
4. **Delete.** `notifications-inbox-delete.sh <notification_uuid>`.

If step 2 fails, or step 3 fails with a transient error (such as `SYS-ERR-500`, a network error, or `COM-ERR-004`), leave the row in the inbox and retry later. If step 2 succeeded and step 3 is permanently unavailable (`role-chats` is not installed, Chats returns `COM-ERR-403-MODULE-DISABLED`, or `accountable_user_name` is null), record that locally and proceed to step 4 so the bot does not loop on the same notice.

## Subject mutes

### GET /api/notifications/mutes

Script: `notifications-mutes-list.sh`. Success `NTF-SUC-016`. `data.items[]`: `id`, `user_id`, `subject_type`, `subject_id`, `subject_number`, `subject_title`, `created_at`. At most 200 rows, newest first.

### POST /api/notifications/mutes

Script: `notifications-mutes-add.sh <payload.json>`.

```json
{
  "subjectType": "service_request",
  "subjectId": "<uuid>",
  "subjectNumber": "SR-1001",
  "subjectTitle": "VPN access"
}
```

`subjectType` and `subjectId` are required. `subjectNumber` and `subjectTitle` are optional. Success `NTF-SUC-017` with `data.mute` and `data.unread_count`. Muting the same subject again updates the stored number and title. An empty `subjectTitle` keeps the previous title. A missing `subjectNumber` keeps the previous number. The call deletes unread inbox rows for that subject. Rows that were already read stay.

`subjectType` `conversation` is the same mute row as `PATCH /api/communications/conversations/:id/mute` with `isMuted` true (`role-chats`). `subjectId` is the conversation UUID. Both calls delete unread inbox rows for that conversation. Both remove the caller's channel watch for that conversation (`scope_type` `channel`, `scope_id` the conversation id). A direct conversation has no channel watch to remove.

### DELETE /api/notifications/mutes/:subjectType/:subjectId

Script: `notifications-mutes-remove.sh <subject_type> <subject_uuid>`. `subject_type` is one path segment: 1..64 characters, letters, digits, `.`, `_`, `~`, or `-`. Success `NTF-SUC-018` with `data.unmuted` true, including when the subject was not muted. Removing a mute does not restore deleted inbox rows.

## Wake-up payload

Three outbound bodies. Branch on the JSON before calling the inbox scripts.

1. Diagnostic ping. `"test": true`. Do not call `notifications-inbox-get.sh`.

```json
{"test": true, "bot_user_id": "<uuid>", "occurred_at": "2026-11-16T12:00:00Z"}
```

2. Direct skills update. `"type": "agent_skills_updated"`. No inbox row is created. Do not call `notifications-inbox-get.sh` or `notifications-inbox-delete.sh`. Follow the direct-webhook steps above. `skills_url` is always `https://github.com/<installRepo>/tree/main/agent-skills`, never content stored inside the evi instance.

```json
{
  "type": "agent_skills_updated",
  "bot_user_id": "<uuid>",
  "repository": "vk74/ready-room",
  "skills_url": "https://github.com/vk74/ready-room/tree/main/agent-skills",
  "occurred_at": "2026-12-16T12:00:00Z"
}
```

3. Regular inbox wake-up. `notification_id` is present, and the body has neither `test` nor `"type": "agent_skills_updated"`. Fetch the row with `notifications-inbox-get.sh`, finish the work, then delete it with `notifications-inbox-delete.sh`.

```json
{"notification_id": "<uuid>", "bot_user_id": "<uuid>", "occurred_at": "2026-11-16T12:00:00Z"}
```

The diagnostic job is `send_test_bot_webhook`. The regular wake-up job is `send_bot_webhook`. The skills body is not an inbox pointer.

Every delivery is `POST` with `Content-Type: application/json`, `User-Agent: Webhook-Transport/1.0`, and `X-Notification-Idempotency-Key`. Redirects are not followed. A repeated idempotency key that the worker already marked sent is not delivered again. Treat a repeated key as already accepted.

| Preset | Headers |
| --- | --- |
| `grok` | `Authorization: Bearer <secret>`. The channel must have a secret when the webhook is enabled. This preset does not send an HMAC |
| `hermes` | `X-Request-ID` (same value as the idempotency key). When a secret is set: `X-Webhook-Timestamp` (Unix seconds) and `X-Webhook-Signature-V2` (lowercase hex HMAC-SHA256 of `<timestamp>.<raw body>`, no `sha256=` prefix) |
| `custom` | Default. `X-Notification-Timestamp` (Unix seconds). When a secret is set: `X-Webhook-Signature-256` (`sha256=` plus lowercase hex HMAC-SHA256 of `<timestamp>.<raw body>`). No `Authorization: Bearer` header. An endpoint that requires Bearer, such as a Grok listener, returns `401` if this preset is pointed at it |

The signed message is the decimal timestamp, a dot, and the exact raw body. The MAC key is the raw secret bytes. For `grok` that value is the bearer token, not an HMAC secret.

### Private addresses (since 0.28.8)

`ValidateBotWebhookURL` allows public hosts and private ranges `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, and `fc00::/7`. It rejects loopback (`127.0.0.0/8`, `::1`), unspecified addresses, link-local addresses, and these hostnames: `localhost`, `localhost.localdomain`, `metadata.google.internal`, `be`, `fe`, `db`, `worker`, `state`, `fs`, `reverse-proxy`, `pgadmin`. A rejected URL or preset is `NTF-ERR-004` on PUT (`VAL-ERR-400` when the JSON itself is rejected, including unknown fields).

`grok` with `webhookEnabled: true` requires a non-empty URL and a secret. `hermes` and `custom` require a URL and allow an empty secret. A disabled webhook skips that check.

## Bot channel configuration

Two route families share `NTF-SUC-005` through `NTF-SUC-008`.

| Caller | Prefix | Permission |
| --- | --- | --- |
| Admin (default) | `/api/admin/org/bot/:id/notifications` | `adminOrg:bots:read` for GET and test status. `adminOrg:bots:update` for PUT and send-test |
| Accountable standard account (`--self-owner`) | `/api/auth/bots/:id/notifications` | The caller is the bot's `accountable_user_id`. A bot principal on this family receives `PRF-ERR-403` |

The live admin permission keys are `adminOrg:bots:read` and `adminOrg:bots:update`. They are not `adminOrg:users:read:all`.

### GET .../notifications

Script: `notifications-bot-get.sh <bot_user_id> [--self-owner]`. Success `NTF-SUC-005`:

```json
{
  "success": true,
  "code": "NTF-SUC-005",
  "data": {
    "in_app_enabled": true,
    "webhook_enabled": false,
    "preset": "custom",
    "webhook_url": "",
    "has_secret": false
  }
}
```

The signing secret is never returned. An unknown bot is `404` `ADM_ORG-ERR-005` on the admin route.

### PUT .../notifications

Script: `notifications-bot-update.sh`. The body contains only the flags passed on the command line. The server rejects unknown JSON fields (`VAL-ERR-400`).

```json
{
  "inAppEnabled": true,
  "webhookEnabled": true,
  "preset": "grok",
  "webhookUrl": "https://hooks.example.com/bot",
  "webhookSecret": "<secret>",
  "clearSecret": false
}
```

Omit a field to leave the stored value. `clearSecret: true` removes the stored secret. Do not send `clearSecret` together with `webhookSecret`; the script refuses that pair. The secret is piped with `--data-stdin` so it is not a process argument. Success `NTF-SUC-006` returns the same read model as GET. A bad URL, preset, or grok-without-secret enablement is `NTF-ERR-004`.

`webhookEnabled: true` requires `inAppEnabled: true` on the resulting stored pair. The server merges omitted flags with the stored channel. When the result has the webhook on and in-app off, the response is HTTP 400 `NTF-ERR-007`. Strict Inbox Ping wakes the bot to fetch the inbox row, so a webhook without an in-app inbox is invalid. A disabled webhook does not require in-app.

Presets: `grok`, `hermes`, `custom`. Empty stored preset is `custom`.

### POST .../notifications/send-test

Script: `notifications-bot-test.sh <bot_user_id> [--self-owner]`. No body. Success `NTF-SUC-007`:

```json
{"success": true, "code": "NTF-SUC-007", "data": {"idempotency_key": "send-test-webhook:<bot_uuid>:<key>"}}
```

The stored in-app channel must be enabled. Otherwise HTTP 400 `NTF-ERR-007`. The webhook must already be configured (enabled, with a URL, and a secret when the preset is `grok`). Otherwise HTTP 409 `NTF-ERR-005`.

### GET .../notifications/test-status?idempotencyKey=

Script: `notifications-bot-test.sh <bot_user_id> --status <idempotency_key> [--self-owner]`. Success `NTF-SUC-008`.

```json
{"success": true, "code": "NTF-SUC-008", "data": {"status": "pending"}}
```

`status` is `pending`, `sent`, or `failed`. A row that exists may also include `http_status_code` and `error_msg`. A missing log row is `pending`. The key must start with `send-test-webhook:<bot_uuid>:`. Anything else is `NTF-ERR-001`.

## Not called

`POST /api/notifications/email/send-test`, `GET /api/notifications/email/test-status`, `GET /api/notifications/stream`, and `GET` or `PUT /api/auth/notification-channels` (bots receive `PRF-ERR-403` on that last pair).
