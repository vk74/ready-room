# API contract — role-chats-admin

<!--
version: 0.29.12
Short description: HTTP contract for channel governance, comm_channel Visibility, and Communications settings.
File: api-contract.md
Last release: 0.29.12

Changes in v0.29.12:
- Initial contract for channel create, owner change, delete, comm_channel fetch and update, standard settings read, and Communications settings update.
-->

Reference for `role-chats-admin`. Channel-create request keys are camelCase. Visibility request keys are snake_case, except the script fills `entity_id`, `entity_type`, and `action`. Settings update uses camelCase `sectionPath`, `settingName`, and `value`. Response entities are snake_case. Do not send response keys back as request keys.

The scripts obtain the JWT through `role-request.sh`. A `401` or `AUT-ERR-401` is retried once after re-auth. Do not call `curl` against `/api/*` yourself.

## Envelope

Success:

```json
{
  "success": true,
  "code": "COM-SUC-009",
  "data": {}
}
```

Failure:

```json
{
  "success": false,
  "code": "COM-ERR-002"
}
```

`AZN-ERR-403` on a known settings section includes `meta.required` (`comms:settings:update` or `comms:settings:read`). `ADM_STG-ERR-001` includes `meta.reason`. `AUT-ERR-401` has no `data`.

## Gates

Channel create, owner change, and delete:

| Gate | Failure |
| --- | --- |
| JWT auth | HTTP 401 `AUT-ERR-401` |
| `comms.module.enabled` in `Application.System.Modules` | HTTP 403 `COM-ERR-403-MODULE-DISABLED` when false |
| `comms:module:access` | HTTP 403 `AZN-ERR-403` with `meta.required` `comms:module:access` |
| Inactive caller | HTTP 403 `AZN-ERR-403` with no `meta` |

Visibility fetch and update use JWT plus an active user, then the manage-ACL check (owner or `comms:channels:manage_acl:all`). They do not use the Communications module flag.

`GET /api/core/settings` uses JWT. Sections are filtered with `comms:settings:read:all` or `settings:read:common`. `POST /api/admin/settings/update` for a Communications section requires `comms:settings:update:all`. A missing update permission is HTTP 403 `AZN-ERR-403` with `meta.required` `comms:settings:update`.

Standard per-IP limiting can return HTTP 429 `RTE-ERR-429` with `meta.retryAfter`. The wrapper sleeps that many seconds and retries at most twice.

## `POST /api/communications/conversations/channels`

Permission depends on mode. Success HTTP 201 `COM-SUC-009`. `data` is the channel summary. Use `.data.id` as the channel UUID and `.data.channel_number` (`ch-` plus 6 base36 characters) on routes that accept a channel number. `.data.title` is an empty string. The label is `.data.topic`. The creator becomes `owner_user_id` and is inserted on the shelf.

```json
{
  "topic": "Staff ops",
  "channelMode": "communications",
  "access": {
    "read": {"audience": "staff", "allowedGroups": [], "allowedUsers": []},
    "update": {"audience": "staff", "allowedGroups": [], "allowedUsers": []},
    "deniedGroups": [],
    "deniedUsers": []
  }
}
```

`topic` is required, 1..100 characters after trim. Allowed characters are letters, digits, a single space, and `- _ . , : ! ? ( ) / & + #`. Control characters, `..`, and `< > " ' \ ; { } [ ] $ =` are HTTP 400 `VAL-ERR-001`. A case-insensitive duplicate is HTTP 409 `COM-ERR-005`.

`channelMode` is `communications` or `announcements`. Omitted or blank becomes `communications`. Anything else is HTTP 400 `VAL-ERR-001`.

`communications` requires `comms:channels:create`, or public `Communications` / `allow.all.registered.to.create.channels`, or public `Communications` / `allow.staff.to.create.channels` when the caller `is_staff` is true. Either public setting is enough for a communications channel. `announcements` requires `comms:channels:announcements:create`. The public settings do not grant announcements. A failed create check is HTTP 403 `COM-ERR-002`.

`access` is optional. When present, `read` and `update` are both required. Each section is `audience` plus `allowedGroups` and `allowedUsers`. `deniedGroups` and `deniedUsers` sit on the access object and are stored on the `read` row. Names are usernames and group names. `audience` is `custom`, `staff`, or `registered`. `public` is HTTP 400 `VIS-ERR-400-AUDIENCE`. A missing section is HTTP 400 `VAL-ERR-001`.

