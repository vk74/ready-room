# Communications and file attachments

<!--
version: 0.28.13
Short description: Entity discussion channels and the shared file API for role-basic, including comm_message and file download.
File: communications-and-attachments.md
Last release: 0.28.13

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

Request JSON and the channel query string are camelCase: `body`, `replyToMessageId`, `mentionedUserIds`, `hasAttachments`, `emoji`, `lastReadMessageId`, `page`, `itemsPerPage`.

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
| `COM-ERR-001` | 404 | Entity type is not registered, or the entity, message, conversation, reply, or read cursor id is missing |
| `COM-ERR-002` | 403 | The caller cannot read the channel, or is not the author of a message being edited or deleted |
| `COM-ERR-003` | 409 | The caller can read but the channel does not accept posts, the message is deleted, or the reply quotes a deleted message |
| `VAL-ERR-001` | 400 | Bad UUID, empty or over-long path token, empty body without attachments, body over 8000 characters, more than 50 mentions, or an update object that sets nothing |
| `REQ-ERR-001` | 400 | Query string or JSON could not be bound |
| `AUT-ERR-401` | 401 | Missing or invalid JWT, or the user is not active |
| `SYS-ERR-500` | 500 | Unexpected server failure |

`body` length is counted after trim, in Unicode code points.

## Service request channels

`entity_type` is `service_request`. `channel_key` is `requester` or `internal`.

| Channel | Read | Post |
| --- | --- | --- |
| `requester` | Requester, `requested_for`, watchers, request managers, and `service:requests:read:all` | Those same people, and only while status is not `closed`, `cancelled`, or `failed` |
| `internal` | Callers who can manage the request | Those callers, including after the request is closed |

The first post creates the conversation. A GET before that returns `conversation_id` null, `message_count` 0, and empty `messages`. `can_post` is still set.

On `requester`, notifications go to the requester, `requested_for` when set, the watchers, and the assignee when set. On `internal`, they go to the assignee, or to the assigned group when nobody is assigned.

## GET channel

`GET /api/communications/entity/:entityType/:entityId/channels/:channelKey`

Script: `chat-channel-get.sh <entity_type> <entity_id> <channel_key> [--page N] [--items-per-page N]`.

`page` default 1. `itemsPerPage` default 25, capped at 100. Page 1 is the newest page. `messages` on that page is oldest-first. Deleted messages stay, with `body` `""` and `deleted_at` set. `pinned_messages` holds at most 20 non-deleted pins, newest pin first.

`data` includes `conversation_id`, `entity_type`, `entity_id`, `channel_key`, `can_post`, `message_count`, `unread_count`, `last_read_message_id`, `last_read_at`, `pinned_messages`, `messages`, `participants`, `pagination`.

## Messages

`POST .../messages` — `chat-message-post.sh <entity_type> <entity_id> <channel_key> <payload.json>`.

| Field | Rule |
| --- | --- |
| `body` | Required unless `hasAttachments` is true. At most 8000 characters. `""` is valid with `hasAttachments: true` |
| `replyToMessageId` | Optional UUID of a non-deleted message in this conversation |
| `mentionedUserIds` | Optional UUID array. Merged with `@username` matches. Cap 50 |
| `hasAttachments` | Optional. `true` allows an empty body and tells clients that files will be uploaded |

`201` `COM-SUC-002`. `kind` is `user`. `revision` starts at 1.

`PATCH /api/communications/messages/:messageId` — `chat-message-update.sh <message_uuid> <payload.json>`. At least one of `body`, `mentionedUserIds`, `hasAttachments`. Omitted fields stay. `hasAttachments: false` does not delete stored files. Author only. `200` `COM-SUC-003`.

`DELETE /api/communications/messages/:messageId` — `chat-message-delete.sh`. Author only, and the channel must still accept posts. The row is soft-deleted, the pin and reactions are cleared, and stored `comm_message` files are deleted. `200` `COM-SUC-004`.

`POST /api/communications/messages/:messageId/reactions` — `chat-message-reaction-toggle.sh <message_uuid> <emoji>`. Body `{"emoji":"..."}`. 1..32 characters. The same emoji from the same caller removes the reaction. Any reader may react. `200` `COM-SUC-005`.

`POST .../pin` and `DELETE .../pin` — `chat-message-pin.sh` and `chat-message-unpin.sh`. Any caller who can post. `200` `COM-SUC-006`.

`POST /api/communications/conversations/:conversationId/read` — `chat-conversation-read.sh <conversation_uuid> [<last_read_message_uuid>]`. Omit the message id to store the latest message. The same transaction marks unread `comm` notifications for that entity read. `200` `COM-SUC-007`.

### Message fields

Author: `user_id`, `username`, `display_name`, `account_type` (`standard`, `bot`, or `system`).

Message: `id`, `conversation_id`, `author`, `kind`, `body`, `reply_to_message_id`, `reply_to`, `thread_root_id`, `thread_reply_count`, `mentioned_user_ids`, `mention_everyone`, `has_attachments`, `attachments`, `reactions`, `pinned_at`, `pinned_by`, `revision`, `edited_at`, `deleted_at`, `created_at`, `updated_at`.

Attachment on a message: `file_id`, `original_filename`, `content_type`, `size_bytes`, `created_at`. Active files only.

Reaction group: `emoji`, `count`, `reacted_by_me`, `user_ids`.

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

Upload sequence: post the message with `hasAttachments: true`, keep `data.id`, then `attachments-upload-flow.sh comm_message <message_uuid> <file_path>`.

Other parent types these scripts accept when the module has registered them: `kb_article`, `product`, `service_order`, `service_request`, `manual_task`, `acceptance`.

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
| `AUTH-ERR-001` | Missing auth context on `/api/fs` |
| `VAL-ERR-001` | `file_id` is not a UUID |

Confirm compares the stored Content-Type with the declared type and sniffs the first 512 bytes. Text-like types (`text/markdown`, `text/csv`, `text/plain`, `application/json`, `application/rtf`) match as a family. Declare a specific MIME type. `file --mime-type` may report `text/plain` for markdown.

On `FILE-ERR-013`, run the PUT again, then confirm. On `FILE-ERR-005`, `006`, `007`, `009`, `010`, `014`, or `015`, change the file or the policy. Do not retry the same bytes.

For a knowledge-base article, `attachment_file_ids` on the article PUT replaces the set. Omitting the field leaves stored files in place. Prefer `role-kb-author` `kb-articles-attachments-add.sh` when adding files. Inline images use `fileImage` nodes, not the standard `image` node.

## Not called

Service-request parent routes, catalog routes, call routes, member-admin routes, and non-entity conversation routes. The KB article PUT stays in `role-kb-author`.
