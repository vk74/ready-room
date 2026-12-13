---
name: role-admin-org-users
description: >
  Lists and edits standard accounts and bots, including password reset, bulk
  edit, user-group memberships, and user and bot history. Use for a bot in
  role.adminOrg.userHelpdesk, role.adminOrg.userAdmin, role.adminOrg.auditor,
  or role.adminOrg.admin.
last_release: "0.29.12"
compatibility: Requires curl, jq, and network access to the running instance. Self-contained — auth helper scripts are vendored in scripts/_lib when the skill pack is built (set REQUEST_SCRIPT to override).
required_environment_variables:
  - name: BASE_URL
    prompt: Instance base URL (e.g. https://example.com or http://localhost:7070)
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
    prompt: Path to a PEM CA certificate for the endpoint
    help: Optional. Preferred over TLS_INSECURE for trusted self-hosted certs.
    required_for: custom/private CA deployments
  - name: AGENT_HOME
    prompt: Base directory for local agent cache and state
    help: Optional. Defaults to ~/.agent-skills; used by role-basic cache files.
    required_for: custom local runtime layout
---

# role-admin-org-users

<!--
version: 0.29.12
Short description: Standard-account and bot administration, memberships, password reset, bulk edit, and history.
File: SKILL.md
Last release: 0.29.12

Changes in v0.29.12:
- Bot create and update accept optional is_staff. true outside the system organization is ADM_ORG-ERR-048.
- GET bot returns is_staff. GET /api/admin/org/users reads COALESCE(sp.is_staff, bp.is_staff) for the is_staff column, sorting, and --staff filtering, so staff bots match --staff yes and non-staff bots match --staff no.

Changes in v0.29.7:
- Initial skill for role.adminOrg.userHelpdesk, role.adminOrg.userAdmin, role.adminOrg.auditor, and role.adminOrg.admin.
- Wraps the user and bot editor, the users list, bulk edit, password reset, user-group memberships, and user and bot history.
-->

Standard-account and bot administration: list, read, create, update, delete, password reset, bulk edit, group membership, and change history.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

Account types are `standard`, `bot`, and `system`. Say "standard account". A bot is not a standard account. A system account is not created or deleted through these scripts.

## Who installs this skill

| Role | This skill |
| --- | --- |
| `role.adminOrg.userHelpdesk` | Install. Read standard accounts and bots, read both histories, reset a standard-account password, and change status or expiration. |
| `role.adminOrg.userAdmin` | Install. Helpdesk plus create, update, and delete standard accounts and bots, and membership in non-system groups. |
| `role.adminOrg.auditor` | Install. Read-only: users list, user and bot reads, both forms, manager root, a user's groups, and both histories. |
| `role.adminOrg.admin` | Install. Every `adminOrg` permission, including system role groups. `sysadmins` membership is still a separate guard. |

`role.adminOrg.groupOperator`, `role.adminOrg.organizationOperator`, and `role.adminOrg.apiKeyOperator` do not install this skill.

Stored keys use `:all` except `adminOrg:module:access`, `adminOrg:settings:access`, and `adminOrg:bots:create` (no scope suffix). `GET /api/auth/permissions` (`role-basic`) returns those stored keys. A missing route permission is `403` `AZN-ERR-403`. `meta.required` is the permission base without `:all`. When the route accepts several bases, `meta.required` is those bases joined by commas.

| Call | Helpdesk | User admin | Auditor | Org admin |
| --- | --- | --- | --- | --- |
| List, get, forms, manager root, group list, both histories | yes | yes | yes | yes |
| Password reset | yes | yes | no | yes |
| Status or expiration only | yes | yes | no | yes |
| Profile, manager, organization, create, delete | no | yes | no | yes |
| Regular group add or remove | no | yes | no | yes |
| System role group add or remove | no | no | no | yes |

## Role composition

Install the whole set for the target role. Scopes are not duplicated:

1. `role-basic` — JWT (`POST /api/auth/bot/token`), `core-search-users.sh`, `core-search-groups.sh`, `core-search-organizations.sh`, `notifications-bot-get.sh`, `notifications-bot-update.sh`, `notifications-bot-test.sh`, and `GET /api/admin/org/bot/self/keys` for the calling bot's own key metadata.
2. `role-admin-org-users` — this skill.
3. `role-admin-org-admin` — `POST /api/admin/org/users/transfer-root` (`adminOrg:users:transfer_root`), `AdminOrgMgmt` settings (including `add.only.active.users.to.groups`), and `adminOrg:users:manage_roles` governance. This skill does not wrap those.
4. `role-admin-org-api-keys` — bot API key list, issue, rotate, revoke, and delete.

Directory search of users, groups, and organizations stays on `role-basic`. Do not invent a second search client here.

## Field names

Request bodies are snake_case. Two camelCase exceptions:

- `PUT /api/admin/org/user/<uuid>` field `replaceExisting` (boolean). It is not `replace_existing`.
- `POST /api/core/users/admin-change-password` body `{"uuid","newPassword"}`. It is not `user_id` or `new_password`.

List query parameters are camelCase: `page`, `itemsPerPage`, `sortBy`, `sortDesc`, `search`, `status`, `staff`. History query parameters are snake_case: `user_id` or `bot_id`, `category`, `actor_id`, `limit`, `before_at`, `before_id`.

Response entities are snake_case. Do not copy response keys into a write body except where the write schema uses the same snake_case name. `replaceExisting` and `newPassword` never appear in responses.

`GET /api/admin/org/users` requires `page` and `itemsPerPage`. `org-users-list.sh` sends `page=1` and `itemsPerPage=20` when those flags are omitted. `itemsPerPage` is `1..100`.

## Nullable JSON

On `PUT` user, and on bulk commands `manager`, `organization`, and `expiration`:

| Field | Omitted | JSON `null` | Value |
| --- | --- | --- | --- |
| `manager_user_id` | leave unchanged | clear the manager | set that standard account |
| `organization_id` | leave unchanged | clear employer membership | set that organization |
| `expires_at` | leave unchanged | clear expiration | RFC3339 timestamp |

A bulk command must include its field. Omitting `manager_user_id` on command `manager` is `400` `VAL-ERR-001`, not a preserve. JSON `null` is the clear. The same rule applies to `organization_id` and `expires_at` on their commands.

Other profile strings (`first_name`, `last_name`, `middle_name`, `email`, `gender`) treat omit and JSON `null` as preserve. `mobile_phone` clears only when the key is present as `""`. `gender` is `m`, `f`, or `n`.

`is_staff: true` while the account already belongs to another organization returns `409` `ADM_ORG-ERR-041` with `meta.conflicts` (`userId`, `username`, `orgId`, `orgName`, `flagWillChange`, `botCount`) unless `replaceExisting` is `true`. Send `true` only after confirming the move into the system organization.

Bot `is_staff` is an optional boolean on `POST /api/admin/org/bot` and `PUT /api/admin/org/bot/<uuid>`. Create treats an omitted flag as false. Update leaves an omitted flag unchanged. `true` is allowed only when the bot's organization is the system organization, which follows the accountable user. Otherwise the response is HTTP 400 `ADM_ORG-ERR-048`. Moving that user out of the system organization without sending `is_staff: true` clears the flag. Create needs `adminOrg:bots:create`. Update of `is_staff` needs `adminOrg:bots:update` (`bots:manage_status` cannot set it). A staff bot receives Visibility `audience` `staff` on Communications channels, Knowledge Base, and Catalog. `GET /api/admin/org/bot/<uuid>` returns `data.bot.is_staff` as a boolean. `GET /api/admin/org/users` reads `COALESCE(sp.is_staff, bp.is_staff)` for the `is_staff` column, sorting, and `--staff` filtering, so staff bots match `--staff yes` and non-staff bots match `--staff no`.

## Destructive safety and privilege guards

- Delete, group remove, and bulk edit have no `*` and no `all`. Pass explicit UUIDs. Read the account with `org-user-get.sh` or `org-bot-get.sh` first.
- `POST /api/admin/org/users/delete` body is `{"user_ids":[...],"successor_user_id":"..."}`. `successor_user_id` is optional and required when the selection deletes the staff-tree root that still has direct reports (`ADM_ORG-ERR-034`). Any system account in the selection fails the whole call with `403` `ADM_ORG-ERR-007`. A standard row needs `adminOrg:users:delete`. A bot row needs `adminOrg:bots:delete`. Missing ids do not fail the call. `data.deleted` is how many rows were removed.
- Password reset reads `newPassword` only from a JSON file or stdin. The script has no password flag, so the secret is not a process argument. It never prints the password. `account_type=bot` is `403` `PWD-ERR-403`. A system account is `PWD-ERR-403` unless the actor is in the `sysadmins` group.
- `users:manage_status` (and `bots:manage_status`) may change `account_status` and `expires_at` only. Any other user field needs `users:update`. Any other bot field needs `bots:update`. A mixed body returns `AZN-ERR-403` for the missing base before uniqueness checks.
- Bulk `status` and `expiration` are HTTP 200 when the body is accepted. A row the actor cannot change is `errors[].code` `AZN-ERR-403`. A system row is `ADM_ORG-ERR-044`. A bot on command `manager` is `ADM_ORG-ERR-044`. A bot on command `organization` is `ADM_ORG-ERR-043`. Read `total_errors`.
- Regular groups need `users:manage_groups`. System groups need `users:manage_roles`. User admin has `manage_groups` and not `manage_roles`. The `sysadmins` group also requires the actor to be a member of `sysadmins` (`403` `ADM_ORG-ERR-038` is the system-account field guard; `ADM_ORG-ERR-037` is the `sysadmins` group guard). Holding `role.adminOrg.admin` does not by itself satisfy the `sysadmins` membership check.
- Removing `role.users.registered`, or removing the owner of a regular group or of `sysadmins`, is `ADM_ORG-ERR-004`. A system role-group owner may be removed. A full group is `ADM_ORG-ERR-018`. When `AdminOrgMgmt` / `add.only.active.users.to.groups` is true, an inactive account is `ADM_ORG-ERR-009`. That setting is read here and written by `role-admin-org-admin`.
- A system account username cannot be changed (`ADM_ORG-ERR-007`), including by a sysadmin. `expires_at` on a system account is `VAL-ERR-001`. Clearing `is_staff` on a protected account is `ADM_ORG-ERR-039`.

## Scope

| Script | Method and route | Success | Permission base |
| --- | --- | --- | --- |
| `scripts/org-users-list.sh` | `GET /api/admin/org/users` | `ADM_ORG-SUC-017` | `adminOrg:users:read` |
| `scripts/org-users-manager-root-get.sh` | `GET /api/admin/org/users/manager-root` | `ADM_ORG-SUC-012` | `adminOrg:users:read` |
| `scripts/org-user-form-get.sh` | `GET /api/admin/org/user-form` | `ADM_ORG-SUC-012` | `adminOrg:users:read` |
| `scripts/org-user-get.sh` | `GET /api/admin/org/user/<uuid>` | `ADM_ORG-SUC-012` | `adminOrg:users:read` |
| `scripts/org-user-create.sh` | `POST /api/admin/org/user` | `ADM_ORG-SUC-001` | `adminOrg:users:create` |
| `scripts/org-user-update.sh` | `PUT /api/admin/org/user/<uuid>` | `ADM_ORG-SUC-002` | `adminOrg:users:update` or `adminOrg:users:manage_status` |
| `scripts/org-users-delete.sh` | `POST /api/admin/org/users/delete` | `ADM_ORG-SUC-005` | `adminOrg:users:delete` or `adminOrg:bots:delete` |
| `scripts/org-users-bulk.sh` | `POST /api/admin/org/users/bulk` | `ADM_ORG-SUC-033` | see the contract; one of update, manage_status, bot update, bot manage_status, manage_groups, manage_roles |
| `scripts/org-user-password-reset.sh` | `POST /api/core/users/admin-change-password` | `PWD-SUC-001` | `adminOrg:users:reset_password` |
| `scripts/org-user-groups-list.sh` | `GET /api/admin/org/user/<uuid>/groups` | `ADM_ORG-SUC-018` | `adminOrg:users:read` |
| `scripts/org-user-groups-add.sh` | `POST /api/admin/org/user/<uuid>/groups` | `ADM_ORG-SUC-004` | `adminOrg:users:manage_groups` or `adminOrg:users:manage_roles` |
| `scripts/org-user-groups-remove.sh` | `POST /api/admin/org/user/<uuid>/groups/remove` | `ADM_ORG-SUC-003` | `adminOrg:users:manage_groups` or `adminOrg:users:manage_roles` |
| `scripts/org-users-history-list.sh` | `GET /api/admin/org/users/history` | `ADM_ORG-SUC-036` | `adminOrg:users:history:read` |
| `scripts/org-bot-form-get.sh` | `GET /api/admin/org/bot-form` | `ADM_ORG-SUC-030` | `adminOrg:bots:read` |
| `scripts/org-bot-get.sh` | `GET /api/admin/org/bot/<uuid>` | `ADM_ORG-SUC-030` | `adminOrg:bots:read` |
| `scripts/org-bot-create.sh` | `POST /api/admin/org/bot` | `ADM_ORG-SUC-028` | `adminOrg:bots:create` |
| `scripts/org-bot-update.sh` | `PUT /api/admin/org/bot/<uuid>` | `ADM_ORG-SUC-029` | `adminOrg:bots:update` or `adminOrg:bots:manage_status` |
| `scripts/org-bots-history-list.sh` | `GET /api/admin/org/bots/history` | `ADM_ORG-SUC-037` | `adminOrg:bots:history:read` |

`ADM_ORG-SUC-012` is the success code for the user form, the user record, and the manager root. `ADM_ORG-SUC-030` is the success code for the bot form and the bot record. Branch on the route. Update user, update bot, and password reset omit `data` on success.

`org-user-get.sh` loads a standard or system account. A bot id is `404` `ADM_ORG-ERR-005`. `org-bot-get.sh` loads a bot. A standard or system id is the same 404. History of a deleted standard, system, or bot account stays readable. There is no history export.

## Script map

- `scripts/org-users-list.sh [--page N] [--items-per-page N] [--sort-by <key>] [--sort-desc [true|false]] [--search "<text>"] [--status <status>]... [--staff yes|no]...`
- `scripts/org-users-manager-root-get.sh`
- `scripts/org-user-form-get.sh`
- `scripts/org-user-get.sh <user_uuid>`
- `scripts/org-user-create.sh <payload.json>` or `org-user-create.sh -`
- `scripts/org-user-update.sh <user_uuid> <payload.json>` or `org-user-update.sh <user_uuid> -`
- `scripts/org-users-delete.sh <payload.json>` or `org-users-delete.sh [--successor-user-id <uuid>] <user_uuid> [user_uuid ...]`
- `scripts/org-users-bulk.sh <payload.json>` or `org-users-bulk.sh -`
- `scripts/org-user-password-reset.sh <payload.json>` or `org-user-password-reset.sh -`
- `scripts/org-user-groups-list.sh <user_uuid> [--page N] [--items-per-page N] [--sort-by <key>] [--sort-desc [true|false]] [--search "<text>"]`
- `scripts/org-user-groups-add.sh <user_uuid> <group_uuid> [group_uuid ...]` or `org-user-groups-add.sh <user_uuid> --payload <payload.json>`
- `scripts/org-user-groups-remove.sh <user_uuid> <group_uuid> [group_uuid ...]` or `org-user-groups-remove.sh <user_uuid> --payload <payload.json>`
- `scripts/org-users-history-list.sh <user_uuid> [--category all|lifecycle|profile|organization|manager|groups] [--actor-id <uuid>] [--limit N] [--before-at <iso> --before-id <uuid>]`
- `scripts/org-bot-form-get.sh`
- `scripts/org-bot-get.sh <bot_uuid>`
- `scripts/org-bot-create.sh <payload.json>` or `org-bot-create.sh -`
- `scripts/org-bot-update.sh <bot_uuid> <payload.json>` or `org-bot-update.sh <bot_uuid> -`
- `scripts/org-bots-history-list.sh <bot_uuid> [--category all|lifecycle|profile|organization|accountable|notifications|groups] [--actor-id <uuid>] [--limit N] [--before-at <iso> --before-id <uuid>]`

`--help` on each script prints usage and exits 0. Delete `--help` includes the destructive warning. Password reset `--help` states that the password is never a command argument.

Users list `sort-by`: `user_id`, `username`, `email`, `display_name`, `is_staff`, `account_type`, `is_bot`, `account_status`, `manager_display_name`, `direct_reports_count`, `organization_name`, `created_at`. Group list `sort-by`: `group_id`, `group_name`, `display_name`, `group_status`, `is_system`. Omitted group paging uses the server defaults `page=1` and `itemsPerPage=25`.

History `limit` defaults to 50 and is clamped to 200. Pass `--before-at` and `--before-id` together, using `next_cursor.at` and `next_cursor.id` from the previous page. `actors` is present on the first page only.

Bulk `command` is `status`, `manager`, `add_groups`, `remove_groups`, `organization`, or `expiration`. `user_ids` is 1..100 unique UUIDs. `add_groups` and `remove_groups` also send `group_ids` of length 1..10.

## Examples

```bash
bash scripts/org-users-list.sh --search "ada" --status active --staff yes --sort-by display_name
bash scripts/org-user-get.sh 11111111-1111-4111-8111-111111111111
bash scripts/org-user-create.sh ./user.json
bash scripts/org-user-update.sh 11111111-1111-4111-8111-111111111111 ./user-patch.json
bash scripts/org-users-bulk.sh ./bulk-status.json
bash scripts/org-user-password-reset.sh ./reset.json
bash scripts/org-user-groups-add.sh 11111111-1111-4111-8111-111111111111 22222222-2222-4222-8222-222222222222
bash scripts/org-users-history-list.sh 11111111-1111-4111-8111-111111111111 --category profile --limit 50
bash scripts/org-bot-get.sh 33333333-3333-4333-8333-333333333333
bash scripts/org-users-delete.sh --successor-user-id 44444444-4444-4444-8444-444444444444 11111111-1111-4111-8111-111111111111
```

The UUIDs above are shape examples, not records. Confirm each id with a GET script before delete, group remove, or bulk edit. `user.json` must contain `password` for create. `reset.json` must contain `uuid` and `newPassword`. Do not put either secret on the command line.

## JWT contract

Protected requests send `Authorization: Bearer <JWT>`. The wrapper in `role-basic` caches the token, refreshes it, and retries once on `401`. Resolution order:

1. `REQUEST_SCRIPT`
2. `scripts/_lib/role-request.sh` (vendored when the skill pack is built)
3. `../../role-basic/scripts/role-request.sh` (this repository layout)

Every JSON body script sends `Content-Type: application/json` and `--data-binary @-`. Credentials are read from the environment or from the `role.env` file written by `role-setup.sh` (default directory `~/.agent-skills`, override with `AGENT_HOME`). Do not print `API_KEY`, the JWT, or a password.

## Non-goals

- `POST /api/admin/org/users/transfer-root`, `AdminOrgMgmt` settings writes, and `manage_roles` governance belong to `role-admin-org-admin`.
- Bot notification channels belong to `role-basic` `notifications-bot-*.sh`, not to `/api/admin/org/bot/<uuid>/notifications` from this skill.
- Bot API keys belong to `role-admin-org-api-keys`. The calling bot's own key metadata is `role-basic` `GET /api/admin/org/bot/self/keys`.
- Group and organization create, update, delete, staff, and head changes are not wrapped. Neither is group or organization history.
- User and bot history have no CSV or JSON export.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-admin-org-admin](../role-admin-org-admin/SKILL.md)
- [role-admin-org-api-keys](../role-admin-org-api-keys/SKILL.md)
