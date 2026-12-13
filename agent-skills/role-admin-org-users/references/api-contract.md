# API contract — role-admin-org-users

<!--
version: 0.29.12
Short description: User and bot admin contract for list, editor, bulk edit, password reset, memberships, and history.
File: api-contract.md
Last release: 0.29.12

Changes in v0.29.12:
- Bot get, create, and update include is_staff. true outside the system organization is ADM_ORG-ERR-048.
- Users-list is_staff, sortBy=is_staff, and --staff yes|no read COALESCE(sp.is_staff, bp.is_staff). Staff bots match --staff yes; non-staff bots match --staff no.
- Bot history organization category includes users.bot.organization_changed and users.bot.staff_changed.

Changes in v0.29.7:
- Initial contract for the 18 user and bot routes wrapped by role-admin-org-users.
- Documents snake_case bodies, the replaceExisting and newPassword camelCase exceptions, nullable JSON, and privilege guards.
-->

Reference for `role-admin-org-users`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

JWT is acquired via `POST /api/auth/bot/token` (see `role-basic`). A missing or stale token is `401` `AUT-ERR-401`. The wrapper re-authenticates once.

## Response envelope

Success (`200`):

```json
{
  "success": true,
  "code": "ADM_ORG-SUC-017",
  "data": {}
}
```

`data` is omitted when the handler passes nil (`ADM_ORG-SUC-002`, `ADM_ORG-SUC-029`, `PWD-SUC-001`).

Failure:

```json
{
  "success": false,
  "code": "AZN-ERR-403",
  "meta": { "required": "adminOrg:users:update" }
}
```

`meta` is omitted when the handler does not set it.

## Field naming

- User and bot JSON bodies are snake_case.
- Exceptions: `UpdateUserRequest.replaceExisting` (camelCase boolean) and `POST /api/core/users/admin-change-password` (`uuid`, `newPassword`).
- Users-list and user-group-list query parameters are camelCase (`page`, `itemsPerPage`, `sortBy`, `sortDesc`, `search`, `status`, `staff`).
- History query parameters are snake_case (`user_id`, `bot_id`, `category`, `actor_id`, `limit`, `before_at`, `before_id`).
- Response entities are snake_case. `ADM_ORG-ERR-041` `meta.conflicts[]` uses camelCase keys (`userId`, `username`, `orgId`, `orgName`, `flagWillChange`, `botCount`).

## Permissions

Route middleware calls `ResolveScope` on the base (no `:all`). A stored key `adminOrg:users:read:all` satisfies base `adminOrg:users:read`. `adminOrg:bots:create` is stored without a scope suffix and satisfies base `adminOrg:bots:create`.

`AZN-ERR-403` from a single `Require` or from a handler guard sets `meta.required` to one base. `RequireAny` with no match sets `meta.required` to the bases joined by commas.

| Role | Stored keys this skill uses |
| --- | --- |
| `role.adminOrg.userHelpdesk` | `adminOrg:module:access`, `adminOrg:users:read:all`, `adminOrg:users:history:read:all`, `adminOrg:users:reset_password:all`, `adminOrg:users:manage_status:all`, `adminOrg:bots:read:all`, `adminOrg:bots:history:read:all`, `adminOrg:bots:manage_status:all` |
| `role.adminOrg.userAdmin` | helpdesk keys plus `adminOrg:users:create:all`, `adminOrg:users:update:all`, `adminOrg:users:delete:all`, `adminOrg:users:manage_groups:all`, `adminOrg:bots:create`, `adminOrg:bots:update:all`, `adminOrg:bots:delete:all` |
| `role.adminOrg.auditor` | `adminOrg:module:access`, `adminOrg:users:read:all`, `adminOrg:users:history:read:all`, `adminOrg:bots:read:all`, `adminOrg:bots:history:read:all` (also groups, organizations, settings, and API-key reads, which this skill does not call) |
| `role.adminOrg.admin` | every `adminOrg` permission, including `adminOrg:users:manage_roles:all` |

Field guards (after the route allows the call):

