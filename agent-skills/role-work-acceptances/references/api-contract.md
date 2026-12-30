# Work acceptances API contract

<!--
version: 0.29.20
Short description: Acceptance endpoint contract for role-work-acceptances.
File: api-contract.md
Last release: 0.29.20

Changes in v0.29.20:
- PATCH accepts assignedUserId and claim. A changed assignedGroupId is 403 WORK_AC-ERR-002.
- Split capabilities. can_edit_attachments stays assignee plus attachments:update:all.
- Claim race WORK_AC-ERR-005, group membership WORK-ERR-009, and waiting-token assignment sync.
- Status is new or complete. There is no in_progress and no actualStartAt.
- An unassigned group member may claim and decide in one PATCH. HTTP cancelled is WORK_AC-ERR-006. A short reject note is WORK_AC-ERR-007.
- can_view_history is work:acceptances:history:read or service support with work:module:access. History is GET /api/work/history through role-basic history-list.sh.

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

`can_execute` is true for `work:acceptances:update:all`, or for `work:acceptances:update:own` when the caller is `assigned_user_id`. `can_manage` equals `can_execute`. Group membership alone does not execute.

`role.work.admin` holds `work:acceptances:update:all`. That grant sets `can_execute` true on every open acceptance, including one assigned to someone else. This is the administrative decision override. The same role holds `work:acceptances:attachments:update:all`, so `can_edit_attachments` is true while the acceptance is not `complete`.

`role.work.serviceCoordinator`, `role.work.servicePracticeManager`, and `role.work.auditor` do not hold `work:acceptances:update:all`. They stay read-only for the decision: `can_execute` is false unless the caller is the assigned user. They can edit attachments only when they are the assignee, and only while the acceptance is open. `work:requests:work:update:all` does not set `can_execute`. Deciding in the read-only case returns `WORK_AC-ERR-002`.

`assigned_group_id` is immutable. A changed `assignedGroupId` is `403 WORK_AC-ERR-002`. User assignment requires an assigned group. A direct-user acceptance (no group) can be decided by the assignee or admin; claim, unassign, and user handoff stay unavailable.

`work:acceptances:read:all` (admin, coordinator, practice manager, auditor) lists and reads every acceptance. `role.users.registered` holds `read:own`, `update:own`, attachment read, and `attachments:update:own`.

Visibility without `read:all`: assignee, assigned-group member, assigned-group owner, or a parent relationship. On a service request that is the parent assignee, fulfillment group or its owner, service owner, technical owner, dispatcher, or a member of a group linked to the service. On a service order that is the service owner, technical owner, dispatcher, or a member of a group linked to the service. Requester, beneficiary, watcher, and company head are not readers.

Detail `data.capabilities`:

| Flag | Rule |
| --- | --- |
| `can_manage` / `can_execute` | Open, and `work:acceptances:update:all`, or `update:own` plus the assignee |
| `can_assign_user` | Open, an assigned group, and `update:all`, or `update:own` and the assignee or assigned-group owner |
| `can_claim` | Open, unassigned, an assigned group, and a group member with `update:own` or `update:all` |
| `can_unassign` | Open, an assignee and an assigned group, and `update:all`, or `update:own` and the assignee or assigned-group owner |
| `can_view_attachments` | `work:acceptances:attachments:read`, `attachments:update:all`, or service support with `work:module:access` |
| `can_edit_attachments` | Status is not `complete`, and `attachments:update:all`, or `attachments:update:own` and the caller is the assignee |
| `can_view_related` | `work:acceptances:related:read`, or service support with `work:module:access` |
| `can_view_history` | `work:acceptances:history:read`, or service support with `work:module:access` |

`can_view_related` false replaces `related_items` with `[]` and `related_items_total` with `0`. When the flag is true, related rows the caller cannot read are removed before the window.

## Endpoints

### `GET /api/work/activities/acceptances`

Script: `work-acceptances-list.sh`.

Query: `scope` (`assigned`, `team`, `unassigned`, `all`), `search`, repeated `status` (`new`, `complete`), `assignee`, `assignedUserId`, `assignedGroupId`, `page`, `itemsPerPage`, `sortBy`, `sortDesc`. There is no `language` query, no `in_progress`, and no `paused` status.

