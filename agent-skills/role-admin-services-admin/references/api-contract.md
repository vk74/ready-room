# API contract — role-admin-services-admin

<!--
version: 0.29.14
Short description: Endpoint contract for role-admin-services-admin (design-time services, forms, AdminApp settings).
File: api-contract.md
Last release: 0.29.14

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

Reference for `role-admin-services-admin`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

Services and forms routes also require the services module to be enabled.
When it is off they return `ADM_SRV-ERR-403-MODULE-DISABLED`.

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

This skill maps to `role.adminServices.admin`.

| Operation | Permission |
|---|---|
| Service and form reads | `adminServices:items:read:all` |
| Service and form create | `adminServices:items:create:all` |
| Service and form update, catalog, draft, save, publish, discard, assign-owner | `adminServices:items:update:all` |
| Service and form delete | `adminServices:items:delete:all` |
| `GET /api/core/settings` for `AdminApp.Services` and `AdminApp.Forms` | `adminServices:settings:read:all` |
| `GET /api/core/settings` for `AdminApp.Practices` and system sections | `adminServices:settings:read:all` or `settings:read:common` |
| `POST /api/admin/settings/update` for `AdminApp.Services`, `AdminApp.Services.Fs.Quotas`, `AdminApp.Forms`, `AdminApp.Practices` | `adminServices:settings:update:all` |
| `POST /api/admin/settings/update` for `Work.Visibility`, `Work.Retention`, `Work.Fs.Quotas` | `work:settings:update:all` on `role.work.admin` (`role-work-admin`). This role has no `work:*` grant |

The route gate stores the permission without the `:all` suffix (`adminServices:items:read`, and so on). The role grant is the `:all` key. Both match.

`AdminApp.Services.Fs.Quotas` uses the `AdminApp.Services` prefix, so it is `adminServices:settings`. The `Work` prefix, including `Work.Fs.Quotas`, is `work:settings`.

## Field names

Service create and update bodies are **snake_case**. That is the contract for those two routes.

- Request `translations`: `{"english": {"name", "description_short", "description_long", "purpose"}, "russian": {...}}`.
- Single-service response `translations`: an array of rows (`language_code`, `name`, …). Do not POST that array back.
- Delete and assign-owner bodies are camelCase: `serviceIds`, `newOwnerUsername`.
- Form request bodies are camelCase.
- Form and service row fields in responses are snake_case.
- Pagination inside `data` is camelCase.

## Shared error codes

| Code | When | What to do |
|---|---|---|
| `AUT-ERR-401` | Missing or expired JWT | The auth wrapper re-authenticates and retries once |
| `AZN-ERR-403` | Caller lacks the route permission | Stop. Settings denial includes `meta.required` |
| `ADM_SRV-ERR-403-MODULE-DISABLED` | Services module is off | Services and forms routes only |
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

Each list row includes `id` (UUID), `service_id` (`svc-{5hex}`), `name`, `status`, `catalog_section_ids`, `owner`, `technical_owner`, and timestamps. `name` is the resolved translation, not a column.

### `GET /api/admin/app/services/fetchsingleservice?id=<uuid>`

Success `ADM_SVC-SUC-001`. `data` is the service object.

Response roles are usernames (`owner`, `dispatcher`, `technical_owner`) or group names (`support_tier1`, `support_tier2`, `support_tier3`). `translations` is an array of stored rows. `catalog_section_ids` is a UUID array.

Missing id or a bad UUID: `VAL-ERR-400`. Unknown id: `USR-ERR-404`.

### `GET /api/admin/app/services/services/search`

Query: `q` (required by the script; the server treats an empty `q` as no text filter), `limit` (default 20, clamped to 1–100), `language` (default `english`).

Success `ADM_SVC-SUC-016`: `data.items[]` with `uuid`, `name`, `service_id`.

### `GET /api/admin/app/services/forms/search`

