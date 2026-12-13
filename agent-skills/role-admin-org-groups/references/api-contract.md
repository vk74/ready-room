# Organization groups API contract

<!--
version: 0.29.12
Short description: Endpoint contract for organization group list, editor, membership, ownership, candidate search, and group history.
File: api-contract.md
Last release: 0.29.12

Changes in v0.29.12:
- Member list is_staff and sortBy=is_staff read COALESCE(sp.is_staff, bp.is_staff). email, first_name, last_name, and middle_name come from users_standard_profiles and are JSON null for bots. is_staff is a boolean for standard, system, and bot members.

Changes in v0.29.7:
- Initial contract for the twelve group routes wrapped by role-admin-org-groups.
-->

Reference for `role-admin-org-groups`.

Install this skill for `role.adminOrg.groupOperator` (*Role Group Operators*), `role.adminOrg.auditor` (*Role Organization Management Auditors*), or `role.adminOrg.admin` (*Role Organization Management Administrators*). The auditor can call the read routes only. The group operator can mutate non-system groups. The organization administrator can also mutate system groups, subject to the `sysadmins` membership guard below.

All routes are under `/api/admin` and require:

```http
Authorization: Bearer <JWT>
```

The scripts obtain the JWT through `role-request.sh`. A `401` or `AUT-ERR-401` is retried once after re-auth. Do not call `curl` against `/api/*` yourself.

## Envelope

Success with a payload:

```json
{"success": true, "code": "ADM_ORG-SUC-013", "data": {}}
```

Success that omits `data` (update, single delete, owner change). `data` is left out when the handler passes nil:

```json
{"success": true, "code": "ADM_ORG-SUC-007"}
```

Failure:

```json
{"success": false, "code": "VAL-ERR-001"}
```

Permission failure:

```json
{"success": false, "code": "AZN-ERR-403", "meta": {"required": "adminOrg:groups:manage_system"}}
```

Request bodies are snake_case. Group-list and member-list query names are camelCase. History query names are snake_case. Response fields are snake_case. Do not send list or read keys back as the update body.

Every JSON body must send `Content-Type: application/json`. The scripts pipe the body with `--data-binary @-`.

## Permissions

Stored grants use a scope suffix. The route and the handler check the base (`adminOrg:groups:read`), and the seed satisfies that check with the `:all` key (`adminOrg:groups:read:all`).

| Route | Route gate | Handler gate |
| --- | --- | --- |
| `GET /groups`, `GET /group/:id`, `GET /group/:id/members`, `GET /group/search-users` | `adminOrg:groups:read` | same |
| `GET /groups/history` | `adminOrg:groups:history:read` | same |
| `POST /group` | `adminOrg:groups:create` | same |
| `PUT /group/:id` | `adminOrg:groups:update` or `adminOrg:groups:manage_system` | regular: `update`; system: `manage_system` |
| `DELETE /group/:id`, `POST /groups/delete` | `adminOrg:groups:delete` | same, then system rows are forbidden |
| `POST /group/:id/members`, `POST /group/:id/members/delete` | `adminOrg:groups:manage_members` or `adminOrg:users:manage_roles` | regular: `manage_members`; system: `manage_roles` |
| `PUT /group/:id/owner` | `adminOrg:groups:change_owner` or `adminOrg:groups:manage_system` | regular: `change_owner`; system: `manage_system` |

A failed `Require` sets `meta.required` to that one base. A failed `RequireAny` sets `meta.required` to the comma-joined bases, for example `adminOrg:groups:update,adminOrg:groups:manage_system`. A request that passes `RequireAny` and then fails the handler gate sets `meta.required` to the one base the group kind needs. An inactive principal is HTTP 403 `AZN-ERR-403` with no `meta.required`. A missing principal during resolve is HTTP 404 `USR-ERR-404`.

