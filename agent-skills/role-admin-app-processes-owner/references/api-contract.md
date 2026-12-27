# API contract — role-admin-app-processes-owner

<!--
version: 0.29.19
Short description: Endpoint contract for process owner lifecycle, roles, assign-owner, and delete.
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial contract for the ten owner routes.
- Withdraw retires pending_approval. Resume requires an active contract.
-->

Reference for `role-admin-app-processes-owner`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

## Response envelope

Success:

```json
{
  "success": true,
  "code": "ADM_PRS-SUC-016",
  "data": {}
}
```

Failure:

```json
{
  "success": false,
  "code": "VAL-ERR-001",
  "meta": { "field": "name" }
}
```

## Permissions

| Operation | Gate |
|---|---|
| Rename | `can_rename`: owner or `adminApp:processes:update:all` |
| Publish, pause, resume, withdraw | `can_manage_lifecycle`: owner or `update:all` |
| Roles PUT | `can_manage_roles`: owner or `update:all` |
| Bulk-status | `update:all`, or owner of every matched process |
| Assign-owner | `change_owner:all`, or owner of every matched process |
| Delete process | `can_delete`: `delete:all`, or owner of a never-published process |

Local denials are `403 AZN-ERR-403` without `meta.required`. Withdraw also allows a sysadmin inside the contract service.

## Field names

Requests are camelCase. Responses are snake_case, with these camelCase exceptions: assign-owner `totalRequested` / `totalUpdated` / `totalFailed`, bulk-status `updatedProcesses` / `totalRequested` / `totalUpdated` / `totalErrors`. Do not mirror GET role keys (`user_id`, `group_id`) into PUT.

## PUT /api/admin/app/processes/:id

Script: `admin-processes-rename.sh <process_uuid> --name "<text>"`

Body: `{"name":"<text>"}`. Name must be non-blank after trim and at most 250 runes. Success: `ADM_PRS-SUC-016`. Invalid name: `400 VAL-ERR-001` `meta.field=name`.

## POST /api/admin/app/processes/versions/:versionId/publish

Script: `admin-processes-version-publish.sh <version_uuid> [--change-note "<text>"]`

Optional body: `{"changeNote":"<text>"}`. Empty body is allowed. `changeNote` max 500 runes after trim.

- All clauses self-approved: version becomes `active`, previous active/paused version is retired, `ADM_PRS-SUC-020`.
- External approvals needed: version becomes `pending_approval`, `ADM_PRS-SUC-038`.

Non-draft: `409 ADM_PRS-ERR-007`. Invalid definition: `400 ADM_PRS-ERR-008` with `meta.problems`.

## POST .../versions/:versionId/pause

Script: `admin-processes-version-pause.sh <version_uuid> --confirm`

No body. Only `active` can pause. Success: `ADM_PRS-SUC-029`. Wrong status: `409 ADM_PRS-ERR-017`. The paused version stays current.

## POST .../versions/:versionId/resume

Script: `admin-processes-version-resume.sh <version_uuid>`

No body. Version must be `paused` and still `current_version_id` (`409 ADM_PRS-ERR-017`). Definition must still publish (`400 ADM_PRS-ERR-008`). Contract must be active with every clause approved. Otherwise `409 ADM_PRS-ERR-026`. Success: `ADM_PRS-SUC-020`.

A revoke pauses an active version and marks the contract `revoked`. Resume then fails with `ADM_PRS-ERR-026` until the contract is active again.

## POST .../versions/:versionId/withdraw

Script: `admin-processes-version-withdraw.sh <version_uuid> --confirm`

No body. Version must be `pending_approval` (`409 ADM_PRS-ERR-027`). Success: `ADM_PRS-SUC-040`, `data.version_id`. The contract is superseded, open Work approvals are cancelled, and the version status becomes `retired`.

## POST /api/admin/app/processes/bulk-status

Script: `admin-processes-bulk-status.sh --status active|paused (--id ... | --ids-file ...) --confirm`

Body: `{"processIds":["..."],"status":"active"|"paused"}`. Empty, over 100, or bad status: `400 VAL-ERR-001`. Success envelope: `ADM_PRS-SUC-030`. Each process runs in its own transaction. Item errors stay in `data.errors[]` as `{id, error}`.

`paused`: current version must be `active` or already `paused`. `active`: resume a paused current version if the contract is active, or publish a draft-only process when every clause is self-approved. External approvals on that draft yield item error `ADM_PRS-ERR-026`.

## PUT /api/admin/app/processes/:id/roles

Scripts: `admin-processes-roles-update.sh <process_uuid> <payload.json> --replace-all` and `admin-processes-roles-modify.sh ...`

PUT body buckets: `designer`, `operator`, `viewer`, each with `userIds` and `groupIds`. The handler deletes every assignment, then inserts the payload. Success: `ADM_PRS-SUC-044`. GET/PUT success data is snake_case: `process_id`, buckets with `users[]` (`user_id`, `username`, `display_name`, `account_type`, `is_staff`) and `groups[]` (`group_id`, `group_name`, `display_name`, `group_status`).

Malformed or ineligible users: `400 ADM_PRS-ERR-029`. Malformed or ineligible groups: `400 ADM_PRS-ERR-030`.

## POST /api/admin/app/processes/assign-owner

Script: `admin-processes-assign-owner.sh --new-owner-username "<username>" (--id ... | --ids-file ...)`

Body: `{"processIds":["..."],"newOwnerUsername":"<username>"}`. At least one UUID. Duplicate ids collapse. A missing process is a per-item failure (`ADM_PRS-ERR-006`) and does not abort the batch.

| Code | Meaning |
|---|---|
| `ADM_PRS-SUC-036` | Every unique id updated |
| `ADM_PRS-SUC-037` | Some ids updated |
| `ADM_PRS-ERR-024` | None updated |
| `OWN-ERR-400-NOT-FOUND` | Username missing |
| `OWN-ERR-400-NOT-STAFF` | Candidate is not staff |
| `OWN-ERR-400-NOT-ACTIVE` | Candidate is not active |
| `OWN-ERR-400-SYSTEM-DISALLOWED` | System account cannot own a process |
| `VAL-ERR-001` | Bind/validate failed |
| `REQ-ERR-001` | Malformed JSON |

Process owners: staff required, bots allowed, system disallowed on assign, active required.

## DELETE /api/admin/app/processes/:id

Script: `admin-processes-delete.sh <process_uuid> --confirm`

Success: `ADM_PRS-SUC-017`, `data.id`, `data.name`. Remaining instances: `409 ADM_PRS-ERR-010` with `meta.name`, `meta.count`, `meta.runningCount`. Lock: `409 ADM_PRS-ERR-022`. Related records: `409 ADM_PRS-ERR-023`.

## Common error codes

| Code | HTTP | Meaning |
|---|---|---|
| `AUT-ERR-401` | 401 | Re-auth |
| `AZN-ERR-403` | 403 | Capability or ownership check failed |
| `ADM_PRS-ERR-006` | 404 | Process or version missing |
| `REQ-ERR-001` | 400 | Malformed JSON |
| `VAL-ERR-001` | 400 | Validation failed |
| `SYS-ERR-500` | 500 | Unexpected server error |

## Non-goals

- Create and instance deletion: `role-admin-app-processes-admin`
- Draft ensure/save/discard: `role-admin-app-processes-designer`
- Instance start/cancel/retry: `role-admin-app-processes-operator`
- Reads: `role-admin-app-processes-auditor`
- Clause decisions: `role-basic` and `role-work-approvals`