Query: `q`, `limit` (default 20, clamped to 1–100), `unbound=true` when `--unbound` is set.

Returns forms that have a current version. `unbound=true` keeps only unbound `service_request` forms.

Success `ADM_SVC-SUC-015`: `data.items[]` with `uuid`, `name`, `form_id`, `current_version_number`.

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

`owner`, `dispatcher`, and `technical_owner` are active standard or bot usernames. Support tiers are active non-system group names. `status` defaults to `draft`. `active` and both maintenance statuses need at least one catalog section. A client `service_id` is ignored.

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

Success `ADM_SVC-SUC-003`: `data` is `{ "id": "<service-uuid>" }`.

Unknown id: `USR-ERR-404`.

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

`newOwnerUsername` must be an active standard or bot account. One owner is applied to every id.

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

Unknown username: `VAL-ERR-400`. A missing service id is an entry in `errors` (`"Service not found"`), not a top-level 404.

## Form endpoints

List `status` is derived: `draft` when the form has no current version, otherwise `active`. Catalog visibility is a bound service, an active form version (`status = active`), and the service's status.

### `GET /api/admin/app/forms/fetch-all`

| Param | Script flag | Notes |
|---|---|---|
| `page` | `--page` | Default 1 |
| `itemsPerPage` | `--items-per-page` | Default 25, clamped to 1–100 |
| `searchQuery` | `--search` | Matches `name` and `form_id` |
| `statusFilter` | `--status` | `draft` or `active` |
| `kindFilter` | `--kind` | `service_request`, `incident`, `problem`, `change`, `organization`, `user`, `bot`. The server allow-list keeps `user` and `bot`. |
| `serviceId` | `--service-id` | UUID. Limits the list to forms bound to that service |
| `catalogBinding` | `--catalog-binding` | `bound` or `unbound` |
| `sortBy` | `--sort-by` | `form_id`, `name`, `work_item_kind`, `status`, `service_name`, `owner`, `created_at`, `updated_at`. Unknown falls back to `name` |
| `sortDesc` | `--sort-desc` | Sent as `true` |

The server accepts repeated values for the filter params. This skill's list script sends one value each.

Success `ADM_FRM-SUC-001`: `data.forms[]` plus `data.pagination` (`totalItems`, `totalPages`, `currentPage`, `itemsPerPage`).

A list row includes `id`, `form_id` (`form-{5hex}`), `work_item_kind`, `migration_policy` (`frozen` or `forward_active`), `requires_region`, `allows_catalog_binding`, `allows_tabs`, `name`, derived `status`, version ids, `service_id`, `service_name`, `catalog_order`, `region_id`, `region_name`, and `owner`. There is no `catalog_status`. `allows_tabs` is true for `service_request` and false for `organization`, `user`, and `bot`.

### `GET /api/admin/app/forms/<form_uuid>`

Success `ADM_FRM-SUC-002`. `data` is the list row plus `core_rules`, `preview_blocks` when the kind registers any, `versions[]`, and `catalog_translations[]`.

`core_rules` is a map of core field key to `{ "required_locked", "enabled_locked", "locked_max_length", "allow_default_value", "forbid_static_options", "widget", "companion_keys" }`. When the kind locks a core reference, the same object also carries `locked_dictionary_id`, `locked_binding_mode`, and `locked_multiple`. A save that breaks a lock returns `ADM_FRM-ERR-004` with `dictionary_id_locked`, `binding_mode_locked`, or `multiple_locked` (`meta.field` is the field key).

`preview_blocks` is an array of `{ "key", "placement", "label", "fields" }`. `placement` is `after_section:<sectionKey>` or `footer`. Each field is `{ "label", "type", "width", "hint" }` (`width` and `hint` omitted when unset). These are read-only operational sections for Form Designer Preview. They are not stored fields and store no answer. `service_request` registers none, so the key is omitted. Registered blocks:

| Kind | `key` | `placement` | Fields |
| --- | --- | --- | --- |
| `organization` | `hierarchy` | `after_section:section_basic_info` | hierarchy head (`text`, width 50) |
| `user` | `status` | `after_section:section_basic_info` | account status (`select`, width 50), account expires at (`date`, width 50) |
| `user` | `security` | `footer` | password (`text`, width 50), confirm password (`text`, width 50) |
| `bot` | `operations` | `after_section:section_identity` | account status (`select`, width 50), bot access expires at (`date`, width 50) |
| `bot` | `audit` | `footer` | last active at, last ip, created at, created by, updated at, updated by (each `text`, width 50) |

A version has `id`, `version_number`, `status` (`draft`, `active`, or `retired`), `definition`, `change_note`, and publish/audit timestamps. Catalog translations use `language_code`, `title`, `subject`.

Unknown id or a non-UUID: `ADM_FRM-ERR-001`.

### Definition document

`definition` is camelCase JSON inside the version body. Response columns around it stay snake_case.

`definition.form.tabs` is an optional array of `{ "key", "label" }`. `label` is a localized object (`english`, `russian`, and any other language in `AdminApp.Forms` `allowed.languages`). Omitted or `[]` is a single-page form. A non-empty array requires `allows_tabs` true, at least 2 tabs, and at most 12 (`MaxTabsPerDefinition`). A tab with no fields is allowed. `key` matches `^[a-z][a-z0-9_]{0,63}$`. `label` needs at least one non-blank translation and only allowed languages.

`tabKey` on a field is optional. It is forbidden when `form.tabs` is empty or omitted. When `form.tabs` is non-empty, every field must set `tabKey` to a tab `key`.

Tabs are layout only. Stored `answers` stay a flat `{fieldKey: value}` map. A single-page definition omits `tabs` and `tabKey`.

`type: "section"` is a layout field. It stores no answer. Answer validation skips it, and form-version migration (`DiffFormMigration`) ignores it. It rejects `required` (`required_not_applicable`), `onTop` (`on_top_not_applicable`), `defaultValue` (`default_value_not_applicable`), and `width` (`width_not_applicable`). A core section cannot be removed. A custom section is allowed and follows the same rules.

`width` on a core or custom data field is `20`, `25`, `33`, `50`, `67`, `75`, `80`, or `100`. Omitted means `100`. The same set applies to core data fields. `width` on `section`, `attachments`, or `watchlist` is `width_not_applicable`. Any other number is `width_invalid`.

Abstract widgets on a field are `widget` values `user_picker`, `person_picker`, and `radio_scale`. `companionKeys` lists sibling field keys rendered with a `user_picker`. The same hints appear on `core_rules` as `widget` and `companion_keys`.

`ADM_FRM-ERR-004` tab reasons (`meta.reason`, `meta.field`):

| `meta.reason` | `meta.field` |
| --- | --- |
| `tabs_not_allowed` | `""` |
| `tabs_min_count` | `""` |
| `too_many_tabs` | `""` |
| `tab_key_invalid` | tab `key` |
| `tab_key_duplicate` | tab `key` |
| `tab_label_empty` | tab `key` |
| `tab_language_not_allowed` | tab `key` |
| `tab_key_required` | field `key` |
| `tab_key_unknown` | field `key` |
| `tab_key_not_applicable` | field `key` |

#### Core skeletons

Field order is the registration order. `section: "core"` on each. Labels are localized; the English label is shown here. Omitted `enabled` means shown. Omitted `width` means 100.

`service_request` (`allows_tabs` true, no preview blocks, no core section):