`role.adminOrg.groupOperator` holds read, history read, create, update, delete, manage_members, and change_owner. It does not hold `adminOrg:groups:manage_system` or `adminOrg:users:manage_roles`.

`role.adminOrg.auditor` holds read and history read for groups, and no group write.

`role.adminOrg.admin` holds every `adminOrg` permission, including `manage_system` and `users:manage_roles`.

## System groups and sysadmins

`is_system: true` marks a system group. Role groups (`role.*`) and `sysadmins` are system groups. Create always leaves `is_system` false. No wrapped route sets it.

`sysadmins` is the group whose `group_name` is `sysadmins`. Update, member add, member remove, and owner change use this guard when the loaded group is `sysadmins`:

- The actor must have an active membership (`group_members.is_active`) in the group named `sysadmins`.
- That group must itself have `group_status` `active`.
- Otherwise the response is HTTP 403 `ADM_ORG-ERR-037`.

On member add, member remove, and owner change the guard runs before the permission check. A missing id is not `sysadmins`, so those handlers continue and return `ADM_ORG-ERR-002` when they load the row. On update the row is loaded first, so a missing group is `ADM_ORG-ERR-002` and the guard runs only after a `sysadmins` row is found, still before the permission check. Member list and candidate search do not use this guard.

Deleting a system group is HTTP 403 `ADM_ORG-ERR-004`. Bulk delete counts system ids first and rejects the whole batch, deleting nothing, when that count is greater than zero.

## Active-users setting

Section `AdminOrgMgmt`, key `add.only.active.users.to.groups`, not public. The seeded `value` is false. The catalog `default_value` is true. The handler applies the check only when the stored value is boolean true.

When that is true:

- Member add loads each listed user and returns HTTP 400 `ADM_ORG-ERR-009` if any `account_status` is not `active`.
- Regular-group owner change returns `ADM_ORG-ERR-009` when the new owner's `account_status` is not `active`.

System-group owner validation always requires `account_status` `active`, independent of this setting. This skill does not read or write the setting.

## `GET /api/admin/org/groups`

Permission `adminOrg:groups:read:all`. Success HTTP 200 `ADM_ORG-SUC-013`.

Query:

| Name | Rule |
| --- | --- |
| `page` | Optional integer >= 1. Omitted or 0 becomes 1. |
| `itemsPerPage` | Optional integer 1..100. Omitted or 0 becomes 25. Above 100 is `VAL-ERR-001`. |
| `sortBy` | Optional. See the order table. |
| `sortDesc` | Optional boolean. True selects `DESC`, otherwise `ASC`. |
| `search` | Optional. No minimum length. A non-empty value is a case-insensitive substring of `group_name` or `display_name`. |
| `status` | Optional, repeatable. Each value must be `active`, `disabled`, or `archived`. Unknown values fail validation (`VAL-ERR-001`) because the query tag is `oneof`. The handler also drops duplicates. |

`sortBy` order expression:

| `sortBy` | SQL |
| --- | --- |
| `group_id` | `g.group_id` |
| `group_name`, `display_name` | `COALESCE(g.display_name, g.group_name)` |
| `group_status` | `g.group_status` |
| `is_system` | `g.is_system` |
| `owner_username` | `u.username` |
| `member_count` | active-member count |
| `created_at`, empty, or any other value | `g.group_created_at` |

`data`:

```json
{
  "groups": [
    {
      "group_id": "11111111-1111-4111-8111-111111111111",
      "group_name": "desk.west",
      "display_name": null,
      "group_status": "active",
      "is_system": false,
      "owner_username": "a.ivanova",
      "member_count": 3,
      "created_at": "2026-12-09T12:00:00Z"
    }
  ],
  "total": 1
}
```

`groups` is `[]` when nothing matches, never JSON null. `member_count` counts `group_members` rows with `is_active` true. `display_name` and `owner_username` are JSON null when unset. `created_at` is the `group_created_at` column. The list does not include `group_owner`, `group_description`, or `group_email`.

