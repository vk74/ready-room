---
name: role-admin-app-forms-admin
description: >
  Design-time administration of work-item forms (service_request, user, and bot),
  catalog binding, and AdminApp.Forms settings for bots mapped to
  role.adminApp.formsAdmin.
last_release: "0.29.16"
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

# role-admin-app-forms-admin

<!--
version: 0.29.16
Short description: Design-time admin skill for work-item forms and AdminApp.Forms settings.
File: SKILL.md
Last release: 0.29.16

Changes in v0.29.16:
- Initial skill for role.adminApp.formsAdmin. Form lifecycle scripts and AdminApp.Forms settings moved from the former services admin skill.
- Form routes require adminApp:forms:{read,create,update,delete} and do not use the services module gate.
- Catalog binding looks up a service with GET /api/admin/app/services/services/search, which accepts adminApp:forms:read.
-->

Design-time forms admin skill for bots assigned to `role.adminApp.formsAdmin`.

Run the scripts in `scripts/`. Do not retype them.

## Role mapping

This skill is the agent counterpart of system group `role.adminApp.formsAdmin`.

Permissions held by that group:

- `adminApp:module:access`
- `adminApp:forms:read:all`
- `adminApp:forms:create:all`
- `adminApp:forms:update:all`
- `adminApp:forms:delete:all`
- `adminApp:settings:forms:access`
- `adminApp:settings:forms:read:all`
- `adminApp:settings:forms:update:all`

`settings:read:common` comes from `role.users.registered`.

These keys are the whole grant. The role has no `adminApp:services:*` permission and no `work:*` permission. Catalog service administration belongs to `role-admin-app-services-admin`. Runtime queues belong to `role.work.*`. Processes (`/api/admin/app/processes/*`) stay out of scope.

This skill ships the same form GET scripts as `role-admin-app-forms-auditor`, matching the former services admin and auditor split.

## Role composition

- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Catalog binding needs a service UUID. Look it up with `scripts/admin-services-search.sh`. That route accepts `adminApp:forms:read`.
- Form reads for an auditor-only bot stay in `role-admin-app-forms-auditor`.

## Scope

Included methods:

- `adminApp.forms.list` -> `GET /api/admin/app/forms/fetch-all`
- `adminApp.forms.get` -> `GET /api/admin/app/forms/<form_uuid>`
- `adminApp.forms.regions` -> `GET /api/admin/app/forms/regions`
- `adminApp.forms.search` -> `GET /api/admin/app/services/forms/search`
- `adminApp.services.search` -> `GET /api/admin/app/services/services/search`
- `adminApp.forms.create` -> `POST /api/admin/app/forms/create`
- `adminApp.forms.update` -> `PUT /api/admin/app/forms/<form_uuid>`
- `adminApp.forms.catalog` -> `PUT /api/admin/app/forms/<form_uuid>/catalog`
- `adminApp.forms.delete` -> `DELETE /api/admin/app/forms/<form_uuid>`
- `adminApp.forms.draft` -> `POST /api/admin/app/forms/<form_uuid>/draft`
- `adminApp.forms.version.save` -> `PUT /api/admin/app/forms/versions/<version_uuid>`
- `adminApp.forms.version.publish` -> `POST /api/admin/app/forms/versions/<version_uuid>/publish`
- `adminApp.forms.version.discard` -> `DELETE /api/admin/app/forms/versions/<version_uuid>`
- `adminApp.forms.settings.read` -> `GET /api/core/settings`
- `adminApp.forms.settings.update` -> `POST /api/admin/settings/update`

Form routes do not require `services.module.enabled`. `GET /api/admin/app/services/services/search` still requires the services module.

Explicitly excluded:

- Processes (`/api/admin/app/processes/*`)
- Runtime Work routes and `work:*` permissions (`role-work-*`, `role-work-admin`)
- Catalog service create, update, delete, and assign-owner (`role-admin-app-services-admin`)
- Settings for other modules (`AdminApp.Products`, `AdminApp.Services`, `AdminApp.Practices`, `AdminApp.Catalog`, `KnowledgeBase`, …)

## Field names

- Form bodies are camelCase (`workItemKind`, `regionId`, `serviceId`, `languageCode`, `changeNote`).
- Form response rows are snake_case.
- List pagination keys are camelCase (`totalItems`, `totalPages`, `currentPage`, `itemsPerPage`).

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

