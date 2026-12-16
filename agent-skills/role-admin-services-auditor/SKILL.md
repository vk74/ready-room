---
name: role-admin-services-auditor
description: >
  Read-only design-time oversight of catalog services, work-item forms
  (service_request, organization, user, and bot), and AdminApp.Services,
  AdminApp.Forms, and AdminApp.Practices settings for bots mapped to
  role.adminServices.auditor.
last_release: "0.29.14"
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

# role-admin-services-auditor

<!--
version: 0.29.14
Short description: Design-time read-only oversight for role.adminServices.auditor.
File: SKILL.md
Last release: 0.29.14

Changes in v0.29.14:
- Form list and detail include allows_tabs. Detail includes preview_blocks and core_rules reference locks. Stored definitions may include form.tabs, field tabKey, and type section. Width on data fields is 20, 25, 33, 50, 67, 75, 80, or 100. person_picker is a core widget. The kinds table includes allows_tabs.
- List and detail rows still have no catalog_status.
- Name this skill the agent counterpart of role.adminServices.auditor.

Changes in v0.29.7:
- The forms list no longer filters by a catalog publication state. Derived status and catalog binding remain.

Changes in v0.28.18:
- Maps to role.adminServices.auditor (Role Admin Services Auditors) and its four design-time read grants.
- Documents the bot form kind, the user and bot kind filters, and regions from the system regions tree dictionary.
- Runtime Work audit is role.work.auditor, composed from role-basic and the role-work-* skills.

Changes in v0.28.13:
- Document work item kinds including user, form policy fields, and reference field definitions.
- Point auth, discussion, and files at role-basic.

Changes in v0.28.3:
- Initial skill for system group role.service.auditor.
- Design-time reads of catalog services, work-item forms, and service settings (`/api/admin/app/services/*`, `/api/admin/app/forms/*`, `GET /api/core/settings`).
- Runtime oversight composes the read scripts of the work skills, `role-basic` (`chat-channel-get.sh` on channel `requester`), and `role-basic` (`fs-files-list.sh`). `service:requests:read:all` is full read-only visibility across all rows.
-->

Read-only design-time oversight for bots assigned to `role.adminServices.auditor` (*Role Admin Services Auditors*).

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role mapping

This skill is the agent counterpart of system group `role.adminServices.auditor`.

Permissions the group holds:

- `adminServices:module:access`
- `adminServices:settings:access`
- `adminServices:settings:read:all`
- `adminServices:items:read:all`

`settings:read:common` comes from `role.users.registered`. It is not a grant on `role.adminServices.auditor`.

`adminServices:items:read:all` satisfies the admin route gate `adminServices:items:read`.

The group has no `work:*` permission. Runtime Work audit is a separate role, `role.work.auditor` (*Role Work Auditors*), composed from `role-basic`, `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`.

## Role composition

- `role-basic` obtains and refreshes the JWT. This skill calls `/api/*` only through `role-request.sh`.
- This skill wraps the design-time reads: `/api/admin/app/services/*`, `/api/admin/app/forms/*`, and `GET /api/core/settings`.

## Scope

Design-time reads wrapped by this skill:

- `adminServices.items.list` -> `GET /api/admin/app/services/fetchallservices`
- `adminServices.items.get` -> `GET /api/admin/app/services/fetchsingleservice`
- `adminServices.items.search` -> `GET /api/admin/app/services/services/search`
- `adminServices.forms.search` -> `GET /api/admin/app/services/forms/search`
- `adminServices.catalogSectionOptions.list` -> `GET /api/admin/app/services/catalog-section-options`
- `adminServices.forms.list` -> `GET /api/admin/app/forms/fetch-all`
- `adminServices.forms.get` -> `GET /api/admin/app/forms/:id`
- `adminServices.forms.regions` -> `GET /api/admin/app/forms/regions`
- `adminServices.settings.read` -> `GET /api/core/settings`

Explicitly excluded:

- Every write on services, forms, and settings (`POST`, `PUT`, `PATCH`, `DELETE`), including service create/update/delete/assign-owner and form create/update/delete/catalog/draft/publish
- Runtime Work routes and updates to `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` (`work:settings` on `role-work-admin`)
- All `/api/admin/app/processes/*` routes

## Settings the bulk read returns

`GET /api/core/settings` returns standard settings only (`is_public` false and not confidential), filtered to sections the caller may read.

`adminServices:settings:read:all` covers the standard rows in `AdminApp.Practices` and `AdminApp.Services.Fs.Quotas`. `AdminApp.Services` card-visibility flags and `allowed.languages`, and `AdminApp.Forms` `allowed.languages`, are public, so they are absent from this response. This skill can still name those sections; it cannot update them.

`settings:read:common` also returns standard rows under `Application`, `Work`, `Reports`, and `Communications`. That includes `Work.Retention` and `Work.Fs.Quotas`. `Work.Visibility` is public, so it is absent. Those Work rows are not a `work:*` grant, and this skill does not update them. Updating `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` belongs to `role-work-admin`.

`AdminApp.Practices` is also readable with `settings:read:common`. Updating it requires `adminServices:settings:update:all`, which this role does not hold.

## Form reads

