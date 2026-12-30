# Work service requests API contract

<!--
version: 0.29.20
Short description: Service-request endpoint contract for role-work-service-requests.
File: api-contract.md
Last release: 0.29.20

Changes in v0.29.20:
- Split capabilities: can_execute_work, can_edit_work, can_claim, can_unassign, can_assign, can_edit_work_notes, can_edit_support_attachments, can_escalate.
- PATCH /work accepts claim. A lost claim race is 409 WORK-ERR-008. A group/user mismatch is 400 WORK-ERR-009.
- UpdateRequestWorkResponse includes capabilities. Execution is assignee-only plus work:requests:work:execute:all.
- Eight stored statuses. reopened is gone. POST /drop, POST /reopen, and the detail fields reopen_count, last_reopened_at, drop_reason, approval_status, open_blocking_resolve_count, open_acceptances_count, and auto_close_at.
- resolved to closed is auto-close or BPMN only. WORK-ERR-010 blocks reopen while an acceptance is open. WORK-ERR-011 is a short drop reason.
- can_view_history is history:read or support. History is GET /api/work/history through role-basic history-list.sh.

Changes in v0.29.14:
- On GET /api/work/requests/:id, data.definition may include form.tabs, field tabKey, and type section. Those are layout-only. data.answers stays a flat map, and a section field stores no answer.

Changes in v0.29.8:
- Work PATCH effort keys are estimated_effort_minutes and actual_effort_minutes.
- Planning fields are omit-preserves: WBS path, WBS billing code, phase, work stream, the execution window, and actual start.
- List sort keys use those names. Activity effort keys still sort as created_at.

Changes in v0.28.18:
- Document work:* route gates, system roles, dynamic service roles, and data.capabilities.
- Document redaction, the work_notes PATCH caveat, both attachment zones, chat, and history.
- Document support_attachment_file_ids as omit-preserves, and the 4000-character work_notes limit.
- Point bulk delete and Work settings writes at role-work-admin.

Changes in v0.28.13:
- Document kb_article fields, the full-replacement kb_article_id rule, and reference answers.
- Point directory search, inbox, discussion, and files at role-basic.

Changes in v0.28.3:
- Initial contract: visibility, can_manage, can_cancel, work-tab PATCH, cancel, service search, and practices settings.
- Directory search and the notifications inbox point at role-basic. Discussion points at role-basic.
-->

Reference for `role-work-service-requests`.

Read `data.capabilities` on the detail row before writing. A role name is not the gate. The list row has `can_cancel` and does not carry the full capability object.

All `/api/work/*` routes this skill calls require:

```http
Authorization: Bearer <JWT>
```

and `work:module:access`. `GET /api/work/requests` and `GET /api/work/requests/:id` also require `work:requests:read`. The scripts obtain the JWT through `role-request.sh`. A `401` or `AUT-ERR-401` is retried once after re-auth. Do not call `curl` against `/api/*` yourself.

## Envelope

Success:

```json
{"success": true, "code": "WORK-SUC-001", "data": {}}
```

Failure:

```json
{"success": false, "code": "VAL-ERR-400"}
```

List payloads put rows under `data.requests` and paging under `data.pagination`. Pagination keys are camelCase: `totalItems`, `totalPages`, `currentPage`, `itemsPerPage`. Row fields are snake_case.

## Visibility

Without `work:requests:read:all`, list and detail include a request when the caller is the requester, the beneficiary, a watcher, the assigned user, a member of the assigned group, the owner of that group, the service owner, the technical owner, the dispatcher, or a member of any group linked to the service.

`role.work.admin`, `role.work.auditor`, `role.work.serviceCoordinator`, and `role.work.servicePracticeManager` hold `work:requests:read:all` and see every request. The company head does not. `company_head` appears only inside `escalation_targets` as a watch-list candidate.

`scope=mine` is the requester, beneficiary, and watcher queue. `scope=team` is requests whose assigned group is one of the caller's groups. A support-tier member who is not in that assigned group uses `scope=all` (still limited by visibility).

## System roles and dynamic service roles

`role.work.admin` holds every `work:*` permission, including `work:requests:work:execute:all`, `work:requests:cancel:all`, and `work:requests:attachments_requester:update:all`.

