# API contract — authentication, instance, settings, directory, dictionaries

<!--
version: 0.29.7
Short description: Token exchange, permissions, about, public settings, item-selector search, and reference dictionaries for role-basic.
File: api-contract.md
Last release: 0.29.7

Changes in v0.29.7:
- GET /api/admin/org/bot/self/keys includes bot_is_privileged on each key. It is true when the bot is an active member of any active system group other than role.users.registered.

Changes in v0.28.18:
- Scope now includes Work and Knowledge Base change history. The contract lives in history.md. Chat and file rules for this release live in communications-and-attachments.md.

Changes in v0.28.13:
- Contract for the unified role-basic skill, including rate-limit retry metadata, self-key fields, about, public settings, organization and participant search, and dictionary reads.
-->

Reference for `role-basic` auth, instance, settings, directory search, and dictionaries. JSON APIs use one envelope. Protected calls go through `scripts/role-request.sh`.

Change history (`GET /api/work/history`, `GET /api/work/history/export`, `GET /api/kb/history`) is wrapped by `history-list.sh` and `history-export.sh`. Parameters, privacy, the raw export body, and error codes are in [history](history.md). This file does not repeat that contract. Entity chat and `/api/fs`, including `service_request_support` and the reconcile rule, are in [communications and attachments](communications-and-attachments.md).

## Envelope

```json
{"success": true, "code": "BOT_AUTH-SUC-001", "data": {}}
```

```json
{"success": false, "code": "RTE-ERR-429", "meta": {"retryAfter": 5}}
```

Branch on `success` and `code`. `meta` is present when the handler attaches it. List payloads sometimes put pagination inside `data`.

Request bodies are camelCase except the documented snake_case query keys (`query`, `limit`, `include_bots`, `exclude_system`, `organization_id`, `in_system_organization`, `entity_kind`). Responses are snake_case. Do not copy response keys back into request bodies.

## API key

```text
bkey_<key_id>_<secret>
```

`key_id` is the UUID in `app.api_keys.id`. `secret` is 64 hex characters. Only the SHA-256 of the full key is stored. The cache file name uses `key_id`, not the secret.

## POST /api/auth/bot/token

Public. No JWT. The body is sent on curl stdin so the key is not a process argument.

```json
{"api_key": "bkey_<key_id>_<secret>"}
```

Success HTTP 200 `BOT_AUTH-SUC-001`:

| Field | Notes |
| --- | --- |
| `data.accessToken` | RS256 JWT |
| `data.accessTokenExpires` | Unix seconds |
| `data.tokenType` | `Bearer` |

There is no refresh token. Claims include `uid`, `tv`, and `akid`. Expiry is `min(access token lifetime, api_key expires_at)`. The scripts treat the token as expired 60 seconds early.

| HTTP | Code | When |
| --- | --- | --- |
| 400 | `BOT_AUTH-ERR-400` | Missing `api_key` or malformed JSON |
| 401 | `BOT_AUTH-ERR-401` | Unknown, revoked, expired, or inactive key. The message is the same for all of these |
| 429 | `RTE-ERR-429` | Rate limit. `meta.retryAfter` is seconds. Missing or non-positive becomes 5 in the scripts. The scripts sleep and retry at most twice when `retryAfter` is at most `MAX_RETRY_AFTER` (default 120) |
| 404 | route missing | Backend or `/api` proxy is not mounted. Stop |

## GET /api/admin/org/bot/self/keys

Active bot principal only. A non-bot receives `AZN-ERR-403`. Success `AKEY-SUC-001`:

```json
{"success": true, "code": "AKEY-SUC-001", "data": {"keys": [], "total": 0}}
```

Each element of `data.keys` has these fields and no others from this handler:

`id`, `bot_user_id`, `bot_username`, `bot_display_name`, `bot_is_privileged`, `name`, `token_prefix`, `status` (`active`, `expired`, or `revoked`), `issued_by_name`, `accountable_user_first_name`, `accountable_user_last_name`, `accountable_user_name`, `created_at`, `expires_at`, `last_used_at`, `last_used_ip`, `revoked_at`.

`bot_is_privileged` is a boolean. It is `true` when the bot is an active member of any active system group other than `role.users.registered`.

There is no `key_id` field. The key UUID is `id`. `data.total` is the length of `keys`. The secret is never returned.

## GET /api/auth/permissions

Success `PRM-SUC-001`:

```json
{"success": true, "code": "PRM-SUC-001", "data": {"permissions": ["settings:read:common"]}}
```

This is the RBAC key list. It does not describe Knowledge Base tree ACL (`GET /api/kb/access` in the KB skills). A missing JWT is `AUT-ERR-401`.

`GET /api/auth/profile` and `GET /api/auth/notification-channels` return `403` `PRF-ERR-403` when the principal is a bot.

Protected-route auth failure:

| HTTP | Code | When |
| --- | --- | --- |
| 401 | `AUT-ERR-401` | Missing, invalid, or expired JWT, or `tv` mismatch |

`role-request.sh` exchanges the API key again and retries that call once.

## GET /api/about/instance

Script: `about-instance-get.sh`. Success `ABT-SUC-001`. `data` fields:

| Field | Notes |
| --- | --- |
| `instance_id` | String |
| `deployed_at` | Timestamp |
| `last_updated_at` | Timestamp |
| `schema_version` | Installed schema |
| `postgres_version` | String |
| `registration_status` | String |
| `registered_at` | Timestamp or null |
| `organization_name` | String or null |
| `region` | String or null |

