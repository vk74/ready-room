---
name: role-admin-services-admin
description: >
  Design-time administration of catalog services, work-item forms
  (service_request, user, and bot), owner assignment, catalog binding, and
  AdminApp.Services, AdminApp.Forms, and AdminApp.Practices settings for bots
  mapped to role.adminServices.admin.
last_release: "0.29.14"
compatibility: Requires curl, jq, and network access to the evi instance. Auth helper resolution is REQUEST_SCRIPT, then scripts/_lib/role-request.sh, then ../../role-basic/scripts/role-request.sh (set REQUEST_SCRIPT to override).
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

# role-admin-services-admin

<!--
version: 0.29.14
Short description: Design-time admin skill for catalog services, work-item forms, and AdminApp service settings.
File: SKILL.md
Last release: 0.29.14

Changes in v0.29.14:
- List and detail include allows_tabs. Only service_request accepts form.tabs (2 to 12) and field tabKey. Tabs and section fields are layout-only; answers stay a flat map.
- Document section fields, width 20/25/33/50/67/75/80/100 on core and custom data fields, preview_blocks, core reference locks, person_picker, snapshot path, and the live skeletons for service_request, organization, user, and bot.
- Name this skill the agent counterpart of role.adminServices.admin.

Changes in v0.29.9:
- A second user or bot form returns ADM_FRM-ERR-009 with meta.reason singleton_form_already_exists and meta.kind.
- Form delete is refused while bound to a catalog service (ADM_FRM-ERR-002) or referenced by runtime records (ADM_FRM-ERR-008). An unbound, unreferenced delete removes dictionary links, catalog translations, and versions. Discarding the only draft of an unpublished form returns ADM_FRM-ERR-010. A blank or overlong name is ADM_FRM-ERR-011; a concurrent lock or deadlock is ADM_FRM-ERR-012.

Changes in v0.29.7:
- Catalog binding no longer sends or filters a publication state. Visibility is a bound service, an active form version, and the service status.

Changes in v0.28.18:
- Maps to role.adminServices.admin (Role Admin Services Administrators). Grants are adminServices only.
- Documents workItemKind bot (singleton, forward_active, no region) beside user and service_request.
- kindFilter keeps user and bot. Regions come from the system regions tree dictionary (region_id is the item UUID).
- AdminApp.Services, AdminApp.Forms, AdminApp.Practices, and AdminApp.Services.Fs.Quotas stay on adminServices:settings. Work.Visibility, Work.Retention, and Work.Fs.Quotas belong to role-work-admin.

Changes in v0.28.13:
- Document work item kinds including user, form policy fields, and reference field definitions.
- Point auth and directory search at role-basic.

Changes in v0.28.3:
- Initial skill for role.adminServices.admin: service CRUD, form lifecycle,
  catalog binding, owner assignment, and settings.
- Directory user and group search is role-basic (`role-basic/scripts/core-search-users.sh`, `role-basic/scripts/core-search-groups.sh`).
-->

Design-time services admin skill for bots assigned to `role.adminServices.admin`
(*Role Admin Services Administrators*).

Run the scripts in `scripts/`. Do not retype them.

## Role mapping

This skill is the agent counterpart of system group `role.adminServices.admin`.

Permissions held by that group:

- `adminServices:module:access`
- `adminServices:settings:access`
- `adminServices:settings:read:all`
- `adminServices:settings:update:all`
- `adminServices:items:read:all`
- `adminServices:items:create:all`
- `adminServices:items:update:all`
- `adminServices:items:delete:all`

`settings:read:common` comes from `role.users.registered`. It can read
`AdminApp.Practices`, the `Work` settings prefix, and the system settings sections.
Updating `AdminApp.Practices` still requires `adminServices:settings:update:all`.

These eight keys are the whole grant. The role has no `work:*` permission.
Runtime queues, bulk deletes, and updates to `Work.Visibility`, `Work.Retention`,
and `Work.Fs.Quotas` belong to `role.work.*` (`role-work-*` and `role-work-admin`).
Processes (`/api/admin/app/processes/*`) stay out of scope. There is no process RBAC yet.

## Role composition

- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Directory search is not in this skill. Pick a user or a group with `role-basic/scripts/core-search-users.sh` and `role-basic/scripts/core-search-groups.sh` before create, update, or assign-owner. Queries must be at least 2 characters. `--include-bots` sends `include_bots=true`. `--exclude-system` sends `exclude_system=true`. Omitted flags are not sent. Owner and dispatcher accept an active standard or bot username. Support tiers accept an active non-system group name.

## Scope

Included methods:

- `adminServices.items.list` -> `GET /api/admin/app/services/fetchallservices`
- `adminServices.items.get` -> `GET /api/admin/app/services/fetchsingleservice`
- `adminServices.items.search` -> `GET /api/admin/app/services/services/search`
- `adminServices.forms.search` -> `GET /api/admin/app/services/forms/search`
- `adminServices.catalogSectionOptions.list` -> `GET /api/admin/app/services/catalog-section-options`
- `adminServices.items.create` -> `POST /api/admin/app/services/create`
- `adminServices.items.update` -> `POST /api/admin/app/services/update`
- `adminServices.items.delete` -> `POST /api/admin/app/services/deleteservices`
- `adminServices.items.assignOwner` -> `POST /api/admin/app/services/assign-owner`
- `adminServices.forms.list` -> `GET /api/admin/app/forms/fetch-all`
- `adminServices.forms.get` -> `GET /api/admin/app/forms/<form_uuid>`
- `adminServices.forms.regions` -> `GET /api/admin/app/forms/regions`
- `adminServices.forms.create` -> `POST /api/admin/app/forms/create`
- `adminServices.forms.update` -> `PUT /api/admin/app/forms/<form_uuid>`
- `adminServices.forms.catalog` -> `PUT /api/admin/app/forms/<form_uuid>/catalog`
- `adminServices.forms.delete` -> `DELETE /api/admin/app/forms/<form_uuid>`
- `adminServices.forms.draft` -> `POST /api/admin/app/forms/<form_uuid>/draft`
- `adminServices.forms.version.save` -> `PUT /api/admin/app/forms/versions/<version_uuid>`
- `adminServices.forms.version.publish` -> `POST /api/admin/app/forms/versions/<version_uuid>/publish`
- `adminServices.forms.version.discard` -> `DELETE /api/admin/app/forms/versions/<version_uuid>`
- `adminServices.settings.read` -> `GET /api/core/settings`
- `adminServices.settings.update` -> `POST /api/admin/settings/update`

Explicitly excluded:

- Processes (`/api/admin/app/processes/*`) — library, editor, versions, instances, events, procedures
- Runtime Work routes and `work:*` permissions (`role-work-*`, `role-work-admin`)
- `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` (permission base `work:settings`, updated by `role-work-admin`)
- Settings for other modules (`AdminApp.Products`, `AdminApp.Catalog`, `KnowledgeBase`, …)

`AdminApp.Services.Fs.Quotas` uses the same `adminServices:settings` permission as
`AdminApp.Services`. The settings update script can address it. This skill has no
separate quota workflow.

## Field names

Service create and update bodies are **snake_case**. Do not copy a GET response
back into those bodies.

- Request `translations` is an object keyed by `english` and `russian`.
- Response `translations` on a single service is an array of rows with `language_code`.
- Delete and assign-owner use camelCase: `serviceIds`, `newOwnerUsername`.
- Form bodies are camelCase (`workItemKind`, `regionId`, `serviceId`, `languageCode`, `changeNote`).
- Form and service response rows are snake_case.
- List pagination keys are camelCase (`totalItems`, `totalPages`, `currentPage`, `itemsPerPage`).

## Service write rules

Create requires `owner`, `dispatcher`, `support_tier1`, and `translations`.

- `owner` and `dispatcher` are active standard or bot usernames. `technical_owner` is the same, and is optional.
- `support_tier1` is an active non-system group name. `support_tier2` and `support_tier3` are the same, and are optional.
- `translations` needs at least one allowed language with a non-empty `name`.
- `status` is `draft`, `active`, `planned_maintenance`, `emergency_maintenance`, or `archived`. Omitted status is `draft`.
- `active`, `planned_maintenance`, and `emergency_maintenance` require at least one id in `catalog_section_ids`.
- `translation_key` is optional. Empty or omitted generates a key. A client `service_id` is ignored; the server assigns `svc-{5hex}`.

Update requires `"id": "<service-uuid>"`.

