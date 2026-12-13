# Communications and file attachments

<!--
version: 0.29.12
Short description: Entity discussion channels and the shared file API for role-basic, including comm_message, service_request_support, and file download.
File: communications-and-attachments.md
Last release: 0.29.12

Changes in v0.29.12:
- Reaction allow-list of 14 glyphs, one reaction per caller, and VAL-ERR-001.
- COM-ERR-006 edit window, optional delete reason, and ch-XXXXXX on conversation read.
- POST /api/communications/link-unfurls (chat-link-unfurls.sh, COM-SUC-015).

Changes in v0.28.18:
- Service-request chat read and post follow can_view_*_chat and can_post_*_chat. role.work.auditor can read both channels and cannot post.
- Chat playbook: read and paginate, mark read, post text or a reply with mentions, post an attachment, then react, pin, edit, and delete.
- service_request_support (quota module AdminApp.Services), requester-attachment reconcile, 4096-byte sniff plus ZIP and OLE containers, and the two-tier rule for committed files.
- Inline --body, --reply-to, --mention, and --has-attachments on chat-message-post.sh. chat-message-update.sh accepts --body and --mention. A payload file still works.
- Chat read and post follow the flags on the service-request capabilities object.
- Requester, support, manual-task, and acceptance reconcile rows name the add and remove helper scripts.

Changes in v0.28.13:
- Entity chat contract moved from role-communications.
- File contract moved from role-attachments, including GET /api/fs/:file_id (FILE-SUC-004) and comm_message since 0.28.5.
-->

Chat and `/api/fs` JSON calls go through `scripts/role-request.sh`. The presigned storage PUT (`fs-upload-put.sh`) and the optional byte download (`fs-file-get.sh --output`) call curl directly and do not send the JWT.

## Chat envelope

Success is HTTP 200, or 201 for a newly posted message:

```json
{"success": true, "code": "COM-SUC-001", "data": {}}
```

Failure has no `data`:

```json
{"success": false, "code": "COM-ERR-002"}
```

Request JSON and the channel query string are camelCase: `body`, `replyToMessageId`, `mentionedUserIds`, `hasAttachments`, `emoji`, `lastReadMessageId`, `reason`, `refs`, `language`, `page`, `itemsPerPage`.

Response JSON is snake_case. `data.pagination` stays camelCase. Timestamps are RFC3339. Empty lists are `[]`. Nullable fields are JSON `null`. `author` and `reply_to` are omitted when absent.

| Code | HTTP | When |
| --- | --- | --- |
| `COM-SUC-001` | 200 | Channel page. An empty channel is still success |
| `COM-SUC-002` | 201 | Message posted. `data` is one message |
| `COM-SUC-003` | 200 | Message updated |
| `COM-SUC-004` | 200 | Message soft-deleted. `data` is `{"id":"<uuid>"}` |
| `COM-SUC-005` | 200 | Reaction toggled. `data` is a reaction-group array |
| `COM-SUC-006` | 200 | Pin set or cleared |
| `COM-SUC-007` | 200 | Read cursor stored. `data` is `{"unread_count":0}` |
| `COM-SUC-015` | 200 | Link cards resolved. `data.cards` is an array |
| `COM-ERR-001` | 404 | Entity type is not registered, or the entity, message, conversation, reply, or read cursor id is missing |
| `COM-ERR-002` | 403 | The caller cannot read the channel, or cannot edit or delete that message |
| `COM-ERR-003` | 409 | The caller can read but the channel does not accept posts, the message is deleted, or the reply quotes a deleted message |
| `COM-ERR-006` | 409 | Edit or delete is outside `Communications.Moderation` `edit.window.minutes` |
| `VAL-ERR-001` | 400 | Bad UUID, empty or over-long path token, empty body without attachments, body over 8000 characters, more than 50 mentions, an update object that sets nothing, a disallowed reaction glyph, a delete reason over 300 characters, or more than 20 link refs |
| `REQ-ERR-001` | 400 | Query string or JSON could not be bound |
| `AUT-ERR-401` | 401 | Missing or invalid JWT, or the user is not active |
| `SYS-ERR-500` | 500 | Unexpected server failure |

