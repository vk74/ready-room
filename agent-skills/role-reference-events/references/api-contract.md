# API contract — role-reference-events

<!--
version: 0.29.19
Short description: Read contract for the reference Events Library.
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial contract for GET /api/reference/events/fetch-all and GET /api/reference/events/:eventType.
- Documents ADM_PRS-SUC-027, ADM_PRS-SUC-028, ADM_PRS-ERR-016, and VAL-ERR-001 from events_library.
- List example uses the current work.manual_task.completed seed row and schema attribute names.
-->

Reference for `role-reference-events`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

JWT is acquired via `POST /api/auth/bot/token` (see `role-basic`). The parent `/api/reference` group applies the standard rate limit. These routes do not use a catalog-bundle module flag.

## Access

Both routes register `securityHard`, JWT auth, and `RequireActiveUser`. There is no RBAC permission check.

| Caller | Result |
| --- | --- |
| Active standard account or bot | Allowed |
| Missing, invalid, or expired JWT | 401 `AUT-ERR-401` |
| Unknown user id | 404 `USR-ERR-404` |
| Disabled account | 403 `AZN-ERR-403` |

## Response envelope

Success:

```json
{
  "success": true,
  "code": "ADM_PRS-SUC-027",
  "data": {}
}
```

Failure:

```json
{
  "success": false,
  "code": "ADM_PRS-ERR-016"
}
```

Validation failure includes `meta`:

```json
{
  "success": false,
  "code": "VAL-ERR-001",
  "meta": { "field": "eventType" }
}
```

## Field names

These routes take no query parameters and no JSON body. Response entities are snake_case. Localized columns (`name`, `summary`, `description`, `change_note`) are JSON objects passed through from jsonb, typically `{"english": "...", "russian": "..."}`.

## GET /api/reference/events/fetch-all

- Script: `scripts/reference-events-list.sh`
- Success: 200 `ADM_PRS-SUC-027`
- Query: none
- `data`: `{ "domains": [EventDomainSummary], "objects": [EventObjectSummary], "event_types": [EventTypeSummary] }`
- Empty tables yield empty arrays, not null.
- Order: domains by `domain`, objects by `object_key`, event types by `event_type`.
- A database read failure is 500 `SYS-ERR-500`.

### EventDomainSummary

| Field | Type | Source |
| --- | --- | --- |
| `domain` | string | `app.event_domains.domain` |
| `module` | string | `app.event_domains.module` |
| `name` | localized object | `app.event_domains.name` |

### EventObjectSummary

| Field | Type | Notes |
| --- | --- | --- |
| `object_key` | string | `domain.object_name` |
| `domain` | string | owner domain |
| `object_name` | string | object segment |
| `has_custom` | bool | true when events of this object carry `payload.custom` |
| `name` | localized object | |
| `current_schema_version` | int | `MAX(schema_version)`, or 0 when the object has no schema row |

### EventTypeSummary

| Field | Type | Notes |
| --- | --- | --- |
| `event_type` | string | `object_key.action` |
| `object_key` | string | |
| `domain` | string | from the joined object |
| `action` | string | action segment |
| `status` | string | `active`, `deprecated`, or `retired` |
| `has_changes` | bool | published payload includes `changes` |
| `is_deletion` | bool | deletion fact; `has_changes` is then false |
| `name` | localized object | |
| `summary` | localized object | one line for lists and selectors |
| `introduced_in` | string | `major.minor.patch` |
| `schema_version` | int | current object schema, or 0 |
| `attribute_names` | string[] | sorted keys of current `core_schema.properties`; `[]` when absent |

The list omits `description`. Every status is returned.

Example `data` fragment:

```json
{
  "domains": [
    { "domain": "work", "module": "work", "name": { "english": "Work", "russian": "Работа" } }
  ],
  "objects": [
    {
      "object_key": "work.manual_task",
      "domain": "work",
      "object_name": "manual_task",
      "has_custom": false,
      "name": { "english": "Manual task", "russian": "Ручная задача" },
      "current_schema_version": 1
    }
  ],
  "event_types": [
    {
      "event_type": "work.manual_task.completed",
      "object_key": "work.manual_task",
      "domain": "work",
      "action": "completed",
      "status": "active",
      "has_changes": true,
      "is_deletion": false,
      "name": { "english": "Manual task completed", "russian": "Ручная задача завершена" },
      "summary": { "english": "A manual task was completed.", "russian": "Ручная задача завершена." },
      "introduced_in": "0.25.2",
      "schema_version": 1,
      "attribute_names": [
        "actual_effort_minutes",
        "actual_start_at",
        "assigned_group_id",
        "assigned_user_id",
        "attachments",
        "completed_at",
        "completed_by",
        "description",
        "estimated_effort_minutes",
        "execution_calendar_window_end_at",
        "execution_calendar_window_start_at",
        "kb_article_id",
        "outcome",
        "parent_id",
        "parent_kind",
        "pause_reason",
        "phase",
        "predecessor_ids",
        "process_token_id",
        "status",
        "task_number",
        "title",
        "wbs_billing_code",
        "wbs_path",
        "work_stream"
      ]
    }
  ]
}
```

These field values match the current `db/init/08_system_entities.sql` seed for `work.manual_task.completed`. `attribute_names` is the alphabetically sorted key list of that object's current `core_schema.properties`.

## GET /api/reference/events/:eventType

- Script: `scripts/reference-event-get.sh <event_type>`
- Success: 200 `ADM_PRS-SUC-028`
- Path param: `eventType` (Echo name). Script argument: `<event_type>`.

### Validation

Server (`validEventTypeParam` in `reference_events.go`):