`GET /api/admin/app/forms/fetch-all` and `GET /api/admin/app/forms/:id` return `migration_policy` (`frozen` or `forward_active`), `requires_region`, `allows_catalog_binding`, and `allows_tabs`. Rows have no `catalog_status`. Detail also returns `core_rules` and `preview_blocks`.

`core_rules` maps each core field key to `required_locked`, `enabled_locked`, `locked_max_length`, `allow_default_value`, `forbid_static_options`, `widget`, `companion_keys`, and, when the kind sets them, `locked_dictionary_id`, `locked_binding_mode`, `locked_multiple`. `preview_blocks` (`key`, `placement` of `after_section:<sectionKey>` or `footer`, `label`, `fields[]`) are read-only operational sections. `service_request` registers none, so the key is omitted. `organization` registers `hierarchy`. `user` registers `status` and `security`. `bot` registers `operations` and `audit`. Preview blocks are not stored fields.

Kinds the server can seed:

| `work_item_kind` | `migration_policy` | `requires_region` | `allows_catalog_binding` | `allows_tabs` |
| --- | --- | --- | --- | --- |
| `service_request` | `frozen` | false | true | true |
| `organization` | `forward_active` | true | false | false |
| `user` | `forward_active` | false | false | false |
| `bot` | `forward_active` | false | false | false |

`service_request` core fields, in order: `title`, `requested_for` (`user_picker`), `urgency` and `impact` (`radio_scale`), `description`, `quantity`, `watch_list`, `attachments`. No core `section`. `organization`, in order: section `section_basic_info` (enabled locked), `org_name` (required and enabled locked), `org_status` (required and enabled locked), section `section_addresses` (enabled locked), `region_id` (locked linked single-item regions dictionary `00000000-0000-0000-0000-000000000074`, required and enabled locked), `address`, section `section_contact_info` (may be hidden), `contact_email`, `contact_phone`, `website`, section `section_notes` (may be hidden), `notes`. `user` is a singleton (`region_id` null), in order: section `section_basic_info` (enabled locked), `username`, `first_name`, `middle_name`, `last_name`, `gender`, `organization_id` (locked to `00000000-0000-0000-0000-000000000078`, `linked`, single), `manager_user_id` (`person_picker`, static options forbidden), `position_id` (locked to `00000000-0000-0000-0000-000000000071`, `linked`, single), section `section_contact_info` (enabled locked), `mobile_phone`, `email`. `username`, `first_name`, `last_name`, and `email` are required and enabled locked. `bot` is a singleton (`region_id` null), in order: section `section_identity` (enabled locked), `username`, `display_name`, `accountable_user_id` (`person_picker`, static options forbidden, required and enabled locked), `description`. `username` and `display_name` are required and enabled locked. `incident`, `problem`, and `change` are list-filter names and are not registered.

A stored `definition` may include `form.tabs` and `field.tabKey` on `service_request` (`allows_tabs` true). Omitted or empty `form.tabs` is a single-page form. A non-empty list has 2 to 12 tabs. `tabKey` is absent on a single-page form and, when tabs are present, names a tab `key` on every field. `type: "section"` is a layout field and stores no answer. Tabs and sections are layout only: `answers` on a runtime record stay a flat `{fieldKey: value}` map. `width` on a core or custom data field is `20`, `25`, `33`, `50`, `67`, `75`, `80`, or `100` (omitted means `100`). `section`, `attachments`, and `watchlist` do not use `width`. Abstract widgets include `user_picker`, `person_picker`, and `radio_scale`.

`kindFilter` on `GET /api/admin/app/forms/fetch-all` accepts `service_request`, `incident`, `problem`, `change`, `organization`, `user`, and `bot`. `admin-forms-list.sh` sends `--kind` as that filter. `user` and `bot` are applied.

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

- `scripts/admin-services-list.sh [--page N] [--items-per-page N] [--search "<text>"] [--sort-by service_id|name|status|owner|technical_owner|created_at|modified_at] [--sort-desc] [--status draft|active|planned_maintenance|emergency_maintenance|archived] [--language english|russian]`
- `scripts/admin-services-get.sh <service_uuid>`
- `scripts/admin-services-search.sh <query> [--limit N] [--language english|russian]`
- `scripts/admin-services-forms-search.sh [<query>] [--limit N] [--unbound]`
- `scripts/admin-services-catalog-section-options.sh`
- `scripts/admin-forms-list.sh [--page N] [--items-per-page N] [--search "<text>"] [--status draft|active] [--kind service_request|incident|problem|change|organization|user|bot] [--service-id <uuid>] [--catalog-binding bound|unbound] [--sort-by form_id|name|work_item_kind|status|service_name|owner|created_at|updated_at] [--sort-desc]`
- `scripts/admin-forms-get.sh <form_uuid>`
- `scripts/admin-forms-regions.sh`
- `scripts/admin-services-settings-get.sh`

`--status` on `admin-services-list.sh` may be repeated. Each value is sent as its own `status` query parameter. The same repeat rule applies to `--status`, `--kind`, and `--catalog-binding` on the forms list.

## Runtime audit

This skill does not read Work rows. Runtime Work audit is `role.work.auditor`, composed from `role-basic`, `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
