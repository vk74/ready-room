# API contract — role-admin-app-forms-admin

<!--
version: 0.29.19
Short description: Endpoint contract for role-admin-app-forms-admin (design-time forms and AdminApp.Forms settings).
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- Document local form writes, capabilities, the product kind, GET /:id/usage, POST /assign-owner, OWN-ERR-400-*, and GET /api/admin/app/access.
- Local denials are AZN-ERR-403 without meta.required. Assign-owner without forms update:all requires ownership of every matched global form.
- admin-forms-create.sh deletes regionId when workItemKind is user, bot, or product.

Changes in v0.29.16:
- Initial contract for role.adminApp.formsAdmin. Form lifecycle and AdminApp.Forms settings moved from the former services admin skill.
- Form routes require adminApp:forms:{read,create,update,delete} and do not use the services module gate.
- Catalog binding uses GET /api/admin/app/services/services/search, which accepts adminApp:forms:read.
-->

Reference for `role-admin-app-forms-admin`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

Form routes under `/api/admin/app/forms/*` and `GET /api/admin/app/services/forms/search` do not require `services.module.enabled`. `GET /api/admin/app/services/services/search` still requires the services module.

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

This skill maps to `role.adminApp.formsAdmin`.

| Operation | Permission |
|---|---|
| Form reads, form search, service search for catalog binding, usage | `adminApp:forms:read:all`, or local form ownership / bound-service card role |
| Form create | `adminApp:forms:create:all`, or local staff `service_request` create |
| Form update, catalog, draft, save, publish, discard, assign-owner | `adminApp:forms:update:all`, or local form owner (`can_update` / `can_change_owner`) |
| Form delete | `adminApp:forms:delete:all`, or local owner of a never-published unbound unreferenced form |
| `GET /api/core/settings` for `AdminApp.Forms` | `adminApp:settings:forms:read:all` |
| `POST /api/admin/settings/update` for `AdminApp.Forms` | `adminApp:settings:forms:update:all` |
| `POST /api/admin/settings/update` for `Work.Visibility`, `Work.Retention`, `Work.Fs.Quotas` | `work:settings:update:all` on `role.work.admin` (`role-work-admin`). This role has no `work:*` grant |

The route gate stores the permission without the `:all` suffix (`adminApp:forms:read`, and so on). The role grant is the `:all` key. Both match. Local routes use `RequireActiveUser` and then the handler capability check.

`GET /api/admin/app/access` (`role-basic` `admin-app-access-get.sh`, `ADM_APP-SUC-001`) reports `data.forms.canViewSection` and `data.forms.canCreateServiceRequest`.

List rows and form detail include `capabilities` (`can_update`, `can_delete`, `can_change_owner`, `can_bind_catalog_service`, `can_change_catalog_order`). Fetch returns the form as `data`, so the flags are `data.capabilities`. Local denials are `403 AZN-ERR-403` without `meta.required`.

## Field names

- Form request bodies are camelCase.
- Form row fields in responses are snake_case.
- Pagination inside `data` is camelCase.

## Shared error codes

| Code | When | What to do |
|---|---|---|
| `AUT-ERR-401` | Missing or expired JWT | The auth wrapper re-authenticates and retries once |
| `AZN-ERR-403` | Caller lacks the route permission, or a local form denial | Stop. Settings denial includes `meta.required`. A local denial has no `meta.required` |
| `OWN-ERR-400-*` | Owner is missing, inactive, not staff, a disallowed bot, or a system account | Pick an active staff principal |
| `ADM_SRV-ERR-403-MODULE-DISABLED` | Services module is off | `GET /api/admin/app/services/services/search` only |
| `SYS-ERR-500` | Unexpected server failure | Retry once, then stop |
| `VAL-ERR-001` | Field validation failed. `meta.reason` names the rule | Fix the named field |
| `REQ-ERR-001` | Body could not be read | Send `Content-Type: application/json` and a JSON object |
| `ADM_STG-ERR-001` | Setting value failed JSON Schema, or a locked boolean was turned off | Read `meta.reason` |
| `ADM_STG-ERR-002` | `sectionPath` + `settingName` does not exist | Check both fields |

## Catalog lookup routes

### `GET /api/admin/app/services/forms/search`

Query: `q`, `limit` (default 20, clamped to 1–100), `unbound=true` when `--unbound` is set.

Returns forms that have a current version. `unbound=true` keeps only unbound `service_request` forms.

