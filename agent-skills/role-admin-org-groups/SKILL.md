---
name: role-admin-org-groups
description: >
  Lists, reads, creates, updates, and deletes organization groups, including
  bulk delete, group members, group owner change, candidate user search, and
  group change history. Use for a bot in role.adminOrg.groupOperator,
  role.adminOrg.auditor, or role.adminOrg.admin.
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

# role-admin-org-groups

<!--
version: 0.29.12
Short description: Organization group CRUD, membership, ownership, candidate search, and group history for group operators, auditors, and organization administrators.
File: SKILL.md
Last release: 0.29.12

Changes in v0.29.12:
- Member list is_staff and sortBy=is_staff read COALESCE(sp.is_staff, bp.is_staff), so bot members return their bot is_staff boolean rather than null.

Changes in v0.29.7:
- Initial skill: twelve scripts for group list, read, create, update, single delete, bulk delete, members, owner change, candidate user search, and group history.
- role.adminOrg.groupOperator manages non-system groups. role.adminOrg.auditor is read-only. role.adminOrg.admin also holds system-group and system-role grants.
-->

Group list, editor, membership, ownership, candidate search, and group history for `role.adminOrg.groupOperator` (*Role Group Operators*), `role.adminOrg.auditor` (*Role Organization Management Auditors*), and `role.adminOrg.admin` (*Role Organization Management Administrators*).

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Who installs this skill

| Role | Display name | This skill |
| --- | --- | --- |
| `role.adminOrg.groupOperator` | Role Group Operators | Install. Full lifecycle, membership, and ownership of non-system groups. |
| `role.adminOrg.auditor` | Role Organization Management Auditors | Install. Read list, group, members, candidate search, and group history. No writes. |
| `role.adminOrg.admin` | Role Organization Management Administrators | Install. Every `adminOrg` permission, including system groups and system-role membership. |

Do not install this skill for `role.adminOrg.userHelpdesk`, `role.adminOrg.userAdmin`, `role.adminOrg.organizationOperator`, or `role.adminOrg.apiKeyOperator`. Those roles do not hold `adminOrg:groups:read`. User-side group membership for a user administrator is `role-admin-org-users`.

`role.adminOrg.groupOperator` holds:

- `adminOrg:module:access`
- `adminOrg:groups:read:all`
- `adminOrg:groups:history:read:all`
- `adminOrg:groups:create:all`
- `adminOrg:groups:update:all`
- `adminOrg:groups:delete:all`
- `adminOrg:groups:manage_members:all`
- `adminOrg:groups:change_owner:all`

It does not hold `adminOrg:groups:manage_system:all` or `adminOrg:users:manage_roles:all`. A call that needs either of those returns `AZN-ERR-403`.

`role.adminOrg.auditor` holds `adminOrg:groups:read:all` and `adminOrg:groups:history:read:all` (plus the other organization read and history grants). Write scripts return `AZN-ERR-403`.

`role.adminOrg.admin` is granted every `adminOrg` permission, including `adminOrg:groups:manage_system:all` and `adminOrg:users:manage_roles:all`. That does not make the caller a member of `sysadmins`. Mutations of the `sysadmins` group still require an active membership in the active `sysadmins` group (`ADM_ORG-ERR-037`).

## Role composition

Install the whole set the bot's role needs. Scopes are not duplicated:

1. `role-basic` — JWT, directory search, reference dictionaries, notifications, discussion, and `/api/fs`
2. `role-admin-org-users` — standard and bot accounts, and adding or removing groups from a user (`/api/admin/org/user/<id>/groups`)
3. `role-admin-org-groups` — this skill (the group resource, its members, its owner, and its history)
4. `role-admin-org-admin` — organization-management settings, including `AdminOrgMgmt` / `add.only.active.users.to.groups`

For group work, a group operator or an auditor needs `role-basic` and this skill. The auditor uses only the read scripts here. An organization administrator also installs `role-admin-org-users` and `role-admin-org-admin`. The full set for that role, including organizations and API keys, is listed in `role-admin-org-admin`.

## Field naming

Request bodies are snake_case. List and member query names are camelCase. History query names are snake_case. Response fields are snake_case. Do not copy a response key into a request unless this skill names that key as a request field.

