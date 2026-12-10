# Organization admin API contract

<!--
version: 0.29.7
Short description: Endpoint contract for organization list, editor, forms, staff, hierarchy head, and history.
File: api-contract.md
Last release: 0.29.7

Changes in v0.29.7:
- Initial contract for the eleven organization routes wrapped by role-admin-org-organizations.
- Create, update, and staff bodies are camelCase. Delete uses org_ids and head change uses new_head_id.
- Responses and history query parameters are snake_case. List and staff query parameters are camelCase.
-->

Reference for `role-admin-org-organizations`.

Install this skill for `role.adminOrg.organizationOperator` (*Role Organization Operators*), `role.adminOrg.auditor` (*Role Organization Management Auditors*, read and history only), or `role.adminOrg.admin` (*Role Organization Management Administrators*). The operator does not hold `adminOrg:organizations:manage_system:all` or `adminOrg:users:transfer_root:all`. The auditor does not hold create, update, delete, staff, or head. The admin holds every `adminOrg` permission.

All routes below are under `/api/admin/org` and require:

```http
Authorization: Bearer <JWT>
```

The scripts obtain the JWT through `role-request.sh`. A `401` or `AUT-ERR-401` is retried once after re-auth. Do not call `curl` against `/api/*` yourself.

## Envelope

Success:

```json
{"success": true, "code": "ADM_ORG-SUC-020", "data": {}}
```

Failure:

```json
{"success": false, "code": "VAL-ERR-001"}
```

Failure with detail:

```json
{"success": false, "code": "AZN-ERR-403", "meta": {"required": "adminOrg:organizations:manage_system"}}
```

`data` is omitted when the handler passes a nil payload (`ADM_ORG-SUC-024`). `meta` is omitted on `Fail` without meta.

Every JSON body must send `Content-Type: application/json`. A missing content type can be parsed as form data, drop fields, and still return success.

## Field naming

Responses are snake_case. Do not send those keys back as a create, update, or staff body.

| Response or form key | Write JSON | Where |
| --- | --- | --- |
| `org_name` | `orgName` | create, update |
| `org_status` | `orgStatus` | create, update |
| `region_id` | `regionId` | create, update |
| `address` | `address` | create, update |
| `contact_email` | `contactEmail` | create, update |
| `contact_phone` | `contactPhone` | create, update |
| `website` | `website` | create, update |
| `notes` | `notes` | create, update |
| `answers` | `answers` | create, update (same spelling; custom keys only) |
| `form_version_id` | `formVersionId` | update only |
| `active_form_version_id` | send its value as `formVersionId` | update, to move onto the active form |
| `head_user_id` | not on the profile body | `PUT .../head` uses `new_head_id` |
| `user_id` (staff row) | element of `userIds` | staff add and remove |
| — | `replaceExisting` | staff add only |
| — | `org_ids` | delete only |

List and staff query strings are camelCase: `page`, `itemsPerPage`, `sortBy`, `sortDesc`, `search`, `status`, `regionId`.

History query strings are snake_case: `org_id`, `category`, `actor_id`, `limit`, `before_at`, `before_id`.

`ADM_ORG-ERR-041` `meta.conflicts[]` is camelCase (`userId`, `username`, `orgId`, `orgName`, `flagWillChange`, `botCount`). That object is an error meta, not a response row to copy into a later body except as the list of user ids you already intended to move.

## Permissions

Route middleware runs before the handler. Seeded keys end in `:all`. `meta.required` is the base without `:all`.

