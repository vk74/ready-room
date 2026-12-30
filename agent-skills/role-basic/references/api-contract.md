# API contract — authentication, instance, settings, directory, dictionaries

<!--
version: 0.29.20
Short description: Token exchange, permissions, about, public settings, location, item-selector search, ownership, process contracts, and reference dictionaries for role-basic.
File: api-contract.md
Last release: 0.29.20

Changes in v0.29.20:
- Change history is GET /api/work/history and GET /api/kb/history, wrapped by history-list.sh. The contract lives in history.md.

Changes in v0.29.19:
- GET /api/admin/app/access (ADM_APP-SUC-001) reports services.canViewSection, forms.canViewSection, forms.canCreateServiceRequest, and products.canViewSection. Bots without a global role.adminApp.* role call this probe before role-admin-app-{services,forms,products}-*.
- The same probe also returns catalogSections.canViewSection and processes.canViewSection.
- search-users accepts only_bots=true. only_bots ignores include_bots and exclude_system.
- Documents GET /api/core/owners/my, POST /api/core/owners/transfer, and the five /api/core/process-contracts routes.

Changes in v0.29.14:
- Location routes: GET /api/auth/location/regions, GET /api/auth/location, POST /api/auth/location/update (LOC-SUC-001). Bots and standard accounts set their own location_id. Catalog returns HTTP 428 CAT-ERR-002 until that id resolves.
- GET /api/reference/dictionaries/:id/items accepts optional q, limit, and includeIds for an entity-backed dictionary.

Changes in v0.29.7:
- GET /api/admin/org/bot/self/keys includes bot_is_privileged on each key. It is true when the bot is an active member of any active system group other than role.users.registered.

Changes in v0.28.18:
- Scope now includes Work and Knowledge Base change history. The contract lives in history.md. Chat and file rules for this release live in communications-and-attachments.md.

Changes in v0.28.13:
- Contract for the unified role-basic skill, including rate-limit retry metadata, self-key fields, about, public settings, organization and participant search, and dictionary reads.
-->

Reference for `role-basic` auth, instance, settings, location, directory search, and dictionaries. JSON APIs use one envelope. Protected calls go through `scripts/role-request.sh`.

Change history (`GET /api/work/history`, `GET /api/kb/history`) is wrapped by `history-list.sh`. Parameters, privacy, and error codes are in [history](history.md). This file does not repeat that contract. Entity chat and `/api/fs`, including `service_request_support` and the reconcile rule, are in [communications and attachments](communications-and-attachments.md).

## Envelope

```json
{"success": true, "code": "BOT_AUTH-SUC-001", "data": {}}
```

```json
{"success": false, "code": "RTE-ERR-429", "meta": {"retryAfter": 5}}
```

Branch on `success` and `code`. `meta` is present when the handler attaches it. List payloads sometimes put pagination inside `data`.

Request bodies are camelCase except the documented snake_case query keys (`query`, `limit`, `include_bots`, `only_bots`, `exclude_system`, `organization_id`, `in_system_organization`, `entity_kind`, `entity_type`, `filter`, `mode`). Responses are snake_case. Do not copy response keys back into request bodies.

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

## GET /api/admin/app/access

Script: `admin-app-access-get.sh`. Any active account or bot. Success `ADM_APP-SUC-001`:

```json
{
  "success": true,
  "code": "ADM_APP-SUC-001",
  "data": {
    "services": { "canViewSection": true },
    "forms": { "canViewSection": true, "canCreateServiceRequest": false },
    "products": { "canViewSection": true },
    "catalogSections": { "canViewSection": true },
    "processes": { "canViewSection": false }
  }
}
```

| Field | Notes |
| --- | --- |
| `data.services.canViewSection` | Admin Services section is open through global RBAC or local card ownership |
| `data.forms.canViewSection` | Admin Forms section is open through global RBAC or local card/entity ownership |
| `data.forms.canCreateServiceRequest` | Caller may create a catalog-binding service-request form |
| `data.products.canViewSection` | Admin Products section is open through global RBAC or local card ownership |
| `data.catalogSections.canViewSection` | Admin Catalog Sections section is open through `adminApp:module:access` plus `read:all`, or local catalog-section access. A disabled catalog bundle returns false |
| `data.processes.canViewSection` | Admin Processes section is open through `adminApp:module:access` plus `adminApp:processes:read:all`, or local process access |

A missing JWT is `AUT-ERR-401`. A section-check failure is `SYS-ERR-500`. Bots without a global `role.adminApp.*` role call this probe before using `role-admin-app-{services,forms,products}-*`.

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

Script: `core-search-users.sh [query] [--limit N] [--include-bots] [--only-bots] [--exclude-system] [--organization-id UUID] [--in-system-organization]`.

