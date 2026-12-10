---
name: role-admin-org-organizations
description: >
  Lists, creates, updates, and deletes organizations, reads regional dynamic
  organization forms, manages organization staff, changes an organization
  hierarchy head, and reads organization history. Use for a bot in
  role.adminOrg.organizationOperator, role.adminOrg.auditor, or
  role.adminOrg.admin.
last_release: "0.29.7"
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

# role-admin-org-organizations

<!--
version: 0.29.7
Short description: Organization CRUD, regional dynamic forms, staff, hierarchy head, and organization history.
File: SKILL.md
Last release: 0.29.7

Changes in v0.29.7:
- Initial skill: eleven organization scripts for list, forms, get, create, update, delete, hierarchy head, staff, and history.
- role.adminOrg.organizationOperator, role.adminOrg.auditor, and role.adminOrg.admin install this skill.
- Create, update, and staff bodies are camelCase. Delete uses org_ids and head change uses new_head_id. Responses are snake_case.
-->

Organization list, editor, staff, hierarchy head, and organization history for `role.adminOrg.organizationOperator` (*Role Organization Operators*), `role.adminOrg.auditor` (*Role Organization Management Auditors*), and `role.adminOrg.admin` (*Role Organization Management Administrators*).

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Who installs this skill

| Role | Display name | This skill |
| --- | --- | --- |
| `role.adminOrg.organizationOperator` | Role Organization Operators | Install. Full lifecycle, staff, and hierarchy head for non-system organizations. |
| `role.adminOrg.auditor` | Role Organization Management Auditors | Install for read and history. Write scripts return HTTP 403. |
| `role.adminOrg.admin` | Role Organization Management Administrators | Install. Holds every `adminOrg` permission, including the system organization and hierarchy-root transfer. |

`role.adminOrg.organizationOperator` holds `adminOrg:module:access` plus `organizations:read`, `organizations:history:read`, `organizations:create`, `organizations:update`, `organizations:delete`, `organizations:manage_staff`, and `organizations:change_head` (each seeded as `:all`). It does not hold `adminOrg:organizations:manage_system:all`, `adminOrg:users:transfer_root:all`, or organization settings.

`role.adminOrg.auditor` holds read and history read for organizations (and the other org reads). It does not hold create, update, delete, manage staff, change head, or manage system.

`role.adminOrg.admin` is granted every permission whose module is `adminOrg`. That includes `organizations:manage_system:all` and `users:transfer_root:all`.

A sysadmins member also holds those permissions through the cross-grant. The three roles above are the ones this skill is installed for.

## Role composition

Install the whole set that matches the bot's role. Scopes are not duplicated:

1. `role-basic` — JWT, directory search, reference dictionaries, notifications, discussion, and `/api/fs`. Resolve a user id here before a staff or head call.
2. `role-admin-org-users` — standard accounts and bots. This skill does not create users, and it cannot add a bot as staff.
3. `role-admin-org-organizations` — this skill.
4. `role-admin-org-admin` — `AdminOrgMgmt` settings and the admin-org routes this skill does not wrap. `role.adminOrg.organizationOperator` and `role.adminOrg.auditor` do not update organization settings.

## Scope

| Script | Method and route | Success | Route permission |
| --- | --- | --- | --- |
| `scripts/org-organizations-list.sh` | `GET /api/admin/org/organizations` | `ADM_ORG-SUC-020` | `adminOrg:organizations:read` |
| `scripts/org-organization-forms-get.sh` | `GET /api/admin/org/organization-forms` | `ADM_ORG-SUC-032` | `adminOrg:organizations:read` |
| `scripts/org-organization-get.sh` | `GET /api/admin/org/organization/:id` | `ADM_ORG-SUC-023` | `adminOrg:organizations:read` |
| `scripts/org-organization-create.sh` | `POST /api/admin/org/organization` | `ADM_ORG-SUC-022` | `adminOrg:organizations:create` |
| `scripts/org-organization-update.sh` | `PUT /api/admin/org/organization/:id` | `ADM_ORG-SUC-024` | `organizations:update` or `organizations:manage_system` |
| `scripts/org-organizations-delete.sh` | `POST /api/admin/org/organizations/delete` | `ADM_ORG-SUC-021` | `adminOrg:organizations:delete` |
| `scripts/org-organization-head-change.sh` | `PUT /api/admin/org/organization/:id/head` | `ADM_ORG-SUC-038` | `organizations:change_head` or `users:transfer_root` |
| `scripts/org-organization-staff-list.sh` | `GET /api/admin/org/organization/:id/staff` | `ADM_ORG-SUC-025` | `adminOrg:organizations:read` |
| `scripts/org-organization-staff-add.sh` | `POST /api/admin/org/organization/:id/staff` | `ADM_ORG-SUC-026` | `organizations:manage_staff` or `organizations:manage_system` |
| `scripts/org-organization-staff-remove.sh` | `POST /api/admin/org/organization/:id/staff/remove` | `ADM_ORG-SUC-027` | `organizations:manage_staff` or `organizations:manage_system` |
| `scripts/org-organizations-history-list.sh` | `GET /api/admin/org/organizations/history` | `ADM_ORG-SUC-035` | `adminOrg:organizations:history:read` |

