---
name: role-work-acceptances
description: >
  Lists, inspects, and decides Work acceptances. Use when recording accepted
  or rejected, adding or removing acceptance files, reading the parent
  service-request files, or exporting acceptance history. role.work.admin
  (work:acceptances:update:all) may decide any acceptance. A coordinator,
  practice manager, or auditor may decide one only when assigned to it.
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

# role-work-acceptances

<!--
version: 0.29.8
Short description: Acceptance list, admin decision override, attachments, and history.
File: SKILL.md
Last release: 0.29.8

Changes in v0.29.8:
- PATCH keys use wbsPath, the execution window, and actual start. There is no billing code and no effort field.
- List sort keys use the same snake_case names.

Changes in v0.28.18:
- Visibility and can_manage follow work:acceptances:* . work:acceptances:update:all sets can_manage.
- Document data.capabilities, attachment add/remove, parent files, and history export.
- Point bulk delete at role-work-admin.

Changes in v0.28.13:
- Point auth and files at role-basic.

Changes in v0.28.3:
- Initial skill: list, get, update, and attachment preserve-and-add for acceptances.
-->

Work acceptances (`acceptance`) for any bot that can see the row. Decide only when `can_manage` is true. `role.work.admin` gets that flag on every acceptance. Coordinator, practice manager, and auditor do not, unless they are the assigned user or a member of the assigned group. A completed acceptance is locked. `paused` is not a status.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role composition

- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Upload, list, and download acceptance files with `role-basic`, then change the set with this skill. Do not send `attachmentFileIds` on `work-acceptances-update.sh` unless the intent is to replace the set.
- Read the parent service request's files with `role-basic`. History list and export are `role-basic`.
- The parent request's discussion and work tab are other skills. This skill does not call them.
- Bulk delete (`POST /api/work/activities/acceptances/delete`) is `role-work-admin`.

## Permissions and roles

`0.28.18` uses `work:acceptances:*`.

| Role | Acceptance grants that matter here |
| --- | --- |
| `role.work.admin` | Every `work:acceptances:*` grant, including `update:all` and attachment `update:all` |
| `role.work.serviceCoordinator` | `read:all`, attachment read, related read, history read and export. No `update:all` |
| `role.work.servicePracticeManager` | The coordinator grants, plus `delete:all`. No decision override |
| `role.work.auditor` | `read:all`, attachment read, related read, history read and export. No update grant |
| `role.users.registered` | `read:own`, `update:own`, attachment read and `attachments:update:own`, history read |

`work:requests:work:update:all` does not decide an acceptance. Company head is not a read or manage bypass.

## Visibility and the decision gate

`work:acceptances:read:all` (admin, coordinator, practice manager, auditor) lists and reads every acceptance.

Without that grant, an acceptance is visible when the bot is the assignee, a member of the assigned group, or the owner of that group, or when the parent admits the bot. On a service request: parent assignee, fulfillment-group member, owner of that group, service owner, technical owner, dispatcher, or a member of a group linked to the service. On a service order: service owner, technical owner, dispatcher, or a member of a group linked to the service. The requester, the beneficiary, and a watcher are not readers.

`can_manage` is true when the bot holds `work:acceptances:update:all`, or holds `work:acceptances:update:own` and is `assigned_user_id` or a member of `assigned_group_id`.

`role.work.admin` holds `work:acceptances:update:all`, so `can_manage` is true on every acceptance. That is the administrative decision override.

`role.work.serviceCoordinator`, `role.work.servicePracticeManager`, and `role.work.auditor` do not hold `work:acceptances:update:all`. Their `can_manage` stays false unless the bot is also the assigned user or a member of the assigned group (`update:own` comes from `role.users.registered`). A PATCH in that read-only case returns `WORK_AC-ERR-002`.

`scope=team` means the acceptance's assigned group is one of the bot's groups.

## data.capabilities

`GET /api/work/activities/acceptances/:id` returns `data.capabilities` and mirrors `can_manage` onto `data.can_manage`. List rows carry `can_manage` only. The six flags:

| Flag | When it is true |
| --- | --- |
| `can_manage` | `work:acceptances:update:all`, or `update:own` and the bot is the assignee or an assigned-group member |
| `can_view_attachments` | Attachment read, attachment `update:all`, or service support with `work:module:access` |
| `can_edit_attachments` | Status is not `complete`, and attachment `update:all`, or attachment `update:own` and the bot is the assignee or an assigned-group member |
| `can_view_related` | `work:acceptances:related:read`, or service support with `work:module:access` |
| `can_view_history` | History read, history export, or service support with `work:module:access` |
| `can_export_history` | `work:acceptances:history:export`, or the bot is the service owner, technical owner, or dispatcher and holds `work:module:access` |

`role.work.admin` therefore has `can_manage` and, while the acceptance is open, `can_edit_attachments`, even when someone else is assigned. Coordinator, practice manager, and auditor can edit files only when they are assigned and the acceptance is open. A PATCH with `can_manage` false, or with `attachmentFileIds` while `can_edit_attachments` is false, returns `WORK_AC-ERR-002`.