`body` length is counted after trim, in Unicode code points.

## Service request channels

`entity_type` is `service_request`. `channel_key` is `requester` or `internal`.

Read and post follow the chat flags on the service-request `capabilities` object.

| Channel | Read | Post |
| --- | --- | --- |
| `requester` | `can_view_requester_chat` | `can_post_requester_chat` |
| `internal` | `can_view_internal_chat` | `can_post_internal_chat` |

`can_post_requester_chat` is false when status is `closed`, `cancelled`, or `failed`. Status `resolved` still allows a requester-channel post. `can_post_internal_chat` is not cleared by those statuses: a caller who holds `work:requests:chat_internal:post:all`, or who is a support actor with `work:module:access`, can still post on `internal` after the request is closed.

`role.work.auditor` holds `work:requests:chat_requester:read` and `work:requests:chat_internal:read`. An auditor can read both the `requester` channel and the `internal` channel. That role has neither post grant, so `can_post_requester_chat` and `can_post_internal_chat` stay false. An auditor cannot post in either channel.

The first post creates the conversation. A GET before that returns `conversation_id` null, `message_count` 0, and empty `messages`. `can_post` on that payload is the capability above. Trust `data.can_post`.

On `requester`, notifications go to the requester, `requested_for` when set, the watchers, and the assignee when set. On `internal`, they go to the assignee, or to the assigned group when nobody is assigned.

## GET channel

`GET /api/communications/entity/:entityType/:entityId/channels/:channelKey`

Script: `chat-channel-get.sh <entity_type> <entity_id> <channel_key> [--page N] [--items-per-page N]`.

`page` default 1. `itemsPerPage` default 25, capped at 100. Page 1 is the newest page. `messages` on that page is oldest-first. Deleted messages stay, with `body` `""` and `deleted_at` set. `pinned_messages` holds at most 20 non-deleted pins, newest pin first.

`data` includes `conversation_id`, `entity_type`, `entity_id`, `channel_key`, `can_post`, `message_count`, `unread_count`, `last_read_message_id`, `last_read_at`, `pinned_messages`, `messages`, `participants`, `pagination`.

## Messages

`POST .../messages` — `chat-message-post.sh <entity_type> <entity_id> <channel_key> <payload.json>`, or the same three arguments followed by `--body "<text>" [--reply-to <uuid>] [--mention <uuid>]... [--has-attachments]`. `--has-attachments` may be the only flag. A fourth argument that does not start with `--` is still a payload file.

| Field | Rule |
| --- | --- |
| `body` | Required unless `hasAttachments` is true. At most 8000 characters. `""` is valid with `hasAttachments: true` |
| `replyToMessageId` | Optional UUID of a non-deleted message in this conversation |
| `mentionedUserIds` | Optional UUID array. Merged with `@username` matches. Cap 50 |
| `hasAttachments` | Optional. `true` allows an empty body and tells clients that files will be uploaded |

`201` `COM-SUC-002`. `kind` is `user`. `revision` starts at 1.

`PATCH /api/communications/messages/:messageId` — `chat-message-update.sh <message_uuid> <payload.json>`, or `<message_uuid> --body "<text>" [--mention <uuid>]...`. The inline form sends `body` and/or `mentionedUserIds` only. Set `hasAttachments` with a payload file. At least one of `body`, `mentionedUserIds`, `hasAttachments`. Omitted fields stay. `hasAttachments: false` does not delete stored files. Author only. `200` `COM-SUC-003`.

`DELETE /api/communications/messages/:messageId` — `chat-message-delete.sh <message_uuid> [--reason "<text>"]`. A call with only the message id sends no body. `--reason` sends `{"reason":"..."}` when the text is non-empty after trimming (at most 300 characters). The row is soft-deleted, the pin and reactions are cleared, and stored `comm_message` files are deleted. `200` `COM-SUC-004`.