| Route | Middleware | Handler tightens when |
| --- | --- | --- |
| `GET /organizations`, `GET /organization-forms`, `GET /organization/:id`, `GET /organization/:id/staff` | `adminOrg:organizations:read` | — |
| `POST /organization` | `adminOrg:organizations:create` | — |
| `PUT /organization/:id` | `organizations:update` or `organizations:manage_system` | system organization requires `organizations:manage_system` |
| `POST /organizations/delete` | `adminOrg:organizations:delete` | system organization is `ADM_ORG-ERR-010`, not a second permission |
| `PUT /organization/:id/head` | `organizations:change_head` or `users:transfer_root` | system organization requires `users:transfer_root` |
| `POST /organization/:id/staff`, `POST .../staff/remove` | `organizations:manage_staff` or `organizations:manage_system` | system organization requires `organizations:manage_system` |
| `GET /organizations/history` | `adminOrg:organizations:history:read` | — |

Adding a user to a non-system organization also requires `organizations:manage_system` when that user is not already in the target and either is a staff user (`is_staff`) or currently belongs to the system organization. The handler checks `manage_system` first, then `manage_staff`, so the caller needs both. Removing staff from a non-system organization does not use that extra check.

A single-permission denial:

```json
{"success": false, "code": "AZN-ERR-403", "meta": {"required": "adminOrg:organizations:update"}}
```

A `RequireAny` denial when the caller has neither base (the auditor on update):

```json
{"success": false, "code": "AZN-ERR-403", "meta": {"required": "adminOrg:organizations:update,adminOrg:organizations:manage_system"}}
```

An organization operator passes the update route and then fails the system-organization check:

```json
{"success": false, "code": "AZN-ERR-403", "meta": {"required": "adminOrg:organizations:manage_system"}}
```

System-organization head change for an operator:

```json
{"success": false, "code": "AZN-ERR-403", "meta": {"required": "adminOrg:users:transfer_root"}}
```

## Shared list query

`page` (integer >= 1) and `itemsPerPage` (integer 1..100) are required. The struct tag rejects a missing value with HTTP 400 `VAL-ERR-001` before any handler default. The scripts always send `page=1` and `itemsPerPage=20` unless overridden.

`sortDesc` is a boolean. Absent means ascending. `search` is optional and has no minimum length. Blank search is not sent.

A bind failure on these routes is HTTP 400 `ADM_ORG-ERR-001`. A validation failure is HTTP 400 `VAL-ERR-001`. A database failure is HTTP 500 `SYS-ERR-500`.

## `GET /api/admin/org/organizations`

Permission `adminOrg:organizations:read`. Success HTTP 200 `ADM_ORG-SUC-020`.

Query: `page`, `itemsPerPage`, `sortBy`, `sortDesc`, `search`, repeatable `status` (`active`, `inactive`, `suspended`), repeatable `regionId` (UUID). Unknown status values fail validation. The script rejects them before the call. The server drops duplicate statuses and duplicate region ids.

`search` matches `org_name`, `contact_email`, the region label, `contact_phone`, `website`, and `address` (`ILIKE`).

`sortBy`: `org_name`, `org_status`, `region_name`, `contact_email`, `created_at`, `org_id`, `contact_phone`, `website`, `address`, `updated_at`, `form_version`. Empty or unknown falls back to `created_at`. The script allows only the known keys. Order is `is_system DESC`, then the sort column, then `ASC` or `DESC`. `form_version` sorts by whether a newer form version exists (1 or 0), not by the version number.

```json
{
  "success": true,
  "code": "ADM_ORG-SUC-020",
  "data": {
    "organizations": [
      {
        "org_id": "22222222-2222-4222-8222-222222222222",
        "org_name": "North Office",
        "org_status": "active",
        "is_system": false,
        "region_id": "11111111-1111-4111-8111-111111111111",
        "region_name": "North",
        "contact_email": "north@example.com",
        "contact_phone": null,
        "website": null,
        "address": null,
        "created_at": "2026-12-09T12:00:00Z",
        "updated_at": "2026-12-09T12:00:00Z",
        "form_version_number": 3,
        "active_form_version_number": 4,
        "has_newer_form_version": true
      }
    ],
    "total": 1
  }
}
```

