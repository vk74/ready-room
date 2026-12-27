# API contract — role-admin-app-processes-auditor

<!--
version: 0.29.19
Short description: Read contract for role-admin-app-processes-auditor.
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial contract. Twelve process reads, capabilities, contract preview, catalogs, forms, service search, and instances.
-->

Reference for `role-admin-app-processes-auditor`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

JWT is acquired via `POST /api/auth/bot/token` (see `role-basic`).

## Response envelope

Success:

```json
{
  "success": true,
  "code": "ADM_PRS-SUC-013",
  "data": {}
}
```

Failure:

```json
{
  "success": false,
  "code": "AZN-ERR-403"
}
```

`ADM_PRS-ERR-008` carries `meta.problems`. Local denials are `403 AZN-ERR-403` without `meta.required`.

## Field naming

- Query parameters mix camelCase (`itemsPerPage`, `sortBy`, `sortDesc`) and single lowercase words (`page`, `search`, `status`, `kind`, `limit`, `language`, `q`, `writable`).
- Response entities are snake_case (`process_id`, `can_read_instances`, `contract_bounds`).
- Pagination blocks use camelCase (`totalItems`, `totalPages`, `currentPage`, `itemsPerPage`).
- This skill sends no JSON bodies. Write skills use camelCase request keys (`changeNote`, `contractBounds`).

## Scope behavior

`role.adminApp.processesAuditor` holds `adminApp:module:access` and `adminApp:processes:read:all`.

There is no `AdminApp.Processes` settings section and no processes module-enabled toggle. `ADM_PRS-ERR-403-MODULE-DISABLED` is retired.

`GET /api/admin/app/access` (`role-basic` `admin-app-access-get.sh`, `ADM_APP-SUC-001`) reports `data.processes.canViewSection`.

`CanViewProcessesSection` is true when the caller has `adminApp:module:access` plus `adminApp:processes:read:all`, or holds local process access.

Local roles: owner (staff not required); staff `designer`, `operator`, `viewer`. A local `viewer` can read the process. `CanReadInstances` is false for a viewer.

`GET /fetch-all` and the two form lookups run `RequireProcessesSectionAccess`. Procedure catalogs require only an active user. Service search requires `services.module.enabled`.

### Capabilities

Every list row and process detail includes:

| Flag | True when |
| --- | --- |
| `can_create` | `adminApp:processes:create:all` |
| `can_rename` | `update:all` or owner |
| `can_edit_draft` | `update:all`, owner, or staff designer |
| `can_manage_lifecycle` | `update:all` or owner |
| `can_read_instances` | `read:all`, owner, staff designer, or staff operator. Local viewer is false. |
| `can_operate_instances` | `update:all`, owner, or staff operator |
| `can_delete_instances` | `adminApp:processes:delete:all` |
| `can_delete` | `delete:all`, or owner of a never-published process |
| `can_change_owner` | `change_owner:all` or owner |
| `can_manage_roles` | `update:all` or owner |

## Endpoints

### `GET /api/admin/app/processes/fetch-all`

- Script: `admin-processes-list.sh`
- Gate: active user + processes section access
- Success: `ADM_PRS-SUC-013`
- Query: `page` (default 1), `itemsPerPage` (default 25; outside 1..100 becomes 25), `search` (contains-match on name or `process_id`), `sortBy` (`name` \| `process_id` \| `updated_at` \| `created_at`, unknown falls back to `name`), `sortDesc=true`
- The handler has no `status` or `language` query.
- Without `read:all`, a staff caller sees owned processes and processes where they hold any local role. A non-staff caller sees only owned processes.
- `data.processes[]`: `id`, `process_id`, `name`, `current_version_id`, `current_version_number`, `status` (`draft` \| `active` \| `paused`), `current_version_status`, `draft_version_id`, `draft_version_number`, `owner_user_id`, `owner_username`, `has_pending_approval`, `contract_revoked`, `created_at`, `updated_at`, `capabilities`
- `data.pagination`: `totalItems`, `totalPages`, `currentPage`, `itemsPerPage`

### `GET /api/admin/app/processes/:id`

- Script: `admin-processes-get.sh <process_uuid>`
- Gate: `CanReadProcess`
- Success: `ADM_PRS-SUC-014`
- Invalid or missing UUID: `404 ADM_PRS-ERR-006`. Unreadable: `403 AZN-ERR-403`.
- `data` is the list row plus `versions[]` newest first. Each version: `id`, `process_id`, `version_number`, `status` (`draft` \| `pending_approval` \| `active` \| `paused` \| `retired`), `definition`, `diagram`, `change_note`, `published_at`, `published_by`, `created_by`, `created_at`, `updated_at`, `contract_bounds`, `contract_status`