A query failure is `SYS-ERR-500`. This route is the instance row, not the sysadmin updates panel.

## GET /api/public/settings

Script: `core-public-settings-get.sh`. Anonymous. Success `STG-SUC-001` (not `SET-SUC-003`):

```json
{"success": true, "code": "STG-SUC-001", "data": {"settings": {}, "defaults": {}}}
```

`settings` and `defaults` are nested maps: section path, then setting name, then value. Public bootstrap values live in that tree, including `Application.System.Modules.*.module.enabled`, `KnowledgeBase.allow.*`, `allowed.languages`, and `languages.scope`. Read them by walking the nested object. Do not assume a flat key.

`GET /api/core/settings` is a different route. It requires a JWT, returns `STG-SUC-002`, and includes only sections `CanReadSettingsSection` allows (a principal with only `settings:read:common` does not receive every module). This skill does not call it.

## Directory search

All four routes require an active principal. The query parameter is `query`. If the client sends `q` and omits `query`, the handler returns HTTP 400 `VAL-ERR-400` so an empty search is not silent. `%`, `_`, and `\` in `query` are matched literally.

Success for every search is `ISL-SUC-001` (not `ITM-SUC-003` or `ITM-SUC-004`):

```json
{
  "success": true,
  "code": "ISL-SUC-001",
  "data": {"items": [], "total": 0}
}
```

`total` is the number of returned rows, not a directory-wide count. A bind failure is `VAL-ERR-400`.

### GET /api/core/item-selector/search-users

Script: `core-search-users.sh [query] [--limit N] [--include-bots] [--exclude-system] [--organization-id UUID] [--in-system-organization]`.

| Query | Rule |
| --- | --- |
| `query` | Optional. Empty lists the first page. A non-empty value must be at least 2 characters or the server returns `VAL-ERR-400` |
| `limit` | 1..100. Default 20 |
| `include_bots` | `true` adds bots. Default omits them |
| `exclude_system` | `true` drops system accounts |
| `organization_id` | UUID. Members of that organization |
| `in_system_organization` | `true` limits to the system organization. When both organization filters are present, the server applies this one and ignores `organization_id` |

User items: `uuid`, `name` (display name, username fallback), `username`, `status` (`account_status`).

### GET /api/core/item-selector/search-groups

Script: `core-search-groups.sh <query> [--limit N] [--exclude-system]`.

`query` is required and must be at least 2 characters. `limit` default 20. Only active groups. Items set `username` equal to `name` and omit `status`. A system group still cannot be stored as `assigned_group_id` on a work update.

### GET /api/core/item-selector/search-organizations

Script: `core-search-organizations.sh [query] [--limit N]`.

Empty `query` lists the first page. A non-empty query shorter than 2 characters is `VAL-ERR-400`. `limit` default 20. Items use `uuid`, `name`, `username` (same as `name`). A system organization has `status` `system`.

### GET /api/core/item-selector/search-participants

Script: `core-search-participants.sh [query] [--entity-kind order|service|product|catalog|process] [--limit N]`.

Empty `query` is allowed. The server does not enforce a 2-character minimum here. `entity_kind` empty means every kind. Any other value is `VAL-ERR-400`. `limit` default 50, max 100.

Item fields: `uuid`, `participant_key`, `entity_kind`, `resolution_kind`, `name` (localized JSON object), `description` (localized JSON object). `name` and `description` stay raw localized JSON. Do not treat them as plain strings.

## Reference dictionaries

Any active principal. These are the consumer reads used by dynamic form fields, not the dictionary editor.

### GET /api/reference/dictionaries/options

Script: `reference-dictionaries-options.sh`. Success `REF_DCT-SUC-007`:

```json
{"success": true, "code": "REF_DCT-SUC-007", "data": {"items": []}}
```

Each item: `dictionary_id`, `code`, `sort_mode`, `is_active`, `translations` (language code to `{name, description}`), `active_items_count`.

The server returns active dictionaries. It also accepts an optional `includeId` query (a UUID) that adds that dictionary even when inactive. This script does not send `includeId`.

A database failure is `REF_DCT-ERR-001`.

### GET /api/reference/dictionaries/:id/items

Script: `reference-dictionary-items.sh <dictionary_uuid>`. Success `REF_DCT-SUC-008`. `data` is the dictionary plus `items`.

Dictionary fields: `dictionary_id`, `code`, `sort_mode`, `is_active`, `translations`.

Each item: `item_id`, `dictionary_id`, `parent_item_id`, `code`, `translations` (language code to `{label, description}`), `sort_order`, `is_active`, `created_at`, `updated_at`.

The SQL returns every item of that dictionary, including inactive ones. Filter `is_active` on the client when a form should show only active choices. A bad id is `VAL-ERR-001`. An unknown id is `404` `REF_DCT-ERR-002`.

## Not wrapped here

`POST /api/auth/login`, `POST /api/auth/refresh`, `GET /api/auth/profile`, `GET /api/auth/notification-channels`, `GET /api/core/settings`, dictionary editor routes, and issuing or revoking API keys. Service-request reconcile PATCH routes stay in `role-work-service-requests`. Knowledge Base writes stay in the KB skills. `history-list.sh` is the `role-basic` reader for `GET /api/kb/history`; it does not replace the rest of `role-kb-reader`.