`organizations` is `[]` when the page is empty. Nullable columns are JSON `null`.

## `GET /api/admin/org/organization-forms`

Permission `adminOrg:organizations:read`. Success HTTP 200 `ADM_ORG-SUC-032`. No query and no body.

```json
{
  "success": true,
  "code": "ADM_ORG-SUC-032",
  "data": {
    "regions": [{"region_id": "11111111-1111-4111-8111-111111111111", "region_name": "North"}],
    "active_forms": [
      {
        "region_id": "11111111-1111-4111-8111-111111111111",
        "form_id": "form-id",
        "version_id": "33333333-3333-4333-8333-333333333333",
        "version_number": 4,
        "definition": {}
      }
    ],
    "default_definition": {}
  }
}
```

`regions` is every regions-dictionary item, ordered by label. `active_forms` is each region that has a current organization form version. `definition` and `default_definition` are dynamic-form documents. `default_definition` is the product skeleton (core fields only). Read custom field keys, types, and `required` from the active definition for the chosen `region_id` before create.

Core skeleton keys are `org_name`, `org_status`, `region_id`, `address`, `contact_email`, `contact_phone`, `website`, `notes`. Those keys describe the form. The create body still uses the camelCase columns, not these keys.

## `GET /api/admin/org/organization/:id`

Permission `adminOrg:organizations:read`. Success HTTP 200 `ADM_ORG-SUC-023`.

`:id` must be a UUID. A bad id is HTTP 400 `ADM_ORG-ERR-001`. An unknown id is HTTP 404 `ADM_ORG-ERR-012`.

`data.organization` includes the list fields plus `head_user_id`, `head_username`, `head_display_name` (profile display name, or the username when that name is blank; all three null when there is no head), `notes`, `answers` (object, never JSON null), `form_version_id`, `form_definition` (null when no pinned version), `active_form_version_id`, `active_form_version_number`, `has_newer_form_version`, `created_by`, `updated_by`. `has_newer_form_version` is true when an active version exists and differs from the pin.

## `POST /api/admin/org/organization`

Permission `adminOrg:organizations:create`. Success HTTP 200 `ADM_ORG-SUC-022`.

```json
{
  "orgName": "North Office",
  "orgStatus": "active",
  "regionId": "11111111-1111-4111-8111-111111111111",
  "address": "1 Main Street",
  "contactEmail": "north@example.com",
  "contactPhone": "+1-555-0100",
  "website": "https://north.example.com",
  "notes": "Opened 2026",
  "answers": {"site_code": "N-1"}
}
```

| Field | Rule |
| --- | --- |
| `orgName` | required string, 2..255 |
| `orgStatus` | required `active`, `inactive`, or `suspended` |
| `regionId` | UUID. Required when the regions dictionary has any item. Must be an item of that dictionary. |
| `address` | optional string, max 500 |
| `contactEmail` | optional string, max 255, must match the instance email pattern |
| `contactPhone` | optional string, max 50 |
| `website` | optional string, max 255 |
| `notes` | optional string, max 2000 |
| `answers` | object of custom field keys. Omitted is an empty set of custom answers. |

There is no `formVersionId`. The server pins the region's active organization form, or the skeleton when that region has no published form. The new row is not the system organization and has no hierarchy head. The call publishes `organizations.organization.created`.

Success `data`: `{"org_id": "<uuid>"}`.

| Code | HTTP | When |
| --- | --- | --- |
| `ADM_ORG-ERR-001` | 400 | body is not JSON the binder accepts |
| `VAL-ERR-001` | 400 | struct validation, a bad `regionId`, or `contactEmail` failing the email pattern |
| `VAL-ERR-001` | 400 | `meta.reason` `region_not_found`, `meta.field` `regionId` |
| `ADM_ORG-ERR-014` | 400 | form validation. `meta.reason`, `meta.field` |
| `ADM_ORG-ERR-011` | 409 | `orgName` already exists |
| `SYS-ERR-500` | 500 | database or event failure; the insert is rolled back |

