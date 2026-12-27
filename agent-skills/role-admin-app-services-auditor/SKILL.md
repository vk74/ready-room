---
name: role-admin-app-services-auditor
description: >
  Read-only design-time oversight of catalog services and AdminApp.Services
  and AdminApp.Practices settings for bots mapped to
  role.adminApp.servicesAuditor, and for a local dispatcher on a catalog
  service. Form reads belong to role-admin-app-forms-auditor.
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

# role-admin-app-services-auditor

<!--
version: 0.29.19
Short description: Design-time read-only oversight for role.adminApp.servicesAuditor.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- Document the local card-role access model. A dispatcher uses this skill. owner and technical_owner use role-admin-app-services-admin. support_tier1..3 have no Admin Services access.
- List and fetch return capabilities. Check services.canViewSection with role-basic/scripts/admin-app-access-get.sh. Search filters to locally readable services without adminApp:services:read:all and adminApp:forms:read:all.

Changes in v0.29.16:
- Rename this skill to role-admin-app-services-auditor and map it to role.adminApp.servicesAuditor.
- Replace adminServices permission keys with adminApp:module:access, adminApp:services:read:all, and adminApp:settings:services:*.
- Move form reads and AdminApp.Forms settings to role-admin-app-forms-auditor.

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

Read-only design-time oversight for bots assigned to `role.adminApp.servicesAuditor` (*Role Admin Services Auditors*), and for an active bot with no `role.adminApp.services*` group that is a local `dispatcher` on a catalog service.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role mapping

This skill is the agent counterpart of system group `role.adminApp.servicesAuditor`.

Permissions the group holds:

- `adminApp:module:access`
- `adminApp:settings:services:access`
- `adminApp:settings:services:read:all`
- `adminApp:services:read:all`

`settings:read:common` comes from `role.users.registered`. It is not a grant on `role.adminApp.servicesAuditor`.

`adminApp:services:read:all` satisfies the admin route gate `adminApp:services:read`.

The group has no `work:*` permission. Runtime Work audit is a separate role, `role.work.auditor` (*Role Work Auditors*), composed from `role-basic`, `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`.

## Local card-role access

Check section visibility first with `role-basic/scripts/admin-app-access-get.sh` (`GET /api/admin/app/access`, `ADM_APP-SUC-001`). Open Admin Services when `data.services.canViewSection` is true. A disabled services module makes that flag false.

A bot without `role.adminApp.services*` can still enter through a card role on `app.services`:

- `owner` (`owner_user_id`): read, update, assign-owner (`can_update=true`, `can_change_owner=true`, `can_view_offerings=true`, `can_delete=false`). Use `role-admin-app-services-admin`.
- `technical_owner`: read and update (`can_update=true`, `can_change_owner=false`, `can_view_offerings=true`, `can_delete=false`). Use `role-admin-app-services-admin`. On `POST /update`, omit `owner` or send the unchanged current owner; a different owner is `403 AZN-ERR-403`.
- `dispatcher`: read-only (`can_update=false`, `can_change_owner=false`, `can_view_offerings=true`, `can_delete=false`). Use this skill.
- `support_tier1` .. `support_tier3` group members: no Admin Services access (`403 AZN-ERR-403`).
- `role.adminApp.servicesAuditor` combined with local `owner` or `technical_owner` receives those local write capabilities on that service. Writes still belong to `role-admin-app-services-admin`.

Every list row of `GET /api/admin/app/services/fetchallservices` and the single-service payload of `GET /api/admin/app/services/fetchsingleservice` include `capabilities` (`can_update`, `can_delete`, `can_change_owner`, `can_view_offerings`). Fetch returns the service object as `data`, so the flags are `data.capabilities`. A local denial is `403 AZN-ERR-403` without `meta.required`.

`GET /api/admin/app/services/services/search` is unrestricted with `adminApp:services:read:all` or `adminApp:forms:read:all`. Otherwise it returns only services the caller can read locally, or `403 AZN-ERR-403` when the caller has no local card role.

`POST /create`, `POST /deleteservices`, and `AdminApp.Services` / `AdminApp.Practices` settings still require their global RBAC permissions.

## Role composition

- `role-basic` obtains and refreshes the JWT. This skill calls `/api/*` only through `role-request.sh`.
- This skill wraps the design-time service reads: catalog service list, get, search, catalog-section-options, and `GET /api/core/settings`.
- Form reads belong to `role-admin-app-forms-auditor`. Form writes belong to `role-admin-app-forms-admin`.

## Scope

Design-time reads wrapped by this skill:

- `adminApp.services.list` -> `GET /api/admin/app/services/fetchallservices`
- `adminApp.services.get` -> `GET /api/admin/app/services/fetchsingleservice`
- `adminApp.services.search` -> `GET /api/admin/app/services/services/search`
- `adminApp.services.catalogSectionOptions.list` -> `GET /api/admin/app/services/catalog-section-options`
- `adminApp.services.settings.read` -> `GET /api/core/settings`

`GET /api/admin/app/services/services/search` accepts `adminApp:services:read` or `adminApp:forms:read`, or a local card role when both global grants are absent. This skill uses the services grant or the local dispatcher read.

Explicitly excluded:

- Every write on services and settings (`POST`, `PUT`, `PATCH`, `DELETE`), including service create/update/delete/assign-owner
- Form routes and `AdminApp.Forms` settings (`role-admin-app-forms-auditor`, `role-admin-app-forms-admin`)
- `GET /api/admin/app/services/forms/search` (`adminApp:forms:read`, wrapped by the forms skills)
- Runtime Work routes and updates to `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` (`work:settings` on `role-work-admin`)
- All `/api/admin/app/processes/*` routes

## Settings the bulk read returns

`GET /api/core/settings` returns standard settings only (`is_public` false and not confidential), filtered to sections the caller may read.

`adminApp:settings:services:read:all` covers the standard rows in `AdminApp.Practices` and `AdminApp.Services.Fs.Quotas`. `AdminApp.Services` card-visibility flags and `allowed.languages` are public, so they are absent from this response. This skill can still name those sections; it cannot update them. `AdminApp.Forms` belongs to `role-admin-app-forms-auditor`.

`settings:read:common` also returns standard rows under `Application`, `Work`, `Reports`, and `Communications`. That includes `Work.Retention` and `Work.Fs.Quotas`. `Work.Visibility` is public, so it is absent. Those Work rows are not a `work:*` grant, and this skill does not update them. Updating `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` belongs to `role-work-admin`.

`AdminApp.Practices` is also readable with `settings:read:common`. Updating it requires `adminApp:settings:services:update:all`, which this role does not hold.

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
- `scripts/admin-services-catalog-section-options.sh`
- `scripts/admin-services-settings-get.sh`

`--status` on `admin-services-list.sh` may be repeated. Each value is sent as its own `status` query parameter.

## Runtime audit

This skill does not read Work rows. Runtime Work audit is `role.work.auditor`, composed from `role-basic`, `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