- A non-status user field requires `adminOrg:users:update`. Status or `expires_at` requires `adminOrg:users:update` or `adminOrg:users:manage_status`.
- A non-status bot field requires `adminOrg:bots:update`. Status or `expires_at` requires `adminOrg:bots:update` or `adminOrg:bots:manage_status`.
- Delete of a standard row requires `adminOrg:users:delete`. Delete of a bot row requires `adminOrg:bots:delete`. Standard is checked first.
- A system group requires `adminOrg:users:manage_roles`. A regular group requires `adminOrg:users:manage_groups`. System is checked first.
- Membership of the `sysadmins` group also requires the actor to be in `sysadmins` (`ADM_ORG-ERR-037`).
- Any update of a system account requires the actor to be in `sysadmins` (`ADM_ORG-ERR-038`). Renaming a system account is `ADM_ORG-ERR-007` even for a sysadmin. Deleting a system account is `ADM_ORG-ERR-007` for every actor.

## Nullable JSON

`manager_user_id` and `organization_id` on user update, and those fields plus `expires_at` on bulk, use a three-way JSON value: omitted means not set, `null` means clear, a value means set.

`expires_at` on single-user and single-bot update uses the same three-way rule by testing whether the key is present. JSON `null` writes NULL. Omitting the key leaves the column unchanged. A system account rejects a present `expires_at` with `VAL-ERR-001`.

Bulk commands `manager`, `organization`, and `expiration` require the matching key to be present (`null` or a value). Absence is `VAL-ERR-001`.

## Shared error codes

| Code | HTTP | When |
| --- | --- | --- |
| `AUT-ERR-401` | 401 | Missing actor or rejected token. Re-auth. |
| `AZN-ERR-403` | 403 | Missing permission. Read `meta.required`. On a bulk row it is `errors[].code` and the HTTP status stays 200. |
| `VAL-ERR-001` | 400 | Struct validation, password policy, empty email, bad history cursor, or a present `expires_at` on a system account. |
| `VAL-ERR-400` | 400 | Password route bind or validate failure (`uuid` not a UUID, or `newPassword` empty). |
| `ADM_ORG-ERR-001` | 400 | Bind failure, bad path UUID, or an empty bot update. |
| `REQ-ERR-001` | 400 | History query bind failure. |
| `SYS-ERR-500` | 500 | Unexpected database or internal failure. |
| `RTE-ERR-429` | 429 | Bcrypt busy. `meta.retryAfter` is `2`. The wrapper retries when that wait is within `MAX_RETRY_AFTER`. |
| `USR-ERR-404` | 404 | Password target does not exist, or the standard profile row is missing. |

`ADM_ORG-ERR-*` codes used by these routes:

| Code | Meaning |
| --- | --- |
| `ADM_ORG-ERR-002` | Bulk group id is not a group (whole request). |
| `ADM_ORG-ERR-004` | Cannot remove `role.users.registered`, or the owner of a regular group or of `sysadmins`. Single-user remove is HTTP 403. Bulk remove is a row error. |
| `ADM_ORG-ERR-005` | Account not found for this route (user routes reject a bot id; bot routes reject a standard or system id). Deleted accounts remain found on history. |
| `ADM_ORG-ERR-006` | Username or email already taken. |
| `ADM_ORG-ERR-007` | System account cannot be deleted, or its username cannot be changed. |
| `ADM_ORG-ERR-008` | Actor id missing on a write that checks it (HTTP 401). |
| `ADM_ORG-ERR-009` | `AdminOrgMgmt` `add.only.active.users.to.groups` is true and the account is not `active`. |
| `ADM_ORG-ERR-012` | Organization not found. |
| `ADM_ORG-ERR-014` | Form validation. `meta.reason` and `meta.field`. |
| `ADM_ORG-ERR-018` | Group is at `max_members`. |
| `ADM_ORG-ERR-019` | Form version migration conflict. `meta.reason`. |
| `ADM_ORG-ERR-020` | `accountable_user_name` does not resolve to an account. |
| `ADM_ORG-ERR-030` | A staff account needs a manager because a hierarchy root already exists. |
| `ADM_ORG-ERR-031` | Manager assignment would cycle. |
| `ADM_ORG-ERR-032` | Manager must be another standard account in the same organization. |
| `ADM_ORG-ERR-033` | A second account without a manager is not allowed. |
| `ADM_ORG-ERR-034` | Deleting the staff-tree root that has reports requires `successor_user_id`. |
| `ADM_ORG-ERR-035` | Successor is not a valid standard staff account. |
| `ADM_ORG-ERR-036` | Transfer-root target is not the hierarchy root. Not called by this skill. |
| `ADM_ORG-ERR-037` | Actor is not in `sysadmins` and the change touches the `sysadmins` group. |
| `ADM_ORG-ERR-038` | Actor is not in `sysadmins` and the target is `account_type=system`. |
| `ADM_ORG-ERR-039` | Account may belong only to the system organization. |
| `ADM_ORG-ERR-041` | Organization move needs confirmation. Single-user HTTP 409 with `meta.conflicts`. Bulk row code only. |
| `ADM_ORG-ERR-043` | A bot's organization follows its accountable user. |
| `ADM_ORG-ERR-044` | Bulk command does not apply (system account, or bot on `manager`). |
| `ADM_ORG-ERR-045` | Organization hierarchy head cannot be removed, moved, deleted, or given a manager while other standard members remain. Delete of that case is HTTP 409. |
| `ADM_ORG-ERR-048` | 400. A bot may have `is_staff` true only when its organization is the system organization. |