`CanCustomizeChannelAccess` is true for `comms:channels:manage_acl:all`, a `system` account, or a member of the system organization. Anyone else may create only `communications` with `read` `registered`, `update` `registered`, and empty deny lists. Announcements, `staff`, `custom`, or a non-empty list is HTTP 403 `COM-ERR-002`. Omitting `access` is that open registered shape for a caller who cannot customize.

A caller who can customize and omits `access` starts the channel private: `read` `custom` and `update` `custom` with empty lists. The owner still has access. On announcements, the authors audience in that default is `custom`, which is the only authors audience announcements accept. Any other authors audience is HTTP 400 `VIS-ERR-400-AUDIENCE`.

`audience` `staff` matches staff standard accounts and staff bots.

## `POST /api/communications/conversations/:conversationId/change-owner`

Caller is the current owner or holds `comms:channels:change_owner:all`. Success HTTP 200 `COM-SUC-024`. `data` is the channel summary.

```json
{"newOwnerId": "00000000-0000-4000-8000-000000000001"}
```

`:conversationId` is a UUID or `ch-XXXXXX` (stored lowercase). A nil UUID or any other shape is HTTP 400 `VAL-ERR-001`. The new owner must be active and hold `comms:module:access` through an active group, or the response is HTTP 400 `COM-ERR-400-OWNER-NO-ACCESS`. This call changes `owner_user_id` only. It does not insert a shelf row. A direct or group conversation is HTTP 409 `COM-ERR-003`. A missing channel is HTTP 404 `COM-ERR-001`. A caller who may not change the owner is HTTP 403 `COM-ERR-002`.

## `DELETE /api/communications/conversations/:conversationId`

Caller is the owner or holds `comms:channels:delete:all`. Success HTTP 200 `COM-SUC-025`.

```json
{"conversation_id": "00000000-0000-4000-8000-000000000002"}
```

`data.conversation_id` is the resolved channel UUID. There is no body. `:conversationId` is a UUID or `ch-XXXXXX`.

The delete removes the channel row and, with it, messages, membership, and subscriptions, deletes message attachments, deletes conversation notifications and mutes, and deletes `comm_channel` Visibility rows. `chats-channel-delete.sh` refuses to call this route unless `--confirm` is present. This is not a shelf leave (`role-chats` `chats-member-remove.sh`).

A missing channel is HTTP 404 `COM-ERR-001`. A direct or group conversation is HTTP 409 `COM-ERR-003`. A caller who may not delete is HTTP 403 `COM-ERR-002`.

## `comm_channel` Visibility

Entity type `comm_channel`. `read` is readers. `update` is authors. Both actions use authenticated audiences: `custom`, `staff`, `registered`. Anonymous `public` is not offered. Entity-wide `denied_groups` and `denied_users` live on the `read` row. An `update` fetch returns that authors row. Put deny lists on `read` when replacing access.

Manage is the channel owner or `comms:channels:manage_acl:all`. Fetch and update both use that gate. A caller who can manage but cannot customize may write only `audience` `registered` with empty allow and deny lists. Anything else is HTTP 403 `AZN-ERR-403`. Customize is `comms:channels:manage_acl:all`, a `system` account, or membership in the system organization. On an announcements channel, `update` accepts only `audience` `custom`. Any other authors audience is HTTP 400 `VIS-ERR-400-AUDIENCE`.

`entity_id` is the channel UUID. A channel number is HTTP 400 `VIS-ERR-400-ENTITY-ID`. Resolve `ch-XXXXXX` with `role-chats` `chats-conversation-get.sh` and read `data.conversation.id`. A missing channel is HTTP 404 `VIS-ERR-404`.

`kb_tree` on these same URLs stays in `role-kb-admin`. These scripts always send `entity_type` `comm_channel`.

### `GET /api/core/visibility/fetch`

Success HTTP 200 `VIS-SUC-001`. Query: `entity_type=comm_channel`, `entity_id`, `action` (`read` or `update`, default `read`).

```json
{
  "success": true,
  "code": "VIS-SUC-001",
  "data": {
    "audience": "staff",
    "allowed_groups": [],
    "allowed_users": [],
    "denied_groups": [],
    "denied_users": []
  }
}
```

Group values are group names. User values are usernames.

### `POST /api/core/visibility/update`

Success HTTP 200 `VIS-SUC-002`. `data` is null. One action per call. Omitted lists are sent as empty arrays by the script, which replaces that action's lists.

```json
{
  "entity_type": "comm_channel",
  "entity_id": "00000000-0000-4000-8000-000000000002",
  "action": "read",
  "audience": "custom",
  "allowed_groups": ["ops"],
  "allowed_users": ["ada"],
  "denied_groups": [],
  "denied_users": []
}
```

