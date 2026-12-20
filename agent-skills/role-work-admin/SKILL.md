---
name: role-work-admin
description: >
  Bulk-deletes Work service requests, manual tasks, approvals, and acceptances,
  and reads or updates Work.Visibility, Work.Retention, and Work.Fs.Quotas.
  Use for a bot in role.work.admin or role.work.servicePracticeManager.
  Do not install this skill for role.work.serviceCoordinator or role.work.auditor.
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

# role-work-admin

<!--
version: 0.29.16
Short description: Bulk delete and Work settings for Work administrators and practice managers.
File: SKILL.md
Last release: 0.29.16

Changes in v0.29.16:
- AdminApp.Services and AdminApp.Practices belong to role-admin-app-services-admin. AdminApp.Forms belongs to role-admin-app-forms-admin. AdminApp.Products belongs to role-admin-app-products-admin.

Changes in v0.28.18:
- Initial skill: four bulk-delete scripts and Work.Visibility, Work.Retention, and Work.Fs.Quotas read/update.
- role.work.admin holds every work permission. role.work.servicePracticeManager holds the four deletes and Work settings, and not the decision, cancel, or requester-attachment overrides.
- role.work.serviceCoordinator and role.work.auditor must not install this skill.
-->

Bulk delete and Work module settings for `role.work.admin` (*Role Work Administrators*) and `role.work.servicePracticeManager` (*Role Work Service Practice Managers*).

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Who installs this skill

| Role | Display name | This skill |
| --- | --- | --- |
| `role.work.admin` | Role Work Administrators | Install. Holds all 66 `work:*` permissions. |
| `role.work.servicePracticeManager` | Role Work Service Practice Managers | Install. Holds the four bulk deletes and `Work.*` settings. |
| `role.work.serviceCoordinator` | Role Work Service Coordinators | Do not install. No delete and no `Work.*` settings update. |
| `role.work.auditor` | Role Work Auditors | Do not install. Read-only oversight, including `work:settings:read:all`. No delete and no `work:settings:update:all`. |

`role.work.admin` is granted every permission whose module is `work`. That includes the four `delete:all` keys, `work:settings:update:all`, and these administrative overrides, which the practice manager does not hold:

- `work:approvals:update:all` — `can_manage` is true on every approval. Decide with `role-work-approvals` `scripts/work-approvals-update.sh`. This skill does not wrap that PATCH.
- `work:acceptances:update:all` — `can_manage` is true on every acceptance. Decide with `role-work-acceptances` `scripts/work-acceptances-update.sh`.
- `work:requests:cancel:all` — cancel any open service request with `role-work-service-requests` `scripts/work-requests-cancel.sh`.
- `work:requests:attachments_requester:update:all` — change requester attachments on any open service request. That route is not wrapped here.

`role.work.servicePracticeManager` holds the coordinator operational grants plus `work:requests:delete:all`, `work:manual_tasks:delete:all`, `work:approvals:delete:all`, `work:acceptances:delete:all`, `work:settings:access`, `work:settings:read:all`, and `work:settings:update:all`. It does not hold the four override permissions above. A practice manager can delete an approval or an acceptance and cannot decide one assigned to someone else.

## Role composition

Install the whole set for either target role. Scopes are not duplicated:

1. `role-basic` — JWT, directory search, reference dictionaries, notifications, discussion, and `/api/fs`
2. `role-work-service-requests` — request queue, work tab, watchers, cancel
3. `role-work-manual-activities` — manual tasks
4. `role-work-approvals` — approvals
5. `role-work-acceptances` — acceptances
6. `role-work-admin` — this skill (bulk delete and `Work.*` settings)

## Scope

| Script | Method and route | Success | Permission |
| --- | --- | --- | --- |
| `scripts/work-requests-delete.sh` | `POST /api/work/requests/delete` | `WORK-SUC-005` | `work:requests:delete:all` |
| `scripts/work-manual-tasks-delete.sh` | `POST /api/work/activities/manual-tasks/delete` | `WORK_MT-SUC-004` | `work:manual_tasks:delete:all` |
| `scripts/work-approvals-delete.sh` | `POST /api/work/activities/approvals/delete` | `WORK_AP-SUC-004` | `work:approvals:delete:all` |
| `scripts/work-acceptances-delete.sh` | `POST /api/work/activities/acceptances/delete` | `WORK_AC-SUC-004` | `work:acceptances:delete:all` |
| `scripts/work-settings-get.sh` | `GET /api/core/settings` | `STG-SUC-002` | standard settings the account may read |
| `scripts/work-settings-update.sh` | `POST /api/admin/settings/update` | `ADM_STG-SUC-001` | `work:settings:update:all` |

The delete body is `{"ids":["<uuid>", ...]}` with `Content-Type: application/json`. One to 100 ids. The update body is `{"sectionPath","settingName","value"}`.

## Destructive-action guardrails

Bulk delete is permanent. There is no wildcard and no "delete all" flag.

1. Read the row with the practice skill and confirm the id is the one you mean:
   - service request: `role-work-service-requests` `scripts/work-requests-get.sh <uuid>`
   - manual task: `role-work-manual-activities` `scripts/work-manual-tasks-get.sh <uuid>`
   - approval: `role-work-approvals` `scripts/work-approvals-get.sh <uuid>`
   - acceptance: `role-work-acceptances` `scripts/work-acceptances-get.sh <uuid>`