Seeded grants use the `:all` suffix (`adminOrg:organizations:read:all`). `meta.required` on a denial is the base without `:all`. A route that accepts either of two bases (`RequireAny`) puts both bases in `meta.required`, comma-separated, when the caller has neither. The handler then applies a tighter check for the system organization. See Privilege and safety.

Every JSON body sends `Content-Type: application/json`. Success `data.deleted` on delete is a count, not `deleted_count`. Update success has no `data` object.

## Field naming

Do not copy a GET response into a create or update body. Response keys are snake_case. Write bodies are not.

`POST /api/admin/org/organization` and `PUT /api/admin/org/organization/:id` are **camelCase**:

`orgName`, `orgStatus`, `regionId`, `address`, `contactEmail`, `contactPhone`, `website`, `notes`, `answers`. Update also accepts `formVersionId`. Create does not. `PUT` does not accept `head_user_id` or `new_head_id`; the head route owns the hierarchy head.

`POST /api/admin/org/organization/:id/staff` and `POST .../staff/remove` are **camelCase**: `userIds`, and on add only `replaceExisting`.

These two bodies are **snake_case**:

- `POST /api/admin/org/organizations/delete` — `org_ids`
- `PUT /api/admin/org/organization/:id/head` — `new_head_id`

List and staff query parameters are camelCase: `page`, `itemsPerPage`, `sortBy`, `sortDesc`, `search`, and on the organization list `status` (repeatable) and `regionId` (repeatable). History query parameters are snake_case: `org_id`, `category`, `actor_id`, `limit`, `before_at`, `before_id`.

Core columns are top-level camelCase fields. `answers` holds only custom form keys from the regional definition. The form skeleton's own keys (`org_name`, `contact_email`, `region_id`, and the rest) are not the JSON names of the create body. The matching write names are `orgName`, `contactEmail`, `regionId`.

`page` and `itemsPerPage` are required by the server. Omitting either is HTTP 400 `VAL-ERR-001`. The list and staff-list scripts always send them (default `page=1`, `itemsPerPage=20`).

Omitted create/update fields stay unset or, on update, keep the stored value. `orgName` and `orgStatus` use `COALESCE`. `regionId`, `address`, the contact fields, `website`, `notes`, and `answers` keep the stored value when the key is absent or JSON `null`. Sending `"answers": {}` replaces custom answers with an empty object. `{}` as a whole update body still rewrites the row and `updated_by`.

## Privilege and safety

Read `is_system` with `org-organization-get.sh` before an update, delete, staff change, or head change.

| Action | Non-system organization | System organization |
| --- | --- | --- |
| Update profile | `organizations:update` | `organizations:manage_system` |
| Change hierarchy head | `organizations:change_head` | `users:transfer_root` |
| Add or remove staff | `organizations:manage_staff` | `organizations:manage_system` |
| Move a staff user, or a member of the system organization, into another organization | `organizations:manage_system` and `organizations:manage_staff` | n/a (the target is not the system organization) |

The route lets an organization operator through update, head, and staff because they hold the non-system permission. The handler then returns HTTP 403 `AZN-ERR-403` with `meta.required` set to `adminOrg:organizations:manage_system` or, for a system-organization head change, `adminOrg:users:transfer_root`. An operator cannot update the system organization, change its head, add or remove its staff, or move a staff user (`is_staff`) or a system-organization member into another organization. `role.adminOrg.admin` can.

Delete refuses the whole batch when any id is the system organization: HTTP 403 `ADM_ORG-ERR-010`. There is no wildcard. Confirm each id first. An unknown id does not fail the call. `data.deleted` is how many rows were removed. Deletion removes `organization_staff` rows and publishes `organizations.organization.deleted`, plus `users.user.organization_changed` or `users.bot.organization_changed` for former members.