The server stores the reason when a channel owner, or a moderator with `comms:channels:moderate:all`, deletes another member's message and `Communications.Moderation` `channel.moderation.enabled` is true. That message `meta` then includes `moderated`, `moderated_by`, `moderated_at`, and `moderation_reason`. A reason on the author's own delete is not stored.

`POST /api/communications/messages/:messageId/reactions` — `chat-message-reaction-toggle.sh <message_uuid> <emoji>`. Body `{"emoji":"..."}`. 1..32 characters. One reaction per caller. `200` `COM-SUC-005`.

Allowed glyphs for an insert or a replacement: 👍 👎 ❤️ 🔥 🥰 👏 😁 🤔 🤯 😱 😢 🎉 🤩 🙏. The red heart is U+2764 followed by U+FE0F. A bare U+2764 is rejected. The same glyph as the caller's current reaction removes it, including a glyph that is no longer allowed. A different allowed glyph replaces it. Any other glyph on insert or replace is `VAL-ERR-001`.

`POST .../pin` and `DELETE .../pin` — `chat-message-pin.sh` and `chat-message-unpin.sh`. Any caller who can post. `200` `COM-SUC-006`.

`POST /api/communications/conversations/:conversationId/read` — `chat-conversation-read.sh <conversation_id> [<last_read_message_uuid>]`. `conversation_id` is a UUID or a channel number `ch-XXXXXX` (6 letters or digits, any case). Omit the message id to store the latest message. `200` `COM-SUC-007`.

On a channel, this marks main-stream notifications read (`thread_root_id` empty). Reading a thread marks that thread's notifications read. This script does not open a thread. On an entity chat, unread `comm` notifications for that entity are marked read. On a direct conversation, unread `comm` notifications for that conversation are marked read.

`COM-ERR-006` (HTTP 409) is the edit and delete window from `Communications.Moderation` `edit.window.minutes`. A window of 0, or a missing setting, leaves the window open. Direct chats have no edit window. Channel owners and moderators with `comms:channels:moderate:all` are exempt on their own channel messages. Entity chats use the same window.

### Message fields

Author: `user_id`, `username`, `display_name`, `account_type` (`standard`, `bot`, or `system`).

Message: `id`, `conversation_id`, `author`, `kind`, `body`, `reply_to_message_id`, `reply_to`, `thread_root_id`, `thread_reply_count`, `mentioned_user_ids`, `mention_everyone`, `has_attachments`, `attachments`, `reactions`, `pinned_at`, `pinned_by`, `revision`, `edited_at`, `deleted_at`, `created_at`, `updated_at`.

Attachment on a message: `file_id`, `original_filename`, `content_type`, `size_bytes`, `created_at`. Active files only.

Reaction group: `emoji`, `count`, `reacted_by_me`, `user_ids`.

## Chat playbook

Read the newest page, then an older page. Page 1 is newest. `messages` on that page is oldest-first.

```bash
bash scripts/chat-channel-get.sh service_request "$REQ" requester
bash scripts/chat-channel-get.sh service_request "$REQ" requester --page 2
```

Mark the conversation read. `conversation_id` is a UUID from the channel payload, or a channel number `ch-XXXXXX`. Omit the message id to store the latest message. On a channel this marks main-stream notifications read.

```bash
bash scripts/chat-conversation-read.sh "$CONVERSATION_ID"
bash scripts/chat-conversation-read.sh "$CONVERSATION_ID" "$LAST_MESSAGE_ID"
bash scripts/chat-conversation-read.sh ch-ab12cd
```

Post text, a reply, and a mention. The reply target must be a non-deleted message in this conversation.