A bind failure is HTTP 400 `ADM_ORG-ERR-001`. A validation failure is HTTP 400 `VAL-ERR-001`.

## `GET /api/admin/org/group/<group_uuid>`

Permission `adminOrg:groups:read:all`. Success HTTP 200 `ADM_ORG-SUC-010`.

A non-UUID path id is HTTP 400 `ADM_ORG-ERR-001`. A missing group is HTTP 404 `ADM_ORG-ERR-002`.

`data` uses `group_created_at`, not the list key `created_at`:

```json
{
  "group_id": "11111111-1111-4111-8111-111111111111",
  "group_name": "desk.west",
  "group_status": "active",
  "is_system": false,
  "group_owner": "22222222-2222-4222-8222-222222222222",
  "owner_username": "a.ivanova",
  "group_created_at": "2026-12-09T12:00:00Z",
  "group_description": "",
  "group_email": ""
}
```

`group_description` and `group_email` are `""` when the columns are null. `owner_username` is JSON null when the owner row has no username. `display_name`, `max_members`, and `member_count` are not on this payload.

## `POST /api/admin/org/group`

Permission `adminOrg:groups:create:all`. Success HTTP 200 `ADM_ORG-SUC-019`.

```json
{
  "group_name": "desk.west",
  "group_status": "active",
  "group_description": "West desk",
  "group_email": "desk-west@example.com"
}
```

| Field | Rule |
| --- | --- |
| `group_name` | Required string. Trimmed. Length in runes must fall in the public DataValidation bounds. |
| `group_status` | Required. `active`, `disabled`, or `archived`. |
| `group_description` | Optional string. At most 2000 runes. Omitted is stored as empty. |
| `group_email` | Optional string. Trimmed. Blank is stored as null. Column limit 255. Unique across groups. |
| `group_owner` | Accepted by the decoder and not read. The owner and `group_created_by` are the caller. Omit it. A value that is not a UUID fails decoding of the whole body (`ADM_ORG-ERR-001`). |

The insert does not add a `group_members` row for the owner. `is_system` stays false. `display_name` and `max_members` stay null.

Name bounds come from public settings `Application.System.DataValidation`:

| Key | Seeded value | Catalog default | Schema |
| --- | --- | --- | --- |
| `wellKnownFields.groupName.minLength` | 1 | 1 | integer 1..5 |
| `wellKnownFields.groupName.maxLength` | 30 | 30 | integer 5..50 |

If public settings cannot be loaded, the handler uses 2 and 100. The column is `VARCHAR(100)`. A name outside the active bounds is HTTP 400 `VAL-ERR-001`. A description over 2000 runes is `VAL-ERR-001`. A missing name or status, or a status outside the three values, is `VAL-ERR-001`. A bind failure is `ADM_ORG-ERR-001`. A second group with the same trimmed name is HTTP 409 `ADM_ORG-ERR-003`. A duplicate email hits `unique_group_email` and is returned as HTTP 500 `SYS-ERR-500`. The handler does not validate email format.

Success `data`:

```json
{"group_id": "11111111-1111-4111-8111-111111111111"}
```

The transaction publishes `groups.group.created`.

## `PUT /api/admin/org/group/<group_uuid>`

Route permission `adminOrg:groups:update:all` or `adminOrg:groups:manage_system:all`. Success HTTP 200 `ADM_ORG-SUC-007`. `data` is omitted.

Every field is optional. Omitted and JSON null leave the column unchanged (`COALESCE`). An empty object still sets `group_modified_at` and `group_modified_by`. It does not publish `groups.group.updated` or `groups.group.status_changed` when name, description, email, status, display name, and max members are unchanged.

```json
{"group_status": "disabled", "group_email": ""}
```

