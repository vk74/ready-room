# Organization admin contract

<!--
version: 0.29.16
Short description: Staff-root transfer and AdminOrgMgmt settings contract for role-admin-org-admin.
File: api-contract.md
Last release: 0.29.16

Changes in v0.29.16:
- Rejected AdminApp.Products belongs to role-admin-app-products-admin. AdminApp.Services and AdminApp.Practices belong to role-admin-app-services-admin. AdminApp.Forms belongs to role-admin-app-forms-admin.

Changes in v0.29.7:
- Initial contract: POST /api/admin/org/users/transfer-root, GET /api/core/settings, and POST /api/admin/settings/update for AdminOrgMgmt.
- ADM_ORG-ERR-037 covers sysadmins membership, metadata, and owner changes, matching UpdateGroup.
- add.only.active.users.to.groups also rejects a non-active regular-group owner (ADM_ORG-ERR-009).
-->

Reference for `role-admin-org-admin`.

Install this skill only for `role.adminOrg.admin` (*Role Organization Management Administrators*). `role.adminOrg.auditor` holds `adminOrg:settings:read:all` and does not hold `adminOrg:users:transfer_root:all` or `adminOrg:settings:update:all`. Do not install this skill for the auditor, `role.adminOrg.userHelpdesk`, `role.adminOrg.userAdmin`, `role.adminOrg.groupOperator`, `role.adminOrg.organizationOperator`, or `role.adminOrg.apiKeyOperator`.

All routes below require:

```http
Authorization: Bearer <JWT>
```

The scripts obtain the JWT through `role-request.sh`. A `401` or `AUT-ERR-401` is retried once after re-auth. Do not call `curl` against `/api/*` yourself. `GET /api/public/settings` is the public settings read used for `registration.page.enabled`. The role-basic script still goes through `role-request.sh`.

## Envelope

Success:

```json
{"success": true, "code": "ADM_ORG-SUC-031", "data": {}}
```

Failure:

```json
{"success": false, "code": "ADM_ORG-ERR-036"}
```

Failure with detail (`ADM_STG-ERR-001`, and `AZN-ERR-403` when the section or permission base is known):

```json
{"success": false, "code": "AZN-ERR-403", "meta": {"required": "adminOrg:settings:update"}}
```

The transfer body is snake_case: `user_id`, `successor_user_id`. The settings body is camelCase: `sectionPath`, `settingName`, `value`. Settings response fields are snake_case: `section_path`, `setting_name`, `is_public`. Do not send response keys back as the request body.

Every JSON body must send `Content-Type: application/json`.

## `POST /api/admin/org/users/transfer-root`

Permission `adminOrg:users:transfer_root:all`. The route gate is `authz.Require` on the base `adminOrg:users:transfer_root`. A denial is HTTP 403 `AZN-ERR-403` with `meta.required` `adminOrg:users:transfer_root`. Success HTTP 200 `ADM_ORG-SUC-031`.

```json
{
  "user_id": "11111111-1111-4111-8111-111111111111",
  "successor_user_id": "22222222-2222-4222-8222-222222222222"
}
```

Success `data`:

```json
{
  "user_id": "11111111-1111-4111-8111-111111111111",
  "successor_user_id": "22222222-2222-4222-8222-222222222222"
}
```

The UUIDs above are shape examples, not records.

What the transaction does:

1. The current id must be the staff root: a row in `users_standard_profiles`, `account_type` `standard`, `is_staff` true, and `manager_user_id` null. Otherwise HTTP 400 `ADM_ORG-ERR-036`.
2. The successor must be a different standard account with `is_staff` true. Otherwise HTTP 400 `ADM_ORG-ERR-035`. The script refuses identical UUIDs before the request. The server maps identical ids to the same `ADM_ORG-ERR-035`.
3. The successor's `manager_user_id` is cleared. Other direct reports of the current root are reparented to the successor. The current root then reports to the successor.
4. After that, exactly one standard-staff account may have a null manager. Otherwise HTTP 409 `ADM_ORG-ERR-033`.
5. When a system organization exists and its `head_user_id` is not already the successor, the head is set to the successor in the same transaction.

