# API contract — role-chats

<!--
version: 0.29.12
Short description: HTTP contract for the 23 Communications routes wrapped by role-chats.
File: api-contract.md
Last release: 0.29.12

Changes in v0.29.12:
- Module gate is comms.module.enabled and comms:module:access. Channel create needs comms:channels:create or allow.all.registered.to.create.channels. Announcements need comms:channels:announcements:create.
- Channel summaries use channel_number, channel_mode, topic, owner_user_id, owner_username, is_member, and capabilities. :conversationId accepts a UUID or ch-XXXXXX.
- Contract covers group direct, channel discover, join, update, membership, shelf order, threads, subscriptions, unread, presence, typing, search, entity discussions, and access flags.
- Mute is app.user_notification_mutes. A channel watch does not write a shelf row. Shelf leave keeps watches unless unsubscribe=true.

Changes in v0.29.7:
- Initial contract for participants, conversation list, 1:1 open, conversation read, post, and mute.
- Documents contour reachability, COM-ERR-004, and the routes this skill does not call.
-->

Reference for `role-chats`. Request JSON and query keys are camelCase. Response entities are snake_case. `data.pagination` is the camelCase exception: `totalItems`, `totalPages`, `currentPage`, `itemsPerPage`. Do not send response keys back as request keys.

Every route below is `Authorization: Bearer <JWT>` via `role-basic`. A missing or stale token is HTTP 401 `AUT-ERR-401`. The wrapper re-authenticates once.

## Gates

Applied in order on all 23 routes:

| Gate | Failure |
| --- | --- |
| JWT auth | HTTP 401 `AUT-ERR-401` |
| `comms.module.enabled` in section `Application.System.Modules` | HTTP 403 `COM-ERR-403-MODULE-DISABLED` when false. Missing or non-boolean falls back to true |
| `comms:module:access` | HTTP 403 `AZN-ERR-403` with `meta.required` `comms:module:access` |
| Inactive caller during permission resolve | HTTP 403 `AZN-ERR-403` with no `meta` |
| Unknown caller | HTTP 404 `USR-ERR-404` |

Presence, typing, and message search also require an active user. That check is already covered by the rows above.

`comms:module:access` is seeded on `role.users.registered`. Create-bot adds the new bot to that role. From this module, `role.users.registered` does not hold `comms:channels:create`.

Standard per-IP limiting can also return HTTP 429 `RTE-ERR-429` with `meta.retryAfter`. That is not `COM-ERR-004`. The wrapper sleeps `meta.retryAfter` and retries `RTE-ERR-429` at most twice.

Envelope:

```json
{"success": true, "code": "COM-SUC-012", "data": {}}
```

```json
{"success": false, "code": "COM-ERR-002", "meta": {}}
```

`meta` is omitted when the handler does not set it. A bind failure on a query string or JSON body is HTTP 400 `REQ-ERR-001`. A string `"true"` where a JSON boolean is required does this (`isMuted`, `hasAttachments`, `isArchived`). An unexpected server error is HTTP 500 `SYS-ERR-500`.

## Conversation reference

On every route whose handler calls `pathConversationID`, `:conversationId` is a UUID or a channel number. The channel number is `ch-` plus 6 base36 characters (`^ch-[0-9a-z]{6}$` after trim and lowercase). Anything else is HTTP 400 `VAL-ERR-001`. An unknown channel number is HTTP 404 `COM-ERR-001`. A nil UUID is HTTP 400 `VAL-ERR-001`.

The scripts accept either form, lowercase a channel number, reject every other shape, and URL-encode the path segment.

These values are UUID-only. A channel number is HTTP 400 `VAL-ERR-001`:

| Place | Key |
| --- | --- |
| Subscription add body and delete path | `scopeId` / `:scopeId` |
| Shelf move body | `neighborId` |
| Message search query | `conversationId` |
| Presence and member-add bodies | `userIds` |
| Group-direct body | `participantUserIds` |
| Post and typing | `threadRootId`, `replyToMessageId` |
| Conversation read query | `aroundMessageId` is parsed as a UUID. An unparseable value is ignored and the requested page is kept. The script rejects it locally |

`data.conversation_id` and `data.id` in responses are always the conversation UUID, even when the request used `ch-XXXXXX`.

## Shelf, watches, and mute

Three separate stores:

