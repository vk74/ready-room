---
name: role-admin-app-processes-admin
description: >
  Global Admin Processes administration for role.adminApp.processesAdmin:
  create a process and delete selected or all instances. Use with the
  auditor, designer, operator, and owner process skills to run the full
  process lifecycle.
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

# role-admin-app-processes-admin

<!--
version: 0.29.19
Short description: Global create and instance deletion for role.adminApp.processesAdmin.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial skill. Create, selected instance delete, and delete-all.
- processesAdmin composes auditor, designer, operator, owner, and this skill.
-->

Global admin skill for `role.adminApp.processesAdmin`. Create a process, delete selected instances, and delete every instance of a process.

Run the scripts in `scripts/`. Do not retype them.

## Role mapping

This skill is the agent counterpart of system group `role.adminApp.processesAdmin`.

Permissions held by that group:

- `adminApp:module:access`
- `adminApp:processes:read:all`
- `adminApp:processes:create:all`
- `adminApp:processes:update:all`
- `adminApp:processes:delete:all`
- `adminApp:processes:change_owner:all`

Create uses route gate `adminApp:processes:create`, which matches `create:all`. Instance deletion uses route gate `adminApp:processes:delete`, which matches `delete:all`. `can_delete_instances` is true only for `delete:all`. An owner cannot delete instances.

Check `role-basic/scripts/admin-app-access-get.sh`. Open Admin Processes when `data.processes.canViewSection` is true.

## Role composition

`processesAdmin` combines all five process skills plus events and basic:

| Skill | Use |
|---|---|
| `role-admin-app-processes-auditor` | list, get, roles get, contract, forms, procedures, services search, instances list/get |
| `role-admin-app-processes-designer` | draft ensure, save, discard, `references/bpmn-schema.md` |
| `role-admin-app-processes-operator` | start, cancel, retry |
| `role-admin-app-processes-owner` | rename, publish, pause, resume, withdraw, bulk-status, roles update/modify, assign-owner, delete process |
| `role-admin-app-processes-admin` | create, delete selected instances, delete all instances |
| `role-reference-events` | `reference-events-list.sh`, `reference-event-get.sh` |
| `role-basic` | JWT, access probe, user/group search, owners list/transfer, process-contract scripts |
| `role-work-approvals` | decide Work rows with `parent_kind` `process_contract` |

## Scope

Included methods:

- `adminApp.processes.create` -> `POST /api/admin/app/processes/create`
- `adminApp.processes.instances.delete` -> `POST /api/admin/app/processes/:id/instances/delete`
- `adminApp.processes.instances.deleteAll` -> `DELETE /api/admin/app/processes/:id/instances`

Explicitly excluded: every read, draft, lifecycle, role, owner, start, cancel, and retry route. Those live in the sibling process skills.

## Scripts

- `scripts/admin-processes-create.sh --name "<text>"`
- `scripts/admin-processes-instances-delete.sh <process_uuid> (--id <instance_uuid> [--id <instance_uuid>...] | --ids-file <path>) --confirm`
- `scripts/admin-processes-instances-delete-all.sh <process_uuid> --confirm-delete-all`

`--help` / `-h` prints usage and exits 0.

## Create

Body is `{"name":"<text>"}` only. Name must be non-blank after trim and at most 250 runes. Success: `ADM_PRS-SUC-015`. `data` is the process detail with the first draft seeded from the engine skeleton. The actor becomes the owner and must pass create-time owner validation (`OWN-ERR-400-*`). A `process_id` collision after retries is `409 ADM_PRS-ERR-009`.

## Instance deletion

Selected delete body is `{"instanceIds":["..."]}` with 1..100 UUIDs. Success: `ADM_PRS-SUC-034`, `data.deleted_count`. Delete-all takes no body. Success: `ADM_PRS-SUC-035`. Zero instances is a successful delete of nothing.

Both paths lock the rows, cancel running instances, then delete. Delete-all also locks the process row first so a concurrent start cannot insert after the instance set is locked. Running, completed, and cancelled instances are all deleted.

`--confirm` is required for selected delete. `--confirm-delete-all` is required for delete-all.

A process cannot be deleted while any instance remains (`409 ADM_PRS-ERR-010`). Delete instances first, then `admin-processes-delete.sh`.

## Playbook: create a process from scratch and publish it

1. `role-basic/scripts/admin-app-access-get.sh` — confirm `data.processes.canViewSection`.
2. `role-admin-app-processes-admin/scripts/admin-processes-create.sh --name "Invoice intake"` — keep `data.id` and `data.draft_version_id`.
3. `role-admin-app-processes-auditor/scripts/admin-processes-get.sh <process_uuid>` — read versions and capabilities.
4. If the diagram needs an event start, `role-reference-events/scripts/reference-events-list.sh` and `reference-event-get.sh <event_type>`.
5. `role-admin-app-processes-designer/scripts/admin-processes-draft-ensure.sh <process_uuid>` then `admin-processes-draft-save.sh` with a definition that passes publish validation. Read `role-admin-app-processes-designer/references/bpmn-schema.md`.
6. Optional lookups from the auditor skill: forms, procedures, services search, version contract preview.
7. `role-admin-app-processes-owner/scripts/admin-processes-version-publish.sh <draft_version_uuid> [--change-note "..."]`.
8. If the code is `ADM_PRS-SUC-038`, wait for clause decisions: `role-basic/scripts/process-contracts-review-get.sh <version_uuid>` and the clause approve/reject scripts, or `role-work-approvals` on the `process_contract` Work row.
9. After the version is `active`, `role-admin-app-processes-operator/scripts/admin-processes-instance-start.sh <process_uuid>`.
10. Inspect with auditor `admin-processes-instances-list.sh` and `admin-processes-instance-get.sh`. Retry or cancel with the operator skill.
11. Optional: owner `admin-processes-roles-modify.sh` to add a staff operator. Owner `admin-processes-assign-owner.sh` or `role-basic/scripts/owners-transfer.sh` to change owner.

## Field names

Create request: camelCase `name`. Delete-selected request: camelCase `instanceIds`. Responses: snake_case `deleted_count` and process detail fields.

## References

- [references/api-contract.md](references/api-contract.md)
