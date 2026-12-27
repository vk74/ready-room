---
name: role-work-approvals
description: >
  Lists, inspects, and decides Work approvals. Use when reading the parent
  service-request files and the service-order snapshot, reviewing a
  process-contract approval, recording approved or rejected, or reading and
  exporting approval history. role.work.admin (work:approvals:update:all) may
  decide any approval. A coordinator, practice manager, or auditor may decide
  one only when assigned to it.
last_release: "0.29.19"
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

# role-work-approvals

<!--
version: 0.29.19
Short description: Approval list, parent snapshot, process-contract approvals, admin decision override, and history.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- Document parent_kind process_contract: parent_number, parent_status, contract_summary, null service_order and process_token_id, review via role-basic, and PRC-ERR-* on PATCH complete.

Changes in v0.29.8:
- PATCH keys use wbsPath, the execution window, and actual start. There is no billing code and no effort field.
- List sort keys use the same snake_case names.

Changes in v0.28.18:
- Visibility and can_manage follow work:approvals:* . work:approvals:update:all sets can_manage.
- Document data.capabilities, parent service-request files, and history export.
- Point bulk delete at role-work-admin.

Changes in v0.28.13:
- Point auth at role-basic. Approvals still have no file entity type.

Changes in v0.28.3:
- Initial skill: list, get, and update for approvals, with the assignee-only decision gate.
-->

Work approvals (`approval`) for any bot that can see the row. Decide only when `can_manage` is true. `role.work.admin` gets that flag on every approval. Coordinator, practice manager, and auditor do not, unless they are the assigned user or a member of the assigned group. A completed approval is locked.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role composition

- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Approvals have no `/api/fs` entity type. Do not upload files for an approval. Read the parent service request's files with `role-basic`.
- History list and export are `role-basic`.
- A `process_contract` approval is reviewed with `role-basic/scripts/process-contracts-review-get.sh`. Clause approve, reject, and revoke scripts live in `role-basic`. This skill decides the Work row.
- The parent request's discussion and work tab are other skills. This skill does not call them.
- Bulk delete (`POST /api/work/activities/approvals/delete`) is `role-work-admin`.

## Permissions and roles

`0.28.18` uses `work:approvals:*`.

| Role | Approval grants that matter here |
| --- | --- |
| `role.work.admin` | Every `work:approvals:*` grant, including `update:all` |
| `role.work.serviceCoordinator` | `read:all`, `parent:read`, `related:read`, history read and export. No `update:all` and no `update:own` from this role |
| `role.work.servicePracticeManager` | The coordinator grants, plus `delete:all`. No decision override |
| `role.work.auditor` | `read:all`, `parent:read`, `related:read`, history read and export. No update grant |
| `role.users.registered` | `read:own`, `update:own`, `parent:read`, history read |

`work:requests:work:update:all` does not decide an approval. Company head is not a read or manage bypass.

## Visibility and the decision gate

`work:approvals:read:all` (admin, coordinator, practice manager, auditor) lists and reads every approval.

Without that grant, an approval is visible when the bot is the assignee, a member of the assigned group, or the owner of that group, or when the parent admits the bot. On a service request: parent assignee, fulfillment-group member, owner of that group, service owner, technical owner, dispatcher, or a member of a group linked to the service. On a service order: service owner, technical owner, dispatcher, or a member of a group linked to the service. The requester, the beneficiary, and a watcher are not readers.

A `parent_kind` of `process_contract` has no service-request parent admission. Without `work:approvals:read:all`, the row is visible only as assignee, assigned-group member, or assigned-group owner. `parent_id` is the process version UUID. `parent_number` is the process code, a space, `v`, and the version number. `parent_status` is the version status. `process_token_id` is null.

`can_manage` is true when the bot holds `work:approvals:update:all`, or holds `work:approvals:update:own` and is `assigned_user_id` or a member of `assigned_group_id`.

`role.work.admin` holds `work:approvals:update:all`, so `can_manage` is true on every approval. That is the administrative decision override: an admin may approve or reject a row assigned to someone else.

`role.work.serviceCoordinator`, `role.work.servicePracticeManager`, and `role.work.auditor` do not hold `work:approvals:update:all`. Their `can_manage` stays false unless the bot is also the assigned user or a member of the assigned group (`update:own` comes from `role.users.registered`). A PATCH in that read-only case returns `WORK_AP-ERR-002`.

`scope=team` means the approval's assigned group is one of the bot's groups.

## data.capabilities

`GET /api/work/activities/approvals/:id` returns `data.capabilities` and mirrors `can_manage` onto `data.can_manage`. List rows carry `can_manage` only. The five flags:

| Flag | When it is true |
| --- | --- |
| `can_manage` | `work:approvals:update:all`, or `update:own` and the bot is the assignee or an assigned-group member |
| `can_view_parent` | `work:approvals:parent:read`, or service support with `work:module:access` |
| `can_view_related` | `work:approvals:related:read`, or service support with `work:module:access` |
| `can_view_history` | History read, history export, or service support with `work:module:access` |
| `can_export_history` | `work:approvals:history:export`, or the bot is the service owner, technical owner, or dispatcher and holds `work:module:access` |