| Query | Rule |
| --- | --- |
| `query` | Optional. Empty lists the first page. The server accepts any non-empty length. This script still requires empty or at least 2 characters |
| `limit` | 1..100. Default 20 |
| `include_bots` | `true` adds bots. Default omits them. Ignored when `only_bots` is true |
| `only_bots` | `true` lists bot accounts only. Ignores `include_bots` and `exclude_system` |
| `exclude_system` | `true` drops system accounts. Ignored when `only_bots` is true |
| `organization_id` | UUID. Members of that organization |
| `in_system_organization` | `true` limits to the system organization. When both organization filters are present, the server applies this one and ignores `organization_id` |

The handler also accepts `staff_only` and `exclude_privileged_bots`. This script does not send those keys. `exclude_privileged_bots` applies only together with `only_bots`.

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

## Location

Any active principal, standard account or bot. These routes read and write that caller's own `location_id`. No extra RBAC key is required.

### GET /api/auth/location/regions

Script: `auth-location-regions.sh`. Success `LOC-SUC-001`.

`data.regions` is the array of selectable region item UUIDs. `data.dictionary` is the regions dictionary, or `null` when that dictionary is missing. An item is selectable when the dictionary and the item are active, every ancestor is active, and, when `selection_mode` is `leaf_only`, the item has no children. Pass an id from `data.regions` to the update script. A server failure is `SYS-ERR-500`.

### GET /api/auth/location

Script: `auth-location-get.sh`. Success `LOC-SUC-001`. `data.location` is the caller's region item UUID, or `null` when `location_id` is unset. A missing JWT is `AUT-ERR-401`. A server failure is `SYS-ERR-500`.

Catalog endpoints return HTTP 428 `CAT-ERR-002` until `location_id` resolves to a regions-dictionary item. Set it before those calls.

### POST /api/auth/location/update

Script: `auth-location-update.sh <region_item_uuid>`. The script checks the UUID, then sends this body with `Content-Type: application/json` through `--data-stdin`:

```json
{"location": "<uuid>"}
```

Success `LOC-SUC-001` with `data.location` set to the stored region item UUID. A bot and a standard account each update their own row. An empty or whitespace `location`, a non-UUID, or an id that is not selectable is HTTP 400 `VAL-ERR-400`. A rejected value may include `meta.detail`. Malformed JSON is the same code.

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

Script: `reference-dictionary-items.sh <dictionary_uuid> [--query TEXT] [--limit N] [--include-ids CSV]`. The uuid stays the first argument. Success `REF_DCT-SUC-008`. `data` is the dictionary plus `items`.

Dictionary fields: `dictionary_id`, `code`, `structure_type`, `selection_mode`, `sort_mode`, `is_active`, `translations`, `source_type`, `source_key`, `has_more`, and `items`.

Each item: `item_id`, `dictionary_id`, `parent_item_id`, `code`, `translations` (language code to `{label, description}`), `sort_order`, `is_active`, `created_at`, `updated_at`.

A static dictionary (`source_type` `static`) ignores `q`, `limit`, and `includeIds`. The response lists every stored item, including inactive ones, and `has_more` is false. Filter `is_active` on the client when a form should show only active choices.

An entity-backed dictionary (`source_type` `entity`, `source_key` `groups` or `organizations`) uses these query parameters. The script encodes each value with `jq -sRr @uri`.

| Query | Script flag | Rule |
| --- | --- | --- |
| `q` | `--query TEXT` | Trimmed search text. Omitted when the text is empty |
| `limit` | `--limit N` | Integer 1..100. Omitted, the server uses 50. A non-integer or a value below 1 also becomes 50. The search clamps a larger value to 100. The script refuses a value outside 1..100 |
| `includeIds` | `--include-ids CSV` | Comma-separated UUIDs, at most 50. The server keeps unique canonical ids, skips blanks and invalid ids, and merges the rest onto the page, including an inactive row that still matches the source config and a row outside the text page. `has_more` describes the text page before that merge |

The entity page itself is active rows only. A bad dictionary id is `VAL-ERR-001`. An unknown id is `404` `REF_DCT-ERR-002`. A read the caller may not perform is `AZN-ERR-403`. A database or source failure is `REF_DCT-ERR-001`.

## Ownership

Any active principal. No extra RBAC key. Request JSON is camelCase. Response JSON is snake_case.

The 13 ownable `entity_type` values: `organization`, `product`, `product_line`, `reference_dictionary`, `catalog_section`, `price_list`, `service`, `work_item_form`, `process`, `group`, `kb_tree`, `comm_channel`, `bot`.

`entity_id` is a UUID except `price_list`, whose id is a decimal string (`price_list_id`).

### GET /api/core/owners/my

Script: `owners-my-list.sh`. Success `OWN-SUC-001`. `data.items` is an array (empty when the caller owns nothing).

