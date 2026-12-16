# API contract — role-admin-services-auditor

<!--
version: 0.29.14
Short description: Design-time read contract for role-admin-services-auditor.
File: api-contract.md
Last release: 0.29.14

Changes in v0.29.14:
- GET /api/admin/app/forms/fetch-all and GET /api/admin/app/forms/:id include allows_tabs. Detail includes preview_blocks and core_rules reference locks. Stored definitions may include form.tabs, field tabKey, and type section. Width on data fields is 20, 25, 33, 50, 67, 75, 80, or 100. person_picker is a core widget. The kinds table includes allows_tabs.
- List and detail rows still have no catalog_status.

Changes in v0.29.7:
- Form list query parameters and form rows no longer include a catalog publication state.

Changes in v0.28.18:
- Maps to role.adminServices.auditor. Design-time reads only.
- Document workItemKind bot, kindFilter values user and bot, and regions from the system regions tree dictionary.
- Runtime Work audit is role.work.auditor plus the role-work-* skills.

Changes in v0.28.13:
- Document migration_policy, requires_region, allows_catalog_binding, core_rules, the user kind, and reference fields.
- Point discussion and files at role-basic.

Changes in v0.28.3:
- Initial contract for the design-time reads: catalog services, work-item forms, and settings (`/api/admin/app/services/*`, `/api/admin/app/forms/*`, `GET /api/core/settings`).
- Runtime oversight is the read scripts of the work skills plus `role-basic` (`chat-channel-get.sh` on channel `requester`, and `fs-files-list.sh`). `service:requests:read:all` is full read-only visibility across all rows.
-->

Reference for `role-admin-services-auditor`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

JWT is acquired via `POST /api/auth/bot/token` (see `role-basic`).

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

## Field naming

- Query parameters are the names below. Several are camelCase (`itemsPerPage`, `searchQuery`, `sortBy`, `sortDesc`, `serviceId`, `statusFilter`, `kindFilter`, `catalogBinding`). Exceptions that stay a single lowercase word, or snake_case, are called out per endpoint (`status`, `search`, `q`, `language`, `unbound`).
- Response entities are snake_case (`service_id`, `work_item_kind`).
- Pagination blocks use camelCase (`totalItems`, `totalPages`, `currentPage`, `itemsPerPage`).
- This skill sends no JSON bodies. Do not mirror response snake_case keys into write bodies in other skills.

## Scope behavior

`role.adminServices.auditor` holds `adminServices:module:access`, `adminServices:settings:access`, `adminServices:settings:read:all`, and `adminServices:items:read:all`. `settings:read:common` comes from `role.users.registered`.

`adminServices:items:read:all` reads every catalog service and work-item form. There is no own-row filter on those admin reads.

The group has no `work:*` permission. Runtime Work audit is `role.work.auditor`, composed from `role-basic`, `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`.

Catalog service and form routes also require the services module to be enabled. This skill does not call Work routes.

## Design-time endpoints

### `GET /api/admin/app/services/fetchallservices`

- Script: `admin-services-list.sh`
- Permission: `adminServices:items:read` (`adminServices:items:read:all` satisfies it)
- Success code: `ADM_SVC-SUC-004`
- Query params (all optional):
  - `page` (default `1`)
  - `itemsPerPage` (default `25`, values outside `1..100` become `25`)
  - `searchQuery` — contains-match on the resolved name or `service_id`
  - `sortBy` — `service_id` | `name` | `status` | `owner` | `technical_owner` | `created_at` | `modified_at` (unknown falls back to `name`)
  - `sortDesc` — `true` sends descending; omitted is ascending
  - `status` — repeatable. Allow-list: `draft`, `active`, `planned_maintenance`, `emergency_maintenance`, `archived`. Unknown values are dropped. Empty means no status filter.
  - `language` — `english` or `russian` (default `english`), used to pick the display name
- `data` shape:

```json
{
  "services": [
    {
      "id": "uuid",
      "service_id": "svc-abc12",
      "translation_key": "service.svcabc12",
      "name": "Service title",
      "status": "active",
      "catalog_section_ids": ["section-uuid"],
      "icon_name": null,
      "owner_user_id": "uuid",
      "owner": "Display name",
      "technical_owner": "Display name",
      "created_at": "2026-01-01T00:00:00Z",
      "created_by": "uuid",
      "modified_at": null,
      "modified_by": null
    }
  ],
  "pagination": {
    "totalItems": 1,
    "totalPages": 1,
    "currentPage": 1,
    "itemsPerPage": 25
  }
}
```

`id` is the row UUID. `service_id` is the human-readable code.

### `GET /api/admin/app/services/fetchsingleservice`

- Script: `admin-services-get.sh <service_uuid>`
- Permission: `adminServices:items:read`
- Success code: `ADM_SVC-SUC-001`
- Query: `id` (required UUID)
- Missing `id`: `VAL-ERR-400`. Unknown id: `USR-ERR-404`.
- `data` is one service object: identity (`id`, `service_id`, `translation_key`, `status`, `catalog_section_ids`, `icon_name`, `comments`, audit columns), owner (`owner_user_id`, `owner` username), role labels (`technical_owner`, `dispatcher`, `support_tier1`, `support_tier2`, `support_tier3`), and `translations[]` (`translation_id`, `language_code`, `name`, `description_short`, `description_long`, `purpose`).

### `GET /api/admin/app/services/services/search`

- Script: `admin-services-search.sh <query>`
- Permission: `adminServices:items:read`
- Success code: `ADM_SVC-SUC-016`
- Query: `q` (contains-match on name, `service_id`, or `translation_key`), `limit` (default `20`, outside `1..100` becomes `20`), `language` (default `english`)
- `data`: `{ "items": [{ "uuid", "name", "service_id" }] }`

### `GET /api/admin/app/services/forms/search`

- Script: `admin-services-forms-search.sh`
- Permission: `adminServices:items:read`
- Success code: `ADM_SVC-SUC-015`
- Query: `q` (optional contains-match on form name or `form_id`), `limit` (default `20`, max `100`), `unbound=true` to keep only unbound `service_request` forms
- Only forms with a current version are returned.
- `data`: `{ "items": [{ "uuid", "name", "form_id", "current_version_number" }] }`

### `GET /api/admin/app/services/catalog-section-options`

- Script: `admin-services-catalog-section-options.sh`
- Permission: `adminServices:items:read`
- Success code: `ADM_SVC-SUC-006`
- `data` is an array of `{ "section_id", "name", "status" }`.

### `GET /api/admin/app/forms/fetch-all`

- Script: `admin-forms-list.sh`
- Permission: `adminServices:items:read`
- Success code: `ADM_FRM-SUC-001`
- Query params (all optional):
  - `page`, `itemsPerPage` — same bounds as the service list (`1..100`, default `25`)
  - `searchQuery` — contains-match on name or `form_id`
  - `statusFilter` — repeatable `draft` | `active`. This is the derived identity status (`draft` when there is no current version, otherwise `active`). Unknown values are dropped.
  - `kindFilter` — repeatable `service_request` | `incident` | `problem` | `change` | `organization` | `user` | `bot`. The server allow-list keeps `user` and `bot`.
  - `serviceId` — UUID; omit to list every service
  - `catalogBinding` — repeatable `bound` | `unbound`
  - `sortBy` — `form_id` | `name` | `work_item_kind` | `status` | `service_name` | `owner` | `created_at` | `updated_at` (unknown falls back to `name`)
  - `sortDesc` — `true` or omitted