A bind failure is HTTP 400 `ADM_ORG-ERR-001`. A failed UUID validation is HTTP 400 `VAL-ERR-001`. A database failure is HTTP 500 `SYS-ERR-500` and the transaction is rolled back.

This handler does not return `ADM_ORG-ERR-030`, `ADM_ORG-ERR-031`, `ADM_ORG-ERR-032`, or `ADM_ORG-ERR-034`. Those codes belong to other manager writes.

Read the current root with `GET /api/admin/org/users/manager-root` (`adminOrg:users:read`, success `ADM_ORG-SUC-012`). `data.root` has `user_id`, `username`, and `display_name`. `data.system_organization` has `org_id` and `org_name`. `ADM_ORG-SUC-012` is also used by other organization reads. This skill does not wrap that GET.

Changing the head of a non-system organization is `PUT /api/admin/org/organization/<id>/head` in `role-admin-org-organizations`, permission `adminOrg:organizations:change_head`. The system organization on that same route requires `adminOrg:users:transfer_root`.

## `GET /api/core/settings`

Success HTTP 200 `STG-SUC-002`. Returns non-public settings (`is_public=false`) the caller may read, plus their defaults:

```json
{
  "success": true,
  "code": "STG-SUC-002",
  "data": {
    "settings": {
      "AdminOrgMgmt": {
        "add.only.active.users.to.groups": false,
        "users.change.username.enabled": false
      }
    },
    "defaults": {
      "AdminOrgMgmt": {
        "add.only.active.users.to.groups": true,
        "users.change.username.enabled": false
      }
    }
  }
}
```

The values above are the fresh-database seed: current value versus catalog `default_value`. A changed installation returns the stored value under `data.settings` and the catalog default under `data.defaults`.

`data.settings` and `data.defaults` are nested `section_path` -> `setting_name` -> value. The handler drops sections the caller may not read. The script prints this envelope unchanged, so other readable sections are present too.

`AdminOrgMgmt` is readable with `adminOrg:settings:read:all`. It is not readable with `settings:read:common` alone. The bulk GET itself is allowed for an empty section when the caller has `settings:read:common`. The section filter then omits `AdminOrgMgmt` for a caller who lacks `adminOrg:settings:read:all`. `role.adminOrg.admin` and `role.adminOrg.auditor` both hold that read grant. This skill is still not installed for the auditor, because the auditor cannot update settings or transfer the root.

`registration.page.enabled` is `is_public=true`. It is stored in the public settings set and is absent from `GET /api/core/settings`, including `data.defaults`. Read it with `role-basic` `scripts/core-public-settings-get.sh` (`GET /api/public/settings`, success `STG-SUC-001`).

A service failure is HTTP 500 `SYS-ERR-500`.

## `POST /api/admin/settings/update`

Permission for `AdminOrgMgmt`: `adminOrg:settings:update:all`. The middleware maps the section prefix to `adminOrg:settings` and requires `adminOrg:settings:update`. A denial is HTTP 403 `AZN-ERR-403` with `meta.required` `adminOrg:settings:update`. Success HTTP 200 `ADM_STG-SUC-001`. One key per call. Omitted keys are left as they are.

```json
{
  "sectionPath": "AdminOrgMgmt",
  "settingName": "add.only.active.users.to.groups",
  "value": true
}
```

Success `data`:

```json
{
  "section_path": "AdminOrgMgmt",
  "setting_name": "add.only.active.users.to.groups",
  "value": true,
  "is_public": false
}
```

`registration.page.enabled` uses the same body. Its success `is_public` is `true`.

`value: null` fails JSON Schema validation: HTTP 400 `ADM_STG-ERR-001` with `meta.reason`. The script rejects `null` before the request. A value that is not a JSON boolean is the same server code. The script rejects those before the request as well.

An unknown `sectionPath` + `settingName` pair is HTTP 404 `ADM_STG-ERR-002`. A body that is not JSON, or an empty `sectionPath` or `settingName`, is HTTP 400 `VAL-ERR-400`. An unknown section prefix is HTTP 403 `AZN-ERR-403` with no `meta`. The script rejects every section other than `AdminOrgMgmt` before the request.

### `AdminOrgMgmt` keys

All three are JSON booleans. The script allows only these names.