- Omit `catalog_section_ids` to keep section placements. A present array, including `[]`, replaces them.
- Omit `translations` and the role/identity fields (`owner`, `technical_owner`, `dispatcher`, `support_tier1`, `support_tier2`, `support_tier3`, `translation_key`, `icon_name`, `comments`) to keep junction roles.
- When any of those fields is included, the backend deletes the service's junction roles and writes them again from the payload. `dispatcher` and `support_tier1` are required in that payload. `translations` upserts each language that has a non-empty `name`; it does not delete the other language.
- There is no separate "add a section" script. Read the service, then send the full `catalog_section_ids` array when placements must change.

`admin-services-update.sh` prints a warning when the payload contains those replacing fields.

## Form write rules

Create body: `{"workItemKind": "service_request", "name": "..."}`.

Registered kinds the server can seed (`IsKindImplemented`):

| `workItemKind` | `migration_policy` | `requires_region` | `allows_catalog_binding` | `allows_tabs` | Notes |
| --- | --- | --- | --- | --- | --- |
| `service_request` | `frozen` | false | true | true | Catalog binding. Do not send `regionId`. No core `section`. |
| `organization` | `forward_active` | true | false | false | Four core sections and eight core data fields. `regionId` is a regions-dictionary item UUID. Omit it to take the first free region. |
| `user` | `forward_active` | false | false | false | Singleton (`region_id` null). `admin-forms-create.sh` drops `regionId`. A second user form returns `ADM_FRM-ERR-009` (`meta.reason` `singleton_form_already_exists`, `meta.kind`). |
| `bot` | `forward_active` | false | false | false | Singleton (`region_id` null). `admin-forms-create.sh` drops `regionId`. A second bot form returns `ADM_FRM-ERR-009` (`meta.reason` `singleton_form_already_exists`, `meta.kind`). |

`incident`, `problem`, and `change` are accepted by the list filter. They are not registered kinds, so create returns `ADM_FRM-ERR-004` with `meta.reason` `work_item_kind_not_implemented`.

`GET /api/admin/app/forms/fetch-all` and `GET /api/admin/app/forms/:id` include `migration_policy` (`frozen` or `forward_active`), `requires_region`, `allows_catalog_binding`, and `allows_tabs` (true only for `service_request`). Rows have no `catalog_status`. Detail also includes `core_rules` and `preview_blocks`. `core_rules` maps each core field key to `required_locked`, `enabled_locked`, `locked_max_length`, `allow_default_value`, `forbid_static_options`, `widget`, `companion_keys`, and, when the kind sets them, `locked_dictionary_id`, `locked_binding_mode`, `locked_multiple`. Breaking a lock is `ADM_FRM-ERR-004` with `dictionary_id_locked`, `binding_mode_locked`, or `multiple_locked` (`meta.field` is the field key). `preview_blocks` (`key`, `placement` of `after_section:<sectionKey>` or `footer`, `label`, `fields[]`) are read-only operational sections registered by the kind. `service_request` registers none, so the key is omitted. `organization` registers `hierarchy`. `user` registers `status` and `security`. `bot` registers `operations` and `audit`. Preview blocks are not stored fields and store no answer.

`kindFilter` on `GET /api/admin/app/forms/fetch-all` accepts `service_request`, `incident`, `problem`, `change`, `organization`, `user`, and `bot`. `admin-forms-list.sh` sends `--kind` as that filter. `user` and `bot` are applied.

`GET /api/admin/app/forms/regions` lists items of the system `regions` tree dictionary. Each row is `region_id` (the dictionary item UUID, column `item_id`), `region_name` (English label, otherwise Russian label, otherwise the item code), and `bound_form_id` (the organization form bound to that item, or null). The response has no field named `id` or `item_id`.

Core skeletons, in registration order. Widths, max lengths, and option ids are in the API contract.