| Key | Type | Locks and hints |
| --- | --- | --- |
| `title` | `text` | required and enabled locked, `maxLength` 500 |
| `requested_for` | `text` | `maxLength` 50, `widget` `user_picker`, `companionKeys` `urgency`, `impact` |
| `urgency` | `select` | `widget` `radio_scale`, `allow_default_value`, default `low`. Options `low`, `medium`, `high`, `critical` |
| `impact` | `select` | `widget` `radio_scale`, `allow_default_value`, default `low`. Options `low`, `medium`, `high`, `critical` |
| `description` | `textarea` | `maxLength` 4000, enabled, not locked |
| `quantity` | `number` | starts disabled, not locked |
| `watch_list` | `watchlist` | starts disabled, `allowRemoveDefaultWatchers` false |
| `attachments` | `attachments` | enabled, `onTop` false |

`organization` (`allows_tabs` false). Sections `section_basic_info` and `section_addresses` are enabled locked. `section_contact_info` and `section_notes` may be hidden.

| Key | Type | Locks and hints |
| --- | --- | --- |
| `section_basic_info` | `section` | enabled locked. Label "basic information" |
| `org_name` | `text` | required and enabled locked, `maxLength` 255, width 67 |
| `org_status` | `select` | required and enabled locked, `allow_default_value`, default `active`, width 33. Options `active`, `inactive`, `suspended` |
| `section_addresses` | `section` | enabled locked. Label "addresses" |
| `region_id` | `reference` | required and enabled locked, width 33. Locked dictionary `00000000-0000-0000-0000-000000000074`, `locked_binding_mode` `linked`, `locked_multiple` false |
| `address` | `text` | `maxLength` 500, width 67, enabled |
| `section_contact_info` | `section` | enabled, not locked. Label "contact information" |
| `contact_email` | `text` | `maxLength` 255, width 33, enabled |
| `contact_phone` | `text` | `maxLength` 50, width 33, enabled |
| `website` | `text` | `maxLength` 255, width 33, enabled |
| `section_notes` | `section` | enabled, not locked. Label "notes" |
| `notes` | `textarea` | `maxLength` 2000, width 100, enabled |

`user` (`allows_tabs` false, singleton, `region_id` null). Both sections are enabled locked.

| Key | Type | Locks and hints |
| --- | --- | --- |
| `section_basic_info` | `section` | enabled locked. Label "basic information" |
| `username` | `text` | required and enabled locked, `maxLength` 50, width 50 |
| `first_name` | `text` | required and enabled locked, `maxLength` 50, width 33 |
| `middle_name` | `text` | `maxLength` 50, width 33, enabled |
| `last_name` | `text` | required and enabled locked, `maxLength` 50, width 33 |
| `gender` | `select` | width 33, `allow_default_value`, default `n`. Options `m`, `f`, `n` |
| `organization_id` | `reference` | width 33, enabled. Locked dictionary `00000000-0000-0000-0000-000000000078`, `locked_binding_mode` `linked`, `locked_multiple` false |
| `manager_user_id` | `select` | width 33, `widget` `person_picker`, `forbid_static_options` |
| `position_id` | `reference` | width 33, enabled. Locked dictionary `00000000-0000-0000-0000-000000000071`, `locked_binding_mode` `linked`, `locked_multiple` false |
| `section_contact_info` | `section` | enabled locked. Label "contact information" |
| `mobile_phone` | `text` | `maxLength` 15, width 50, enabled |
| `email` | `text` | required and enabled locked, `maxLength` 255, width 50 |

`bot` (`allows_tabs` false, singleton, `region_id` null):

| Key | Type | Locks and hints |
| --- | --- | --- |
| `section_identity` | `section` | enabled locked. Label "identity" |
| `username` | `text` | required and enabled locked, `maxLength` 50, width 50 |
| `display_name` | `text` | required and enabled locked, `maxLength` 255, width 50 |
| `accountable_user_id` | `select` | required and enabled locked, width 50, `widget` `person_picker`, `forbid_static_options` |
| `description` | `textarea` | `maxLength` 5000, width 100, enabled |

### `GET /api/admin/app/forms/regions`

Success `ADM_FRM-SUC-011`. `data.regions[]` is one row per item of the system `regions` tree dictionary (`app.reference_dictionary_items` where `dictionary_id` is the regions dictionary):

