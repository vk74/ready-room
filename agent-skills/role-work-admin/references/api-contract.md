# Work admin API contract

<!--
version: 0.29.16
Short description: Bulk-delete and Work settings contract for role-work-admin.
File: api-contract.md
Last release: 0.29.16

Changes in v0.29.16:
- Rejected AdminApp.Services and AdminApp.Practices belong to role-admin-app-services-admin. AdminApp.Forms belongs to role-admin-app-forms-admin. AdminApp.Products belongs to role-admin-app-products-admin.

Changes in v0.28.18:
- Initial contract: four bulk-delete routes, GET /api/core/settings, and POST /api/admin/settings/update for Work.Visibility, Work.Retention, and Work.Fs.Quotas.
-->

Reference for `role-work-admin`.

Install this skill only for `role.work.admin` (*Role Work Administrators*, all 66 `work:*` permissions) or `role.work.servicePracticeManager` (*Role Work Service Practice Managers*, the four bulk deletes plus Work settings). `role.work.serviceCoordinator` and `role.work.auditor` do not have delete or `work:settings:update:all` and must not install this skill. The auditor does hold `work:settings:read:all`.

All routes below that are under `/api/work`, `/api/core`, or `/api/admin` require:

```http
Authorization: Bearer <JWT>
```

The scripts obtain the JWT through `role-request.sh`. A `401` or `AUT-ERR-401` is retried once after re-auth. Do not call `curl` against `/api/*` yourself. `GET /api/public/settings` is the public settings read used for `Work.Visibility`; the role-basic script still goes through `role-request.sh`.

## Envelope

Success:

```json
{"success": true, "code": "WORK-SUC-005", "data": {}}
```

Failure:

```json
{"success": false, "code": "VAL-ERR-001"}
```

Failure with detail (`ADM_STG-ERR-001`, and `AZN-ERR-403` when the section or permission base is known):

```json
{"success": false, "code": "AZN-ERR-403", "meta": {"required": "work:requests:delete"}}
```

Delete request bodies use `ids` (lowercase). Settings request bodies are camelCase: `sectionPath`, `settingName`, `value`. Response fields are snake_case: `deleted_count`, `section_path`, `setting_name`, `is_public`. Do not send response keys back as the request body.

Every JSON body must send `Content-Type: application/json`.

## Bulk delete

Shared request. `ids` is required, length 1..100, each element a UUID. The server drops duplicates after that length check. An id that is not a row does not fail the call and does not increase `deleted_count`. The scripts reject a non-UUID, `*`, `all`, and a count outside 1..100, then send unique lowercase ids.

```json
{"ids": ["3f1c2a40-7b1e-4a1a-9c1a-111111111111", "9a2b3c4d-5e6f-4a7b-8c9d-222222222222"]}
```

Success `data`:

```json
{"deleted_count": 2}
```

The route gate is `authz.Require` on the permission base (`work:requests:delete`, `work:manual_tasks:delete`, `work:approvals:delete`, `work:acceptances:delete`). The seeded grant that satisfies the gate is the `:all` key named below. A denial is HTTP 403 `AZN-ERR-403` with `meta.required` set to that base (without `:all`). The same routes require the Work module. When it is disabled the code is `WORK-ERR-403-MODULE-DISABLED` (HTTP 403).

A bind failure is HTTP 400 `REQ-ERR-001`. A failed `ids` validation (missing, empty, more than 100, or a non-UUID) is HTTP 400 `VAL-ERR-001`. A database or file-schedule failure is HTTP 500 `SYS-ERR-500` and the transaction is rolled back. When file storage is not initialized, file scheduling is skipped and the row delete still commits.

### `POST /api/work/requests/delete`

Permission `work:requests:delete:all`. Success HTTP 200 `WORK-SUC-005`.

For each existing service request, in one transaction:

- schedules removal of `service_request` files and `service_request_support` files
- schedules removal of `comm_message` files on the contextual entity chat
- deletes those entity chats (`kind` `entity`, `entity_type` `service_request`)
- deletes the `app.service_requests` rows
- publishes `work.service_request.deleted` for each row that existed

