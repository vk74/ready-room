---
name: role-admin-app-processes-owner
description: >
  Owner and update:all operations for Admin Processes: rename, publish,
  pause, resume, withdraw, bulk status, role assignment, assign-owner, and
  delete. Use when the caller owns the process or holds the matching
  adminApp:processes update, change_owner, or delete grant.
last_release: "0.29.19"
compatibility: Requires curl, jq, and network access to the instance. Auth helper resolution is REQUEST_SCRIPT, then scripts/_lib/role-request.sh, then ../../role-basic/scripts/role-request.sh (set REQUEST_SCRIPT to override).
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
    prompt: Path to a PEM CA certificate for the instance endpoint
    help: Optional. Preferred over TLS_INSECURE for trusted self-hosted certs.
    required_for: custom/private CA deployments
  - name: AGENT_HOME
    prompt: Base directory for local agent cache and state
    help: Optional. Defaults to ~/.agent-skills; used by role-basic cache files.
    required_for: custom local runtime layout
---

# role-admin-app-processes-owner

<!--
version: 0.29.19
Short description: Owner lifecycle, roles, assign-owner, and delete for Admin Processes.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial skill. Ten owner routes. Publish can return ADM_PRS-SUC-020 or
  ADM_PRS-SUC-038. Withdraw retires a pending_approval version.
-->

Owner skill for Admin Processes. Rename, publish, pause, resume, withdraw, bulk status, manage local roles, assign an owner, and delete a process that has zero instances.

Run the scripts in `scripts/`. Do not retype them.

## Role mapping

Local owner, plus global grants:

| Capability | Who |
|---|---|
| `can_rename`, `can_manage_lifecycle`, `can_manage_roles` | owner or `adminApp:processes:update:all` |
| `can_change_owner` | owner or `adminApp:processes:change_owner:all` |
| `can_delete` | `adminApp:processes:delete:all`, or owner of a never-published process |

Never-published means `current_version_id` is null, every version is still `draft`, and the process has zero instances. `delete:all` can delete any process that has zero instances, including a previously published one.

Bulk-status without `update:all` requires the caller to own every matched process. Assign-owner without `change_owner:all` requires the caller to own every matched process. Otherwise `403 AZN-ERR-403`.

Check `role-basic/scripts/admin-app-access-get.sh`. Read `capabilities` on the process row before writing.

## Role composition

- `role-basic`: JWT, `admin-app-access-get.sh`, `core-search-users.sh` (`--only-bots` when picking a bot owner or staff bot role), `core-search-groups.sh`, `owners-my-list.sh`, `owners-transfer.sh`, and the process-contract scripts (`process-contracts-ownership-list.sh`, `process-contracts-review-get.sh`, `process-contracts-clause-approve.sh`, `process-contracts-clause-reject.sh`, `process-contracts-clause-revoke.sh`).
- `role-reference-events`: `reference-events-list.sh`, `reference-event-get.sh` when a draft uses an event start.
- `role-admin-app-processes-auditor`: list, get, roles get, version contract, forms, procedures, services search, instances list and get.
- `role-admin-app-processes-designer`: `admin-processes-draft-ensure.sh`, `admin-processes-draft-save.sh`, `admin-processes-draft-discard.sh`, and `references/bpmn-schema.md`.
- `role-admin-app-processes-operator`: start, cancel, retry.
- `role-work-approvals`: Work approvals whose `parent_kind` is `process_contract`. Completing that PATCH decides the clause.

When publish returns `ADM_PRS-SUC-038`, the version is `pending_approval`. Resource owners decide clauses with `role-basic` contract scripts, or with `role-work-approvals` on the matching Work row. After every clause is approved, the version becomes `active`. A reject retires the pending version. A revoke of an approved clause marks the contract `revoked` and pauses an active version.

## Scope

- `PUT /api/admin/app/processes/:id` rename
- `POST /api/admin/app/processes/versions/:versionId/publish`
- `POST /api/admin/app/processes/versions/:versionId/pause`
- `POST /api/admin/app/processes/versions/:versionId/resume`
- `POST /api/admin/app/processes/versions/:versionId/withdraw`
- `POST /api/admin/app/processes/bulk-status`
- `PUT /api/admin/app/processes/:id/roles`
- `POST /api/admin/app/processes/assign-owner`
- `DELETE /api/admin/app/processes/:id`