```bash
bash scripts/chat-message-post.sh service_request "$REQ" requester \
  --body "Please see the update." \
  --reply-to "$MESSAGE_ID" \
  --mention "$USER_ID"
```

Post a message that will carry a file, then upload. Keep `data.id` from `COM-SUC-002`. `--has-attachments` without `--body` matches the server rule that an empty body is valid when `hasAttachments` is true.

```bash
bash scripts/chat-message-post.sh service_request "$REQ" internal --has-attachments
bash scripts/attachments-upload-flow.sh comm_message "$NEW_MESSAGE_ID" ./diagram.png
```

React, pin, edit, and delete. React is any reader. Pin and delete require a caller who can still post. Edit and delete are author-only. Delete soft-deletes the row and removes stored `comm_message` files.

```bash
bash scripts/chat-message-reaction-toggle.sh "$MESSAGE_ID" "👍"
bash scripts/chat-message-pin.sh "$MESSAGE_ID"
bash scripts/chat-message-update.sh "$MESSAGE_ID" --body "Corrected text." --mention "$USER_ID"
bash scripts/chat-message-unpin.sh "$MESSAGE_ID"
bash scripts/chat-message-delete.sh "$MESSAGE_ID"
```

The same sequence works with a payload file in place of the inline flags. The internal channel uses `channel_key` `internal` and the internal capabilities above.

A channel moderator delete of another member's message can include a reason:

```bash
bash scripts/chat-message-delete.sh "$MESSAGE_ID" --reason "Off topic"
```

## Link cards

`POST /api/communications/link-unfurls` — `chat-link-unfurls.sh <payload.json>`, or `chat-link-unfurls.sh --ref <token> [--ref <token>]... [--language <lang>]`. Active-user gate. The call works when the communications module is disabled. Success `COM-SUC-015`.

```json
{"refs": ["sr-ab12cd", "/kb/<tree_uuid>/article/<article_uuid>"], "language": "english"}
```

`refs` holds at most 20 strings. More than 20 is `VAL-ERR-001`. `language` is optional. `english` and `russian` are kept. Any other value is treated as `english`.

A ref is a short code (`sr-`, `ma-`, `ap-`, `ac-` plus 6 base36 characters, `kba-` plus 7, `svc-` plus 5 hex digits) or an internal path. Matching ignores case. An `http` or `https` URL is reduced to its path. Query, fragment, and a trailing slash are ignored. Each ref is at most 512 bytes. Unparseable refs are omitted. Duplicates collapse to one card. `data.cards[]` keeps the first-seen order.

An ok card may include `entity_id`, `code`, `title`, `subtitle`, `state`, and `route_meta`. An unavailable card has only `ref`, `module`, `entity_type`, and `status` `unavailable`. A missing target and a target the caller cannot read use that same card.

## comm_message files

Message files use `/api/fs`, not a field on the message body. `entity_type` `comm_message` has been registered since `0.28.5`.

| Rule | Value |
| --- | --- |
| `entity_type` | `comm_message` |
| `entity_id` | Message UUID from `data.id` |
| Parent | The message exists and `deleted_at` is null |
| Read | Same as reading the parent conversation |
| Write | Caller is the author, the message is not deleted, and the channel still accepts posts |
| Per message | 50 MiB total and 10 files |
| Per user per day | 1 GiB |

Upload sequence: post the message with `hasAttachments: true` (the `--has-attachments` flag or the payload field), keep `data.id`, then `attachments-upload-flow.sh comm_message <message_uuid> <file_path>`.

`comm_message` is not a reconciled entity. Add and remove its files with these `/api/fs` scripts, including `fs-file-delete.sh`.

## Parent zones

These scripts accept a parent `entity_type` the module has registered. Upload and confirm happen here. Committed files on a reconciled zone are then attached or detached by that module's reconcile call so audit history and notifications run.