2. Pass only those UUIDs. `*`, `all`, and any non-UUID are refused before the request is sent.
3. Deleting a service request removes the request rows, deletes the contextual entity chats (`entity_type` `service_request`), and schedules removal of `service_request`, `service_request_support`, and `comm_message` files. It publishes `work.service_request.deleted` for each row that existed.
4. Deleting a manual task schedules `manual_task` files and publishes `work.manual_task.deleted`. Deleting an acceptance schedules `acceptance` files and publishes `work.acceptance.deleted`. Approvals have no file entity; deletion publishes `work.approval.deleted`.
5. An id that is not in the table does not fail the call. `data.deleted_count` is how many rows were removed. Duplicate arguments are sent once. More than 100 arguments is refused, matching the server limit on the raw array.
6. The four delete routes also require the Work module to be enabled. A disabled module returns `WORK-ERR-403-MODULE-DISABLED`.
7. Settings updates change one key. Read with `work-settings-get.sh` (and the public settings script for `Work.Visibility`) before writing. Do not send `null`.

## Work settings

`work-settings-update.sh` accepts only these section paths. Any other path, including `AdminApp.Services`, is rejected before the request is sent.

`Work.Visibility` keys are booleans and `is_public=true`. They are **not** in `GET /api/core/settings`. Read them with `role-basic` `scripts/core-public-settings-get.sh` (`GET /api/public/settings`). Keys: `work-items`, `quotations`, `service-requests`, `incidents`, `problems`, `changes`, `activities`.

`Work.Retention` keys are integers `1..3650`, `is_public=false`. They are in `GET /api/core/settings`. Keys: `retention.days.service_request`, `retention.days.manual_task`, `retention.days.approval`, `retention.days.acceptance`. Default 365.

`Work.Fs.Quotas` keys are integers, `is_public=false`, and are in `GET /api/core/settings`:

| Key | Range | Default |
| --- | --- | --- |
| `entity.max.bytes` | integer `>= 0` (`0` = unlimited) | `104857600` |
| `entity.max.count` | integer `1..200` | `20` |
| `user.per.day.max.bytes` | integer `>= 0` (`0` = unlimited) | `1073741824` |
| `module.total.storage.max.bytes` | integer `>= 0` (`0` = unlimited) | `0` |

`work-settings-get.sh` prints the whole standard envelope, not a Work-only slice. `Work.Retention` and `Work.Fs.Quotas` are included when the caller may read Work. Other readable sections (Application, AdminApp.Practices, and the rest allowed by `settings:read:common` or a section read grant) are included too. Unknown setting keys are rejected by `work-settings-update.sh`.

## Script map

- `scripts/work-requests-delete.sh <uuid> [uuid ...]`
- `scripts/work-manual-tasks-delete.sh <uuid> [uuid ...]`
- `scripts/work-approvals-delete.sh <uuid> [uuid ...]`
- `scripts/work-acceptances-delete.sh <uuid> [uuid ...]`
- `scripts/work-settings-get.sh`
- `scripts/work-settings-update.sh <sectionPath> <settingName> <jsonValue>`

`--help` on each script prints usage. Delete `--help` includes the destructive warning. JSON values are raw JSON (`true`, `false`, `180`), not a quoted JSON string.

## Examples

```bash
bash scripts/work-settings-get.sh
bash scripts/work-settings-update.sh Work.Visibility service-requests false
bash scripts/work-settings-update.sh Work.Retention retention.days.service_request 180
bash scripts/work-settings-update.sh Work.Fs.Quotas entity.max.count 20

bash scripts/work-requests-delete.sh 11111111-1111-4111-8111-111111111111
bash scripts/work-manual-tasks-delete.sh 22222222-2222-4222-8222-222222222222
bash scripts/work-approvals-delete.sh 33333333-3333-4333-8333-333333333333
bash scripts/work-acceptances-delete.sh 44444444-4444-4444-8444-444444444444
```

Confirm those ids with the practice-skill GET scripts before the delete calls. The UUIDs above are shape examples, not records.

## JWT contract

Protected requests send `Authorization: Bearer <JWT>`. The wrapper in `role-basic` caches the token, refreshes it, and retries once on `401`. Resolution order:

1. `REQUEST_SCRIPT`
2. `scripts/_lib/role-request.sh` (vendored when the skill pack is built)
3. `../../role-basic/scripts/role-request.sh` (this repository layout)

Every JSON body script sends `Content-Type: application/json`. Credentials are read from the environment or from the `role.env` file written by `role-setup.sh` (default directory `~/.agent-skills`, override with `AGENT_HOME`). Do not print `API_KEY` or the JWT.

## Non-goals

- `AdminApp.*` design-time settings: `AdminApp.Services` and `AdminApp.Practices` belong to `role-admin-app-services-admin`. `AdminApp.Forms` belongs to `role-admin-app-forms-admin`. `AdminApp.Products` belongs to `role-admin-app-products-admin`. This skill rejects those section paths.
- Operational create, read, and update of requests, manual tasks, approvals, and acceptances belong to `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`.
- Discussion, file upload, and history belong to `role-basic`.
- Reading public `Work.Visibility` values belongs to `role-basic` `scripts/core-public-settings-get.sh`, not to `GET /api/core/settings`.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-work-service-requests](../role-work-service-requests/SKILL.md)
- [role-work-manual-activities](../role-work-manual-activities/SKILL.md)
- [role-work-approvals](../role-work-approvals/SKILL.md)
- [role-work-acceptances](../role-work-acceptances/SKILL.md)