| Call | Names |
| --- | --- |
| Create and update body | `group_name`, `group_status`, `group_description`, `group_email`. Create also accepts `group_owner` and does not apply it. |
| Bulk delete body | `group_ids` |
| Member add and remove body | `user_ids` |
| Owner body | `new_owner_id` |
| `GET /api/admin/org/groups` and `GET /api/admin/org/group/<id>/members` | `page`, `itemsPerPage`, `sortBy`, `sortDesc`, `search`. The group list also takes repeatable `status`. |
| `GET /api/admin/org/group/search-users` | `search` (min 2 characters), `limit` (1..50) |
| `GET /api/admin/org/groups/history` | `group_id`, `category`, `actor_id`, `search`, `limit`, `before_at`, `before_id` |

The group list returns `created_at`. The group read returns `group_created_at` for the same timestamp. The list returns `owner_username` and not `group_owner`. The read returns both `group_owner` (user id) and `owner_username`. Owner change sends `new_owner_id`, not `group_owner`.

`display_name` and `max_members` are not writable on these routes. `is_system` is always false on create.

## Privilege and safety

Route gates and handler gates are different. `RequireAny` lets the request in when the caller holds any listed grant. The handler then requires the grant that matches the group.

| Action | Regular group (`is_system` false) | System group (`is_system` true) |
| --- | --- | --- |
| Update profile | `adminOrg:groups:update` | `adminOrg:groups:manage_system` |
| Add or remove members | `adminOrg:groups:manage_members` | `adminOrg:users:manage_roles` |
| Change owner | `adminOrg:groups:change_owner` | `adminOrg:groups:manage_system` |

A missing handler grant is HTTP 403 `AZN-ERR-403` with `meta.required` set to that one base. A caller who fails the route `RequireAny` instead sees `meta.required` as the comma-joined bases.

`sysadmins` (the group name, not a role prefix) is stricter. Update, member add, member remove, and owner change return `ADM_ORG-ERR-037` unless the caller is an active member of the `sysadmins` group and that group itself is `active`. This check runs before the handler permission check. Delete of any system group, including `sysadmins`, is `ADM_ORG-ERR-004`. There is no delete path for it.

System-group update may change `group_description` and `group_email`. Changing `group_name` or `group_status` on a system group is `ADM_ORG-ERR-004`, even for a caller who holds `adminOrg:groups:manage_system`.

Owner removal:

- A regular group refuses removal of its owner (`ADM_ORG-ERR-004`).
- `sysadmins` refuses removal of its owner (`ADM_ORG-ERR-004`).
- Any other system group allows removal of its owner. Ownership of a system role group is independent of membership.
- If any listed user is protected, the whole remove call is rejected and nobody is removed.

`role.users.registered` refuses every member removal (`ADM_ORG-ERR-004`), including removals that do not name the owner. Adding members to that group is not blocked by this rule. It is still a system group, so the add requires `adminOrg:users:manage_roles`.

System groups cannot be deleted. One system id in a bulk delete rejects the whole batch (`ADM_ORG-ERR-004`) and deletes nothing. Create cannot set `is_system`.

A system-group owner must be an active standard staff user. For `sysadmins`, that user must also already be an active member. Anything else is `ADM_ORG-ERR-047`. The owner change does not insert a membership row. A regular-group owner must exist and must not be a bot (missing user `ADM_ORG-ERR-005`, bot `ADM_ORG-ERR-001`). The regular owner is inserted as a member when no conflicting membership row exists, which can return `ADM_ORG-ERR-018` when `max_members` is reached. Create does not insert the new owner as a member. The stored owner is the caller; a `group_owner` field in the create body is ignored, and a non-UUID value rejects the whole body (`ADM_ORG-ERR-001`).

`AdminOrgMgmt` / `add.only.active.users.to.groups` is read by the server. The seeded value is false, so a fresh database does not apply the check. The catalog default is true. When the stored value is boolean true, member add rejects any user whose `account_status` is not `active`, and a regular-group owner change rejects a non-active account (`ADM_ORG-ERR-009`). The system-group owner rule always requires `active`, whether or not this setting is on. Read or change the setting with `role-admin-org-admin`. This skill does not wrap settings.

Candidate search (`org-group-search-users.sh`) returns standard and system accounts only. It does not filter by status or staff, and it does not apply the owner rules.

Group name length follows public `Application.System.DataValidation` `wellKnownFields.groupName.minLength` and `wellKnownFields.groupName.maxLength` (seeded 1 and 30 runes after trim). If those settings cannot be loaded, the handler falls back to 2 and 100. `group_description` is at most 2000 runes. A duplicate `group_name` is `ADM_ORG-ERR-003`. A duplicate `group_email` is not mapped to that code; the unique constraint surfaces as `SYS-ERR-500`. Blank email is stored as null.