| Store | What it is | What it is not |
| --- | --- | --- |
| `app.comm_conversation_members` | Personal shelf, read cursor, `shelf_order` | Not read access, not post access, not mute |
| `app.comm_subscriptions` | `scope_type` `channel` (`scope_id` = conversation UUID) or `thread` (`scope_id` = root message UUID) | Not a shelf row |
| `app.user_notification_mutes` | `subject_type` `conversation` | Not a column on the membership row |

- Opening a readable channel does not require a shelf row.
- `POST /subscriptions` with `scopeType` `channel` does not insert a shelf row. It deletes a conversation mute on that channel when one exists.
- `POST .../join` inserts a shelf row with `last_read_at = NOW()` and `shelf_order` one below the caller's minimum channel order. It does not create a watch. An existing row is left unchanged.
- `DELETE .../members/:userId` on a channel removes only the caller's shelf row. Watches stay unless `unsubscribe=true` (also accepted as `1`). That flag deletes every subscription for the caller in that conversation, channel and thread. Another user's id on a channel is HTTP 409 `COM-ERR-003`. The channel owner id is not changed.
- On a group direct, member remove ignores `unsubscribe` and always deletes that member's subscriptions for the conversation.
- Muting inserts or updates `app.user_notification_mutes`, deletes the caller's unread notification rows for that conversation, and, for a channel, deletes the channel watch (`scope_type` `channel` only, not thread watches). Unmuting deletes only the mute row. It does not restore a watch.
- A direct mute requires membership. A channel mute requires read access and does not require a shelf row.
- Unread summary counts shelf rows only: non-archived, not muted, top-level messages by someone else, and drops channel rows that fail read access.

## Contour reachability

A principal is `internal` when `account_type` is `system` or the organization has `is_system` true, `partner` when it belongs to any other organization, and `unaffiliated` when it has no organization and is not a system account.

`GET /participants`, `POST /conversations/direct`, and `POST /conversations/group-direct` only include a target when both sides are `active`, neither id is the deleted-user stand-in `00000000-0000-0000-0000-00000000dead` or the scheduler `00000000-0000-0000-0000-000000000010`, and the target holds `comms:module:access`.

| Caller contour | May reach |
| --- | --- |
| `internal` | `internal`, `partner`, and `unaffiliated` |
| `partner` | `internal`, and `partner` in the same organization |
| `unaffiliated` | `internal` only |

Anyone else is HTTP 403 `COM-ERR-002` on open or group create. A target id that is not a user is HTTP 404 `COM-ERR-001`. Opening a conversation with yourself, a nil id, the deleted-user id, or the scheduler is HTTP 400 `VAL-ERR-001`.

`is_external` on a participant or member: the viewer is never external to themselves. An internal viewer marks partner and unaffiliated people external. A partner viewer marks everyone outside that same organization external. An unaffiliated viewer marks everyone else external.

A bot with `is_staff: true` in the system organization is internal and is staff. Channel read audience `staff` includes that bot. `is_staff` is not a contour.

## Bot loop guard

On `POST .../messages`, when the caller is a bot and the newest live message in that stream was also written by a bot, a counter increments. The stream is the main timeline, or the channel thread named by `threadRootId`. The 21st consecutive bot-to-bot post is HTTP 429 `COM-ERR-004`:

```json
{"success": false, "code": "COM-ERR-004", "meta": {"seconds": 60}}
```

`meta.seconds` is the remaining 60-second window, rounded up, at least 1. A non-bot author clears the counter. A bot posting into an empty stream, or after a standard or system author, is allowed and clears the counter. Do not retry until `meta.seconds` has elapsed.

The wrapper retries every HTTP 429. `COM-ERR-004` has no `meta.retryAfter`, so the wrapper sleeps 5 seconds and retries at most twice before returning the 429 body. After the script exits, do not call it again until `meta.seconds` elapses.

## Shared shapes

Pagination, when present:

```json
{"totalItems": 1, "totalPages": 1, "currentPage": 1, "itemsPerPage": 25}
```

`page` < 1 becomes 1. `itemsPerPage` < 1 becomes 25. Values above 100 become 100, except message search, which caps at 50. The scripts send only in-range values.

Participant: `user_id`, `username`, `display_name`, `account_type`, and optional `organization_id`, `organization_name`, `is_external`.

Member adds `account_status`, `role`, `can_post`, `joined_at`.