`can_view_parent` false sets `service_order` to null. `can_view_related` false clears `related_items` to `[]` and `related_items_total` to `0`. When related items are returned, rows the bot cannot read are dropped before the 30-item window.

## What the detail contains

When `can_view_parent` is true and the parent is a service order or a service request, `service_order` is the stamp the bot is approving: number, title, description, service, form and form version, urgency, impact, quantity, watch list, requester, beneficiary, `answers`, `definition`, and `created_at`. Read it before deciding. It is not writable from this skill.

When `parent_kind` is `process_contract`, `service_order` is null. Detail includes `data.contract_summary`: `process_id`, `process_code`, `process_name`, `version_id`, `version_number`, `version_status`, `contract_status`. That summary is loaded even when `can_view_parent` is false. Before deciding, read the full review with `role-basic/scripts/process-contracts-review-get.sh <version_id>` using `data.contract_summary.version_id`.

## Parent service-request files

An approval has no files of its own. The assignee, or a member of the assigned group, of an approval whose parent is a service request can read that request's requester files. `role.users.registered` holds `work:requests:attachments_requester:read`, which is the grant that read uses.

`role-basic/scripts/fs-files-list.sh service_request <parent_request_id>`

Download one file with `role-basic/scripts/fs-file-get.sh <file_uuid>`. This skill does not upload or reconcile those files.

## Status

Request JSON is camelCase (`approvalNotes`, `rejectionNotes`, `pauseReason`). Response JSON is snake_case (`approval_notes`, `rejection_notes`, `pause_reason`).

| status | Required companion |
| --- | --- |
| `new`, `in_progress` | none |
| `paused` | `pauseReason`: `more_info_required`, `awaiting_additional_approver`, `awaiting_cab`, `deferred` |
| `complete` | `outcome`: `approved` or `rejected` |

`rejected` requires `rejectionNotes` of at least 10 characters. Completing as `approved` clears `rejection_notes`. Completing as `rejected` clears `approval_notes`.

Schedule keys: `description`, `wbsPath`, `phase`, `workStream`, `executionCalendarWindowStartAt`, `executionCalendarWindowEndAt`, `actualStartAt`, `predecessorIds`.

## History

Read history only when `can_view_history` is true. Export only when `can_export_history` is true.

- `role-basic/scripts/history-list.sh --entity-type approval --entity-id <approval_uuid>`
- `role-basic/scripts/history-export.sh --entity-type approval --entity-id <approval_uuid> --output <file>`

A hidden approval returns `WORK_AP-ERR-001`. A visible approval with the flag false returns `AZN-ERR-403`.

## Completion lock

`status: "complete"` locks the row. A later PATCH returns `WORK_AP-ERR-003` (409). Completion publishes `work.approval.completed`. When `process_token_id` is set, that event resumes the waiting process token.

Completing a `process_contract` approval with `PATCH /api/work/activities/approvals/:id` runs the contract decision hook in the same database transaction. Approved maps to clause approve. Rejected maps to clause reject and uses `rejectionNotes`. The hook does not send `override: true`. A hook failure rolls the PATCH back and can return `PRC-ERR-002`, `PRC-ERR-003`, `PRC-ERR-004`, `PRC-ERR-005`, `PRC-ERR-006`, or another `PRC-ERR-*` from the clause decision. `process_token_id` stays null, so this completion does not resume a process token.

## Scope

| Script concern | Method and route |
| --- | --- |
| List approvals | `GET /api/work/activities/approvals` |
| Read one approval | `GET /api/work/activities/approvals/:id` |
| Decide or update | `PATCH /api/work/activities/approvals/:id` |

## JWT contract

Protected requests send `Authorization: Bearer <JWT>`. The wrapper in `role-basic` caches the token, refreshes it, and retries once on `401`. Resolution order:

1. `REQUEST_SCRIPT`
2. `scripts/_lib/role-request.sh` (vendored when the skill pack is built)
3. `../../role-basic/scripts/role-request.sh` (this repository layout)

Every JSON body script sends `Content-Type: application/json`. Credentials are read from the environment or from the `role.env` file written by `role-setup.sh` (default directory `~/.agent-skills`, override with `AGENT_HOME`). Do not print `API_KEY` or the JWT.

## Script map

- `scripts/work-approvals-list.sh [--scope assigned|team|unassigned|all] [--search "<text>"] [--status <status>]... [--assignee all|me|unassigned|user] [--assigned-user-id <uuid>] [--assigned-group-id <uuid>] [--language english|russian] [--page N] [--items-per-page N] [--sort-by <key>] [--sort-desc [true|false]]`
- `scripts/work-approvals-get.sh <approval_uuid> [--language english|russian]`
- `scripts/work-approvals-update.sh <approval_uuid> <payload.json>`

`--sort-by` keys the server orders by: `created_at`, `approval_number`, `title`, `status`, `assignee`, `group`, `completed_at`, `parent`, `wbs_path`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`, `actual_start_at`. An unknown key sorts by `created_at`.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-work-admin](../role-work-admin/SKILL.md) for bulk delete