```json
{
  "region_id": "region-item-uuid",
  "region_name": "North",
  "bound_form_id": null
}
```

`region_id` is that item's UUID (`item_id`). The JSON has no field named `id` or `item_id`. `region_name` is the English label, otherwise the Russian label, otherwise the item code. `bound_form_id` is the organization form bound to that item, or null.

### `POST /api/admin/app/forms/create`

```json
{
  "workItemKind": "service_request",
  "name": "Network access request"
}
```

Organization form:

```json
{
  "workItemKind": "organization",
  "name": "Regional organization",
  "regionId": "region-item-uuid"
}
```

`regionId` is the regions-dictionary item UUID returned as `region_id` by `GET /api/admin/app/forms/regions`.

The server creates the identity and the first draft from the kind skeleton. `form_id` is server-assigned.

Implemented kinds:

| `workItemKind` | `migration_policy` | `requires_region` | `allows_catalog_binding` | `allows_tabs` |
| --- | --- | --- | --- | --- |
| `service_request` | `frozen` | false | true | true |
| `organization` | `forward_active` | true | false | false |
| `user` | `forward_active` | false | false | false |
| `bot` | `forward_active` | false | false | false |

The first draft is the kind skeleton in [Definition document](#definition-document). `organization` binds one region: omit `regionId` and the server takes the first free region. `user` and `bot` are singletons with `region_id` null. `admin-forms-create.sh` deletes `regionId` when `workItemKind` is `user` or `bot`. A second user form or a second bot form returns `409 ADM_FRM-ERR-009` with `meta.reason` `singleton_form_already_exists` and `meta.kind`.

`regionId` on a kind that does not require a region returns `VAL-ERR-001` with `meta.reason` `region_requires_organization_kind`. No free region: `ADM_FRM-ERR-007` with `meta.reason` `no_free_regions`. A region already bound to a form: `ADM_FRM-ERR-007` with `region_already_bound`. Unknown region: `VAL-ERR-001` `region_not_found`. A kind the server cannot seed, including `incident`, `problem`, and `change`: `ADM_FRM-ERR-004` `work_item_kind_not_implemented`.

### Reference fields in a definition

A custom field may use `type: "reference"`:

- `dictionaryId`: UUID of an active dictionary. Discover ids with `role-basic` `scripts/reference-dictionaries-options.sh` (`GET /api/reference/dictionaries/options`). Item UUIDs: `scripts/reference-dictionary-items.sh <dictionary_id>` (`GET /api/reference/dictionaries/:id/items`).
- `bindingMode`: `linked` or `snapshot`. Omitted resolves to `linked` (`EffectiveBindingMode`). Set `snapshot` on a frozen form such as `service_request` when the answer must keep `id`, `code`, and `label`. `forward_active` forms (`organization`, `user`, `bot`) use `linked` unless the field sets `snapshot`.
- `multiple`: `true` or `false`. Omitted means one value.
- Do not send `defaultValue` on a custom reference field. Validation returns `default_value_not_applicable`. `defaultValue` is a string option id and only on a core field with `allow_default_value`.
- Definitions have no `visibilityRules`. A `type: "reference"` field cannot be a condition source.
- A snapshot item may include optional `path`: an array of localized labels for ancestors from the root down to the parent, excluding this item's own label. Flat items and tree roots omit `path`.

On a saved service request, a linked answer is a UUID string or an array of UUID strings. A snapshot answer stores `{ "id", "code", "label" }` (or an array of those objects) copied from the active item, plus `path` when the item is not a flat item or a tree root. The answers map stays flat: tabs and `section` fields do not add a nesting level, and a `section` field stores no answer.

Success `ADM_FRM-SUC-003`. `data` is the form detail.

`name` is 1–250 characters. A blank `name`, or a `name` longer than 250 characters, returns `400 ADM_FRM-ERR-011` with `meta.reason` `name_blank` or `name_too_long`.

### `PUT /api/admin/app/forms/<form_uuid>`

```json
{
  "name": "Network access request",
  "regionId": "region-item-uuid"
}
```

Omitted `name` or `regionId` is left unchanged (`COALESCE`). A blank `name`, or a `name` longer than 250 characters, returns `400 ADM_FRM-ERR-011` with `meta.reason` `name_blank` or `name_too_long`. `regionId` is a regions-dictionary item UUID. It is rejected on a form whose kind does not require a region (`service_request`, `user`, `bot`) with `region_requires_organization_kind`. A region already bound to another form: `ADM_FRM-ERR-007` `region_already_bound`.

Identity `status` is not writable.

Success `ADM_FRM-SUC-004`. `data` is the list row.

### `PUT /api/admin/app/forms/<form_uuid>/catalog`

```json
{
  "serviceId": "service-uuid",
  "order": 1,
  "translations": [
    {
      "languageCode": "english",
      "title": "Network access",
      "subject": "Request access"
    }
  ]
}
```

This call replaces the binding and replaces every catalog translation.

- `serviceId` omitted, `null`, or blank unbinds the form. `catalog_order` is stored as 0 and `order` is ignored.
- A non-null `serviceId` must be an existing service UUID, and the form's kind must be `service_request` (`catalog_binding_requires_service_request` otherwise).
- When bound, `order` must be at least 1. The server clamps it to the sibling count plus one.
- Catalog visibility is a bound service, an active form version (`status = active`), and the service's status. This request does not set a publication state.
- `translations` is required, 1–20 items. Each needs `languageCode` and `title` (1–250). `subject` is optional, max 250. A language outside `AdminApp.Forms` `allowed.languages` is `language_not_allowed`. The previous catalog translations are deleted first.

Success `ADM_FRM-SUC-010`. `data` is the form detail.

To unbind, send `serviceId: null` and the translations you want to keep. Omitting `translations` fails validation.

### `DELETE /api/admin/app/forms/<form_uuid>`

Success `ADM_FRM-SUC-005`: `data` is `{ "id", "name" }`.

Bound to a catalog service: `409 ADM_FRM-ERR-002` with `meta.reason` `bound_to_catalog_service` and `meta.serviceName` when a service name is available. Versions referenced by existing runtime records (`service_orders`, `service_requests`, `organizations`, `users`, `bots`): `409 ADM_FRM-ERR-008` with `meta.reason` `referenced_by_records` and `meta.counts` / `meta.totalCount`, or `meta.blocker` on a concurrent foreign-key conflict. A concurrent lock or deadlock: `409 ADM_FRM-ERR-012` with `meta.reason` `form_locked`. For an unbound, unreferenced form, cleanup removes dictionary links, catalog translations, and versions automatically in one transaction.

### `POST /api/admin/app/forms/<form_uuid>/draft`

No body. Creates a draft when none exists, cloning the current definition, or the kind skeleton when the form has never been published. An existing draft is returned as-is.

Success `ADM_FRM-SUC-006`: `data.draft_version_id` and `data.versions`.

### `PUT /api/admin/app/forms/versions/<version_uuid>`

```json
{
  "definition": {},
  "changeNote": "Adjust the request fields"
}
```

`definition` must be a valid form definition for that form's `workItemKind`. Copy the definition from `GET /api/admin/app/forms/<form_uuid>` and edit it. An empty object is not a valid definition. `changeNote` is optional, max 500 characters. `admin-forms-version-save.sh` posts the payload file unchanged, so `form.tabs`, `tabKey`, `type: "section"`, and `width` are stored as sent when validation accepts them.

Only a draft can be saved. A published version returns `ADM_FRM-ERR-003`. An invalid definition returns `ADM_FRM-ERR-004` with `meta.reason` and `meta.field`. Tab reasons are listed under [Definition document](#definition-document). Section fields also return `required_not_applicable`, `on_top_not_applicable`, `default_value_not_applicable`, and `width_not_applicable`. A `width` outside `20`, `25`, `33`, `50`, `67`, `75`, `80`, `100` on a data field is `width_invalid`. Core reference locks return `dictionary_id_locked`, `binding_mode_locked`, and `multiple_locked`.

Success `ADM_FRM-SUC-007`: `data.versions`.

### `POST /api/admin/app/forms/versions/<version_uuid>/publish`

No body. The draft becomes the active version. Previous active versions of that form are retired. The definition is validated again.

Success `ADM_FRM-SUC-008`. `data` is the form detail.

Not a draft: `ADM_FRM-ERR-003`. Invalid definition: `ADM_FRM-ERR-004`. Publish does not require a related process.

### `DELETE /api/admin/app/forms/versions/<version_uuid>`

No body. Deletes a draft version.

Success `ADM_FRM-SUC-009`: `data.form_id` and `data.versions`.

Missing version: `404 ADM_FRM-ERR-001`. A published version: `409 ADM_FRM-ERR-003`. The only draft version of an unpublished form: `409 ADM_FRM-ERR-010` with `meta.reason` `cannot_discard_only_version`.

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

`adminServices:settings:read:all` returns the standard rows in `AdminApp.Practices` and `AdminApp.Services.Fs.Quotas`. `settings:read:common` also returns standard `Work` rows (`Work.Retention`, `Work.Fs.Quotas`) and the system sections (`Application`, `Reports`, `Communications`). `Work.Visibility` is public, so it is not in this response. Reading those Work rows is not a `work:*` grant. Updating them requires `work:settings:update:all` on `role-work-admin`.

These rows are public (`is_public` true), so this GET does not return them:

- `AdminApp.Services` `allowed.languages` and `service.card.visibility.*`
- `AdminApp.Forms` `allowed.languages`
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

`sectionPath` this role may update (`adminServices:settings:update:all`):

- `AdminApp.Services` — public card-visibility booleans (`service.card.visibility.owner`, `service.card.visibility.technical.owner`, `service.card.visibility.dispatcher`, `service.card.visibility.support.tier1`, `service.card.visibility.support.tier2`, `service.card.visibility.support.tier3`) and public `allowed.languages`
- `AdminApp.Services.Fs.Quotas` — standard quota integers, same permission prefix as `AdminApp.Services` (`entity.max.bytes`, `entity.max.count`, `user.per.day.max.bytes`, `module.total.storage.max.bytes`)
- `AdminApp.Forms` — public `allowed.languages`
- `AdminApp.Practices` — standard settings `priority.matrix`, `escalation.practice_manager.policy`, `escalation.company_head.policy`, `time_tracking.require_actual_on_close`

`Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` are `work:settings`. This role cannot update them. `role-work-admin` holds `work:settings:update:all`.

`allowed.languages` must stay a subset of the global allowed languages. When `Application.RegionalSettings` `languages.scope` is `"global"`, the UI ignores the module list. `languages.scope` is a public setting and is not in `GET /api/core/settings`.

Success `ADM_STG-SUC-001`. `data` is the updated setting (`section_path`, `setting_name`, `value`, `is_public`).

A section outside `adminServices:settings`, including every `Work.*` section, returns `AZN-ERR-403`.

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
- settings updates outside `AdminApp.Services`, `AdminApp.Services.Fs.Quotas`, `AdminApp.Forms`, and `AdminApp.Practices`
- `GET /api/public/settings` (public rows such as `allowed.languages` and card visibility are written through `POST /api/admin/settings/update` and are not returned by `GET /api/core/settings`)
- `GET /api/core/item-selector/search-users` and `search-groups` (`role-basic`)
- `GET /api/core/item-selector/search-organizations` and `search-participants`
- attachment upload (`role-basic` owns `/api/fs`)