| Field | Rule |
| --- | --- |
| `group_name` | Optional string. Trimmed. Same rune bounds as create. A rename that matches another group is HTTP 409 `ADM_ORG-ERR-003`. |
| `group_status` | Optional. `active`, `disabled`, or `archived`. |
| `group_description` | Optional string, at most 2000 runes. `""` stores an empty description. |
| `group_email` | Optional string. `""` or whitespace clears the email to null. A non-blank value is trimmed and stored. |

Other keys, including `group_owner`, `display_name`, `max_members`, and `is_system`, are ignored. Change the owner with `PUT /group/<id>/owner`.

Order of checks after a valid body:

1. The caller must be a user id, or HTTP 401 `ADM_ORG-ERR-008`.
2. The group must exist, or HTTP 404 `ADM_ORG-ERR-002`.
3. When the group is `sysadmins`, the caller must pass the sysadmins guard, or HTTP 403 `ADM_ORG-ERR-037`.
4. A system group requires `adminOrg:groups:manage_system`. A regular group requires `adminOrg:groups:update`. The missing base is HTTP 403 `AZN-ERR-403`.
5. A system group whose name or status would change is HTTP 403 `ADM_ORG-ERR-004`. Description and email may still change.

A status change drops the authz cache for every membership row of the group after commit. A profile change publishes `groups.group.updated`. A status change publishes `groups.group.status_changed`. Each published event bumps `object_version`.

A non-UUID path id or a bind failure is HTTP 400 `ADM_ORG-ERR-001`. A bad status or an out-of-range name or description is HTTP 400 `VAL-ERR-001`.

## `DELETE /api/admin/org/group/<group_uuid>`

Permission `adminOrg:groups:delete:all`. Success HTTP 200 `ADM_ORG-SUC-011`. `data` is omitted.

A non-UUID path id is HTTP 400 `ADM_ORG-ERR-001`. A missing group is HTTP 404 `ADM_ORG-ERR-002`. A system group is HTTP 403 `ADM_ORG-ERR-004`.

The transaction publishes `groups.group.deleted` and `removed_from_group` for each active member, then deletes the group. Membership rows cascade. Former members' authz cache entries are dropped after commit.

## `POST /api/admin/org/groups/delete`

Permission `adminOrg:groups:delete:all`. Success HTTP 200 `ADM_ORG-SUC-009`.

```json
{"group_ids": ["11111111-1111-4111-8111-111111111111"]}
```

`group_ids` is required, at least one UUID. The request struct has no upper bound. The script sends each UUID once, lowercased, in first-seen order.

If any listed id is a system group, the response is HTTP 403 `ADM_ORG-ERR-004` and the transaction rolls back. An id that is not a group is skipped. `data.deleted` is how many rows the `DELETE ... RETURNING` removed. Zero is a success when every id was missing and none was a system group.

```json
{"deleted": 1}
```

For each deleted group the transaction publishes `groups.group.deleted` and `removed_from_group` for each active member. A bind failure is HTTP 400 `ADM_ORG-ERR-001`. A missing array, an empty array, or a non-UUID element is HTTP 400 `VAL-ERR-001`.

## `GET /api/admin/org/group/<group_uuid>/members`

Permission `adminOrg:groups:read:all`. Success HTTP 200 `ADM_ORG-SUC-014`.

The handler does not check that the group exists. An unknown UUID returns an empty page and `total` 0.

Query: `page`, `itemsPerPage`, `sortBy`, `sortDesc`, `search`. Page omitted or 0 becomes 1. `itemsPerPage` omitted or 0 becomes 25. `itemsPerPage` above 100 is `VAL-ERR-001`. There is no search minimum. A non-empty `search` matches `username`, `email`, `first_name`, or `last_name` (not `middle_name`).

| `sortBy` | Column |
| --- | --- |
| omitted or `username` | `u.username` |
| `email` | `sp.email` |
| `first_name` | `sp.first_name` |
| `last_name` | `sp.last_name` |
| `account_type` | `u.account_type` |
| `is_staff` | `COALESCE(sp.is_staff, bp.is_staff)` |
| `account_status` | `u.account_status` |
| any other value | `u.username` |

