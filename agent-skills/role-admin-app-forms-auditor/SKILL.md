---
name: role-admin-app-forms-auditor
description: >
  Read-only design-time oversight of work-item forms (service_request,
  organization, user, bot, and the global product form) and AdminApp.Forms
  settings for bots mapped to role.adminApp.formsAuditor, and for a local
  dispatcher on a bound catalog service.
last_release: "0.29.19"
compatibility: Requires curl, jq, and network access to the evi instance. Self-contained — auth helper scripts are vendored in scripts/_lib (set REQUEST_SCRIPT to override).
required_environment_variables:
  - name: BASE_URL
    prompt: evi instance base URL (e.g. https://evi.example.com or http://localhost:7070)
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
    prompt: Path to a PEM CA certificate for the evi endpoint
    help: Optional. Preferred over TLS_INSECURE for trusted self-hosted certs.
    required_for: custom/private CA deployments
  - name: AGENT_HOME
    prompt: Base directory for local agent cache and state
    help: Optional. Defaults to ~/.agent-skills; used by role-basic cache files.
    required_for: custom local runtime layout
---

# role-admin-app-forms-auditor

<!--
version: 0.29.19
Short description: Design-time read-only oversight for role.adminApp.formsAuditor.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- admin-forms-list.sh accepts --kind product.
- Document local form access. A bound-service dispatcher uses this skill. A global form owner, and a bound-service owner or technical_owner, use role-admin-app-forms-admin.
- Added admin-forms-usage-list.sh for GET /api/admin/app/forms/:id/usage. Document the product kind, capabilities, and GET /api/admin/app/access.

Changes in v0.29.16:
- Initial skill for role.adminApp.formsAuditor. Form reads and AdminApp.Forms settings moved from the former services auditor skill.
- Form routes require adminApp:forms:read and do not use the services module gate.
- GET /api/admin/app/services/forms/search requires adminApp:forms:read. GET /api/admin/app/services/services/search accepts adminApp:forms:read.
-->

Read-only design-time oversight for bots assigned to `role.adminApp.formsAuditor`, and for an active bot with no `role.adminApp.forms*` group that is a local `dispatcher` on a catalog service bound to a `service_request` form.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role mapping

This skill is the agent counterpart of system group `role.adminApp.formsAuditor`.

Permissions the group holds:

- `adminApp:module:access`
- `adminApp:forms:read:all`
- `adminApp:settings:forms:access`
- `adminApp:settings:forms:read:all`

`settings:read:common` comes from `role.users.registered`. It is not a grant on `role.adminApp.formsAuditor`.

`adminApp:forms:read:all` satisfies the admin route gate `adminApp:forms:read`.

The group has no `adminApp:services:*` grant and no `work:*` permission. Catalog service writes stay in `role-admin-app-services-admin`. Form writes stay in `role-admin-app-forms-admin`.

## Local form access

Check section visibility first with `role-basic/scripts/admin-app-access-get.sh` (`GET /api/admin/app/access`, `ADM_APP-SUC-001`). Open Admin Forms when `data.forms.canViewSection` is true. `data.forms.canCreateServiceRequest` is true when the caller may create a `service_request` form.

A bot without `role.adminApp.forms*` can still enter through form ownership or a card role on the bound catalog service:

- Global form owner (`owner_user_id` on `form_scope = 'global'`): read, update identity/versions/publish/discard (`can_update=true`), assign-owner (`can_change_owner=true`), and delete an own never-published draft (`current_version_id IS NULL` -> `can_delete=true`) when the form is unbound and unreferenced. Use `role-admin-app-forms-admin`.
- Bound catalog service card roles (`owner`, `technical_owner`, `dispatcher` on the bound `service_request` form's `service_id`): read (`CanReadForm`). A dispatcher uses this skill.
- Bound-service `owner` and `technical_owner` also grant `can_bind_catalog_service` when combined with `can_update` and a writable service, and `can_change_catalog_order` when combined with `can_update` and a write role on the bound service. Those writes use `role-admin-app-forms-admin`.
- Local `service_request` form creation is allowed when `services.module.enabled` is true, the caller owns a service or holds `technical_owner`, and `owners.ValidateForCreate` accepts the caller as a staff owner (`forms.canCreateServiceRequest`). That create uses `role-admin-app-forms-admin`.

List rows and form detail include `capabilities` (`can_update`, `can_delete`, `can_change_owner`, `can_bind_catalog_service`, `can_change_catalog_order`). Fetch returns the form as `data`, so the flags are `data.capabilities`. A local denial is `403 AZN-ERR-403` without `meta.required`.

The global `product` kind is `form_scope = 'global'`, a singleton, `forward_active`, `requires_region=false`, `allows_catalog_binding=false`, `allows_tabs=true`, with custom starter section `section_additional_attributes`. A second global product form is `ADM_FRM-ERR-009`. List rows include `products_count`. `GET /api/admin/app/forms/:id/usage` (`admin-forms-usage-list.sh`) pages the products that assign the form. Private `product` and `product_line` forms are managed inside the Products skills, not this Forms library.

## Role composition

- `role-basic` obtains and refreshes the JWT. This skill calls `/api/*` only through `role-request.sh`.
- This skill wraps the design-time form reads: `/api/admin/app/forms/*`, `GET /api/admin/app/services/forms/search`, `GET /api/admin/app/services/services/search`, and `GET /api/core/settings`.
- Form writes and `AdminApp.Forms` updates belong to `role-admin-app-forms-admin`. Catalog service administration belongs to `role-admin-app-services-admin` and `role-admin-app-services-auditor`.

## Scope

Design-time reads wrapped by this skill:

- `adminApp.forms.list` -> `GET /api/admin/app/forms/fetch-all`
- `adminApp.forms.get` -> `GET /api/admin/app/forms/:id`
- `adminApp.forms.usage` -> `GET /api/admin/app/forms/:id/usage`
- `adminApp.forms.regions` -> `GET /api/admin/app/forms/regions`
- `adminApp.forms.search` -> `GET /api/admin/app/services/forms/search`
- `adminApp.services.search` -> `GET /api/admin/app/services/services/search`
- `adminApp.forms.settings.read` -> `GET /api/core/settings`

Form routes do not require `services.module.enabled`. `GET /api/admin/app/services/services/search` still requires the services module and accepts `adminApp:forms:read` or `adminApp:services:read`.

Explicitly excluded:

- Every write on forms and settings (`POST`, `PUT`, `PATCH`, `DELETE`), including form create/update/delete/catalog/draft/publish/assign-owner
- Catalog service list, get, create, update, delete, and assign-owner (`role-admin-app-services-*`)
- Runtime Work routes and updates to `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` (`work:settings` on `role-work-admin`)
- All `/api/admin/app/processes/*` routes

## Settings the bulk read returns

`GET /api/core/settings` returns standard settings only (`is_public` false and not confidential), filtered to sections the caller may read.

`adminApp:settings:forms:read:all` covers standard rows in `AdminApp.Forms`. `AdminApp.Forms` `allowed.languages` is public, so it is absent from this response. This skill can still name that section; it cannot update it.

`settings:read:common` also returns standard rows under `Application`, `Work`, `Reports`, and `Communications`. That includes `Work.Retention` and `Work.Fs.Quotas`. `Work.Visibility` is public, so it is absent. Those Work rows are not a `work:*` grant, and this skill does not update them.

## Form reads

`GET /api/admin/app/forms/fetch-all` and `GET /api/admin/app/forms/:id` return `migration_policy` (`frozen` or `forward_active`), `requires_region`, `allows_catalog_binding`, `allows_tabs`, `products_count`, and `capabilities`. Rows have no `catalog_status`. Detail also returns `core_rules` and `preview_blocks`.

`core_rules` maps each core field key to `required_locked`, `enabled_locked`, `locked_max_length`, `allow_default_value`, `forbid_static_options`, `widget`, `companion_keys`, and, when the kind sets them, `locked_dictionary_id`, `locked_binding_mode`, `locked_multiple`. `preview_blocks` (`key`, `placement` of `after_section:<sectionKey>` or `footer`, `label`, `fields[]`) are read-only operational sections. `service_request` registers none, so the key is omitted. `organization` registers `hierarchy`. `user` registers `status` and `security`. `bot` registers `operations` and `audit`. Preview blocks are not stored fields.

Kinds the server can seed:

| `work_item_kind` | `migration_policy` | `requires_region` | `allows_catalog_binding` | `allows_tabs` |
| --- | --- | --- | --- | --- |
| `service_request` | `frozen` | false | true | true |
| `organization` | `forward_active` | true | false | false |
| `user` | `forward_active` | false | false | false |
| `bot` | `forward_active` | false | false | false |
| `product` | `forward_active` | false | false | true |

`service_request` core fields, in order: `title`, `requested_for` (`user_picker`), `urgency` and `impact` (`radio_scale`), `description`, `quantity`, `watch_list`, `attachments`. No core `section`. `organization`, in order: section `section_basic_info` (enabled locked), `org_name` (required and enabled locked), `org_status` (required and enabled locked), section `section_addresses` (enabled locked), `region_id` (locked linked single-item regions dictionary `00000000-0000-0000-0000-000000000074`, required and enabled locked), `address`, section `section_contact_info` (may be hidden), `contact_email`, `contact_phone`, `website`, section `section_notes` (may be hidden), `notes`. `user` is a singleton (`region_id` null), in order: section `section_basic_info` (enabled locked), `username`, `first_name`, `middle_name`, `last_name`, `gender`, `organization_id` (locked to `00000000-0000-0000-0000-000000000078`, `linked`, single), `manager_user_id` (`person_picker`, static options forbidden), `position_id` (locked to `00000000-0000-0000-0000-000000000071`, `linked`, single), section `section_contact_info` (enabled locked), `mobile_phone`, `email`. `username`, `first_name`, `last_name`, and `email` are required and enabled locked. `bot` is a singleton (`region_id` null), in order: section `section_identity` (enabled locked), `username`, `display_name`, `accountable_user_id` (`person_picker`, static options forbidden, required and enabled locked), `description`. `username` and `display_name` are required and enabled locked. `incident`, `problem`, and `change` are list-filter names and are not registered.

A stored `definition` may include `form.tabs` and `field.tabKey` on `service_request` (`allows_tabs` true). Omitted or empty `form.tabs` is a single-page form. A non-empty list has 2 to 12 tabs. `tabKey` is absent on a single-page form and, when tabs are present, names a tab `key` on every field. `type: "section"` is a layout field and stores no answer. Tabs and sections are layout only: `answers` on a runtime record stay a flat `{fieldKey: value}` map. `width` on a core or custom data field is `20`, `25`, `33`, `50`, `67`, `75`, `80`, or `100` (omitted means `100`). `section`, `attachments`, and `watchlist` do not use `width`. Abstract widgets include `user_picker`, `person_picker`, and `radio_scale`.

`kindFilter` on `GET /api/admin/app/forms/fetch-all` accepts `service_request`, `incident`, `problem`, `change`, `organization`, `user`, `bot`, and `product`. `admin-forms-list.sh` accepts `--kind` for all eight of those values, including `product`.

`GET /api/admin/app/forms/regions` lists items of the system `regions` tree dictionary. Each row is `region_id` (the dictionary item UUID, column `item_id`), `region_name` (English label, otherwise Russian label, otherwise the item code), and `bound_form_id` (the organization form bound to that item, or null). The response has no field named `id` or `item_id`.

A custom `type: "reference"` field names `dictionaryId` (active dictionary from `role-basic` `scripts/reference-dictionaries-options.sh`), `bindingMode` (`linked` or `snapshot`; omitted means `linked`), and `multiple`. Item UUIDs come from `scripts/reference-dictionary-items.sh <dictionary_id>`. A snapshot item may include optional `path` (ancestor localized labels). Do not expect `defaultValue` on a custom reference field. Definitions have no `visibilityRules`.

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/` when the skill is packed; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

`BASE_URL` and `API_KEY` do not have to be exported in the calling shell. `role-request.sh` loads `${AGENT_HOME:-$HOME/.agent-skills}/role.env` when they are unset. Real environment variables win over that file. Never print `API_KEY` or a JWT.

## Script map

- `scripts/admin-forms-list.sh [--page N] [--items-per-page N] [--search "<text>"] [--status draft|active] [--kind service_request|incident|problem|change|organization|user|bot|product] [--service-id <uuid>] [--catalog-binding bound|unbound] [--sort-by form_id|name|work_item_kind|status|service_name|owner|created_at|updated_at] [--sort-desc]`
- `scripts/admin-forms-get.sh <form_uuid>`
- `scripts/admin-forms-usage-list.sh <form_uuid> [--limit N] [--offset N]`
- `scripts/admin-forms-regions.sh`
- `scripts/admin-services-forms-search.sh [<query>] [--limit N] [--unbound]`
- `scripts/admin-services-search.sh <query> [--limit N] [--language english|russian]`
- `scripts/admin-forms-settings-get.sh`

The same repeat rule applies to `--status`, `--kind`, and `--catalog-binding` on the forms list.

## Runtime audit

This skill does not read Work rows. Runtime Work audit is `role.work.auditor`, composed from `role-basic`, `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
