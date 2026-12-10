---
name: role-work-manual-activities
description: >
  Lists, inspects, and executes Work manual tasks for any bot that can see
  them. Use when updating status, outcome, time, WBS or schedule fields, a
  knowledge-base article link, or attachments on a manual_task, including
  adding or removing files and completion that resumes a waiting process token.
last_release: "0.29.8"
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

# role-work-manual-activities

<!--
version: 0.29.8
Short description: Manual-task list, read, update, attachments, capabilities, and history.
File: SKILL.md
Last release: 0.29.8

Changes in v0.29.8:
- PATCH keys use effort minutes, WBS path, WBS billing code, the execution window, and actual start.
- List sort keys use the same snake_case names.

Changes in v0.28.18:
- Visibility and can_manage follow work:manual_tasks:* . Company head is not a bypass.
- Document data.capabilities, attachment add/remove through role-basic, and history export.
- Point bulk delete at role-work-admin.

Changes in v0.28.13:
- Document kb_article fields and work-manual-tasks-update.sh --kb-article.
- Point auth, discussion, and files at role-basic.

Changes in v0.28.3:
- Initial skill: list, get, update, and attachment preserve-and-add for manual tasks.
-->

Work manual tasks (`manual_task`) for any bot that can see the row. Read `data.capabilities` on the detail before a PATCH. A completed task is locked.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role composition

- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Upload, list, and download files with `role-basic`, then change the set with this skill. Do not send `attachmentFileIds` on `work-manual-tasks-update.sh` unless the intent is to replace the set.
- Service-request discussion and the request work tab are `role-work-service-requests` and `role-basic`. This skill does not call them.
- Bulk delete (`POST /api/work/activities/manual-tasks/delete`) is `role-work-admin`.

## Permissions and roles

`0.28.18` uses `work:manual_tasks:*`. The groups that carry them:

| Role | Manual-task grants that matter here |
| --- | --- |
| `role.work.admin` | Every `work:manual_tasks:*` grant, including `update:all` |
| `role.work.serviceCoordinator` | `read:all`, `update:all`, attachment read and `attachments:update:all`, related read, history read and export |
| `role.work.servicePracticeManager` | The coordinator grants on this practice, plus `delete:all` |
| `role.work.auditor` | `read:all`, attachment read, related read, history read and export. No update grant |
| `role.users.registered` | `read:own`, `update:own`, attachment read and `attachments:update:own`, history read |

Service roles are relationships on the parent service, not a permission group: service owner, technical owner, dispatcher, support tier 1, 2, or 3, and (on a service request) the parent assignee, the fulfillment group, and that group's owner. Company head is not a read or manage bypass. The requester, the beneficiary, and a request watcher are not readers of the task.

## Visibility

`work:manual_tasks:read:all` (`role.work.admin`, coordinator, practice manager, auditor) lists and reads every manual task.

Without that grant, a task is visible when the bot is the assignee, a member of the assigned group, or the owner of that group, or when the parent admits the bot. On a service request that is the parent assignee, a member of the fulfillment group, the owner of that group, the service owner, the technical owner, the dispatcher, or a member of a group linked to the service. On a service order that is the service owner, the technical owner, the dispatcher, or a member of a group linked to the service.

`scope=team` means the task's assigned group is one of the bot's groups. It does not mean every task on services the bot supports. Use `scope=all` for that wider set, still limited by the predicate above.

## data.capabilities

`GET /api/work/activities/manual-tasks/:id` returns `data.capabilities` and mirrors `can_manage` onto `data.can_manage`. List rows carry `can_manage` only. The six flags:

| Flag | When it is true |
| --- | --- |
| `can_manage` | `work:manual_tasks:update:all`, or `update:own` and the row fact below |
| `can_view_attachments` | Attachment read, attachment `update:all`, or service support with `work:module:access` |
| `can_edit_attachments` | The task is not `complete`, and the bot holds attachment `update:all`, or attachment `update:own` and the row fact |
| `can_view_related` | `work:manual_tasks:related:read`, or service support with `work:module:access` |
| `can_view_history` | History read, history export, or service support with `work:module:access` |
| `can_export_history` | `work:manual_tasks:history:export`, or the bot is the service owner, technical owner, or dispatcher and holds `work:module:access` |

The row fact is: assignee, member of the assigned group, owner of that group, or a service-support relationship on the parent (parent assignee, fulfillment group or its owner, service owner, technical owner, dispatcher, support tier). Coordinator and practice manager hold `update:all`, so `can_manage` is true on every task. An auditor does not. `can_manage` stays false unless `update:own` (from `role.users.registered`) and the row fact are both true. A false `can_manage` PATCH returns `WORK_MT-ERR-002`. A PATCH that sends `attachmentFileIds` while `can_edit_attachments` is false returns the same code.

`can_view_related` false clears `related_items` to `[]` and `related_items_total` to `0`. When the flag is true, the server still drops related rows the bot cannot read before the 30-item window.

## Status, time, and schedule

Request JSON is camelCase. Response JSON is snake_case. Do not copy response keys into the PATCH. The attachment key is camelCase `attachmentFileIds`.

| status | Required companion |
| --- | --- |
| `new`, `in_progress` | none |
| `paused` | `pauseReason`: `awaiting_requester`, `awaiting_third_party`, `awaiting_parts`, `scheduled` |
| `complete` | `outcome`: `succeeded`, `cancelled`, `failed`, `skipped` |