`role.work.auditor` holds read-only oversight: both chats read, history read, and `work:settings:read:all`. It does not hold update, assign, post, cancel all, or delete.

`role.work.serviceCoordinator` holds cross-service operational management (triage work fields, notes, assign, escalate, support attachments, both chats read and post, history read). It does not hold `work:requests:work:execute:all`, delete, settings, `work:requests:cancel:all`, or `work:requests:attachments_requester:update:all`.

`role.work.servicePracticeManager` holds the coordinator set plus queue delete and `Work.*` settings read and update. Delete and settings writes are `role-work-admin`.

`role.users.registered` holds `work:module:access`, `work:requests:read:own`, `work:requests:cancel:own`, requester-attachment read and update own, support-attachment read, requester-chat read and post own, and history read. Every account holds this role, so own-scope flags still apply on top of a broader role when the account is the requester, the beneficiary, or a watcher.

Dynamic roles `owner`, `technical_owner`, `dispatcher`, and `support_tier1` .. `support_tier3` isolate one service. On a request for that service, a support relationship plus `work:module:access` still grants view of work, notes, attachments, chats, related items, process, and history. The relationship is the assignee, a fulfillment-group member, the assigned-group owner, the service owner, the technical owner, the dispatcher, or support tier 1, 2, or 3. It does not include the company head. Execution is the assignee, or `work:requests:work:execute:all`. A fulfillment-group peer claims an unassigned request; that peer does not execute and does not steal an assigned request.

`can_manage` remains on the detail row. It is true for that support relationship or when the caller holds any of `work:requests:work:update:all`, `work:requests:work:execute:all`, `work:requests:work_notes:update:all`, `work:requests:assign:all`, `work:requests:escalate:all`, or `work:requests:attachments_support:update:all`. Use `data.capabilities` for the action.

## Capabilities and redaction

`data.capabilities` on `GET /api/work/requests/:id`:

| Flag | Meaning |
| --- | --- |
| `can_cancel` | Not `resolved`, `closed`, `cancelled`, `dropped`, or `failed`, and cancel all, or cancel own as requester or beneficiary. |
| `can_drop` | `new`, `in_progress`, or `paused`, and cancel all, `can_execute_work`, or service manager / assigned-group owner with module access. |
| `can_reopen` | `resolved`, requester or beneficiary with cancel own, reopen enabled, and no open acceptance. |
| `can_resume` | `paused` with `awaiting_requester`, and resume enabled. |
| `can_view_work` | Work read, work update all, or support. |
| `can_edit_work` | Not `closed`, `cancelled`, `dropped`, or `failed`, and work update all, or assignee, assigned-group owner, service owner, technical owner, or dispatcher with module access. Resolved stays editable. |
| `can_execute_work` | Same window, and `work:requests:work:execute:all` or the assignee with module access. |
| `can_view_work_notes` | Notes read, notes update all, or support. |
| `can_edit_work_notes` | Same window as `can_edit_work`, and notes update all or support. `work:requests:work_notes:update:own` does not set it. |
| `can_assign` | Same window, and assign all or the same triage set as `can_edit_work`. |
| `can_claim` | Same window, unassigned with an assigned group, and the caller is a fulfillment-group member; or `can_assign` while the caller is not the assignee. |
| `can_unassign` | Same window, an assignee and an assigned group, and the caller is the assignee or has `can_assign`. |
| `can_escalate` | Same window, and escalate all, or support while unassigned or the caller is the assignee, assigned-group owner, or a service manager. |
| `can_view_requester_attachments` | Requester-attachment read, update all, or support. |
| `can_edit_requester_attachments` | Not `resolved`, `closed`, `cancelled`, `dropped`, or `failed`, and update all, or update own as requester or beneficiary. |
| `can_view_support_attachments` | Support-attachment read, update all, or support. The registered requester grant includes this read. |
| `can_edit_support_attachments` | Same window as requester-attachment edit, and support-attachment update all or support. |
| `can_view_requester_chat` | Requester-chat read, post all, or support. |
| `can_post_requester_chat` | Same window as `can_edit_work`, and post all, or post own as requester, beneficiary, watcher, or support. |
| `can_view_internal_chat` | Internal-chat read, post all, or support. |
| `can_post_internal_chat` | Internal-chat post all or support. Stays true after close. |
| `can_view_related_items` | Related read, or support. |
| `can_view_process` | Process read, or support. |
| `can_view_history` | History read or support. |

