---
name: role-admin-app-services-admin
description: >
  Design-time administration of catalog services, owner assignment, and
  AdminApp.Services and AdminApp.Practices settings for bots mapped to
  role.adminApp.servicesAdmin, and for a local owner or technical_owner
  on a catalog service. Form lifecycle belongs to
  role-admin-app-forms-admin.
last_release: "0.29.19"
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

# role-admin-app-services-admin

<!--
version: 0.29.19
Short description: Design-time admin skill for catalog services and AdminApp service settings.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- Document the local card-role access model. owner and technical_owner use this skill. A dispatcher uses role-admin-app-services-auditor. support_tier1..3 have no Admin Services access.
- List and fetch return capabilities. Check services.canViewSection with role-basic/scripts/admin-app-access-get.sh. Assign-owner without update:all requires ownership of every matched service. Owner create and assign validate staff principals (OWN-ERR-400-*).

Changes in v0.29.16:
- Rename this skill to role-admin-app-services-admin and map it to role.adminApp.servicesAdmin.
- Replace adminServices permission keys with adminApp:module:access, adminApp:services:*, and adminApp:settings:services:*.
- Move form lifecycle scripts and AdminApp.Forms settings to role-admin-app-forms-admin.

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

Design-time services admin skill for bots assigned to `role.adminApp.servicesAdmin`
(*Role Admin Services Administrators*), and for an active bot with no `role.adminApp.services*` group that is a local `owner` or `technical_owner` on a catalog service.

Run the scripts in `scripts/`. Do not retype them.

## Role mapping

This skill is the agent counterpart of system group `role.adminApp.servicesAdmin`.

Permissions held by that group:

- `adminApp:module:access`
- `adminApp:settings:services:access`
- `adminApp:settings:services:read:all`
- `adminApp:settings:services:update:all`
- `adminApp:services:read:all`
- `adminApp:services:create:all`
- `adminApp:services:update:all`
- `adminApp:services:delete:all`

`settings:read:common` comes from `role.users.registered`. It can read
`AdminApp.Practices`, the `Work` settings prefix, and the system settings sections.
Updating `AdminApp.Practices` still requires `adminApp:settings:services:update:all`.

These eight keys are the whole grant. The role has no `work:*` permission.
Runtime queues, bulk deletes, and updates to `Work.Visibility`, `Work.Retention`,
and `Work.Fs.Quotas` belong to `role.work.*` (`role-work-*` and `role-work-admin`).
Processes (`/api/admin/app/processes/*`) stay out of scope. There is no process RBAC yet.

## Local card-role access

Check section visibility first with `role-basic/scripts/admin-app-access-get.sh` (`GET /api/admin/app/access`, `ADM_APP-SUC-001`). Open Admin Services when `data.services.canViewSection` is true. A disabled services module makes that flag false.

A bot without `role.adminApp.services*` can still enter through a card role on `app.services`:

- `owner` (`owner_user_id`): read, update, assign-owner (`can_update=true`, `can_change_owner=true`, `can_view_offerings=true`, `can_delete=false`). Use this skill.
- `technical_owner`: read and update (`can_update=true`, `can_change_owner=false`, `can_view_offerings=true`, `can_delete=false`). Use this skill. On `POST /update`, omit `owner` or send the unchanged current owner; a different owner is `403 AZN-ERR-403`.
- `dispatcher`: read-only (`can_update=false`, `can_change_owner=false`, `can_view_offerings=true`, `can_delete=false`). Use `role-admin-app-services-auditor`.
- `support_tier1` .. `support_tier3` group members: no Admin Services access (`403 AZN-ERR-403`).
- `role.adminApp.servicesAuditor` combined with local `owner` or `technical_owner` receives those local write capabilities on that service.

Every list row of `GET /api/admin/app/services/fetchallservices` and the single-service payload of `GET /api/admin/app/services/fetchsingleservice` include `capabilities` (`can_update`, `can_delete`, `can_change_owner`, `can_view_offerings`). Fetch returns the service object as `data`, so the flags are `data.capabilities`. Read them before writing. A local denial is `403 AZN-ERR-403` without `meta.required`.

`GET /api/admin/app/services/services/search` is unrestricted with `adminApp:services:read:all` or `adminApp:forms:read:all`. Otherwise it returns only services the caller can read locally, or `403 AZN-ERR-403` when the caller has no local card role.