The payload file supplies `audience` and the four lists. The script adds `entity_type`, `entity_id`, and `action`. A missing `audience`, or `public`, is rejected before the request. A UUID-shaped string in `allowed_users` or `denied_users` is rejected before the request. camelCase list keys are rejected so they are not silently dropped.

## `GET /api/core/settings`

Success HTTP 200 `STG-SUC-002`. Returns non-public settings the caller may read, plus defaults:

```json
{
  "success": true,
  "code": "STG-SUC-002",
  "data": {
    "settings": {
      "Communications.Moderation": {
        "edit.window.minutes": 0,
        "channel.moderation.enabled": true
      },
      "Communications.Fs.Quotas": {
        "entity.max.bytes": 52428800,
        "entity.max.count": 10,
        "user.per.day.max.bytes": 1073741824,
        "module.total.storage.max.bytes": 0
      }
    },
    "defaults": {}
  }
}
```

`data.settings` and `data.defaults` are `section_path` -> `setting_name` -> value. The handler drops sections the caller may not read. The script prints the envelope unchanged, so other readable sections are present too.

The Communications prefix is readable with `comms:settings:read:all` and with `settings:read:common`. `role.comms.auditor` and `role.comms.admin` hold `comms:settings:read:all`. Update is not granted by the read keys.

Public `Communications` keys are absent here because `is_public=true`. `Application.System.Modules` / `comms.module.enabled` is public too. Read both with `role-basic` `scripts/core-public-settings-get.sh` (`GET /api/public/settings`, success `STG-SUC-001`). `chats-settings-get.sh` prints that reminder on stderr after a successful read.

## `POST /api/admin/settings/update`

Permission for the sections below: `comms:settings:update:all`. Success HTTP 200 `ADM_STG-SUC-001`. One key per call. Omitted keys stay as they are.

```json
{
  "sectionPath": "Communications.Moderation",
  "settingName": "edit.window.minutes",
  "value": 60
}
```

Success `data`:

```json
{
  "section_path": "Communications.Moderation",
  "setting_name": "edit.window.minutes",
  "value": 60,
  "is_public": false
}
```

`value: null` is HTTP 400 `ADM_STG-ERR-001` with `meta.reason`. The script rejects `null`, the wrong JSON type, and an out-of-range integer before the request. An unknown pair that reached the server would be HTTP 404 `ADM_STG-ERR-002`. A body that is not JSON, or an empty `sectionPath` or `settingName`, is HTTP 400 `VAL-ERR-400`.

`chats-settings-update.sh` allows only the three section paths below. `Application` and `Application.*` are rejected locally. `Application.System.Modules` / `comms.module.enabled` and `Application.System.RetentionPolicies` / `retention.days.comm_direct` and `retention.days.comm_channel` require `system:settings:update:all`, not `comms:settings:update:all`.

### `Communications` (boolean, `is_public=true`)

| Key | Default | Meaning |
| --- | --- | --- |
| `allow.all.registered.to.create.channels` | `false` | A registered user with module access may create a communications channel |
| `allow.staff.to.create.channels` | `false` | A caller with `is_staff` and module access may create a communications channel. Does not grant announcements |

While the registered flag is true, the settings screen shows the staff switch on and disabled and does not rewrite the stored staff value. These rows are updated here and read through `GET /api/public/settings`.

### `Communications.Moderation` (not public)

| Key | Schema | Default | Meaning |
| --- | --- | --- | --- |
| `edit.window.minutes` | integer `0..43200` | `0` | Author edit and delete window in minutes for channel authors and Work entity chats. `0` leaves the window open. Direct conversations have no window. Owners and `comms:channels:moderate:all` are exempt on their own channel messages |
| `channel.moderation.enabled` | boolean | `true` | When false, deleting another user's channel message is disabled for everyone, including owners and moderators. Pin and the edit-window exemption stay |

### `Communications.Fs.Quotas` (integer, not public)

Quotas apply to chat message files (`comm_message`).

| Key | Schema | Default | Meaning |
| --- | --- | --- | --- |
| `entity.max.bytes` | integer `>= 0` | `52428800` | Sum of file bytes on one message. `0` = unlimited |
| `entity.max.count` | integer `1..200` | `10` | File count cap on one message |
| `user.per.day.max.bytes` | integer `>= 0` | `1073741824` | Per-user daily chat-attachment cap. `0` = unlimited |
| `module.total.storage.max.bytes` | integer `>= 0` | `0` | Communications-wide stored-byte ceiling. `0` = unlimited |

