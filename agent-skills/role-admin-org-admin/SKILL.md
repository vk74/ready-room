---
name: role-admin-org-admin
description: >
  Transfers the staff hierarchy root and reads or updates AdminOrgMgmt
  settings. Use for a bot in role.adminOrg.admin. Do not install this skill
  for role.adminOrg.auditor, role.adminOrg.userHelpdesk,
  role.adminOrg.userAdmin, role.adminOrg.groupOperator,
  role.adminOrg.organizationOperator, or role.adminOrg.apiKeyOperator.
last_release: "0.29.16"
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

# role-admin-org-admin

<!--
version: 0.29.16
Short description: Staff-root transfer and AdminOrgMgmt settings for organization administrators.
File: SKILL.md
Last release: 0.29.16

Changes in v0.29.16:
- Settings rejection messages name role-admin-app-products-admin for AdminApp.Products, role-admin-app-services-admin for AdminApp.Services and AdminApp.Practices, and role-admin-app-forms-admin for AdminApp.Forms.

Changes in v0.29.7:
- Initial skill: transfer the staff hierarchy root, and read or update the three AdminOrgMgmt booleans.
- role.adminOrg.admin installs role-basic, the four domain skills, and this skill.
- role.adminOrg.auditor can read AdminOrgMgmt standard settings and must not install this skill.
- The sysadmins guard covers membership, metadata, and owner changes (ADM_ORG-ERR-037), matching UpdateGroup.
- add.only.active.users.to.groups also limits regular-group owner changes to active accounts (ADM_ORG-ERR-009).
-->

Staff hierarchy root transfer and `AdminOrgMgmt` settings for `role.adminOrg.admin` (*Role Organization Management Administrators*).

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Who installs this skill

| Role | Display name | This skill |
| --- | --- | --- |
| `role.adminOrg.admin` | Role Organization Management Administrators | Install. Holds every `adminOrg:*` permission, including `adminOrg:users:transfer_root:all` and `adminOrg:settings:update:all`. |
| `role.adminOrg.auditor` | Role Organization Management Auditors | Do not install. Read-only. Holds `adminOrg:settings:read:all`. Does not hold `adminOrg:users:transfer_root:all` or `adminOrg:settings:update:all`. |
| `role.adminOrg.userHelpdesk` | Role User Accounts Helpdesk | Do not install. |
| `role.adminOrg.userAdmin` | Role User Accounts Administrators | Do not install. No root transfer and no organization settings. |
| `role.adminOrg.groupOperator` | Role Group Operators | Do not install. |
| `role.adminOrg.organizationOperator` | Role Organization Operators | Do not install. No system organization, no root transfer, and no organization settings. |
| `role.adminOrg.apiKeyOperator` | Role API Key Operators | Do not install. |

## Role composition

Install the whole set for `role.adminOrg.admin`. Scopes are not duplicated:

1. `role-basic` — JWT, directory search, reference dictionaries, notifications, discussion, and `/api/fs`
2. `role-admin-org-users` — standard accounts and bots
3. `role-admin-org-groups` — groups
4. `role-admin-org-organizations` — organizations
5. `role-admin-org-api-keys` — bot API keys
6. `role-admin-org-admin` — this skill (root transfer and `AdminOrgMgmt`)

## Privileged governance

`role.adminOrg.admin` holds these grants. The scripts that perform the work live in the domain skills. This skill does not wrap them again.

| Permission | What it allows | Where |
| --- | --- | --- |
| `adminOrg:users:manage_roles:all` | Assign or revoke system role groups | `role-admin-org-users` and `role-admin-org-groups` |
| `adminOrg:groups:manage_system:all` | Update metadata and owner of system groups | `role-admin-org-groups` |
| `adminOrg:organizations:manage_system:all` | Update system organization metadata and staff, and move staff out of the system organization | `role-admin-org-organizations` |
| `adminOrg:apikeys:manage_privileged:all` | Issue, rotate, revoke, and delete API keys for privileged bots | `role-admin-org-api-keys` |
| `adminOrg:users:transfer_root:all` | Transfer the staff hierarchy root | this skill's `scripts/org-users-transfer-root.sh` |

Changing the head of a non-system organization uses `adminOrg:organizations:change_head:all` in `role-admin-org-organizations`. Changing the head of the system organization uses `adminOrg:users:transfer_root:all` on `PUT /api/admin/org/organization/<id>/head`. `org-users-transfer-root.sh` also writes that system organization head to the successor in the same transaction.

Hard `sysadmins` boundary. An active membership in `sysadmins` is still required, even for `role.adminOrg.admin`, for all of the following:

- modifying `sysadmins` membership, metadata, or owner (`ADM_ORG-ERR-037`, matching `UpdateGroup`)
- modifying privileged fields of an `account_type=system` account (`ADM_ORG-ERR-038`)
- resetting the password of an `account_type=system` account (`PWD-ERR-403`)
- issuing, rotating, revoking, or deleting API keys of a bot in `sysadmins` (`AKEY-ERR-007`)

`PWD-ERR-403` is also returned when an admin password reset targets a bot. Password reset is not wrapped in this skill.

## Scope

