# API contract — role-admin-app-processes-admin

<!--
version: 0.29.19
Short description: Endpoint contract for process create and instance deletion.
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial contract for POST /create, POST /:id/instances/delete, and
  DELETE /:id/instances.
- Delete-all cancels running instances, then deletes every instance.
-->

Reference for `role-admin-app-processes-admin`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

## Response envelope

Success:

```json
{
  "success": true,
  "code": "ADM_PRS-SUC-015",
  "data": {}
}
```

Instance deletion success uses `OKWithMeta`:

```json
{
  "success": true,
  "code": "ADM_PRS-SUC-034",
  "data": { "deleted_count": 2 },
  "meta": { "count": 2 }
}
```

## Permissions

This skill maps to `role.adminApp.processesAdmin`.

| Operation | Permission |
|---|---|
| Create | `adminApp:processes:create:all` (route base `adminApp:processes:create`) |
| Delete selected instances | `adminApp:processes:delete:all` (route base `adminApp:processes:delete`) |
| Delete all instances | `adminApp:processes:delete:all` |

`can_delete_instances` is `delete:all` only. Create also validates the actor as the process owner.

## Field names

Requests are camelCase (`name`, `instanceIds`). Responses are snake_case (`deleted_count`, process detail keys).

## POST /api/admin/app/processes/create

Script: `admin-processes-create.sh --name "<text>"`

Body: `{"name":"<text>"}`. No other create fields. Success: `200 ADM_PRS-SUC-015`. `data` is process detail: identity, versions, `draft_version_id`, `capabilities`.

The handler inserts the process with a generated `process_id` (`proc-` plus 5 hex digits) and a first draft from `SkeletonDefinition`. Invalid name: `400 VAL-ERR-001` `meta.field=name`. Owner validation: `OWN-ERR-400-*`. Collision: `409 ADM_PRS-ERR-009`. Missing create grant: `403 AZN-ERR-403` with `meta.required`.

## POST /api/admin/app/processes/:id/instances/delete

Script: `admin-processes-instances-delete.sh <process_uuid> (--id ... | --ids-file ...) --confirm`

Body: `{"instanceIds":["..."]}`. Length must be 1..100 before dedupe.

| Code | HTTP | Meaning |
|---|---|---|
| `ADM_PRS-SUC-034` | 200 | Deleted. `data.deleted_count` |
| `ADM_PRS-ERR-018` | 400 | Empty `instanceIds` |
| `ADM_PRS-ERR-019` | 400 | More than 100 ids. `meta.max` is 100 |
| `ADM_PRS-ERR-020` | 400 | An id is not a UUID |
| `ADM_PRS-ERR-006` | 404 | Process missing |
| `ADM_PRS-ERR-012` | 404 | No matching instance |
| `ADM_PRS-ERR-021` | 409 | Cancel before delete failed. `meta.instanceId`, `meta.elementId` |
| `ADM_PRS-ERR-022` | 409 | Lock conflict |
| `ADM_PRS-ERR-023` | 409 | Related records block delete |
| `REQ-ERR-001` | 400 | Malformed JSON |

Running instances are cancelled, then deleted. Ids that do not belong to the process are not locked; if none match, the result is `ADM_PRS-ERR-012`.

## DELETE /api/admin/app/processes/:id/instances

Script: `admin-processes-instances-delete-all.sh <process_uuid> --confirm-delete-all`

No body. Success: `200 ADM_PRS-SUC-035`, `data.deleted_count`. Zero instances returns `deleted_count` 0.

The runtime locks the process, then every instance, cancels running instances, and deletes every instance of that process, including terminal rows.

Same cancel, lock, and reference codes as selected delete. A missing process is `404 ADM_PRS-ERR-006`.

## Common error codes

| Code | HTTP | Meaning |
|---|---|---|
| `AUT-ERR-401` | 401 | Re-auth |
| `AZN-ERR-403` | 403 | Missing create or delete grant |
| `SYS-ERR-500` | 500 | Unexpected server error |
| `OWN-ERR-400-NOT-STAFF` | 400 | Actor cannot own a process |
| `OWN-ERR-400-NOT-ACTIVE` | 400 | Actor is not active |
| `OWN-ERR-400-SYSTEM-DISALLOWED` | 400 | System actor cannot own on assign; create mode allows a system actor |
| `OWN-ERR-400-NOT-FOUND` | 400 | Actor account missing |

Create uses `ValidateForCreate`: staff required, bots allowed, system allowed, active not re-checked.

## Non-goals

- Process delete (`DELETE /:id`) belongs to `role-admin-app-processes-owner`.
- Start, cancel, retry belong to `role-admin-app-processes-operator`.
- Reads belong to `role-admin-app-processes-auditor`.