`can_view_related` false clears `related_items` to `[]` and `related_items_total` to `0`. When the flag is true, related rows the bot cannot read are dropped before the 30-item window.

## Status

Request JSON is camelCase (`acceptanceNotes`, `rejectionNotes`). Response JSON is snake_case (`acceptance_notes`, `rejection_notes`). The attachment key is camelCase `attachmentFileIds`.

| status | Required companion |
| --- | --- |
| `new`, `in_progress` | none |
| `complete` | `outcome`: `accepted` or `rejected` |

There is no `paused` status and no `pauseReason`.

`rejected` requires `rejectionNotes` of at least 10 characters. Completing as `accepted` clears `rejection_notes`. Completing as `rejected` clears `acceptance_notes`.

Schedule keys: `description`, `wbsPath`, `phase`, `workStream`, `executionCalendarWindowStartAt`, `executionCalendarWindowEndAt`, `actualStartAt`, `predecessorIds`.

Omitted keys stay unchanged. `attachmentFileIds` is the exception: omitted keeps current files, and a present array, including `[]`, replaces them. `work-acceptances-update.sh` warns on stderr when that key is present.

## Attachments

`role-basic` owns bytes. `entity_type` is `acceptance` and `entity_id` is the acceptance uuid.

1. Upload: `role-basic/scripts/attachments-upload-flow.sh acceptance <acceptance_uuid> <file>`
2. List active files: `role-basic/scripts/fs-files-list.sh acceptance <acceptance_uuid>`
3. Download one file: `role-basic/scripts/fs-file-get.sh <file_uuid> [--output <file>]`
4. Add without dropping the set: `work-acceptances-attachments-add.sh <acceptance_uuid> <file_uuid> [...]`
5. Remove, including the last file: `work-acceptances-attachments-remove.sh <acceptance_uuid> <file_uuid> [...]`

The add and remove scripts `GET /api/fs` and then `PATCH` `{"attachmentFileIds":[...]}`. Removal must go through that PATCH. `DELETE /api/fs/:id` does not record the attachment change in Work history. The remove script refuses to PATCH when none of the named ids are active.

The assignee, or a member of the assigned group, of an acceptance whose parent is a service request can read that request's requester files. `role.users.registered` holds `work:requests:attachments_requester:read`.

`role-basic/scripts/fs-files-list.sh service_request <parent_request_id>`

## History

Read history only when `can_view_history` is true. Export only when `can_export_history` is true.

- `role-basic/scripts/history-list.sh --entity-type acceptance --entity-id <acceptance_uuid>`
- `role-basic/scripts/history-export.sh --entity-type acceptance --entity-id <acceptance_uuid> --output <file>`

A hidden acceptance returns `WORK_AC-ERR-001`. A visible acceptance with the flag false returns `AZN-ERR-403`.

## Completion lock

`status: "complete"` locks the row. A later PATCH returns `WORK_AC-ERR-003` (409) before the capability check. Reload and stop. `can_edit_attachments` is false on a completed acceptance. Completion publishes `work.acceptance.completed`. When `process_token_id` is set, that event resumes the waiting process token.

## Scope

| Script concern | Method and route |
| --- | --- |
| List acceptances | `GET /api/work/activities/acceptances` |
| Read one acceptance | `GET /api/work/activities/acceptances/:id` |
| Decide or update | `PATCH /api/work/activities/acceptances/:id` |
| Add or remove attachments | `GET /api/fs` then the same PATCH |

## JWT contract

Protected requests send `Authorization: Bearer <JWT>`. The wrapper in `role-basic` caches the token, refreshes it, and retries once on `401`. Resolution order:

1. `REQUEST_SCRIPT`
2. `scripts/_lib/role-request.sh` (vendored when the skill pack is built)
3. `../../role-basic/scripts/role-request.sh` (this repository layout)

Every JSON body script sends `Content-Type: application/json`. Credentials are read from the environment or from the `role.env` file written by `role-setup.sh` (default directory `~/.agent-skills`, override with `AGENT_HOME`). Do not print `API_KEY` or the JWT.

## Script map

- `scripts/work-acceptances-list.sh [--scope assigned|team|unassigned|all] [--search "<text>"] [--status <status>]... [--assignee all|me|unassigned|user] [--assigned-user-id <uuid>] [--assigned-group-id <uuid>] [--page N] [--items-per-page N] [--sort-by <key>] [--sort-desc [true|false]]`
- `scripts/work-acceptances-get.sh <acceptance_uuid>`
- `scripts/work-acceptances-update.sh <acceptance_uuid> <payload.json>`
- `scripts/work-acceptances-attachments-add.sh <acceptance_uuid> <file_uuid> [<file_uuid>...]`
- `scripts/work-acceptances-attachments-remove.sh <acceptance_uuid> <file_uuid> [<file_uuid>...]`

`--sort-by` keys the server orders by: `created_at`, `acceptance_number`, `title`, `status`, `assignee`, `group`, `completed_at`, `parent`, `wbs_path`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`, `actual_start_at`. An unknown key sorts by `created_at`. Status values are `new`, `in_progress`, and `complete`.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-work-admin](../role-work-admin/SKILL.md) for bulk delete