Message: `id`, `conversation_id`, `author`, `kind` (`user`, `system`, `call_event`), `body`, `reply_to_message_id`, `reply_to`, `thread_root_id`, `thread_reply_count`, `thread_last_reply_at`, `mentioned_user_ids`, `mention_everyone`, `has_attachments`, `attachments`, `reactions`, `pinned_at`, `pinned_by`, `revision`, `edited_at`, `deleted_at`, `deleted_by`, `moderated`, `created_at`, `updated_at`.

`author` matches the participant shape plus optional `account_status`. `reply_to` is `id`, `author`, `body_preview`, `deleted`. `attachments[]` is `file_id`, `original_filename`, `content_type`, `size_bytes`, `created_at`. `reactions[]` is `emoji`, `count`, `reacted_by_me`, `user_ids`.

Conversation summary (`kind` `direct` or `channel`):

| Field | Notes |
| --- | --- |
| `id`, `kind` | |
| `title` | Group-direct label. Empty string on a channel |
| `topic` | Channel topic. Empty on a direct |
| `channel_number` | `ch-` plus 6 base36 characters. Omitted on a direct |
| `channel_mode` | `communications` or `announcements`. Omitted on a direct |
| `owner_user_id`, `owner_username`, `owner_account_type`, `owner_display_name` | Channel owner. Omitted when absent |
| `shelf_order` | Caller's shelf position. 0 when the caller has no shelf row |
| `is_member` | Shelf membership |
| `capabilities` | Channel only. `can_post`, `can_react`, `can_moderate_messages`, `can_pin`, `can_manage_channel`, `can_manage_access`, `can_customize_access`, `can_change_owner`, `can_delete`, `is_exempt_from_edit_window` |
| `is_archived`, `is_muted`, `is_subscribed` | `is_muted` is the unified mute row. `is_subscribed` is a channel watch |
| `my_role`, `my_can_post` | Empty role when the caller is not on the shelf |
| `message_count`, `unread_count`, `member_count` | Unread ignores the caller's own messages and thread replies |
| `last_message_id`, `last_message_at`, `last_message` | Omitted when there is no last message |
| `has_external_participants` | Contour rules above |
| `participants` | `kind` `direct` only |
| `created_by`, `created_at`, `updated_at` | |

`last_message`: `id`, `author`, `kind`, `body_preview` (at most 240 characters), `deleted`, `has_attachments`, `created_at`. A 1:1 has `member_count` 2. A group direct has `member_count` >= 3 and `kind` `direct`. The pair key is not in the JSON.

## GET /api/communications/participants

`chats-participants-list.sh`. HTTP 200 `COM-SUC-012`.

Query: `search`, `accountType` (`all`, `standard`, `bot`, `system`; empty means `all`), `page`, `itemsPerPage`. Any other `accountType` is HTTP 400 `VAL-ERR-001`.