| Field | Notes |
| --- | --- |
| `entity_type`, `entity_id` | Type and id |
| `title`, `code` | Display title and code |
| `is_system` | System organization, system group, system dictionary, or reserved HELP-KB tree |
| `inherited_from_line` | Product whose owner is managed by its product line |
| `can_self_transfer` | False for system rows, line-managed products, and bots |
| `inherited_parent_id`, `inherited_parent_title` | Present when inherited from a product line |

A missing JWT is `AUT-ERR-401`. A list failure is `SYS-ERR-500`.

### POST /api/core/owners/transfer

Script: `owners-transfer.sh --entity-type <type> --entity-id <id> --new-owner-id <uuid> --confirm`. The script refuses to call the API without `--confirm` and prints a stderr warning first.

```json
{"entityType": "process", "entityId": "<uuid>", "newOwnerId": "<uuid>"}
```

Success `OWN-SUC-002`:

```json
{"success": true, "code": "OWN-SUC-002", "data": {"entity_type": "process", "entity_id": "<uuid>", "new_owner_id": "<uuid>"}}
```

The caller must be the current owner. The new owner is validated with the assign rules for that type (staff, bot, system, active). A successful transfer of a type other than `group` or `organization` may notify the new owner when active process contracts reference the entity.

| HTTP | Code | When |
| --- | --- | --- |
| 400 | `OWN-ERR-400-TRANSFER-BAD-REQUEST` | Bind failure, empty field, non-UUID `newOwnerId`, or unknown `entityType` |
| 400 | `OWN-ERR-400-TRANSFER-UNSUPPORTED` | No transfer handler is registered for that type |
| 400 | `OWN-ERR-400-TRANSFER-BOT` | `entityType` is `bot` |
| 400 | `OWN-ERR-400-NOT-FOUND` | New owner account does not exist |
| 400 | `OWN-ERR-400-NOT-STAFF` | Staff-owned type and the new owner is not staff |
| 400 | `OWN-ERR-400-NOT-ACTIVE` | New owner is not active |
| 400 | `OWN-ERR-400-BOT-DISALLOWED` | That type does not allow a bot owner |
| 400 | `OWN-ERR-400-SYSTEM-DISALLOWED` | That type does not allow a system owner |
| 401 | `AUT-ERR-401` | Missing or invalid JWT |
| 403 | `OWN-ERR-403-NOT-OWNER` | Caller is not the current owner |
| 403 | `OWN-ERR-403-TRANSFER-SYSTEM` | System entity cannot be self-transferred |
| 404 | `OWN-ERR-404-NOT-FOUND` | Entity row does not exist |
| 409 | `OWN-ERR-409-TRANSFER-LINE` | Product owner is managed by its product line |
| 500 | `SYS-ERR-500` | Server failure |

`OWN-ERR-409-OWNS-ENTITIES` is an offboarding guard on other routes. These two owner routes do not return it.

## Process contracts

Any active principal. Query keys are snake_case. Request bodies are camelCase. Response JSON is snake_case. Note length is Unicode runes after trim (`minDecisionNoteRunes` is 10).

### GET /api/core/process-contracts/ownership

Script: `process-contracts-ownership-list.sh [--entity-type <type>] [--filter all|in_processes|pending] [--mode owned|signed_by_me]`.

| Query | Rule |
| --- | --- |
| `entity_type` | Optional. One type. Omitted lists every type |
| `filter` | `all` (default), `in_processes`, or `pending`. Any other value is `VAL-ERR-001` |
| `mode` | `owned` (default) or `signed_by_me`. Any other value is `VAL-ERR-001` |

Success `PRC-SUC-001`. `data.items` rows reuse the owned-entity fields and add `contracts`: `pending_count`, `approved_count`, `revoked_count`, `rejected_count`, `clauses`.

`mode=owned` lists entities the caller owns. `in_processes` drops rows with no clauses. `pending` drops rows with `pending_count` 0.

`mode=signed_by_me` lists entity-scoped clauses this caller has decided. The handler still accepts `filter`, but `listSignedByMe` does not apply it.

### GET /api/core/process-contracts/versions/:versionId/review

Script: `process-contracts-review-get.sh <version_uuid>`. Success `PRC-SUC-002`. `data` fields: `process_id`, `process_code`, `process_name`, `version_id`, `version_number`, `version_status`, `definition`, `diagram`, `contract_bounds`, optional `bound_entity_labels`, and `contract`.

`contract` fields: `version_id`, `status`, `definition_sha256`, `submitted_by`, `submitted_at`, `activated_at`, `clauses`.

This route loads the stored contract. A draft with no stored row is `PRC-ERR-001`. Review is allowed for the process owner, `adminApp:processes:read:all`, a sysadmin, a staff caller with a local designer/operator/viewer role, a holder of a clause `required_perm`, or the owner of a clause target entity.