`GET /:id/roles` is wrapped by the auditor skill. This skill's modify helper calls that GET, then PUT.

Create and instance deletion belong to `role-admin-app-processes-admin`.

## Scripts

- `scripts/admin-processes-rename.sh <process_uuid> --name "<text>"`
- `scripts/admin-processes-version-publish.sh <version_uuid> [--change-note "<text>"]`
- `scripts/admin-processes-version-pause.sh <version_uuid> --confirm`
- `scripts/admin-processes-version-resume.sh <version_uuid>`
- `scripts/admin-processes-version-withdraw.sh <version_uuid> --confirm`
- `scripts/admin-processes-bulk-status.sh --status active|paused (--id <uuid> [--id <uuid>...] | --ids-file <path>) --confirm`
- `scripts/admin-processes-roles-update.sh <process_uuid> <payload.json> --replace-all`
- `scripts/admin-processes-roles-modify.sh <process_uuid> --role designer|operator|viewer [--add-user <uuid>]... [--remove-user <uuid>]... [--add-group <uuid>]... [--remove-group <uuid>]...`
- `scripts/admin-processes-assign-owner.sh --new-owner-username "<username>" (--id <uuid> [--id <uuid>...] | --ids-file <path>)`
- `scripts/admin-processes-delete.sh <process_uuid> --confirm`

`--help` / `-h` prints usage and exits 0. Assign-owner has no `--confirm`, matching `admin-forms-assign-owner.sh`.

## Lifecycle

Version status: `draft` -> publish -> `active` or `pending_approval`. `pending_approval` becomes `active` when every clause is approved. Withdraw or reject sets that pending version to `retired`. `active` <-> `paused`. Publishing a new version retires the previous `active` or `paused` version.

Process list `status` is `draft` when there is no current version, otherwise the current version status (`active` or `paused`).

Publish optional body is `{"changeNote":"..."}`. Empty body is allowed. `changeNote` max 500 runes. Immediate publish is `ADM_PRS-SUC-020`. External approvals park the version and return `ADM_PRS-SUC-038`.

Resume success is `ADM_PRS-SUC-020`. Resume requires the paused current version and an active approved contract. A revoked or otherwise inactive contract is `409 ADM_PRS-ERR-026`.

Withdraw requires `pending_approval` (`409 ADM_PRS-ERR-027`). Success is `ADM_PRS-SUC-040`. The version is retired, not returned to draft. Ensure a new draft before submitting again.

## Roles

PUT is an authoritative full-set replace. `admin-processes-roles-update.sh` refuses to run without `--replace-all`. Prefer `admin-processes-roles-modify.sh` for add/remove.

GET response buckets use snake_case `user_id` and `group_id`. PUT uses camelCase `userIds` and `groupIds`. Users must be active staff `standard` or `bot` accounts (`400 ADM_PRS-ERR-029`). Groups must be active non-system groups (`400 ADM_PRS-ERR-030`).

## Bulk status and assign-owner

Bulk-status body: `processIds` (1..100) and `status` `active` or `paused`. HTTP stays 200. Read `data.errors`. Already-paused pause and already-active activate succeed. Draft-only activate submits the contract; external approvals report `ADM_PRS-ERR-026` for that item. A draft named `new process` (any case) reports `VAL-ERR-001`.

Assign-owner body: `processIds` and `newOwnerUsername`. Full success `ADM_PRS-SUC-036`. Partial `ADM_PRS-SUC-037`. None updated `ADM_PRS-ERR-024`. Candidate failures: `OWN-ERR-400-NOT-FOUND`, `OWN-ERR-400-NOT-STAFF`, `OWN-ERR-400-NOT-ACTIVE`, `OWN-ERR-400-SYSTEM-DISALLOWED`. Bots are allowed. Self-service transfer of one owned process is `role-basic` `owners-transfer.sh --entity-type process --entity-id <uuid> --new-owner-id <uuid> --confirm`.

## Field names

Requests are camelCase (`name`, `changeNote`, `processIds`, `status`, `userIds`, `groupIds`, `newOwnerUsername`). Responses are snake_case, except assign-owner and bulk-status totals (`totalRequested`, `totalUpdated`, `totalFailed` / `totalErrors`) and bulk `updatedProcesses`.

## References

- [references/api-contract.md](references/api-contract.md)