Account status values: `active`, `disabled`, `requires_user_action`, `expired`, `pending`, `awaiting_activation`. A non-`active` status bumps `token_version` and drops refresh sessions.

## `GET /api/admin/org/users`

- Script: `org-users-list.sh`
- Permission: `adminOrg:users:read`
- Success: `ADM_ORG-SUC-017`
- Query: `page` (required, min 1), `itemsPerPage` (required, 1..100), `sortBy`, `sortDesc` (bool), `search`, repeatable `status`, repeatable `staff` (`yes` or `no`).
- The script sends `page=1` and `itemsPerPage=20` when omitted.
- `sortBy`: `user_id`, `username`, `email`, `display_name`, `is_staff`, `account_type`, `is_bot`, `account_status`, `manager_display_name`, `direct_reports_count`, `organization_name`. Empty or unknown sorts by `created_at`. The script also accepts `created_at` and rejects any other key. Default direction is ascending.
- `search` matches username, standard email, and either display name. No minimum length. Unknown `status` or `staff` is `VAL-ERR-001`.
- The list column `is_staff` is `COALESCE(sp.is_staff, bp.is_staff)`. It is a boolean for standard, system, and bot accounts. `sortBy=is_staff` uses the same expression.
- `--staff yes` is `COALESCE(sp.is_staff, bp.is_staff) IS TRUE` (staff bots match). `--staff no` is `IS FALSE` (non-staff bots match). Both together is `IS NOT NULL` (every account with a standard, system, or bot profile). Omitting `--staff` applies no staff filter.
- `data.users[]`: `user_id`, `username`, `email`, `display_name`, `account_status`, `account_type`, `is_active`, `is_staff`, `is_system`, `is_bot`, `created_at`, `manager_user_id`, `manager_username`, `manager_display_name`, `direct_reports_count`, `is_manager_root`, `is_org_head`, `organization_name`.
- `data.total` is the unpaged count. `users` is `[]` when the page is empty.

## `GET /api/admin/org/users/manager-root`

- Script: `org-users-manager-root-get.sh`
- Permission: `adminOrg:users:read`
- Success: `ADM_ORG-SUC-012`
- `data.root` is the standard staff account with no manager (`user_id`, `username`, `display_name`) or `null`.
- `data.system_organization` is `{org_id, org_name}` or `null`.
- This is not transfer-root.

## `GET /api/admin/org/user-form`

- Script: `org-user-form-get.sh`
- Permission: `adminOrg:users:read`
- Success: `ADM_ORG-SUC-012`
- `data.active_form`: `form_id`, `version_id`, `version_number`, `definition`, or `null` when nothing is published.
- `data.default_definition` is the product skeleton.

## `GET /api/admin/org/user/<uuid>`

- Script: `org-user-get.sh`
- Permission: `adminOrg:users:read`
- Success: `ADM_ORG-SUC-012` with `data.user`.
- Standard and system accounts only. A bot id is `ADM_ORG-ERR-005`. A bad UUID is `ADM_ORG-ERR-001`.
- `data.user` includes profile fields, `account_type`, `is_system`, `is_staff`, `expires_at` (null when unset), manager fields, `organization_id`, `organization_name`, `is_org_head`, `answers` (object), pinned and active form ids and numbers, `form_definition`, and `has_newer_form_version`.

## `POST /api/admin/org/user`