### Clause object

Each clause includes `id`, `version_id`, optional process metadata (`process_id`, `process_code`, `process_name`, `version_number`), `clause_key`, `boundary`, `action_key`, `scope_kind`, target fields, `required_perm`, `source_element_ids`, `status`, decision fields, `work_approval_id`, `work_approval_number`, optional `group_bots`, `events`, `can_approve`, `can_override`, `can_reject`, `can_revoke`, and optional approver-group and `action_label` fields.

### POST /api/core/process-contracts/clauses/:clauseId/approve

Script: `process-contracts-clause-approve.sh <clause_uuid> [--override] [--note "<text>"]`.

```json
{"override": false, "note": ""}
```

Success `PRC-SUC-003`. `data` is the updated clause. An empty body is accepted (`override` false, empty note).

Owner-First approve:

- Entity-scoped clause and the caller is the target owner: approve as `owner`. `override` is not required. Note is optional.
- Scope-all clause and `can_approve`: approve as `module_admin`. Note is optional.
- Otherwise, if `can_override`: `override` must be true and the note must be at least 10 runes. Mode is `admin_override`.
- Otherwise `PRC-ERR-002`.

`--override` on the script requires `--note` of at least 10 Unicode characters.

### POST /api/core/process-contracts/clauses/:clauseId/reject

Script: `process-contracts-clause-reject.sh <clause_uuid> --note "<text>" --confirm`.

```json
{"note": "Does not match the published service."}
```

Success `PRC-SUC-004`. The note must be at least 10 runes. Reject requires `can_reject`. A malformed body is `REQ-ERR-001`. Rejecting a pending clause sets the contract to `rejected`. A `pending_approval` version is retired. Open Work approvals for that version are cancelled.

### POST /api/core/process-contracts/clauses/:clauseId/revoke

Script: `process-contracts-clause-revoke.sh <clause_uuid> [--note "<text>"] --confirm`. Body `{"note":"..."}` or `{}`. Success `PRC-SUC-005`. The clause must be `approved` (`PRC-ERR-007` otherwise). Revoke requires `can_revoke`. The note is optional and has no minimum length. Revoke sets the contract to `revoked`. An `active` version is paused. Open Work approvals for that version are cancelled.

### Process-contract codes

| HTTP | Code | When |
| --- | --- | --- |
| 200 | `PRC-SUC-001` | Ownership list |
| 200 | `PRC-SUC-002` | Review fetched |
| 200 | `PRC-SUC-003` | Clause approved |
| 200 | `PRC-SUC-004` | Clause rejected |
| 200 | `PRC-SUC-005` | Clause revoked |
| 400 | `REQ-ERR-001` | Approve, reject, or revoke body could not be bound |
| 400 | `VAL-ERR-001` | Unknown `filter` or `mode` |
| 400 | `PRC-ERR-003` | Decision is not approve or reject |
| 400 | `PRC-ERR-004` | Reject note, or override-approve note, shorter than 10 runes |
| 400 | `PRC-ERR-005` | Override approve without `override: true` |
| 401 | `AUT-ERR-401` | Missing or invalid JWT |
| 403 | `PRC-ERR-002` | Caller may not review, decide, or revoke |
| 404 | `PRC-ERR-001` | Version, clause, or stored contract is missing |
| 409 | `PRC-ERR-006` | Clause is not pending |
| 409 | `PRC-ERR-007` | Clause is not approved |
| 409 | `PRC-ERR-008` | Defined as contract-not-pending. These five routes do not emit it |
| 409 | `PRC-ERR-009` | Version is not `pending_approval`. Used by withdraw, which this skill does not call |
| 409 | `PRC-ERR-010` | Conflict on preview, submit, or runtime verify. These five routes do not emit it |
| 500 | `SYS-ERR-500` | Server failure, including a non-UUID path id that Postgres rejects |

`PRC-SUC-006` (draft preview) and `PRC-SUC-007` (pending withdraw) belong to admin process-editor routes. This skill does not call them.

A Work approval with `parent_kind` `process_contract` is decided in `role-work-approvals`. Completing that PATCH runs the same clause decision in the same transaction and can return these `PRC-ERR-*` codes.

## Not wrapped here

`POST /api/auth/login`, `POST /api/auth/refresh`, `GET /api/auth/profile`, `GET /api/auth/notification-channels`, `GET /api/core/settings`, dictionary editor routes, and issuing or revoking API keys. Service-request reconcile PATCH routes stay in `role-work-service-requests`. Knowledge Base writes stay in the KB skills. `history-list.sh` is the `role-basic` reader for `GET /api/kb/history`; it does not replace the rest of `role-kb-reader`. Admin process-editor contract preview, submit, and withdraw stay in the process admin skills.
