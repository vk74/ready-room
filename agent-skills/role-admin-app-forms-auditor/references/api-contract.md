# API contract — role-admin-app-forms-auditor

<!--
version: 0.29.19
Short description: Design-time read contract for role-admin-app-forms-auditor.
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- Document local form reads, capabilities, the product kind, GET /:id/usage, and GET /api/admin/app/access.
- Local denials are AZN-ERR-403 without meta.required.

Changes in v0.29.16:
- Initial contract for role.adminApp.formsAuditor. Form reads and AdminApp.Forms settings moved from the former services auditor skill.
- Form routes require adminApp:forms:read and do not use the services module gate.
- GET /api/admin/app/services/forms/search requires adminApp:forms:read. GET /api/admin/app/services/services/search accepts adminApp:forms:read.
-->

Reference for `role-admin-app-forms-auditor`.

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
  "code": "ADM_FRM-SUC-001",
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
- Response entities are snake_case (`work_item_kind`, `form_id`).
- Pagination blocks use camelCase (`totalItems`, `totalPages`, `currentPage`, `itemsPerPage`).
- This skill sends no JSON bodies. Do not mirror response snake_case keys into write bodies in other skills.

## Scope behavior

`role.adminApp.formsAuditor` holds `adminApp:module:access`, `adminApp:forms:read:all`, `adminApp:settings:forms:access`, and `adminApp:settings:forms:read:all`. `settings:read:common` comes from `role.users.registered`.

`adminApp:forms:read:all` reads every work-item form. Without that grant, list, fetch, and usage keep only forms the caller owns, or `service_request` forms bound to a service where the caller is `owner`, `technical_owner`, or `dispatcher`. A dispatcher is read-only and uses this skill. A global form owner, and a bound-service owner or technical_owner, use `role-admin-app-forms-admin` for writes.

`GET /api/admin/app/access` (`role-basic` `admin-app-access-get.sh`, `ADM_APP-SUC-001`) reports `data.forms.canViewSection` and `data.forms.canCreateServiceRequest`.

List rows and form detail include `capabilities`: `can_update`, `can_delete`, `can_change_owner`, `can_bind_catalog_service`, `can_change_catalog_order`. Fetch returns the form as `data`, so the flags are `data.capabilities`. A local denial is `403 AZN-ERR-403` without `meta.required`.

Form routes under `/api/admin/app/forms/*` and `GET /api/admin/app/services/forms/search` do not require `services.module.enabled`. `GET /api/admin/app/services/services/search` still requires the services module.

The group has no `work:*` permission. Runtime Work audit is `role.work.auditor`, composed from `role-basic`, `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`.

## Design-time endpoints

### `GET /api/admin/app/services/forms/search`

- Script: `admin-services-forms-search.sh`
- Permission: `adminApp:forms:read`
- Success code: `ADM_SVC-SUC-015`
- Query: `q` (optional contains-match on form name or `form_id`), `limit` (default `20`, max `100`), `unbound=true` to keep only unbound `service_request` forms
- Only forms with a current version are returned.
- This route does not require `services.module.enabled`.
- `data`: `{ "items": [{ "uuid", "name", "form_id", "current_version_number" }] }`

### `GET /api/admin/app/services/services/search`

- Script: `admin-services-search.sh <query>`
- Permission: `adminApp:forms:read` or `adminApp:services:read`, or a local card role when both global grants are absent
- Success code: `ADM_SVC-SUC-016`
- Query: `q` (contains-match on name, `service_id`, or `translation_key`), `limit` (default `20`, outside `1..100` becomes `20`), `language` (default `english`)
- This route still requires `services.module.enabled`.
- Without `adminApp:services:read:all` and `adminApp:forms:read:all`, results are limited to locally readable services. No local card role: `403 AZN-ERR-403`.
- `data`: `{ "items": [{ "uuid", "name", "service_id" }] }`

### `GET /api/admin/app/forms/fetch-all`

- Script: `admin-forms-list.sh`
- Permission: `adminApp:forms:read`, or local form ownership / bound-service card role / local service_request create
- Success code: `ADM_FRM-SUC-001`
- Query params (all optional):
  - `page`, `itemsPerPage` — same bounds as the service list (`1..100`, default `25`)
  - `searchQuery` — contains-match on name or `form_id`
  - `statusFilter` — repeatable `draft` | `active`. This is the derived identity status (`draft` when there is no current version, otherwise `active`). Unknown values are dropped.
  - `kindFilter` — repeatable `service_request` | `incident` | `problem` | `change` | `organization` | `user` | `bot` | `product`. The server allow-list keeps `user`, `bot`, and `product`.
  - `serviceId` — UUID; omit to list every service
  - `catalogBinding` — repeatable `bound` | `unbound`
  - `sortBy` — `form_id` | `name` | `work_item_kind` | `status` | `service_name` | `owner` | `created_at` | `updated_at` (unknown falls back to `name`)
  - `sortDesc` — `true` or omitted