Order is `ASC` unless `sortDesc` is true, and nulls are last. Only `group_members.is_active` true rows are listed.

`data` uses `members`, not `items`:

```json
{
  "members": [
    {
      "user_id": "22222222-2222-4222-8222-222222222222",
      "username": "a.ivanova",
      "email": "a.ivanova@example.com",
      "first_name": "Anna",
      "last_name": "Ivanova",
      "middle_name": null,
      "account_status": "active",
      "account_type": "standard",
      "is_staff": true
    }
  ],
  "total": 1
}
```

`members` is `[]` when the page is empty. `email`, `first_name`, `last_name`, and `middle_name` come from `users_standard_profiles` and are JSON null for a bot member. `is_staff` comes from `COALESCE(sp.is_staff, bp.is_staff)` and is a boolean for standard, system, and bot members. A non-UUID path id or a bind failure is HTTP 400 `ADM_ORG-ERR-001`.

## `POST /api/admin/org/group/<group_uuid>/members`

Route permission `adminOrg:groups:manage_members:all` or `adminOrg:users:manage_roles:all`. Success HTTP 200 `ADM_ORG-SUC-015`.

```json
{"user_ids": ["22222222-2222-4222-8222-222222222222"]}
```

`user_ids` is required, at least one UUID. The script deduplicates before send.

Order of checks:

1. Non-UUID path id, bind failure: HTTP 400 `ADM_ORG-ERR-001`. Empty or invalid `user_ids`: HTTP 400 `VAL-ERR-001`.
2. Missing actor: HTTP 401 `ADM_ORG-ERR-008`.
3. `sysadmins` group and a caller who is not an active sysadmins member: HTTP 403 `ADM_ORG-ERR-037`.
4. Missing group: HTTP 404 `ADM_ORG-ERR-002`.
5. System group without `adminOrg:users:manage_roles`, or regular group without `adminOrg:groups:manage_members`: HTTP 403 `AZN-ERR-403`.
6. When the active-users setting is boolean true, a listed user who is not `active`: HTTP 400 `ADM_ORG-ERR-009`.
7. Insert `group_members` with `ON CONFLICT DO NOTHING`. The unique key is `(group_id, user_id, is_active)`. An existing active row is skipped. `data.added` is the number of inserted rows.
8. At `max_members`, the insert raises the active-members check and the response is HTTP 400 `ADM_ORG-ERR-018`.

```json
{"added": 1}
```

Inserted users publish `groups.group.members_added` and one `added_to_group` each. Their authz cache entries are dropped after commit. `role.users.registered` is not specially blocked on add. It is a system group, so the add still requires `adminOrg:users:manage_roles`.

## `POST /api/admin/org/group/<group_uuid>/members/delete`

Same route permission as member add. Success HTTP 200 `ADM_ORG-SUC-006`.

```json
{"user_ids": ["22222222-2222-4222-8222-222222222222"]}
```

Checks 1 through 5 match member add, except the group row is loaded inside the transaction (name, `is_system`, `group_owner`) and a missing group is `ADM_ORG-ERR-002` there.

Then:

- `group_name` `role.users.registered`: HTTP 403 `ADM_ORG-ERR-004`. No rows are removed.
- When the group is regular, or the group name is `sysadmins`, any `user_ids` entry equal to `group_owner` is HTTP 403 `ADM_ORG-ERR-004`. No rows are removed.
- Other system groups do not protect the owner. The owner can be removed and remains the owner.

```json
{"removed": 1}
```

`removed` counts every deleted membership row, including inactive rows. `groups.group.members_removed` and `removed_from_group` are published only for rows that were active. Cache entries for every deleted row are dropped after commit. An id that was not a member does not increase `removed` and does not fail the call.