`search` is a case-insensitive substring of username, first name, last name, bot display name, or organization name. `\`, `%`, and `_` are matched literally.

`data.participants` uses the participant shape. `data.pagination` as above. The caller is excluded. Order is display name, then `user_id`. An inactive caller that passed the permission gate gets an empty array and HTTP 200.

## GET /api/communications/conversations

`chats-conversations-list.sh`. HTTP 200 `COM-SUC-008`.

Query: `kind` (`direct`, `channel`, empty, or `all`), `includeArchived` (omitted is false), `search`, `page`, `itemsPerPage`. `group_direct` is HTTP 400 `VAL-ERR-001`. Empty and `all` list `direct` and `channel`. Entity conversations are never listed. The SQL joins the caller's shelf, then drops channel rows that fail read access.

`search` matches `title`, `topic`, and `channel_number`. On `kind` `direct` it also matches the other member's username, first name, last name, bot display name, and "first last". Order is `COALESCE(last_message_at, created_at) DESC`, then `id DESC`. That is not `shelf_order`. `data.conversations` is the summary list. `data.pagination` as above.

## POST /api/communications/conversations/direct

`chats-direct-open.sh`. Body `{"targetUserId":"<uuid>"}`.

Success code `COM-SUC-009`. HTTP 201 when this pair is created. HTTP 200 when the pair already exists. `data` is one summary. The id to keep is `data.id`. Members of a new 1:1 are both `role` `member`.

Failures: HTTP 400 `VAL-ERR-001` (bad, nil, self, deleted-user, or scheduler id), HTTP 404 `COM-ERR-001` (no such user), HTTP 403 `COM-ERR-002` (contour, inactive target, or target lacks `comms:module:access`).

## POST /api/communications/conversations/group-direct

`chats-group-direct-create.sh`. HTTP 201 `COM-SUC-009`. `data` is one summary.

```json
{"participantUserIds": ["11111111-1111-4111-8111-111111111111", "22222222-2222-4222-8222-222222222222"], "title": "Ops"}
```

The server adds the caller and dedupes. Distinct members including the caller must be 3..50. Fewer or more is HTTP 400 `VAL-ERR-001`. `title` is trimmed, may be empty, and must be at most 250 characters. The caller is `role` `owner`. Other members are `role` `member`. There is no pair key. Contour failures match the 1:1 route.

## GET /api/communications/access

`chats-access-get.sh`. HTTP 200 `COM-SUC-023`. `data` is the flags themselves:

```json
{"can_create_channel": false, "can_create_announcement_channel": false, "can_customize_channel_access": false}
```

No query and no body. Creating a channel is not this route.

## GET /api/communications/conversations/:conversationId

`chats-conversation-get.sh`. HTTP 200 `COM-SUC-001`.

Query: `page`, `itemsPerPage`, optional `aroundMessageId`. Page 1 is the newest main-stream page. Within the page, messages are oldest first. Thread replies are not in this page. Deleted main-stream messages are included.

`aroundMessageId`, when it names a live or deleted top-level message in this conversation, replaces `page` with the page that contains it. A missing or non-top-level id keeps the requested page and still returns the conversation.

A missing id, an unknown channel number, or an entity conversation is HTTP 404 `COM-ERR-001`. A direct the caller is not a member of is HTTP 403 `COM-ERR-002`. A channel the caller cannot read is HTTP 403 `COM-ERR-002`. Shelf membership is not required for a readable channel.

`data.conversation` is a summary. Also `can_post`, `can_react`, `last_read_message_id`, `last_read_at`, `pinned_messages` (up to 20, newest pin first, deleted pins excluded), `messages`, `members`, `pagination`.

## POST /api/communications/conversations/:conversationId/messages

`chats-message-post.sh`. HTTP 201 `COM-SUC-002`. `data` is one message.

```json
{
  "body": "Skills updated.",
  "replyToMessageId": "33333333-3333-4333-8333-333333333333",
  "mentionedUserIds": ["11111111-1111-4111-8111-111111111111"],
  "hasAttachments": false,
  "threadRootId": "44444444-4444-4444-8444-444444444444"
}
```

| Key | Rule |
| --- | --- |
| `body` | Trimmed. Required unless `hasAttachments` is true. At most 8000 characters. Whitespace-only counts as empty |
| `hasAttachments` | JSON boolean. `true` allows an empty body. Files are a separate `role-basic` upload to `entity_type` `comm_message` |
| `replyToMessageId` | Optional UUID. Must be a live message in this conversation and in the same stream |
| `mentionedUserIds` | Optional UUIDs, at most 50 after merging `@username` tokens from `body` |
| `threadRootId` | Optional. Only when `kind` is `channel` and `channel_mode` is `communications`, and only for a live main-stream root |

Other failures: HTTP 404 `COM-ERR-001` (missing, entity, unknown channel number, or the reply / thread root is not in this conversation), HTTP 403 `COM-ERR-002` (not a direct member, or cannot post in the channel), HTTP 409 `COM-ERR-003` (archived, or the reply / thread root is deleted), HTTP 429 `COM-ERR-004`. A channel post needs an active channel and post access (`comms:channels:update:all`, the owner, or the authors ACL). `--has-attachments` without `--body` sends `{"hasAttachments": true}`.

## PATCH /api/communications/conversations/:conversationId

`chats-conversation-update.sh`. HTTP 200 `COM-SUC-010`. `data` is a summary.

Group direct, owner only: `{"title":"<text>"}`. `topic` or `isArchived` on a direct is HTTP 400 `VAL-ERR-001`. A 1:1 is HTTP 409 `COM-ERR-003`. A non-owner is HTTP 403 `COM-ERR-002`.

Channel, owner or `comms:channels:update:all`: `{"topic":"<text>"}` and/or `{"isArchived": true}`. `title` on a channel is HTTP 400 `VAL-ERR-001`. Sending none of `topic` and `isArchived` is HTTP 400 `VAL-ERR-001`. Topic is 1..100 characters after trim: letters, digits, a single space, and `- _ . , : ! ? ( ) / & + #`. No `..`. A duplicate topic is HTTP 409 `COM-ERR-005`. Changing the topic while the channel stays archived is HTTP 409 `COM-ERR-003`. Channel mode cannot be changed. A caller who cannot manage the channel is HTTP 403 `COM-ERR-002`.

