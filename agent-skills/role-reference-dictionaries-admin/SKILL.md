---
name: role-reference-dictionaries-admin
description: >
  Creates, edits, reassigns, and deletes reference dictionaries, upserts
  static items safely, and manages reference_dictionary Visibility ACL.
  Use for role.reference.dictionariesAdmin and for a dictionary owner
  editing dictionaries they own. Compose with role-basic and
  role-reference-dictionaries-auditor.
last_release: "0.29.18"
compatibility: Requires curl, jq, and network access to the instance. Auth helper resolution is REQUEST_SCRIPT, then scripts/_lib/role-request.sh, then ../../role-basic/scripts/role-request.sh (set REQUEST_SCRIPT to override).
required_environment_variables:
  - name: BASE_URL
    prompt: Instance base URL (e.g. https://example.com or http://localhost:7070)
    help: No trailing slash.
    required_for: full functionality
  - name: API_KEY
    prompt: Bot API key in bkey_<key_id>_<secret> format
    help: Used by role-basic to exchange for JWT.
    required_for: full functionality
  - name: TLS_INSECURE
    prompt: Set to 1 for self-signed TLS in dev/test
    help: Optional. When 1/true/yes/on, scripts pass -k to curl.
    required_for: self-signed deployments
  - name: CA_CERT_FILE
    prompt: Path to a PEM CA certificate for the instance endpoint
    help: Optional. Preferred over TLS_INSECURE for trusted self-hosted certs.
    required_for: custom/private CA deployments
  - name: AGENT_HOME
    prompt: Base directory for local agent cache and state
    help: Optional. Defaults to ~/.agent-skills; used by role-basic cache files.
    required_for: custom local runtime layout
---

# role-reference-dictionaries-admin

<!--
version: 0.29.18
Short description: Write and ACL skill for reference dictionaries.
File: SKILL.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial skill for role.reference.dictionariesAdmin and dictionary owners.
- Owns dictionary writes, the static-item upsert helper, and both Visibility ACL routes.
- Management reads stay in role-reference-dictionaries-auditor. Consumer lookups stay in role-basic.
-->

Dictionary administration for bots assigned to `role.reference.dictionariesAdmin`, and for a dictionary owner editing dictionaries they own.

Run the scripts in `scripts/`. Do not retype them. Install by direct download or by `base64 -d | tar xz` of the pack bundle.

Dictionary routes stay available when Products and Services are disabled. They do not require a catalog-bundle module flag.

## Role mapping

This skill is the agent counterpart of system group `role.reference.dictionariesAdmin`.

Permissions held by that group:

- `reference:module:access`
- `reference:dictionaries:read:all`
- `reference:dictionaries:create:all`
- `reference:dictionaries:update:all`
- `reference:dictionaries:delete:all`
- `reference:dictionaries:change_owner:all`
- `reference:dictionaries:manage_acl:all`

## Role composition

- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Management reads stay in `role-reference-dictionaries-auditor`. Install that skill beside this one.
- Consumer lookups `GET /api/reference/dictionaries/options` and `GET /api/reference/dictionaries/:id/items` live in `role-basic`.

Dictionary owner (`:own`) composition: owning at least one dictionary automatically grants `reference:module:access`, `reference:dictionaries:read:own`, and `reference:dictionaries:update:own` through `AppendOwnedDictionaryPermissions`. The owner can also fetch and update read ACL on dictionaries they own. Install `role-basic` + `role-reference-dictionaries-auditor` + this skill. Editor save and ACL work on owned dictionaries. Create, delete, and change-owner return 403 `AZN-ERR-403`. Own-scope save cannot change `code`.

## Scope

Writes and ACL wrapped by this skill:

- `reference.dictionaries.create` -> `POST /api/reference/dictionaries`
- `reference.dictionaries.editor.save` -> `PUT /api/reference/dictionaries/:id/editor`
- `reference.dictionaries.items.upsert` -> GET editor, merge items, PUT editor
- `reference.dictionaries.owner.set` -> `PUT /api/reference/dictionaries/:id/owner`
- `reference.dictionaries.delete` -> `DELETE /api/reference/dictionaries/:id`
- `reference.dictionaries.acl.get` -> `GET /api/core/visibility/fetch`
- `reference.dictionaries.acl.update` -> `POST /api/core/visibility/update`

## Non-goals

This skill does not call:

- The five management GET routes (`role-reference-dictionaries-auditor`)
- `GET /api/reference/dictionaries/options` and `GET /api/reference/dictionaries/:id/items` (`role-basic` `reference-dictionaries-options.sh`, `reference-dictionary-items.sh`)

## Field names

- Create, editor save, and owner bodies are camelCase (`structureType`, `selectionMode`, `sortMode`, `isActive`, `sourceType`, `sourceKey`, `sourceConfig`, `itemId`, `parentItemId`, `sortOrder`, `isActive`, `ownerId`, `ownerUsername`).
- Visibility update lists are snake_case (`allowed_users`, `allowed_groups`, `denied_users`, `denied_groups`). Users are usernames. Groups are group names.
- Response entities are snake_case. Do not copy `item_id` or `sort_order` into a PUT body. The upsert helper maps them.

## Create

POST body fields: `code` (required, `^[a-z0-9][a-z0-9_-]{0,63}$`), `translations` (required, at least one non-empty name), optional `structureType` (`flat`|`tree`), `selectionMode` (`any`|`leaf_only`), `sortMode` (`alphabetical`|`manual`), `isActive`, `sourceType` (`static`|`entity`), `sourceKey`, `sourceConfig`.

The caller becomes the owner. POST has no owner field. A static create inserts read ACL audience `registered`. An entity create inserts audience `custom`.

## Editor save and item upsert

PUT editor `items` is an authoritative full-set replace for a static dictionary. Omitting an existing `itemId` deletes that item. Omitting `items` deletes every item. `reference-dictionary-editor-save.sh` requires `--replace-items` and a complete `items` array. For additive edits use `reference-dictionary-items-upsert.sh`.

An entity dictionary rejects a non-empty `items` array. Save with `--entity-config-only`. Structure, selection, and sort stay on the source descriptor. Only `sourceConfig` and dictionary metadata change.

`groups` sourceConfig: `includeSystem` (default false), `includeIds`, `excludeIds`. Overlapping include and exclude ids are rejected.
`organizations` sourceConfig: `includeSystem` (default true), `regionIds` (regions dictionary item UUIDs), `includeIds`, `excludeIds`.

Own-scope and system dictionaries cannot change `code` (400 `REF_DCT-ERR-003`).

## System dictionary side effects

| code | id | save side effect |
| --- | --- | --- |
| `positions` | `00000000-0000-0000-0000-000000000071` | deleting an item sets `app.users_standard_profiles.position_id` to NULL and publishes `users.user.updated` |
| `regions` | `00000000-0000-0000-0000-000000000074` | deleting an item sets `app.organizations.region_id` to NULL and publishes `organizations.organization.updated` |
| `groups` | `00000000-0000-0000-0000-000000000077` | entity; items are not stored |
| `organizations` | `00000000-0000-0000-0000-000000000078` | entity; items are not stored |

System dictionaries cannot be deleted (409 `REF_DCT-ERR-006`). A dictionary still bound to a form version also cannot be deleted. A region item still referenced by an organization form cannot be removed (409 `REF_DCT-ERR-006`).

## Owner and delete

Owner PUT requires `ownerId` or `ownerUsername`. The handler cannot clear the owner. Delete requires `--confirm`. Success codes: owner `REF_DCT-SUC-004`, delete `REF_DCT-SUC-003`.

## Visibility ACL

`entity_type=reference_dictionary`, `action=read`. Allowed audiences: `custom`, `staff`, `registered`. `public` is forbidden.

Fetch and update require the dictionary owner or `reference:dictionaries:manage_acl:all`. `reference:dictionaries:read:all` does not grant ACL management.

## JWT contract

Resolution order: `REQUEST_SCRIPT` -> `scripts/_lib/role-request.sh` -> `../../role-basic/scripts/role-request.sh`. Never print `API_KEY` or a JWT. JSON POST/PUT sends `Content-Type: application/json`.

## Script map

`--help` prints usage and exits 0.

- `scripts/reference-dictionary-create.sh` — `--payload-file` / `--payload-json` / stdin, or `--code` `--name-en` `--name-ru` `--description` `--structure-type` `--selection-mode` `--sort-mode` `--status active|disabled` `--source-type` `--source-key` `--source-config-json`
- `scripts/reference-dictionary-editor-save.sh --id <uuid> --replace-items|--entity-config-only` plus payload
- `scripts/reference-dictionary-items-upsert.sh --id <uuid> (--item-json JSON | --items-file PATH)`
- `scripts/reference-dictionary-owner-set.sh --id <uuid> (--owner-id <uuid> | --owner-username NAME)`
- `scripts/reference-dictionary-delete.sh --id <uuid> --confirm`
- `scripts/reference-dictionary-acl-get.sh --id <uuid>`
- `scripts/reference-dictionary-acl-update.sh --id <uuid>` with `--audience` and name lists, or payload

## References

- [API contract](references/api-contract.md)
- [role-reference-dictionaries-auditor](../role-reference-dictionaries-auditor/SKILL.md)
- [role-basic](../role-basic/SKILL.md)
