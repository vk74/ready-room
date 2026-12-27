---
name: role-admin-app-processes-designer
description: >
  Author process drafts: ensure a draft, save definition, diagram, and
  contractBounds, and discard a draft. Use when can_edit_draft is true
  through adminApp:processes:update:all, process ownership, or a staff
  local designer assignment.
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

# role-admin-app-processes-designer

<!--
version: 0.29.19
Short description: Draft authoring for Admin Processes when can_edit_draft is true.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial skill. Ensure, save, and discard draft scripts. Save preserves omitted diagram and contractBounds when --preserve-from-process is set.
-->

Draft authoring for a caller whose process `capabilities.can_edit_draft` is true.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role mapping

`can_edit_draft` is true when the caller has `adminApp:processes:update:all`, is the process owner, or is staff with a local `designer` assignment.

A global processes auditor cannot edit drafts. Publishing, pause, resume, and withdraw require `can_manage_lifecycle` and belong to `role-admin-app-processes-owner`. Creating a new process requires `can_create` (`adminApp:processes:create:all`) and belongs to `role-admin-app-processes-admin`. The create route middleware currently checks `adminApp:processes:create`.

## Role composition

This skill requires:

- `role-basic` for JWT, directory search, and contract review (`admin-app-access-get.sh`, `core-search-users.sh --only-bots`, `core-search-groups.sh`, `core-search-organizations.sh`, `core-search-participants.sh`, `process-contracts-review-get.sh`)
- `role-reference-events` for event types and schemas (`reference-events-list.sh`, `reference-event-get.sh`)
- `role-admin-app-processes-auditor` for process reads, catalogs, forms, services, and the draft contract preview

Publishing belongs to `role-admin-app-processes-owner` (`admin-processes-version-publish.sh`). Creating a new process belongs to `role-admin-app-processes-admin` (`admin-processes-create.sh`).

## Authoring workflow

1. Read the process with `role-admin-app-processes-auditor/scripts/admin-processes-get.sh <process_uuid>`. Continue only when `data.capabilities.can_edit_draft` is true.
2. Inspect building blocks before writing BPMN:
   - System / manual / external catalogs: `admin-processes-procedures-list.sh`, `admin-processes-manual-procedures-list.sh`, `admin-processes-external-procedures-list.sh`
   - Event types and schemas: `role-reference-events/scripts/reference-events-list.sh` and `reference-event-get.sh`
   - Active global forms: `admin-processes-forms-active-list.sh` and `admin-processes-form-definition-get.sh`
   - Services: `admin-processes-services-search.sh` (always `writable=false`)
   - Users: `role-basic/scripts/core-search-users.sh`. Bots: the same script with `--only-bots`.
   - Groups and organizations: `role-basic/scripts/core-search-groups.sh`, `core-search-organizations.sh`
3. Ensure a draft: `scripts/admin-processes-draft-ensure.sh <process_uuid>`. The response is `ADM_PRS-SUC-018` with `draft_version_id`. An existing draft is returned unchanged. A new draft clones `current_version_id` (definition, diagram, contract_bounds). When `current_version_id` is null, the draft is the start-to-end skeleton with `{}` diagram and bounds.
4. Author `definition`, optional `diagram`, and `contractBounds` per [BPMN 2.0 Schema Reference](references/bpmn-schema.md).
5. Save: `scripts/admin-processes-draft-save.sh`. Prefer `--preserve-from-process <process_uuid>` so an omitted `diagram` or `contractBounds` is copied from the current draft. The server stores a missing or null `diagram` or `contractBounds` as `{}`, and an omitted `changeNote` as SQL NULL. On `400 ADM_PRS-ERR-008`, inspect `meta.problems`.
6. Preview the execution contract: `role-admin-app-processes-auditor/scripts/admin-processes-version-contract-get.sh <version_uuid>`. For a draft, `contract.status` is `"draft"`. Check every extracted clause (`required_approval` is not a field; look at `status` `pending` versus `approved` with `approval_mode` `self`, `scope_kind` `all` versus `entity`). Narrow `contractBounds` as tightly as possible, re-save, re-check.
7. Hand off to owner or admin for `admin-processes-version-publish.sh`. Publish runs Level C and identity (`element_type_changed`). All-self-approved drafts become `active` (`ADM_PRS-SUC-020`). Pending clauses park the version as `pending_approval` (`ADM_PRS-SUC-038`).

## BPMN summary

Nine executable types: `startEvent`, `endEvent`, `intermediateCatchEvent`, `systemActivity`, `manualActivity`, `externalActivity`, `exclusiveGateway`, `parallelGateway`, `inclusiveGateway`.

Validation:

- Level A (document) and Level B (ids, types, names, flow endpoints) run on draft save (`ValidateDraft`).
- Level C (start/end counts, degrees, reachability, gateway pairing, executable props) runs on publish (`ValidateForPublish`).
- Level C identity (`element_type_changed`) runs on publish against every non-draft version.

Protective limits: definition 1 MB, diagram 512 KB, 5000 elements, 10000 flows, id length 64, name 250 runes per locale, change note 500 runes. Full spec: [references/bpmn-schema.md](references/bpmn-schema.md).

## Scope

| Script | Method and route |
| --- | --- |
| `admin-processes-draft-ensure.sh` | `POST /api/admin/app/processes/:id/draft` |
| `admin-processes-draft-save.sh` | `PUT /api/admin/app/processes/versions/:versionId` |
| `admin-processes-draft-discard.sh` | `DELETE /api/admin/app/processes/versions/:versionId` |

Explicitly excluded:

- Process reads, catalogs, forms, services, instances, contract preview (`role-admin-app-processes-auditor`)
- Publish, pause, resume, withdraw, rename, roles, assign-owner, delete (`role-admin-app-processes-owner`)
- Create and instance deletion (`role-admin-app-processes-admin`)
- Instance start, cancel, retry (`role-admin-app-processes-operator`)
- Events library (`role-reference-events`)
- Clause decisions (`role-basic`, `role-work-approvals`)

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/` when the skill is packed; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

JSON bodies send `Content-Type: application/json` and `--data-stdin`.

`BASE_URL` and `API_KEY` do not have to be exported in the calling shell. `role-request.sh` loads `${AGENT_HOME:-$HOME/.agent-skills}/role.env` when they are unset. Real environment variables win over that file. Never print `API_KEY` or a JWT.

## Script map

- `scripts/admin-processes-draft-ensure.sh <process_uuid>`
- `scripts/admin-processes-draft-save.sh <version_uuid> <payload.json> [--preserve-from-process <process_uuid>]`
- `scripts/admin-processes-draft-save.sh <version_uuid> --definition-file <path> [--diagram-file <path>] [--contract-bounds-file <path>] [--change-note "<text>"] [--preserve-from-process <process_uuid>]`
- `scripts/admin-processes-draft-discard.sh <version_uuid> --confirm`

## References

- [API contract](references/api-contract.md)
- [BPMN schema](references/bpmn-schema.md)
- [role-admin-app-processes-auditor](../role-admin-app-processes-auditor/SKILL.md)
- [role-basic](../role-basic/SKILL.md)
- [role-reference-events](../role-reference-events/SKILL.md)