### `GET /api/admin/app/processes/:id/roles`

- Script: `admin-processes-roles-get.sh <process_uuid>`
- Gate: `CanReadProcess`
- Success: `ADM_PRS-SUC-043`
- Invalid UUID: `404 ADM_PRS-ERR-006`
- `data`: `process_id`, `designer`, `operator`, `viewer`. Each bucket has `users[]` (`user_id`, `username`, `display_name`, `account_type`, `is_staff`) and `groups[]` (`group_id`, `group_name`, `display_name`, `group_status`). Empty buckets are `[]`.

### `GET /api/admin/app/processes/versions/:versionId/contract`

- Script: `admin-processes-version-contract-get.sh <version_uuid>`
- Gate: `CanReadProcess` on the parent process. Draft preview also runs `callerMayReview` (`read:all`, owner, sysadmin, staff local role, or a clause permission/owner).
- Success: `ADM_PRS-SUC-039`
- Invalid UUID: `404 ADM_PRS-ERR-006`. Missing version or missing stored contract: `404 ADM_PRS-ERR-025`. Unreadable: `403 AZN-ERR-403`. A contract-layer forbid is `PRC-ERR-002`.
- `data` is `ContractReviewView`: `process_id`, `process_code`, `process_name`, `version_id`, `version_number`, `version_status`, `definition`, `diagram`, `contract_bounds`, optional `bound_entity_labels`, `contract`
- `contract`: `version_id`, `status`, `definition_sha256`, `submitted_by`, `submitted_at`, `activated_at`, `clauses[]`
- Draft: live preview. `contract.status` is `"draft"`. There is no `mode` field. Preview clauses start `status: "pending"`. A self-approved clause becomes `approved` with `approval_mode: "self"`.
- `pending_approval`, `active`, `paused`, `retired`: stored contract and clause review state.
- Clause fields: `id`, `version_id`, `clause_key`, `boundary`, `action_key`, `scope_kind` (`entity` \| `all`), `target_entity_type`, `target_entity_id`, `target_title`, `target_code`, `target_owner_user_id`, `target_owner_username`, `required_perm`, `source_element_ids`, `status` (`pending` \| `approved` \| `rejected` \| `revoked`), `approval_mode`, `decided_by`, `decided_at`, `revoked_by`, `revoked_at`, `decision_note`, `work_approval_id`, `work_approval_number`, `events[]`, `can_approve`, `can_override`, `can_reject`, `can_revoke`, optional group approver fields and `action_label`
- Boundaries: `event_ingress`, `procedure_call`, `entity_reference`, `file_clone`, `bot_assignment`, `group_assignment`

### `GET /api/admin/app/processes/forms/active`

- Script: `admin-processes-forms-active-list.sh`
- Gate: processes section access
- Success: `ADM_PRS-SUC-041`
- Query: `kind` (repeatable or comma-separated; allow-list `service_request`, `incident`, `problem`, `change`, `organization`, `user`, `bot`, `product`), `limit` (default 100, clamped 1..100), `language` (default `english`)
- Unknown kind tokens are dropped. If every supplied kind is unknown, the list is empty.
- Only published global forms (`form_scope = global` and a current version) are returned.
- `data.forms[]`: `id`, `form_id`, `work_item_kind`, `name`, `service_name`

### `GET /api/admin/app/processes/forms/:id/active-definition`

- Script: `admin-processes-form-definition-get.sh <form_uuid>`
- Gate: processes section access
- Success: `ADM_PRS-SUC-042`
- Missing, non-global, never-published, or invalid UUID: `404 ADM_PRS-ERR-028`
- `data`: `form_id`, `version_id`, `version_number`, `definition`

### `GET /api/admin/app/processes/procedures/fetch-all`

- Script: `admin-processes-procedures-list.sh`
- Gate: active user. No processes section gate.
- Success: `ADM_PRS-SUC-031`
- `data.procedures[]`: `id`, `procedure_key`, `module`, `entity`, `action`, `module_name`, `entity_name`, `name`, `description`, `input_schema`, `output_schema`
- Ordered by namespace, object, then action `get`, `create`, `update`, `delete`.

### `GET /api/admin/app/processes/manual-procedures/fetch-all`

