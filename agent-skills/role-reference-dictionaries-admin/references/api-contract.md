# API contract — role-reference-dictionaries-admin

<!--
version: 0.29.18
Short description: Write and Visibility contract for role-reference-dictionaries-admin.
File: api-contract.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial contract for dictionary create, editor save, owner assignment, delete, and reference_dictionary ACL.
- Documents the static items full-set replace and the upsert helper mapping.
-->

Reference for `role-reference-dictionaries-admin`. Management reads live in `role-reference-dictionaries-auditor`. Consumer lookups live in `role-basic`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

Dictionary routes stay available when Products and Services are disabled.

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

- Create, editor save, and owner request bodies are camelCase.
- Editor GET responses are snake_case. Map `item_id` -> `itemId`, `parent_item_id` -> `parentItemId`, `sort_order` -> `sortOrder`, `is_active` -> `isActive`, `structure_type` -> `structureType`, `selection_mode` -> `selectionMode`, `sort_mode` -> `sortMode`, `source_config` -> `sourceConfig`.
- Visibility fetch query names are snake_case (`entity_type`, `entity_id`, `action`). Visibility update lists are snake_case. Do not send camelCase `allowedUsers`.
- Pagination is not used on these writes.

## Scope behavior

Admin grants: `read:all`, `create:all`, `update:all`, `delete:all`, `change_owner:all`, `manage_acl:all`, plus `reference:module:access`.

Owner grants from `AppendOwnedDictionaryPermissions`: `reference:module:access`, `read:own`, `update:own`. Owner can save owned dictionaries and manage their read ACL. Create, delete, and change-owner are 403 `AZN-ERR-403`.

## Write endpoints

### `POST /api/reference/dictionaries`

- Script: `reference-dictionary-create.sh`
- Permission: `reference:dictionaries:create`
- Success: `REF_DCT-SUC-001`, `data.dictionary`
- Body: `CreateDictionaryRequest` — `code`, `translations`, optional `structureType`, `selectionMode`, `sortMode`, `isActive`, `sourceType`, `sourceKey`, `sourceConfig`
- No owner field. The caller is stored as `owner_id`. Auth cache for the caller is invalidated.
- Duplicate code: 409 `REF_DCT-ERR-004`
- Invalid body: 400 `REF_DCT-ERR-003`
- Static rejects `sourceKey` and a non-empty `sourceConfig`. Flat dictionaries reject `selectionMode` other than `any`.
- Entity requires a registered `sourceKey`. Structure, selection, and sort come from the source.
- Initial read ACL: static `registered`, entity `custom`.

### `PUT /api/reference/dictionaries/:id/editor`

- Script: `reference-dictionary-editor-save.sh`
- Permission: `reference:dictionaries:update`
- Success: `REF_DCT-SUC-002`
- Body: `code`, `sortMode` (required), `isActive`, `translations`, optional `structureType`, `selectionMode`, `items`, `sourceConfig`
- Own-scope on a dictionary the caller does not own: 403 `AZN-ERR-403`
- Own-scope or `is_system` and a changed `code`: 400 `REF_DCT-ERR-003`
- Static: `items` is the full kept set. Existing ids omitted from `items` are deleted. A missing `items` key is treated as an empty list and deletes every item. `sourceConfig` must be empty, null, or `{}`.
- Entity: non-empty `items` is 400 `REF_DCT-ERR-003` (`items_not_allowed_for_entity_dictionary`). Empty or omitted `items` is accepted. `sourceConfig` is validated by the source. Structure, selection, and sort are taken from the source descriptor.
- Item `code` must match `^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}$`. Duplicate item codes: 409 `REF_DCT-ERR-005`. Tree depth max is 10. Flat items cannot have a parent.
- `positions` (`00000000-0000-0000-0000-000000000071`): deleted items clear `position_id` and publish `users.user.updated`.
- `regions` (`00000000-0000-0000-0000-000000000074`): deleted items clear `region_id` and publish `organizations.organization.updated`. A region item still bound to an organization form is 409 `REF_DCT-ERR-006`.

Safe additive path: `reference-dictionary-items-upsert.sh` GETs the editor, refuses `source_type == entity`, keeps metadata and every existing item, merges by `itemId` then `code`, and PUTs the full camelCase body.

### `PUT /api/reference/dictionaries/:id/owner`

- Script: `reference-dictionary-owner-set.sh`
- Permission: `reference:dictionaries:change_owner`
- Success: `REF_DCT-SUC-004`, `data`: `{ "dictionary_id", "owner_id" }`
- Body: `ownerId` or `ownerUsername`. Both empty: 400 `REF_DCT-ERR-003` (`owner_required`). Unknown user: 400 `REF_DCT-ERR-003`.
- The owner cannot be cleared.

### `DELETE /api/reference/dictionaries/:id`

- Script: `reference-dictionary-delete.sh --confirm`
- Permission: `reference:dictionaries:delete`
- Success: `REF_DCT-SUC-003`, `data.dictionary_id`
- System dictionary or usage in a form version: 409 `REF_DCT-ERR-006`
- Missing row: 404 `REF_DCT-ERR-002`
- After delete, visibility rows for `reference_dictionary` are removed.

## Visibility

### `GET /api/core/visibility/fetch`

- Script: `reference-dictionary-acl-get.sh --id <uuid>`
- Query: `entity_type=reference_dictionary`, `entity_id`, `action=read`
- Success: `VIS-SUC-001`
- Gate: dictionary owner or `reference:dictionaries:manage_acl:all`. Read-all is not enough.
- `data`: `audience`, `allowed_groups`, `allowed_users`, `denied_groups`, `denied_users` (names)

### `POST /api/core/visibility/update`

- Script: `reference-dictionary-acl-update.sh`
- Success: `VIS-SUC-002`
- Body: `entity_type`, `entity_id`, `action`, `audience`, snake_case lists
- Allowed audiences: `custom`, `staff`, `registered`. `public` is 400 `VIS-ERR-400-AUDIENCE`. The script rejects `public` before the call.
- Unknown names are skipped by the server. The script rejects UUID-shaped list values so they are not dropped silently.
- Missing dictionary: 404 `VIS-ERR-404`

## Common error codes

- `AUT-ERR-401`: missing, invalid, or expired JWT
- `AZN-ERR-403`: missing permission, own-scope miss, or ACL manage denied
- `REF_DCT-ERR-002`: not found
- `REF_DCT-ERR-003`: validation
- `REF_DCT-ERR-004`: dictionary code taken
- `REF_DCT-ERR-005`: duplicate item code
- `REF_DCT-ERR-006`: delete blocked, or region item still bound to a form
- `REF_DCT-ERR-007`: write failure
- `VIS-ERR-400-AUDIENCE`, `VIS-ERR-404`, `VIS-SUC-001`, `VIS-SUC-002`

## Non-goals

This skill does not call:

- `GET /api/reference/dictionaries`, `/:id/editor`, `/:id/usage`, `/sources`, `/sources/:key/items` (`role-reference-dictionaries-auditor`)
- `GET /api/reference/dictionaries/options` and `GET /api/reference/dictionaries/:id/items` (`role-basic`)