### `POST /api/work/activities/manual-tasks/delete`

Permission `work:manual_tasks:delete:all`. Success HTTP 200 `WORK_MT-SUC-004`.

Schedules removal of `manual_task` files, deletes the `app.activity_manual_tasks` rows, and publishes `work.manual_task.deleted` for each row that existed.

### `POST /api/work/activities/approvals/delete`

Permission `work:approvals:delete:all`. Success HTTP 200 `WORK_AP-SUC-004`.

Approvals have no file entity. Deletes the `app.activity_approvals` rows and publishes `work.approval.deleted` for each row that existed.

### `POST /api/work/activities/acceptances/delete`

Permission `work:acceptances:delete:all`. Success HTTP 200 `WORK_AC-SUC-004`.

Schedules removal of `acceptance` files, deletes the `app.activity_acceptances` rows, and publishes `work.acceptance.deleted` for each row that existed.

## `GET /api/core/settings`

Success HTTP 200 `STG-SUC-002`. Returns non-public settings (`is_public=false`) the caller may read, plus their defaults:

```json
{
  "success": true,
  "code": "STG-SUC-002",
  "data": {
    "settings": {
      "Work.Retention": {
        "retention.days.service_request": 365,
        "retention.days.manual_task": 365,
        "retention.days.approval": 365,
        "retention.days.acceptance": 365
      },
      "Work.Fs.Quotas": {
        "entity.max.bytes": 104857600,
        "entity.max.count": 20,
        "user.per.day.max.bytes": 1073741824,
        "module.total.storage.max.bytes": 0
      }
    },
    "defaults": {}
  }
}
```

`data.settings` and `data.defaults` are nested `section_path` -> `setting_name` -> value. The handler drops sections the caller may not read. The script prints this envelope unchanged, so other readable sections are present too.

`Work.Visibility` is `is_public=true` on every key. Those rows are stored in the public settings set and are **absent** from `GET /api/core/settings`. Read them with `role-basic` `scripts/core-public-settings-get.sh` (`GET /api/public/settings`, success `STG-SUC-001`).

The Work prefix is readable with `work:settings:read:all` and also with `settings:read:common` (every account in `role.users.registered`). Update is not. `POST /api/admin/settings/update` for a `Work.*` section requires `work:settings:update:all`.

## `POST /api/admin/settings/update`

Permission for these sections: `work:settings:update:all`. Success HTTP 200 `ADM_STG-SUC-001`. One key per call. Omitted keys are left as they are.

```json
{
  "sectionPath": "Work.Retention",
  "settingName": "retention.days.service_request",
  "value": 180
}
```

Success `data` (snake_case):

```json
{
  "section_path": "Work.Retention",
  "setting_name": "retention.days.service_request",
  "value": 180,
  "is_public": false
}
```

`value: null` fails JSON Schema validation: HTTP 400 `ADM_STG-ERR-001` with `meta.reason`. The script rejects `null` before the request. A value of the wrong JSON type, or an integer outside the range below, is the same server code. The script rejects those before the request as well.

An unknown `sectionPath` + `settingName` pair is HTTP 404 `ADM_STG-ERR-002`. A body that is not JSON, or an empty `sectionPath` or `settingName`, is HTTP 400 `VAL-ERR-400`. A Work section the caller may not update is HTTP 403 `AZN-ERR-403` with `meta.required` `work:settings:update`.

`work-settings-update.sh` allows only the three section paths below. `AdminApp.Services` and `AdminApp.Practices` (including a dotted suffix such as `AdminApp.Services.Fs.Quotas`) are rejected with a message that they belong to `role-admin-app-services-admin`. `AdminApp.Forms` is rejected with a message that it belongs to `role-admin-app-forms-admin`. `AdminApp.Products` is rejected with a message that it belongs to `role-admin-app-products-admin`.

### `Work.Visibility` (boolean, `is_public=true`)

| Key | Default |
| --- | --- |
| `work-items` | `true` |
| `quotations` | `true` |
| `service-requests` | `true` |
| `incidents` | `false` |
| `problems` | `false` |
| `changes` | `false` |
| `activities` | `true` |