- `service_request`: `title` (required and enabled locked), `requested_for` (`user_picker`, `companionKeys` `urgency` and `impact`), `urgency` (`radio_scale`), `impact` (`radio_scale`), `description`, `quantity`, `watch_list`, `attachments`. No core `section`.
- `organization`, in order: section `section_basic_info` (enabled locked), `org_name` (required and enabled locked), `org_status` (required and enabled locked), section `section_addresses` (enabled locked), `region_id` (required and enabled locked; locked to regions dictionary `00000000-0000-0000-0000-000000000074`, `linked`, single), `address`, section `section_contact_info` (may be hidden), `contact_email`, `contact_phone`, `website`, section `section_notes` (may be hidden), `notes`.
- `user`, in order: section `section_basic_info` (enabled locked), `username` (required and enabled locked), `first_name` (required and enabled locked), `middle_name`, `last_name` (required and enabled locked), `gender`, `organization_id` (locked to organizations dictionary `00000000-0000-0000-0000-000000000078`, `linked`, single), `manager_user_id` (`person_picker`, static options forbidden), `position_id` (locked to positions dictionary `00000000-0000-0000-0000-000000000071`, `linked`, single), section `section_contact_info` (enabled locked), `mobile_phone`, `email` (required and enabled locked).
- `bot`: section `section_identity` (enabled locked), then `username` and `display_name` (required and enabled locked), `accountable_user_id` (`person_picker`, static options forbidden, required and enabled locked), `description`.

`type: "section"` is layout only. It stores no answer. Answer validation skips it, and form-version migration (`DiffFormMigration`) ignores it. It rejects `required` (`required_not_applicable`), `onTop` (`on_top_not_applicable`), `defaultValue` (`default_value_not_applicable`), and `width` (`width_not_applicable`). A core section cannot be removed. A custom section is allowed and follows the same rules.

`width` on a core or custom data field is `20`, `25`, `33`, `50`, `67`, `75`, `80`, or `100`. Omitted means `100`. The same set applies to core data fields. `width` on `section`, `attachments`, or `watchlist` is `width_not_applicable`. Any other number is `width_invalid`.

Abstract widgets are `user_picker`, `person_picker`, and `radio_scale`. `companionKeys` on the definition (response `companion_keys` on `core_rules`) lists sibling keys rendered with a `user_picker`.

Tabs are layout only. Stored answers stay a flat `{fieldKey: value}` map. Omit `definition.form.tabs`, or send `[]`, for a single-page form. A non-empty array requires `allows_tabs` true, at least 2 tabs, and at most 12 (`MaxTabsPerDefinition`). A tab with no fields is allowed. Each tab is `{"key","label"}`. `key` matches `^[a-z][a-z0-9_]{0,63}$`. `label` needs at least one non-blank translation and only languages in `AdminApp.Forms` `allowed.languages`. When `form.tabs` is non-empty, every field must set `tabKey` to a tab `key`. `tabKey` on a single-page form is rejected. `admin-forms-version-save.sh` posts the payload file unchanged, so `form.tabs`, `tabKey`, and `type: "section"` have to be valid in that file.

`ADM_FRM-ERR-004` tab reasons (`meta.reason`, `meta.field`): `tabs_not_allowed`, `tabs_min_count`, and `too_many_tabs` use an empty `field`; `tab_key_invalid`, `tab_key_duplicate`, `tab_label_empty`, and `tab_language_not_allowed` use the tab key; `tab_key_required`, `tab_key_unknown`, and `tab_key_not_applicable` use the field key.

A custom `type: "reference"` field:

- `dictionaryId`: UUID of an active dictionary from `role-basic` `scripts/reference-dictionaries-options.sh` (`GET /api/reference/dictionaries/options`). Item UUIDs: `scripts/reference-dictionary-items.sh <dictionary_id>`.
- `bindingMode`: `linked` or `snapshot`. Omitted means `linked` for every kind. Set `snapshot` explicitly when a frozen form such as `service_request` must keep the label. The server does not infer `snapshot` from `migration_policy`.
- `multiple`: `true` or `false`. Omitted means false.
- Do not send `defaultValue` on a custom reference field. The server rejects it with `default_value_not_applicable`. Design-time `defaultValue` is a string option id and only on a core field whose `core_rules` set `allow_default_value`.
- Form definitions have no `visibilityRules`. Do not add one, and do not use a `type: "reference"` field as a condition source.
- A snapshot item may include optional `path`: ancestor localized labels from the root down to the parent, excluding the item's own label. Flat items and tree roots omit `path`.

Identity update omits a field to leave it unchanged. `name` and `regionId` use that rule. `regionId` on a form whose kind does not require a region (`service_request`, `user`, `bot`) is rejected (`region_requires_organization_kind`).

Catalog update is an authoritative write:

- omitted or `null` `serviceId` unbinds the form
- `translations` replaces every catalog translation
- `order` is the 1-based position when bound, and is ignored when unbound
- catalog visibility is a bound service, an active form version (`status = active`), and the service's status
- only a `service_request` form can be bound

`admin-forms-catalog-update.sh` prints that warning on every call.

A form delete is refused while the form is bound to a catalog service (`ADM_FRM-ERR-002`) or while existing runtime records reference one of its versions (`ADM_FRM-ERR-008`). Unbind first, or wait until those records are gone. Deleting an unbound, unreferenced form removes its dictionary links, catalog translations, and versions automatically.

Publish and discard act on a draft version. A published version is frozen. Discarding the only draft of an unpublished form is refused (`ADM_FRM-ERR-010`).

## Destructive operations

- `admin-services-delete.sh` deletes the listed services. The HTTP call can succeed while `data.errors` reports ids that were missing or still referenced. Read `totalErrors`.
- `admin-forms-delete.sh` deletes one form.
- `admin-forms-version-discard.sh` deletes a draft version.
- `admin-services-update.sh` replaces junction roles or placements when those fields are present.
- `admin-forms-catalog-update.sh` replaces catalog translations and unbinds when `serviceId` is omitted or null.

Settings update changes one key at a time. It is not a full-section replace. The value is checked against the setting's JSON Schema.

## Settings

Sections this role updates, all under `adminServices:settings`:

- `AdminApp.Services`
- `AdminApp.Services.Fs.Quotas` (same permission prefix as `AdminApp.Services`)
- `AdminApp.Forms`
- `AdminApp.Practices`

`Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` use `work:settings`. Updating them requires `work:settings:update:all` on `role.work.admin` (`role-work-admin`). This skill does not update those sections.

`GET /api/core/settings` returns the standard settings the caller may read, nested as `data.settings[sectionPath][settingName]`, plus `data.defaults`. It is not limited to the AdminApp sections above.

`GET /api/core/settings` returns standard settings only (`is_public` false and not confidential), limited to sections this caller may read. `adminServices:settings:read:all` covers standard rows in `AdminApp.Practices` and `AdminApp.Services.Fs.Quotas`. `settings:read:common` also returns standard `Work` rows (`Work.Retention`, `Work.Fs.Quotas`) and the system sections. That Work read is not a `work:*` grant. `Work.Visibility` is public, so it is absent from this response.

`allowed.languages`, the service card-visibility flags, and `Application.RegionalSettings` `languages.scope` are public settings. They are not in this response. This skill does not call `GET /api/public/settings`. The update script can still write those public keys; a later settings-get will not show them.

`allowed.languages` on `AdminApp.Services` and `AdminApp.Forms` must stay a subset of the global allowed languages. When `languages.scope` is `"global"`, the UI ignores the module list.

## JWT contract

Every protected request uses:

```http
Authorization: Bearer <JWT>
```

JWT lifecycle is delegated to the shared auth scripts. Resolution order: `REQUEST_SCRIPT`, then `scripts/_lib/role-request.sh`, then `../../role-basic/scripts/role-request.sh`.

Environment variables (`BASE_URL`, `API_KEY`, TLS options) must be **exported**. Hosts that start a fresh shell for each command should rely on `${AGENT_HOME:-$HOME/.agent-skills}/role.env` written by `role-setup.sh`.

All JSON-body requests send `Content-Type: application/json` (scripts set this automatically).

## Script map