- Script: `admin-processes-manual-procedures-list.sh`
- Gate: active user
- Success: `ADM_PRS-SUC-033`
- Same DTO as the system catalog. Ordered by namespace, object, then action `create`, `update`, `delete`.

### `GET /api/admin/app/processes/external-procedures/fetch-all`

- Script: `admin-processes-external-procedures-list.sh`
- Gate: active user
- Success: `ADM_PRS-SUC-032`
- `data.procedures[]`: `id`, `procedure_key`, `connector`, `resource`, `method`, `connector_name`, `resource_name`, `name`, `description`, `input_schema`, `output_schema`

### `GET /api/admin/app/services/services/search`

- Script: `admin-processes-services-search.sh [<query>]`
- Gate: active user + services module. `adminApp:processes:read:all` or local process access can search every catalog service when `writable` is false.
- Success: `ADM_SVC-SUC-016`
- Query: `q` (contains-match on name, `service_id`, or `translation_key`), `limit` (default 20; outside 1..100 becomes 20), `language` (default `english`), `writable`
- This skill always sends `writable=false`. There is no `excludeIds`.
- Disabled services module: `ADM_SRV-ERR-403-MODULE-DISABLED`
- `data.items[]`: `uuid`, `name`, `service_id`

### `GET /api/admin/app/processes/:id/instances`

- Script: `admin-processes-instances-list.sh <process_uuid>`
- Gate: `CanReadInstances`. A local viewer gets `403 AZN-ERR-403`.
- Success: `ADM_PRS-SUC-026`
- Invalid UUID: `404 ADM_PRS-ERR-006`
- Query: `page`, `itemsPerPage` (same defaults as the process list), `status` (`running` \| `completed` \| `cancelled`). The handler ignores an unknown status.
- `data.instances[]`: `id`, `version_id`, `version_number`, `status`, `step_count`, `started_at`, `ended_at`, `active_tokens[]` (`id`, `element_id`, `element_type`, `state`, `incident_code`, optional `wake_at`)
- `data.pagination` matches the process list

### `GET /api/admin/app/processes/instances/:instanceId`

- Script: `admin-processes-instance-get.sh <instance_uuid>`
- Gate: `CanReadInstances`. A local viewer gets `403 AZN-ERR-403`.
- Success: `ADM_PRS-SUC-023`
- Invalid or missing UUID: `404 ADM_PRS-ERR-012`
- `data`: `id`, `process_id`, `version_id`, `version_number`, `status`, `step_count`, `context`, `started_by`, optional `started_by_user`, `started_at`, `ended_at`, `tokens[]`, optional `resolved_assignees`
- Token: `id`, `element_id`, `element_type`, `via_flow_id`, `state` (`ready` \| `waiting` \| `completed` \| `cancelled` \| `incident`), `incident_code`, `arrived_at`, `left_at`, optional `wake_at`. `incident_detail` is never returned.
- Context redacts `auth_header`, `password`, `secret`, `token`, `credential_ref`, and procedure-registered sensitive keys to `"***"`.
- Incident codes: `step_budget_exceeded`, `unknown_element_type`, `element_not_found`, `invalid_outgoing_flows`, `definition_invalid`, `invalid_decision`, `step_failed`, `no_matching_flow`, `loop_limit_exceeded`, `context_quota_exceeded`, `event_wait_timeout`, `event_correlation_unresolved`, `contract_violation`, `contract_revoked`, `external_activity_failed`

## Message codes

Live `ADM_PRS-*` codes from `types_admin_processes.go` and `docs/message-codes.md`. This skill emits the read codes. Write codes are listed so an agent can recognize a mistaken call.