`true` shows that root or practice folder in the Work module tree.

### `Work.Retention` (integer 1..3650, `is_public=false`)

| Key | Default | Rows |
| --- | --- | --- |
| `retention.days.service_request` | `365` | completed service requests |
| `retention.days.manual_task` | `365` | completed manual tasks |
| `retention.days.approval` | `365` | completed approvals |
| `retention.days.acceptance` | `365` | completed acceptances |

### `Work.Fs.Quotas` (integer, `is_public=false`)

Quotas apply to Work activity files (`manual_task` and `acceptance`).

| Key | Schema | Default | Meaning |
| --- | --- | --- | --- |
| `entity.max.bytes` | integer `>= 0` | `104857600` | Sum of file bytes on one activity. `0` = unlimited. |
| `entity.max.count` | integer `1..200` | `20` | File count cap on one activity. |
| `user.per.day.max.bytes` | integer `>= 0` | `1073741824` | Per-user daily upload cap. `0` = unlimited. |
| `module.total.storage.max.bytes` | integer `>= 0` | `0` | Work-wide stored-byte ceiling. `0` = unlimited. |

## Error codes

| Code | HTTP | When | What to do |
| --- | --- | --- | --- |
| `WORK-SUC-005` | 200 | Service requests deleted | Read `data.deleted_count` |
| `WORK_MT-SUC-004` | 200 | Manual tasks deleted | Read `data.deleted_count` |
| `WORK_AP-SUC-004` | 200 | Approvals deleted | Read `data.deleted_count` |
| `WORK_AC-SUC-004` | 200 | Acceptances deleted | Read `data.deleted_count` |
| `STG-SUC-002` | 200 | Standard settings read | Use `data.settings`. `Work.Visibility` is not here |
| `ADM_STG-SUC-001` | 200 | One setting stored | Confirm `data.value` |
| `ADM_STG-ERR-001` | 400 | Value failed schema, including `null` | Send a boolean or an in-range integer, never `null` |
| `AZN-ERR-403` | 403 | Missing delete or settings permission, or the account is disabled | Do not retry. `meta.required` names the gate when the section or permission base is known |
| `WORK-ERR-403-MODULE-DISABLED` | 403 | Work module is off | Delete routes only. Settings routes do not use this gate |
| `VAL-ERR-001` | 400 | `ids` missing, empty, longer than 100, or not UUIDs | Fix the id list |
| `REQ-ERR-001` | 400 | Delete body could not be bound | Send `{"ids":[...]}` as JSON |
| `VAL-ERR-400` | 400 | Settings body is not JSON, or `sectionPath` / `settingName` is empty | Send the camelCase body |
| `ADM_STG-ERR-002` | 404 | No settings row for that section and name | Use a key from the tables above |
| `AUT-ERR-401` | 401 | JWT missing, invalid, or expired | `role-request.sh` retries once after re-auth |
| `SYS-ERR-500` | 500 | Transaction, snapshot, or file-schedule failure | The delete transaction is rolled back. Do not assume rows were removed |
| `RTE-ERR-429` | 429 | Rate limit | `meta.retryAfter` is seconds. The wrapper retries a short wait |

## Non-goals

This skill does not call:

- service-request list, detail, work-tab PATCH, assign, status, watchers, or cancel (`role-work-service-requests`)
- manual-task list, detail, or PATCH (`role-work-manual-activities`)
- approval list, detail, or decision PATCH (`role-work-approvals`)
- acceptance list, detail, or decision PATCH (`role-work-acceptances`)
- discussion, `/api/fs` upload, directory search, or history (`role-basic`)
- `AdminApp.Services`, `AdminApp.Practices`, and the rest of design-time Services settings (`role-admin-app-services-admin`)
- `AdminApp.Forms` (`role-admin-app-forms-admin`)
- `AdminApp.Products` (`role-admin-app-products-admin`)
- `GET /api/core/settings` as the source for `Work.Visibility` (those keys are public; use `GET /api/public/settings`)