- `admin-forms-delete.sh` deletes one form.
- `admin-forms-version-discard.sh` deletes a draft version.
- `admin-forms-catalog-update.sh` replaces catalog translations and unbinds when `serviceId` is omitted or null.

Settings update changes one key at a time. It is not a full-section replace. The value is checked against the setting's JSON Schema.

## Settings

Sections this role updates, under `adminApp:settings:forms`:

- `AdminApp.Forms`

`AdminApp.Services`, `AdminApp.Services.Fs.Quotas`, and `AdminApp.Practices` use `adminApp:settings:services` and belong to `role-admin-app-services-admin`. `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` use `work:settings` on `role-work-admin`.

`GET /api/core/settings` returns standard settings only (`is_public` false and not confidential), limited to sections this caller may read. `AdminApp.Forms` `allowed.languages` is public, so it is absent from this response. The update script can still write that public key; a later settings-get will not show it.

`allowed.languages` on `AdminApp.Forms` must stay a subset of the global allowed languages. When `languages.scope` is `"global"`, the UI ignores the module list.

## JWT contract

Every protected request uses:

```http
Authorization: Bearer <JWT>
```

JWT lifecycle is delegated to the shared auth scripts. Resolution order: `REQUEST_SCRIPT`, then `scripts/_lib/role-request.sh`, then `../../role-basic/scripts/role-request.sh`.

Environment variables (`BASE_URL`, `API_KEY`, TLS options) must be **exported**. Hosts that start a fresh shell for each command should rely on `${AGENT_HOME:-$HOME/.agent-skills}/role.env` written by `role-setup.sh`.

All JSON-body requests send `Content-Type: application/json` (scripts set this automatically).

## Script map

- `scripts/admin-forms-list.sh [--page N] [--items-per-page N] [--search "<text>"] [--status draft|active] [--kind service_request|incident|problem|change|organization|user|bot] [--service-id <uuid>] [--catalog-binding bound|unbound] [--sort-by form_id|name|work_item_kind|status|service_name|owner|created_at|updated_at] [--sort-desc]`
- `scripts/admin-forms-get.sh <form_uuid>`
- `scripts/admin-forms-regions.sh`
- `scripts/admin-services-forms-search.sh [<query>] [--limit N] [--unbound]`
- `scripts/admin-services-search.sh <query> [--limit N] [--language english|russian]`
- `scripts/admin-forms-create.sh <payload.json>`
- `scripts/admin-forms-update.sh <form_uuid> <payload.json>`
- `scripts/admin-forms-catalog-update.sh <form_uuid> <payload.json>`
- `scripts/admin-forms-delete.sh <form_uuid>`
- `scripts/admin-forms-draft-ensure.sh <form_uuid>`
- `scripts/admin-forms-version-save.sh <version_uuid> <payload.json>`
- `scripts/admin-forms-version-publish.sh <version_uuid>`
- `scripts/admin-forms-version-discard.sh <version_uuid>`
- `scripts/admin-forms-settings-get.sh`
- `scripts/admin-forms-settings-update.sh <payload.json>`

## Usage examples

```bash
bash scripts/admin-forms-list.sh --kind service_request --catalog-binding unbound
bash scripts/admin-forms-create.sh ./payloads/create-form.json
bash scripts/admin-forms-draft-ensure.sh "form-uuid"
bash scripts/admin-forms-version-save.sh "version-uuid" ./payloads/save-draft.json
bash scripts/admin-forms-version-publish.sh "version-uuid"
bash scripts/admin-services-search.sh "network" --limit 20 --language english
bash scripts/admin-forms-catalog-update.sh "form-uuid" ./payloads/catalog.json
bash scripts/admin-forms-settings-get.sh
bash scripts/admin-forms-settings-update.sh ./payloads/update-setting.json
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
  "sectionPath": "AdminApp.Forms",
  "settingName": "allowed.languages",
  "value": ["english", "russian"]
}
```

`allowed.languages` is a public setting: the update is stored, and `admin-forms-settings-get.sh` does not return it.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [Forms auditor skill](../role-admin-app-forms-auditor/SKILL.md)