## `PUT /api/admin/org/group/<group_uuid>/owner`

Route permission `adminOrg:groups:change_owner:all` or `adminOrg:groups:manage_system:all`. Success HTTP 200 `ADM_ORG-SUC-008`. `data` is omitted.

```json
{"new_owner_id": "22222222-2222-4222-8222-222222222222"}
```

`new_owner_id` is a required UUID. A non-UUID path id, a bind failure, or a bot chosen as the owner of a regular group is HTTP 400 `ADM_ORG-ERR-001`. A failed struct validation is HTTP 400 `VAL-ERR-001`.

Order of checks:

1. `sysadmins` guard: HTTP 403 `ADM_ORG-ERR-037` when the caller is not an active member of the active `sysadmins` group.
2. Missing group: HTTP 404 `ADM_ORG-ERR-002`.
3. System group without `manage_system`, or regular group without `change_owner`: HTTP 403 `AZN-ERR-403`.
4. Regular group: the new owner must exist (`ADM_ORG-ERR-005` when missing). A bot is `ADM_ORG-ERR-001`. A system account is allowed by this branch. When the active-users setting is boolean true, a non-active account is `ADM_ORG-ERR-009`.
5. System group: the candidate must be `account_type` `standard`, `account_status` `active`, and `is_staff` true. For `sysadmins` the candidate must also have an active membership in that group. Otherwise HTTP 400 `ADM_ORG-ERR-047`.

The update sets `group_owner`. It publishes `groups.group.owner_changed` when the owner changes. A regular group then inserts a membership with `ON CONFLICT (group_id, user_id, is_active) DO NOTHING` and, when a row is inserted, publishes `groups.group.members_added` and `added_to_group`. That insert can return `ADM_ORG-ERR-018`. A system group does not insert a membership row and does not drop the new owner's authz cache for this call. A regular-group owner change drops the new owner's cache after commit.

## `GET /api/admin/org/group/search-users`

Permission `adminOrg:groups:read:all`. Success HTTP 200 `ADM_ORG-SUC-016`.

| Name | Rule |
| --- | --- |
| `search` | Required, at least 2 characters. Case-insensitive substring of `username` or standard/system `email`. |
| `limit` | Optional integer 1..50. Omitted or 0 becomes 10. Above 50 is `VAL-ERR-001`. |

The script trims the query, then requires 2 characters, and sends `limit` only when the caller passed `--limit`.

Accounts are `standard` or `system` only. Bots are excluded. Status and staff are not filters. Order is `username` ascending.

`data` is the array itself, not an object:

```json
[
  {
    "user_id": "22222222-2222-4222-8222-222222222222",
    "username": "a.ivanova",
    "email": "a.ivanova@example.com"
  }
]
```

An empty match is `[]`. A bind failure is HTTP 400 `ADM_ORG-ERR-001`. A short `search` or an out-of-range `limit` is HTTP 400 `VAL-ERR-001`. `username` and `email` are JSON null when the columns are null.

## `GET /api/admin/org/groups/history`

Permission `adminOrg:groups:history:read:all`. Success HTTP 200 `ADM_ORG-SUC-034`.

There is no export route.

| Name | Rule |
| --- | --- |
| `group_id` | Required UUID. |
| `category` | Optional. `all`, `lifecycle`, `profile`, `owner`, or `members`. Empty and `all` do not filter. |
| `actor_id` | Optional UUID. |
| `search` | Optional, at most 120 characters after trim. Accepted and not applied to the query. |
| `limit` | Optional integer >= 1. Omitted or 0 becomes 50. Values above 200 are clamped to 200. |
| `before_at` | Keyset timestamp. RFC3339 or RFC3339Nano. Must be paired with `before_id`. |
| `before_id` | Keyset event UUID. Must be paired with `before_at`. |