The script rejects a body or a flag set that mixes `title` with `topic` / `isArchived`.

## POST /api/communications/conversations/:conversationId/members

`chats-members-add.sh`. HTTP 200 `COM-SUC-011`.

```json
{"userIds": ["11111111-1111-4111-8111-111111111111"]}
```

`data.conversation_id` and `data.members` (member shape). Group direct only. A channel is HTTP 409 `COM-ERR-003`. The caller is removed from the list. An empty list after that is HTTP 400 `VAL-ERR-001`. The owner adds members. On a 1:1, only `created_by` may add people; the pair key is cleared and that user becomes `owner`. Anyone else is HTTP 403 `COM-ERR-002`. Archived is HTTP 409 `COM-ERR-003`. More than 50 members is HTTP 400 `VAL-ERR-001`. Contour rules match group create.

## DELETE /api/communications/conversations/:conversationId/members/:userId

`chats-member-remove.sh`. HTTP 200 `COM-SUC-011`.

`:userId` is a UUID or `me` (the caller). `data.removed_user_id` and `data.conversation_id`.

Optional query `unsubscribe=true`. See the shelf section. A 1:1 is HTTP 409 `COM-ERR-003`. On a group direct, the caller may remove themselves. Removing someone else requires `owner`. When the last owner leaves, the earliest remaining member becomes owner. A missing member is HTTP 404 `COM-ERR-001`.

## PATCH /api/communications/conversations/:conversationId/mute

`chats-conversation-mute.sh`. HTTP 200 `COM-SUC-011`.

```json
{"isMuted": true}
```

`isMuted` is a JSON boolean. The script always sends it. An omitted key would bind as false and unmute.

```json
{"success": true, "code": "COM-SUC-011", "data": {"conversation_id": "55555555-5555-4555-8555-555555555555", "is_muted": true}}
```

HTTP 404 `COM-ERR-001` when the conversation is missing or is an entity conversation. HTTP 403 `COM-ERR-002` when a direct caller is not a member, or a channel caller cannot read it. See the shelf section for what muting deletes.

## GET /api/communications/channels/discover

`chats-channels-discover.sh`. HTTP 200 `COM-SUC-008`. `data.channels` and `data.pagination`.

Query: `search` (topic and `channel_number`), `includeArchived` (default false), `sort`, `page`, `itemsPerPage`.

`sort` allow-list, case-sensitive: empty and `createdDesc` (`created_at DESC`), `createdAsc`, `topicAsc`, `topicDesc`, `ownerAsc`, `messagesDesc`. Anything else is HTTP 400 `VAL-ERR-001`.

Each channel: `id`, `channel_number`, `channel_mode`, `topic`, `owner_user_id`, `owner_username`, `owner_display_name`, `is_archived`, `member_count`, `message_count`, `is_member`, `is_muted`, `is_subscribed`, `can_post`, `created_at`. Rows that fail read access are omitted. `includeArchived=true` includes archived channels the caller can read, including an auditor who has not joined. A bot with `is_staff: true` in the system organization sees audience `staff`.

## POST /api/communications/conversations/:conversationId/join

`chats-channel-join.sh`. HTTP 200 `COM-SUC-011`. No body. `data` is a summary.

Channel only. A direct is HTTP 409 `COM-ERR-003`. Archived is HTTP 409 `COM-ERR-003`. Cannot read is HTTP 403 `COM-ERR-002`. The shelf row uses `last_read_at = NOW()`. Joining twice is success and does not move `shelf_order`.

## PUT /api/communications/conversations/:conversationId/shelf-order

`chats-shelf-order-move.sh`. HTTP 200 `COM-SUC-026`.

```json
{"neighborId": "66666666-6666-4666-8666-666666666666", "place": "before"}
```

`neighborId` is a UUID. `place` is `before` or `after`. The neighbor must be on the caller's shelf and the same kind. A different kind is HTTP 404 `COM-ERR-001`. The same id as the conversation is HTTP 400 `VAL-ERR-001`. A missing shelf row is HTTP 404 `COM-ERR-001`.