When the flag is false, the detail response redacts:

- `work_notes` is null
- `process_instance` is omitted
- `related_items` is `[]` and `related_items_total` is 0
- `escalation_targets` is `{}`

List rows null `work_notes` under the same notes rule. `PATCH /work`, cancel, and the requester-attachment PATCH also null `work_notes` in the response when `can_view_work_notes` is false.

Custom-role caveat: `can_edit_work` or `can_edit_support_attachments` can be true while `can_view_work_notes` is false. The preserve scripts copy the redacted null into `work_notes`. On this PATCH, an omitted key and null both mean "set notes to null". If stored notes are non-empty and `can_edit_work_notes` is false, the server returns `WORK-ERR-002` before it writes. The script cannot preserve notes it cannot see.

## Field naming

`PATCH /api/work/requests/:id/work` uses snake_case:

| Key | Rule |
| --- | --- |
| `priority` | Required integer 1..5. `1` is highest. |
| `status` | Required. Writable: `new`, `in_progress`, `paused`, `resolved`, `dropped`. Stored also includes `closed`, `cancelled`, and `failed`. There is no `reopened`. `resolved` to `closed` is auto-close or BPMN only. |
| `pause_reason` | Required when `status` is `paused`: `awaiting_requester`, `awaiting_third_party`, `scheduled`, `other`. Any other status stores null. |
| `assigned_group_id` | UUID or null. Omitted, null, and `""` all clear the group. |
| `assigned_user_id` | UUID or null. Omitted, null, and `""` all clear the user. |
| `claim` | Boolean. `true` marks a 1-click self-claim. The body must also set `assigned_user_id` to the caller. |
| `work_notes` | String or null. Omitted clears the notes. A string longer than 4000 characters is `VAL-ERR-400`. |
| `kb_article_id` | UUID string, `null`, or `""`. Always written. Omitted, `null`, and `""` store null and clear the article. |
| `watch_list` | UUID string array. Omitted keeps the current list. Present, including `[]`, replaces the list. |
| `estimated_effort_minutes` | Integer >= 0, or null to clear. Omitted keeps the current value. |
| `actual_effort_minutes` | Integer >= 0, or null to clear. Omitted keeps the current value. |
| `wbs_path` | String of at most 64 characters, or null to clear. Omitted keeps the current value. |
| `wbs_billing_code` | String of at most 64 characters, or null to clear. Omitted keeps the current value. |
| `phase` | String of at most 250 characters, or null to clear. Omitted keeps the current value. |
| `work_stream` | String of at most 250 characters, or null to clear. Omitted keeps the current value. |
| `execution_calendar_window_start_at` | Non-empty RFC3339 string, or null to clear. Omitted keeps the current value. |
| `execution_calendar_window_end_at` | Non-empty RFC3339 string, or null to clear. Omitted keeps the current value. |
| `actual_start_at` | Non-empty RFC3339 string, or null to clear. Omitted keeps the current value. |
| `support_attachment_file_ids` | UUID string array, or null. Omitted and null keep the current `service_request_support` files. An array, including `[]`, replaces the set. |
| `drop_reason` | Required when `status` is `dropped`. At least 10 characters after trim. A short reason is `WORK-ERR-011`. |

The GET object names the assigned group `group_id`. The scripts read `group_id` and send `assigned_group_id`.

`PATCH /api/work/requests/:id/requester-attachments` is camelCase. The only field is `attachmentFileIds`, an array of UUID strings. Null or an omitted field is `VAL-ERR-400`. `[]` clears the `service_request` zone.

A group must be an active non-system group. A user must be an active standard or bot account. Otherwise the server returns `VAL-ERR-400`. When assignment changes and both a group and a user are set, the user must be an active member of that group. A mismatch is `400 WORK-ERR-009`.

When `AdminApp.Practices` / `time_tracking.require_actual_on_close` is true, resolving or closing a request with no actual effort returns `VAL-ERR-400`.

