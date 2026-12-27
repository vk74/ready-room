# BPMN schema — role-admin-app-processes-designer

<!--
version: 0.29.19
Short description: Executable process definition, diagram, $ref bindings, and contractBounds for draft authoring.
File: bpmn-schema.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial schema. Nine element types, validation levels, context paths, contractBounds, protective limits, and two examples.
-->

Authoritative source: `back/src/core/processengine/`. Draft save runs Level A and Level B. Publish runs Level C and identity.

## 1. Definition document

Top-level keys: `schemaVersion`, `elements`, `flows`. Any other key is `unknown_key`.

```json
{
  "schemaVersion": 1,
  "elements": [],
  "flows": []
}
```

- `schemaVersion` must be the integer `1`.
- Element keys: `id`, `type`, `name`, `props`.
- Flow keys: `id`, `source`, `target`, `condition`.
- Id regex: `^[A-Za-z][A-Za-z0-9_-]{0,63}$`. Elements and flows share one id namespace.
- `name` is a locale-code → string map. The skeleton uses `en` and `ru`. The validator accepts any locale key whose value is a string of at most 250 runes.
- `type` is a non-empty string of at most 64 characters. A draft may store a type the engine does not execute. Publish requires one of the nine executable types.
- A new process starts from the skeleton: `start` (`startEvent`) → `flow_start_end` → `end` (`endEvent`).

## 2. Diagram

The backend accepts any JSON object of at most 512 KB. Missing or null becomes `{}`.

The editor stores `diagram.canvas` version 2 (`helper.process.diagram.ts`):

- `version`: `2`
- `layoutMode`: `auto` \| `manual`
- `swimlanesVisible`: boolean
- `direction`: `TB` \| `BT` \| `LR` \| `RL`
- `lanes`: `order`, `sizes`, `manual`, `titles`, `elementOverrides`
- `nodes`: `{ "<elementId>": { "x", "y" } }`
- `edges`: `{ "<flowId>": { "waypoints", "sourceSide", "targetSide" } }`

Manual layout also writes top-level `positions` and `layoutDirection`. Auto layout drops those keys. Legacy `swimlanes` migrates to auto layout. An untouched default omits `canvas`. Agents may send `{}` and let the editor lay the graph out.

## 3. Nine executable types

Publish degree rules (Level C):

| Type | Incoming | Outgoing |
| --- | --- | --- |
| `startEvent` | 0 | 1 |
| `endEvent` | 1 | 0 |
| `exclusiveGateway` / `parallelGateway` / `inclusiveGateway` | split: 1 in and ≥2 out; join: ≥2 in and 1 out | same |
| every other executable type | 1 | 1 |

At least one start and one end. Every element reachable from a start. Every element can reach an end.

### `startEvent`

Empty or absent props are valid (treated as a start with no extra trigger metadata). Otherwise `triggerType` is required:

- `manual`: only `triggerType`
- `event`: `triggerType`, optional `eventType`, optional `formId`, optional `condition`. `formId` and `condition` each require a non-empty `eventType`. `condition` uses the flow-condition object. A start condition matches `payload.core`, or `answers.<key>` for custom fields. Prefixes `start.payload.core.`, `payload.core.`, `start.payload.answers.`, and `payload.answers.` are stripped or rewritten. Legacy `formId` synthesizes a `form_id` equality.
- `schedule`: `triggerType` alone is valid. With `scheduleKind`:
  - `interval`: required `duration` 1..36500; optional `unit` `seconds` \| `minutes` \| `hours` \| `days` (default `minutes`). `atTime`, `dayOfWeek`, `dayOfMonth` forbidden.
  - `daily`: required `atTime` `HH:MM` UTC. Duration, unit, day fields forbidden.
  - `weekly`: required `dayOfWeek` 1..7 (Monday=1) and `atTime`. Duration, unit, `dayOfMonth` forbidden.
  - `monthly`: required `dayOfMonth` 1..31 and `atTime`. Duration, unit, `dayOfWeek` forbidden.

### `endEvent`

Empty props, or exactly `{ "endDefinition": "standard" }` or `{ "endDefinition": "terminate" }`. Terminate cancels sibling tokens and completes the instance.

### `intermediateCatchEvent`

Props must be a non-empty object.

