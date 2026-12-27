# API contract — role-admin-app-processes-designer

<!--
version: 0.29.19
Short description: Draft write contract for role-admin-app-processes-designer.
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial contract. Ensure draft, save draft, discard draft, validation problem codes, and ADM_PRS codes.
-->

Reference for `role-admin-app-processes-designer`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

JSON bodies send `Content-Type: application/json`. Scripts pass the body with `--data-stdin`.

## Response envelope

Success:

```json
{
  "success": true,
  "code": "ADM_PRS-SUC-018",
  "data": {}
}
```

Failure with validation problems:

```json
{
  "success": false,
  "code": "ADM_PRS-ERR-008",
  "meta": {
    "problems": [
      { "code": "invalid_id", "element_id": "Start" }
    ]
  }
}
```

## Field naming

- Request keys are camelCase: `definition`, `diagram`, `changeNote`, `contractBounds`.
- Response entities are snake_case: `draft_version_id`, `contract_bounds`, `change_note`.
- Do not send response snake_case keys in a save body.

## Access

`can_edit_draft` is true when the caller has `adminApp:processes:update:all`, is the process owner, or is staff with a local `designer` assignment. A denial is `403 AZN-ERR-403`.

## Endpoints

### `POST /api/admin/app/processes/:id/draft`

- Script: `admin-processes-draft-ensure.sh <process_uuid>`
- Success: `ADM_PRS-SUC-018`
- Invalid or missing UUID: `404 ADM_PRS-ERR-006`
- `data`: `draft_version_id`, `versions[]` newest first
- If a draft already exists, the server returns it unchanged.
- If no draft exists, the server inserts version `max(version_number)+1`:
  - when `current_version_id` is set, the new draft clones that version's `definition`, `diagram`, and `contract_bounds`
  - when `current_version_id` is null, the new draft is `SkeletonDefinition()` (start connected to end) with diagram `{}` and bounds `{}`
- The clone source is `current_version_id`, not the newest version by number.

### `PUT /api/admin/app/processes/versions/:versionId`

- Script: `admin-processes-draft-save.sh`
- Success: `ADM_PRS-SUC-019`
- `data`: `versions[]`
- Invalid UUID: `404 ADM_PRS-ERR-006`. Missing version after the lock: `404 ADM_PRS-ERR-006`. Non-draft: `409 ADM_PRS-ERR-007`.
- Body:

```json
{
  "definition": { "schemaVersion": 1, "elements": [], "flows": [] },
  "diagram": {},
  "changeNote": "optional",
  "contractBounds": {}
}
```

- `definition` is required. A missing or null `diagram` is stored as `{}`. A missing or null `contractBounds` is stored as `{}`. An omitted `changeNote` is stored as SQL NULL.
- `changeNote` longer than 500 runes after trim is `400 VAL-ERR-001` with `meta.field = changeNote`.
- Save runs `ValidateDraft` (Level A + Level B) and `ValidateContractBounds`. Failures are `400 ADM_PRS-ERR-008` with `meta.problems`. There is no 422.
- Level C and `element_type_changed` run on publish, not on save.
- The save script warns when `diagram` or `contractBounds` is omitted, and `--preserve-from-process` copies the current draft values.

### `DELETE /api/admin/app/processes/versions/:versionId`

- Script: `admin-processes-draft-discard.sh <version_uuid> --confirm`
- Success: `ADM_PRS-SUC-021`
- `data`: `process_id`, `versions[]`
- Invalid UUID: `404 ADM_PRS-ERR-006`
- Missing version, or a version that is not draft: `409 ADM_PRS-ERR-007`
- Any draft may be discarded, including the only version.

## `meta.problems`

Each problem is `{ "code", "element_id?", "flow_id?", "field?" }`.

### Level A — document (save and publish)

| Code | When |
| --- | --- |
| `definition_invalid_json` | Definition is not valid JSON |
| `definition_not_object` | Definition is not a JSON object |
| `definition_too_large` | Definition exceeds 1 MB |
| `unknown_key` | Unknown key on definition, element, flow, or a bound object |
| `schema_version_unsupported` | Missing or not `schemaVersion: 1` |
| `invalid_shape` | `elements`/`flows` not arrays, bad element/flow/name/props/condition shape, or a bound field of the wrong type |
| `diagram_not_object` | Diagram is not a JSON object |
| `diagram_too_large` | Diagram exceeds 512 KB |

### Level B — ids, types, names, flow endpoints (save and publish)

| Code | When |
| --- | --- |
| `too_many_elements` | More than 5000 elements |
| `too_many_flows` | More than 10000 flows |
| `invalid_id` | Empty id, or id fails `^[A-Za-z][A-Za-z0-9_-]{0,63}$`. Also used when a `contract_bounds` key is not an element id. |
| `duplicate_id` | Same id used twice across elements and flows |
| `invalid_type` | Empty type or type longer than 64 |
| `name_too_long` | A locale value exceeds 250 runes; `field` is `name.<locale>` |
| `flow_unknown_source` | `source` is not an element id |
| `flow_unknown_target` | `target` is not an element id |
| `flow_self_loop` | `source` equals `target` |
| `flow_duplicate` | Two flows share the same source and target |

### Level C — publish graph (publish, resume, bulk activate)

| Code | When |
| --- | --- |
| `start_event_count` | Zero start events |
| `end_event_count` | Zero end events |
| `incoming_count` | Incoming degree is wrong for the type |
| `outgoing_count` | Outgoing degree is wrong for the type |
| `element_unreachable` | Element is not reachable from any start |
| `end_unreachable` | Element cannot reach any end |
| `gateway_type_mismatch` | Join paired with a different gateway type, or a parallel/inclusive join has a back edge |
| `element_type_not_executable` | Type is not one of the nine executable types |
| `props_not_allowed` | Props fail the type validator, or a condition sits on a non-split element |

### Level C identity — publish only

| Code | When |
| --- | --- |
| `element_type_changed` | An element id existed on a non-draft version with a different type. The first type seen in version order wins. Re-adding a removed id with the same type is allowed. |

### Contract bounds

Bounds reuse `invalid_shape`, `definition_not_object`, `definition_invalid_json`, `invalid_id`, and `unknown_key`. `field` is `contract_bounds` or the unknown bound key. UUID lists must be arrays of 36-character UUIDs. `allowAnyBot` and `allowAnyFileSource` must be booleans.

## Message codes

| Code | HTTP | Meaning |
| --- | --- | --- |
| `ADM_PRS-SUC-018` | 200 | Draft ready |
| `ADM_PRS-SUC-019` | 200 | Draft saved |
| `ADM_PRS-SUC-021` | 200 | Draft discarded |
| `ADM_PRS-ERR-006` | 404 | Process or version not found |
| `ADM_PRS-ERR-007` | 409 | Version is not a draft |
| `ADM_PRS-ERR-008` | 400 | Definition or bounds rejected |
| `VAL-ERR-001` | 400 | `changeNote` too long |
| `REQ-ERR-001` | 400 | Body is not JSON |
| `AZN-ERR-403` | 403 | Caller cannot edit the draft |
| `AUT-ERR-401` | 401 | Missing or invalid JWT |
| `SYS-ERR-500` | 500 | Server error |

Other live `ADM_PRS-*` codes belong to sibling process skills. See `role-admin-app-processes-auditor/references/api-contract.md` for the full table.

## Non-goals

This skill does not publish, pause, resume, withdraw, rename, create a process, or decide contract clauses. Publish belongs to `role-admin-app-processes-owner`. Create belongs to `role-admin-app-processes-admin`.