- `data.forms[]` fields: `id` (UUID), `form_id` (human-readable code), `work_item_kind`, `migration_policy` (`frozen` or `forward_active`), `requires_region`, `allows_catalog_binding`, `allows_tabs`, `name`, `status`, `current_version_id`, `current_version_number`, `draft_version_id`, `draft_version_number`, `service_id`, `service_name`, `catalog_order`, `region_id`, `region_name`, `owner_user_id`, `owner`, `created_at`, `updated_at`, `products_count`, `capabilities`. There is no `catalog_status`. `allows_tabs` is true for `service_request` and `product`, and false for `organization`, `user`, and `bot`.
- `data.pagination` matches the service list

### `GET /api/admin/app/forms/:id`

- Script: `admin-forms-get.sh <form_uuid>`
- Permission: `adminApp:forms:read`, or local read of that form
- Success code: `ADM_FRM-SUC-002`
- A non-UUID or unknown id is `404` `ADM_FRM-ERR-001`. An unreadable form is `403 AZN-ERR-403` without `meta.required`.
- `data` is the list row plus `core_rules`, `preview_blocks` when the kind registers any, `versions[]` (each version has `id`, `version_number`, `status`, `definition`, `change_note`, publish and audit fields) and `catalog_translations[]` (`language_code`, `title`, `subject`). `data.capabilities` is the caller's write access. `definition` is the stored form definition JSON. `core_rules` maps each core field key to `required_locked`, `enabled_locked`, `locked_max_length`, `allow_default_value`, `forbid_static_options`, `widget`, `companion_keys`, and, when set, `locked_dictionary_id`, `locked_binding_mode`, `locked_multiple`.
- `preview_blocks[]` is `{ "key", "placement", "label", "fields" }`. `placement` is `after_section:<sectionKey>` or `footer`. Each field is `{ "label", "type", "width", "hint" }`. These are read-only operational sections, not stored fields. `service_request` omits `preview_blocks`. `organization` has `hierarchy` after `section_basic_info`. `user` has `status` after `section_basic_info` and `security` at `footer`. `bot` has `operations` after `section_identity` and `audit` at `footer`.

Registered kinds:

| `work_item_kind` | `migration_policy` | `requires_region` | `allows_catalog_binding` | `allows_tabs` |
| --- | --- | --- | --- | --- |
| `service_request` | `frozen` | false | true | true |
| `organization` | `forward_active` | true | false | false |
| `user` | `forward_active` | false | false | false |
| `bot` | `forward_active` | false | false | false |
| `product` | `forward_active` | false | false | true |

The global `product` kind is a singleton (`form_scope = 'global'`), with custom starter section `section_additional_attributes`. A second global product form is `ADM_FRM-ERR-009`. Private `product` and `product_line` forms are managed inside the Products skills.

`service_request` core fields, in order: `title`, `requested_for` (`widget` `user_picker`, companions `urgency` and `impact`), `urgency` and `impact` (`widget` `radio_scale`), `description`, `quantity`, `watch_list`, `attachments`. No core `section`. `organization`, in order: section `section_basic_info` (enabled locked), `org_name` (required and enabled locked), `org_status` (required and enabled locked), section `section_addresses` (enabled locked), `region_id` (locked dictionary `00000000-0000-0000-0000-000000000074`, `linked`, single, required and enabled locked), `address`, section `section_contact_info` (may be hidden), `contact_email`, `contact_phone`, `website`, section `section_notes` (may be hidden), `notes`. `user` is a singleton (`region_id` null), in order: section `section_basic_info` (enabled locked), `username`, `first_name`, `middle_name`, `last_name`, `gender`, `organization_id` (locked to `00000000-0000-0000-0000-000000000078`, `linked`, single), `manager_user_id` (`widget` `person_picker`, static options forbidden), `position_id` (locked to `00000000-0000-0000-0000-000000000071`, `linked`, single), section `section_contact_info` (enabled locked), `mobile_phone`, `email`. `username`, `first_name`, `last_name`, and `email` are required and enabled locked. `bot` is a singleton (`region_id` null), in order: section `section_identity` (enabled locked), `username`, `display_name`, `accountable_user_id` (`person_picker`, static options forbidden, required and enabled locked), `description`. `username` and `display_name` are required and enabled locked. `incident`, `problem`, and `change` are filter names only.

