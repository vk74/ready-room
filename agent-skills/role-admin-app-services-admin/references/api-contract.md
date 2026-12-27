# API contract — role-admin-app-services-admin

<!--
version: 0.29.19
Short description: Endpoint contract for role-admin-app-services-admin (design-time services and AdminApp.Services settings).
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- Document local owner and technical_owner writes, capabilities, filtered search, atomic assign-owner ownership, and OWN-ERR-400-* owner checks.
- Check services.canViewSection with GET /api/admin/app/access. Create, delete, and AdminApp.Services / AdminApp.Practices settings still need global RBAC.

Changes in v0.29.16:
- Rename this skill to role-admin-app-services-admin and map it to role.adminApp.servicesAdmin.
- Replace adminServices permission keys with adminApp:module:access, adminApp:services:*, and adminApp:settings:services:*.
- Move form lifecycle scripts and AdminApp.Forms settings to role-admin-app-forms-admin.

Changes in v0.29.14:
- GET /api/admin/app/forms/fetch-all and GET /api/admin/app/forms/:id include allows_tabs. Detail adds preview_blocks and core_rules reference locks. Definitions may include form.tabs, field tabKey, and type section. Tabs and sections are layout-only.
- Width on core and custom data fields is 20, 25, 33, 50, 67, 75, 80, or 100. Document section rejections, the ten tab reasons on ADM_FRM-ERR-004, person_picker, snapshot path, and the live skeletons for service_request, organization, user, and bot.

Changes in v0.29.9:
- A second user or bot form returns 409 ADM_FRM-ERR-009 (meta.reason singleton_form_already_exists, meta.kind). A blank or longer-than-250-character name returns 400 ADM_FRM-ERR-011 (meta.reason name_blank or name_too_long) on create and update.
- Delete bound to a catalog service is 409 ADM_FRM-ERR-002 (meta.reason bound_to_catalog_service, meta.serviceName when available). Versions referenced by runtime records are 409 ADM_FRM-ERR-008 (meta.reason referenced_by_records, meta.counts and meta.totalCount, or meta.blocker on a concurrent foreign-key conflict). A concurrent lock or deadlock is 409 ADM_FRM-ERR-012 (meta.reason form_locked). An unbound, unreferenced delete removes dictionary links, catalog translations, and versions in one transaction.
- Discard of a missing version is 404 ADM_FRM-ERR-001. A published version is 409 ADM_FRM-ERR-003. The only draft of an unpublished form is 409 ADM_FRM-ERR-010 (meta.reason cannot_discard_only_version).

Changes in v0.29.7:
- Form list and detail no longer carry a catalog publication state. Visibility is a bound service, an active form version, and the service status.
- PUT /api/admin/app/forms/<id>/catalog no longer accepts a catalog publication state.

Changes in v0.28.18:
- Document workItemKind bot (singleton, forward_active, no region) and kindFilter values user and bot.
- GET /api/admin/app/forms/regions returns regions-dictionary item UUIDs as region_id.
- AdminApp.Services, AdminApp.Forms, AdminApp.Practices, and AdminApp.Services.Fs.Quotas use adminServices:settings. Work.Visibility, Work.Retention, and Work.Fs.Quotas use work:settings on role-work-admin.

Changes in v0.28.13:
- Document migration_policy, requires_region, allows_catalog_binding, core_rules, the user kind, and reference fields.
- Point directory search and files at role-basic.

Changes in v0.28.3:
- Initial contract for the role.adminServices.admin routes wrapped by this skill: services, forms, and settings.
- User and group search is role-basic (`GET /api/core/item-selector/search-users`, `GET /api/core/item-selector/search-groups`).
-->

Reference for `role-admin-app-services-admin`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

Catalog service routes also require the services module to be enabled.
When it is off they return `ADM_SRV-ERR-403-MODULE-DISABLED`. Form routes belong to the forms skills and do not use that gate.

## Response envelope

Success:

```json
{
  "success": true,
  "code": "ADM_SVC-SUC-004",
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

Validation failures that carry a reason use `meta`:

```json
{
  "success": false,
  "code": "VAL-ERR-001",
  "meta": {
    "reason": "status_requires_section"
  }
}
```

## Permissions

This skill maps to `role.adminApp.servicesAdmin`.

| Operation | Permission |
|---|---|
| Service reads | `adminApp:services:read:all`, or a local card role (`owner`, `technical_owner`, `dispatcher`) |
| Service create | `adminApp:services:create:all` |
| Service update | `adminApp:services:update:all`, or local `owner` / `technical_owner` (`can_update`) |
| Assign-owner | `adminApp:services:update:all`, or local `owner` of every matched service |
| Service delete | `adminApp:services:delete:all` |
| `GET /api/core/settings` for `AdminApp.Services` | `adminApp:settings:services:read:all` |
| `GET /api/core/settings` for `AdminApp.Practices` and system sections | `adminApp:settings:services:read:all` or `settings:read:common` |
| `POST /api/admin/settings/update` for `AdminApp.Services`, `AdminApp.Services.Fs.Quotas`, `AdminApp.Practices` | `adminApp:settings:services:update:all` |
| `POST /api/admin/settings/update` for `AdminApp.Forms` | `adminApp:settings:forms:update:all` on `role.adminApp.formsAdmin` (`role-admin-app-forms-admin`) |
| `POST /api/admin/settings/update` for `Work.Visibility`, `Work.Retention`, `Work.Fs.Quotas` | `work:settings:update:all` on `role.work.admin` (`role-work-admin`). This role has no `work:*` grant |

The route gate stores the permission without the `:all` suffix (`adminApp:services:read`, and so on). The role grant is the `:all` key. Both match. Local card-role routes use `RequireActiveUser` and then the handler capability check.

`GET /api/admin/app/access` (`role-basic` `admin-app-access-get.sh`, `ADM_APP-SUC-001`) reports `data.services.canViewSection`.

List rows and fetch include `capabilities` (`can_update`, `can_delete`, `can_change_owner`, `can_view_offerings`). Fetch returns the service as `data`, so the flags are `data.capabilities`. Local `owner`: `can_update=true`, `can_change_owner=true`, `can_view_offerings=true`, `can_delete=false`. Local `technical_owner`: `can_update=true`, `can_change_owner=false`, `can_view_offerings=true`, `can_delete=false`. Local denials are `403 AZN-ERR-403` without `meta.required`.

`AdminApp.Services.Fs.Quotas` uses the `AdminApp.Services` prefix, so it is `adminApp:settings:services`. The `Work` prefix, including `Work.Fs.Quotas`, is `work:settings`.

## Field names

Service create and update bodies are **snake_case**. That is the contract for those two routes.

- Request `translations`: `{"english": {"name", "description_short", "description_long", "purpose"}, "russian": {...}}`.
- Single-service response `translations`: an array of rows (`language_code`, `name`, …). Do not POST that array back.
- Delete and assign-owner bodies are camelCase: `serviceIds`, `newOwnerUsername`.
- Service row fields in responses are snake_case.
- Pagination inside `data` is camelCase.

## Shared error codes

| Code | When | What to do |
|---|---|---|
| `AUT-ERR-401` | Missing or expired JWT | The auth wrapper re-authenticates and retries once |
| `AZN-ERR-403` | Caller lacks the route permission, or a local card-role denial | Stop. Settings denial includes `meta.required`. A local denial has no `meta.required` |
| `OWN-ERR-400-*` | Owner is missing, inactive, not staff, a disallowed bot, or a system account | Pick an active staff principal |
| `ADM_SRV-ERR-403-MODULE-DISABLED` | Services module is off | Catalog service routes only |
| `SYS-ERR-500` | Unexpected server failure | Retry once, then stop |
| `VAL-ERR-400` | Body could not be bound, or a required principal was missing or not assignable | Fix the payload |
| `VAL-ERR-001` | Field validation failed. `meta.reason` names the rule | Fix the named field |
| `VAL-ERR-409` | Unique value already taken (service `translation_key`, catalog order clash) | Choose another value |
| `REQ-ERR-001` | Body could not be read | Send `Content-Type: application/json` and a JSON object |
| `USR-ERR-404` | Service UUID was not found on get or update | Check `id` |
| `ADM_STG-ERR-001` | Setting value failed JSON Schema, or a locked boolean was turned off | Read `meta.reason` |
| `ADM_STG-ERR-002` | `sectionPath` + `settingName` does not exist | Check both fields |

Service translation and status reasons in `meta.reason`:

- `translation_required` — no language has a non-empty `name`
- `language_not_allowed` — a named language is outside `AdminApp.Services` `allowed.languages`
- `invalid_status`
- `status_requires_section` — `active`, `planned_maintenance`, or `emergency_maintenance` with no section
- `invalid_catalog_section_id`

A username or group that is missing, inactive, a system account, or (for groups) a system group is `VAL-ERR-400`, not a 404.

## Service endpoints

### `GET /api/admin/app/services/fetchallservices`

Query parameters:

| Param | Script flag | Notes |
|---|---|---|
| `page` | `--page` | Default 1 |
| `itemsPerPage` | `--items-per-page` | Default 25, clamped to 1–100 |
| `searchQuery` | `--search` | Matches display name and `service_id` |
| `sortBy` | `--sort-by` | `service_id`, `name`, `status`, `owner`, `technical_owner`, `created_at`, `modified_at`. Unknown falls back to `name` |
| `sortDesc` | `--sort-desc` | Sent as `true` |
| `status` | `--status` | Repeated. Allowed: `draft`, `active`, `planned_maintenance`, `emergency_maintenance`, `archived`. Unknown values are dropped |
| `language` | `--language` | `english` or `russian`. Default `english`. Chooses the display name |

Success `ADM_SVC-SUC-004`:

```json
{
  "success": true,
  "code": "ADM_SVC-SUC-004",
  "data": {
    "services": [],
    "pagination": {
      "totalItems": 0,
      "totalPages": 1,
      "currentPage": 1,
      "itemsPerPage": 25
    }
  }
}
```

Each list row includes `id` (UUID), `service_id` (`svc-{5hex}`), `name`, `status`, `catalog_section_ids`, `owner`, `technical_owner`, timestamps, and `capabilities`. `name` is the resolved translation, not a column. Without `adminApp:services:read:all`, the list keeps only locally readable services.

### `GET /api/admin/app/services/fetchsingleservice?id=<uuid>`

Success `ADM_SVC-SUC-001`. `data` is the service object.

Response roles are usernames (`owner`, `dispatcher`, `technical_owner`) or group names (`support_tier1`, `support_tier2`, `support_tier3`). `translations` is an array of stored rows. `catalog_section_ids` is a UUID array. `data.capabilities` is the caller's write access on that service.

Missing id or a bad UUID: `VAL-ERR-400`. Unknown id: `USR-ERR-404`. Unreadable service: `403 AZN-ERR-403` without `meta.required`.

### `GET /api/admin/app/services/services/search`

Query: `q` (required by the script; the server treats an empty `q` as no text filter), `limit` (default 20, clamped to 1–100), `language` (default `english`).

Permission: `adminApp:services:read` or `adminApp:forms:read`, or a local card role when both global grants are absent. This skill uses the services grant or a local owner or technical_owner read.

Without `adminApp:services:read:all` and `adminApp:forms:read:all`, results are limited to locally readable services. No local card role: `403 AZN-ERR-403`.

Success `ADM_SVC-SUC-016`: `data.items[]` with `uuid`, `name`, `service_id`.

### `GET /api/admin/app/services/catalog-section-options`

Success `ADM_SVC-SUC-006`. `data` is an array of `{ "section_id", "name", "status" }`. `name` is the English catalog-section translation, or the section translation key when that translation is missing.

### `POST /api/admin/app/services/create`

Required: `owner`, `dispatcher`, `support_tier1`, `translations`.

Optional: `technical_owner`, `support_tier2`, `support_tier3`, `translation_key`, `status`, `catalog_section_ids`, `icon_name`, `comments`.

```json
{
  "owner": "bot_username",
  "dispatcher": "bot_username",
  "support_tier1": "support_group",
  "technical_owner": "bot_username",
  "status": "draft",
  "catalog_section_ids": ["section-uuid"],
  "icon_name": "plugs",
  "comments": "Internal note",
  "translations": {
    "english": {
      "name": "Network access",
      "description_short": "Request network access",
      "description_long": "Full description",
      "purpose": "Grant access"
    },
    "russian": {
      "name": "Сетевой доступ"
    }
  }
}
```

`owner` is an active staff principal validated through `core/owners` (`OWN-ERR-400-*`). `dispatcher` and `technical_owner` are active standard or bot usernames. Support tiers are active non-system group names. `status` defaults to `draft`. `active` and both maintenance statuses need at least one catalog section. A client `service_id` is ignored. Create still requires `adminApp:services:create:all`.

Success `ADM_SVC-SUC-002`:

```json
{
  "success": true,
  "code": "ADM_SVC-SUC-002",
  "data": {
    "id": "service-uuid",
    "translation_key": "service-<generated>"
  }
}
```

Duplicate `translation_key`: `VAL-ERR-409`.

### `POST /api/admin/app/services/update`

Required: `id` (UUID).

```json
{
  "id": "service-uuid",
  "status": "active",
  "catalog_section_ids": ["section-uuid"]
}
```

- `status` omitted keeps the current status. The status column is still written.
- `catalog_section_ids` omitted, or JSON `null`, keeps placements. A present array replaces every `section_services` row. `[]` clears placements. Order in the array becomes the stored order.
- Including `translations` or any of `owner`, `technical_owner`, `dispatcher`, `support_tier1`, `support_tier2`, `support_tier3`, `translation_key`, `icon_name`, `comments` deletes junction user and group roles and writes them from this payload. `dispatcher` and `support_tier1` are then required. Optional roles that are omitted or blank are removed. `translations` upserts languages that have a non-empty `name` and leaves the other language in place.
- A status-only or placement-only body does not touch junction roles.
- A caller without `can_change_owner` must omit `owner` or send the unchanged current owner. A different owner is `403 AZN-ERR-403`.
- Owner assignment on update uses `core/owners` (`OWN-ERR-400-*`).

Success `ADM_SVC-SUC-003`: `data` is `{ "id": "<service-uuid>" }`.

Unknown id: `USR-ERR-404`. Missing `can_update`: `403 AZN-ERR-403` without `meta.required`.

### `POST /api/admin/app/services/deleteservices`

```json
{
  "serviceIds": ["service-uuid"]
}
```

`serviceIds` is a non-empty UUID array. The field name is camelCase.

Success `ADM_SVC-SUC-005` even when some ids fail. Read `data.totalErrors` and `data.errors`.

```json
{
  "success": true,
  "code": "ADM_SVC-SUC-005",
  "data": {
    "deletedServices": [{ "id": "service-uuid", "name": "translation_key" }],
    "errors": [{ "id": "missing-uuid", "error": "Service not found" }],
    "totalRequested": 2,
    "totalDeleted": 1,
    "totalErrors": 1
  }
}
```

`name` on a deleted row is the service `translation_key`. A service referenced by an order or request is listed in `errors` and is not deleted.

### `POST /api/admin/app/services/assign-owner`

```json
{
  "serviceIds": ["service-uuid"],
  "newOwnerUsername": "bot_username"
}
```

`newOwnerUsername` must be an active staff principal (`OWN-ERR-400-*`). One owner is applied to every id.

Without `adminApp:services:update:all`, the handler verifies that the caller owns every matched service before any update. Otherwise it returns `403 AZN-ERR-403` without `meta.required`.

Success `ADM_SVC-SUC-017`. The HTTP call succeeds when some ids fail. Read `data.totalErrors`.

```json
{
  "success": true,
  "code": "ADM_SVC-SUC-017",
  "data": {
    "updatedServices": [{ "id": "service-uuid", "service_id": "svc-ab12c" }],
    "errors": [],
    "totalRequested": 1,
    "totalUpdated": 1,
    "totalErrors": 0
  }
}
```

Unknown or ineligible owner: `OWN-ERR-400-*`. A missing service id is an entry in `errors` (`"Service not found"`), not a top-level 404.

## Settings

### `GET /api/core/settings`

Success `STG-SUC-002`:

```json
{
  "success": true,
  "code": "STG-SUC-002",
  "data": {
    "settings": {
      "AdminApp.Practices": {
        "time_tracking.require_actual_on_close": false
      }
    },
    "defaults": {}
  }
}
```

`data.settings` is `sectionPath -> settingName -> value` for standard settings only: `is_public` false and `confidentiality` false, then limited to sections this caller may read. `data.defaults` has the same shape for default values. Public settings and confidential settings are not included.

`adminApp:settings:services:read:all` returns the standard rows in `AdminApp.Practices` and `AdminApp.Services.Fs.Quotas`. `settings:read:common` also returns standard `Work` rows (`Work.Retention`, `Work.Fs.Quotas`) and the system sections (`Application`, `Reports`, `Communications`). `Work.Visibility` is public, so it is not in this response. Reading those Work rows is not a `work:*` grant. Updating them requires `work:settings:update:all` on `role-work-admin`.

These rows are public (`is_public` true), so this GET does not return them:

- `AdminApp.Services` `allowed.languages` and `service.card.visibility.*`
- `Application.RegionalSettings` `languages.scope` and `allowed.languages`

This skill does not call `GET /api/public/settings`. `POST /api/admin/settings/update` can still write the public keys. A following settings-get will not echo them.

### `POST /api/admin/settings/update`

One setting per request.

```json
{
  "sectionPath": "AdminApp.Services",
  "settingName": "allowed.languages",
  "value": ["english", "russian"]
}
```

`sectionPath` this role may update (`adminApp:settings:services:update:all`):

- `AdminApp.Services` — public card-visibility booleans (`service.card.visibility.owner`, `service.card.visibility.technical.owner`, `service.card.visibility.dispatcher`, `service.card.visibility.support.tier1`, `service.card.visibility.support.tier2`, `service.card.visibility.support.tier3`) and public `allowed.languages`
- `AdminApp.Services.Fs.Quotas` — standard quota integers, same permission prefix as `AdminApp.Services` (`entity.max.bytes`, `entity.max.count`, `user.per.day.max.bytes`, `module.total.storage.max.bytes`)
- `AdminApp.Practices` — standard settings `priority.matrix`, `escalation.practice_manager.policy`, `escalation.company_head.policy`, `time_tracking.require_actual_on_close`

`AdminApp.Forms` uses `adminApp:settings:forms` and belongs to `role-admin-app-forms-admin`.

`Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` are `work:settings`. This role cannot update them. `role-work-admin` holds `work:settings:update:all`.

`allowed.languages` must stay a subset of the global allowed languages. When `Application.RegionalSettings` `languages.scope` is `"global"`, the UI ignores the module list. `languages.scope` is a public setting and is not in `GET /api/core/settings`.

Success `ADM_STG-SUC-001`. `data` is the updated setting (`section_path`, `setting_name`, `value`, `is_public`).

A section outside `adminApp:settings:services`, including every `Work.*` section, returns `AZN-ERR-403`.

## Directory search

User and group search is `role-basic`, not a script in this skill:

- `role-basic/scripts/core-search-users.sh` -> `GET /api/core/item-selector/search-users`
- `role-basic/scripts/core-search-groups.sh` -> `GET /api/core/item-selector/search-groups`

Use both flags (`--include-bots` and `--exclude-system`) when picking a service owner or dispatcher. Pass `--exclude-system` when picking a support-tier group. The request and response shapes are in the `role-basic` contract.

## Non-goals

This skill does not call:

- `/api/admin/app/processes/*` (process library, editor, versions, instances, events, procedures). There is no process RBAC yet
- `/api/work/*` and updates to `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` (`role-work-admin`, `work:settings`)
- product, catalog, knowledge-base, or organization admin routes
- settings updates outside `AdminApp.Services`, `AdminApp.Services.Fs.Quotas`, and `AdminApp.Practices`
- form routes and `AdminApp.Forms` settings (`role-admin-app-forms-admin`, `role-admin-app-forms-auditor`)
- `GET /api/admin/app/services/forms/search` (`adminApp:forms:read`)
- `GET /api/public/settings` (public rows such as `allowed.languages` and card visibility are written through `POST /api/admin/settings/update` and are not returned by `GET /api/core/settings`)
- `GET /api/core/item-selector/search-users` and `search-groups` (`role-basic`)
- `GET /api/core/item-selector/search-organizations` and `search-participants`
- attachment upload (`role-basic` owns `/api/fs`)