`data.conversation_id`, `data.shelf_order`, `data.neighbor_id`, `data.neighbor_shelf_order`. A direct move also returns `data.orders`: `{conversation_id, shelf_order}` for every direct row whose order changed. A channel move omits `orders`. When the two orders differ, they swap and `place` is ignored. When they match, `before` sets the current row to neighbor-1 and `after` sets it to neighbor+1.

## GET /api/communications/conversations/:conversationId/messages/:messageId/thread

`chats-thread-get.sh`. HTTP 200 `COM-SUC-013`.

`:messageId` is a UUID of a top-level root. Query: `page`, `itemsPerPage`. Replies are oldest first.

`data.conversation_id`, `data.can_post`, `data.is_subscribed`, `data.root_message`, `data.replies`, `data.pagination`.

Allowed only when `kind` is `channel` and `channel_mode` is `communications`. A direct or a reply-shaped root is HTTP 400 `VAL-ERR-001`. `announcements` is HTTP 400 `VAL-ERR-001`. Missing conversation or root is HTTP 404 `COM-ERR-001`. Cannot read is HTTP 403 `COM-ERR-002`.

Reading a thread sets `read_at` on the caller's unread `module` `comm` notifications for that conversation whose `meta.thread_root_id` equals the root. That happens before the response is returned.

## GET /api/communications/subscriptions

`chats-subscriptions-list.sh`. HTTP 200 `COM-SUC-016`. `data.subscriptions`.

Each item: `id`, `scope_type`, `scope_id`, `conversation_id`, `title`, `created_at`. Channel title is the topic. Thread title is the root body, or the topic when the body is blank, truncated to 250 characters. Archived channels, deleted roots, non-top-level roots, announcements thread watches, and channels the caller can no longer read are omitted. Order is `created_at DESC`, then `id`.

## POST /api/communications/subscriptions

`chats-subscriptions-add.sh`. HTTP 200 `COM-SUC-017`.

```json
{"scopeType": "channel", "scopeId": "55555555-5555-4555-8555-555555555555"}
```

`scopeType` is `channel` or `thread`. `scopeId` is a UUID. `data.scope_type`, `data.scope_id`, `data.conversation_id`, `data.subscribed` true. Insert is idempotent.

`channel`: `scopeId` is the conversation id. Not a channel, or an entity/direct, is HTTP 400 `VAL-ERR-001`. Archived is HTTP 409 `COM-ERR-003`. Cannot read is HTTP 403 `COM-ERR-002`. Missing is HTTP 404 `COM-ERR-001`. Does not insert a shelf row. Deletes a conversation mute on that channel.

`thread`: `scopeId` is a live top-level root. Announcements is HTTP 400 `VAL-ERR-001`. The same archive, read, and not-found rules apply to the root's channel. A thread watch does not clear a mute.

## DELETE /api/communications/subscriptions/:scopeType/:scopeId

`chats-subscriptions-remove.sh`. HTTP 200 `COM-SUC-018`. `data.removed` is true even when no row existed. A bad `scopeType` or a non-UUID `scopeId` is HTTP 400 `VAL-ERR-001`. This does not remove a shelf row.

## GET /api/communications/unread-summary

`chats-unread-summary.sh`. HTTP 200 `COM-SUC-019`.

```json
{"unread_count": 3, "direct_unread": 1, "channel_unread": 2}
```

See the shelf section. `unread_count` is `direct_unread` + `channel_unread`.

## POST /api/communications/presence

`chats-presence-get.sh`. HTTP 200 `COM-SUC-020`.

```json
{"userIds": ["11111111-1111-4111-8111-111111111111"]}
```

1..100 ids before dedupe, and 1..100 after dedupe. Otherwise HTTP 400 `VAL-ERR-001`. A nil or unparseable id is HTTP 400 `VAL-ERR-001`.

`data.presence[]` is `{user_id, status}` in request order after dedupe. `status` is `online`, `dnd`, or `offline`. Anti-oracle: a principal the caller cannot see is `offline`. Visible means the caller, a shared direct or channel shelf row, or a target the caller could open a direct with (contour plus `comms:module:access`). `online` is a live notification stream. Online and in-app `paused` is `dnd`.

## POST /api/communications/conversations/:conversationId/typing

`chats-typing-send.sh`. HTTP 200 `COM-SUC-021`. Body `{}` or `{"threadRootId":"<uuid>"}`. `data.published` is a boolean.