Permission: `adminApp:forms:read`, or ownership of a global form, local service write access, or `adminApp:services:update:all`. Without `adminApp:forms:read:all`, results are only forms the caller owns. This route does not require `services.module.enabled`.

Success `ADM_SVC-SUC-015`: `data.items[]` with `uuid`, `name`, `form_id`, `current_version_number`.

### `GET /api/admin/app/services/services/search`

Query: `q` (required by the script; the server treats an empty `q` as no text filter), `limit` (default 20, clamped to 1–100), `language` (default `english`).

Permission: `adminApp:forms:read` or `adminApp:services:read`, or a local card role when both global grants are absent. Without `adminApp:services:read:all` and `adminApp:forms:read:all`, results are limited to locally readable services. This route still requires `services.module.enabled`. Use it to pick a `serviceId` before catalog binding.

Success `ADM_SVC-SUC-016`: `data.items[]` with `uuid`, `name`, `service_id`.

## Form endpoints

List `status` is derived: `draft` when the form has no current version, otherwise `active`. Catalog visibility is a bound service, an active form version (`status = active`), and the service's status.

### `GET /api/admin/app/forms/fetch-all`

| Param | Script flag | Notes |
|---|---|---|
| `page` | `--page` | Default 1 |
| `itemsPerPage` | `--items-per-page` | Default 25, clamped to 1–100 |
| `searchQuery` | `--search` | Matches `name` and `form_id` |
| `statusFilter` | `--status` | `draft` or `active` |
| `kindFilter` | `--kind` | `service_request`, `incident`, `problem`, `change`, `organization`, `user`, `bot`, `product`. The server allow-list keeps `user`, `bot`, and `product`. |
| `serviceId` | `--service-id` | UUID. Limits the list to forms bound to that service |
| `catalogBinding` | `--catalog-binding` | `bound` or `unbound` |
| `sortBy` | `--sort-by` | `form_id`, `name`, `work_item_kind`, `status`, `service_name`, `owner`, `created_at`, `updated_at`. Unknown falls back to `name` |
| `sortDesc` | `--sort-desc` | Sent as `true` |

The server accepts repeated values for the filter params. This skill's list script sends one value each.

Success `ADM_FRM-SUC-001`: `data.forms[]` plus `data.pagination` (`totalItems`, `totalPages`, `currentPage`, `itemsPerPage`).

A list row includes `id`, `form_id` (`form-{5hex}`), `work_item_kind`, `migration_policy` (`frozen` or `forward_active`), `requires_region`, `allows_catalog_binding`, `allows_tabs`, `name`, derived `status`, version ids, `service_id`, `service_name`, `catalog_order`, `region_id`, `region_name`, `owner`, `products_count`, and `capabilities`. There is no `catalog_status`. `allows_tabs` is true for `service_request` and `product`, and false for `organization`, `user`, and `bot`. Without `adminApp:forms:read:all`, the list keeps only locally readable forms.

### `GET /api/admin/app/forms/<form_uuid>`

Success `ADM_FRM-SUC-002`. `data` is the list row plus `core_rules`, `preview_blocks` when the kind registers any, `versions[]`, `catalog_translations[]`, and `data.capabilities`.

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

Unknown id or a non-UUID: `ADM_FRM-ERR-001`. Unreadable form: `403 AZN-ERR-403` without `meta.required`.

### `GET /api/admin/app/forms/<form_uuid>/usage`

Script: `admin-forms-usage-list.sh <form_uuid> [--limit N] [--offset N]`.

Query: `limit` (1..200, default 50) and `offset` (>= 0, default 0).

Success `ADM_FRM-SUC-012`. `data` is `{ "products": [...], "products_total", "limit", "offset" }`. Each product row is `product_id`, `product_code`, `name`, `status_code`, `form_version_id`, `version_number`, `version_status`.

A missing or non-global form is `404 ADM_FRM-ERR-001`. An unreadable form is `403 AZN-ERR-403` without `meta.required`.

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
| `product` | `forward_active` | false | false | true |

