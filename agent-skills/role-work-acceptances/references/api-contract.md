# Work acceptances API contract

<!--
version: 0.29.8
Short description: Acceptance endpoint contract for role-work-acceptances.
File: api-contract.md
Last release: 0.29.8

Changes in v0.29.8:
- PATCH keys use wbsPath, the execution window, and actual start. There is no billing code and no effort field.
- List sort keys use the same snake_case names.

Changes in v0.28.18:
- Replace service-request permissions with work:acceptances:* . update:all sets can_manage for role.work.admin.
- Document data.capabilities, attachment remove, parent files, related-item redaction, and history.

Changes in v0.28.13:
- Point file upload at role-basic.

Changes in v0.28.3:
- Initial contract: assignee-only decision gate, status transitions, attachments, and the completion lock.
-->

Reference for `role-work-acceptances`.

All routes below require:

```http
Authorization: Bearer <JWT>
```

The scripts obtain the JWT through `role-request.sh`. A `401` or `AUT-ERR-401` is retried once after re-auth. Do not call `curl` against `/api/*` yourself.

## Envelope

Success:

```json
{"success": true, "code": "WORK_AC-SUC-001", "data": {}}
```

Failure:

```json
{"success": false, "code": "WORK_AC-ERR-002"}
```

List rows are `data.acceptances`. Pagination keys are camelCase. Row fields are snake_case. Request bodies are camelCase. Send `acceptanceNotes` and `rejectionNotes`, not the response keys `acceptance_notes` and `rejection_notes`. The attachment array is camelCase `attachmentFileIds`.

## Permissions and the decision gate

`can_manage` is true for `work:acceptances:update:all`, or for `work:acceptances:update:own` when the caller is `assigned_user_id` or a member of `assigned_group_id`.

`role.work.admin` holds `work:acceptances:update:all`. That grant sets `can_manage` true on every acceptance, including one assigned to someone else. This is the administrative decision override. The same role holds `work:acceptances:attachments:update:all`, so `can_edit_attachments` is true while the acceptance is not `complete`.

`role.work.serviceCoordinator`, `role.work.servicePracticeManager`, and `role.work.auditor` do not hold `work:acceptances:update:all`. They stay read-only: `can_manage` is false unless the caller is also the assigned user or a member of the assigned group. They can edit attachments only in that assigned case, and only while the acceptance is open. `work:requests:work:update:all` does not set `can_manage`. Deciding in the read-only case returns `WORK_AC-ERR-002`.

`work:acceptances:read:all` (admin, coordinator, practice manager, auditor) lists and reads every acceptance. `role.users.registered` holds `read:own`, `update:own`, attachment read, and `attachments:update:own`.

Visibility without `read:all`: assignee, assigned-group member, assigned-group owner, or a parent relationship. On a service request that is the parent assignee, fulfillment group or its owner, service owner, technical owner, dispatcher, or a member of a group linked to the service. On a service order that is the service owner, technical owner, dispatcher, or a member of a group linked to the service. Requester, beneficiary, watcher, and company head are not readers.

Detail `data.capabilities`:

| Flag | Rule |
| --- | --- |
| `can_manage` | `work:acceptances:update:all`, or `update:own` plus assignee or assigned-group member |
| `can_view_attachments` | `work:acceptances:attachments:read`, `attachments:update:all`, or service support with `work:module:access` |
| `can_edit_attachments` | Status is not `complete`, and `attachments:update:all`, or `attachments:update:own` and the caller is the assignee or an assigned-group member |
| `can_view_related` | `work:acceptances:related:read`, or service support with `work:module:access` |
| `can_view_history` | `work:acceptances:history:read`, `history:export`, or service support with `work:module:access` |
| `can_export_history` | `work:acceptances:history:export`, or service owner, technical owner, or dispatcher with `work:module:access` |

`can_view_related` false replaces `related_items` with `[]` and `related_items_total` with `0`. When the flag is true, related rows the caller cannot read are removed before the window.

## Endpoints

### `GET /api/work/activities/acceptances`

Script: `work-acceptances-list.sh`.

Query: `scope` (`assigned`, `team`, `unassigned`, `all`), `search`, repeated `status` (`new`, `in_progress`, `complete`), `assignee`, `assignedUserId`, `assignedGroupId`, `page`, `itemsPerPage`, `sortBy`, `sortDesc`. There is no `language` query and no `paused` status.