`ADM_ORG-ERR-014` reasons include `answer_required` (core field `region_id`, `address`, `contact_email`, `contact_phone`, `website`, `notes`, or a required custom key), `answer_not_string`, `answer_not_boolean`, `answer_not_number`, `answer_too_long`, `answer_below_min`, `answer_above_max`, `answer_option_invalid`, `answer_invalid_date`, `answer_date_too_early`, `answer_date_too_late`, `answer_invalid_reference`, `answer_dictionary_forbidden`, `max_length_required`, `definition_missing`. The first failure is the only one returned.

## `PUT /api/admin/org/organization/:id`

Permission: route accepts `organizations:update` or `organizations:manage_system`. The system organization then requires `organizations:manage_system`. Success HTTP 200 `ADM_ORG-SUC-024` with no `data`.

`:id` rules match GET (`ADM_ORG-ERR-001`, `ADM_ORG-ERR-012`).

Every field is optional. Send only what changes.

```json
{"orgStatus": "inactive", "notes": "Seasonal", "answers": {"site_code": "N-2"}}
```

| Field | Rule |
| --- | --- |
| `orgName` | string 2..255 when present. On the system organization the value is trimmed; empty is `VAL-ERR-001`. A rename of the system organization writes `app.instance.organization_name` and, when the license is accepted, enqueues `system.instance-pulse`. |
| `orgStatus` | `active`, `inactive`, or `suspended`. Changing the system organization's status is `VAL-ERR-001`. |
| `regionId` | UUID of a regions-dictionary item. A change migrates onto that region's active form. |
| `address`, `contactEmail`, `contactPhone`, `website`, `notes` | same limits as create. Absent or JSON `null` keeps the stored value. |
| `answers` | absent keeps stored custom answers (and does not revalidate them when the form version stays put). Present replaces them. |
| `formVersionId` | UUID. Requests a forward move onto the active version. The same id as the pin, with no region change, does not migrate. |

`head_user_id` is not written. Publish: `organizations.organization.status_changed` and `organizations.organization.updated` when those fields change.

A region change or a requested version change runs the forward-active check. Failure is HTTP 409 `ADM_ORG-ERR-019` with `meta.reason`:

| `meta.reason` | Meaning |
| --- | --- |
| `form_version_migration_forbidden` | kind policy is not forward-active (organization is forward-active, so this is not the normal path) |
| `form_version_not_found` | `formVersionId` is not an organization form version |
| `form_version_not_active` | target is missing, not active, or a draft |
| `form_version_form_mismatch` | requested version belongs to another form |
| `form_version_downgrade` | requested or active version is not newer than the pin on the same form |
| `form_version_stale` | requested version is not the active version |

Form field errors on the pinned form, or on the migration target, are `ADM_ORG-ERR-014` as on create. Name clash is `ADM_ORG-ERR-011` (pre-check or unique index `23505`). Success does not echo the stored answers or the new `form_version_id`. GET the organization.

## `POST /api/admin/org/organizations/delete`

Permission `adminOrg:organizations:delete`. Success HTTP 200 `ADM_ORG-SUC-021`.

```json
{"org_ids": ["22222222-2222-4222-8222-222222222222"]}
```

`org_ids` is required, at least one UUID. There is no server maximum. The script rejects a non-UUID, `*`, `all`, and an empty list, then sends unique lowercase ids. The field name is snake_case. `orgIds` is ignored by the binder and then fails validation because `org_ids` is missing.

If any id is the system organization, the whole call is HTTP 403 `ADM_ORG-ERR-010` and nothing is deleted. Ids that are not rows do not fail the call. `data.deleted` is the number of rows removed.

```json
{"success": true, "code": "ADM_ORG-SUC-021", "data": {"deleted": 1}}
```