- Script: `org-user-create.sh <payload.json>` or `-`
- Permission: `adminOrg:users:create`
- Success: `ADM_ORG-SUC-001` with `data.user_id`
- Creates `account_type=standard` and adds `role.users.registered`.
- Required: `username`, `email`, `password`, `first_name`, `last_name`, `account_status`.
- Optional: `middle_name`, `mobile_phone`, `gender` (`m`, `f`, `n`), `is_staff` (false when omitted), `manager_user_id`, `organization_id`, `answers`, `expires_at`.
- `password` must meet `Application.Security.PasswordPolicies` (`VAL-ERR-001`). Username length and email pattern come from `Application.System.DataValidation` (defaults 3..50). Do not pass `password` as a shell argument.
- Conflicts: `409` `ADM_ORG-ERR-006`. A full `role.users.registered` group is `ADM_ORG-ERR-018`.

## `PUT /api/admin/org/user/<uuid>`

- Script: `org-user-update.sh <user_uuid> <payload.json>` or `-`
- Permission: route allows `adminOrg:users:update` or `adminOrg:users:manage_status`. Field guard above.
- Success: `ADM_ORG-SUC-002`. `data` is omitted. An empty object is this success and changes nothing.
- Partial update. Send only fields that should change.
- `replaceExisting` (camelCase) confirms moving a non-system member into the system organization when `is_staff` becomes true. Without it, `409` `ADM_ORG-ERR-041`.
- Nullable rules for `manager_user_id`, `organization_id`, and `expires_at` are in the section above.
- Optional `form_version_id` with `answers` migrates the pinned user form. A blocked migration is `ADM_ORG-ERR-019`. Invalid answers are `ADM_ORG-ERR-014`.

## `POST /api/admin/org/users/delete`

- Script: `org-users-delete.sh`
- Permission: route allows `adminOrg:users:delete` or `adminOrg:bots:delete`, then the per-type guard.
- Success: `ADM_ORG-SUC-005` with `data.deleted` (number of rows removed).
- Body: `{"user_ids":["<uuid>", ...], "successor_user_id":"<uuid>"}`. `user_ids` is required, minimum 1. There is no server maximum. `successor_user_id` is optional.
- The key is `user_ids`, not `ids`.
- Deletes the account, cascades memberships, publishes the account-deleted event, and drops the auth cache and refresh tokens after commit.
- A system account anywhere in `user_ids` is `403` `ADM_ORG-ERR-007` and nothing is deleted.
- Deleting the staff-tree root that has direct reports without a valid successor is `ADM_ORG-ERR-034` or `ADM_ORG-ERR-035`.
- Deleting an external organization head while other standard members remain is `409` `ADM_ORG-ERR-045`.
- There is no wildcard. The script refuses `*` and `all`.

## `POST /api/admin/org/users/bulk`

- Script: `org-users-bulk.sh`
- Route allows any of: `adminOrg:users:update`, `adminOrg:users:manage_status`, `adminOrg:bots:update`, `adminOrg:bots:manage_status`, `adminOrg:users:manage_groups`, `adminOrg:users:manage_roles`.
- Then the command checks: `manager` and `organization` need `adminOrg:users:update`; `status` and `expiration` need one of the four update or manage_status bases (otherwise `meta.required` is `adminOrg:users:manage_status`); group commands need `manage_groups` or `manage_roles` (otherwise `meta.required` is `adminOrg:users:manage_groups`).
- Success: `ADM_ORG-SUC-033` even when some rows fail. HTTP 200.
- Body:

```json
{
  "command": "status",
  "user_ids": ["<uuid>"],
  "account_status": "disabled",
  "manager_user_id": null,
  "group_ids": ["<uuid>"],
  "organization_id": "<uuid>",
  "expires_at": null
}
```

- `command`: `status`, `manager`, `add_groups`, `remove_groups`, `organization`, `expiration`.
- `user_ids`: 1..100 after duplicate removal, first-seen order.
- `status` requires `account_status` in the status set.
- `manager` requires `manager_user_id` present (`null` clears).
- `organization` requires `organization_id` present (`null` clears). A missing organization is `404` `ADM_ORG-ERR-012` for the whole request.
- `expiration` requires `expires_at` present (`null` clears). System rows are `ADM_ORG-ERR-044`.
- `add_groups` and `remove_groups` require `group_ids` length 1..10 before duplicate removal. A missing group fails the whole request with `ADM_ORG-ERR-002`.
- Fields for another command are ignored.
- Each user is its own transaction. `data.updated` and `data.errors` are arrays, never null. `errors[].code` is the row failure. `total_requested`, `total_updated`, and `total_errors` are counts.
- Per-row status and expiration check the account type: standard needs user update or manage_status; bot needs bot update or manage_status; anything else is denied. A denied row is `AZN-ERR-403` inside `errors`, not an HTTP 403.

