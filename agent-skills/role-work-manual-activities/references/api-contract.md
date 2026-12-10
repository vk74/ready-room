# Work manual tasks API contract

<!--
version: 0.29.8
Short description: Manual-task endpoint contract for role-work-manual-activities.
File: api-contract.md
Last release: 0.29.8

Changes in v0.29.8:
- PATCH keys use effort minutes, WBS path, WBS billing code, the execution window, and actual start.
- List sort keys use the same snake_case names.

Changes in v0.28.18:
- Replace service-request permissions with work:manual_tasks:* and data.capabilities.
- Document attachment remove, history list and export, related-item redaction, and bulk delete as a non-goal.

Changes in v0.28.13:
- Document kb_article fields and kbArticleId on the manual-task PATCH.
- Point file upload at role-basic.

Changes in v0.28.3:
- Initial contract: visibility, can_manage, status transitions, time tracking, schedule fields, attachments, and the completion lock.
-->

Reference for `role-work-manual-activities`.

All routes below require:

```http
Authorization: Bearer <JWT>
```

The scripts obtain the JWT through `role-request.sh`. A `401` or `AUT-ERR-401` is retried once after re-auth. Do not call `curl` against `/api/*` yourself.

## Envelope

Success:

```json
{"success": true, "code": "WORK_MT-SUC-001", "data": {}}
```

Failure:

```json
{"success": false, "code": "WORK_MT-ERR-002"}
```

List rows are `data.manual_tasks`. Pagination keys are camelCase: `totalItems`, `totalPages`, `currentPage`, `itemsPerPage`. Row fields are snake_case. Request bodies are camelCase. The attachment array is camelCase `attachmentFileIds`. Do not copy response keys into a PATCH.

## Permissions, visibility, and capabilities

`work:manual_tasks:read:all` is held by `role.work.admin`, `role.work.serviceCoordinator`, `role.work.servicePracticeManager`, and `role.work.auditor`. Those callers list and read every task.

`role.users.registered` holds `work:manual_tasks:read:own`. Without `read:all`, a task is listed and readable when the caller is the assignee, a member of the assigned group, or the owner of that group, or is related to the parent. On a service request: parent assignee, fulfillment-group member, owner of that group, service owner, technical owner, dispatcher, or a member of a group linked to the service. On a service order: service owner, technical owner, dispatcher, or a member of a group linked to the service. The requester, the beneficiary, a watcher, and the company head are not readers.

Detail `data.capabilities` (also mirrored as `data.can_manage` for the manage flag):

| Flag | Rule |
| --- | --- |
| `can_manage` | `work:manual_tasks:update:all`, or `work:manual_tasks:update:own` and the row fact |
| `can_view_attachments` | `work:manual_tasks:attachments:read`, `attachments:update:all`, or service support with `work:module:access` |
| `can_edit_attachments` | Status is not `complete`, and `attachments:update:all`, or `attachments:update:own` and the row fact |
| `can_view_related` | `work:manual_tasks:related:read`, or service support with `work:module:access` |
| `can_view_history` | `work:manual_tasks:history:read`, `history:export`, or service support with `work:module:access` |
| `can_export_history` | `work:manual_tasks:history:export`, or service owner, technical owner, or dispatcher with `work:module:access` |

The row fact is assignee, assigned-group member, owner of the assigned group, or service support on the parent (parent assignee, fulfillment group or its owner, service owner, technical owner, dispatcher, support tier 1, 2, or 3). Coordinator and practice manager hold `update:all`, so `can_manage` is true on every task. Auditor does not hold an update grant. `read:all` does not set `can_manage`. A PATCH with `can_manage` false, or with `attachmentFileIds` while `can_edit_attachments` is false, returns `WORK_MT-ERR-002`.

`can_view_related` false replaces `related_items` with `[]` and `related_items_total` with `0`. When the flag is true, related rows the caller cannot read are removed before the 30-item window.

`role.work.admin` holds every `work:manual_tasks:*` grant. Practice manager adds `work:manual_tasks:delete:all` on top of the coordinator set. This skill does not call delete.

## Endpoints

### `GET /api/work/activities/manual-tasks`

Script: `work-manual-tasks-list.sh`.

Query: `scope` (`assigned`, `team`, `unassigned`, `all`), `search` (script rejects fewer than 2 characters), repeated `status` (`new`, `in_progress`, `paused`, `complete`), `assignee` (`all`, `me`, `unassigned`, `user`), `assignedUserId`, `assignedGroupId`, `page`, `itemsPerPage` (1..100), `sortBy`, `sortDesc`.