The delete cascades `organization_staff`. The transaction publishes `organizations.organization.deleted` for each removed organization and `users.user.organization_changed` or `users.bot.organization_changed` for each former member. A bind failure is `ADM_ORG-ERR-001`. A bad array is `VAL-ERR-001`.

## `PUT /api/admin/org/organization/:id/head`

Route permission: `organizations:change_head` or `users:transfer_root`. The system organization then requires `users:transfer_root`. Success HTTP 200 `ADM_ORG-SUC-038`.

```json
{"new_head_id": "44444444-4444-4444-8444-444444444444"}
```

`new_head_id` is required. The user must be a standard account that already has an `organization_staff` row for this organization.

The new head's `manager_user_id` is cleared. When there was a previous head, that head's other direct reports, and the previous head, are pointed at the new head. The organization `head_user_id` is updated. The call publishes `organizations.organization.head_changed` and the user manager changes. Setting the same head again returns success and does not write.

```json
{
  "success": true,
  "code": "ADM_ORG-SUC-038",
  "data": {
    "organization_id": "22222222-2222-4222-8222-222222222222",
    "head_user_id": "44444444-4444-4444-8444-444444444444",
    "head_username": "ada",
    "head_display_name": "Ada"
  }
}
```

`head_display_name` is the profile display name, or the username when that name is blank.

| Code | HTTP | When |
| --- | --- | --- |
| `ADM_ORG-ERR-001` | 400 | bad `:id` or a body the binder rejects |
| `VAL-ERR-001` | 400 | `new_head_id` missing or not a UUID |
| `ADM_ORG-ERR-008` | 401 | actor id missing |
| `ADM_ORG-ERR-012` | 404 | organization does not exist |
| `AZN-ERR-403` | 403 | missing `change_head`, or missing `users:transfer_root` on the system organization |
| `ADM_ORG-ERR-046` | 400 | candidate is missing, not standard, or not a member |
| `ADM_ORG-ERR-045` | 409 | blocked head leave |
| `ADM_ORG-ERR-033` | 409 | system organization would not have exactly one standard staff root |
| `SYS-ERR-500` | 500 | database or event failure; the transaction is rolled back |

## `GET /api/admin/org/organization/:id/staff`

Permission `adminOrg:organizations:read`. Success HTTP 200 `ADM_ORG-SUC-025`.

Query: `page`, `itemsPerPage`, `sortBy`, `sortDesc`, `search`. `page` and `itemsPerPage` are required (same rule as the organization list). `search` matches username, email, first name, and last name.

`sortBy`: `user_id`, `username`, `account_status`, `added_at`. Empty or unknown falls back to `username`. Direction is `ASC` or `DESC`, `NULLS LAST`. The script allows only the known keys.

An unknown organization id does not 404. The page is empty (`items: []`, `total: 0`). GET the organization to distinguish that from an organization with no staff.

```json
{
  "success": true,
  "code": "ADM_ORG-SUC-025",
  "data": {
    "items": [
      {
        "user_id": "44444444-4444-4444-8444-444444444444",
        "username": "ada",
        "first_name": "Ada",
        "last_name": "Lovelace",
        "account_status": "active",
        "email": "ada@example.com",
        "added_at": "2026-12-09T12:00:00Z",
        "added_by": "55555555-5555-4555-8555-555555555555",
        "is_org_head": true
      }
    ],
    "total": 1
  }
}
```

`is_org_head` is true when this organization `head_user_id` is that user. Bots have null profile names and email because those columns come from the standard profile. Position is not a staff column; it is a user-form answer.

## `POST /api/admin/org/organization/:id/staff`

Route permission: `organizations:manage_staff` or `organizations:manage_system`. See Permissions for the system organization and for moving a staff user out of the system organization. Success HTTP 200 `ADM_ORG-SUC-026`.

```json
{"userIds": ["44444444-4444-4444-8444-444444444444"], "replaceExisting": false}
```

