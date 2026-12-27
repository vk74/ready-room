---
name: role-admin-app-processes-auditor
description: >
  Read-only design-time and runtime oversight of Admin Processes for bots
  mapped to role.adminApp.processesAuditor, and for a process owner or a
  staff local designer, operator, or viewer. Lists processes, versions,
  roles, contracts, procedure catalogs, active forms, catalog services,
  and instances.
last_release: "0.29.19"
compatibility: Requires curl, jq, and network access to the instance. Self-contained — auth helper scripts are vendored in scripts/_lib (set REQUEST_SCRIPT to override).
required_environment_variables:
  - name: BASE_URL
    prompt: Instance base URL (for example https://example.com or http://localhost:7070)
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

# role-admin-app-processes-auditor

<!--
version: 0.29.19
Short description: Read-only Admin Processes oversight for role.adminApp.processesAuditor and local process roles.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial skill. Twelve read scripts for process list/get, roles, contract, forms, procedure catalogs, service search, and instances.
-->

Read-only oversight for bots assigned to `role.adminApp.processesAuditor`, and for an owner or a staff local `designer`, `operator`, or `viewer`.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role mapping

This skill is the agent counterpart of system group `role.adminApp.processesAuditor`.

Permissions the group holds:

- `adminApp:module:access`
- `adminApp:processes:read:all`

`adminApp:processes:read:all` grants `CanReadProcess` and `CanReadInstances` on every process. The group has no `adminApp:processes:create:all`, `update:all`, `delete:all`, or `change_owner:all`.

There is no `AdminApp.Processes` settings section and no processes module-enabled toggle. `ADM_PRS-ERR-403-MODULE-DISABLED` is retired.

Local roles on one process:

- `owner` (`app.processes.owner_user_id`) — staff is not required
- staff `designer`, `operator`, `viewer` — effective only when the caller is staff (`isEffectiveLocalRole`)

A local `viewer` can read the process, versions, roles, and contract. `CanReadInstances` is false for a viewer, so instance list and get return `403 AZN-ERR-403`.

## Access probe

Call `role-basic/scripts/admin-app-access-get.sh` (`GET /api/admin/app/access`, `ADM_APP-SUC-001`). Open Admin Processes when `data.processes.canViewSection` is true.

`CanViewProcessesSection` is true when the caller has `adminApp:module:access` plus `adminApp:processes:read:all`, or holds local process access (owns a process, or, when staff, holds designer/operator/viewer).

`GET /fetch-all` and the two form lookups also run `RequireProcessesSectionAccess`. Procedure catalogs require only an active user. Service search requires the services module.

## Capabilities

Every list row and process detail includes `capabilities` with these ten flags (`ResolveProcessCapabilities`):

| Flag | Who gets true |
| --- | --- |
| `can_create` | `adminApp:processes:create:all` |
| `can_rename` | `update:all` or owner |
| `can_edit_draft` | `update:all`, owner, or staff designer |
| `can_manage_lifecycle` | `update:all` or owner |
| `can_read_instances` | `read:all`, owner, staff designer, or staff operator. **Local viewer is false.** |
| `can_operate_instances` | `update:all`, owner, or staff operator |
| `can_delete_instances` | `adminApp:processes:delete:all` |
| `can_delete` | `delete:all`, or owner of a never-published process |
| `can_change_owner` | `change_owner:all` or owner |
| `can_manage_roles` | `update:all` or owner |

A global auditor has `can_read_instances: true` and every write flag false.

## Role composition

- `role-basic` obtains and refreshes the JWT. This skill calls `/api/*` only through `role-request.sh`. Directory search: `core-search-users.sh` (`--only-bots`), `core-search-groups.sh`, `core-search-organizations.sh`, `core-search-participants.sh`. Access probe: `admin-app-access-get.sh`. Stored contract review on `/api/core/process-contracts`: `process-contracts-review-get.sh`. Ownership: `owners-my-list.sh`, `owners-transfer.sh`.
- `role-reference-events` lists event types and schemas (`reference-events-list.sh`, `reference-event-get.sh`).
- This skill owns the twelve process reads below.
- Draft writes belong to `role-admin-app-processes-designer`.
- Instance start, cancel, and token retry belong to `role-admin-app-processes-operator`.
- Rename, publish, pause, resume, withdraw, bulk status, role updates, assign-owner, and delete belong to `role-admin-app-processes-owner`.
- Process create and instance deletion belong to `role-admin-app-processes-admin`.
- Clause approve/reject/revoke belong to `role-basic` (`process-contracts-clause-approve.sh`, `process-contracts-clause-reject.sh`, `process-contracts-clause-revoke.sh`) and `role-work-approvals`.

## Scope

| Script | Method and route |
| --- | --- |
| `admin-processes-list.sh` | `GET /api/admin/app/processes/fetch-all` |
| `admin-processes-get.sh` | `GET /api/admin/app/processes/:id` |
| `admin-processes-roles-get.sh` | `GET /api/admin/app/processes/:id/roles` |
| `admin-processes-version-contract-get.sh` | `GET /api/admin/app/processes/versions/:versionId/contract` |
| `admin-processes-forms-active-list.sh` | `GET /api/admin/app/processes/forms/active` |
| `admin-processes-form-definition-get.sh` | `GET /api/admin/app/processes/forms/:id/active-definition` |
| `admin-processes-procedures-list.sh` | `GET /api/admin/app/processes/procedures/fetch-all` |
| `admin-processes-manual-procedures-list.sh` | `GET /api/admin/app/processes/manual-procedures/fetch-all` |
| `admin-processes-external-procedures-list.sh` | `GET /api/admin/app/processes/external-procedures/fetch-all` |
| `admin-processes-services-search.sh` | `GET /api/admin/app/services/services/search` (`writable=false`) |
| `admin-processes-instances-list.sh` | `GET /api/admin/app/processes/:id/instances` |
| `admin-processes-instance-get.sh` | `GET /api/admin/app/processes/instances/:instanceId` |

Explicitly excluded:

- Every write: draft ensure/save/discard (`role-admin-app-processes-designer`); instance start/cancel/retry (`role-admin-app-processes-operator`); rename, publish, pause, resume, withdraw, bulk status, roles update, assign-owner, delete (`role-admin-app-processes-owner`); create and instance deletion (`role-admin-app-processes-admin`)
- Events library (`role-reference-events`)
- Contract clause decisions (`role-basic` and `role-work-approvals`)
- Writable service search (`writable=true`)

## Reads

`GET /fetch-all` query: `page` (default 1), `itemsPerPage` (default 25, max 100), `search` (name or `process_id`), `sortBy` (`name` \| `process_id` \| `updated_at` \| `created_at`, default `name`), `sortDesc=true`. There is no `status` or `language` query. The list is filtered to processes the caller may read.

`GET /:id` returns the process plus `versions` newest first. An invalid UUID is `404 ADM_PRS-ERR-006`.

`GET /versions/:versionId/contract` returns `ContractReviewView`. A draft has no stored contract row: the server extracts a live preview and sets `contract.status` to `"draft"`. There is no `mode` field. Other statuses (`pending_approval`, `active`, `paused`, `retired`) load the stored contract and clause review state. A missing stored contract, or a missing version, is `404 ADM_PRS-ERR-025`.

`GET /forms/active` query: `kind` (repeatable or comma-separated), `limit` (default 100, clamped 1..100), `language` (default `english`).

Service search query: `q`, `limit` (default 20, max 100), `language` (default `english`). This skill always sends `writable=false`. The handler has no `excludeIds`. Processes `read:all` or local process access can search the catalog when `writable` is false. The services module must be enabled.

`GET /:id/instances` query: `page`, `itemsPerPage`, `status` (`running` \| `completed` \| `cancelled`). A local viewer gets `403 AZN-ERR-403`.

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/` when the skill is packed; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

`BASE_URL` and `API_KEY` do not have to be exported in the calling shell. `role-request.sh` loads `${AGENT_HOME:-$HOME/.agent-skills}/role.env` when they are unset. Real environment variables win over that file. Never print `API_KEY` or a JWT.

## Script map

- `scripts/admin-processes-list.sh [--page N] [--items-per-page N] [--search "<text>"] [--sort-by name|process_id|updated_at|created_at] [--sort-desc]`
- `scripts/admin-processes-get.sh <process_uuid>`
- `scripts/admin-processes-roles-get.sh <process_uuid>`
- `scripts/admin-processes-version-contract-get.sh <version_uuid>`
- `scripts/admin-processes-forms-active-list.sh [--kind KIND] [--limit N] [--language LANG]`
- `scripts/admin-processes-form-definition-get.sh <form_uuid>`
- `scripts/admin-processes-procedures-list.sh`
- `scripts/admin-processes-manual-procedures-list.sh`
- `scripts/admin-processes-external-procedures-list.sh`
- `scripts/admin-processes-services-search.sh [<query>] [--limit N] [--language english|russian]`
- `scripts/admin-processes-instances-list.sh <process_uuid> [--page N] [--items-per-page N] [--status running|completed|cancelled]`
- `scripts/admin-processes-instance-get.sh <instance_uuid>`

`--kind` on the forms list may be repeated.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-reference-events](../role-reference-events/SKILL.md)
- [role-admin-app-processes-designer](../role-admin-app-processes-designer/SKILL.md)
