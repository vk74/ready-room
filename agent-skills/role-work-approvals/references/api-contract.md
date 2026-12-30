# Work approvals API contract

<!--
version: 0.29.20
Short description: Approval endpoint contract for role-work-approvals.
File: api-contract.md
Last release: 0.29.20

Changes in v0.29.20:
- PATCH accepts assignedUserId and claim. A changed assignedGroupId is 403 WORK_AP-ERR-002.
- Split capabilities, in-group handoff, claim race WORK_AP-ERR-005, group membership WORK-ERR-009, and waiting-token assignment sync.
- Status is new or complete. There is no in_progress, paused, pauseReason, or actualStartAt.
- An unassigned group member may claim and decide in one PATCH. HTTP cancelled is WORK_AP-ERR-006. A short reject note is WORK_AP-ERR-007.
- can_view_history is work:approvals:history:read or service support with work:module:access. History is GET /api/work/history through role-basic history-list.sh.

Changes in v0.29.19:
- Document parent_kind process_contract, parent_number, parent_status, data.contract_summary, null service_order and process_token_id, transactional contractDecisionHook on PATCH, and PRC-ERR-* codes.

Changes in v0.29.8:
- PATCH keys use wbsPath, the execution window, and actual start. There is no billing code and no effort field.
- List sort keys use the same snake_case names.

Changes in v0.28.18:
- Replace service-request permissions with work:approvals:* . update:all sets can_manage for role.work.admin.
- Document data.capabilities, service_order and related_items redaction, parent files, and history.

Changes in v0.28.13:
- Point shared auth at role-basic.

Changes in v0.28.3:
- Initial contract: assignee-only decision gate, service_order snapshot, status transitions, and the completion lock.
-->

Reference for `role-work-approvals`.

All routes below require:

```http
Authorization: Bearer <JWT>
```

The scripts obtain the JWT through `role-request.sh`. A `401` or `AUT-ERR-401` is retried once after re-auth. Do not call `curl` against `/api/*` yourself.

## Envelope

Success:

```json
{"success": true, "code": "WORK_AP-SUC-001", "data": {}}
```

Failure:

```json
{"success": false, "code": "WORK_AP-ERR-002"}
```

List rows are `data.approvals`. Pagination keys are camelCase. Row fields are snake_case. Request bodies are camelCase. Do not copy `approval_notes` or `rejection_notes` back as those keys. Send `approvalNotes` and `rejectionNotes`.

## Permissions and the decision gate

`can_execute` is true for `work:approvals:update:all`, or for `work:approvals:update:own` when the caller is `assigned_user_id`. `can_manage` equals `can_execute`. Group membership alone does not execute.

`role.work.admin` holds `work:approvals:update:all`. That grant sets `can_execute` true on every open approval, including one assigned to someone else. This is the administrative decision override.

`role.work.serviceCoordinator`, `role.work.servicePracticeManager`, and `role.work.auditor` do not hold `work:approvals:update:all`. They stay read-only for the decision: `can_execute` is false unless the caller is the assigned user. `work:requests:work:update:all` does not set `can_execute`. Deciding in that case returns `WORK_AP-ERR-002`.

`assigned_group_id` is immutable. A changed `assignedGroupId` is `403 WORK_AP-ERR-002`. User assignment requires an assigned group. A direct-user approval (no group) can be decided by the assignee or admin; claim, unassign, and user handoff stay unavailable. A `process_contract` approval uses the same assignment rules.

`work:approvals:read:all` (admin, coordinator, practice manager, auditor) lists and reads every approval. `role.users.registered` holds `read:own`, `update:own`, and `parent:read`.

Visibility without `read:all`: assignee, assigned-group member, assigned-group owner, or a parent relationship. On a service request that is the parent assignee, fulfillment group or its owner, service owner, technical owner, dispatcher, or a member of a group linked to the service. On a service order that is the service owner, technical owner, dispatcher, or a member of a group linked to the service. Requester, beneficiary, watcher, and company head are not readers.

`parent_kind` `process_contract` has no service-request parent admission. Without `read:all`, visibility is assignee, assigned-group member, or assigned-group owner. `parent_id` is the process version UUID. `parent_number` is `<process_code> v<version_number>`. `parent_status` is the process version status. `process_token_id` is null.

Detail `data.capabilities`:

| Flag | Rule |
| --- | --- |
| `can_manage` / `can_execute` | Open, and `work:approvals:update:all`, or `update:own` plus the assignee |
| `can_assign_user` | Open, an assigned group, and `update:all`, or `update:own` and the assignee or assigned-group owner |
| `can_claim` | Open, unassigned, an assigned group, and a group member with `update:own` or `update:all` |
| `can_unassign` | Open, an assignee and an assigned group, and `update:all`, or `update:own` and the assignee or assigned-group owner |
| `can_view_parent` | `work:approvals:parent:read`, or service support with `work:module:access` |
| `can_view_related` | `work:approvals:related:read`, or service support with `work:module:access` |
| `can_view_history` | `work:approvals:history:read`, or service support with `work:module:access` |

`can_view_parent` false sets `service_order` to null. `can_view_related` false replaces `related_items` with `[]` and `related_items_total` with `0`. When the flag is true, related rows the caller cannot read are removed before the window.

Approvals have no `/api/fs` entity type. There is no attachment script on this skill.

## Endpoints

### `GET /api/work/activities/approvals`

Script: `work-approvals-list.sh`.

Query: `scope` (`assigned`, `team`, `unassigned`, `all`), `search`, repeated `status` (`new`, `complete`), `assignee`, `assignedUserId`, `assignedGroupId`, `language` (`english`, `russian`), `page`, `itemsPerPage`, `sortBy`, `sortDesc`.