A one-sided cursor is HTTP 400 `VAL-ERR-001`. A bind failure is HTTP 400 `REQ-ERR-001` (this route only; the other group routes use `ADM_ORG-ERR-001` for bind failures). A bad UUID, category, or overlong search is HTTP 400 `VAL-ERR-001`.

The group is found when `app.groups` still has the id or `app.org_history_events` has a `group` row for it. Otherwise HTTP 404 `ADM_ORG-ERR-002`. History of a deleted group stays readable. `entity_exists` on each event is false when the live row is gone.

Category event types:

| Category | `event_type` |
| --- | --- |
| `lifecycle` | `groups.group.created`, `groups.group.status_changed`, `groups.group.deleted` |
| `profile` | `groups.group.updated` |
| `owner` | `groups.group.owner_changed` |
| `members` | `groups.group.members_added`, `groups.group.members_removed` |

`operation` is `create` for `groups.group.created`, `delete` for `groups.group.deleted`, and `update` for status, profile, owner, and membership events. `changes` carries the field diff for `groups.group.updated`, `groups.group.status_changed`, and `groups.group.owner_changed`. Create, delete, and membership events store `changes` as `{}`. Membership ids are in `meta.members_diff` (`added` or `removed`). `meta` also carries `is_system` and `member_count`. Create stores `meta.initial_snapshot`. Delete stores `meta.final_snapshot`.

Deleting a group publishes `groups.group.deleted` (lifecycle), not a members event. Each active member also publishes `users.user.removed_from_group` or `users.bot.removed_from_group` on the account history feed, which this route does not return.

Pages are newest first. `data.events` is an array, never JSON null. `data.has_more` is true when another page exists. `data.next_cursor` is `{ "at", "id" }` of the last event on the page, omitted when there is no further page. Pass `at` back as `before_at` and `id` as `before_id`. `at` is UTC RFC3339Nano. `data.actors` is an array on the first page (no `before_at`) and omitted on later pages. `changes` and `meta` are objects, never JSON null.

```json
{
  "events": [
    {
      "id": "44444444-4444-4444-8444-444444444444",
      "event_type": "groups.group.members_added",
      "operation": "update",
      "entity_type": "group",
      "entity_id": "11111111-1111-4111-8111-111111111111",
      "entity_exists": true,
      "occurred_at": "2026-12-09T12:00:00Z",
      "object_version": 2,
      "chain_id": "55555555-5555-4555-8555-555555555555",
      "chain_depth": 0,
      "automated": false,
      "changes": {},
      "meta": {
        "is_system": false,
        "member_count": 3,
        "members_diff": {"added": ["22222222-2222-4222-8222-222222222222"]}
      }
    }
  ],
  "next_cursor": {"at": "2026-12-09T12:00:00Z", "id": "44444444-4444-4444-8444-444444444444"},
  "has_more": true,
  "actors": [
    {
      "user_id": "22222222-2222-4222-8222-222222222222",
      "username": "a.ivanova",
      "display_name": "Anna Ivanova",
      "account_type": "standard"
    }
  ]
}
```

`operation`, `entity_name`, `entity_display_name`, `cause_event_id`, `trace_id`, and `actor` follow the stored event. `actor` is omitted when the event has no actor user id. Snapshot fields on `actor` (`snapshot_username`, `snapshot_display_name`, `snapshot_account_type`) are present when the event meta has `actor_snapshot`.

## Error codes