## `POST /api/core/users/admin-change-password`

- Script: `org-user-password-reset.sh <payload.json>` or `-`
- Permission: `adminOrg:users:reset_password`
- Success: `PWD-SUC-001`. `data` is omitted. Sessions for the target are revoked.
- Body, camelCase: `{"uuid":"<user uuid>","newPassword":"<secret>"}`.
- The script refuses any extra argument and never prints `newPassword`.
- `account_type=bot` is `403` `PWD-ERR-403`.
- `account_type=system` is `PWD-ERR-403` unless the actor is in `sysadmins`.
- Policy failure is `VAL-ERR-001`. A bad shape is `VAL-ERR-400`. Unknown user is `USR-ERR-404`.

## `GET /api/admin/org/user/<uuid>/groups`

- Script: `org-user-groups-list.sh`
- Permission: `adminOrg:users:read`
- Success: `ADM_ORG-SUC-018`
- Query: `page`, `itemsPerPage` (1..100), `sortBy`, `sortDesc`, `search`. Omitted page is 1. Omitted `itemsPerPage` is 25.
- `sortBy`: `group_id`, `group_name`, `display_name`, `group_status`, `is_system`. Omitted sorts by display name then group name.
- `search` matches `group_name` or `display_name`.
- `data.items[]`: `group_id`, `group_name`, `display_name`, `group_status`, `is_system`, `owner_username`. `data.total` is the count. Active memberships only.

## `POST /api/admin/org/user/<uuid>/groups`

- Script: `org-user-groups-add.sh`
- Permission: `adminOrg:users:manage_groups` or `adminOrg:users:manage_roles`, then the regular versus system guard.
- Success: `ADM_ORG-SUC-004` with `data.added` (rows actually inserted; duplicates add 0).
- Body: `{"group_ids":["<uuid>", ...]}` minimum 1.
- `sysadmins` requires a sysadmin actor (`ADM_ORG-ERR-037`). Inactive accounts are `ADM_ORG-ERR-009` when the setting is on. A full group is `ADM_ORG-ERR-018`.

## `POST /api/admin/org/user/<uuid>/groups/remove`

- Script: `org-user-groups-remove.sh`
- Permission: same as add.
- Success: `ADM_ORG-SUC-003` with `data.removed`.
- Body: `{"group_ids":["<uuid>", ...]}` minimum 1.
- Protected groups fail the whole call with `403` `ADM_ORG-ERR-004` before any delete.

## `GET /api/admin/org/users/history`

- Script: `org-users-history-list.sh <user_uuid>`
- Permission: `adminOrg:users:history:read`
- Success: `ADM_ORG-SUC-036`
- Query: `user_id` (required UUID), `category` (`all`, `lifecycle`, `profile`, `organization`, `manager`, `groups`), `actor_id`, `limit` (default 50, max 200), `before_at` and `before_id` together (RFC3339 and UUID). One cursor half is `VAL-ERR-001`.
- Standard and system targets only, including a deleted account that still has history. A bot id with no user history is `ADM_ORG-ERR-005`.
- Categories: lifecycle is created, registered, status_changed, deleted; profile is updated; organization, manager, and groups match those event types.
- `data.events[]`: `id`, `event_type`, `operation`, `entity_type`, `entity_id`, `entity_name`, `entity_display_name`, `entity_exists`, `occurred_at`, `object_version`, `chain_id`, `cause_event_id`, `chain_depth`, `trace_id`, `automated`, `actor`, `changes`, `meta`.
- `changes` and `meta` are objects. `data.next_cursor` is `{at, id}` when `has_more` is true. `data.actors` is on the first page only (`before_at` empty). There is no export.

## `GET /api/admin/org/bot-form`

- Script: `org-bot-form-get.sh`
- Permission: `adminOrg:bots:read`
- Success: `ADM_ORG-SUC-030`
- `data.active_form` and `data.default_definition`, same shape as the user form.

## `GET /api/admin/org/bot/<uuid>`