Event mode is the default. Required: `eventType`, `correlation: { "attribute", "value" }`. Optional: `catchType: "event"`, `condition`, `timeout: { "duration", "unit" }`. `correlation.attribute` is a non-empty path; `object_id` stays `object_id`; `payload.core.` and `start.payload.core.` prefixes are stripped. `correlation.value` is a non-empty string, a finite number, a boolean, or `{ "$ref": "<path>" }`. Top-level `duration`/`unit` are forbidden in event mode.

Timer mode: `catchType: "timer"` plus required `duration` and optional `unit`. A legacy object that has `duration` or `unit` and none of `eventType`, `correlation`, `condition`, `timeout` stays a timer.

An unresolved correlation fails the token with `event_correlation_unresolved`. A timeout raises `event_wait_timeout`.

### `systemActivity`

Keys: `module`, `entity`, `action`, optional `inputs` object. The three selectors are required non-empty strings. Catalog key is `module.entity.action`. A `group.owner` participant in `inputs.assignee` or an `inputs.watch_list` item must carry `groupId` as a non-empty string or `{ "$ref" }`.

### `manualActivity`

Three-step shape: `module` must be `work`; `entity` is `manual_task` \| `approval` \| `acceptance`; `action` is `create` \| `update` \| `delete`; `inputs` is required.

Create inputs: required `assignee`; optional `title`, `description`, `parent_id`, `kb_article` / `kbArticle` (manual_task only), `estimated_effort_minutes` (manual_task only), `wbs_path`, `phase`, `work_stream`, `execution_calendar_window_start_at`, `execution_calendar_window_end_at`, `attachments`. Approval rejects `attachments` even when null. Manual task and acceptance accept `attachments` only as one `{ "$ref" }` or an array of `{ "$ref" }`.

Assignee object keys: `assigneeKind` (`participant` \| `user` \| `group`), `uuid`, `name`, optional `username`, `participantKey`, `entityKind`, `resolutionKind`, `description`, `groupId`, `groupName`. `participant` requires `participantKey`. `group.owner` requires `groupId` as a string or `{ "$ref" }`. Any other assignee rejects a non-null `groupId` or `groupName`.

Update requires `target_id`. Delete allows only `target_id`.

Legacy props remain valid: `activityKind`, required `assignee`, optional `description`, optional `kbArticle` on `manual_task`.

### `externalActivity`

Keys: `connector`, `resource`, `method`, optional `inputs`. Catalog key is `connector.resource.method`. The token waits on a worker job. Contract extraction emits `procedure_call` with `scope_kind: "all"`.

### `exclusiveGateway`

Props empty, or `defaultFlowId` and/or `maxLoops` (1..1000, default 10).

Split (1 in, ≥2 out): with `defaultFlowId`, every other outgoing flow must have a valid condition and the default flow must be unconditional. Without `defaultFlowId`, at most one outgoing flow may be unconditional. Join (≥2 in, 1 out): `defaultFlowId` forbidden; the single outgoing flow must be unconditional.

Runtime: first matching condition, else `defaultFlowId`, else the single unconditional branch. No match raises `no_matching_flow`. Loop window raises `loop_limit_exceeded`.

### `parallelGateway`

Props empty or `maxLoops` only. Outgoing conditions are forbidden. Split takes every outgoing flow. Join waits until every incoming branch has arrived.

### `inclusiveGateway`

Same props and split/join condition rules as `exclusiveGateway` (`InclusiveGatewayBehavior.Validate` reuses `exclusiveGatewayValid`). Split activates every matching conditional branch, or the fallback branch. Join fires when no active token can still reach it.

Pairing (`gateway_type_mismatch`): a join's nearest unmatched split must be the same gateway type. A parallel or inclusive join also fails when an incoming branch is reachable only by leaving that join.

## 4. Sequence-flow conditions

A condition is allowed only on an exclusive or inclusive split.

```json
{ "variable": "start.payload.core.urgency", "operator": "eq", "value": "high" }
```

Keys: `variable`, `operator`, optional `value`. Operators: `eq`, `neq`, `gt`, `gte`, `lt`, `lte`, `contains`, `is_empty`, `is_not_empty`. `is_empty` and `is_not_empty` reject a present non-null `value`. Every other operator requires a string `value`. `variable` is a context dot path. Missing paths and JSON null are empty.

## 5. Process context and `{ "$ref" }`

