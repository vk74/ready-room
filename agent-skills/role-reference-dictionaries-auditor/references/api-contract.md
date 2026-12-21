# API contract — role-reference-dictionaries-auditor

<!--
version: 0.29.18
Short description: Management read contract for role-reference-dictionaries-auditor.
File: api-contract.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial contract for the five dictionary management GET routes.
- Query names and allowed filter values taken from ListDictionaries.
-->

Reference for `role-reference-dictionaries-auditor`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

JWT is acquired via `POST /api/auth/bot/token` (see `role-basic`). Dictionary routes stay available when Products and Services are disabled.

## Response envelope

Success:

```json
{
  "success": true,
  "code": "REF_DCT-SUC-001",
  "data": {}
}
```

Failure:

```json
{
  "success": false,
  "code": "AZN-ERR-403"
}
```

## Field naming

- Query parameters are camelCase (`itemsPerPage`, `searchQuery`, `statusFilter`, `structureTypeFilter`, `sourceTypeFilter`, `sortModeFilter`, `sortBy`, `sortDesc`, `nameLang`, `nameFallbackLang`, `includeIds`, `includeSystem`). `q` and `limit` stay short names.
- Response entities are snake_case (`dictionary_id`, `structure_type`, `source_type`, `can_manage_acl`).
- Pagination blocks use camelCase (`totalItems`, `totalPages`, `currentPage`, `itemsPerPage`).
- This skill sends no JSON bodies. Do not mirror response snake_case keys into write bodies in the admin skill.

## Scope behavior

`role.reference.dictionariesAuditor` holds `reference:module:access` and `reference:dictionaries:read:all`. That grant lists every dictionary.

A dictionary owner receives `reference:dictionaries:read:own`. List then returns only rows whose `owner_id` is the caller. Editor GET and usage GET return 403 `AZN-ERR-403` when the caller does not own that dictionary. Sources list and source-item search use the same read gate and are not filtered by owner.

`GET /api/core/visibility/fetch` is not in this skill. It requires `reference:dictionaries:manage_acl:all` or dictionary owner.

## Management endpoints

### `GET /api/reference/dictionaries`

- Script: `reference-dictionaries-list.sh`
- Permission: `reference:dictionaries:read`
- Success: `REF_DCT-SUC-001`
- `data`: `{ "dictionaries": [DictionarySummary], "pagination": Pagination }`
- Invalid `statusFilter`, `structureTypeFilter`, `sourceTypeFilter`, `sortModeFilter`, or `sortBy` is 400 `REF_DCT-ERR-003`. `sortBy=name` also requires `nameLang` and `nameFallbackLang` matching `^[a-z]{2,32}$`.
- `statusFilter=disabled` selects `is_active = false`. The handler does not accept `inactive`.
- `sortModeFilter` accepts `alphabetical` and `manual`. The handler does not accept `alpha`.
- Empty `sortBy` orders by `code`.

DictionarySummary fields: `dictionary_id`, `code`, `structure_type`, `selection_mode`, `sort_mode`, `is_active`, `is_system`, `owner_id`, `owner_username`, `owner_display_name`, `translations`, `items_count`, `active_items_count`, `usage_count`, `created_at`, `updated_at`, `source_type`, `source_key`, `source_config`, `can_manage_acl`.

### `GET /api/reference/dictionaries/:id/editor`

- Script: `reference-dictionary-editor-get.sh --id <uuid>`
- Permission: `reference:dictionaries:read`
- Success: `REF_DCT-SUC-001`
- `data`: `{ "dictionary": DictionaryEditor }`
- A malformed id is 400 `REF_DCT-ERR-003`. A missing row is 404 `REF_DCT-ERR-002`. Own-scope on a dictionary the caller does not own is 403 `AZN-ERR-403`.
- Static `items[]` is the stored set, including inactive rows, ordered by `sort_order`, then `code`.
- Entity `items[]` is a preview of at most 100 source rows under the saved config, including inactive rows. `preview_total` and `preview_has_more` describe that source.

