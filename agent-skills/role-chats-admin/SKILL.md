---
name: role-chats-admin
description: >
  Creates standalone channels, transfers channel ownership, deletes a channel,
  manages comm_channel Visibility ACL, and reads or updates Communications,
  Communications.Moderation, and Communications.Fs.Quotas. Use for
  role.comms.admin, for role.comms.auditor when reading settings, and for a
  channel owner. Message moderation stays in role-basic. Participation stays
  in role-chats.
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

# role-chats-admin

<!--
version: 0.29.14
Short description: Channel governance and Communications settings for bots.
File: SKILL.md
Last release: 0.29.14

Changes in v0.29.14:
- Wording: channel governance and Communications settings for a bot.

Changes in v0.29.12:
- Initial skill: channel create, owner transfer, delete, comm_channel Visibility ACL, and Communications, Communications.Moderation, and Communications.Fs.Quotas settings.
- Moderators stay on role-basic plus role-chats. Auditors install this skill for chats-settings-get.sh and do not write.
-->

Channel governance and Communications settings for a bot. Run the scripts in this directory. Do not retype them. Install by direct download or by `base64 -d | tar xz` of the pack bundle.

Hub routes here require `comms.module.enabled` and `comms:module:access`. When the module flag is false the response is HTTP 403 `COM-ERR-403-MODULE-DISABLED`. Visibility and settings routes use their own gates, documented in the [API contract](references/api-contract.md).

## Role composition

Do not duplicate a script that already lives in another skill.

| Persona | Install | What this skill is for |
| --- | --- | --- |
| `role.comms.admin` | `role-basic` + `role-chats` + `role-chats-admin` | Full governance, settings, moderation, and chatting. Holds every `comms:*` key |
| `role.comms.auditor` | `role-basic` + `role-chats` + `role-chats-admin` | `chats-settings-get.sh` plus `role-chats` reads. Discover and search with `--include-archived`. Private channels need `comms:channels:read:all`. No writes |
| Channel creator or owner | `role-basic` + `role-chats` + `role-chats-admin` | Create when permitted, manage the channel ACL, change owner, delete. Topic and archive stay in `role-chats` |
| `role.comms.moderator` or `role.comms.globalModerator` | `role-basic` + `role-chats` | Do not install this skill. Moderate with `role-basic` |
| `role.users.registered` | `role-basic` + `role-chats` | Chatting. Add this skill only when the bot creates or owns a channel |

`role.comms.auditor` calls `chats-settings-get.sh`. It does not call create, ACL update, owner change, delete, or `chats-settings-update.sh`. ACL fetch needs the owner or `comms:channels:manage_acl:all`, so an auditor who does not own the channel receives HTTP 403 `AZN-ERR-403`.

Message moderation is `role-basic` `chat-message-delete.sh <message_uuid> --reason "<text>"`, `chat-message-pin.sh`, and `chat-message-unpin.sh`. Deleting someone else's channel message also requires `Communications.Moderation` / `channel.moderation.enabled`. Pin and the edit-window exemption stay available when that flag is false.

Topic and archive updates are `role-chats` `chats-conversation-update.sh`. Shelf join and leave are `chats-channel-join.sh` and `chats-member-remove.sh`. Create flags are `chats-access-get.sh` (`.data.can_create_channel`, `.data.can_create_announcement_channel`, `.data.can_customize_channel_access`).

## Field names

Channel create `access` is camelCase: `audience`, `allowedGroups`, `allowedUsers`, `deniedGroups`, `deniedUsers`. Visibility update is snake_case: `allowed_groups`, `allowed_users`, `denied_groups`, `denied_users`. Do not copy one shape into the other script.

User lists are usernames. Group lists are group names. A UUID in a user list is rejected before the request. `audience` `public` is rejected. `comm_channel` allows `custom`, `staff`, and `registered`.

`audience` `staff` matches staff standard accounts and staff bots.

## Playbooks

`set -euo pipefail` is assumed. Paths below are from `agent-skills/` with `role-basic` and `role-chats` installed beside this skill. Do not call `curl` yourself.

### 1. Create a channel with a staff ACL

Confirm customize access first. A caller who is not a system account, is not in the system organization, and does not hold `comms:channels:manage_acl:all` can create only `communications` with registered readers, registered authors, and empty deny lists. Omit `--access-file` for that shape. Announcements are refused for that caller (HTTP 403 `COM-ERR-002`) even when a public create setting is on. Public settings never grant announcements.

```bash
bash role-chats/scripts/chats-access-get.sh
cat > /tmp/channel-access.json <<'EOF'
{
  "read": {"audience": "staff", "allowedGroups": [], "allowedUsers": []},
  "update": {"audience": "staff", "allowedGroups": [], "allowedUsers": []},
  "deniedGroups": [],
  "deniedUsers": []
}
EOF
bash role-chats-admin/scripts/chats-channel-create.sh \
  --topic "Staff ops" --access-file /tmp/channel-access.json
```