`POST /api/admin/app/services/assign-owner` without `adminApp:services:update:all` verifies that the caller owns every matched service in the batch before any update. Otherwise it returns `403 AZN-ERR-403` without `meta.required`. Owner create and assignment validate an active staff principal through `core/owners` (`OWN-ERR-400-*`).

`POST /create`, `POST /deleteservices`, and `AdminApp.Services` / `AdminApp.Practices` settings still require their global RBAC permissions.

## Role composition

- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Directory search is not in this skill. Pick a user or a group with `role-basic/scripts/core-search-users.sh` and `role-basic/scripts/core-search-groups.sh` before create, update, or assign-owner. Queries must be at least 2 characters. `--include-bots` sends `include_bots=true`. `--exclude-system` sends `exclude_system=true`. Omitted flags are not sent. Owner and dispatcher accept an active standard or bot username. Support tiers accept an active non-system group name.
- Form lifecycle and `AdminApp.Forms` settings belong to `role-admin-app-forms-admin`. Form reads for an auditor-only bot stay in `role-admin-app-forms-auditor`.

## Scope

Included methods:

- `adminApp.services.list` -> `GET /api/admin/app/services/fetchallservices`
- `adminApp.services.get` -> `GET /api/admin/app/services/fetchsingleservice`
- `adminApp.services.search` -> `GET /api/admin/app/services/services/search`
- `adminApp.services.catalogSectionOptions.list` -> `GET /api/admin/app/services/catalog-section-options`
- `adminApp.services.create` -> `POST /api/admin/app/services/create`
- `adminApp.services.update` -> `POST /api/admin/app/services/update`
- `adminApp.services.delete` -> `POST /api/admin/app/services/deleteservices`
- `adminApp.services.assignOwner` -> `POST /api/admin/app/services/assign-owner`
- `adminApp.services.settings.read` -> `GET /api/core/settings`
- `adminApp.services.settings.update` -> `POST /api/admin/settings/update`

`GET /api/admin/app/services/services/search` accepts `adminApp:services:read` or `adminApp:forms:read`, or a local card role when both global grants are absent. This skill uses the services grant or a local owner or technical_owner read.

Explicitly excluded:

- Processes (`/api/admin/app/processes/*`) — library, editor, versions, instances, events, procedures
- Runtime Work routes and `work:*` permissions (`role-work-*`, `role-work-admin`)
- `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` (permission base `work:settings`, updated by `role-work-admin`)
- Form routes and `AdminApp.Forms` settings (`role-admin-app-forms-admin`, `role-admin-app-forms-auditor`)
- `GET /api/admin/app/services/forms/search` (`adminApp:forms:read`, wrapped by the forms skills)
- Settings for other modules (`AdminApp.Products`, `AdminApp.Forms`, `AdminApp.Catalog`, `KnowledgeBase`, …)

`AdminApp.Services.Fs.Quotas` uses the same `adminApp:settings:services` permission as
`AdminApp.Services`. The settings update script can address it. This skill has no
separate quota workflow.

## Field names

Service create and update bodies are **snake_case**. Do not copy a GET response
back into those bodies.

- Request `translations` is an object keyed by `english` and `russian`.
- Response `translations` on a single service is an array of rows with `language_code`.
- Delete and assign-owner use camelCase: `serviceIds`, `newOwnerUsername`.
- Service response rows are snake_case.
- List pagination keys are camelCase (`totalItems`, `totalPages`, `currentPage`, `itemsPerPage`).

## Service write rules

Create requires `owner`, `dispatcher`, `support_tier1`, and `translations`.

- `owner` is an active staff principal (standard or bot). Create validates it through `core/owners` (`OWN-ERR-400-*`). `dispatcher` is an active standard or bot username. `technical_owner` is the same as dispatcher, and is optional.
- `support_tier1` is an active non-system group name. `support_tier2` and `support_tier3` are the same, and are optional.
- `translations` needs at least one allowed language with a non-empty `name`.
- `status` is `draft`, `active`, `planned_maintenance`, `emergency_maintenance`, or `archived`. Omitted status is `draft`.
- `active`, `planned_maintenance`, and `emergency_maintenance` require at least one id in `catalog_section_ids`.
- `translation_key` is optional. Empty or omitted generates a key. A client `service_id` is ignored; the server assigns `svc-{5hex}`.

Update requires `"id": "<service-uuid>"`.