| Code | HTTP | When | What to do |
| --- | --- | --- | --- |
| `ADM_ORG-SUC-013` | 200 | Group list | Read `data.groups` and `data.total` |
| `ADM_ORG-SUC-010` | 200 | Group read | Read `data.group_owner` and `data.is_system` before a write |
| `ADM_ORG-SUC-019` | 200 | Group created | Read `data.group_id` |
| `ADM_ORG-SUC-007` | 200 | Group updated | No `data` |
| `ADM_ORG-SUC-011` | 200 | One group deleted | No `data` |
| `ADM_ORG-SUC-009` | 200 | Bulk delete | Read `data.deleted` |
| `ADM_ORG-SUC-014` | 200 | Members page | Read `data.members` and `data.total` |
| `ADM_ORG-SUC-015` | 200 | Members added | Read `data.added` |
| `ADM_ORG-SUC-006` | 200 | Members removed | Read `data.removed` |
| `ADM_ORG-SUC-008` | 200 | Owner changed | No `data` |
| `ADM_ORG-SUC-016` | 200 | Candidate search | `data` is an array |
| `ADM_ORG-SUC-034` | 200 | Group history | Read `data.events`, `data.next_cursor`, `data.actors` |
| `ADM_ORG-ERR-001` | 400 | Bad path id, bind failure, or a bot as a regular-group owner | Fix the UUID or the JSON body |
| `ADM_ORG-ERR-002` | 404 | Group missing, or history id in neither the table nor group history | Confirm the id with the list or the read |
| `ADM_ORG-ERR-003` | 409 | `group_name` already exists | Choose another name |
| `ADM_ORG-ERR-004` | 403 | System delete, system name or status change, `role.users.registered` member removal, or protected owner removal | Do not retry the same ids |
| `ADM_ORG-ERR-005` | 404 | Owner candidate user does not exist | Search again |
| `ADM_ORG-ERR-008` | 401 | Actor user id missing on a mutating call | Re-authenticate |
| `ADM_ORG-ERR-009` | 400 | Active-users setting rejected a non-active account | Choose an active account, or change the setting in `role-admin-org-admin` |
| `ADM_ORG-ERR-018` | 400 | Active-member cap reached | Remove a member or raise `max_members` outside this skill |
| `ADM_ORG-ERR-037` | 403 | Caller is not an active member of the active `sysadmins` group | Do not mutate `sysadmins` with this bot |
| `ADM_ORG-ERR-047` | 400 | System-group owner is not an active standard staff user, or not an active `sysadmins` member | Choose another candidate |
| `VAL-ERR-001` | 400 | Struct validation, name or description length, or a one-sided history cursor | Fix the field named by the script or the body |
| `REQ-ERR-001` | 400 | History query could not be bound | Fix the query string |
| `AZN-ERR-403` | 403 | Missing permission, or the principal is inactive | Read `meta.required` when it is present |
| `AUT-ERR-401` | 401 | Missing or rejected JWT | The wrapper re-authenticates once |
| `USR-ERR-404` | 404 | Principal no longer resolves | Stop and report the account |
| `SYS-ERR-500` | 500 | Database or unexpected failure, including a duplicate `group_email` | Do not assume the write committed |
| `RTE-ERR-429` | 429 | Rate limit | The wrapper retries when `meta.retryAfter` is within its wait |

## Non-goals

These routes exist on the organization admin API and are not called by this skill:

- `GET /api/admin/org/users`, `POST /api/admin/org/users/delete`, `POST /api/admin/org/users/bulk`, `POST /api/admin/org/users/transfer-root`
- `POST /api/admin/org/user`, `GET` and `PUT /api/admin/org/user/<id>`, `GET /api/admin/org/user/<id>/groups`, `POST /api/admin/org/user/<id>/groups`, `POST /api/admin/org/user/<id>/groups/remove`
- `GET /api/admin/org/users/history`, bot routes, bot notification routes, and bot API key routes
- `GET /api/admin/org/organizations`, organization editor, staff, head, and `GET /api/admin/org/organizations/history`
- `GET /api/admin/org/user-form`, `GET /api/admin/org/bot-form`, `GET /api/admin/org/organization-forms`
- Organization settings, including `AdminOrgMgmt.add.only.active.users.to.groups`
- Any history export. Group history has no CSV or JSON download route.
- `display_name` and `max_members` writes. They are not fields of create or update.
- The directory user search in `role-basic`. Candidate search here is only `GET /api/admin/org/group/search-users`.