`userIds` is required, at least one UUID. `replaceExisting` defaults to false. Duplicate ids are applied once. The script rejects snake_case `user_ids` and `replace_existing`.

One organization per account. Classification runs before any write, in this order:

1. Any bot in the batch: HTTP 400 `ADM_ORG-ERR-043`. Bot membership is derived from the accountable user.
2. Target is not the system organization, and a user is a protected account (account type `system`, or standard with `is_staff` and no manager): HTTP 400 `ADM_ORG-ERR-039`.
3. `replaceExisting` is false, and a user needs confirmation: HTTP 409 `ADM_ORG-ERR-041`. Nothing is written.

A user needs confirmation when they are not already in the target and either they belong to another organization, or `is_staff` would change (joining the system organization sets staff; joining a non-system organization clears staff). Already being in the target is not a conflict. The insert is `ON CONFLICT DO NOTHING`, so `data.added` counts new rows only.

```json
{
  "success": false,
  "code": "ADM_ORG-ERR-041",
  "meta": {
    "conflicts": [
      {
        "userId": "44444444-4444-4444-8444-444444444444",
        "username": "ada",
        "orgId": "66666666-6666-4666-8666-666666666666",
        "orgName": "South Office",
        "flagWillChange": true,
        "botCount": 2
      }
    ]
  }
}
```

`orgId` and `orgName` are empty strings when the user has no current organization and only the staff flag would change. `botCount` is how many bots name that user as accountable. Do not set `replaceExisting` to get past `ADM_ORG-ERR-043` or `ADM_ORG-ERR-039`. Those still fail.

`replaceExisting: true` deletes other `organization_staff` rows for each user, then inserts the target membership. If a leaving user heads an external organization that still has other standard members, the call is HTTP 409 `ADM_ORG-ERR-045` and nothing is written. If no other standard member remains, that head is cleared first.

Adding a standard user with no manager to the system organization: the first such user becomes the staff-tree root and is stored as the system organization head. Later ones are assigned that root as manager.

Success: `{"added": 1}`. The call publishes organization and manager changes for the user, reparented direct reports, and descendant bots, plus `organizations.organization.staff_removed` (when a move deletes the old row) and `organizations.organization.staff_added` when membership actually changes. L1 authz cache entries for the requested users are dropped after commit.

A bad `:id` or body is `ADM_ORG-ERR-001`. Validation is `VAL-ERR-001`. Unknown organization is `ADM_ORG-ERR-012`. Missing actor is `ADM_ORG-ERR-008`. A user id that is a UUID but not a user is not a dedicated code; the foreign key fails the transaction as `SYS-ERR-500`.

## `POST /api/admin/org/organization/:id/staff/remove`

Same route permission and system-organization rule as add. `replaceExisting` is not a field. Success HTTP 200 `ADM_ORG-SUC-027`.

```json
{"userIds": ["44444444-4444-4444-8444-444444444444"]}
```

Bots are `ADM_ORG-ERR-043`. On the system organization, a protected account is `ADM_ORG-ERR-039`. On a non-system organization, if a leaving user heads an external organization that still has other standard members outside the leaving set, the call is HTTP 409 `ADM_ORG-ERR-045`. If every other standard member is in the same leaving set, the head is cleared and the delete proceeds.

An empty id list after parsing is HTTP 400 `ADM_ORG-ERR-013`. The struct tag usually reports a bad element as `VAL-ERR-001` first. Users who are not members do not fail the call. `data.removed` is how many membership rows were deleted.

```json
{"success": true, "code": "ADM_ORG-SUC-027", "data": {"removed": 1}}
```

The call publishes the same account and staff diffs as add, for membership that actually changed, and drops L1 for each requested user.

## `GET /api/admin/org/organizations/history`

Permission `adminOrg:organizations:history:read`. Success HTTP 200 `ADM_ORG-SUC-035`. There is no export route.