- A caller without `can_change_owner` must omit `owner` or send the unchanged current owner username. A different owner is `403 AZN-ERR-403`.
- Omit `catalog_section_ids` to keep section placements. A present array, including `[]`, replaces them.
- Omit `translations` and the role/identity fields (`owner`, `technical_owner`, `dispatcher`, `support_tier1`, `support_tier2`, `support_tier3`, `translation_key`, `icon_name`, `comments`) to keep junction roles.
- When any of those fields is included, the backend deletes the service's junction roles and writes them again from the payload. `dispatcher` and `support_tier1` are required in that payload. `translations` upserts each language that has a non-empty `name`; it does not delete the other language.
- There is no separate "add a section" script. Read the service, then send the full `catalog_section_ids` array when placements must change.

`admin-services-update.sh` prints a warning when the payload contains those replacing fields.

## Destructive operations

- `admin-services-delete.sh` deletes the listed services. The HTTP call can succeed while `data.errors` reports ids that were missing or still referenced. Read `totalErrors`.
- `admin-services-update.sh` replaces junction roles or placements when those fields are present.

Settings update changes one key at a time. It is not a full-section replace. The value is checked against the setting's JSON Schema.

## Settings

Sections this role updates, all under `adminApp:settings:services`:

- `AdminApp.Services`
- `AdminApp.Services.Fs.Quotas` (same permission prefix as `AdminApp.Services`)
- `AdminApp.Practices`

`AdminApp.Forms` uses `adminApp:settings:forms` and belongs to `role-admin-app-forms-admin`.

`Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` use `work:settings`. Updating them requires `work:settings:update:all` on `role.work.admin` (`role-work-admin`). This skill does not update those sections.

`GET /api/core/settings` returns the standard settings the caller may read, nested as `data.settings[sectionPath][settingName]`, plus `data.defaults`. It is not limited to the AdminApp sections above.

`GET /api/core/settings` returns standard settings only (`is_public` false and not confidential), limited to sections this caller may read. `adminApp:settings:services:read:all` covers standard rows in `AdminApp.Practices` and `AdminApp.Services.Fs.Quotas`. `settings:read:common` also returns standard `Work` rows (`Work.Retention`, `Work.Fs.Quotas`) and the system sections. That Work read is not a `work:*` grant. `Work.Visibility` is public, so it is absent from this response.

`allowed.languages`, the service card-visibility flags, and `Application.RegionalSettings` `languages.scope` are public settings. They are not in this response. This skill does not call `GET /api/public/settings`. The update script can still write those public keys; a later settings-get will not show them.

`allowed.languages` on `AdminApp.Services` must stay a subset of the global allowed languages. When `languages.scope` is `"global"`, the UI ignores the module list. `AdminApp.Forms` `allowed.languages` belongs to `role-admin-app-forms-admin`.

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
- `scripts/admin-services-catalog-section-options.sh`
- `scripts/admin-services-create.sh <payload.json>`
- `scripts/admin-services-update.sh <payload.json>`
- `scripts/admin-services-delete.sh <payload.json>`
- `scripts/admin-services-assign-owner.sh <payload.json>`
- `scripts/admin-services-settings-get.sh`
- `scripts/admin-services-settings-update.sh <payload.json>`

`--status` on `admin-services-list.sh` may be repeated. Each value is sent as its own `status` query parameter.

## Usage examples

```bash
bash scripts/admin-services-list.sh --search "network" --status active --status planned_maintenance
bash scripts/admin-services-get.sh "service-uuid"
bash scripts/admin-services-search.sh "network" --limit 20 --language english
bash scripts/admin-services-catalog-section-options.sh
bash role-basic/scripts/core-search-users.sh "ann" --limit 10 --include-bots --exclude-system
bash role-basic/scripts/core-search-groups.sh "support" --exclude-system

bash scripts/admin-services-create.sh ./payloads/create-service.json
bash scripts/admin-services-update.sh ./payloads/update-service.json
bash scripts/admin-services-delete.sh ./payloads/delete-services.json
bash scripts/admin-services-assign-owner.sh ./payloads/assign-owner.json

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

Settings payload (`update-setting.json`):

```json
{
  "sectionPath": "AdminApp.Services",
  "settingName": "allowed.languages",
  "value": ["english", "russian"]
}
```

`sectionPath` may also be `AdminApp.Services.Fs.Quotas` or `AdminApp.Practices`. `allowed.languages` is a public setting: the update is stored, and `admin-services-settings-get.sh` does not return it. Do not send `AdminApp.Forms` here; that section belongs to `role-admin-app-forms-admin`. Do not send `Work.Visibility`, `Work.Retention`, or `Work.Fs.Quotas` here. Those sections belong to `role-work-admin`.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