`definition.form.tabs`, when present, is `{ "key", "label" }[]` on a `service_request` form (`allows_tabs` true). Omitted or empty tabs are a single-page form. A non-empty list has 2 to 12 tabs. `tabKey` is omitted on a single-page form and, when tabs are present, is set on every field to a tab `key`. `type: "section"` is layout only and stores no answer. Tabs and sections do not change the answers shape: a runtime `answers` object stays a flat `{fieldKey: value}` map. `width` on a core or custom data field is `20`, `25`, `33`, `50`, `67`, `75`, `80`, or `100` (omitted means `100`). `section`, `attachments`, and `watchlist` do not carry `width`.

A custom `type: "reference"` field has `dictionaryId` (active dictionary from `role-basic` `scripts/reference-dictionaries-options.sh`), `bindingMode` (`linked` or `snapshot`; omitted means `linked`), and `multiple`. Item UUIDs come from `scripts/reference-dictionary-items.sh <dictionary_id>`. Custom reference fields do not carry `defaultValue`. Definitions have no `visibilityRules`, and a reference field is not a condition source. A linked answer is a UUID string or an array of UUID strings. A snapshot answer stores `{ "id", "code", "label" }` and may include `path` (ancestor localized labels) when the item is not a flat item or a tree root.

### `GET /api/admin/app/forms/:id/usage`

- Script: `admin-forms-usage-list.sh <form_uuid> [--limit N] [--offset N]`
- Permission: same read gate as form fetch
- Success code: `ADM_FRM-SUC-012`
- Query: `limit` (1..200, default 50) and `offset` (>= 0, default 0). The server clamps out-of-range values.
- A missing or non-global form is `404 ADM_FRM-ERR-001`. An unreadable form is `403 AZN-ERR-403` without `meta.required`.
- `data`: `{ "products": [...], "products_total", "limit", "offset" }`. Each product row is `product_id`, `product_code`, `name`, `status_code`, `form_version_id`, `version_number`, `version_status`.

### `GET /api/admin/app/forms/regions`

- Script: `admin-forms-regions.sh`
- Permission: `adminApp:forms:read`
- Success code: `ADM_FRM-SUC-011`
- `data.regions[]` is one row per item of the system `regions` tree dictionary. `region_id` is that item's UUID (`item_id`). The JSON has no field named `id` or `item_id`. `region_name` is the English label, otherwise the Russian label, otherwise the item code. `bound_form_id` is the organization form bound to that item, or null.

### `GET /api/core/settings`

- Script: `admin-forms-settings-get.sh`
- Success code: `STG-SUC-002`
- `data`: `{ "settings": { "<section.path>": {} }, "defaults": {} }`
- The response is standard settings only (`is_public` false and not confidential), then limited to sections the caller may read.
- `adminApp:settings:forms:read:all` covers standard rows in `AdminApp.Forms`. Public keys on `AdminApp.Forms` (`allowed.languages`) are not in this response.
- `settings:read:common` also returns standard rows under `Application`, `Work`, `Reports`, and `Communications`, including `Work.Retention` and `Work.Fs.Quotas`. `Work.Visibility` is public, so it is absent. That read is not a `work:*` grant.
- Updating `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` requires `work:settings:update:all` on `role-work-admin`. Settings update (`POST /api/admin/settings/update`) is out of scope for this skill.

```bash
jq '.data.settings["AdminApp.Forms"]'
```

## Runtime audit

This skill does not call Work routes. Runtime Work audit is `role.work.auditor`, composed from `role-basic`, `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`. Payloads for those routes live in those skills.

## Common error codes

- `AUT-ERR-401`: missing, invalid, or expired JWT. `role-request.sh` retries once after re-auth.
- `AZN-ERR-403`: missing permission, a local form denial (no `meta.required`), or the account is disabled
- `ADM_SRV-ERR-403-MODULE-DISABLED`: services module is off (`GET /api/admin/app/services/services/search` only)
- `ADM_FRM-ERR-001`: form UUID not found or not a UUID
- `SYS-ERR-500`: internal error

## Non-goals

This skill does not call:

- `POST /api/admin/app/forms/create`, `PUT /api/admin/app/forms/:id`, `PUT /api/admin/app/forms/:id/catalog`, `DELETE /api/admin/app/forms/:id`, `POST /api/admin/app/forms/assign-owner`, or any `/api/admin/app/forms/versions/*` or `/:id/draft` route
- Catalog service list, get, create, update, delete, or assign-owner (`role-admin-app-services-*`)
- `POST /api/admin/settings/update`
- Any `/api/work/*` route. Runtime Work audit is `role.work.auditor` plus `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`
- Updates to `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` (`role-work-admin`, `work:settings`)
- Any `/api/admin/app/processes/*` route