Query (snake_case):

| Param | Rule |
| --- | --- |
| `org_id` | required UUID |
| `category` | optional `all`, `lifecycle`, `profile`, `head`, `staff`. Absent or `all` does not filter. |
| `actor_id` | optional UUID |
| `limit` | optional integer >= 1. Default 50. Values above 200 are clamped to 200. The script rejects anything outside 1..200. |
| `before_at` | RFC3339 or RFC3339Nano. Both cursor parts or neither. |
| `before_id` | UUID. Both cursor parts or neither. |

A bind failure is HTTP 400 `REQ-ERR-001` (this route only; the other ten use `ADM_ORG-ERR-001` for bind failures). A bad value, or a one-sided cursor, is HTTP 400 `VAL-ERR-001`.

The organization must exist in `app.organizations` or have at least one `app.org_history_events` row with `entity_type` `organization`. Otherwise HTTP 404 `ADM_ORG-ERR-012`. History of a deleted organization stays readable. `entity_exists` on each event is false after deletion.

Category filters:

| Category | `event_type` |
| --- | --- |
| `lifecycle` | `organizations.organization.created`, `organizations.organization.status_changed`, `organizations.organization.deleted` |
| `profile` | `organizations.organization.updated` |
| `head` | `organizations.organization.head_changed` |
| `staff` | `organizations.organization.staff_added`, `organizations.organization.staff_removed` |

Order is `occurred_at DESC`, `id DESC`. `actors` is loaded only on the first page (`before_at` empty) and is not narrowed by category or actor. An empty actor list is omitted. `next_cursor` is omitted when `has_more` is false. Pass `next_cursor.at` as `before_at` and `next_cursor.id` as `before_id` for the next page.

```json
{
  "success": true,
  "code": "ADM_ORG-SUC-035",
  "data": {
    "events": [
      {
        "id": "77777777-7777-4777-8777-777777777777",
        "event_type": "organizations.organization.head_changed",
        "operation": "update",
        "entity_type": "organization",
        "entity_id": "22222222-2222-4222-8222-222222222222",
        "entity_name": "North Office",
        "entity_exists": true,
        "occurred_at": "2026-12-09T12:00:00Z",
        "object_version": 4,
        "chain_id": "88888888-8888-4888-8888-888888888888",
        "chain_depth": 0,
        "automated": false,
        "actor": {
          "user_id": "55555555-5555-4555-8555-555555555555",
          "username": "admin",
          "account_type": "standard"
        },
        "changes": {"head_user_id": {"from": null, "to": "44444444-4444-4444-8444-444444444444"}},
        "meta": {}
      }
    ],
    "next_cursor": {"at": "2026-12-09T12:00:00Z", "id": "77777777-7777-4777-8777-777777777777"},
    "has_more": true,
    "actors": [
      {
        "user_id": "55555555-5555-4555-8555-555555555555",
        "username": "admin",
        "display_name": "Admin",
        "account_type": "standard"
      }
    ]
  }
}
```

`changes` and `meta` are objects, never JSON null. `events` is never null.

## Error codes