`sortBy`: `created_at`, `task_number`, `title`, `status`, `assignee`, `group`, `completed_at`, `parent`, `estimated_effort_minutes`, `actual_effort_minutes`, `wbs_path`, `wbs_billing_code`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`, `actual_start_at`. An unknown key sorts by `created_at`.

Success `WORK_MT-SUC-001`. List rows include `can_manage` and do not include `capabilities`.

### `GET /api/work/activities/manual-tasks/:id`

Script: `work-manual-tasks-get.sh`. Success `WORK_MT-SUC-002`. Missing or hidden id: `WORK_MT-ERR-001`.

The row includes `process_token_id`, `kb_article_id`, `kb_article_short_id`, `kb_article_title`, `kb_article_tree_id`, minutes, WBS and schedule fields, `outcome`, `pause_reason`, `can_manage`, `capabilities`, `related_items`, and `related_items_total`. The list uses the same article fields.

### `PATCH /api/work/activities/manual-tasks/:id`

Script: `work-manual-tasks-update.sh`. CamelCase body. Omitted keys stay unchanged, except `attachmentFileIds`: omitted keeps current files, and a present array (including `[]`) replaces them. The script warns when that key is present.

`kbArticleId` omitted leaves the article unchanged. A UUID sets it. `""` stores null. JSON `null` unmarshals as omitted and does not clear the link. `--kb-article <uuid>|none` writes that key; `none` and `""` send `""`.

```json
{
  "status": "complete",
  "outcome": "succeeded",
  "actualEffortMinutes": 25,
  "kbArticleId": "uuid"
}
```

`status`: `new`, `in_progress`, `paused`, `complete`.

`paused` requires `pauseReason`: `awaiting_requester`, `awaiting_third_party`, `awaiting_parts`, or `scheduled`.

`complete` requires `outcome`: `succeeded`, `cancelled`, `failed`, or `skipped`.

When `AdminApp.Practices` / `time_tracking.require_actual_on_close` is true, `complete` with `succeeded` requires `actualEffortMinutes` or the server returns `VAL-ERR-400`. `estimatedEffortMinutes` is optional. Read the flag from `GET /api/core/settings`. This skill does not wrap that call.

Schedule and link keys: `description`, `kbArticleId`, `estimatedEffortMinutes`, `actualEffortMinutes`, `wbsPath`, `wbsBillingCode`, `phase`, `workStream`, `executionCalendarWindowStartAt`, `executionCalendarWindowEndAt`, `actualStartAt`, `predecessorIds`.

Success `WORK_MT-SUC-003`.

A task whose status is already `complete` rejects every later PATCH with `WORK_MT-ERR-003` (409), including a PATCH that only changes files. Do not retry. Completion publishes `work.manual_task.completed`. A non-empty `process_token_id` on that event resumes the waiting process token.

### Attachments

Upload and confirm through `role-basic`: `attachments-upload-flow.sh manual_task <task_uuid> <file>`. List with `fs-files-list.sh manual_task <task_uuid>`. Download with `fs-file-get.sh <file_uuid>`.

`work-manual-tasks-attachments-add.sh <task_uuid> <file_uuid> [...]`:

1. `GET /api/fs?entity_type=manual_task&entity_id=<task_uuid>` and collect active `data.items[].file_id`.
2. Append the new ids, keep order, drop case-insensitive duplicates.
3. `PATCH /api/work/activities/manual-tasks/:id` with `{"attachmentFileIds":[...]}` and `Content-Type: application/json`.

`work-manual-tasks-attachments-remove.sh <task_uuid> <file_uuid> [...]`:

1. Load the same active set.
2. Drop the named ids. `[]` is valid when the last file is removed.
3. Refuse the PATCH when none of the named ids are in that set.
4. `PATCH` the same `attachmentFileIds` body.

Use the remove script rather than `DELETE /api/fs/:id`. Reconcile on the activity PATCH is what records the attachment change in Work history. File errors (`FILE-ERR-0xx`) are documented in `role-basic`.

### History

`role-basic` calls `GET /api/work/history` and `GET /api/work/history/export`.

- `history-list.sh --entity-type manual_task --entity-id <task_uuid>`
- `history-export.sh --entity-type manual_task --entity-id <task_uuid> --output <file>`

Requires `can_view_history` or `can_export_history`. A hidden task is `WORK_MT-ERR-001`. A visible task with the flag false is `AZN-ERR-403`. List success is `WORK-SUC-006`.

## Error handling

| Code | What to do |
| --- | --- |
| `AUT-ERR-401` | The wrapper re-authenticates once. If it persists, check `API_KEY` and `BASE_URL`. |
| `AZN-ERR-403` | The row is visible but `can_view_history` or `can_export_history` is false. |
| `REQ-ERR-001` | The body could not be bound. Send `Content-Type: application/json` and camelCase keys. |
| `VAL-ERR-001` / `VAL-ERR-400` | A field is missing or not in the allowed set, including actual minutes required on a succeeded close. |
| `WORK_MT-ERR-001` | Task id does not exist or is not visible. |
| `WORK_MT-ERR-002` | `can_manage` is false, or `attachmentFileIds` was sent without `can_edit_attachments`. |
| `WORK_MT-ERR-003` | The task is already complete. Reload. Do not retry. |
| `SYS-ERR-500` | Server failure. Retry once, then stop. |

## Non-goals

- `POST /api/work/activities/manual-tasks/delete` (that is `role-work-admin`)
- `DELETE /api/fs/:id` for a task file (use `work-manual-tasks-attachments-remove.sh`)
- Service-request work tab, cancel, and discussion
- Approvals and acceptances
- Uploading bytes (that is `role-basic`)
- Creating a manual task
