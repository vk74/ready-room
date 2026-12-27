---
name: role-admin-app-processes-operator
description: >
  Runtime instance control for Admin Processes: start a manual instance,
  cancel a running instance, and retry an incident token. Use when the
  caller holds adminApp:processes:update:all, owns the process, or is a
  staff local operator on that process.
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

# role-admin-app-processes-operator

<!--
version: 0.29.19
Short description: Runtime start, cancel, and incident-token retry for Admin Processes.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial skill. Start, cancel, and retry scripts. Instance reads stay in
  role-admin-app-processes-auditor. Instance deletion stays in
  role-admin-app-processes-admin.
-->

Runtime operator skill for Admin Processes. Start a manual instance, cancel a running instance, and retry an incident token.

Run the scripts in `scripts/`. Do not retype them.

## Role mapping

`can_operate_instances` is true when the caller holds `adminApp:processes:update:all`, is the process owner, or is a staff local `operator` on that process. A local designer or viewer cannot operate instances. A non-staff operator assignment is not effective.

`role.adminApp.processesAdmin` holds `update:all` and can operate every process. A local owner or staff operator uses this skill on the processes they can operate.

Check section visibility with `role-basic/scripts/admin-app-access-get.sh` (`GET /api/admin/app/access`, `ADM_APP-SUC-001`). Open Admin Processes when `data.processes.canViewSection` is true. Read `capabilities.can_operate_instances` on the process row before writing. A local denial is `403 AZN-ERR-403` without `meta.required`.

## Role composition

- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Instance list and get live in `role-admin-app-processes-auditor`: `admin-processes-instances-list.sh`, `admin-processes-instance-get.sh`. Use those to find `instance_id` and incident `token_id` values.
- Process list and get also live in the auditor skill: `admin-processes-list.sh`, `admin-processes-get.sh`.
- Draft editing is `role-admin-app-processes-designer`. Lifecycle, roles, rename, and owner assign are `role-admin-app-processes-owner`.
- Deleting instances belongs to `role-admin-app-processes-admin` (`admin-processes-instances-delete.sh`, `admin-processes-instances-delete-all.sh`). This skill does not delete rows.

## Scope

Included methods:

- `adminApp.processes.instance.start` -> `POST /api/admin/app/processes/:id/instances`
- `adminApp.processes.instance.cancel` -> `POST /api/admin/app/processes/instances/:instanceId/cancel`
- `adminApp.processes.token.retry` -> `POST /api/admin/app/processes/tokens/:tokenId/retry`

Explicitly excluded:

- Instance list and get (`role-admin-app-processes-auditor`)
- Instance deletion (`role-admin-app-processes-admin`)
- Publish, pause, resume, withdraw, bulk-status (`role-admin-app-processes-owner`)
- Draft save and discard (`role-admin-app-processes-designer`)

## Scripts

- `scripts/admin-processes-instance-start.sh <process_uuid>`
- `scripts/admin-processes-instance-cancel.sh <instance_uuid> --confirm`
- `scripts/admin-processes-token-retry.sh <token_uuid>`

`--help` / `-h` prints usage and exits 0.

## Runtime states

Instance status is `running`, `completed`, or `cancelled`. There is no instance status named `incident`. An incident is a token state. The instance stays `running` while a token is `incident`.

Token state is `ready`, `waiting`, `incident`, `completed`, or `cancelled`. Active tokens are `ready`, `waiting`, and `incident`. Retry is allowed only when the token is `incident` and the instance is `running`.

## Start

`POST /api/admin/app/processes/:id/instances` binds no JSON body. The frontend posts with no body. Do not send `{}`, `context`, or `initialContext`. Success is `ADM_PRS-SUC-022` with `data.instance_id`.

Start requires the current version status to be `active`. A draft, paused, pending, or missing current version is `409 ADM_PRS-ERR-011`. The engine needs at least one `startEvent`. When several starts exist, it prefers a start whose `triggerType` is `manual` or empty, otherwise it uses the first start in document order. A published definition must contain at least one start and one end. Manual start is the operator path; event and schedule starts are engine-driven.

## Retry versus cancel

1. List instances with the auditor skill. Open the instance and read `tokens[]`.
2. If a token is `incident` and `incident_code` is not `step_budget_exceeded`, retry that token.
3. If `incident_code` is `step_budget_exceeded`, cancel the instance. Retry hits the same step budget again.
4. Cancel only a `running` instance. A completed or cancelled instance is `409 ADM_PRS-ERR-013`.
5. Cancel requires `--confirm`. The handler accepts no reason body.

## Field names

Requests have no JSON body on these three routes. Responses are snake_case (`instance_id`, `token_id`).

## References

- [references/api-contract.md](references/api-contract.md)
