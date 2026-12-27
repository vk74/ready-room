# API contract — role-admin-app-processes-operator

<!--
version: 0.29.19
Short description: Endpoint contract for process instance start, cancel, and token retry.
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial contract. Start, cancel, and retry bind no JSON body.
- can_operate_instances is update:all, owner, or staff local operator.
-->

Reference for `role-admin-app-processes-operator`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

## Response envelope

Success:

```json
{
  "success": true,
  "code": "ADM_PRS-SUC-022",
  "data": {
    "instance_id": "11111111-1111-1111-1111-111111111111"
  }
}
```

Failure:

```json
{
  "success": false,
  "code": "ADM_PRS-ERR-011"
}
```

## Permissions

| Operation | Gate |
|---|---|
| Start, cancel, retry | `can_operate_instances`: `adminApp:processes:update:all`, process owner, or staff local `operator` |

These routes use `RequireActiveUser`, then the handler capability check. A local denial is `403 AZN-ERR-403` without `meta.required`.

`GET /api/admin/app/access` (`role-basic` `admin-app-access-get.sh`) reports `data.processes.canViewSection`.

## Field names

These three routes send no JSON body. Response keys are snake_case.

## POST /api/admin/app/processes/:id/instances

Script: `admin-processes-instance-start.sh <process_uuid>`

The handler does not bind a body. Success: `200 ADM_PRS-SUC-022`. `data.instance_id` is the new instance.

Start loads the current version and requires `status = active`. Otherwise `409 ADM_PRS-ERR-011`. A missing process or invalid UUID is `404 ADM_PRS-ERR-006`. A definition that cannot execute is `500 SYS-ERR-500`.

## POST /api/admin/app/processes/instances/:instanceId/cancel

Script: `admin-processes-instance-cancel.sh <instance_uuid> --confirm`

The handler does not bind a body and accepts no reason. Success: `200 ADM_PRS-SUC-024`. `data.instance_id` echoes the instance.

The instance must be `running`. Otherwise `409 ADM_PRS-ERR-013`. A missing or invalid instance UUID is `404 ADM_PRS-ERR-012`.

## POST /api/admin/app/processes/tokens/:tokenId/retry

Script: `admin-processes-token-retry.sh <token_uuid>`

The handler does not bind a body. Success: `200 ADM_PRS-SUC-025`. `data.token_id` echoes the token.

The instance must be `running` (`409 ADM_PRS-ERR-013`). The token must be `incident` (`409 ADM_PRS-ERR-015`). A missing or invalid token UUID is `404 ADM_PRS-ERR-014`.

## Runtime enums

| Kind | Values |
|---|---|
| Instance status | `running`, `completed`, `cancelled` |
| Token state | `ready`, `waiting`, `incident`, `completed`, `cancelled` |

ListInstances accepts query `status` of `running`, `completed`, or `cancelled`. An unknown status is ignored.

## Error codes

| Code | HTTP | Meaning |
|---|---|---|
| `AUT-ERR-401` | 401 | Missing or invalid JWT. Re-auth. |
| `AZN-ERR-403` | 403 | Caller cannot operate instances on this process. |
| `ADM_PRS-ERR-006` | 404 | Process missing or invalid UUID. |
| `ADM_PRS-ERR-011` | 409 | No active current version. |
| `ADM_PRS-ERR-012` | 404 | Instance missing or invalid UUID. |
| `ADM_PRS-ERR-013` | 409 | Instance is not running. |
| `ADM_PRS-ERR-014` | 404 | Token missing or invalid UUID. |
| `ADM_PRS-ERR-015` | 409 | Token is not in incident. |
| `SYS-ERR-500` | 500 | Unexpected server error. |

## Non-goals

- `GET /:id/instances` and `GET /instances/:instanceId` belong to `role-admin-app-processes-auditor`.
- `POST /:id/instances/delete` and `DELETE /:id/instances` belong to `role-admin-app-processes-admin`.