- Script: `org-bot-get.sh`
- Permission: `adminOrg:bots:read`
- Success: `ADM_ORG-SUC-030` with `data.bot`.
- Bot accounts only. A standard or system id is `ADM_ORG-ERR-005`.
- `data.bot`: `user_id`, `username`, `display_name`, `description`, `accountable_user_name`, `account_status`, `is_staff` (boolean, default false), `organization_is_system`, `is_privileged`, `expires_at`, `last_active_at`, `last_ip`, `answers`, pinned and active form fields, `form_definition`, `has_newer_form_version`, `created_at`, `created_by`, `updated_at`, `updated_by`.

## `POST /api/admin/org/bot`

- Script: `org-bot-create.sh <payload.json>` or `-`
- Permission: `adminOrg:bots:create` (stored key has no `:all`)
- Success: `ADM_ORG-SUC-028` with `data.user_id`
- Required: `username`, `display_name`, `accountable_user_name` (a username, not a UUID, and not a bot).
- Optional: `description` (max 5000), `account_status` (default `active`), `expires_at`, `answers`, `is_staff` (boolean, default false when omitted).
- `is_staff: true` is allowed only when the accountable user belongs to the system organization. Otherwise HTTP 400 `ADM_ORG-ERR-048`. A staff bot receives Visibility `audience` `staff` on Communications channels, Knowledge Base, and Catalog.
- The bot joins `role.users.registered`. Its organization follows the accountable user. A missing accountable user is `ADM_ORG-ERR-020`. A taken username is `ADM_ORG-ERR-006`. A full registered group is `ADM_ORG-ERR-018`. Invalid answers are `ADM_ORG-ERR-014`.

## `PUT /api/admin/org/bot/<uuid>`

- Script: `org-bot-update.sh <bot_uuid> <payload.json>` or `-`
- Permission: route allows `adminOrg:bots:update` or `adminOrg:bots:manage_status`. Field guard above.
- Success: `ADM_ORG-SUC-029`. `data` is omitted.
- An empty object is `ADM_ORG-ERR-001` (unlike the user update).
- Partial fields: `username`, `display_name`, `description`, `accountable_user_name`, `account_status`, `expires_at`, `answers`, `form_version_id`, `is_staff`.
- `is_staff` is an optional boolean and a non-status field, so it needs `adminOrg:bots:update`. Omitted leaves the stored flag. `false` clears it. `true` is allowed only when the resulting accountable user belongs to the system organization. Otherwise HTTP 400 `ADM_ORG-ERR-048`. Moving the accountable user out of that organization without sending `is_staff: true` lets the database clear the flag. The bot then loses `audience` `staff`.
- `expires_at` present, including JSON `null`, is written. Omitted leaves it unchanged.
- A bot cannot be the accountable user (`VAL-ERR-001`). Unknown username is `ADM_ORG-ERR-020`.
- There is no `organization_id` on this body. Organization follows the accountable user.
- A non-`active` status drops the bot's refresh sessions.

## `GET /api/admin/org/bots/history`

- Script: `org-bots-history-list.sh <bot_uuid>`
- Permission: `adminOrg:bots:history:read`
- Success: `ADM_ORG-SUC-037`
- Query matches user history with `bot_id` instead of `user_id`.
- `category`: `all`, `lifecycle`, `profile`, `organization`, `accountable`, `notifications`, `groups`.
- Lifecycle is created, status_changed, deleted. Profile is updated. Organization is `users.bot.organization_changed` and `users.bot.staff_changed`. Accountable is `users.bot.accountable_changed`. Notifications is `users.bot.notification_channels_updated`. Groups are added_to_group and removed_from_group.
- A deleted bot stays readable. A standard or system id with no bot history is `ADM_ORG-ERR-005`. There is no export.
- Page shape matches user history.

## Explicit non-goals

This skill does not call:

- `POST /api/admin/org/users/transfer-root` (`adminOrg:users:transfer_root`, success `ADM_ORG-SUC-031`). That is `role-admin-org-admin`.
- `AdminOrgMgmt` settings, including writes of `add.only.active.users.to.groups`.
- Bot notification routes under `/api/admin/org/bot/<uuid>/notifications`. Use `role-basic` `notifications-bot-get.sh`, `notifications-bot-update.sh`, and `notifications-bot-test.sh`.
- Bot API key routes under `/api/admin/org/bot/<uuid>/keys` and `GET /api/admin/org/api-keys`. Those are `role-admin-org-api-keys`. `GET /api/admin/org/bot/self/keys` stays on `role-basic`.
- Group and organization list, editor, staff, head, delete, and history routes.