DictionaryEditor adds `usage_count`, `can_edit_all`, `items`, and, for an entity source, `preview_total` and `preview_has_more`.

Item fields: `item_id`, `dictionary_id`, `parent_item_id`, `code`, `translations` (`label`, optional `description`), `sort_order`, `is_active`, `created_at`, `updated_at`.

### `GET /api/reference/dictionaries/:id/usage`

- Script: `reference-dictionary-usage-get.sh --id <uuid>`
- Permission: `reference:dictionaries:read`
- Success: `REF_DCT-SUC-001`
- `data`: `{ "usage": [UsageItem] }`
- UsageItem: `form_id` (work item form UUID), `form_code` (human form id), `work_item_kind`, `form_version_id`, `version_number`, `version_status`, `field_key`, `binding_mode`, `multiple`.

### `GET /api/reference/dictionaries/sources`

- Script: `reference-dictionary-sources-list.sh`
- Permission: `reference:dictionaries:read`
- Success: `REF_DCT-SUC-009`
- `data`: `{ "sources": [SourceDescriptor] }`
- Descriptor: `source_key`, `structure_type`, `selection_mode`, `sort_mode`, `default_config`, `filters[]` (`key`, `kind`, optional `dictionary_id`, optional `default_value`).

`groups` default config: `includeSystem` false. Filters: `includeSystem`, `includeIds`, `excludeIds`.
`organizations` default config: `includeSystem` true. Filters: `includeSystem`, `regionIds` (items of the regions dictionary), `includeIds`, `excludeIds`.

### `GET /api/reference/dictionaries/sources/:key/items`

- Script: `reference-dictionary-source-items-search.sh --source-key groups|organizations`
- Permission: `reference:dictionaries:read`
- Success: `REF_DCT-SUC-009`
- Query: `q`, `limit` (default 50, cap 100), `includeIds` (comma-separated, at most 50 UUIDs), `includeSystem` (default true; only `false` hides system rows)
- Search is not active-only. `data`: `{ "items": [...], "has_more": bool, "total_count": int }`
- Unknown key: 404 `REF_DCT-ERR-002`
- This search builds a temporary config from `includeSystem` only. It does not apply a dictionary's stored `source_config`.

## System dictionaries

| code | id | notes |
| --- | --- | --- |
| `positions` | `00000000-0000-0000-0000-000000000071` | static tree; deleting an item clears `user.position_id` |
| `regions` | `00000000-0000-0000-0000-000000000074` | static tree; deleting an item clears `org.region_id` |
| `groups` | `00000000-0000-0000-0000-000000000077` | entity source `groups` |
| `organizations` | `00000000-0000-0000-0000-000000000078` | entity source `organizations` |

System dictionaries cannot be deleted. Their `code` cannot change.

## Common error codes

- `AUT-ERR-401`: missing, invalid, or expired JWT. `role-request.sh` retries once after re-auth.
- `AZN-ERR-403`: missing permission, disabled account, or own-scope access to a dictionary the caller does not own
- `REF_DCT-ERR-001`: list or read failure
- `REF_DCT-ERR-002`: dictionary or source not found
- `REF_DCT-ERR-003`: invalid id or query
- `SYS-ERR-500`: internal error

## Non-goals

This skill does not call:

- `GET /api/reference/dictionaries/options` (`role-basic` `reference-dictionaries-options.sh`, `REF_DCT-SUC-007`)
- `GET /api/reference/dictionaries/:id/items` (`role-basic` `reference-dictionary-items.sh`, `REF_DCT-SUC-008`)
- Any dictionary write, owner change, or delete (`role-reference-dictionaries-admin`)
- `GET /api/core/visibility/fetch` or `POST /api/core/visibility/update` (`role-reference-dictionaries-admin`)