Delete and bulk delete are permanent. There is no wildcard. Read the group first, pass only those UUIDs, and treat `*` and `all` as refused before the request is sent. An unknown id on bulk delete does not fail the call. `data.deleted` is the number of rows removed. Single delete of a missing group is `ADM_ORG-ERR-002`.

## Scope

| Script | Method and route | Success | Permission |
| --- | --- | --- | --- |
| `scripts/org-groups-list.sh` | `GET /api/admin/org/groups` | `ADM_ORG-SUC-013` | `adminOrg:groups:read:all` |
| `scripts/org-group-get.sh` | `GET /api/admin/org/group/<group_uuid>` | `ADM_ORG-SUC-010` | `adminOrg:groups:read:all` |
| `scripts/org-group-create.sh` | `POST /api/admin/org/group` | `ADM_ORG-SUC-019` | `adminOrg:groups:create:all` |
| `scripts/org-group-update.sh` | `PUT /api/admin/org/group/<group_uuid>` | `ADM_ORG-SUC-007` | `adminOrg:groups:update:all` or `adminOrg:groups:manage_system:all` |
| `scripts/org-group-delete.sh` | `DELETE /api/admin/org/group/<group_uuid>` | `ADM_ORG-SUC-011` | `adminOrg:groups:delete:all` |
| `scripts/org-groups-delete.sh` | `POST /api/admin/org/groups/delete` | `ADM_ORG-SUC-009` | `adminOrg:groups:delete:all` |
| `scripts/org-group-members-list.sh` | `GET /api/admin/org/group/<group_uuid>/members` | `ADM_ORG-SUC-014` | `adminOrg:groups:read:all` |
| `scripts/org-group-members-add.sh` | `POST /api/admin/org/group/<group_uuid>/members` | `ADM_ORG-SUC-015` | `adminOrg:groups:manage_members:all` or `adminOrg:users:manage_roles:all` |
| `scripts/org-group-members-remove.sh` | `POST /api/admin/org/group/<group_uuid>/members/delete` | `ADM_ORG-SUC-006` | `adminOrg:groups:manage_members:all` or `adminOrg:users:manage_roles:all` |
| `scripts/org-group-owner-change.sh` | `PUT /api/admin/org/group/<group_uuid>/owner` | `ADM_ORG-SUC-008` | `adminOrg:groups:change_owner:all` or `adminOrg:groups:manage_system:all` |
| `scripts/org-group-search-users.sh` | `GET /api/admin/org/group/search-users` | `ADM_ORG-SUC-016` | `adminOrg:groups:read:all` |
| `scripts/org-groups-history-list.sh` | `GET /api/admin/org/groups/history` | `ADM_ORG-SUC-034` | `adminOrg:groups:history:read:all` |

The permission column is the seeded `:all` grant that satisfies the route. Handler narrowing for system groups is in the table above. Update, single delete, and owner change omit `data` on success. Bulk delete returns `data.deleted`. Member add returns `data.added` (rows inserted). Member remove returns `data.removed` (rows deleted). Create returns `data.group_id`.

Group list `sortBy`: `group_id`, `group_name`, `display_name`, `group_status`, `is_system`, `owner_username`, `member_count`, `created_at`. `group_name` and `display_name` both order by `COALESCE(display_name, group_name)`. `created_at` and an omitted `sortBy` order by `group_created_at`. Member list `sortBy`: `username`, `email`, `first_name`, `last_name`, `account_type`, `is_staff`, `account_status`. Omitted member sort is `username`. Member list `is_staff` and `sortBy=is_staff` read `COALESCE(sp.is_staff, bp.is_staff)`, so bot members return their bot `is_staff` boolean rather than null. `status` on the group list is `active`, `disabled`, or `archived`, and may be repeated.

History `category`: `all`, `lifecycle`, `profile`, `owner`, `members`. `search` is accepted (max 120 characters) and is not applied to the feed. There is no history export. Page with `before_at` and `before_id` from `data.next_cursor`. `data.actors` is on the first page only.

## Script map

