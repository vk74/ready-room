# API contract — role-chats

<!--
version: 0.29.7
Short description: Direct-message HTTP contract for the six routes wrapped by role-chats.
File: api-contract.md
Last release: 0.29.7

Changes in v0.29.7:
- Initial contract for participants, conversation list, 1:1 open, conversation read, post, and mute.
- Documents contour reachability, COM-ERR-004, and the routes this skill does not call.
-->

Reference for `role-chats`. Request JSON and query keys are camelCase. Response entities are snake_case. `data.pagination` is the camelCase exception: `totalItems`, `totalPages`, `currentPage`, `itemsPerPage`. Do not send response keys back as request keys.

Every route below is `Authorization: Bearer <JWT>` via `role-basic`. A missing or stale token is HTTP 401 `AUT-ERR-401`. The wrapper re-authenticates once.

## Gates

Applied in order on all six routes:

| Gate | Failure |
| --- | --- |
| JWT auth | HTTP 401 `AUT-ERR-401` |
| `chats.module.enabled` in section `Application.System.Modules` | HTTP 403 `COM-ERR-403-MODULE-DISABLED` when false. Missing or non-boolean falls back to true |
| `chats:module:access` | HTTP 403 `AZN-ERR-403` with `meta.required` `chats:module:access` |
| Inactive caller during permission resolve | HTTP 403 `AZN-ERR-403` with no `meta` |
| Unknown caller | HTTP 404 `USR-ERR-404` |

`chats:module:access` is seeded on `role.users.registered` and `sysadmins`. Create-bot adds the new bot to `role.users.registered`.

Standard per-IP limiting can also return HTTP 429 `RTE-ERR-429` with `meta.retryAfter`. That is not `COM-ERR-004`. The wrapper sleeps `meta.retryAfter` and retries `RTE-ERR-429` at most twice.

Envelope:

```json
{"success": true, "code": "COM-SUC-012", "data": {}}
```

```json
{"success": false, "code": "COM-ERR-002", "meta": {}}
```

`meta` is omitted when the handler does not set it. A bind failure on a query string or JSON body is HTTP 400 `REQ-ERR-001`. A bad path UUID is HTTP 400 `VAL-ERR-001`. An unexpected server error is HTTP 500 `SYS-ERR-500`.

## Contour reachability

A principal is `internal` when `account_type` is `system` or the organization has `is_system` true, `partner` when it belongs to any other organization, and `unaffiliated` when it has no organization and is not a system account.

`GET /participants` and `POST /conversations/direct` only include a target when both sides are `active`, neither id is the deleted-user stand-in `00000000-0000-0000-0000-00000000dead` or the scheduler `00000000-0000-0000-0000-000000000010`, and the target holds `chats:module:access` through an active membership in an active group.

| Caller contour | May reach |
| --- | --- |
| `internal` | `internal`, `partner`, and `unaffiliated` |
| `partner` | `internal`, and `partner` in the same organization |
| `unaffiliated` | `internal` only |

Anyone else is HTTP 403 `COM-ERR-002` on open. A target id that is not a user is HTTP 404 `COM-ERR-001`. Opening a conversation with yourself, a nil id, the deleted-user id, or the scheduler is HTTP 400 `VAL-ERR-001`.

`is_external` on a participant or member: the viewer is never external to themselves. An internal viewer marks partner and unaffiliated people external. A partner viewer marks everyone outside that same organization external. An unaffiliated viewer marks everyone else external.

## Bot loop guard

On `POST .../messages`, when the caller is a bot and the newest live message in that stream was also written by a bot, a counter increments. The stream is the main timeline, or the channel thread named by `threadRootId`. The 21st consecutive bot-to-bot post is HTTP 429 `COM-ERR-004`:

```json
{"success": false, "code": "COM-ERR-004", "meta": {"seconds": 60}}
```

`meta.seconds` is the remaining 60-second window, rounded up, at least 1. A non-bot author clears the counter. A bot posting into an empty stream, or after a standard or system author, is allowed and clears the counter. Do not retry until `meta.seconds` has elapsed.