| `entity_type` | Zone | Reconcile |
| --- | --- | --- |
| `service_request` | Requester-side files on a service request. Also readable by the assigned user or assigned-group member of a child approval, manual task, or acceptance | `role-work-service-requests` `work-requests-requester-attachments-add.sh` and `work-requests-requester-attachments-remove.sh` (`PATCH /api/work/requests/:id/requester-attachments`, body `attachmentFileIds`). `can_edit_requester_attachments` is false when status is `resolved`, `closed`, `cancelled`, or `failed`. An empty array clears. An omitted field is rejected |
| `service_request_support` | Support-side files on the same request. Quota module `AdminApp.Services`. Readable by the requester as well: registered users hold `work:requests:attachments_support:read` | `role-work-service-requests` `work-requests-support-attachments-add.sh` and `work-requests-support-attachments-remove.sh` (`PATCH /api/work/requests/:id/work`, field `support_attachment_file_ids`). Omitted leaves the current files. A present array, including `[]`, replaces them. `can_edit_support_attachments` is false for `resolved`, `closed`, `cancelled`, and `failed` |
| `manual_task` | Task files | `role-work-manual-activities` `work-manual-tasks-attachments-add.sh` and `work-manual-tasks-attachments-remove.sh` |
| `acceptance` | Acceptance files | `role-work-acceptances` `work-acceptances-attachments-add.sh` and `work-acceptances-attachments-remove.sh` |
| `kb_article` | Article files | `role-kb-author` `kb-articles-attachments-add.sh`. The article PUT field `attachment_file_ids` replaces the set when present and leaves files in place when omitted |
| `comm_message` | Files on one chat message | No reconcile step. `fs-file-delete.sh` deletes the file |
| `product`, `service_order` | Accepted when that module has registered the type | That module's skill |

## Two-tier attachments

`role-basic` handles upload-request, the storage PUT, confirm, list, and download for every zone above.

For a reconciled entity (`service_request`, `service_request_support`, `manual_task`, `acceptance`, `kb_article`), both adding and removing a file that is already confirmed must go through the module skill's reconcile helper. Service requests use `work-requests-requester-attachments-add.sh`, `work-requests-requester-attachments-remove.sh`, `work-requests-support-attachments-add.sh`, and `work-requests-support-attachments-remove.sh`. Manual tasks use `work-manual-tasks-attachments-add.sh` and `work-manual-tasks-attachments-remove.sh`. Acceptances use `work-acceptances-attachments-add.sh` and `work-acceptances-attachments-remove.sh`. Build the next full set from the current `fs-files-list.sh` ids, then send that set. Do not drop an id you meant to keep.

Use `fs-file-delete.sh` only to drop a pending or orphaned upload, or to delete a file on a non-reconciled entity (`comm_message`). Deleting a committed reconciled file with `fs-file-delete.sh` skips the audit-history row and the notification.

## File API

Authorization header on `/api/fs` JSON routes. Not on the storage PUT or the presigned download.

### POST /api/fs/upload-request

Script: `fs-upload-request.sh <entity_type> <entity_id> <file_path> [--content-type MIME]`.

The JSON uses snake_case for this route: `entity_type`, `entity_id`, `original_filename`, `content_type`, `declared_size_bytes`. Success `FILE-SUC-001`: `file_id`, `upload_url`, `method`, `headers`, `expires_in_seconds`, `storage_key`.

### PUT upload_url

Script: `fs-upload-put.sh <upload_url> <file_path> [headers.json]`. Direct to object storage. Skip `Host` and `Content-Length` if they appear in the headers object. The script applies `RESOLVE`, `TLS_INSECURE` or `CA_CERT_FILE`, `--connect-timeout` (default 10), and `--max-time` (default 300), and retries curl exits 7, 28, 35, 52, and 56. It prints `{"success":true,"code":"FS-PUT-SUC-001"}` after the storage server accepts the PUT. That code is local to the script. The storage server does not return an application envelope.

### POST /api/fs/:file_id/confirm

Script: `fs-upload-confirm.sh <file_id>`. No body. Success `FILE-SUC-002`: `file_id`, `url`, `ttl_seconds`.