| Key | `is_public` | Seeded value | Catalog default | Meaning |
| --- | --- | --- | --- | --- |
| `add.only.active.users.to.groups` | `false` | `false` | `true` | When true, group membership adds and regular-group owner changes accept only accounts whose status is active (`ADM_ORG-ERR-009`) |
| `users.change.username.enabled` | `false` | `false` | `false` | When true, a signed-in account may change its own username |
| `registration.page.enabled` | `true` | `false` | `false` | Self-registration page. Public. Not in `GET /api/core/settings` |

## Error codes

| Code | HTTP | When | What to do |
| --- | --- | --- | --- |
| `ADM_ORG-SUC-031` | 200 | Staff root transferred | Read `data.user_id` and `data.successor_user_id` |
| `STG-SUC-002` | 200 | Standard settings read | Read `data.settings` and `data.defaults`. The public registration key is absent |
| `STG-SUC-001` | 200 | Public settings read, via role-basic | Where `registration.page.enabled` actually is |
| `ADM_STG-SUC-001` | 200 | One setting updated | Read `data.value` and `data.is_public` |
| `ADM_ORG-ERR-001` | 400 | Transfer body did not bind | Send `user_id` and `successor_user_id` as JSON strings |
| `VAL-ERR-001` | 400 | Transfer UUIDs failed validation | Send two UUID strings |
| `ADM_ORG-ERR-035` | 400 | Successor is missing, not standard staff, or the same id as the current root | Pick a different standard staff account |
| `ADM_ORG-ERR-036` | 400 | `user_id` is not the current staff root | Read `GET /api/admin/org/users/manager-root` and use `data.root.user_id` |
| `ADM_ORG-ERR-033` | 409 | The write would not leave exactly one staff root | Stop and inspect the staff tree |
| `ADM_STG-ERR-001` | 400 | Value failed JSON Schema. `meta.reason` is set | Send a JSON boolean. Do not send `null` |
| `ADM_STG-ERR-002` | 404 | Section and name are not a stored setting | Use one of the three `AdminOrgMgmt` keys |
| `VAL-ERR-400` | 400 | Settings body is not JSON, or `sectionPath` / `settingName` is empty | Send the camelCase body |
| `AZN-ERR-403` | 403 | Missing permission. `meta.required` is `adminOrg:users:transfer_root` or `adminOrg:settings:update` when the section is known | Stop. The auditor role cannot call transfer or update |
| `AUT-ERR-401` | 401 | Missing, invalid, or stale JWT | `role-request.sh` re-authenticates once |
| `SYS-ERR-500` | 500 | Database or unexpected failure | The transfer transaction is rolled back when it failed before commit |

`ADM_ORG-ERR-037`, `ADM_ORG-ERR-038`, `PWD-ERR-403`, and `AKEY-ERR-007` are the `sysadmins` boundary on routes this skill does not wrap. `ADM_ORG-ERR-037` is the guard for modifying `sysadmins` membership, metadata, or owner, matching `UpdateGroup`. They are documented in [the skill](../SKILL.md). An admin password reset of a bot also returns `PWD-ERR-403`.

## Non-goals

- User, bot, group, organization, and API-key routes belong to `role-admin-org-users`, `role-admin-org-groups`, `role-admin-org-organizations`, and `role-admin-org-api-keys`.
- `GET /api/admin/org/users/manager-root` is not wrapped here.
- `PUT /api/admin/org/organization/<id>/head` is not wrapped here. Non-system heads use `adminOrg:organizations:change_head`. The system organization head on that route uses `adminOrg:users:transfer_root`.
- `GET /api/public/settings` belongs to `role-basic` `scripts/core-public-settings-get.sh`.
- `Application.*` (including `Application.Security.ApiKeys`), `Work.*`, `AdminApp.Products`, `AdminApp.Services`, `AdminApp.Forms`, and `AdminApp.Practices` are rejected by `org-settings-update.sh` before the request. Work updates belong to `role-work-admin`. `AdminApp.Services` and `AdminApp.Practices` belong to `role-admin-app-services-admin`. `AdminApp.Forms` belongs to `role-admin-app-forms-admin`. `AdminApp.Products` belongs to `role-admin-app-products-admin`. `Application.*` updates require `system:settings:update:all`.
- Password reset, including `PWD-ERR-403` for a system account or a bot, is not wrapped here.