`$ref` resolution lives in `procedures/three_step.go` (`ResolveInputValue`, `LookupContextPath`). `runtime/bind.go` only names gateway helpers.

A binding is a JSON object whose only key is `"$ref"` and whose value is a non-empty path. Nested `$ref` objects inside objects or arrays resolve up to depth 8 (`depth > 8` returns the clone unresolved). A missing path becomes JSON `null`.

Top-level context keys written by the engine:

- `instance`: `id`, `process_id`, `started_at`, `started_by`
- `start`:
  - manual: `element_id`, `trigger_type`
  - schedule: those plus `schedule_kind`, `scheduled_at`
  - event: those plus `event_id`, `event_type`, `object_id`, `initiator_user_id`, `occurred_at`, `payload` (`core`, `custom`, `answers`)
- `activities`: map of element id → procedure outputs (for example `activities.create_request.id`)
- `events`: map of catch element id → caught event document (`event_id`, `event_type`, `object_id`, `initiator_user_id`, `occurred_at`, `payload` with `core`, `custom`, `answers`, optional `changes`)
- `gateways`: map of gateway id → `{ pass_count, window_pass_count, max_loops, role, last_flow_id }`

There are no `trigger.*`, `steps.*`, or `vars.*` roots.

A `$ref` or other non-literal entity input is what opens a `contractBounds` slot. A work procedure does not read a service id from its inputs: without `serviceIds`, a create, or an update/delete whose inputs contain a `$ref` linked to `start.payload.*` (except `answers.*`) or to a create step, may inherit `derivedServices` from event starts; otherwise it emits `scope_kind: "all"`. Literal UUIDs on groups, organizations, users, and file sources can close those clauses without a bound.

## 6. `contractBounds`

`contractBounds` is a map of element id → bound object. Allowed keys, matching `contract/types.go`:

| Key | Type | Used for |
| --- | --- | --- |
| `serviceIds` | UUID[] | work / catalog event ingress and work procedure scope |
| `groupIds` | UUID[] | groups events and group references |
| `organizationIds` | UUID[] | organization events and references |
| `kbTreeIds` | UUID[] | kb event ingress |
| `commChannelIds` | UUID[] | comm event ingress |
| `productIds` | UUID[] | product references |
| `botIds` | UUID[] | bot assignment |
| `allowAnyBot` | bool | bot assignment without a closed id list |
| `fileSourceServices` | UUID[] | file clone from a service |
| `fileSourceKBTrees` | UUID[] | file clone from a KB tree |
| `fileSourceCommChannels` | UUID[] | file clone from a comm channel |
| `allowAnyFileSource` | bool | file clone without a closed source list |

Empty slices mean no ceiling was declared. The contract editor slot list currently offers `serviceIds`, `groupIds`, `organizationIds`, `kbTreeIds`, `botIds`, `allowAnyBot`, `fileSourceServices`, `fileSourceKBTrees`. The backend still accepts every key above.

Event ingress (`extractor.emitEventIngress`): resolve entity ids from a condition UUID, a form's service, or a literal correlation value. If none resolve, use the bound ids for that domain (`boundIDsForDomain`). If those are also empty, emit `scope_kind: "all"`. Narrowing bounds avoids a ScopeAll approval.

Work procedures: if `serviceIds` is set, emit one entity clause per id. Else a create, or an input `$ref` linked to `start.payload.*` (except `answers.*`) or to a create step, may inherit `derivedServices` from event starts. Else emit ScopeAll.

`event_scope.go` maps a live event onto a parent entity. An unregistered domain returns empty type and id, which runtime allows only through an approved ScopeAll clause.

Unknown domains fail closed to `system:settings:update:all`.

## 7. Protective limits

| Constant | Value |
| --- | --- |
| `MaxDefinitionBytes` | 1 MB |
| `MaxDiagramBytes` | 512 KB |
| `MaxElements` | 5000 |
| `MaxFlows` | 10000 |
| `MaxIDLength` | 64 |
| `MaxTypeLength` | 64 |
| `MaxNameLength` | 250 runes per locale |
| `MaxProcessNameLength` | 250 runes |
| `MaxChangeNoteLength` | 500 runes |
| `MaxTimerDuration` | 36500 |
| `MaxGatewayMaxLoops` | 1000 |
| `DefaultGatewayMaxLoops` | 10 |
| `StepBudget` | 10000 |
| `MaxActivityOutputBytes` | 256 KB |
| `MaxInstanceContextBytes` | 2 MB |
| Echo body limit | 2 MB |