- `scripts/admin-services-list.sh [--page N] [--items-per-page N] [--search "<text>"] [--sort-by service_id|name|status|owner|technical_owner|created_at|modified_at] [--sort-desc] [--status draft|active|planned_maintenance|emergency_maintenance|archived] [--language english|russian]`
- `scripts/admin-services-get.sh <service_uuid>`
- `scripts/admin-services-search.sh <query> [--limit N] [--language english|russian]`
- `scripts/admin-services-forms-search.sh [<query>] [--limit N] [--unbound]`
- `scripts/admin-services-catalog-section-options.sh`
- `scripts/admin-services-create.sh <payload.json>`
- `scripts/admin-services-update.sh <payload.json>`
- `scripts/admin-services-delete.sh <payload.json>`
- `scripts/admin-services-assign-owner.sh <payload.json>`
- `scripts/admin-forms-list.sh [--page N] [--items-per-page N] [--search "<text>"] [--status draft|active] [--kind service_request|incident|problem|change|organization|user|bot] [--service-id <uuid>] [--catalog-binding bound|unbound] [--sort-by form_id|name|work_item_kind|status|service_name|owner|created_at|updated_at] [--sort-desc]`
- `scripts/admin-forms-get.sh <form_uuid>`
- `scripts/admin-forms-regions.sh`
- `scripts/admin-forms-create.sh <payload.json>`
- `scripts/admin-forms-update.sh <form_uuid> <payload.json>`
- `scripts/admin-forms-catalog-update.sh <form_uuid> <payload.json>`
- `scripts/admin-forms-delete.sh <form_uuid>`
- `scripts/admin-forms-draft-ensure.sh <form_uuid>`
- `scripts/admin-forms-version-save.sh <version_uuid> <payload.json>`
- `scripts/admin-forms-version-publish.sh <version_uuid>`
- `scripts/admin-forms-version-discard.sh <version_uuid>`
- `scripts/admin-services-settings-get.sh`
- `scripts/admin-services-settings-update.sh <payload.json>`

`--status` on `admin-services-list.sh` may be repeated. Each value is sent as its own `status` query parameter.

## Usage examples

```bash
bash scripts/admin-services-list.sh --search "network" --status active --status planned_maintenance
bash scripts/admin-services-get.sh "service-uuid"
bash scripts/admin-services-search.sh "network" --limit 20 --language english
bash scripts/admin-services-forms-search.sh --unbound --limit 20
bash scripts/admin-services-catalog-section-options.sh
bash role-basic/scripts/core-search-users.sh "ann" --limit 10 --include-bots --exclude-system
bash role-basic/scripts/core-search-groups.sh "support" --exclude-system

bash scripts/admin-services-create.sh ./payloads/create-service.json
bash scripts/admin-services-update.sh ./payloads/update-service.json
bash scripts/admin-services-delete.sh ./payloads/delete-services.json
bash scripts/admin-services-assign-owner.sh ./payloads/assign-owner.json

bash scripts/admin-forms-list.sh --kind service_request --catalog-binding unbound
bash scripts/admin-forms-create.sh ./payloads/create-form.json
bash scripts/admin-forms-draft-ensure.sh "form-uuid"
bash scripts/admin-forms-version-save.sh "version-uuid" ./payloads/save-draft.json
bash scripts/admin-forms-version-publish.sh "version-uuid"
bash scripts/admin-forms-catalog-update.sh "form-uuid" ./payloads/catalog.json

bash scripts/admin-services-settings-get.sh \
  | jq '.data.settings["AdminApp.Practices"]["time_tracking.require_actual_on_close"]'
bash scripts/admin-services-settings-update.sh ./payloads/update-setting.json
```

Create-service payload (`create-service.json`):

```json
{
  "owner": "bot_username",
  "dispatcher": "bot_username",
  "support_tier1": "support_group",
  "status": "draft",
  "catalog_section_ids": ["section-uuid"],
  "translations": {
    "english": {
      "name": "Network access",
      "description_short": "Request network access",
      "description_long": "Full description",
      "purpose": "Grant access"
    }
  }
}
```

Update-service payload (`update-service.json`):

```json
{
  "id": "service-uuid",
  "status": "active",
  "catalog_section_ids": ["section-uuid"]
}
```

That payload changes status and replaces placements. It omits role fields, so junction roles stay as they are. `active` still requires at least one section.

Delete payload:

```json
{
  "serviceIds": ["service-uuid"]
}
```

Assign-owner payload:

```json
{
  "serviceIds": ["service-uuid"],
  "newOwnerUsername": "bot_username"
}
```

Catalog payload:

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

Settings payload (`update-setting.json`):

```json
{
  "sectionPath": "AdminApp.Services",
  "settingName": "allowed.languages",
  "value": ["english", "russian"]
}
```

`sectionPath` may also be `AdminApp.Services.Fs.Quotas`, `AdminApp.Forms`, or `AdminApp.Practices`. `allowed.languages` is a public setting: the update is stored, and `admin-services-settings-get.sh` does not return it. Do not send `Work.Visibility`, `Work.Retention`, or `Work.Fs.Quotas` here. Those sections belong to `role-work-admin`.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