## Error codes

| Code | HTTP | When | What to do |
| --- | --- | --- | --- |
| `COM-SUC-009` | 201 | Channel created | Read `.data.id` and `.data.channel_number` |
| `COM-SUC-024` | 200 | Owner changed | Read `.data.owner_user_id` |
| `COM-SUC-025` | 200 | Channel deleted | Read `.data.conversation_id` |
| `VIS-SUC-001` | 200 | ACL fetched | Use `data.audience` and the name lists |
| `VIS-SUC-002` | 200 | ACL replaced | Fetch again to confirm |
| `STG-SUC-002` | 200 | Standard settings read | Use `data.settings`. Public Communications keys are absent |
| `STG-SUC-001` | 200 | Public settings read | `role-basic` `core-public-settings-get.sh` |
| `ADM_STG-SUC-001` | 200 | One setting stored | Confirm `data.value` |
| `COM-ERR-001` | 404 | Channel id is missing | Stop. Do not retry |
| `COM-ERR-002` | 403 | Create, owner change, or delete refused, including a non-customizer create shape | Do not retry the same body |
| `COM-ERR-003` | 409 | Id is not a channel | Owner change and delete only |
| `COM-ERR-005` | 409 | Topic already used | Pick another topic |
| `COM-ERR-400-OWNER-NO-ACCESS` | 400 | New owner is inactive or lacks `comms:module:access` | Choose another user |
| `COM-ERR-403-MODULE-DISABLED` | 403 | Hub flag is off | Channel routes only. Visibility and settings do not use this gate |
| `VAL-ERR-001` | 400 | Topic, mode, owner UUID, or access shape | Fix the field the script or the server named |
| `VIS-ERR-400-AUDIENCE` | 400 | `public`, an audience the action does not allow, or announcements authors not `custom` | Send `custom`, `staff`, or `registered`. Announcements `update` is `custom` only |
| `VIS-ERR-400-ENTITY-ID` | 400 | `entity_id` is not a UUID | Use `data.conversation.id` |
| `VIS-ERR-400-ENTITY-TYPE` | 400 | `entity_type` is not registered | These scripts send `comm_channel` |
| `VIS-ERR-400-ACTION` | 400 | Action is not read, update, or delete | Send `read` or `update` |
| `VIS-ERR-404` | 404 | No channel with that UUID | Stop |
| `AZN-ERR-403` | 403 | Cannot manage ACL, customize lock on an ACL write, or missing settings permission | `meta.required` is set for a known settings section |
| `ADM_STG-ERR-001` | 400 | Value failed schema, including `null` | Send a boolean or an in-range integer |
| `ADM_STG-ERR-002` | 404 | No settings row for that section and name | Use a key from the tables above |
| `VAL-ERR-400` | 400 | Settings body is not JSON, or a path or name is empty | Send the camelCase body |
| `REQ-ERR-001` | 400 | JSON body could not be bound | Send `Content-Type: application/json` |
| `AUT-ERR-401` | 401 | JWT missing, invalid, or expired | `role-request.sh` retries once after re-auth |
| `SYS-ERR-500` | 500 | Unexpected failure | Do not assume the write landed |
| `RTE-ERR-429` | 429 | Rate limit | `meta.retryAfter` is seconds. The wrapper retries a short wait |

## Non-goals

This skill does not call:

- participants, conversation list, 1:1 or group direct, discover, join, shelf order, membership, topic or archive update, mute, threads, subscriptions, unread, presence, typing, search, entity discussions, or access flags (`role-chats`)
- entity chats, message edit, delete, reaction, pin, unpin, mark read, or link unfurls (`role-basic` `chat-channel-get.sh`, `chat-message-post.sh`, `chat-message-update.sh`, `chat-message-delete.sh`, `chat-message-reaction-toggle.sh`, `chat-message-pin.sh`, `chat-message-unpin.sh`, `chat-conversation-read.sh`, `chat-link-unfurls.sh`)
- files on `entity_type` `comm_message` (`role-basic`)
- `kb_tree` Visibility (`role-kb-admin` `kb-acl-fetch.sh` and `kb-acl-update.sh`)
- `Work.*` settings (`role-work-admin`)
- `Application.System.Modules` / `comms.module.enabled` and `Application.System.RetentionPolicies` / `retention.days.comm_*` updates (`system:settings:update:all`; not wrapped here)
- public settings read (`role-basic` `scripts/core-public-settings-get.sh`)
