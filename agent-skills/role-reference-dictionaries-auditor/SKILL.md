---
name: role-reference-dictionaries-auditor
description: >
  Read-only management oversight of reference dictionaries: list, editor
  payload, form usage, entity sources, and source-item search. Use for
  role.reference.dictionariesAuditor, as the read half of
  role.reference.dictionariesAdmin, and for a dictionary owner inspecting
  dictionaries they own.
last_release: "0.29.18"
compatibility: Requires curl, jq, and network access to the instance. Self-contained — auth helper scripts are vendored in scripts/_lib (set REQUEST_SCRIPT to override).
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

# role-reference-dictionaries-auditor

<!--
version: 0.29.18
Short description: Read-only management skill for reference dictionaries.
File: SKILL.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial skill for role.reference.dictionariesAuditor and dictionary owners.
- Owns the five management GET routes gated by reference:dictionaries:read.
- Consumer options and items stay in role-basic.
-->

Read-only management oversight for bots assigned to `role.reference.dictionariesAuditor`. The same skill is the read half of `role.reference.dictionariesAdmin` and of a dictionary owner.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

Dictionary routes stay available when Products and Services are disabled. They do not require a catalog-bundle module flag.

## Role mapping

This skill is the agent counterpart of system group `role.reference.dictionariesAuditor`.

Permissions the group holds:

- `reference:module:access`
- `reference:dictionaries:read:all`

`reference:dictionaries:read:all` satisfies the route gate `reference:dictionaries:read` with scope `all`. The group has no create, update, delete, change-owner, or manage-ACL grant.

## Role composition

- `role-basic` obtains and refreshes the JWT. This skill calls `/api/*` only through `role-request.sh`.
- This skill wraps the five management reads under `/api/reference/dictionaries`.
- Writes and Visibility ACL belong to `role-reference-dictionaries-admin`.
- Consumer lookups `GET /api/reference/dictionaries/options` and `GET /api/reference/dictionaries/:id/items` live in `role-basic` (`reference-dictionaries-options.sh`, `reference-dictionary-items.sh`).

Dictionary owner (`:own`) composition: a bot or standard account that owns at least one dictionary automatically receives `reference:module:access`, `reference:dictionaries:read:own`, and `reference:dictionaries:update:own` through `AppendOwnedDictionaryPermissions`. Installing `role-basic` + `role-reference-dictionaries-auditor` + `role-reference-dictionaries-admin` lets that owner inspect and edit owned dictionaries and manage their read ACL. List returns only owned rows. Editor and usage on a dictionary the caller does not own return 403 `AZN-ERR-403`. Create, delete, and change-owner require `:all` keys the owner does not receive, so those routes return 403 `AZN-ERR-403`.

## Scope

Management reads wrapped by this skill:

- `reference.dictionaries.list` -> `GET /api/reference/dictionaries`
- `reference.dictionaries.editor.get` -> `GET /api/reference/dictionaries/:id/editor`
- `reference.dictionaries.usage.get` -> `GET /api/reference/dictionaries/:id/usage`
- `reference.dictionaries.sources.list` -> `GET /api/reference/dictionaries/sources`
- `reference.dictionaries.sources.items` -> `GET /api/reference/dictionaries/sources/:key/items`

## Non-goals

This skill does not call:

- `GET /api/reference/dictionaries/options` and `GET /api/reference/dictionaries/:id/items` (`role-basic`)
- `POST /api/reference/dictionaries`, `PUT /api/reference/dictionaries/:id/editor`, `PUT /api/reference/dictionaries/:id/owner`, `DELETE /api/reference/dictionaries/:id` (`role-reference-dictionaries-admin`)
- `GET /api/core/visibility/fetch` and `POST /api/core/visibility/update` (`role-reference-dictionaries-admin`). Fetch requires manage-ACL or dictionary owner, not read-all.

## List filters