The system organization's status cannot be changed (`VAL-ERR-001`). Renaming it also writes `app.instance.organization_name` and, when the license is accepted, enqueues `system.instance-pulse`.

Staff rules, in check order:

1. A bot cannot be added or removed. Membership follows the accountable user. HTTP 400 `ADM_ORG-ERR-043`.
2. A protected account (account type `system`, or a standard staff user with no manager — the hierarchy root) cannot be added to a non-system organization, and cannot be removed from the system organization. HTTP 400 `ADM_ORG-ERR-039`.
3. Without `replaceExisting`, adding a user who already belongs to another organization, or whose `is_staff` flag would change, returns HTTP 409 `ADM_ORG-ERR-041` and writes nothing. `meta.conflicts` lists `userId`, `username`, `orgId`, `orgName`, `flagWillChange`, and `botCount` (those meta keys are camelCase). A user already in the target organization is not a conflict.
4. `replaceExisting: true` confirms that move: other organization membership is deleted, then the user is inserted. It does not bypass 043 or 039. The add script warns on `--help` and again on stderr when the flag or a payload sets it.
5. An external hierarchy head cannot leave while other standard members of that organization remain. HTTP 409 `ADM_ORG-ERR-045`. That applies to staff remove, and to add with `replaceExisting`, when the leaving set does not include every other standard member. If no other standard member remains, the head is cleared and the membership change proceeds. The system organization head is not cleared by that path.

Head change (`new_head_id`):

- The new head must already be a standard member of that organization. A missing user, a bot, a system account, or a user who is not in the organization is HTTP 400 `ADM_ORG-ERR-046`.
- The new head becomes a manager-less account. The previous head, and that head's other direct reports, report to the new head. An unchanged head still returns `ADM_ORG-SUC-038`.
- A blocked head leave is HTTP 409 `ADM_ORG-ERR-045`.
- After a system-organization head change there must be exactly one standard staff root. Otherwise HTTP 409 `ADM_ORG-ERR-033`.

`org-organization-staff-list.sh` does not 404 when the organization id is unknown. It returns an empty page. Use `org-organization-get.sh` when you need to know the organization exists.

## Regional forms

Call `org-organization-forms-get.sh` before create. `data.regions` lists region dictionary items. `data.active_forms` is the published organization form for each region (`region_id`, `form_id`, `version_id`, `version_number`, `definition`). `data.default_definition` is the skeleton used when a region has no published form.

When any region exists, create must send `regionId`. A missing region is HTTP 400 `ADM_ORG-ERR-014` with `meta.reason` `answer_required` and `meta.field` `region_id`. An unknown region id is HTTP 400 `VAL-ERR-001` with `meta.reason` `region_not_found` and `meta.field` `regionId`.

Create pins that region's active form version and returns only `data.org_id`. Read the pin with `org-organization-get.sh` (`form_version_id`, `form_definition`, `active_form_version_id`, `has_newer_form_version`).

To move forward onto the active form, `PUT` `formVersionId` set to the GET field `active_form_version_id` (response snake_case, request camelCase). A region change migrates onto the new region's active form even when `formVersionId` is omitted. The organization kind is forward-active: the server rejects a downgrade, a stale id, a draft, or a version from another form with HTTP 409 `ADM_ORG-ERR-019` and `meta.reason`. Update success does not return the new answers. GET again.

Custom-answer and required-core failures are HTTP 400 `ADM_ORG-ERR-014` with `meta.reason` and `meta.field`. A newly selected reference dictionary the caller cannot read uses reason `answer_dictionary_forbidden`. `contactEmail`, when set, must match the instance email pattern or the call is HTTP 400 `VAL-ERR-001`. Organization names are unique (`ADM_ORG-ERR-011`).

## Script map

- `scripts/org-organizations-list.sh` [`--page N`] [`--items-per-page N`] [`--sort-by <key>`] [`--sort-desc [true|false]`] [`--search "<text>"`] [`--status active|inactive|suspended`]... [`--region-id <uuid>`]...
- `scripts/org-organization-forms-get.sh`
- `scripts/org-organization-get.sh <org_uuid>`
- `scripts/org-organization-create.sh <payload.json>` | `-`
- `scripts/org-organization-update.sh <org_uuid> <payload.json>` | `-`
- `scripts/org-organizations-delete.sh <org_uuid> [org_uuid ...]` | `--payload <payload.json>`
- `scripts/org-organization-head-change.sh <org_uuid> <new_head_uuid>`
- `scripts/org-organization-staff-list.sh <org_uuid>` [`--page N`] [`--items-per-page N`] [`--sort-by <key>`] [`--sort-desc [true|false]`] [`--search "<text>"`]
- `scripts/org-organization-staff-add.sh <org_uuid> [--replace-existing] <user_uuid> [user_uuid ...]` | `<org_uuid> --payload <payload.json>`
- `scripts/org-organization-staff-remove.sh <org_uuid> <user_uuid> [user_uuid ...]` | `<org_uuid> --payload <payload.json>`
- `scripts/org-organizations-history-list.sh <org_uuid>` [`--category all|lifecycle|profile|head|staff`] [`--actor-id <uuid>`] [`--limit N`] [`--before-at <iso> --before-id <uuid>`]