When `time_tracking.require_actual_on_close` is true, `complete` with `outcome` `succeeded` requires `actualEffortMinutes`. Read that flag from `GET /api/core/settings` (`AdminApp.Practices`). This skill does not wrap that settings call; `role-work-service-requests` script `work-practices-settings-get.sh` does.

Optional fields: `description`, `kbArticleId`, `estimatedEffortMinutes`, `actualEffortMinutes`, `wbsPath`, `wbsBillingCode`, `phase`, `workStream`, `executionCalendarWindowStartAt`, `executionCalendarWindowEndAt`, `actualStartAt`, `predecessorIds`.

List and detail rows return `kb_article_id`, `kb_article_short_id`, `kb_article_title`, and `kb_article_tree_id`. The PATCH key is camelCase `kbArticleId`. Omit it to leave the article unchanged. A UUID sets it. `""` stores null. JSON `null` is omitted and does not clear the link.

`work-manual-tasks-update.sh <task_uuid> [<payload.json>] --kb-article <uuid>|none` sends `kbArticleId`. `none` and `""` send `""` so the server clears the article.

Omitted keys stay unchanged. `attachmentFileIds` is the exception: omitted keeps current files, and a present array, including `[]`, replaces them. `work-manual-tasks-update.sh` warns on stderr when that key is present.

## Attachments

`role-basic` owns bytes. `entity_type` is `manual_task` and `entity_id` is the task uuid.

1. Upload: `role-basic/scripts/attachments-upload-flow.sh manual_task <task_uuid> <file>`
2. List active files: `role-basic/scripts/fs-files-list.sh manual_task <task_uuid>`
3. Download one file: `role-basic/scripts/fs-file-get.sh <file_uuid> [--output <file>]`
4. Add without dropping the set: `work-manual-tasks-attachments-add.sh <task_uuid> <file_uuid> [...]`
5. Remove, including the last file: `work-manual-tasks-attachments-remove.sh <task_uuid> <file_uuid> [...]`

The add and remove scripts `GET /api/fs` and then `PATCH` `{"attachmentFileIds":[...]}`. Removal must go through that PATCH. `DELETE /api/fs/:id` does not record the attachment change in Work history. The remove script refuses to PATCH when none of the named ids are active.

## History

Read history only when `can_view_history` is true. Export only when `can_export_history` is true. Both scripts are `role-basic`:

- `role-basic/scripts/history-list.sh --entity-type manual_task --entity-id <task_uuid>`
- `role-basic/scripts/history-export.sh --entity-type manual_task --entity-id <task_uuid> --output <file>`

A hidden task returns `WORK_MT-ERR-001`. A visible task with the flag false returns `AZN-ERR-403`.

## Completion lock

`status: "complete"` locks the row. A later PATCH returns `WORK_MT-ERR-003` (409) before the capability check. Reload and stop. `can_edit_attachments` is false on a completed task. Completion publishes `work.manual_task.completed`. When `process_token_id` is set, that event resumes the waiting process token.

## Scope

| Script concern | Method and route |
| --- | --- |
| List tasks | `GET /api/work/activities/manual-tasks` |
| Read one task | `GET /api/work/activities/manual-tasks/:id` |
| Update a task | `PATCH /api/work/activities/manual-tasks/:id` |
| Add or remove attachments | `GET /api/fs` then the same PATCH |

## JWT contract

Protected requests send `Authorization: Bearer <JWT>`. The wrapper in `role-basic` caches the token, refreshes it, and retries once on `401`. Resolution order:

1. `REQUEST_SCRIPT`
2. `scripts/_lib/role-request.sh` (vendored when the skill pack is built)
3. `../../role-basic/scripts/role-request.sh` (this repository layout)

Every JSON body script sends `Content-Type: application/json`. Credentials are read from the environment or from the `role.env` file written by `role-setup.sh` (default directory `~/.agent-skills`, override with `AGENT_HOME`). Do not print `API_KEY` or the JWT.

## Script map

- `scripts/work-manual-tasks-list.sh [--scope assigned|team|unassigned|all] [--search "<text>"] [--status <status>]... [--assignee all|me|unassigned|user] [--assigned-user-id <uuid>] [--assigned-group-id <uuid>] [--page N] [--items-per-page N] [--sort-by <key>] [--sort-desc [true|false]]`
- `scripts/work-manual-tasks-get.sh <task_uuid>`
- `scripts/work-manual-tasks-update.sh <task_uuid> [<payload.json>] [--kb-article <uuid>|none]`
- `scripts/work-manual-tasks-attachments-add.sh <task_uuid> <file_uuid> [<file_uuid>...]`
- `scripts/work-manual-tasks-attachments-remove.sh <task_uuid> <file_uuid> [<file_uuid>...]`

`--sort-by` keys the server orders by: `created_at`, `task_number`, `title`, `status`, `assignee`, `group`, `completed_at`, `parent`, `estimated_effort_minutes`, `actual_effort_minutes`, `wbs_path`, `wbs_billing_code`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`, `actual_start_at`. An unknown key sorts by `created_at`.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-work-admin](../role-work-admin/SKILL.md) for bulk delete