| Code | HTTP | Meaning |
| --- | --- | --- |
| `ADM_PRS-SUC-013` | 200 | Process list fetched |
| `ADM_PRS-SUC-014` | 200 | Process fetched with versions |
| `ADM_PRS-SUC-015` | 200 | Process created |
| `ADM_PRS-SUC-016` | 200 | Process renamed |
| `ADM_PRS-SUC-017` | 200 | Process deleted |
| `ADM_PRS-SUC-018` | 200 | Draft ready |
| `ADM_PRS-SUC-019` | 200 | Draft saved |
| `ADM_PRS-SUC-020` | 200 | Version made active |
| `ADM_PRS-SUC-021` | 200 | Draft discarded |
| `ADM_PRS-SUC-022` | 200 | Instance started |
| `ADM_PRS-SUC-023` | 200 | Instance fetched |
| `ADM_PRS-SUC-024` | 200 | Instance cancelled |
| `ADM_PRS-SUC-025` | 200 | Incident token retried |
| `ADM_PRS-SUC-026` | 200 | Instances listed |
| `ADM_PRS-SUC-027` | 200 | Events library list. Declared in `back/src/modules/reference/events_library/types_reference_events.go` (`GET /api/reference/events/fetch-all`). Out of this skill's scope. |
| `ADM_PRS-SUC-028` | 200 | One event type fetch. Declared in `types_reference_events.go` (`GET /api/reference/events/:eventType`). Out of this skill's scope. |
| `ADM_PRS-SUC-029` | 200 | Version paused |
| `ADM_PRS-SUC-030` | 200 | Bulk status updated |
| `ADM_PRS-SUC-031` | 200 | System procedures fetched |
| `ADM_PRS-SUC-032` | 200 | External procedures fetched |
| `ADM_PRS-SUC-033` | 200 | Manual procedures fetched |
| `ADM_PRS-SUC-034` | 200 | Selected instances deleted |
| `ADM_PRS-SUC-035` | 200 | All instances deleted |
| `ADM_PRS-SUC-036` | 200 | All requested owners assigned |
| `ADM_PRS-SUC-037` | 200 | Partial owner assign |
| `ADM_PRS-SUC-038` | 200 | Version parked as `pending_approval` |
| `ADM_PRS-SUC-039` | 200 | Version contract fetched |
| `ADM_PRS-SUC-040` | 200 | Pending version withdrawn |
| `ADM_PRS-SUC-041` | 200 | Active global forms listed |
| `ADM_PRS-SUC-042` | 200 | Active form definition fetched |
| `ADM_PRS-SUC-043` | 200 | Process roles fetched |
| `ADM_PRS-SUC-044` | 200 | Process roles updated |
| `ADM_PRS-ERR-006` | 404 | Process or version not found |
| `ADM_PRS-ERR-007` | 409 | Version is not a draft |
| `ADM_PRS-ERR-008` | 400 | Definition or bounds rejected; `meta.problems` |
| `ADM_PRS-ERR-009` | 409 | Generated `process_id` collision |
| `ADM_PRS-ERR-010` | 409 | Process has instances |
| `ADM_PRS-ERR-011` | 409 | No active version |
| `ADM_PRS-ERR-012` | 404 | Instance not found |
| `ADM_PRS-ERR-013` | 409 | Instance is not running |
| `ADM_PRS-ERR-014` | 404 | Token not found |
| `ADM_PRS-ERR-015` | 409 | Token is not in incident |
| `ADM_PRS-ERR-016` | 404 | Event type not found. Declared in `types_reference_events.go`. Out of this skill's scope. |
| `ADM_PRS-ERR-017` | 409 | Version status does not allow the transition |
| `ADM_PRS-ERR-018` | 400 | No instances selected for deletion |
| `ADM_PRS-ERR-019` | 400 | Too many instances in one deletion |
| `ADM_PRS-ERR-020` | 400 | Invalid instance id in deletion |
| `ADM_PRS-ERR-021` | 409 | Cancel before delete failed |
| `ADM_PRS-ERR-022` | 409 | Lock conflict |
| `ADM_PRS-ERR-023` | 409 | Referenced by related records |
| `ADM_PRS-ERR-024` | 200 | Batch owner assign updated none |
| `ADM_PRS-ERR-025` | 404 | Version contract not found |
| `ADM_PRS-ERR-026` | 409 | Contract is not active |
| `ADM_PRS-ERR-027` | 409 | Version is not `pending_approval` |
| `ADM_PRS-ERR-028` | 404 | Active global form not found |
| `ADM_PRS-ERR-029` | 400 | Role users are not eligible staff accounts |
| `ADM_PRS-ERR-030` | 400 | Role groups are not eligible |

Retired: `ADM_PRS-SUC-001`..`012` (except unused gaps), `ADM_PRS-ERR-001`..`005`, `ADM_PRS-ERR-403-MODULE-DISABLED`.

Shared: `AUT-ERR-401`, `AZN-ERR-403`, `SYS-ERR-500`, `REQ-ERR-001`, `VAL-ERR-001`, `ADM_SVC-SUC-016`, `ADM_SRV-ERR-403-MODULE-DISABLED`, `PRC-ERR-002`.

## Non-goals

This skill does not call draft writes, publish, pause, resume, withdraw, rename, roles update, assign-owner, delete, instance start/cancel/retry/delete, events library, or clause decisions.