- `data.forms[]` fields: `id` (UUID), `form_id` (human-readable code), `work_item_kind`, `migration_policy` (`frozen` or `forward_active`), `requires_region`, `allows_catalog_binding`, `allows_tabs`, `name`, `status`, `current_version_id`, `current_version_number`, `draft_version_id`, `draft_version_number`, `service_id`, `service_name`, `catalog_order`, `region_id`, `region_name`, `owner_user_id`, `owner`, `created_at`, `updated_at`. There is no `catalog_status`. `allows_tabs` is true for `service_request` and false for `organization`, `user`, and `bot`.
- `data.pagination` matches the service list

### `GET /api/admin/app/forms/:id`

- Script: `admin-forms-get.sh <form_uuid>`
- Permission: `adminServices:items:read`
- Success code: `ADM_FRM-SUC-002`
- A non-UUID or unknown id is `404` `ADM_FRM-ERR-001`.
- `data` is the list row plus `core_rules`, `preview_blocks` when the kind registers any, `versions[]` (each version has `id`, `version_number`, `status`, `definition`, `change_note`, publish and audit fields) and `catalog_translations[]` (`language_code`, `title`, `subject`). `definition` is the stored form definition JSON. `core_rules` maps each core field key to `required_locked`, `enabled_locked`, `locked_max_length`, `allow_default_value`, `forbid_static_options`, `widget`, `companion_keys`, and, when set, `locked_dictionary_id`, `locked_binding_mode`, `locked_multiple`.
- `preview_blocks[]` is `{ "key", "placement", "label", "fields" }`. `placement` is `after_section:<sectionKey>` or `footer`. Each field is `{ "label", "type", "width", "hint" }`. These are read-only operational sections, not stored fields. `service_request` omits `preview_blocks`. `organization` has `hierarchy` after `section_basic_info`. `user` has `status` after `section_basic_info` and `security` at `footer`. `bot` has `operations` after `section_identity` and `audit` at `footer`.

Registered kinds:

| `work_item_kind` | `migration_policy` | `requires_region` | `allows_catalog_binding` | `allows_tabs` |
| --- | --- | --- | --- | --- |
| `service_request` | `frozen` | false | true | true |
| `organization` | `forward_active` | true | false | false |
| `user` | `forward_active` | false | false | false |
| `bot` | `forward_active` | false | false | false |

`service_request` core fields, in order: `title`, `requested_for` (`widget` `user_picker`, companions `urgency` and `impact`), `urgency` and `impact` (`widget` `radio_scale`), `description`, `quantity`, `watch_list`, `attachments`. No core `section`. `organization`, in order: section `section_basic_info` (enabled locked), `org_name` (required and enabled locked), `org_status` (required and enabled locked), section `section_addresses` (enabled locked), `region_id` (locked dictionary `00000000-0000-0000-0000-000000000074`, `linked`, single, required and enabled locked), `address`, section `section_contact_info` (may be hidden), `contact_email`, `contact_phone`, `website`, section `section_notes` (may be hidden), `notes`. `user` is a singleton (`region_id` null), in order: section `section_basic_info` (enabled locked), `username`, `first_name`, `middle_name`, `last_name`, `gender`, `organization_id` (locked to `00000000-0000-0000-0000-000000000078`, `linked`, single), `manager_user_id` (`widget` `person_picker`, static options forbidden), `position_id` (locked to `00000000-0000-0000-0000-000000000071`, `linked`, single), section `section_contact_info` (enabled locked), `mobile_phone`, `email`. `username`, `first_name`, `last_name`, and `email` are required and enabled locked. `bot` is a singleton (`region_id` null), in order: section `section_identity` (enabled locked), `username`, `display_name`, `accountable_user_id` (`person_picker`, static options forbidden, required and enabled locked), `description`. `username` and `display_name` are required and enabled locked. `incident`, `problem`, and `change` are filter names only.