| Code | HTTP | When | What to do |
| --- | --- | --- | --- |
| `ADM_ORG-SUC-020` | 200 | Organization page | Read `data.organizations` and `data.total` |
| `ADM_ORG-SUC-021` | 200 | Organizations deleted | Read `data.deleted` |
| `ADM_ORG-SUC-022` | 200 | Organization created | Read `data.org_id`, then GET |
| `ADM_ORG-SUC-023` | 200 | Organization loaded | Read `data.organization`. Do not POST those keys |
| `ADM_ORG-SUC-024` | 200 | Organization updated | No `data`. GET to see the pin and answers |
| `ADM_ORG-SUC-025` | 200 | Staff page | Read `data.items` and `data.total` |
| `ADM_ORG-SUC-026` | 200 | Staff add finished | Read `data.added`. It can be 0 when every user was already a member |
| `ADM_ORG-SUC-027` | 200 | Staff remove finished | Read `data.removed` |
| `ADM_ORG-SUC-032` | 200 | Form context | Pick `regionId` and custom `answers` from here |
| `ADM_ORG-SUC-035` | 200 | History page | Follow `next_cursor` with both cursor query params |
| `ADM_ORG-SUC-038` | 200 | Head stored or already that head | Read `data.head_user_id` |
| `ADM_ORG-ERR-001` | 400 | Bind failure, or a path id that is not a UUID, on every route except history bind | Fix the body or the path id |
| `REQ-ERR-001` | 400 | History query bind failure | Fix the query string |
| `VAL-ERR-001` | 400 | Struct validation, email pattern, system-organization status or blank name, bad cursor | Read `meta.reason` when present (`region_not_found`) |
| `ADM_ORG-ERR-008` | 401 | Staff or head actor id missing | Re-authenticate |
| `ADM_ORG-ERR-010` | 403 | Delete set includes the system organization | Remove that id. Nothing was deleted |
| `ADM_ORG-ERR-011` | 409 | Organization name taken | Choose another `orgName` |
| `ADM_ORG-ERR-012` | 404 | Organization missing (GET, update, staff write, head, history with no row and no events) | Staff list does not use this code for a missing id |
| `ADM_ORG-ERR-013` | 400 | Staff remove parsed to zero ids | Send `userIds` |
| `ADM_ORG-ERR-014` | 400 | Form or required-core validation | Read `meta.reason` and `meta.field`. Fix `answers` or the camelCase core field |
| `ADM_ORG-ERR-019` | 409 | Form version transition refused | Read `meta.reason`. Send the active version id, or change region and let the server pick it |
| `ADM_ORG-ERR-033` | 409 | System organization head change would not leave one standard staff root | Pick a standard member and do not produce a second root |
| `ADM_ORG-ERR-039` | 400 | Protected account cannot join a non-system organization, or cannot leave the system organization | Do not retry with `replaceExisting` |
| `ADM_ORG-ERR-041` | 409 | Staff add needs confirmation | Inspect `meta.conflicts`. Resend with `replaceExisting: true` only when the move is intended |
| `ADM_ORG-ERR-043` | 400 | Bot in a staff add or remove | Change the accountable user's organization instead |
| `ADM_ORG-ERR-045` | 409 | External hierarchy head would leave while other standard members remain | Change the head first, or include the other standard members in the same leaving set |
| `ADM_ORG-ERR-046` | 400 | Head candidate is not a standard member of this organization | Add them as staff first. Bots and system accounts cannot be head |
| `AZN-ERR-403` | 403 | Missing permission | Read `meta.required`. Do not retry the same call with a different body |
| `AUT-ERR-401` | 401 | JWT missing or rejected | The wrapper re-auths once |
| `SYS-ERR-500` | 500 | Unexpected database or event failure | The write transaction is rolled back |

## Non-goals

This skill does not call:

- `GET/POST /api/admin/org/users`, `POST /users/delete`, `POST /users/transfer-root`, `POST /users/bulk`
- `GET/POST/PUT /api/admin/org/user` and `/user/:id/groups`
- `GET/POST/PUT /api/admin/org/bot`, bot notifications, and bot API keys
- `GET/POST /api/admin/org/groups`, `POST/PUT/DELETE /group`, members, and owner
- `GET /api/admin/org/users/history`, `/bots/history`, `/groups/history`
- `GET /api/admin/org/api-keys` and `/bot/self/keys`
- `AdminOrgMgmt` settings reads or updates
- any organization history export (none is registered)

Directory search, reference dictionaries, discussion, and `/api/fs` belong to `role-basic`. User and bot lifecycle belongs to `role-admin-org-users`. Settings and the remaining admin-org administration surface belong to `role-admin-org-admin`.