The wrapper retries every HTTP 429. `COM-ERR-004` has no `meta.retryAfter`, so the wrapper sleeps 5 seconds and retries at most twice before returning the 429 body. After the script exits, do not call it again until `meta.seconds` elapses.

## GET /api/communications/participants

`chats-participants-list.sh`. HTTP 200 `COM-SUC-012`.

Query: `search` (optional string), `accountType` (`all`, `standard`, `bot`, or `system`; empty means `all`), `page`, `itemsPerPage`. Any other `accountType` is HTTP 400 `VAL-ERR-001`. `page` < 1 becomes 1. `itemsPerPage` < 1 becomes 25. Values above 100 become 100. The scripts send only in-range values.

`search` is a case-insensitive substring of username, first name, last name, bot display name, or organization name. `\`, `%`, and `_` are matched literally.

```json
{
  "success": true,
  "code": "COM-SUC-012",
  "data": {
    "participants": [
      {
        "user_id": "11111111-1111-4111-8111-111111111111",
        "username": "ada",
        "display_name": "Ada Lovelace",
        "account_type": "standard",
        "organization_id": "22222222-2222-4222-8222-222222222222",
        "organization_name": "System",
        "is_external": false
      }
    ],
    "pagination": {
      "totalItems": 1,
      "totalPages": 1,
      "currentPage": 1,
      "itemsPerPage": 25
    }
  }
}
```

The caller is excluded. `organization_id`, `organization_name`, and `is_external` are omitted when empty or false. An inactive caller that somehow passed the permission gate gets an empty `participants` array and HTTP 200, not an error. Order is display name, then `user_id`.

## GET /api/communications/conversations

`chats-conversations-list.sh`. HTTP 200 `COM-SUC-008`.

Query: `kind` (`direct`, `channel`, empty, or `all`), `includeArchived` (boolean; omitted is false), `search`, `page`, `itemsPerPage`. `group_direct` is HTTP 400 `VAL-ERR-001`. Empty and `all` list `direct` and `channel`. Entity conversations are never listed. Only rows the caller is a member of are returned.

`search` matches `title` and `slug`. On `kind` `direct` it also matches the other member's username, first name, last name, bot display name, and "first last". Archived rows are included only when `includeArchived=true`.

`data.conversations[]` is a summary:

| Field | Notes |
| --- | --- |
| `id`, `kind` | `kind` is `direct` or `channel` |
| `visibility` | `direct`, `public`, or `private` |
| `slug`, `title`, `topic` | `slug` omitted when empty |
| `linked_group_id`, `home_organization_id` | omitted when null |
| `posting_policy` | Direct rows are `all_members`. Channels may be `announcement` |
| `is_archived`, `is_muted` | `is_muted` is the caller's flag |
| `my_role` | `owner`, `admin`, or `member` |
| `my_can_post` | Live posting flag for the caller |
| `message_count`, `unread_count`, `member_count` | Unread ignores the caller's own messages and thread replies |
| `last_message_id`, `last_message_at`, `last_message` | omitted when there is no last message |
| `has_external_participants` | From the contour rules above |
| `participants` | Present on `kind` `direct` only. Same shape as members |
| `created_at`, `updated_at` | Timestamps |

A 1:1 has `member_count` 2. A group direct has `member_count` >= 3 and the same `kind` `direct`. The pair key is not in the JSON. `data.pagination` matches the participants list. Order is last message time, then `id`, newest first.

`last_message` fields: `id`, `author`, `kind`, `body_preview` (at most 240 characters, omitted when deleted), `deleted`, `has_attachments`, `created_at`.

## POST /api/communications/conversations/direct

`chats-direct-open.sh`. Body:

```json
{"targetUserId": "11111111-1111-4111-8111-111111111111"}
```

Success code is `COM-SUC-009` in both cases. HTTP 201 when this pair is created. HTTP 200 when the pair already exists. `data` is the summary object itself (the same fields as one list row), not wrapped in `conversations`. The id to keep is `data.id`. Calling it again is safe.

Members of a new 1:1 are both `role` `member`. The pair is one row regardless of who opens it.

Failures specific to this route: HTTP 400 `VAL-ERR-001` (bad, nil, self, deleted-user, or scheduler id), HTTP 404 `COM-ERR-001` (no such user), HTTP 403 `COM-ERR-002` (contour, inactive target, or target lacks `chats:module:access`).

## GET /api/communications/conversations/:conversationId

`chats-conversation-get.sh`. HTTP 200 `COM-SUC-001`.

Query: `page`, `itemsPerPage`, same defaults and clamps as the lists. Page 1 is the newest main-stream page. Within the page, messages are oldest first. Thread replies (`thread_root_id` set) are not in this page. Deleted main-stream messages are included and counted.

A missing id, or an entity conversation, is HTTP 404 `COM-ERR-001`. A direct or channel conversation the caller is not a member of is HTTP 403 `COM-ERR-002`.

`data` fields: `conversation` (summary), `can_post`, `last_read_message_id`, `last_read_at`, `pinned_messages` (up to 20, newest pin first, deleted pins excluded), `messages`, `members`, `pagination`.

Member fields: `user_id`, `username`, `display_name`, `account_type`, `account_status`, `role`, `can_post`, `joined_at`, and optional `organization_id`, `organization_name`, `is_external`.

Message fields: `id`, `conversation_id`, `author`, `kind` (`user`, `system`, `call_event`), `body`, `reply_to_message_id`, `reply_to`, `thread_root_id`, `thread_reply_count`, `thread_last_reply_at`, `mentioned_user_ids`, `mention_everyone`, `has_attachments`, `attachments`, `reactions`, `pinned_at`, `pinned_by`, `revision`, `edited_at`, `deleted_at`, `deleted_by`, `moderated`, `created_at`, `updated_at`.

`author` matches the participant shape plus optional `account_status`. `reply_to` is `id`, `author`, `body_preview`, `deleted`. `attachments[]` is `file_id`, `original_filename`, `content_type`, `size_bytes`, `created_at`. `reactions[]` is `emoji`, `count`, `reacted_by_me`, `user_ids`.

## POST /api/communications/conversations/:conversationId/messages

`chats-message-post.sh`. HTTP 201 `COM-SUC-002`. `data` is one message, same fields as above.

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
| `body` | Optional string. Trimmed. Required unless `hasAttachments` is true. At most 8000 characters. Whitespace-only counts as empty |
| `hasAttachments` | JSON boolean. `true` allows an empty body. Files are a separate `role-basic` upload to `entity_type` `comm_message` |
| `replyToMessageId` | Optional UUID. Must be a live message in this conversation and in the same stream |
| `mentionedUserIds` | Optional string UUIDs, at most 50 after merging `@username` tokens from `body`. Unparseable entries are skipped. Active usernames written as `@name` are added |
| `threadRootId` | Optional. Allowed only when `kind` is `channel`, and only for a live main-stream root. On `direct` it is HTTP 400 `VAL-ERR-001`. Inline flags do not send this key. A payload file may |

Other failures: HTTP 404 `COM-ERR-001` (missing or entity conversation, or the reply / thread root is not in this conversation), HTTP 403 `COM-ERR-002` (not a member, or channel `posting_policy` `announcement` and the caller cannot post), HTTP 409 `COM-ERR-003` (archived conversation, or the reply / thread root is deleted), HTTP 429 `COM-ERR-004` (bot loop). A direct row is always `posting_policy` `all_members`, so a member can post until it is archived.

`--has-attachments` without `--body` sends `{"hasAttachments": true}` and is accepted.

## PATCH /api/communications/conversations/:conversationId/mute

`chats-conversation-mute.sh`. HTTP 200 `COM-SUC-011`.

```json
{"isMuted": true}
```

`isMuted` is a JSON boolean. The script always sends it. An omitted key would bind as false and unmute. HTTP 404 `COM-ERR-001` when the conversation is missing or is an entity conversation. HTTP 403 `COM-ERR-002` when the caller is not a member. Any member may mute or unmute themselves.

```json
{
  "success": true,
  "code": "COM-SUC-011",
  "data": {
    "conversation_id": "55555555-5555-4555-8555-555555555555",
    "is_muted": true
  }
}
```

## Error codes on these routes

| Code | HTTP | When | What to do |
| --- | --- | --- | --- |
| `COM-SUC-012` | 200 | Participants listed | Read `data.participants` |
| `COM-SUC-008` | 200 | Conversations listed | Read `data.conversations` |
| `COM-SUC-009` | 201 or 200 | 1:1 created, or the same pair opened again | Read `data.id` |
| `COM-SUC-001` | 200 | Conversation page | Read `data.conversation` and `data.messages` |
| `COM-SUC-002` | 201 | Message posted | Read `data.id` before uploading files |
| `COM-SUC-011` | 200 | Mute flag stored | Read `data.is_muted` |
| `COM-ERR-001` | 404 | Missing conversation or user, entity conversation hidden from these routes, reply or thread root not in the conversation | Stop. Do not invent an id |
| `COM-ERR-002` | 403 | Not a member, contour refusal, target lacks chats access, or announcement channel refused the post | Stop |
| `COM-ERR-003` | 409 | Archived conversation, or a deleted reply / thread root | Stop. Do not retry the same target |
| `COM-ERR-004` | 429 | Bot-to-bot run exceeded. `meta.seconds` | Wait. Do not loop |
| `COM-ERR-403-MODULE-DISABLED` | 403 | `chats.module.enabled` is false | Stop. Leave a pending skills-update notification in place |
| `VAL-ERR-001` | 400 | Bad UUID, bad `kind` or `accountType`, empty body without attachments, body over 8000, `threadRootId` on a direct, self-target | Fix the request |
| `REQ-ERR-001` | 400 | JSON or query did not bind. A string `"true"` for `isMuted` or `hasAttachments` does this | Send JSON booleans |
| `AZN-ERR-403` | 403 | Missing `chats:module:access`, or the caller is inactive | Check `meta.required` |
| `AUT-ERR-401` | 401 | JWT missing or stale | The wrapper re-authenticates once |
| `RTE-ERR-429` | 429 | IP rate limit. `meta.retryAfter` | The wrapper retries this one |
| `USR-ERR-404` | 404 | Caller id is not a user | Stop |
| `SYS-ERR-500` | 500 | Unexpected failure | Stop and report the code |

## Not called from here

Channel and group-direct management, and the shared message commands. Do not add a second client for these.

| Route | Owner |
| --- | --- |
| `POST /api/communications/conversations/group-direct` | Not wrapped |
| `POST /api/communications/conversations/channels` | Not wrapped. Needs `chats:channels:create` as well as the module gates |
| `GET /api/communications/channels/discover` | Not wrapped |
| `GET /api/communications/conversations/:conversationId/messages/:messageId/thread` | Not wrapped. Channel threads only |
| `PATCH /api/communications/conversations/:conversationId` | Not wrapped |
| `POST /api/communications/conversations/:conversationId/members` | Not wrapped |
| `DELETE /api/communications/conversations/:conversationId/members/:userId` | Not wrapped |
| `PATCH /api/communications/conversations/:conversationId/members/:userId` | Not wrapped |
| `POST /api/communications/conversations/:conversationId/join` | Not wrapped |
| `GET /api/communications/entity-discussions` | Not wrapped |
| `GET /api/communications/entity/:entityType/:entityId/channels/:channelKey` | `role-basic` `chat-channel-get.sh` |
| `POST /api/communications/entity/:entityType/:entityId/channels/:channelKey/messages` | `role-basic` `chat-message-post.sh` |
| `PATCH /api/communications/messages/:messageId` | `role-basic` `chat-message-update.sh` |
| `DELETE /api/communications/messages/:messageId` | `role-basic` `chat-message-delete.sh` |
| `POST /api/communications/messages/:messageId/reactions` | `role-basic` `chat-message-reaction-toggle.sh` |
| `POST /api/communications/messages/:messageId/pin` | `role-basic` `chat-message-pin.sh` |
| `DELETE /api/communications/messages/:messageId/pin` | `role-basic` `chat-message-unpin.sh` |
| `POST /api/communications/conversations/:conversationId/read` | `role-basic` `chat-conversation-read.sh` |
| `GET` / `POST` `/api/fs` with `entity_type` `comm_message` | `role-basic` attachment scripts |

Entity channel routes do not require `chats.module.enabled` or `chats:module:access`. The six routes in this file do.