`sortBy`: `created_at`, `approval_number`, `title`, `status`, `assignee`, `group`, `completed_at`, `parent`, `wbs_path`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`. An unknown key sorts by `created_at`.

Success `WORK_AP-SUC-001`. List rows include `can_manage` and do not include `capabilities`.

### `GET /api/work/activities/approvals/:id`

Script: `work-approvals-get.sh`. Optional `language`. Success `WORK_AP-SUC-002`. Missing or hidden id: `WORK_AP-ERR-001`.

Detail adds `capabilities`, `related_items`, and `related_items_total`. When `can_view_parent` is true and `parent_kind` is `service_order` or `service_request`, `service_order` is the stamped parent:

| Field | Meaning |
| --- | --- |
| `id`, `order_number`, `title`, `description` | The order or request being approved |
| `service_id`, `service_name` | Service |
| `form_id`, `form_name`, `form_version_id`, `form_version_number` | Form version |
| `urgency`, `impact`, `quantity` | Priority inputs |
| `watch_list` | Watcher user ids |
| `requester_user_id`, `requester` | Who asked |
| `requested_for_user_id`, `requested_for` | Beneficiary |
| `answers`, `definition` | Submitted answers and the form definition |
| `created_at` | When the parent was created |

Read `service_order` before deciding. This skill does not update it.

When `parent_kind` is `process_contract`, `service_order` is null. Detail adds `contract_summary` (omitted for every other parent kind):

| Field | Meaning |
| --- | --- |
| `process_id` | Process UUID |
| `process_code` | Process code |
| `process_name` | Process name |
| `version_id` | Process version UUID. Pass this to `role-basic/scripts/process-contracts-review-get.sh` |
| `version_number` | Version number |
| `version_status` | Version status |
| `contract_status` | Stored contract status, or empty when no contract row exists |

`contract_summary` is loaded whenever `parent_kind` is `process_contract`. It is not cleared when `can_view_parent` is false. Read the full review before deciding.

The approval row also includes `process_token_id`, `parent_number`, `parent_status`, `approval_notes`, `rejection_notes`, `outcome`, WBS and schedule fields, and `can_manage`. There is no `pause_reason` and no `actual_start_at`.

### `PATCH /api/work/activities/approvals/:id`

Script: `work-approvals-update.sh`. A decision needs `can_execute`, including the `role.work.admin` override. Assignment uses `can_assign_user`, `can_claim`, or `can_unassign`.

```json
{"status": "complete", "outcome": "approved", "approvalNotes": "Matches the request."}
```

`status`: `new`, `complete`. There is no `in_progress` and no `paused`.

`complete` requires `outcome` `approved` or `rejected`. `rejected` requires `rejectionNotes` of at least 10 characters (`WORK_AP-ERR-007`). Completing as `approved` stores `rejection_notes` as null. Completing as `rejected` stores `approval_notes` as null. HTTP `cancelled` is `WORK_AP-ERR-006`. An unassigned group member with `can_claim` may send `status: complete` in the same PATCH; the server claims the row and records the decision.

Schedule keys: `description`, `wbsPath`, `phase`, `workStream`, `executionCalendarWindowStartAt`, `executionCalendarWindowEndAt`, `predecessorIds`.

Assignment keys: `assignedUserId`, `claim`. Omitted keys stay unchanged. `""` or JSON null clears the user. `claim: true` marks a 1-click self-claim and requires `assignedUserId` of the caller. Do not send a different `assignedGroupId`. The new user must be an active member of the assigned group (`400 WORK-ERR-009`). A lost claim race is `409 WORK_AP-ERR-005`. If `process_token_id` names a waiting token, the PATCH copies the new assignee onto that token.

Success `WORK_AP-SUC-003`.

A row whose status is already `complete` rejects every later PATCH with `WORK_AP-ERR-003` (409). Completion publishes `work.approval.completed`. A non-empty `process_token_id` on that event resumes the waiting process token.

When `parent_kind` is `process_contract` and the PATCH sets `status` to `complete`, the server runs `contractDecisionHook` (`HandleWorkApprovalCompletedTx`) in the same transaction before commit. Outcome `approved` decides pending clauses linked to this approval as approve. Outcome `rejected` decides them as reject and passes trimmed `rejectionNotes`. The hook always sends `override` false. A typed contract error is returned as that `PRC-ERR-*` code and the approval update is rolled back. `process_token_id` is null on these rows.

| HTTP | Code | When the contract hook rejects the completion |
| --- | --- | --- |
| 400 | `PRC-ERR-003` | Outcome is not approved or rejected |
| 400 | `PRC-ERR-004` | Reject note shorter than 10 runes after trim |
| 400 | `PRC-ERR-005` | Approve needs an override (`can_override` true, `can_approve` false) |
| 403 | `PRC-ERR-002` | Actor cannot approve or reject the clause |
| 404 | `PRC-ERR-001` | Linked clause or version is missing |
| 409 | `PRC-ERR-006` | Clause is no longer pending |
| 409 | `PRC-ERR-007` | Defined for revoke of a non-approved clause. This PATCH does not revoke |
| 409 | `PRC-ERR-008` | Defined. The Work hook does not emit it |
| 409 | `PRC-ERR-009` | Defined for withdraw. This PATCH does not withdraw |
| 409 | `PRC-ERR-010` | Defined for contract conflict. The Work hook does not emit it |

### Parent service-request files

`role-basic` `fs-files-list.sh service_request <parent_request_id>` lists requester files on the parent request. A child approval assignee, or a member of that approval's assigned group, is a reader of those files. `role.users.registered` holds `work:requests:attachments_requester:read`. Download with `fs-file-get.sh <file_uuid>`. This skill does not write them.

### History

`role-basic` calls `GET /api/work/history`.

- `history-list.sh --entity-type approval --entity-id <approval_uuid>`

Requires `can_view_history`. A hidden approval is `WORK_AP-ERR-001`. A visible approval with the flag false is `AZN-ERR-403`. List success is `WORK-SUC-006`.

## Error handling

| Code | What to do |
| --- | --- |
| `AUT-ERR-401` | The wrapper re-authenticates once. If it persists, check `API_KEY` and `BASE_URL`. |
| `AZN-ERR-403` | The row is visible but `can_view_history` is false. |
| `REQ-ERR-001` | The body could not be bound. Send `Content-Type: application/json` and camelCase keys. |
| `VAL-ERR-001` / `VAL-ERR-400` | A field is missing or not in the allowed set. A rejection note shorter than 10 characters is this case. |
| `WORK_AP-ERR-001` | Approval id does not exist or is not visible. |
| `WORK_AP-ERR-002` | The write capability is false, or `assignedGroupId` changed. Coordinator, practice manager, and auditor do not decide unless they are the assignee. `role.work.admin` does. |
| `WORK_AP-ERR-003` | The approval is already complete. Reload. Do not retry. |
| `WORK_AP-ERR-005` | Lost claim race (`409`). Reload. Do not retry the same claim. |
| `WORK_AP-ERR-006` | HTTP completion used outcome `cancelled`. |
| `WORK_AP-ERR-007` | Reject note shorter than 10 characters. |
| `WORK-ERR-009` | Assigned user is not an active member of the assigned group (`400`). |
| `PRC-ERR-002` | Completing a process-contract approval: the actor cannot decide the clause. |
| `PRC-ERR-004` | Completing a process-contract reject: the note is shorter than 10 characters. |
| `PRC-ERR-005` | Completing a process-contract approve that requires an override. Use the role-basic clause approve script with `--override`. |
| `PRC-ERR-006` | The linked clause is no longer pending. Reload the review. |
| `SYS-ERR-500` | Server failure. Retry once, then stop. |

## Non-goals

- `POST /api/work/activities/approvals/delete` (that is `role-work-admin`)
- Service-request work tab and discussion
- Manual tasks and acceptances
- Any `/api/fs` call that uploads or reconciles files for an approval
- Creating an approval
- Deciding an approval when `can_manage` is false
- `GET /api/core/process-contracts/versions/:versionId/review` and clause approve, reject, or revoke (those are `role-basic`)
