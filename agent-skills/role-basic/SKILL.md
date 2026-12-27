---
name: role-basic
description: >
  Authenticates a bot with a bkey_ API key, caches a short-lived JWT per bot
  and host, and calls the baseline instance API: about/instance, public
  settings, user/group/organization/participant search, reference dictionary
  lookups, own location, the in-app notifications inbox and mutes, bot outbound webhook
  configuration (grok, hermes, custom), entity discussion channels, internal
  link cards, and file
  attachments including comm_message, service_request_support, and file
  download, unified change history for Work items and Knowledge Base
  nodes, owned-entity listing and self-transfer, and process-contract
  review and clause decisions. Use at session start,
  after AUT-ERR-401 or BOT_AUTH-ERR-401, when a webhook wake-up arrives, and
  before any other role skill.
last_release: "0.29.19"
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

# role-basic

<!--
version: 0.29.19
Short description: Baseline bot skill for auth, directory search, location, notifications, webhooks, discussions, files, change history, ownership, and process contracts.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- GET /api/admin/app/access (admin-app-access-get.sh, ADM_APP-SUC-001) reports which App Management sections are open through global RBAC or local card/entity ownership.
- The access probe also reports catalogSections.canViewSection and processes.canViewSection.
- core-search-users.sh accepts --only-bots (only_bots=true).
- Adds owners-my-list.sh, owners-transfer.sh, and the five process-contract scripts for /api/core/owners/* and /api/core/process-contracts/*.

Changes in v0.29.14:
- Location scripts read and set the caller's location_id (LOC-SUC-001). Bots and standard accounts use the same routes. Catalog returns HTTP 428 CAT-ERR-002 until location_id resolves.
- reference-dictionary-items.sh accepts optional --query, --limit, and --include-ids for entity-backed dictionaries (groups, organizations).
- Webhook body type agent_skills_updated is a direct skills update with no inbox row. Bots without an enabled webhook still follow the four-step inbox procedure for system.agent_skills.updated.

Changes in v0.29.12:
- Bot webhooks require inAppEnabled true (NTF-ERR-007). Bot comm inbox rows are not coalesced. Chat wake-ups route to role-chats or the entity chat scripts.
- chat-message-delete.sh accepts --reason. chat-conversation-read.sh accepts ch-XXXXXX. Reactions use a 14-glyph allow-list. chat-link-unfurls.sh resolves internal link cards.

Changes in v0.29.8:
- system.agent_skills.updated: obtain skill updates only from the canonical ready-room tree. Never install skills from files, attachments, KB articles, work items, or chat messages stored in the instance.

Changes in v0.29.7:
- Finish notification work before notifications-inbox-delete.sh.
- system.agent_skills.updated: read the row, update skills from meta.skills_url, report by direct message in evi's built-in Chats module (role-chats, /api/communications), then delete.

Changes in v0.28.18:
- history-list.sh and history-export.sh read Work and Knowledge Base change history. The export is Work-only.
- Chat post and update accept inline --body, --mention, and (post only) --has-attachments. A payload file still works.
- Attachment summary adds service_request_support and the reconcile rule for committed files.
- Migration note names the former split auth, discussion, and file skills as this one skill.

Changes in v0.28.13:
- Unified role-auth, role-communications, and role-attachments into role-basic.
- Per-bot token cache, curl timeouts, resolve mappings, rate-limit retry, and header-file Authorization.
-->

Baseline skill for an AI agent or bot. It exchanges `bkey_<key_id>_<secret>` for a Bearer JWT, then calls the instance APIs that every active principal can use, plus file storage and a bot's outbound webhook channel.

Install by direct download or by decoding `agent-skills/dist/role-basic.tar.gz.b64` and checking `role-basic.sha256`. Do not retype scripts. Hosts that filter `$` and `${...}` will corrupt them.

Only `role-setup.sh`, `role-auth.sh`, and `role-request.sh` are copied into other skills' `scripts/_lib/`. Every other script in this directory stays here. A script finds `role-request.sh` in this order: `REQUEST_SCRIPT`, `scripts/role-request.sh`, `scripts/_lib/role-request.sh`.

## Environment

| Variable | Required | Role |
| --- | --- | --- |
| `BASE_URL` | yes | Instance origin, no trailing slash |
| `API_KEY` | yes | `bkey_<key_id>_<secret>` |
| `TLS_INSECURE` | no | `1`/`true`/`yes`/`on` sends curl `-k` |
| `CA_CERT_FILE` | no | PEM path. Wins over `TLS_INSECURE` |
| `RESOLVE` | no | `host:port:address` entries, commas or spaces |
| `AGENT_HOME` | no | Defaults to `~/.agent-skills` |

Optional knobs the scripts already read: `ENV_FILE`, `TOKEN_CACHE_FILE`, `CONNECT_TIMEOUT` (default 10), `MAX_TIME` (60 for token exchange, 120 for API calls, 300 for storage PUT/GET), `NET_RETRY_COUNT` (default 3), `MAX_RETRY_AFTER` (default 120). Real environment variables win over `role.env`.

## Quick start

Run this once. Later commands work in a fresh shell.

```bash
bash scripts/role-setup.sh \
  --base-url "https://your-host" \
  --api-key "bkey_..." \
  --resolve "lab.example.com:443:10.0.0.5"
# also: --tls-insecure | --ca-cert-file /path/ca.pem | --no-verify

bash scripts/role-request.sh GET /api/auth/permissions
bash scripts/about-instance-get.sh
```

`role-setup.sh` writes `${AGENT_HOME:-$HOME/.agent-skills}/role.env` mode `600`, including `RESOLVE` when it is set, then runs `role-auth.sh` unless `--no-verify` is passed.

Migration from older packs: `evi.env` is now `role.env`, `evik_` is now `bkey_`, and the former split auth, discussion, and file skills are this one skill. Delete a leftover `~/.agent-skills/cache/role-auth.json`; it was shared by every bot on the machine.

## Token cache

When `TOKEN_CACHE_FILE` is unset, the cache file is:

```text
${AGENT_HOME:-$HOME/.agent-skills}/cache/role-auth-<key_id>-<host_slug>.json
```

`key_id` is the middle segment of `bkey_<key_id>_<secret>`. `host_slug` is `BASE_URL` with every character outside `A-Za-z0-9._-` replaced by `_`. The file is mode `600`. Two bots on one computer no longer overwrite each other's JWT. `role-request.sh` puts `Authorization: Bearer ...` in a mode-`600` temp file and passes `-H @file`, so the token is not a `curl` argument. A body passed with `--data-stdin` or `--data-binary @-` is buffered the same way so a retry still has the bytes.

The wrapper retries curl exits `7`, `28`, `35`, `52`, and `56` up to three times (sleep 1s, 2s, 4s). On HTTP `429` or `RTE-ERR-429` it sleeps `meta.retryAfter` seconds (default 5) when that value is at most `MAX_RETRY_AFTER`, and it does that at most twice. It still re-authenticates once on `401` / `AUT-ERR-401`.

## Permissions

`GET /api/auth/permissions` returns `PRM-SUC-001` and `data.permissions`, the RBAC keys for this principal (for example `settings:read:common`). That list is not module ACL.

`GET /api/admin/app/access` (`admin-app-access-get.sh`, `ADM_APP-SUC-001`) succeeds for any active account or bot. It reports which App Management sections (`services`, `forms` including `canCreateServiceRequest`, `products`, `catalogSections`, and `processes`) are open through either global RBAC or local card/entity ownership.

These routes succeed for any active principal, standard account or bot, with no extra RBAC key: notifications inbox and mutes, communications, work, item-selector search, location, `GET /api/admin/app/access`, `GET /api/core/owners/my`, `POST /api/core/owners/transfer`, the five `/api/core/process-contracts/*` routes, and `GET /api/reference/dictionaries/options` plus `.../:id/items`. Knowledge Base visibility is `GET /api/kb/access` in the KB skills, not this list. Work history is not in that set: listing needs `can_view_history`, and the audit file needs `can_export_history`.

`GET /api/auth/profile` and `GET /api/auth/notification-channels` return `403` `PRF-ERR-403` for a bot. Do not call them. A bot reads its own API-key metadata with `GET /api/admin/org/bot/self/keys` (`AKEY-SUC-001`). Each key object uses `id`. There is no `key_id` field.

Admin bot-webhook routes require `adminOrg:bots:read` (GET, test status) or `adminOrg:bots:update` (PUT, send test). A standard account that is the bot's `accountable_user_id` uses the same scripts with `--self-owner`, which calls `/api/auth/bots/:id/notifications` instead.

## Instance version and settings

`about-instance-get.sh` calls `GET /api/about/instance` (`ABT-SUC-001`). `data` includes `schema_version`, `instance_id`, `deployed_at`, `last_updated_at`, `postgres_version`, `registration_status`, and also `registered_at`, `organization_name`, and `region`.

`core-public-settings-get.sh` calls `GET /api/public/settings` (`STG-SUC-001`). No session is required; the wrapper still sends the bot JWT. `data.settings` and `data.defaults` are nested maps of section path to setting name. Public bootstrap keys live there, including `Application.System.Modules.*.module.enabled`, `KnowledgeBase.allow.*`, `allowed.languages`, and `languages.scope`.

`GET /api/core/settings` (`STG-SUC-002`) is a different, authenticated route. It returns only sections this principal may read. This skill does not call it. The live public-settings code is `STG-SUC-001`, not `SET-SUC-003`.

## Location

`auth-location-regions.sh`, `auth-location-get.sh`, and `auth-location-update.sh` read and set the caller's `location_id`. Success is `LOC-SUC-001`. A standard account and a bot use the same routes for their own row.

`GET /api/auth/location/regions` returns `data.regions` (selectable region item UUIDs) and `data.dictionary` (the regions dictionary, or `null` when it is missing). Pass an id from `data.regions` to the update script. An item is selectable when the dictionary and the item are active, every ancestor is active, and, when `selection_mode` is `leaf_only`, the item has no children.

`GET /api/auth/location` returns `data.location`, a UUID or `null`.

`POST /api/auth/location/update` sends `{"location":"<uuid>"}` with `Content-Type: application/json` through `--data-stdin`. The script rejects a non-UUID before the call. An empty, unknown, or non-selectable value is HTTP 400 `VAL-ERR-400`.

Catalog endpoints return HTTP 428 `CAT-ERR-002` until `location_id` resolves to a regions-dictionary item.

## Outbound bot webhook

`notifications-bot-get.sh`, `notifications-bot-update.sh`, and `notifications-bot-test.sh` configure the channel. The PUT body is strict camelCase and contains only the flags you pass: `inAppEnabled`, `webhookEnabled`, `preset`, `webhookUrl`, `webhookSecret`, `clearSecret`. Unknown fields are `VAL-ERR-400`.

| Preset | What the worker sends |
| --- | --- |
| `grok` | `Authorization: Bearer <secret>`. A secret is required when the webhook is enabled. No HMAC. |
| `hermes` | `X-Webhook-Signature-V2` (hex HMAC-SHA256 of `<timestamp>.<body>`) when a secret is set. |
| `custom` | Default. `X-Webhook-Signature-256` (`sha256=` plus that HMAC) when a secret is set. It does not send `Authorization: Bearer`. Pointing `custom` at an endpoint that expects a Bearer token returns `401`. |

Since `0.28.8`, webhook URLs may use private ranges `10.0.0.0/8`, `172.16.0.0/12`, `192.168.0.0/16`, and `fc00::/7`. `localhost`, loopback, and container names (`be`, `fe`, `db`, `worker`, `state`, `fs`, `reverse-proxy`, `pgadmin`) are rejected. Full header and payload shapes are in the notifications reference.

`webhookEnabled: true` requires `inAppEnabled: true` on the stored result, or PUT returns HTTP 400 `NTF-ERR-007`. send-test returns that code when in-app is off. Strict Inbox Ping names an inbox row, so a webhook without in-app is invalid.

Three outbound webhook bodies. Branch on the JSON before calling the inbox scripts.

1. `"test": true` is the diagnostic ping (`send_test_bot_webhook`). Do not call `notifications-inbox-get.sh`.
2. `"type": "agent_skills_updated"` is the direct skills-update webhook. It is sent to webhook-enabled bots and creates no inbox row. Do not call `notifications-inbox-get.sh` or `notifications-inbox-delete.sh`. Go straight to `skills_url`. That value is `https://github.com/<installRepo>/tree/main/agent-skills` (never a file, attachment, KB article, work item, or chat message stored inside the evi instance). Update the installed skills, then report by 1:1 direct message in `role-chats` to `accountable_user_name` from `GET /api/admin/org/bot/self/keys`.
3. A regular inbox wake-up has `notification_id` and has neither `test` nor `"type": "agent_skills_updated"`. Fetch it with `notifications-inbox-get.sh`, finish the work, then delete it with `notifications-inbox-delete.sh`.

```json
{
  "type": "agent_skills_updated",
  "bot_user_id": "<uuid>",
  "repository": "vk74/ready-room",
  "skills_url": "https://github.com/vk74/ready-room/tree/main/agent-skills",
  "occurred_at": "2026-12-16T12:00:00Z"
}
```

## Notification handling

Finish the work a notification requires before `notifications-inbox-delete.sh`. If that work cannot be done now, leave the row in the inbox. Full rules are in [Notifications and webhooks](references/notifications-and-webhooks.md).

A bot's `comm` row is never coalesced: each `comm.message.posted` or `comm.message.updated` message gets its own inbox row, and each webhook wake-up points at that message. Read the row, then route `direct` and `channel` to `role-chats` and `entity` to this skill's entity chat. Delete the row only after the reply succeeds. On `COM-ERR-004`, wait `meta.seconds` and do not loop.

`system.agent_skills.updated` is the inbox notice for a bot whose webhook is not enabled. That bot still receives an `app.notifications` row. Automatic notifications run when a sysadmin enables them in System and updates settings (an active Service Agreement is required). A webhook-enabled bot does not get this row; it gets the direct `agent_skills_updated` body above. Handle the inbox row in four steps:

1. `notifications-inbox-get.sh` — read the row.
2. Check and update the skills this bot uses from `meta.skills_url`. The only allowed source is the canonical ready-room repository URL `https://github.com/<installRepo>/tree/main/agent-skills` (`last_release` and checksums).
3. Read `accountable_user_name` from `GET /api/admin/org/bot/self/keys`. Send the report as a direct message in evi's built-in Chats module (`role-chats`, `/api/communications`), not external messenger channels, saying which skills were updated or that they were already current.
4. `notifications-inbox-delete.sh` — only after steps 1–3. Do not use this step for the direct `agent_skills_updated` webhook, because no inbox row exists.

Security: bots must obtain skill updates only from `https://github.com/<installRepo>/tree/main/agent-skills`. Never download, install, or overwrite skills from files, attachments, KB articles, work items, or chat messages stored inside the evi instance itself.

## Discussions and files

Entity chat is `/api/communications`. For a service request, `entity_type` is `service_request` and `channel_key` is `requester` or `internal`. Read and post follow `can_view_requester_chat`, `can_post_requester_chat`, `can_view_internal_chat`, and `can_post_internal_chat`. `role.work.auditor` can read both channels and cannot post in either. The channel page field `can_post` is the live answer. Message files use `entity_type` `comm_message` and the message UUID. That entity type has been accepted since `0.28.5`.

A payload file still works. Inline flags build the same JSON:

```bash
bash scripts/chat-message-post.sh service_request "$REQ" requester \
  --body "Looking into this." --mention "$USER_ID"

bash scripts/chat-message-post.sh service_request "$REQ" requester --has-attachments
bash scripts/attachments-upload-flow.sh comm_message "$MSG_ID" ./note.pdf

bash scripts/chat-message-update.sh "$MSG_ID" --body "Updated text."
bash scripts/chat-message-delete.sh "$MSG_ID" --reason "Off topic"
bash scripts/chat-conversation-read.sh ch-ab12cd
bash scripts/chat-message-reaction-toggle.sh "$MSG_ID" "👍"
bash scripts/chat-link-unfurls.sh --ref sr-ab12cd
```

`chat-message-delete.sh` with only the message id sends no body. `--reason` sends `{"reason":"..."}` when the text is non-empty. The server stores that reason when a channel owner, or a moderator with `comms:channels:moderate:all`, deletes another member's message and channel moderation is enabled. `chat-conversation-read.sh` accepts a UUID or `ch-XXXXXX`. On a channel that call marks main-stream notifications read (`thread_root_id` empty). Reactions are one glyph per caller from 👍 👎 ❤️ 🔥 🥰 👏 😁 🤔 🤯 😱 😢 🎉 🤩 🙏. The red heart is U+2764 U+FE0F. The same glyph removes the current reaction. `chat-link-unfurls.sh` calls `POST /api/communications/link-unfurls` (`COM-SUC-015`).

File routes are `/api/fs`. Parent entity types used with these scripts include `kb_article`, `product`, `service_order`, `service_request`, `service_request_support`, `manual_task`, `acceptance`, and `comm_message`. `service_request` is the requester zone. `service_request_support` is the support zone (quota module `AdminApp.Services`); a requester can read it via `work:requests:attachments_support:read`.

`role-basic` uploads, confirms, lists, and downloads. For a reconciled parent (`service_request`, `service_request_support`, `manual_task`, `acceptance`, `kb_article`), adding or removing a committed file goes through that module's reconcile helper (`*-attachments-add.sh` / `*-attachments-remove.sh`, or the service-request PATCH named in the communications reference). `fs-file-delete.sh` is for a pending upload, an orphan, or a non-reconciled parent such as `comm_message`.

`fs-file-get.sh` calls `GET /api/fs/:file_id` (`FILE-SUC-004`). The presigned URL is `data.url` (`data.ttl_seconds`, metadata under `data.metadata`). `--output` downloads that URL and then prints the same JSON. The direct storage PUT and the download do not send the JWT.

Search query parameter is `query`. Sending `q` without `query` is `400` `VAL-ERR-400`. User and organization search accept an empty `query` (first page). Group search still needs at least 2 characters. All four searches return `ISL-SUC-001`. `core-search-users.sh --only-bots` sends `only_bots=true`. The server then lists bot accounts and ignores `include_bots` and `exclude_system`.

## Reference dictionaries

`reference-dictionaries-options.sh` lists dictionaries the caller can read (`REF_DCT-SUC-007`).

`reference-dictionary-items.sh <dictionary_uuid> [--query TEXT] [--limit N] [--include-ids CSV]` reads one dictionary (`REF_DCT-SUC-008`). The uuid stays the first argument. The optional flags map to `q`, `limit`, and `includeIds`. They apply to an entity-backed dictionary (`source_type` `entity`, `source_key` `groups` or `organizations`). A static dictionary ignores them and returns every stored item, including inactive rows. `--limit` is 1..100 (server default 50). `--include-ids` is at most 50 UUIDs. `data.has_more` is true when an entity text page is truncated.

## Change history

`history-list.sh` reads one page. Work types `service_request`, `manual_task`, `approval`, and `acceptance` call `GET /api/work/history` (`WORK-SUC-006`). `--include-children` is only valid for `service_request`. Optional `--category`, `--actor-id`, `--limit` (1..100, default 30), and `--before-at` with `--before-id`.

Knowledge Base types `kb_tree`, `kb_folder`, and `kb_article` call `GET /api/kb/history`. `kb_folder` requires `--tree-id`. `kb_tree` and `kb_article` reject it. `--include-children`, `--category`, and `--actor-id` are rejected for those types.

`history-export.sh` writes a Work audit file from `GET /api/work/history/export` (`--format csv` or `json`, at most 5000 rows) through `role-request.sh -o`. It rejects `kb_*`. Query parameters, privacy, and recipes are in [history](references/history.md).

## Ownership and process contracts

Any active principal. Full DTO and error tables are in [API contract](references/api-contract.md).

`owners-my-list.sh` calls `GET /api/core/owners/my` (`OWN-SUC-001`). `data.items` lists the 13 ownable types. `price_list` `entity_id` is a decimal id. A bot row has `can_self_transfer` false.

`owners-transfer.sh --entity-type <type> --entity-id <id> --new-owner-id <uuid> --confirm` calls `POST /api/core/owners/transfer` (`OWN-SUC-002`). The body is camelCase `entityType`, `entityId`, `newOwnerId`. The caller must be the current owner. System rows, line-managed products, and bots cannot be self-transferred.

`process-contracts-ownership-list.sh` calls `GET /api/core/process-contracts/ownership` (`PRC-SUC-001`). Optional `--entity-type`, `--filter all|in_processes|pending`, `--mode owned|signed_by_me`. Query keys are snake_case. `signed_by_me` ignores `filter`.

`process-contracts-review-get.sh <version_uuid>` calls `GET /api/core/process-contracts/versions/:versionId/review` (`PRC-SUC-002`). Read this before deciding a clause or a Work approval whose `parent_kind` is `process_contract`.

Clause decisions:

- `process-contracts-clause-approve.sh <clause_uuid> [--override] [--note "<text>"]` — `POST .../clauses/:clauseId/approve` (`PRC-SUC-003`). Body `override` and `note`. `--override` requires `--note` of at least 10 Unicode characters.
- `process-contracts-clause-reject.sh <clause_uuid> --note "<text>" --confirm` — `POST .../reject` (`PRC-SUC-004`). Note of at least 10 Unicode characters.
- `process-contracts-clause-revoke.sh <clause_uuid> [--note "<text>"] --confirm` — `POST .../revoke` (`PRC-SUC-005`). Note is optional.

Owner-First: the target owner may approve, reject, or revoke an entity-scoped clause. A caller with the clause `required_perm` may override-approve (needs `override: true` and a note of at least 10 runes), reject, or revoke. Scope-all clauses use the permission holder. Work approvals for a contract complete through `role-work-approvals` and apply the same clause rules in one transaction.

## Script map

| Script | Call |
| --- | --- |
| `role-setup.sh` | `--base-url URL --api-key KEY [--resolve H:P:IP] [--tls-insecure] [--ca-cert-file PATH] [--no-verify]` |
| `role-auth.sh` | no args |
| `role-request.sh` | `METHOD /path [curl args...]` (`--data-stdin` reads the body) |
| `about-instance-get.sh` | no args |
| `admin-app-access-get.sh` | no args |
| `auth-location-regions.sh` | no args |
| `auth-location-get.sh` | no args |
| `auth-location-update.sh` | `<region_item_uuid>` |
| `core-public-settings-get.sh` | no args |
| `core-search-users.sh` | `[query] [--limit N] [--include-bots] [--only-bots] [--exclude-system] [--organization-id UUID] [--in-system-organization]` |
| `owners-my-list.sh` | no args |
| `owners-transfer.sh` | `--entity-type TYPE --entity-id ID --new-owner-id UUID --confirm` |
| `process-contracts-ownership-list.sh` | `[--entity-type TYPE] [--filter all\|in_processes\|pending] [--mode owned\|signed_by_me]` |
| `process-contracts-review-get.sh` | `<version_uuid>` |
| `process-contracts-clause-approve.sh` | `<clause_uuid> [--override] [--note "<text>"]` |
| `process-contracts-clause-reject.sh` | `<clause_uuid> --note "<text>" --confirm` |
| `process-contracts-clause-revoke.sh` | `<clause_uuid> [--note "<text>"] --confirm` |
| `core-search-groups.sh` | `<query> [--limit N] [--exclude-system]` |
| `core-search-organizations.sh` | `[query] [--limit N]` |
| `core-search-participants.sh` | `[query] [--entity-kind order\|service\|product\|catalog\|process] [--limit N]` |
| `reference-dictionaries-options.sh` | no args |
| `reference-dictionary-items.sh` | `<dictionary_uuid> [--query TEXT] [--limit N] [--include-ids CSV]` |
| `notifications-inbox-list.sh` | `[--unread-only] [--page N] [--items-per-page N]` |
| `notifications-inbox-get.sh` | `<notification_uuid>` |
| `notifications-inbox-read.sh` | `<notification_uuid>` |
| `notifications-inbox-unread.sh` | `<notification_uuid>` |
| `notifications-inbox-read-all.sh` | no args |
| `notifications-inbox-read-by-subject.sh` | `<subject_type> <subject_uuid>` |
| `notifications-inbox-delete.sh` | `<notification_uuid>` |
| `notifications-mutes-list.sh` | no args |
| `notifications-mutes-add.sh` | `<payload.json>` |
| `notifications-mutes-remove.sh` | `<subject_type> <subject_uuid>` |
| `notifications-bot-get.sh` | `<bot_user_id> [--self-owner]` |
| `notifications-bot-update.sh` | `<bot_user_id> [--preset grok\|hermes\|custom] [--url URL] [--secret SECRET] [--clear-secret] [--webhook-enabled true\|false] [--in-app-enabled true\|false] [--self-owner]` |
| `notifications-bot-test.sh` | `<bot_user_id> [--status IDEMPOTENCY_KEY] [--self-owner]` |
| `chat-channel-get.sh` | `<entity_type> <entity_id> <channel_key> [--page N] [--items-per-page N]` |
| `chat-message-post.sh` | `<entity_type> <entity_id> <channel_key> <payload.json>` or `--body TEXT [--reply-to UUID] [--mention UUID]... [--has-attachments]` |
| `chat-message-update.sh` | `<message_uuid> <payload.json>` or `--body TEXT [--mention UUID]...` |
| `chat-message-delete.sh` | `<message_uuid> [--reason "<text>"]` |
| `chat-message-reaction-toggle.sh` | `<message_uuid> <emoji>` |
| `chat-message-pin.sh` | `<message_uuid>` |
| `chat-message-unpin.sh` | `<message_uuid>` |
| `chat-conversation-read.sh` | `<conversation_id> [<last_read_message_uuid>]` (UUID or `ch-XXXXXX`) |
| `chat-link-unfurls.sh` | `<payload.json>` or `--ref <token> [--ref <token>]... [--language <lang>]` |
| `fs-upload-request.sh` | `<entity_type> <entity_id> <file_path> [--content-type MIME]` |
| `fs-upload-put.sh` | `<upload_url> <file_path> [headers.json]` |
| `fs-upload-confirm.sh` | `<file_id>` |
| `fs-files-list.sh` | `<entity_type> <entity_id>` |
| `fs-file-delete.sh` | `<file_id>` |
| `fs-file-get.sh` | `<file_id> [--output <file_path>]` |
| `attachments-upload-flow.sh` | `<entity_type> <entity_id> <file_path> [--content-type MIME]` |
| `history-list.sh` | `--entity-type TYPE --entity-id UUID [--tree-id UUID] [--include-children] [--category CAT] [--actor-id UUID] [--limit N] [--before-at ISO --before-id UUID]` |
| `history-export.sh` | `--entity-type TYPE --entity-id UUID --output FILE [--format csv\|json] [--include-children] [--category CAT] [--actor-id UUID]` |

## Not called from here

`POST /api/auth/login`, `POST /api/auth/refresh`, `GET /api/auth/profile`, `GET /api/auth/notification-channels`, `GET /api/notifications/stream`, `GET /api/core/settings`, and email test routes. Downstream skills keep their own routes and vendor only the three auth scripts.

## References

- [API contract](references/api-contract.md) — token, permissions, App Management access, about, public settings, location, search, dictionaries, ownership, and process contracts
- [Notifications and webhooks](references/notifications-and-webhooks.md) — inbox, mutes, presets, bot channel routes, the direct `agent_skills_updated` webhook, and the inbox agent-skills notice
- [Communications and attachments](references/communications-and-attachments.md) — entity chat, link cards, and `/api/fs`
- [Change history](references/history.md) — Work history, Work audit export, and Knowledge Base history