| Script | Method and route | Success | Permission |
| --- | --- | --- | --- |
| `scripts/org-users-transfer-root.sh` | `POST /api/admin/org/users/transfer-root` | `ADM_ORG-SUC-031` | `adminOrg:users:transfer_root:all` |
| `scripts/org-settings-get.sh` | `GET /api/core/settings` | `STG-SUC-002` | standard settings the account may read |
| `scripts/org-settings-update.sh` | `POST /api/admin/settings/update` | `ADM_STG-SUC-001` | `adminOrg:settings:update:all` |

The transfer body is `{"user_id","successor_user_id"}`. The update body is `{"sectionPath","settingName","value"}` with `sectionPath` `AdminOrgMgmt`.

## AdminOrgMgmt settings

`org-settings-update.sh` accepts only `AdminOrgMgmt`. Any other section path, including `Application.Security.ApiKeys`, `Work.Visibility`, and `AdminApp.*`, is rejected before the request is sent.

| Key | JSON type | `is_public` | Seeded value | Catalog default | How to read |
| --- | --- | --- | --- | --- | --- |
| `add.only.active.users.to.groups` | boolean | `false` | `false` | `true` | `org-settings-get.sh` |
| `users.change.username.enabled` | boolean | `false` | `false` | `false` | `org-settings-get.sh` |
| `registration.page.enabled` | boolean | `true` | `false` | `false` | `role-basic` `scripts/core-public-settings-get.sh` |

`add.only.active.users.to.groups` limits group membership adds and regular-group owner changes (`ADM_ORG-ERR-009`) to accounts whose status is active. On a fresh database `data.settings` is `false` and `data.defaults` is `true`. Do not treat the catalog default as the live value.

`users.change.username.enabled` allows a signed-in account to change its own username.

`registration.page.enabled` is the self-registration page. It is public, so it is absent from `GET /api/core/settings`. Update it with this skill. Read it with `GET /api/public/settings` (`STG-SUC-001`).

`org-settings-get.sh` prints the whole standard envelope, not an AdminOrgMgmt-only slice. `AdminOrgMgmt` is present when the caller has `adminOrg:settings:read:all`. `settings:read:common` does not include this section. Other readable sections are included too. Unknown setting keys are rejected by `org-settings-update.sh`. Do not send `null`.

## Script map

- `scripts/org-users-transfer-root.sh <current_root_uuid> <successor_uuid>`
- `scripts/org-settings-get.sh`
- `scripts/org-settings-update.sh <settingName> <true|false>`
- `scripts/org-settings-update.sh AdminOrgMgmt <settingName> <true|false>`
- `scripts/org-settings-update.sh <sectionPath> <settingName> <jsonValue>`

`--help` on each script prints usage. Transfer `--help` includes the governance warning. JSON values are raw JSON (`true`, `false`), not a quoted JSON string. The two-argument update form sets `sectionPath` to `AdminOrgMgmt`.

## Examples

```bash
bash scripts/org-settings-get.sh
bash scripts/org-settings-update.sh add.only.active.users.to.groups true
bash scripts/org-settings-update.sh AdminOrgMgmt users.change.username.enabled false
bash scripts/org-settings-update.sh AdminOrgMgmt registration.page.enabled false

bash scripts/org-users-transfer-root.sh \
  11111111-1111-4111-8111-111111111111 \
  22222222-2222-4222-8222-222222222222
```

Confirm the current root with `GET /api/admin/org/users/manager-root` before the transfer. The UUIDs above are shape examples, not records. Read `registration.page.enabled` with `role-basic` `scripts/core-public-settings-get.sh` before changing it.

## JWT contract

Protected requests send `Authorization: Bearer <JWT>`. The wrapper in `role-basic` caches the token, refreshes it, and retries once on `401`. Resolution order:

1. `REQUEST_SCRIPT`
2. `scripts/_lib/role-request.sh` (vendored when the skill pack is built)
3. `../../role-basic/scripts/role-request.sh` (this repository layout)

Every JSON body script sends `Content-Type: application/json`. Credentials are read from the environment or from the `role.env` file written by `role-setup.sh` (default directory `~/.agent-skills`, override with `AGENT_HOME`). Do not print `API_KEY` or the JWT.

## Non-goals

- User, bot, group, organization, and API-key operations belong to `role-admin-org-users`, `role-admin-org-groups`, `role-admin-org-organizations`, and `role-admin-org-api-keys`.
- `GET /api/admin/org/users/manager-root` requires `adminOrg:users:read` and returns `ADM_ORG-SUC-012` (`data.root`, `data.system_organization`). This skill does not wrap that route. Read it before transfer. `ADM_ORG-SUC-012` is also used by other organization reads, so match the route as well as the code.
- `GET /api/public/settings` for `registration.page.enabled` belongs to `role-basic` `scripts/core-public-settings-get.sh`.
- `Application.*`, `Work.*`, and `AdminApp.*` settings are rejected by `org-settings-update.sh`.
- Password reset is not wrapped here.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-admin-org-users](../role-admin-org-users/SKILL.md)
- [role-admin-org-groups](../role-admin-org-groups/SKILL.md)
- [role-admin-org-organizations](../role-admin-org-organizations/SKILL.md)
- [role-admin-org-api-keys](../role-admin-org-api-keys/SKILL.md)