Closed, cancelled, dropped, and failed requests are not updated (`VAL-ERR-400`). A missing id is `WORK-ERR-001`. A caller who cannot change the field, or who adds a practice manager or the company head against the escalation policy, receives `WORK-ERR-002`. Reopen from `resolved` is blocked while an acceptance is open (`409 WORK-ERR-010`).

## Destructive-safe scripts

`work-requests-update-work.sh` loads the current row and builds priority, status, pause_reason, assigned_group_id (from `group_id`), assigned_user_id, work_notes, and kb_article_id. It does not put `support_attachment_file_ids` or the planning fields on that baseline. The caller's snake_case patch is merged on top. `--kb-article <uuid>` sets `kb_article_id`. `--kb-article none` or `""` sets it to null and wins over the patch. Omitting both keeps the current article. `watch_list`, `estimated_effort_minutes`, `actual_effort_minutes`, `wbs_path`, `wbs_billing_code`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`, `actual_start_at`, and `support_attachment_file_ids` stay off the wire unless the patch contains them. A present `support_attachment_file_ids` array replaces the support set. The script warns and points at the support add and remove scripts. An empty patch still rewrites the overwrite fields, including `kb_article_id`.

`work-requests-assign.sh` changes only the flags you pass. `--group-id none` and `--user-id none` send null. `--unassign` is the same as `--user-id none`. `--claim` reads `bot_user_id` from `GET /api/admin/org/bot/self/keys`, sets `assigned_user_id` to that id, and sends `"claim": true`. An omitted flag keeps the current id. `kb_article_id` is copied from the GET row. Support files stay because the key is omitted.

`work-requests-status.sh` sets `status`. For `paused` it sends `pause_reason` (the flag, or the current reason when the request is already paused). `--actual-effort-minutes` and `--work-notes` are optional. `work_notes` over 4000 characters is rejected by the script and by the server.

`work-requests-watchers-add.sh` unions `data.watch_list` with the new user ids, preserving order and dropping case-insensitive duplicates, and sends that array together with the current overwrite fields, including `kb_article_id`.

`work-requests-requester-attachments-add.sh` lists active `service_request` files (`data.items[].file_id`), unions the new ids, and sends `{"attachmentFileIds":[...]}`.

`work-requests-requester-attachments-remove.sh` subtracts the named ids. If none of them are active it exits non-zero and does not PATCH. The remaining array may be `[]`.

`work-requests-support-attachments-add.sh` and `work-requests-support-attachments-remove.sh` do the same for `service_request_support`, then send the work baseline plus `support_attachment_file_ids`. They refuse the call when `can_edit_support_attachments` is false. The remove script exits non-zero when none of the named ids are active.

Upload first with `role-basic` `scripts/attachments-upload-flow.sh`, then pass `data.file_id` to the add script. Do not delete these zones with `DELETE /api/fs/:id`. The reconcile routes emit Work history and notifications. A direct file delete does not.

## Escalation targets

`GET /api/work/requests/:id` returns `data.escalation_targets` only when `can_escalate` is true. Otherwise the object is empty.

```json
{
  "support_tier2": {"group_id": "uuid", "group_name": "Tier 2", "allowed": true},
  "support_tier3": {"group_id": "uuid", "group_name": "Tier 3", "allowed": true},
  "practice_manager": {
    "user_id": "uuid-of-first-member",
    "users": [{"user_id": "uuid", "username": "a", "display_name": "A"}],
    "allowed": true
  },
  "company_head": {"user_id": "uuid", "username": "head", "display_name": "Head", "allowed": true}
}
```

Functional escalation assigns `support_tier2.group_id` or `support_tier3.group_id` with `work-requests-assign.sh --group-id` when `allowed` is true. Hierarchical escalation adds each `practice_manager.users[].user_id` and `company_head.user_id` with `work-requests-watchers-add.sh` when `allowed` is true. `practice_manager.user_id` is only the first member. Practice-manager membership is `role.work.servicePracticeManager`.

A caller with `work:requests:work:update:all` or `work:requests:escalate:all` is treated as `coordinator` for both hierarchical checks. Read `allowed` before acting. Other new watchers are not gated by that policy.

Default policies, overridable in `AdminApp.Practices`:

- `escalation.practice_manager.policy`: `assignee`, `fulfillment_group`, `support_tier_group`, `assigned_group_owner`, `dispatcher`, `technical_owner`, `service_owner`, `coordinator`
- `escalation.company_head.policy`: `assigned_group_owner`, `dispatcher`, `technical_owner`, `service_owner`, `coordinator`, `practice_manager`

`company_head` here is an escalation target. It is not a read or manage grant.

## Endpoints

### `GET /api/work/access`

Script: `work-access-get.sh`. No query and no body.

Success `WORK-SUC-007`:

```json
{
  "has_service_support_role": false,
  "has_assigned_requests": false,
  "has_manual_tasks": false,
  "has_approvals": false,
  "has_acceptances": false
}
```

Membership facts only. `has_service_support_role` is a service owner, technical owner, dispatcher, support tier 1..3 member, or the owner of a group assigned on a service request or a manual task.

### `GET /api/work/requests`

Script: `work-requests-list.sh`. Requires `work:requests:read` in addition to `work:module:access`.

Query names: `scope` (`mine`, `assigned`, `team`, `unassigned`, `all`), `search` (the script rejects fewer than 2 characters), repeated `status`, repeated `urgency` (`low`, `medium`, `high`, `critical`), `serviceId`, `assignee` (`all`, `me`, `unassigned`, `user`), `assignedUserId`, `assignedGroupId`, `requester` (`all`, `me`, `user`), `requesterUserId`, `language` (`english`, `russian`), `page`, `itemsPerPage` (1..100, default 25), `sortBy`, `sortDesc`.

List status values are `new`, `in_progress`, `paused`, `resolved`, `closed`, `cancelled`, `dropped`, and `failed`. There is no `reopened`. The work PATCH does not accept `cancelled` or `failed`.