`reference-dictionaries-list.sh` sends camelCase query names. Allowed values from the handler:

| CLI | Query | Values |
| --- | --- | --- |
| `--page` | `page` | positive integer, default 1 |
| `--items-per-page` | `itemsPerPage` | default 25, server cap 100 |
| `--search` | `searchQuery` | applied when length >= 2 |
| `--status` | `statusFilter` | `all`, `active`, `disabled` |
| `--structure-type` | `structureTypeFilter` | `all`, `flat`, `tree` |
| `--source-type` | `sourceTypeFilter` | `all`, `static`, `entity` |
| `--sort-mode` | `sortModeFilter` | `all`, `alphabetical`, `manual` |
| `--sort-by` | `sortBy` | `code`, `name`, `is_active`, `created_at`, `updated_at`, `structure_type`, `source_type`, `selection_mode`, `sort_mode`, `is_system`, `items_count`, `usage_count`, `owner` |
| `--sort-desc` | `sortDesc` | `true` |
| `--name-lang` | `nameLang` | required with `--sort-by name`, `^[a-z]{2,32}$` |
| `--name-fallback-lang` | `nameFallbackLang` | required with `--sort-by name` |

`--status inactive` and `--sort-mode alpha` are rejected here. The server would answer 400 `REF_DCT-ERR-003`.

Own-scope list adds `owner_id = caller`. Response rows are snake_case. Pagination keys stay camelCase (`currentPage`, `itemsPerPage`, `totalItems`, `totalPages`).

## Editor, usage, and sources

Editor GET returns `data.dictionary` including `items`, `source_type`, `source_key`, `source_config`, `can_edit_all`, and `can_manage_acl`. An entity dictionary fills `items` with one preview page (`preview_total`, `preview_has_more`). Those preview rows are not a stored item table.

Usage GET returns `data.usage` of form-version bindings. `form_id` is the work-item form UUID. `form_code` is the human form id.

Sources list returns registered descriptors. Keys today: `groups` and `organizations`. Source-item search includes inactive rows. `includeSystem` defaults to true; only `false` hides system rows. This search does not apply a dictionary's stored `source_config`.

System dictionaries seeded by the instance:

| code | dictionary_id | source |
| --- | --- | --- |
| `positions` | `00000000-0000-0000-0000-000000000071` | static tree |
| `regions` | `00000000-0000-0000-0000-000000000074` | static tree |
| `groups` | `00000000-0000-0000-0000-000000000077` | entity `groups` |
| `organizations` | `00000000-0000-0000-0000-000000000078` | entity `organizations` |

## Field names

Responses are snake_case (`dictionary_id`, `structure_type`, `source_type`, `can_manage_acl`). Do not copy those keys into a write body. Writes in the admin skill use camelCase.

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/` when the skill is packed; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

`BASE_URL` and `API_KEY` do not have to be exported in the calling shell. `role-request.sh` loads `${AGENT_HOME:-$HOME/.agent-skills}/role.env` when they are unset. Real environment variables win over that file. Never print `API_KEY` or a JWT.

## Script map

`--help` prints usage and exits 0.

- `scripts/reference-dictionaries-list.sh [--page N] [--items-per-page N] [--search TEXT] [--status all|active|disabled] [--structure-type all|flat|tree] [--source-type all|static|entity] [--sort-mode all|alphabetical|manual] [--sort-by FIELD] [--sort-desc] [--name-lang LANG] [--name-fallback-lang LANG]`
- `scripts/reference-dictionary-editor-get.sh --id <uuid>`
- `scripts/reference-dictionary-usage-get.sh --id <uuid>`
- `scripts/reference-dictionary-sources-list.sh`
- `scripts/reference-dictionary-source-items-search.sh --source-key groups|organizations [--q TEXT] [--limit N] [--include-ids UUID,UUID] [--include-system true|false]`

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-reference-dictionaries-admin](../role-reference-dictionaries-admin/SKILL.md)