`published` is false, still HTTP 200, when the 3-second lease is already held, Valkey is unavailable, there are no other members, or there are more than 200 other members. Do not retry immediately. The signal does not change unread state.

A channel requires post access and an active channel. A direct requires membership. Archived is HTTP 409 `COM-ERR-003`. Cannot post or not a member is HTTP 403 `COM-ERR-002`. `threadRootId` on a direct or on `announcements` is HTTP 400 `VAL-ERR-001`. A missing or deleted root is HTTP 404 `COM-ERR-001` or HTTP 409 `COM-ERR-003`.

## GET /api/communications/messages/search

`chats-messages-search.sh`. HTTP 200 `COM-SUC-022`. `data.results` and `data.pagination`.

Query: `q` (required, 2..120 characters after trim), `scope` (`all`, `direct`, `channel`, `entity`; empty means `all`), `conversationId` (optional UUID, not a channel number), `includeArchived`, `page`, `itemsPerPage` (cap 50). A bad `q`, `scope`, or `conversationId` is HTTP 400 `VAL-ERR-001`.

Direct hits require membership. Channel hits require read access, including channels not on the shelf. Entity hits come from registered providers. `includeArchived` does not bypass access. One name hit per readable conversation is added and dropped when that conversation already has a body hit. A name hit omits `message_id` when there is no message to open. The merged candidate window is at most 500 hits.

Hit fields: `message_id`, `conversation_id`, `conversation_kind`, `conversation_title`, `conversation_channel_number`, `conversation_channel_mode`, `entity_type`, `entity_id`, `channel_key`, `subject_number`, `subject_title`, `thread_root_id`, `author`, `body_preview`, `created_at`. Open a hub body hit with `aroundMessageId`. Open an entity hit with `role-basic` `chat-channel-get.sh`.

## GET /api/communications/entity-discussions

`chats-entity-discussions-list.sh`. HTTP 200 `COM-SUC-014`. `data.discussions` and `data.pagination`.

Query: `search`, `page`, `itemsPerPage`. This is the hub directory, not the shelf. Each row: `conversation_id`, `entity_type`, `entity_id`, `channel_key`, `subject_number`, `subject_title`, `status`, `message_count`, `unread_count`, `last_message_at`, `last_preview`, `can_post`. With one registered provider, that provider pages the request. With several, rows are merged by last message time and then paged. No providers returns an empty list and HTTP 200. Open a row with `role-basic` `chat-channel-get.sh`.

## Error codes on these routes

| Code | HTTP | When | What to do |
| --- | --- | --- | --- |
| `COM-SUC-001` | 200 | Conversation page | Read `data.conversation` and `data.messages` |
| `COM-SUC-002` | 201 | Message posted | Read `data.id` before uploading files |
| `COM-SUC-008` | 200 | Shelf list or discover | Shelf list uses `data.conversations`. Discover uses `data.channels` |
| `COM-SUC-009` | 201 or 200 | 1:1 created (201) or opened again (200). Group direct is always 201 | Read `data.id` |
| `COM-SUC-010` | 200 | Group title or channel topic / archive updated | Read `data` as a summary |
| `COM-SUC-011` | 200 | Mute, join, members added, or member removed | Read the `data` keys named on that route. Mute uses `is_muted`. Join returns a summary. Add returns `members`. Remove returns `removed_user_id` |
| `COM-SUC-012` | 200 | Participants listed | Read `data.participants` |
| `COM-SUC-013` | 200 | Thread page | Read `data.root_message` and `data.replies`. Thread notices were marked read |
| `COM-SUC-014` | 200 | Entity discussions listed | Read `data.discussions` |
| `COM-SUC-016` | 200 | Watches listed | Read `data.subscriptions` |
| `COM-SUC-017` | 200 | Watch added | Read `data.scope_id`. Shelf was not changed |
| `COM-SUC-018` | 200 | Watch removed, or it was already gone | Stop. `data.removed` is true |
| `COM-SUC-019` | 200 | Unread summary | Read `data.unread_count` |
| `COM-SUC-020` | 200 | Presence | Read `data.presence`. `offline` includes people the caller must not distinguish |
| `COM-SUC-021` | 200 | Typing accepted | Read `data.published`. False is not an error |
| `COM-SUC-022` | 200 | Search | Read `data.results` |
| `COM-SUC-023` | 200 | Access flags | Read `data.can_create_channel` and the two sibling flags |
| `COM-SUC-026` | 200 | Shelf order | Read `data.shelf_order` |
| `COM-ERR-001` | 404 | Missing conversation, user, channel number, thread root, or shelf neighbor | Stop. Do not invent an id |
| `COM-ERR-002` | 403 | Direct caller is not a member, channel read or post was refused, contour refusal, or target lacks `comms:module:access` | Stop |
| `COM-ERR-003` | 409 | Archived conversation, deleted reply or thread root, channel membership route, 1:1 mutation, or wrong kind | Stop. Do not retry the same target |
| `COM-ERR-004` | 429 | Bot-to-bot run exceeded. `meta.seconds` | Wait. Do not loop |
| `COM-ERR-005` | 409 | Channel topic already taken | Pick another topic |
| `COM-ERR-006` | 409 | Not returned by these 23 routes. `role-basic` edit or delete returns it when the channel or entity edit window has passed. Direct has no window | Stop. Do not retry the same edit |
| `COM-ERR-403-MODULE-DISABLED` | 403 | `comms.module.enabled` is false | Stop. Leave a pending skills-update notification in place |
| `VAL-ERR-001` | 400 | Bad UUID or channel number, bad enum, empty body without attachments, body over 8000, `threadRootId` or a reply on a direct or on `announcements`, self-target, bad group size, bad search `q`, bad shelf place | Fix the request |
| `REQ-ERR-001` | 400 | JSON or query did not bind | Send JSON booleans and the documented keys |
| `AZN-ERR-403` | 403 | Missing `comms:module:access`, or the caller is inactive | Check `meta.required` |
| `AUT-ERR-401` | 401 | JWT missing or stale | The wrapper re-authenticates once |
| `RTE-ERR-429` | 429 | IP rate limit. `meta.retryAfter` | The wrapper retries this one |
| `USR-ERR-404` | 404 | Caller id is not a user | Stop |
| `SYS-ERR-500` | 500 | Unexpected failure | Stop and report the code |

