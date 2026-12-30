---
name: role-work-service-requests
description: >
  Lists, reads, updates, assigns, cancels, drops, reopens, and reconciles
  attachments on Work service requests for any bot that can see them. Use when
  working the request queue, the work tab, watchers, escalation, requester or
  support files, request chat, request history, the access probe, or the
  practice and Work settings the account may read.
last_release: "0.29.20"
compatibility: Requires curl, jq, and network access to the running instance. Self-contained — auth helper scripts are vendored in scripts/_lib when the skill pack is built (set REQUEST_SCRIPT to override).
required_environment_variables:
  - name: BASE_URL
    prompt: Instance base URL (e.g. https://example.com or http://localhost:7070)
    help: No trailing slash.
    required_for: full functionality
  - name: API_KEY
    prompt: Bot API key in bkey_<key_id>_<secret> format
    help: Used by role-basic to exchange for JWT.
    required_for: full functionality
  - name: TLS_INSECURE
    prompt: Set to 1 for self-signed TLS in dev/test
    help: Optional. When 1/true/yes/on, scripts pass -k to curl.
    required_for: self-signed deployments
  - name: CA_CERT_FILE
    prompt: Path to a PEM CA certificate for the endpoint
    help: Optional. Preferred over TLS_INSECURE for trusted self-hosted certs.
    required_for: custom/private CA deployments
  - name: AGENT_HOME
    prompt: Base directory for local agent cache and state
    help: Optional. Defaults to ~/.agent-skills; used by role-basic cache files.
    required_for: custom local runtime layout
---

# role-work-service-requests

<!--
version: 0.29.20
Short description: Service-request operations for any Work bot persona.
File: SKILL.md
Last release: 0.29.20

Changes in v0.29.20:
- Split capabilities: can_execute_work, can_edit_work, can_claim, can_unassign, can_assign, can_edit_work_notes, can_edit_support_attachments, can_escalate.
- Execution is assignee-only, plus work:requests:work:execute:all for role.work.admin.
- Document claim true, 409 WORK-ERR-008, 400 WORK-ERR-009, and capabilities on the work PATCH response.
- work-requests-assign.sh accepts --claim and --unassign. --user-id none still clears the assignee.
- Stored statuses are new, in_progress, paused, resolved, closed, cancelled, dropped, and failed. reopened is gone.
- POST /drop needs a reason of at least 10 characters. resolved to closed is auto-close or BPMN only.
- Reopen moves resolved to in_progress, increments reopen_count, and is blocked while an acceptance is open.
- GET detail returns reopen_count, last_reopened_at, drop_reason, approval_status, open_blocking_resolve_count, open_acceptances_count, and auto_close_at.
- can_view_history is history:read or a support relationship. History is the role-basic list feed.

Changes in v0.29.14:
- On GET /api/work/requests/:id, data.definition may include form.tabs, field tabKey, and type section. Those are layout-only. data.answers stays a flat map, and a section field stores no answer.

Changes in v0.29.8:
- Work-tab effort keys are estimated_effort_minutes and actual_effort_minutes.
- Omitted WBS, phase, work stream, execution window, and actual start stay unchanged.
- List sort keys use those names plus the activity and total effort fields.

Changes in v0.28.18:
- Replace the old read-all and update-all role story with work:* gates, the four system roles, and per-service dynamic roles.
- Act from data.capabilities. Document server redaction and the work_notes PATCH caveat.
- Add the access probe and the requester and support attachment preserve scripts.
- Point chat, both attachment zones, and history export at role-basic. Point bulk delete and Work settings writes at role-work-admin.

Changes in v0.28.13:
- Document kb_article_id on request rows and the work-tab PATCH, including --kb-article.
- Document reference dictionary answers on service-request answers.
- Point auth, discussion, and files at role-basic.

Changes in v0.28.3:
- Initial skill: list, read, work-tab update, assign, status, watchers, cancel, service search, and practices settings.
- Directory search and the notifications inbox are role-basic scripts. Discussion is role-basic.
-->

Work service requests for any bot that can see a request. Read `data.capabilities` on `GET /api/work/requests/:id` before writing. The list row does not carry that object. This skill does not decide approvals or acceptances, and it does not execute manual tasks.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role composition

- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Pick a user or a group with `role-basic` `scripts/core-search-users.sh` and `scripts/core-search-groups.sh`.
- The in-app inbox is `role-basic`: `notifications-inbox-list.sh`, `notifications-inbox-get.sh`, `notifications-inbox-read.sh`, `notifications-inbox-unread.sh`, `notifications-inbox-read-all.sh`, `notifications-inbox-read-by-subject.sh`, `notifications-inbox-delete.sh`, and the mute scripts.
- Chat, file upload, file list, file download, and work-item history are `role-basic`. The playbooks below name the exact commands. This skill reconciles the two service-request file zones after the upload.
- Bulk delete (`POST /api/work/requests/delete`) and writes of `Work.*` settings belong to `role-work-admin`. This skill only reads the settings sections the account may see.

## Route gates

Every route this skill calls requires `work:module:access`. List and detail also require `work:requests:read`. Finer actions are enforced inside the handler from `data.capabilities`, not from a second route permission.

`work-access-get.sh` calls `GET /api/work/access` (`WORK-SUC-007`). It returns `has_service_support_role`, `has_assigned_requests`, `has_manual_tasks`, `has_approvals`, and `has_acceptances`. Those are membership facts. They do not grant permissions. `has_service_support_role` is a service owner, technical owner, dispatcher, support tier 1..3 member, or the owner of a group currently assigned on a service request or a manual task. The company head is not a membership fact.

## Who can see a request

Without `work:requests:read:all`, list and detail include a request when the bot is any of:

- the requester (`requester_user_id`) or the beneficiary (`requested_for_user_id`)
- a watcher (`watch_list`)
- the assigned user, a member of the assigned group, or the owner of that group
- the service owner, technical owner, or dispatcher
- a member of any group linked to the service

`work:requests:read:all` removes that filter. The company head has no hidden read path. `company_head` in `escalation_targets` is only a person who may be added to `watch_list` when `allowed` is true.

`scope` is a queue filter on top of visibility:

| scope | Rows |
| --- | --- |
| `mine` | Requester, beneficiary, or watcher. Use this for a requester or beneficiary bot. |
| `assigned` | `assigned_user_id` is the bot. |
| `team` | `assigned_group_id` is one of the bot's groups. This is the assigned fulfillment group, not every request on services the bot supports. |
| `unassigned` | No assigned user. |
| `all` | No extra queue filter. Default on the server. A support-tier member who is not in the assigned group still sees the service's requests here. |

## System roles

`role.work.admin` holds every `work:*` permission, including `work:requests:work:execute:all`, `work:requests:cancel:all`, and `work:requests:attachments_requester:update:all`. On an open request every capability can be true, including cancel, execution, and both attachment edits.

`role.work.auditor` is read-only oversight across the queue: both chats read, history read, work notes, both attachment zones, related items, the process, and `Work.*` settings read (`work:settings:read:all`). That role does not include update, assign, post, `work:requests:cancel:all`, or delete.

`role.work.servicePracticeManager` is the coordinator grant plus queue delete and `Work.*` settings read and update. Delete and settings writes are `role-work-admin`. This skill's read of settings is `work-practices-settings-get.sh`.

`role.work.serviceCoordinator` is cross-service operational management: triage work fields, notes, assign, escalate, support attachments, both chats (read and post), related items, process, and history read. That role does not include `work:requests:work:execute:all`, delete, settings, `work:requests:cancel:all`, or `work:requests:attachments_requester:update:all`. Lifecycle status, actual effort, and actual start need `can_execute_work`.

Every account also holds `role.users.registered`. Own-scope cancel and requester-attachment update still apply when that account is the requester or the beneficiary. Requester-chat post own also applies to a watcher. Read the capability flags on the row. Do not treat the role name as a denial of those own-scope flags.

`role.users.registered` is the own-scope baseline: `work:requests:read:own`, `work:requests:cancel:own`, requester-attachment read and `update:own`, support-attachment read, requester chat read and `post:own`, and history read. Visibility is still the relationship list above. Own-scope does not show every request.

## Dynamic service roles

`owner`, `technical_owner`, `dispatcher`, and `support_tier1` .. `support_tier3` apply to one service. On a request for that service, a support relationship (assignee, fulfillment-group member, assigned-group owner, owner, technical owner, dispatcher, or support tier 1..3) plus `work:module:access` still grants view of work and notes, both attachment zones, both chats, related items, process, and history read. Triage (`can_edit_work`, `can_assign`) is the assignee, the assigned-group owner, or the service owner, technical owner, or dispatcher. Execution (`can_execute_work`) is the assignee only, unless the caller holds `work:requests:work:execute:all`. A fulfillment-group peer who is not the assignee can claim an unassigned request and can collaborate on notes and support attachments. That peer cannot change status or steal an assigned request. Requester-attachment edit and cancel stay with the requester or beneficiary, or with `role.work.admin`.

A support relationship does not grant delete or settings writes.

## Capabilities

`GET /api/work/requests/:id` returns `data.capabilities`. Act on these flags. `can_manage` is still on the row. It is true for a support relationship or any of the six cross-queue work mutations (work update, work execute, work notes update, assign, escalate, support-attachment update, each `:all`). It is not a substitute for the flags below. The company head does not set `can_manage`.

| Flag | When it is true |
| --- | --- |
| `can_cancel` | Status is not `resolved`, `closed`, `cancelled`, `dropped`, or `failed`, and the caller has `work:requests:cancel:all` or has `work:requests:cancel:own` and is the requester or beneficiary. |
| `can_drop` | Status is `new`, `in_progress`, or `paused`, and the caller has `work:requests:cancel:all`, `can_execute_work`, or is the service owner, technical owner, dispatcher, or assigned-group owner with `work:module:access`. |
| `can_reopen` | Status is `resolved`, the caller is the requester or beneficiary with `work:requests:cancel:own`, requester reopen is enabled, and `open_acceptances_count` is 0. |
| `can_resume` | Status is `paused` with `awaiting_requester`, and requester resume is enabled. |
| `can_view_work` | Work read, work update `:all`, or a support relationship. |
| `can_edit_work` | Status is not `closed`, `cancelled`, `dropped`, or `failed` (resolved stays editable), and work update `:all`, or the assignee, assigned-group owner, service owner, technical owner, or dispatcher with `work:module:access`. Priority, estimate, KB article, watch list, and planning fields use this flag. |
| `can_execute_work` | Same open window, and `work:requests:work:execute:all` or the assignee with `work:module:access`. Status, pause reason, actual effort, and actual start use this flag. |
| `can_view_work_notes` | Notes read, notes update `:all`, or a support relationship. |
| `can_edit_work_notes` | Same open window as `can_edit_work`, and notes update `:all` or a support relationship. `work:requests:work_notes:update:own` does not set this flag. |
| `can_assign` | Same open window, and assign `:all` or the same triage set as `can_edit_work`. |
| `can_claim` | Same open window, unassigned, an assigned group, and the caller is a fulfillment-group member; or `can_assign` and the caller is not already the assignee. |
| `can_unassign` | Same open window, an assignee, an assigned group, and the caller is the assignee or has `can_assign`. |
| `can_escalate` | Same open window, and escalate `:all`, or support while the request is unassigned or the caller is the assignee, assigned-group owner, or a service manager. |
| `can_view_requester_attachments` | Requester-attachment read, requester-attachment update `:all`, or a support relationship. |
| `can_edit_requester_attachments` | Status is not `resolved`, `closed`, `cancelled`, `dropped`, or `failed`, and the caller has requester-attachment update `:all`, or has `update:own` and is the requester or beneficiary. |
| `can_view_support_attachments` | Support-attachment read, support-attachment update `:all`, or a support relationship. The requester can read this zone. |
| `can_edit_support_attachments` | Same closed window as requester attachments, and support-attachment update `:all` or a support relationship. |
| `can_view_requester_chat` | Requester-chat read, requester-chat post `:all`, or a support relationship. |
| `can_post_requester_chat` | Same open window as `can_edit_work`, and post `:all`, or post `:own` while the caller is requester, beneficiary, watcher, or support, or a support relationship. |
| `can_view_internal_chat` | Internal-chat read, internal-chat post `:all`, or a support relationship. |
| `can_post_internal_chat` | Internal-chat post `:all` or a support relationship. Stays open after the request is closed. |
| `can_view_related_items` | Related read, or a support relationship. |
| `can_view_process` | Process read, or a support relationship. |
| `can_view_history` | History read or a support relationship. |

## Server redaction

When the matching flag is false, detail hides the field:

- `can_view_work_notes` false: `work_notes` is null. The list applies the same rule per row.
- `can_view_process` false: `process_instance` is omitted.
- `can_view_related_items` false: `related_items` is `[]` and `related_items_total` is 0.
- `can_escalate` false: `escalation_targets` is an empty object.

The same `work_notes` redaction is applied to the response of `PATCH /work`, cancel, and the requester-attachment PATCH. Those responses also return a fresh `capabilities` object.

Custom-role caveat on `PATCH /work`: a role can hold `can_edit_work` or `can_edit_support_attachments` without `can_view_work_notes`. The GET then shows `work_notes` as null. `work-requests-update-work.sh` and both support-attachment scripts copy that null into the body. Omitted and null are the same on this route: the server compares them with the stored notes. When stored notes are non-empty and `can_edit_work_notes` is false, the call is `WORK-ERR-002` and nothing is written. The script cannot preserve notes it was not allowed to read. Seeded coordinator, practice manager, admin, and support relationships can read notes, so they do not hit this.

## Work-tab safety

`PATCH /api/work/requests/:id/work` replaces `kb_article_id` on every call. Omitting it stores null and clears the linked article. The same PATCH clears `assigned_group_id`, `assigned_user_id`, and `work_notes` when those keys are omitted. `work_notes` longer than 4000 characters is `VAL-ERR-400`.

`support_attachment_file_ids` is different. Omitting it, or sending null, leaves support files in place. An array, including `[]`, replaces the whole `service_request_support` set. The baseline inside `work-requests-update-work.sh`, `work-requests-assign.sh`, `work-requests-status.sh`, and `work-requests-watchers-add.sh` does not send that key.

`work-requests-update-work.sh` warns when the patch contains `support_attachment_file_ids` and points at `work-requests-support-attachments-add.sh` and `work-requests-support-attachments-remove.sh`.

The GET body names the assigned group `group_id`. The PATCH body names it `assigned_group_id`. The scripts copy `group_id` into `assigned_group_id`.

A 1-click claim sends `assigned_user_id` of the caller and `"claim": true`. `work-requests-assign.sh --claim` does that. `--unassign` or `--user-id none` clears the assignee and returns the request to the group. When the assigned group and user both change, the user must be an active member of that group or the server returns `400 WORK-ERR-009`. A lost claim race is `409 WORK-ERR-008`: reload and stop.

`watch_list`, `estimated_effort_minutes`, `actual_effort_minutes`, `wbs_path`, `wbs_billing_code`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`, and `actual_start_at` stay when omitted. `work-requests-watchers-add.sh` is the preserve-and-add path. A `watch_list` key inside `work-requests-update-work.sh` replaces the whole set.

`pause_reason` while `status` is `paused`: `awaiting_requester`, `awaiting_third_party`, `scheduled`, `other`.

Stored statuses are `new`, `in_progress`, `paused`, `resolved`, `closed`, `cancelled`, `dropped`, and `failed`. There is no stored `reopened` status.

Work-tab PATCH may write `new`, `in_progress`, `paused`, `resolved`, or `dropped`. A drop needs `drop_reason` of at least 10 characters (`WORK-ERR-011`). Prefer `work-requests-drop.sh`. `resolved` to `closed` is auto-close or BPMN only, not a manual HTTP PATCH. Reopen is `POST /api/work/requests/:id/reopen` (`work-requests-reopen.sh`) or a work-tab PATCH of `in_progress` from `resolved` when `can_execute_work` is true. Both increment `reopen_count`. An open acceptance blocks reopen (`WORK-ERR-010`).

Closed, cancelled, dropped, and failed requests are not updated (`VAL-ERR-400`). Resolved requests still accept work-field edits. Attachment edits stop at `resolved` as well as the four terminal statuses.

Read settings with `work-practices-settings-get.sh` before escalating or closing. `AdminApp.Practices` holds `escalation.practice_manager.policy`, `escalation.company_head.policy`, `priority.matrix`, and `time_tracking.require_actual_on_close` for any account with `settings:read:common`. `Work.Retention` and `Work.Fs.Quotas` are on the same response when the account has `work:settings:read:all` or `settings:read:common`. `Work.Visibility` is public and is not on this route.

Functional escalation assigns `data.escalation_targets.support_tier2.group_id` or `support_tier3.group_id` with `work-requests-assign.sh --group-id` when `allowed` is true. Hierarchical escalation adds every `practice_manager.users[].user_id` and `company_head.user_id` with `work-requests-watchers-add.sh` when `allowed` is true. `practice_manager.user_id` is only the first member. A caller with `work:requests:work:update:all` or `work:requests:escalate:all` is treated as `coordinator` by the hierarchical policy. `WORK-ERR-002` refuses a watcher the policy does not allow.

## Knowledge-base article and dictionary answers

`GET /api/work/requests` and `GET /api/work/requests/:id` include `kb_article_id`, `kb_article_short_id`, `kb_article_title`, and `kb_article_tree_id`. The work PATCH accepts only `kb_article_id` (UUID string, `null`, or `""`, all of which store null when empty).

`work-requests-update-work.sh` keeps the current `kb_article_id` unless the patch sets it or you pass `--kb-article <uuid>|none`. `none` and `""` send null. The other work scripts always copy `kb_article_id` from the GET row.

`data.answers` holds the stamped form. A custom field with `type: "reference"` is a dictionary answer: `bindingMode: "linked"` stores item UUID strings, and `bindingMode: "snapshot"` stores `id`, `code`, and `label`. Discover dictionaries with `role-basic` `scripts/reference-dictionaries-options.sh` and item UUIDs with `scripts/reference-dictionary-items.sh <dictionary_id>`.

On `GET /api/work/requests/:id`, `data.definition` may include `form.tabs` and `field.tabKey` (multi-tab layout on `service_request` forms) and `type: "section"` layout fields. Both are layout only. `data.answers` stays a flat `{fieldKey: value}` map. A section field stores no answer.

## Chat on a service request

Check `can_view_requester_chat` and `can_post_requester_chat` for the `requester` channel. Posting while the work window is open is true for support, the coordinator, the practice manager, and admin, and for a requester, beneficiary, or watcher who holds post own. The auditor role grants read. It does not grant post. Read-all alone does not grant posting.

Check `can_view_internal_chat` and `can_post_internal_chat` for the `internal` channel. Support, the coordinator, the practice manager, and admin can read and post. The auditor role grants read. The requester does not get this channel from own-scope. Internal posts stay allowed after the request is closed.

```text
role-basic/scripts/chat-channel-get.sh service_request <request_uuid> requester
role-basic/scripts/chat-channel-get.sh service_request <request_uuid> internal
role-basic/scripts/chat-message-post.sh service_request <request_uuid> requester <payload.json>
role-basic/scripts/chat-message-post.sh service_request <request_uuid> internal <payload.json>
role-basic/scripts/chat-conversation-read.sh <conversation_uuid> [<last_read_message_uuid>]
```

`conversation_id` is on the channel payload. Message files are a separate zone. Post with `hasAttachments: true`, keep `data.id`, then upload:

```text
role-basic/scripts/attachments-upload-flow.sh comm_message <message_uuid> <path>
role-basic/scripts/fs-files-list.sh comm_message <message_uuid>
role-basic/scripts/fs-file-get.sh <file_uuid>
```

## Two attachment zones

Zone 1 is `service_request` (requester attachments). List and download with `role-basic`. Add and remove with this skill so the work route records history and notifications.

```text
role-basic/scripts/fs-files-list.sh service_request <request_uuid>
role-basic/scripts/fs-file-get.sh <file_uuid>
role-basic/scripts/attachments-upload-flow.sh service_request <request_uuid> <path>
scripts/work-requests-requester-attachments-add.sh <request_uuid> <file_uuid> [<file_uuid>...]
scripts/work-requests-requester-attachments-remove.sh <request_uuid> <file_uuid> [<file_uuid>...]
```

The PATCH body is camelCase `{"attachmentFileIds":[...]}`. The remove script sends `[]` when the last file is dropped. If none of the named ids are active, it exits non-zero and does not PATCH. Do not `DELETE /api/fs/:id` for this zone: that skips Work history and notifications.

Zone 2 is `service_request_support` (support attachments). The requester can read this zone when `can_view_support_attachments` is true. Edit requires `can_edit_support_attachments`.

```text
role-basic/scripts/fs-files-list.sh service_request_support <request_uuid>
role-basic/scripts/fs-file-get.sh <file_uuid>
role-basic/scripts/attachments-upload-flow.sh service_request_support <request_uuid> <path>
scripts/work-requests-support-attachments-add.sh <request_uuid> <file_uuid> [<file_uuid>...]
scripts/work-requests-support-attachments-remove.sh <request_uuid> <file_uuid> [<file_uuid>...]
```

The support scripts copy the work baseline and send snake_case `support_attachment_file_ids`. The remove script allows `[]`. If none of the named ids are active, it exits non-zero and does not PATCH.

## History

Check `can_view_history` before the feed. The list is `role-basic`:

```text
role-basic/scripts/history-list.sh --entity-type service_request --entity-id <request_uuid> [--include-children] [--category lifecycle|assignment|decision|attributes|attachments|children|all] [--actor-id <uuid>] [--limit N] [--before-at ISO --before-id <uuid>]
```

The history gate sets `can_view_internal_notes` from `can_view_work_notes`. When that flag is false, `work_notes` is removed from changes and from create or delete snapshots. An update whose only change was `work_notes` is dropped. A missing or hidden request is `WORK-ERR-001`. A visible request with the capability false is `AZN-ERR-403`.

## Scope

| Script concern | Method and route |
| --- | --- |
| Module access probe | `GET /api/work/access` |
| List requests | `GET /api/work/requests` |
| Read one request | `GET /api/work/requests/:id` |
| Update work fields | `PATCH /api/work/requests/:id/work` |
| Requester attachments | `PATCH /api/work/requests/:id/requester-attachments` |
| Cancel | `POST /api/work/requests/:id/cancel` |
| Drop | `POST /api/work/requests/:id/drop` |
| Reopen | `POST /api/work/requests/:id/reopen` |
| Search services | `GET /api/work/services/search` |
| Practices and Work settings read | `GET /api/core/settings` |

Explicitly out of this skill: creating a request, manual tasks, approvals, acceptances, and settings writes. Bulk delete is `role-work-admin`.

## JWT contract

Protected requests send `Authorization: Bearer <JWT>`. The wrapper in `role-basic` caches the token, refreshes it, and retries once on `401`. Resolution order:

1. `REQUEST_SCRIPT`
2. `scripts/_lib/role-request.sh` (vendored when the skill pack is built)
3. `../../role-basic/scripts/role-request.sh` (this repository layout)

Every JSON body script sends `Content-Type: application/json`. Credentials are read from the environment or from the `role.env` file written by `role-setup.sh` (default directory `~/.agent-skills`, override with `AGENT_HOME`). Do not print `API_KEY` or the JWT.

## Script map

- `scripts/work-access-get.sh`
- `scripts/work-requests-list.sh [--scope mine|assigned|team|unassigned|all] [--search "<text>"] [--status <status>]... [--urgency low|medium|high|critical]... [--service-id <uuid>] [--assignee all|me|unassigned|user] [--assigned-user-id <uuid>] [--assigned-group-id <uuid>] [--requester all|me|user] [--requester-user-id <uuid>] [--language english|russian] [--page N] [--items-per-page N] [--sort-by <key>] [--sort-desc [true|false]]`
- `scripts/work-requests-get.sh <request_uuid> [--language english|russian]`
- `scripts/work-requests-update-work.sh <request_uuid> <patch.json> [--kb-article <uuid>|none]`
- `scripts/work-requests-assign.sh <request_uuid> [--group-id <uuid>|none] [--user-id <uuid>|none] [--unassign] [--claim] [--priority 1..5]`
- `scripts/work-requests-status.sh <request_uuid> <status> [--pause-reason <reason>] [--actual-effort-minutes <N>] [--work-notes "<text>"]`
- `scripts/work-requests-watchers-add.sh <request_uuid> <user_uuid> [<user_uuid>...]`
- `scripts/work-requests-cancel.sh <request_uuid>`
- `scripts/work-requests-drop.sh <request_uuid> --reason "<text>"`
- `scripts/work-requests-reopen.sh <request_uuid>`
- `scripts/work-requests-requester-attachments-add.sh <request_uuid> <file_uuid> [<file_uuid>...]`
- `scripts/work-requests-requester-attachments-remove.sh <request_uuid> <file_uuid> [<file_uuid>...]`
- `scripts/work-requests-support-attachments-add.sh <request_uuid> <file_uuid> [<file_uuid>...]`
- `scripts/work-requests-support-attachments-remove.sh <request_uuid> <file_uuid> [<file_uuid>...]`
- `scripts/work-services-search.sh <query> [--limit N] [--language english|russian]`
- `scripts/work-practices-settings-get.sh`

`--sort-by` keys: `created_at`, `request_number`, `status`, `urgency`, `title`, `service`, `requester`, `assignee`, `form`, `impact`, `priority`, `requested_for`, `group`, `quantity`, `pause_reason`, `updated_at`, `resolved_at`, `closed_at`, `estimated_effort_minutes`, `actual_effort_minutes`, `total_estimated_effort_minutes`, `total_actual_effort_minutes`, `activities_estimated_effort_minutes`, `activities_actual_effort_minutes`, `wbs_path`, `wbs_billing_code`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`, `actual_start_at`. `activities_estimated_effort_minutes` and `activities_actual_effort_minutes` are accepted by the script. The server sorts them as `created_at`. `total_estimated_effort_minutes` and `total_actual_effort_minutes` are the keys that include activity effort.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