`--help` on each script prints usage and exits 0. Delete `--help` includes the destructive warning. Staff-add `--help` includes the `replaceExisting` warning, and the script repeats that warning on stderr when the flag or the payload sets `replaceExisting` to true.

List `sort-by`: `org_name`, `org_status`, `region_name`, `contact_email`, `created_at`, `org_id`, `contact_phone`, `website`, `address`, `updated_at`, `form_version`. The server orders `is_system` first, then that column. `form_version` orders the "newer form" flag, not the version number. Any other server value falls back to `created_at`; the script refuses it.

Staff `sort-by`: `user_id`, `username`, `account_status`, `added_at`. The server default is `username`. Any other server value falls back to `username`; the script refuses it.

History `--limit` is 1..200 (server default 50, server cap 200). `--before-at` and `--before-id` are sent together or not at all. `before_at` is RFC3339 or RFC3339Nano. The first page includes `actors` when any exist. The next page uses `data.next_cursor.at` and `data.next_cursor.id`.

## Examples

```bash
bash scripts/org-organization-forms-get.sh
bash scripts/org-organizations-list.sh --status active --region-id 11111111-1111-4111-8111-111111111111
bash scripts/org-organization-get.sh 22222222-2222-4222-8222-222222222222

bash scripts/org-organization-create.sh - <<'EOF'
{"orgName":"North Office","orgStatus":"active","regionId":"11111111-1111-4111-8111-111111111111","contactEmail":"north@example.com","answers":{}}
EOF

bash scripts/org-organization-update.sh 22222222-2222-4222-8222-222222222222 - <<'EOF'
{"formVersionId":"33333333-3333-4333-8333-333333333333","answers":{}}
EOF

bash scripts/org-organization-staff-add.sh 22222222-2222-4222-8222-222222222222 44444444-4444-4444-8444-444444444444
bash scripts/org-organization-head-change.sh 22222222-2222-4222-8222-222222222222 44444444-4444-4444-8444-444444444444
bash scripts/org-organizations-history-list.sh 22222222-2222-4222-8222-222222222222 --category head
bash scripts/org-organizations-delete.sh 22222222-2222-4222-8222-222222222222
```

Confirm the organization and the user with GET and with `role-basic` directory search before delete, staff remove, `replaceExisting`, or a head change. The UUIDs above are shape examples, not records. `formVersionId` must be that organization's active version id from GET, not a made-up value.

## JWT contract

Protected requests send `Authorization: Bearer <JWT>`. The wrapper in `role-basic` caches the token, refreshes it, and retries once on `401`. Resolution order:

1. `REQUEST_SCRIPT`
2. `scripts/_lib/role-request.sh` (vendored when the skill pack is built)
3. `../../role-basic/scripts/role-request.sh` (this repository layout)

Every JSON body script sends `Content-Type: application/json`. Credentials are read from the environment or from the `role.env` file written by `role-setup.sh` (default directory `~/.agent-skills`, override with `AGENT_HOME`). Do not print `API_KEY` or the JWT.

## Non-goals

- Standard accounts, bots, passwords, groups, and API keys belong to `role-admin-org-users` and `role-admin-org-admin`. This skill does not call `/api/admin/org/users`, `/user`, `/bot`, `/groups`, `/group`, or `/api-keys`.
- `AdminOrgMgmt` settings (`adminOrg:settings:access`, `adminOrg:settings:read`, `adminOrg:settings:update`) belong to `role-admin-org-admin`.
- There is no organization history export. Do not call a history export route.
- Directory search and reference-dictionary reads used to pick a user or to understand a dictionary belong to `role-basic`.
- This API does not create the system organization and does not set `is_system`.
- `PUT /api/admin/org/organization/:id` does not change `head_user_id`.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-admin-org-users](../role-admin-org-users/SKILL.md)
- [role-admin-org-admin](../role-admin-org-admin/SKILL.md)