The first draft is the kind skeleton in [Definition document](#definition-document). `organization` binds one region: omit `regionId` and the server takes the first free region. `user` and `bot` are singletons with `region_id` null. `admin-forms-create.sh` deletes `regionId` when `workItemKind` is `user`, `bot`, or `product`. A second user form, a second bot form, or a second global product form returns `409 ADM_FRM-ERR-009` with `meta.reason` `singleton_form_already_exists` and `meta.kind`. The global `product` kind uses starter section `section_additional_attributes`. Private `product` and `product_line` forms stay in the Products skills. Create validates the actor as the form owner (`OWN-ERR-400-*`). A local creator without `adminApp:forms:create:all` may create only a catalog-binding kind.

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

Delete requires `can_delete`: `adminApp:forms:delete:all`, or ownership of a never-published form (`current_version_id IS NULL`). A local owner still cannot delete a bound or referenced form. Missing `can_delete`: `403 AZN-ERR-403` without `meta.required`.

Bound to a catalog service: `409 ADM_FRM-ERR-002` with `meta.reason` `bound_to_catalog_service` and `meta.serviceName` when a service name is available. Versions referenced by existing runtime records (`service_requests`, `organizations`, `users`, `bots`, `products`, `product_lines`): `409 ADM_FRM-ERR-008` with `meta.reason` `referenced_by_records` and `meta.counts` / `meta.totalCount`, or `meta.blocker` on a concurrent foreign-key conflict. A concurrent lock or deadlock: `409 ADM_FRM-ERR-012` with `meta.reason` `form_locked`. For an unbound, unreferenced form, cleanup removes dictionary links, catalog translations, and versions automatically in one transaction.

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

### `POST /api/admin/app/forms/assign-owner`

```json
{
  "formIds": ["form-uuid"],
  "newOwnerUsername": "bot_username"
}
```

Script: `admin-forms-assign-owner.sh <payload.json>`. Duplicate form ids collapse to the first-seen unique set.

Without `adminApp:forms:update:all`, the handler verifies that the caller owns every matched global form before any update. Otherwise it returns `403 AZN-ERR-403` without `meta.required`.

`newOwnerUsername` must be an active staff principal (`OWN-ERR-400-*`). Bots are allowed. System accounts are not.

- All updated: `ADM_FRM-SUC-013`
- Some updated: `ADM_FRM-SUC-014`
- None updated: `ADM_FRM-ERR-013` (HTTP 200)

`data` is `{ "updated": [{ "id", "name" }], "failed": [{ "id", "error", "code" }], "totalRequested", "totalUpdated", "totalFailed" }`. A missing or non-global form is a per-item `ADM_FRM-ERR-001`.

## Settings

### `GET /api/core/settings`

Success `STG-SUC-002`:

```json
{
  "success": true,
  "code": "STG-SUC-002",
  "data": {
    "settings": {},
    "defaults": {}
  }
}
```

`data.settings` is `sectionPath -> settingName -> value` for standard settings only: `is_public` false and `confidentiality` false, then limited to sections this caller may read. `data.defaults` has the same shape for default values. Public settings and confidential settings are not included.

`adminApp:settings:forms:read:all` returns the standard rows in `AdminApp.Forms`. `settings:read:common` also returns standard `Work` rows (`Work.Retention`, `Work.Fs.Quotas`) and the system sections (`Application`, `Reports`, `Communications`). `Work.Visibility` is public, so it is not in this response.

`AdminApp.Forms` `allowed.languages` is public (`is_public` true), so this GET does not return it. This skill does not call `GET /api/public/settings`. `POST /api/admin/settings/update` can still write the public key. A following settings-get will not echo it.

### `POST /api/admin/settings/update`

One setting per request.

```json
{
  "sectionPath": "AdminApp.Forms",
  "settingName": "allowed.languages",
  "value": ["english", "russian"]
}
```

`sectionPath` this role may update (`adminApp:settings:forms:update:all`):

- `AdminApp.Forms` — public `allowed.languages`

`AdminApp.Services`, `AdminApp.Services.Fs.Quotas`, and `AdminApp.Practices` use `adminApp:settings:services` and belong to `role-admin-app-services-admin`. `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` are `work:settings` on `role-work-admin`.

`allowed.languages` must stay a subset of the global allowed languages. When `Application.RegionalSettings` `languages.scope` is `"global"`, the UI ignores the module list.

Success `ADM_STG-SUC-001`. `data` is the updated setting (`section_path`, `setting_name`, `value`, `is_public`).

A section outside `adminApp:settings:forms`, including every `Work.*` section, returns `AZN-ERR-403`.

## Non-goals

This skill does not call:

- `/api/admin/app/processes/*`
- `/api/work/*` and updates to `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` (`role-work-admin`, `work:settings`)
- catalog service create, update, delete, or assign-owner (`role-admin-app-services-admin`)
- settings updates outside `AdminApp.Forms`
- `GET /api/public/settings`
- `GET /api/core/item-selector/search-users` and `search-groups` (`role-basic`)
- attachment upload (`role-basic` owns `/api/fs`)
- Private `product` and `product_line` form editors (Products skills)