- empty, or longer than 150 characters (`eventTypeParamMaxLen`) → 400 `VAL-ERR-001`, `meta.field` = `eventType`
- must match `^[a-z][A-Za-z0-9]*\.[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$`
- domain segment: leading lowercase letter, then letters or digits (`adminOrg` is valid)
- object and action segments: leading lowercase letter, then lowercase letters, digits, or underscore

The script applies the same regex and 150-character cap before any HTTP call.

Unknown type after a valid param: 404 `ADM_PRS-ERR-016`. A database read failure is 500 `SYS-ERR-500`.

### EventTypeDetailResponse

`data`:

| Field | Type |
| --- | --- |
| `event_type` | EventTypeDetail |
| `object` | EventObjectDetail |
| `domain` | EventDomainDetail |
| `schemas` | EventSchemaEntry[] |
| `sibling_event_types` | SiblingEventType[] |

**EventTypeDetail** is EventTypeSummary plus `description` (localized object).

**EventObjectDetail** is EventObjectSummary plus `description` (JSON null when the column is NULL). On the detail response, `object.object_key` and `object.domain` are copied from the event type, and `object.current_schema_version` equals `event_type.schema_version`.

**EventDomainDetail** is EventDomainSummary plus `description` (JSON null when the column is NULL). `domain.domain` is copied from the event type.

**EventSchemaEntry** (newest `schema_version` first):

| Field | Type |
| --- | --- |
| `schema_version` | int |
| `core_schema` | JSON Schema object |
| `example_core` | object snapshot, or null |
| `change_note` | localized object, or null |
| `introduced_in` | string |

**SiblingEventType** (same `object_key`, excluding the requested type, ordered by `event_type`):

| Field | Type |
| --- | --- |
| `event_type` | string |
| `action` | string |
| `status` | string |
| `name` | localized object |
| `summary` | localized object |

`schemas` and `sibling_event_types` are empty arrays when there are no rows.

## Event envelope

The library describes published domain events. The live envelope (`events.Instance` JSON) is:

| Field | Type | Notes |
| --- | --- | --- |
| `event_id` | UUID | identity and dedup key |
| `event_type` | string | `<domain>.<object>.<action>` |
| `schema_version` | int >= 1 | object's current `core` schema version |
| `occurred_at` | RFC 3339 | business time |
| `object_id` | UUID | object that changed |
| `object_version` | int >= 1 | state number after this change |
| `initiator_user_id` | UUID | acting account |
| `chain_id` | UUID | reaction chain |
| `cause_event_id` | UUID | omitted on the first event of a chain |
| `chain_depth` | int >= 0 | 0 for the first event |
| `trace_id` | 32 lowercase hex | W3C trace id |
| `span_id` | 16 lowercase hex | W3C span id |
| `parent_span_id` | 16 lowercase hex | omitted when absent |
| `payload` | object | `core`, optional `custom`, optional `changes` |

There is no envelope field named `id`, `type`, `domain`, or `object`. Domain and object are the first two segments of `event_type`. The first segment is also the stream `event:{domain}`.

### payload blocks

| Block | Present | Content |
| --- | --- | --- |
| `core` | always | full standard snapshot defined by `core_schema` |
| `custom` | when `object.has_custom` is true and the type is not a deletion | `form_version_id` plus `fields: [{key, type, value}]` |
| `changes` | when `event_type.has_changes` is true | `{from, to}` pairs under `changes.core.<attribute>` and `changes.custom.<key>` |

On a deletion (`is_deletion` true), `payload.core` is the final snapshot before deletion. `custom` and `changes` are absent. Go marshals a missing block with `omitempty`, so a consumer should treat a missing key and JSON null as the same "not present" case.

`schema_version` versions `core` (and `changes`), not the envelope and not `custom`.

## x-correlation, catch events, and manualActivity

`core_schema` may set boolean `x-correlation` on a property. The library stores top-level properties whose value is `true` as correlation keys (`events.CorrelationKeys`). Nested marks are allowed by the schema checker; the stored key list is top-level only.

**manualActivity** on channel `event` waits for a module reply. The reply is matched by a correlation key in `payload.core`, not by `cause_event_id`. Work objects `work.manual_task`, `work.approval`, and `work.acceptance` mark `process_token_id` with `x-correlation: true`. Completion events `work.manual_task.completed`, `work.approval.completed`, and `work.acceptance.completed` resume the waiting token when that value is a non-empty string. A null `process_token_id` does not correlate.

**intermediateCatchEvent** in event mode requires `eventType` and `correlation` `{ attribute, value }`. `attribute` is `object_id` (envelope `object_id`) or a dot path in `payload.core`. A leading `payload.core.` or `start.payload.core.` is stripped. `value` is a scalar or `{ "$ref": "<path>" }`. Inspect `schemas[].core_schema` (and `x-correlation` marks) when choosing `correlation.attribute` and `$ref` payload paths. `startEvent` with `triggerType` `event` matches `eventType` and an optional condition against `payload.core` (and custom answers).

## Common error codes

- `AUT-ERR-401`: missing, invalid, or expired JWT. `role-request.sh` retries once after re-auth.
- `USR-ERR-404`: JWT user id is unknown.
- `AZN-ERR-403`: account disabled.
- `VAL-ERR-001`: malformed `eventType` (400). `meta.field` is `eventType`.
- `ADM_PRS-ERR-016`: event type not found (404).
- `RTE-ERR-429`: rate limited. `role-request.sh` retries within `MAX_RETRY_AFTER`.
- `SYS-ERR-500`: internal error.

## Non-goals

This skill does not call:

- Any Events Library write. Rows change only through init SQL and migrations.
- `GET /api/admin/app/processes/*` and other process admin routes.
- Direct Valkey stream reads.