`sortBy`: `created_at`, `acceptance_number`, `title`, `status`, `assignee`, `group`, `completed_at`, `parent`, `wbs_path`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`. An unknown key sorts by `created_at`.

Success `WORK_AC-SUC-001`. List rows include `can_manage` and do not include `capabilities`.

### `GET /api/work/activities/acceptances/:id`

Script: `work-acceptances-get.sh`. Success `WORK_AC-SUC-002`. Missing or hidden id: `WORK_AC-ERR-001`.

The row includes `process_token_id`, `acceptance_notes`, `rejection_notes`, `outcome`, WBS and schedule fields, `can_manage`, `capabilities`, `related_items`, and `related_items_total`.

### `PATCH /api/work/activities/acceptances/:id`

Script: `work-acceptances-update.sh`. A decision needs `can_execute`, including the `role.work.admin` override. Assignment uses `can_assign_user`, `can_claim`, or `can_unassign`. Sending `attachmentFileIds` also requires `can_edit_attachments`.

```json
{"status": "complete", "outcome": "accepted", "acceptanceNotes": "Delivered as requested."}
```

`status`: `new`, `complete`. `in_progress` and `paused` are rejected.

`complete` requires `outcome` `accepted` or `rejected`. `rejected` requires `rejectionNotes` of at least 10 characters (`WORK_AC-ERR-007`). Completing as `accepted` stores `rejection_notes` as null. Completing as `rejected` stores `acceptance_notes` as null. HTTP `cancelled` is `WORK_AC-ERR-006`. An unassigned group member with `can_claim` may send `status: complete` in the same PATCH; the server claims the row and records the decision.

Schedule keys: `description`, `wbsPath`, `phase`, `workStream`, `executionCalendarWindowStartAt`, `executionCalendarWindowEndAt`, `predecessorIds`. There is no `actualStartAt`.

Assignment keys: `assignedUserId`, `claim`. Omitted keys stay unchanged. `""` or JSON null clears the user. `claim: true` marks a 1-click self-claim and requires `assignedUserId` of the caller. Do not send a different `assignedGroupId`. The new user must be an active member of the assigned group (`400 WORK-ERR-009`). A lost claim race is `409 WORK_AC-ERR-005`. If `process_token_id` names a waiting token, the PATCH copies the new assignee onto that token.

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

`role-basic` calls `GET /api/work/history`.

- `history-list.sh --entity-type acceptance --entity-id <acceptance_uuid>`

Requires `can_view_history`. A hidden acceptance is `WORK_AC-ERR-001`. A visible acceptance with the flag false is `AZN-ERR-403`. List success is `WORK-SUC-006`.

## Error handling

| Code | What to do |
| --- | --- |
| `AUT-ERR-401` | The wrapper re-authenticates once. If it persists, check `API_KEY` and `BASE_URL`. |
| `AZN-ERR-403` | The row is visible but `can_view_history` is false. |
| `REQ-ERR-001` | The body could not be bound. Send `Content-Type: application/json` and camelCase keys. |
| `VAL-ERR-001` / `VAL-ERR-400` | A field is missing or not in the allowed set. `paused`, or a rejection note shorter than 10 characters, is this case. |
| `WORK_AC-ERR-001` | Acceptance id does not exist or is not visible. |
| `WORK_AC-ERR-002` | The write capability is false, `assignedGroupId` changed, or `attachmentFileIds` was sent without `can_edit_attachments`. Admin `update:all` is the decision override. Coordinator, practice manager, and auditor are not, unless they are the assignee. |
| `WORK_AC-ERR-003` | The acceptance is already complete. Reload. Do not retry. |
| `WORK_AC-ERR-005` | Lost claim race (`409`). Reload. Do not retry the same claim. |
| `WORK_AC-ERR-006` | HTTP completion used outcome `cancelled`. |
| `WORK_AC-ERR-007` | Reject note shorter than 10 characters. |
| `WORK-ERR-009` | Assigned user is not an active member of the assigned group (`400`). |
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