`sortBy` keys the server orders by: `created_at`, `request_number`, `status`, `urgency`, `title`, `service`, `requester`, `assignee`, `form`, `impact`, `priority`, `requested_for`, `group`, `quantity`, `pause_reason`, `updated_at`, `resolved_at`, `closed_at`, `estimated_effort_minutes`, `actual_effort_minutes`, `total_estimated_effort_minutes`, `total_actual_effort_minutes`, `wbs_path`, `wbs_billing_code`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`, `actual_start_at`. The script also accepts `activities_estimated_effort_minutes` and `activities_actual_effort_minutes`. Those two have no order expression and sort as `created_at`. The response still includes them as fields. `total_estimated_effort_minutes` and `total_actual_effort_minutes` are the keys that include activity effort.

Success `WORK-SUC-001`. Rows are `data.requests`, including `can_cancel`, the effort fields, `kb_article_id`, `kb_article_short_id`, `kb_article_title`, `kb_article_tree_id`, `reopen_count`, `last_reopened_at`, `drop_reason`, and `approval_status`.

### `GET /api/work/requests/:id`

Script: `work-requests-get.sh`. Optional `language`. Requires `work:requests:read`.

Success `WORK-SUC-002`. `data` adds `answers`, `definition`, `can_manage`, `can_cancel`, `capabilities`, `process_instance`, `related_items`, `watch_list`, `watch_list_users`, and `escalation_targets`, subject to the redaction above. The same row also carries the four `kb_article_*` fields, `reopen_count`, `last_reopened_at`, `drop_reason`, `approval_status`, `open_blocking_resolve_count`, `open_acceptances_count`, and `auto_close_at`.

`data.definition` may include `form.tabs` and per-field `tabKey` when the service-request form is multi-tab, and fields with `type: "section"`. Those are layout only. `data.answers` stays a flat `{fieldKey: value}` map. A section field stores no answer.

### Dictionary answers on `data.answers`

A custom `type: "reference"` field is a dictionary answer:

- `bindingMode: "linked"`, `multiple: false`: one item UUID string.
- `bindingMode: "linked"`, `multiple: true`: an array of item UUID strings.
- `bindingMode: "snapshot"`: the server stores `{ "id", "code", "label" }` for one item, or an array of those objects. Submit a UUID string or an array of UUID strings; the saved answer keeps the label copied from the active dictionary item.

Item UUIDs come from `role-basic` `scripts/reference-dictionary-items.sh <dictionary_id>`. Dictionary ids come from `scripts/reference-dictionaries-options.sh`.

### `PATCH /api/work/requests/:id/work`

Scripts: `work-requests-update-work.sh`, `work-requests-assign.sh`, `work-requests-status.sh`, `work-requests-watchers-add.sh`, `work-requests-support-attachments-add.sh`, `work-requests-support-attachments-remove.sh`.

The handler allows the call when any of `can_execute_work`, `can_edit_work`, `can_edit_work_notes`, `can_assign`, `can_claim`, `can_unassign`, `can_escalate`, or `can_edit_support_attachments` is true. Each changed field is checked again. Status, pause reason, actual effort, and actual start need `can_execute_work`. Priority, estimate, KB article, watch list, and planning fields need `can_edit_work`. A group move onto support tier 2 or 3 is allowed with `can_escalate`. Other assignment changes need `can_assign`, except a self-claim with `can_claim` and a self-unassign with `can_unassign`. A `support_attachment_file_ids` array needs `can_edit_support_attachments`. A lost claim race is `409 WORK-ERR-008`.

Example that pauses a request and leaves assignment, notes, the article, and support files to the script:

```json
{"status": "paused", "pause_reason": "scheduled"}
```

Success `WORK-SUC-003`. The response includes fresh `capabilities`.

### `PATCH /api/work/requests/:id/requester-attachments`

Scripts: `work-requests-requester-attachments-add.sh`, `work-requests-requester-attachments-remove.sh`.

```json
{"attachmentFileIds": ["uuid-already-there", "uuid-just-uploaded"]}
```

Requires `can_edit_requester_attachments`. Success `WORK-SUC-003`. The response is the work-tab shape, with `work_notes` redacted when the caller cannot view them.

### `POST /api/work/requests/:id/cancel`

Script: `work-requests-cancel.sh`. No body.

Allowed when `can_cancel` is true. A caller who is not allowed receives `WORK-ERR-002`. A party whose status is `resolved`, `closed`, `cancelled`, `dropped`, or `failed` receives `VAL-ERR-400`. A missing id is `WORK-ERR-001`.

Success `WORK-SUC-003`. The response `data` is the work-tab shape.

### `POST /api/work/requests/:id/drop`

Script: `work-requests-drop.sh <request_uuid> --reason "<text>"`.

```json
{"reason": "No longer needed after the vendor withdrew."}
```

Allowed when `can_drop` is true (`new`, `in_progress`, or `paused`). `reason` must be at least 10 characters after trim. A short reason is `WORK-ERR-011`. A caller who is not allowed receives `WORK-ERR-002`. Success `WORK-SUC-003`. The row stores `drop_reason` and status `dropped`. The server publishes `work.service_request.dropped`.

### `POST /api/work/requests/:id/reopen`

Script: `work-requests-reopen.sh <request_uuid>`. No body.

Allowed when `can_reopen` is true. The caller must be the requester or the beneficiary and hold `work:requests:cancel:own`. Success moves `resolved` to `in_progress`, increments `reopen_count`, stamps `last_reopened_at`, and publishes `work.service_request.reopened`. An open acceptance is `409 WORK-ERR-010`. A fulfiller may also PATCH `in_progress` from `resolved` when `can_execute_work` is true.

### `GET /api/work/services/search`

Script: `work-services-search.sh <query>`. Query `q`, `limit` (1..100, server default 20), `language` (server default `english`).

Success `WORK-SUC-004`. `data.items[]` has `uuid`, `name`, `service_id`.

### `GET /api/core/settings`

Script: `work-practices-settings-get.sh`.

Success `STG-SUC-002`. The payload is standard settings only (`is_public` false, not confidential), filtered to sections the caller may read.

With `settings:read:common` (held through `role.users.registered`), the response includes `AdminApp.Practices`:

- `escalation.practice_manager.policy`
- `escalation.company_head.policy`
- `priority.matrix`
- `time_tracking.require_actual_on_close`

`Work.Retention` and `Work.Fs.Quotas` are standard. They are included for `work:settings:read:all` (`role.work.auditor`, `role.work.servicePracticeManager`, `role.work.admin`) and also for `settings:read:common`. The Work prefix is not split, so the quota keys are not hidden from `settings:read:common`.

`Work.Visibility` is public. This route does not return it.

This skill does not update settings. `Work.*` writes are `role-work-admin`.

## Chat, files, and history

Chat and files are `role-basic`. On a service request the channel keys are `requester` and `internal`.

- `chat-channel-get.sh service_request <request_uuid> requester`
- `chat-channel-get.sh service_request <request_uuid> internal`
- `chat-message-post.sh service_request <request_uuid> <channel_key> <payload.json>`
- `chat-conversation-read.sh <conversation_uuid> [<last_read_message_uuid>]`

The server allows the channel when the caller can see the request and the matching capability is true. `can_post_requester_chat` follows the work window (`closed`, `cancelled`, `dropped`, and `failed` refuse it; `resolved` does not). `can_post_internal_chat` stays open after close. A refused channel is `COM-ERR-002`.

Message files use `entity_type` `comm_message` and the message UUID. Post with `hasAttachments: true`, then `attachments-upload-flow.sh comm_message <message_uuid> <path>`.

Two request file zones:

| Zone | `entity_type` | Read | Edit |
| --- | --- | --- | --- |
| Requester attachments | `service_request` | `can_view_requester_attachments` | `can_edit_requester_attachments`, then `attachmentFileIds` |
| Support attachments | `service_request_support` | `can_view_support_attachments` | `can_edit_support_attachments`, then `support_attachment_file_ids` |

List with `fs-files-list.sh <entity_type> <request_uuid>`. Download with `fs-file-get.sh <file_uuid>`. The list returns active files as `data.items[].file_id`.

History is `role-basic`:

- `history-list.sh --entity-type service_request --entity-id <request_uuid> [--include-children] [--category lifecycle|assignment|decision|attributes|attachments|children|all] [--actor-id <uuid>] [--limit N] [--before-at ISO --before-id <uuid>]`

`GET /api/work/history` succeeds as `WORK-SUC-006` when `can_view_history` is true. The history gate's `can_view_internal_notes` follows `can_view_work_notes`. When it is false, `work_notes` is stripped from changes and from snapshots, and an update that only changed `work_notes` is omitted. Categories are `all`, `lifecycle`, `assignment`, `decision`, `attributes`, `attachments`, and `children`. A hidden request is `WORK-ERR-001`. A visible request without the capability is `AZN-ERR-403`.

User and group search is `role-basic` `core-search-users.sh` and `core-search-groups.sh`. The inbox is `role-basic` `notifications-inbox-list.sh` and the related inbox scripts.

## Error handling

| Code | What to do |
| --- | --- |
| `AUT-ERR-401` | The wrapper re-authenticates once. If it persists, check `API_KEY` and `BASE_URL`. |
| `AZN-ERR-403` | The request is visible and the history capability is false. Do not retry. |
| `REQ-ERR-001` | The body or query could not be bound. Fix the JSON and send `Content-Type: application/json`. |
| `VAL-ERR-001` / `VAL-ERR-400` | A field is missing or not in the allowed set, `work_notes` exceeds 4000 characters, `attachmentFileIds` was omitted, or cancel was refused because the status is terminal or resolved. |
| `WORK-ERR-001` | Request id does not exist, or history was asked for a hidden request. |
| `WORK-ERR-002` | The capability check failed, including a preserve script that resent redacted `work_notes`, or the escalation policy refused a new practice-manager or company-head watcher. |
| `WORK-ERR-008` | Lost claim race (`409`). Reload the request. Do not retry the same claim. |
| `WORK-ERR-009` | Assigned user is not an active member of the assigned group (`400`). |
| `WORK-ERR-010` | Reopen refused because an acceptance is still open (`409`). |
| `WORK-ERR-011` | Drop reason shorter than 10 characters. |
| `COM-ERR-002` | The chat capability refused the channel. |
| `SYS-ERR-500` | Server failure. Retry once, then stop. |

File reconcile and upload errors use the `role-basic` file contract.

## Non-goals

- Creating a service request
- Manual tasks, approvals, and acceptances
- `POST /api/work/requests/delete` and the other bulk deletes (`role-work-admin`)
- `POST /api/admin/settings/update` and any `Work.*` settings write (`role-work-admin`)
- Admin service catalog routes
- Implementing chat or file bytes in this skill (those commands live in `role-basic`)