- `scripts/org-groups-list.sh [--page N] [--items-per-page N] [--sort-by <key>] [--sort-desc [true|false]] [--search "<text>"] [--status active|disabled|archived]...`
- `scripts/org-group-get.sh <group_uuid>`
- `scripts/org-group-create.sh <payload.json>` or `scripts/org-group-create.sh -`
- `scripts/org-group-update.sh <group_uuid> <payload.json>` or `scripts/org-group-update.sh <group_uuid> -`
- `scripts/org-group-delete.sh <group_uuid>`
- `scripts/org-groups-delete.sh <group_uuid> [group_uuid ...]` or `scripts/org-groups-delete.sh --payload <payload.json>`
- `scripts/org-group-members-list.sh <group_uuid> [--page N] [--items-per-page N] [--sort-by <key>] [--sort-desc [true|false]] [--search "<text>"]`
- `scripts/org-group-members-add.sh <group_uuid> <user_uuid> [user_uuid ...]` or `scripts/org-group-members-add.sh <group_uuid> --payload <payload.json>`
- `scripts/org-group-members-remove.sh <group_uuid> <user_uuid> [user_uuid ...]` or `scripts/org-group-members-remove.sh <group_uuid> --payload <payload.json>`
- `scripts/org-group-owner-change.sh <group_uuid> <new_owner_uuid>`
- `scripts/org-group-search-users.sh <search_query> [--limit N]`
- `scripts/org-groups-history-list.sh <group_uuid> [--category all|lifecycle|profile|owner|members] [--actor-id <uuid>] [--search <text>] [--limit N] [--before-at <iso> --before-id <uuid>]`

`--help` on each script prints usage and exits 0. Delete `--help` includes the destructive warning. JSON bodies are sent as `Content-Type: application/json`. `-` reads the create or update body from stdin.

## Examples

```bash
bash scripts/org-groups-list.sh --status active --sort-by group_name --items-per-page 25
bash scripts/org-group-get.sh 11111111-1111-4111-8111-111111111111
bash scripts/org-group-search-users.sh "ann" --limit 10

printf '%s\n' '{"group_name":"desk.west","group_status":"active","group_description":"West desk"}' \
  | bash scripts/org-group-create.sh -
bash scripts/org-group-update.sh 11111111-1111-4111-8111-111111111111 payload.json
bash scripts/org-group-members-add.sh 11111111-1111-4111-8111-111111111111 22222222-2222-4222-8222-222222222222
bash scripts/org-group-owner-change.sh 11111111-1111-4111-8111-111111111111 22222222-2222-4222-8222-222222222222
bash scripts/org-groups-history-list.sh 11111111-1111-4111-8111-111111111111 --category members --limit 50

bash scripts/org-group-delete.sh 11111111-1111-4111-8111-111111111111
bash scripts/org-groups-delete.sh 11111111-1111-4111-8111-111111111111 33333333-3333-4333-8333-333333333333
```

Confirm ids with `org-group-get.sh` before a delete. The UUIDs above are shape examples, not records.

## JWT contract

Protected requests send `Authorization: Bearer <JWT>`. The wrapper in `role-basic` caches the token, refreshes it, and retries once on `401`. Resolution order:

1. `REQUEST_SCRIPT`
2. `scripts/_lib/role-request.sh` (vendored when the skill pack is built)
3. `../../role-basic/scripts/role-request.sh` (this repository layout)

Every JSON body script sends `Content-Type: application/json` and `--data-binary @-`. Credentials are read from the environment or from the `role.env` file written by `role-setup.sh` (default directory `~/.agent-skills`, override with `AGENT_HOME`). Do not print `API_KEY` or the JWT. `AUT-ERR-401` is re-authenticated by the wrapper. `RTE-ERR-429` is retried by the wrapper when `meta.retryAfter` is within its wait limit.

## Non-goals

- Standard and bot account create, update, delete, status, and user-side group membership belong to `role-admin-org-users` (`/api/admin/org/user/<id>/groups` and `/groups/remove`).
- Organization records, staff, and hierarchy head are not wrapped here.
- `AdminOrgMgmt` and other organization settings belong to `role-admin-org-admin`.
- Bot API keys, user history, bot history, and organization history are not wrapped here.
- `display_name` and `max_members` are not set by create or update.
- There is no group history export.
- Directory search in `role-basic` is a different route from `GET /api/admin/org/group/search-users`.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-admin-org-users](../role-admin-org-users/SKILL.md)
- [role-admin-org-admin](../role-admin-org-admin/SKILL.md)