`sortBy`: `created_at`, `acceptance_number`, `title`, `status`, `assignee`, `group`, `completed_at`, `parent`, `wbs_path`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`, `actual_start_at`. An unknown key sorts by `created_at`.

Success `WORK_AC-SUC-001`. List rows include `can_manage` and do not include `capabilities`.

### `GET /api/work/activities/acceptances/:id`

Script: `work-acceptances-get.sh`. Success `WORK_AC-SUC-002`. Missing or hidden id: `WORK_AC-ERR-001`.

The row includes `process_token_id`, `acceptance_notes`, `rejection_notes`, `outcome`, WBS and schedule fields, `can_manage`, `capabilities`, `related_items`, and `related_items_total`.

### `PATCH /api/work/activities/acceptances/:id`

Script: `work-acceptances-update.sh`. Allowed when `can_manage` is true, including the `role.work.admin` override. Sending `attachmentFileIds` also requires `can_edit_attachments`.

```json
{"status": "complete", "outcome": "accepted", "acceptanceNotes": "Delivered as requested."}
```

`status`: `new`, `in_progress`, `complete`. `paused` is rejected.

`complete` requires `outcome` `accepted` or `rejected`. `rejected` requires `rejectionNotes` of at least 10 characters. Completing as `accepted` stores `rejection_notes` as null. Completing as `rejected` stores `acceptance_notes` as null.

Schedule keys: `description`, `wbsPath`, `phase`, `workStream`, `executionCalendarWindowStartAt`, `executionCalendarWindowEndAt`, `actualStartAt`, `predecessorIds`.

Omit `attachmentFileIds` to keep files. A present array, including `[]`, replaces the set. The script warns when that key is present.

Success `WORK_AC-SUC-003`.

A row whose status is already `complete` rejects every later PATCH with `WORK_AC-ERR-003` (409), including a PATCH that only changes files. Completion publishes `work.acceptance.completed`. A non-empty `process_token_id` on that event resumes the waiting process token.

### Attachments

Upload and confirm through `role-basic`: `attachments-upload-flow.sh acceptance <acceptance_uuid> <file>`. List with `fs-files-list.sh acceptance <acceptance_uuid>`. Download with `fs-file-get.sh <file_uuid>`.

`work-acceptances-attachments-add.sh <acceptance_uuid> <file_uuid> [...]`:

1. `GET /api/fs?entity_type=acceptance&entity_id=<acceptance_uuid>` and collect active `data.items[].file_id`.
2. Append the new ids, keep order, drop case-insensitive duplicates.
3. `PATCH /api/work/activities/acceptances/:id` with `{"attachmentFileIds":[...]}` and `Content-Type: application/json`.

`work-acceptances-attachments-remove.sh <acceptance_uuid> <file_uuid> [...]`:

1. Load the same active set.
2. Drop the named ids. `[]` is valid when the last file is removed.
3. Refuse the PATCH when none of the named ids are in that set.
4. `PATCH` the same `attachmentFileIds` body.

Use the remove script rather than `DELETE /api/fs/:id`. Reconcile on the activity PATCH is what records the attachment change in Work history. File errors (`FILE-ERR-0xx`) are documented in `role-basic`.

Parent requester files: `fs-files-list.sh service_request <parent_request_id>`. A child acceptance assignee, or a member of that acceptance's assigned group, is a reader. `role.users.registered` holds `work:requests:attachments_requester:read`.

### History

`role-basic` calls `GET /api/work/history` and `GET /api/work/history/export`.

- `history-list.sh --entity-type acceptance --entity-id <acceptance_uuid>`
- `history-export.sh --entity-type acceptance --entity-id <acceptance_uuid> --output <file>`

Requires `can_view_history` or `can_export_history`. A hidden acceptance is `WORK_AC-ERR-001`. A visible acceptance with the flag false is `AZN-ERR-403`. List success is `WORK-SUC-006`.

## Error handling

| Code | What to do |
| --- | --- |
| `AUT-ERR-401` | The wrapper re-authenticates once. If it persists, check `API_KEY` and `BASE_URL`. |
| `AZN-ERR-403` | The row is visible but `can_view_history` or `can_export_history` is false. |
| `REQ-ERR-001` | The body could not be bound. Send `Content-Type: application/json` and camelCase keys. |
| `VAL-ERR-001` / `VAL-ERR-400` | A field is missing or not in the allowed set. `paused`, or a rejection note shorter than 10 characters, is this case. |
| `WORK_AC-ERR-001` | Acceptance id does not exist or is not visible. |
| `WORK_AC-ERR-002` | `can_manage` is false, or `attachmentFileIds` was sent without `can_edit_attachments`. Admin `update:all` is the override. Coordinator, practice manager, and auditor are not, unless assigned. |
| `WORK_AC-ERR-003` | The acceptance is already complete. Reload. Do not retry. |
| `SYS-ERR-500` | Server failure. Retry once, then stop. |

## Non-goals

- `POST /api/work/activities/acceptances/delete` (that is `role-work-admin`)
- `DELETE /api/fs/:id` for an acceptance file (use `work-acceptances-attachments-remove.sh`)
- Service-request work tab and discussion
- Manual tasks and approvals
- Uploading bytes (that is `role-basic`)
- Creating an acceptance
- Deciding an acceptance when `can_manage` is false
- A paused status