## 8. Examples

Replace placeholder UUIDs with ids from the catalogs and directory search.

### Example 1 — manual start, system create, end

```json
{
  "schemaVersion": 1,
  "elements": [
    {
      "id": "start",
      "type": "startEvent",
      "name": { "en": "Start", "ru": "Старт" },
      "props": { "triggerType": "manual" }
    },
    {
      "id": "create_request",
      "type": "systemActivity",
      "name": { "en": "Create request", "ru": "Создать запрос" },
      "props": {
        "module": "work",
        "entity": "service_request",
        "action": "create",
        "inputs": {
          "title": "VPN access",
          "urgency": "medium"
        }
      }
    },
    {
      "id": "end",
      "type": "endEvent",
      "name": { "en": "End", "ru": "Финиш" },
      "props": { "endDefinition": "standard" }
    }
  ],
  "flows": [
    { "id": "flow_start_create", "source": "start", "target": "create_request" },
    { "id": "flow_create_end", "source": "create_request", "target": "end" }
  ]
}
```

`work.service_request.create` requires `title` and `urgency` (`low` \| `medium` \| `high` \| `critical`). Outputs land at `activities.create_request.id`, `request_number`, and `status`.

### Example 2 — event start, exclusive split, approval, event catch

Definition:

```json
{
  "schemaVersion": 1,
  "elements": [
    {
      "id": "start",
      "type": "startEvent",
      "name": { "en": "Request created", "ru": "Запрос создан" },
      "props": {
        "triggerType": "event",
        "eventType": "work.service_request.created"
      }
    },
    {
      "id": "split_urgency",
      "type": "exclusiveGateway",
      "name": { "en": "Urgency", "ru": "Срочность" },
      "props": { "defaultFlowId": "flow_low" }
    },
    {
      "id": "approve",
      "type": "manualActivity",
      "name": { "en": "Approve", "ru": "Согласовать" },
      "props": {
        "module": "work",
        "entity": "approval",
        "action": "create",
        "inputs": {
          "assignee": {
            "assigneeKind": "user",
            "uuid": "11111111-1111-4111-8111-111111111111",
            "name": "Approver",
            "username": "approver"
          },
          "parent_id": { "$ref": "start.object_id" },
          "title": "Approve high urgency request"
        }
      }
    },
    {
      "id": "wait_decision",
      "type": "intermediateCatchEvent",
      "name": { "en": "Wait for decision", "ru": "Ждать решения" },
      "props": {
        "catchType": "event",
        "eventType": "work.approval.updated",
        "correlation": {
          "attribute": "object_id",
          "value": { "$ref": "activities.approve.activity_id" }
        },
        "timeout": { "duration": 1, "unit": "days" }
      }
    },
    {
      "id": "end_approved",
      "type": "endEvent",
      "name": { "en": "Approved path", "ru": "Путь согласования" },
      "props": { "endDefinition": "standard" }
    },
    {
      "id": "end_low",
      "type": "endEvent",
      "name": { "en": "Low urgency", "ru": "Низкая срочность" },
      "props": { "endDefinition": "standard" }
    }
  ],
  "flows": [
    { "id": "flow_start_split", "source": "start", "target": "split_urgency" },
    {
      "id": "flow_high",
      "source": "split_urgency",
      "target": "approve",
      "condition": {
        "variable": "start.payload.core.urgency",
        "operator": "eq",
        "value": "high"
      }
    },
    { "id": "flow_low", "source": "split_urgency", "target": "end_low" },
    { "id": "flow_approve_wait", "source": "approve", "target": "wait_decision" },
    { "id": "flow_wait_end", "source": "wait_decision", "target": "end_approved" }
  ]
}
```

Matching `contractBounds` (narrow the event starts and the catch to one service):

```json
{
  "start": {
    "serviceIds": ["aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"]
  },
  "wait_decision": {
    "serviceIds": ["aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"]
  },
  "approve": {
    "serviceIds": ["aaaaaaaa-aaaa-4aaa-8aaa-aaaaaaaaaaaa"]
  }
}
```

Without those `serviceIds`, event ingress and the approval create emit `scope_kind: "all"`. The catch correlation uses `object_id`, which does not map a work event onto a service by itself, so the catch bound is required to avoid ScopeAll.