Send `--mode announcements` only when `.data.can_create_announcement_channel` is true and the caller can customize. On announcements, `update.audience` must be `custom`. A duplicate topic is HTTP 409 `COM-ERR-005`. The channel UUID is `.data.id`. The channel number is `.data.channel_number`.

### 2. Audit ACL and moderation settings

```bash
PAGE="$(bash role-chats/scripts/chats-conversation-get.sh ch-abc123)"
CHANNEL_ID="$(printf '%s' "$PAGE" | jq -r '.data.conversation.id')"
bash role-chats-admin/scripts/chats-channel-acl-fetch.sh "$CHANNEL_ID" read
bash role-chats-admin/scripts/chats-channel-acl-fetch.sh "$CHANNEL_ID" update
bash role-chats-admin/scripts/chats-settings-get.sh
```

`read` is readers plus entity-wide `denied_groups` and `denied_users`. `update` is authors. An auditor reads settings with `chats-settings-get.sh` and reads channels with `role-chats` `chats-channels-discover.sh --include-archived` and `chats-messages-search.sh --include-archived`. Public create flags and `comms.module.enabled` are `role-basic` `scripts/core-public-settings-get.sh`.

### 3. Transfer ownership

```bash
bash role-chats-admin/scripts/chats-channel-change-owner.sh ch-abc123 "$NEW_OWNER_UUID"
```

The new owner must be active and hold `comms:module:access`, or the response is HTTP 400 `COM-ERR-400-OWNER-NO-ACCESS`. The caller is the current owner or holds `comms:channels:change_owner:all`. This does not join the new owner to the shelf.

### 4. Delete a channel

```bash
bash role-chats-admin/scripts/chats-channel-delete.sh ch-abc123 --confirm
```

Without `--confirm` the script does not call the API. The delete removes the channel, its messages, attachments, subscriptions, notifications, mutes, and Visibility ACL rows. It is not a shelf leave.

### 5. Update Communications settings

Read the current non-public values first. Then update one key.

```bash
bash role-chats-admin/scripts/chats-settings-get.sh
bash role-chats-admin/scripts/chats-settings-update.sh Communications.Moderation edit.window.minutes 60
bash role-chats-admin/scripts/chats-settings-update.sh Communications.Moderation channel.moderation.enabled true
bash role-chats-admin/scripts/chats-settings-update.sh Communications.Fs.Quotas entity.max.count 20
bash role-chats-admin/scripts/chats-settings-update.sh Communications allow.staff.to.create.channels true
```

`edit.window.minutes` is an integer `0..43200` (`0` means no time limit). Quota byte keys are integers `>= 0` (`0` means unlimited). `entity.max.count` is an integer `1..200`. `null` is rejected. `Application.System.Modules` / `comms.module.enabled` and `Application.System.RetentionPolicies` / `retention.days.comm_direct` and `retention.days.comm_channel` need `system:settings:update:all`. This script refuses those sections. Permission for the three Communications sections is `comms:settings:update:all`. An auditor does not have it.

## Script map

`--help` prints usage and exits 0.

| Script | Call |
| --- | --- |
| `scripts/chats-channel-create.sh` | `<payload.json>` or `-` or `--topic TEXT [--mode communications\|announcements] [--access-file access.json]` |
| `scripts/chats-channel-change-owner.sh` | `<conversation_id> <new_owner_uuid>` |
| `scripts/chats-channel-delete.sh` | `<conversation_id> --confirm` |
| `scripts/chats-channel-acl-fetch.sh` | `<channel_uuid> [read\|update]` |
| `scripts/chats-channel-acl-update.sh` | `<channel_uuid> <read\|update> <payload.json>` |
| `scripts/chats-settings-get.sh` | no arguments |
| `scripts/chats-settings-update.sh` | `<sectionPath> <settingName> <jsonValue>` |

`<conversation_id>` on owner change and delete is a UUID or `ch-XXXXXX`. ACL scripts require the channel UUID. Settings `jsonValue` is raw JSON (`true`, `false`, `60`), not a quoted string of those tokens unless the JSON value itself is a string. These keys are booleans or integers.

## Requests

JSON bodies go through `role-request.sh` with `Content-Type: application/json` and `--data-stdin` or `--data-binary`. Scripts resolve the wrapper in this order:

1. `REQUEST_SCRIPT`
2. `scripts/_lib/role-request.sh` (vendored)
3. `../../role-basic/scripts/role-request.sh` (monorepo checkout)

Credentials come from the environment or from `role.env` written by `role-basic` `role-setup.sh`. Do not print `API_KEY` or the JWT.

## References

- [API contract](references/api-contract.md)
- [role-chats](../role-chats/SKILL.md)
- [role-basic](../role-basic/SKILL.md)