### GET /api/fs?entity_type=&entity_id=

Script: `fs-files-list.sh <entity_type> <entity_id>`. Success `FILE-SUC-005`: `data.items[]` with `file_id`, `content_type`, `size_bytes`, `original_filename`, `sha256_hex`, plus `data.count`.

### GET /api/fs/:file_id

Script: `fs-file-get.sh <file_id> [--output <file_path>]`. Success `FILE-SUC-004` (not `AST-SUC-003`):

```json
{
  "success": true,
  "code": "FILE-SUC-004",
  "data": {
    "file_id": "<uuid>",
    "url": "https://host/objects/...",
    "ttl_seconds": 300,
    "metadata": {
      "original_filename": "runbook.pdf",
      "content_type": "application/pdf",
      "size_bytes": 248773,
      "sha256_hex": "..."
    }
  }
}
```

The presigned URL is `data.url`. Lifetime is `data.ttl_seconds`. Filename, type, size, and hash are under `data.metadata`, not on `data` itself. Without `--output` the script prints this JSON. With `--output` it downloads `data.url` (and `data.download_url` only if `url` is absent) using the same TLS, `RESOLVE`, and timeout rules as the storage PUT, writes the bytes to the given path, and then prints this JSON.

### DELETE /api/fs/:file_id

Script: `fs-file-delete.sh <file_id>`. Success `FILE-SUC-003`: `file_id`, `deleted`.

`attachments-upload-flow.sh` runs upload-request, PUT, then confirm, and prints the confirm JSON.

### File errors

| Code | When |
| --- | --- |
| `FILE-ERR-001` | File not found, or hidden |
| `FILE-ERR-002` | Parent entity not found |
| `FILE-ERR-003` | Unknown `entity_type` |
| `FILE-ERR-005` | MIME rejected (`meta.allowed`) |
| `FILE-ERR-006` | Size exceeded |
| `FILE-ERR-007` | Content sniff mismatch |
| `FILE-ERR-009` | Quota exceeded |
| `FILE-ERR-010` | User/day quota exceeded |
| `FILE-ERR-011` | Missing list filters |
| `FILE-ERR-013` | Storage object missing on confirm |
| `FILE-ERR-014` | Size mismatch on confirm |
| `FILE-ERR-015` | Content-type mismatch on confirm |
| `FILE-ERR-016` | File id belongs to another entity |
| `FILE-ERR-018` | Write denied |
| `FILE-ERR-019` | Storage unavailable. Retry with backoff |
| `FILE-ERR-020` | Database error |
| `FILE-ERR-021` | Module byte quota exceeded. Service-request zones use `AdminApp.Services` |
| `AUTH-ERR-001` | Missing auth context on `/api/fs` |
| `VAL-ERR-001` | `file_id` is not a UUID |

Confirm compares the stored Content-Type with the declared type. The backend reads up to 4096 bytes and runs the magic-byte decision on that prefix. When that decision does not match, it inspects a ZIP central directory (OOXML `.docx`, `.xlsx`, `.pptx`, and Visio `.vsdx`) or an OLE compound-file directory. That container inspection has been in place since `0.28.17`. Text-like types (`text/markdown`, `text/csv`, `text/plain`, `application/json`, `application/rtf`) match as a family. Declare a specific MIME type. `file --mime-type` may report `text/plain` for markdown.

On `FILE-ERR-013`, run the PUT again, then confirm. On `FILE-ERR-005`, `006`, `007`, `009`, `010`, `014`, or `015`, change the file or the policy. Do not retry the same bytes.

Inline images use `fileImage` nodes, not the standard `image` node.

## Not called

This skill does not call service-request parent routes, catalog routes, call routes, member-admin routes, or non-entity conversation routes. Requester and support attachment reconcile stays in `role-work-service-requests`. The KB article PUT stays in `role-kb-author`.
