# API contract — role-admin-app-services-auditor

<!--
version: 0.29.19
Short description: Design-time read contract for role-admin-app-services-auditor.
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- Document local card-role reads, capabilities on list and fetch, filtered service search, and local AZN-ERR-403 without meta.required.
- Check services.canViewSection with GET /api/admin/app/access.

Changes in v0.29.16:
- Rename this skill to role-admin-app-services-auditor and map it to role.adminApp.servicesAuditor.
- Replace adminServices permission keys with adminApp:module:access, adminApp:services:read:all, and adminApp:settings:services:*.
- Move form reads and AdminApp.Forms settings to role-admin-app-forms-auditor.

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

Reference for `role-admin-app-services-auditor`.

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

- Query parameters are the names below. Several are camelCase (`itemsPerPage`, `searchQuery`, `sortBy`, `sortDesc`). Exceptions that stay a single lowercase word are called out per endpoint (`status`, `q`, `language`).
- Response entities are snake_case (`service_id`).
- Pagination blocks use camelCase (`totalItems`, `totalPages`, `currentPage`, `itemsPerPage`).
- This skill sends no JSON bodies. Do not mirror response snake_case keys into write bodies in other skills.

## Scope behavior

`role.adminApp.servicesAuditor` holds `adminApp:module:access`, `adminApp:settings:services:access`, `adminApp:settings:services:read:all`, and `adminApp:services:read:all`. `settings:read:common` comes from `role.users.registered`.

`adminApp:services:read:all` reads every catalog service. Without that grant, list and fetch keep only services the caller can read through a local card role (`owner`, `technical_owner`, or `dispatcher`). A dispatcher is read-only. `owner` and `technical_owner` receive write capabilities on that service and use `role-admin-app-services-admin`. `support_tier1` .. `support_tier3` have no Admin Services access. Work-item forms belong to `role-admin-app-forms-auditor`.

`GET /api/admin/app/access` (`role-basic` `admin-app-access-get.sh`, `ADM_APP-SUC-001`) reports `data.services.canViewSection`. Call it before the service reads.

List rows and the fetch payload include `capabilities`: `can_update`, `can_delete`, `can_change_owner`, `can_view_offerings`. Fetch returns the service as `data`, so the flags are `data.capabilities`. A local denial is `403 AZN-ERR-403` without `meta.required`.

The group has no `work:*` permission. Runtime Work audit is `role.work.auditor`, composed from `role-basic`, `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`.

Catalog service routes also require the services module to be enabled. This skill does not call Work routes. Form routes belong to the forms skills.

## Design-time endpoints

### `GET /api/admin/app/services/fetchallservices`

- Script: `admin-services-list.sh`
- Permission: `adminApp:services:read` (`adminApp:services:read:all` satisfies it), or a local card role on at least one service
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
      "modified_by": null,
      "capabilities": {
        "can_update": false,
        "can_delete": false,
        "can_change_owner": false,
        "can_view_offerings": true
      }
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
- Permission: `adminApp:services:read`, or a local card role on that service
- Success code: `ADM_SVC-SUC-001`
- Query: `id` (required UUID)
- Missing `id`: `VAL-ERR-400`. Unknown id: `USR-ERR-404`. Unreadable service: `403 AZN-ERR-403` without `meta.required`.
- `data` is one service object: identity (`id`, `service_id`, `translation_key`, `status`, `catalog_section_ids`, `icon_name`, `comments`, audit columns), owner (`owner_user_id`, `owner` username), role labels (`technical_owner`, `dispatcher`, `support_tier1`, `support_tier2`, `support_tier3`), `translations[]` (`translation_id`, `language_code`, `name`, `description_short`, `description_long`, `purpose`), and `capabilities`.

### `GET /api/admin/app/services/services/search`

- Script: `admin-services-search.sh <query>`
- Permission: `adminApp:services:read` or `adminApp:forms:read`. This skill uses the services grant or a local card role.
- Success code: `ADM_SVC-SUC-016`
- Query: `q` (contains-match on name, `service_id`, or `translation_key`), `limit` (default `20`, outside `1..100` becomes `20`), `language` (default `english`)
- Without `adminApp:services:read:all` and `adminApp:forms:read:all`, results are limited to locally readable services. No local card role: `403 AZN-ERR-403`.
- `data`: `{ "items": [{ "uuid", "name", "service_id" }] }`

### `GET /api/admin/app/services/catalog-section-options`

- Script: `admin-services-catalog-section-options.sh`
- Permission: `adminApp:services:read`
- Success code: `ADM_SVC-SUC-006`
- `data` is an array of `{ "section_id", "name", "status" }`.

### `GET /api/core/settings`

- Script: `admin-services-settings-get.sh`
- Success code: `STG-SUC-002`
- `data`: `{ "settings": { "<section.path>": {} }, "defaults": {} }`
- The response is standard settings only (`is_public` false and not confidential), then limited to sections the caller may read.
- `adminApp:settings:services:read:all` covers standard rows in `AdminApp.Practices` and `AdminApp.Services.Fs.Quotas`. Public keys on `AdminApp.Services` (`allowed.languages`, card visibility) are not in this response. `AdminApp.Forms` belongs to `role-admin-app-forms-auditor`.
- `settings:read:common` also returns standard rows under `Application`, `Work`, `Reports`, and `Communications`, including `Work.Retention` and `Work.Fs.Quotas`. `Work.Visibility` is public, so it is absent. That read is not a `work:*` grant.
- Updating `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` requires `work:settings:update:all` on `role-work-admin`. Settings update (`POST /api/admin/settings/update`) is out of scope for this skill.

```bash
jq '.data.settings["AdminApp.Services"]'
```

## Runtime audit

This skill does not call Work routes. Runtime Work audit is `role.work.auditor`, composed from `role-basic`, `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`. Payloads for those routes live in those skills.

## Common error codes

- `AUT-ERR-401`: missing, invalid, or expired JWT. `role-request.sh` retries once after re-auth.
- `AZN-ERR-403`: missing permission, a local card-role denial (no `meta.required`), or the account is disabled
- `ADM_SRV-ERR-403-MODULE-DISABLED`: services module is off (catalog service routes)
- `VAL-ERR-400`: service fetch called without `id`
- `USR-ERR-404`: service UUID not found
- `SYS-ERR-500`: internal error

## Non-goals

This skill does not call:

- `POST /api/admin/app/services/create`, `/update`, `/deleteservices`, `/assign-owner`
- Form routes and `AdminApp.Forms` settings (`role-admin-app-forms-auditor`, `role-admin-app-forms-admin`)
- `GET /api/admin/app/services/forms/search` (`adminApp:forms:read`)
- `POST /api/admin/settings/update`
- Any `/api/work/*` route. Runtime Work audit is `role.work.auditor` plus `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`
- Updates to `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas` (`role-work-admin`, `work:settings`)
- Any `/api/admin/app/processes/*` route