`definition.form.tabs`, when present, is `{ "key", "label" }[]` on a `service_request` form (`allows_tabs` true). Omitted or empty tabs are a single-page form. A non-empty list has 2 to 12 tabs. `tabKey` is omitted on a single-page form and, when tabs are present, is set on every field to a tab `key`. `type: "section"` is layout only and stores no answer. Tabs and sections do not change the answers shape: a runtime `answers` object stays a flat `{fieldKey: value}` map. `width` on a core or custom data field is `20`, `25`, `33`, `50`, `67`, `75`, `80`, or `100` (omitted means `100`). `section`, `attachments`, and `watchlist` do not carry `width`.

A custom `type: "reference"` field has `dictionaryId` (active dictionary from `role-basic` `scripts/reference-dictionaries-options.sh`), `bindingMode` (`linked` or `snapshot`; omitted means `linked`), and `multiple`. Item UUIDs come from `scripts/reference-dictionary-items.sh <dictionary_id>`. Custom reference fields do not carry `defaultValue`. Definitions have no `visibilityRules`, and a reference field is not a condition source. A linked answer is a UUID string or an array of UUID strings. A snapshot answer stores `{ "id", "code", "label" }` and may include `path` (ancestor localized labels) when the item is not a flat item or a tree root.

### `GET /api/admin/app/forms/regions`

- Script: `admin-forms-regions.sh`
- Permission: `adminServices:items:read`
- Success code: `ADM_FRM-SUC-011`
- `data.regions[]` is one row per item of the system `regions` tree dictionary. `region_id` is that item's UUID (`item_id`). The JSON has no field named `id` or `item_id`. `region_name` is the English label, otherwise the Russian label, otherwise the item code. `bound_form_id` is the organization form bound to that item, or null.

### `GET /api/core/settings`

- Script: `admin-services-settings-get.sh`
- Success code: `STG-SUC-002`
- `data`: `{ "settings": { "<section.path>": {} }, "defaults": {} }`
- The response is standard settings only (`is_public` false and not confidential), then limited to sections the caller may read.
- `adminServices:settings:read:all` covers standard rows in `AdminApp.Practices` and `AdminApp.Services.Fs.Quotas`. Public keys on `AdminApp.Services` and `AdminApp.Forms` (`allowed.languages`, card visibility) are not in this response.
- `settings:read:common` also returns standard rows under `Application`, `Work`, `Reports`, and `Communications`, including `Work.Retention` and `Work.Fs.Quotas`. `Work.Visibility` is public, so it is absent. That read is not a `work:*` grant.
- Updating `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` requires `work:settings:update:all` on `role-work-admin`. Settings update (`POST /api/admin/settings/update`) is out of scope for this skill.

```bash
jq '.data.settings["AdminApp.Services"]'
```

## Runtime audit

This skill does not call Work routes. Runtime Work audit is `role.work.auditor`, composed from `role-basic`, `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`. Payloads for those routes live in those skills.

## Common error codes

- `AUT-ERR-401`: missing, invalid, or expired JWT. `role-request.sh` retries once after re-auth.
- `AZN-ERR-403`: missing permission, or the account is disabled
- `ADM_SRV-ERR-403-MODULE-DISABLED`: services module is off (catalog service and form routes)
- `VAL-ERR-400`: service fetch called without `id`
- `USR-ERR-404`: service UUID not found
- `ADM_FRM-ERR-001`: form UUID not found or not a UUID
- `SYS-ERR-500`: internal error

## Non-goals

This skill does not call:

- `POST /api/admin/app/services/create`, `/update`, `/deleteservices`, `/assign-owner`
- `POST /api/admin/app/forms/create`, `PUT /api/admin/app/forms/:id`, `PUT /api/admin/app/forms/:id/catalog`, `DELETE /api/admin/app/forms/:id`, or any `/api/admin/app/forms/versions/*` or `/:id/draft` route
- `POST /api/admin/settings/update`
- Any `/api/work/*` route. Runtime Work audit is `role.work.auditor` plus `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`
- Updates to `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` (`role-work-admin`, `work:settings`)
- Any `/api/admin/app/processes/*` route