## Not called from here

Do not add a second client for these. Message commands and entity chats stay in `role-basic`. Channel administration stays in `role-chats-admin`.

| Route | Owner |
| --- | --- |
| `POST /api/communications/conversations/channels` | `role-chats-admin`. A `communications` channel needs `comms:channels:create`, or `Communications` / `allow.all.registered.to.create.channels` for `role.users.registered`. An `announcements` channel needs `comms:channels:announcements:create` |
| `POST /api/communications/conversations/:conversationId/change-owner` | `role-chats-admin`. Success `COM-SUC-024`. A new owner without `comms:module:access` is HTTP 400 `COM-ERR-400-OWNER-NO-ACCESS` |
| `DELETE /api/communications/conversations/:conversationId` | `role-chats-admin`. Success `COM-SUC-025`. Channel delete, not a shelf leave |
| `comm_channel` Visibility ACL | `role-chats-admin` |
| `Communications.*` settings, including `chats-settings-get.sh` | `role-chats-admin` |
| `GET /api/communications/entity/:entityType/:entityId/channels/:channelKey` | `role-basic` `chat-channel-get.sh` |
| `POST /api/communications/entity/:entityType/:entityId/channels/:channelKey/messages` | `role-basic` `chat-message-post.sh` |
| `PATCH /api/communications/messages/:messageId` | `role-basic` `chat-message-update.sh` |
| `DELETE /api/communications/messages/:messageId` | `role-basic` `chat-message-delete.sh`. Optional body `{"reason":"<text>"}` |
| `POST /api/communications/messages/:messageId/reactions` | `role-basic` `chat-message-reaction-toggle.sh` |
| `POST /api/communications/messages/:messageId/pin` | `role-basic` `chat-message-pin.sh` |
| `DELETE /api/communications/messages/:messageId/pin` | `role-basic` `chat-message-unpin.sh` |
| `POST /api/communications/conversations/:conversationId/read` | `role-basic` `chat-conversation-read.sh` (accepts UUID or `ch-XXXXXX`) |
| `POST /api/communications/link-unfurls` | `role-basic` |
| `GET` / `POST` `/api/fs` with `entity_type` `comm_message` | `role-basic` attachment scripts |

Entity channel routes do not require `comms.module.enabled` or `comms:module:access`. The 23 routes in this file do. `COM-SUC-003` through `COM-SUC-007` and `COM-SUC-015` belong to those `role-basic` routes. `COM-SUC-024` and `COM-SUC-025` belong to `role-chats-admin`.
