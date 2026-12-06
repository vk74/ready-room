# Change history — Work and Knowledge Base

<!--
version: 0.28.18
Short description: Unified history list and Work audit export for role-basic.
File: history.md
Last release: 0.28.18

Changes in v0.28.18:
- Contract for GET /api/work/history, GET /api/work/history/export, and GET /api/kb/history, plus the history-list.sh and history-export.sh playbook.
-->

`history-list.sh` reads one page. `history-export.sh` downloads a Work audit file. Both call `scripts/role-request.sh`. The export body is not a `{success,code,data}` envelope; list calls are.

`--entity-type` picks the route. Do not send Work filters to Knowledge Base, or a tree id to Work.

## Work history

`GET /api/work/history`

Script:

```bash
bash scripts/history-list.sh \
  --entity-type service_request \
  --entity-id "$REQUEST_ID" \
  --include-children \
  --category all \
  --limit 30
```

Success is HTTP 200 `WORK-SUC-006`.

| Query | Rule |
| --- | --- |
| `entity_type` | `service_request`, `manual_task`, `approval`, or `acceptance` |
| `entity_id` | UUID of that item |
| `include_children` | `true` only for `service_request`. The script rejects it on the other Work types. Child rows are milestone events for activities the caller can read |
| `category` | `all`, `lifecycle`, `assignment`, `decision`, `attributes`, `attachments`, or `children`. Omitted is the same as `all` |
| `actor_id` | Optional UUID. Only events initiated by that account |
| `limit` | Integer 1..100. Omitted uses 30 |
| `before_at` | RFC3339 timestamp from `next_cursor.at` |
| `before_id` | UUID from `next_cursor.id` |

Pass `before_at` and `before_id` together. The script rejects a one-sided cursor. `category=children` returns rows only when `include_children` is set on a service request. Without that flag the server predicate matches nothing.

### Page

```json
{
  "success": true,
  "code": "WORK-SUC-006",
  "data": {
    "events": [],
    "next_cursor": null,
    "has_more": false,
    "actors": [],
    "can_view_internal_notes": false
  }
}
```

| Field | Notes |
| --- | --- |
| `events` | Newest first. Empty is `[]`, never null |
| `next_cursor` | `{at, id}` when `has_more` is true. Otherwise `null`. Pass those two values as `--before-at` and `--before-id`. Use this object, not the last visible event: a redacted row can still be the cursor |
| `has_more` | Further pages exist |
| `actors` | Accounts that appear in the filtered feed. Present on the first page only (no `before_at`). Later pages omit it. An empty list may also be omitted |
| `can_view_internal_notes` | Whether service-request `work_notes` are visible to this caller |

Each actor option: `user_id`, `username`, `display_name`, `account_type`.

### Event

`changes` and `meta` are objects, never JSON null.

| Field | Notes |
| --- | --- |
| `id` | Event UUID |
| `event_type` | Stored event type |
| `operation` | `create`, `update`, `complete`, `cancel`, `delete`, and the other stored operations |
| `entity_type` | Item the event belongs to. A child milestone is not `service_request` |
| `entity_id` | That item's UUID |
| `entity_number` | Number snapshot, omitted when absent |
| `entity_title` | Title snapshot, omitted when absent |
| `parent_entity_type` | Parent type for a child milestone, omitted when absent |
| `parent_entity_id` | Parent UUID, omitted when absent |
| `occurred_at` | RFC3339 |
| `object_version` | Integer |
| `chain_id` | Chain UUID |
| `cause_event_id` | Prior event in the chain, omitted when absent |
| `chain_depth` | Integer. `0` is the root of the chain |
| `trace_id` | Omitted when absent |
| `is_child_milestone` | `true` when this row is a child activity milestone of the requested service request |
| `automated` | `true` for a system account or a chain depth above 0 |
| `actor` | Omitted when absent |
| `changes` | Map of field name to `{from, to}` |
| `meta` | Extra payload. Snapshots live here when the event stored them |

`actor` carries the live profile and the point-in-time snapshot. Live fields: `user_id`, `username`, `display_name`, `account_type` (`standard`, `bot`, or `system`). Snapshot fields, omitted when the event stored none: `snapshot_username`, `snapshot_display_name`, `snapshot_account_type`.

### Privacy

Service-request `work_notes` follow `can_view_internal_notes` (the `can_view_work_notes` capability: `work:requests:work_notes:read`, or a support actor with module access).

- An update whose only stored change is `work_notes` is dropped when the caller cannot view internal notes.
- A mixed update stays. `work_notes` is removed from `changes` and from create/delete snapshots in `meta`.
- `include_children` does not reveal every child. Milestones are limited to activities the caller can read, unless the caller can see every child of the request.

Activity history (`manual_task`, `approval`, `acceptance`) does not include service-request `work_notes`.

### Errors

| HTTP | Code | When |
| --- | --- | --- |
| 403 | `AZN-ERR-403` | The item is visible but `can_view_history` is false |
| 404 | `WORK-ERR-001` | Service request is missing or hidden |
| 404 | `WORK_MT-ERR-001` | Manual task is missing or hidden |
| 404 | `WORK_AP-ERR-001` | Approval is missing or hidden |
| 404 | `WORK_AC-ERR-001` | Acceptance is missing or hidden |
| 400 | `VAL-ERR-001` | Bad UUID, bad `entity_type`, bad `category`, or a cursor timestamp that is not RFC3339 |
| 400 | `REQ-ERR-001` | Query string could not be bound |
| 401 | `AUT-ERR-401` | Missing or invalid JWT. `role-request.sh` re-authenticates once |
| 500 | `SYS-ERR-500` | Unexpected server failure |

A hidden item is 404, not 403. 403 means the caller can see the item and still lacks history.

## Work history export

`GET /api/work/history/export`

Script:

```bash
bash scripts/history-export.sh \
  --entity-type service_request \
  --entity-id "$REQUEST_ID" \
  --output "./sr-history.csv" \
  --format csv \
  --include-children
```

The same filters as the list, plus `format`. There is no `limit` and no cursor. The server returns at most 5000 events.

| Query | Rule |
| --- | --- |
| `format` | `csv` (default) or `json` |
| `include_children` | Same rule as the list. Only `service_request` |
| `category` | Same allow-list. Omitted is stored as `all` in the JSON document |
| `actor_id` | Optional UUID |

Success is HTTP 200 with the file bytes, not `WORK-SUC-006`.

| Format | `Content-Type` | Body |
| --- | --- | --- |
| `csv` | `text/csv; charset=utf-8` | UTF-8 BOM, header row, then one row per event. No `truncated` column |
| `json` | `application/json; charset=utf-8` | One object. `truncated` is `true` when the cap of 5000 dropped older events |

`Content-Disposition` is `attachment` with a server filename. The script writes the path you passed to `--output`. It does not rename the file to the header name. Stdout on success is `{"path","format","bytes"}`.

JSON document fields: `exported_at`, `entity_type`, `entity_id`, `entity_number`, `include_children`, `category`, `truncated`, `events`. `events` uses the same event shape as the list.

CSV columns, in order: `occurred_at_utc`, `event_id`, `object_version`, `entity_type`, `entity_number`, `event_type`, `operation`, `actor_name`, `actor_username`, `actor_type`, `automated`, `summary_changes`, `outcome`, `notes`, `chain_id`, `cause_event_id`, `trace_id`.

The export is gated by `can_export_history`. A caller with only `can_view_history` can list and receives `403` `AZN-ERR-403` on export. A missing or hidden item uses the same 404 codes as the list. `VAL-ERR-001`, `REQ-ERR-001`, `AUT-ERR-401`, and `SYS-ERR-500` match the list.

Errors before the first body byte use the JSON envelope. `history-export.sh` asks `role-request.sh` to write the body to a temporary file. On a non-zero exit it prints that file when it is a JSON object, deletes it, and leaves `--output` untouched. A JSON export is accepted only when the saved object has `events`. A CSV export must be non-empty.

Knowledge Base history has no export route. `history-export.sh` rejects `kb_tree`, `kb_folder`, and `kb_article` before any HTTP call.

## Knowledge Base history

`GET /api/kb/history`

Success is HTTP 200 `KB-SUC-019`. This is the same route `role-kb-reader` documents. `history-list.sh` is the `role-basic` entry and maps `--entity-type` onto that query.

| `--entity-type` | Query |
| --- | --- |
| `kb_tree` | `tree_id=<entity-id>`. `--tree-id` is rejected |
| `kb_folder` | `tree_id=<tree-id>&folder_id=<entity-id>`. `--tree-id` is required. Scope is the folder subtree (`folder_path_ids` containment) |
| `kb_article` | `article_id=<entity-id>`. The tree is resolved on the server. `--tree-id` is rejected |

Exactly one of those scopes is sent. Optional `limit` (default 30, server max 100) and keyset `before_at` + `before_id` from `next_cursor`. The script requires the cursor pair together.

| Failure | When |
| --- | --- |
| `VAL-ERR-001` | Missing tree id for a tree or folder scope, or a query value that is not a UUID |
| `KB-ERR-001` | 404. The node is missing, or the caller cannot read history. Denial is hidden as not-found. Read-ACL-only readers are denied. Allowed: `kb:trees:read:all` (auditor), owner, tree-local update ACL, or `kb:trees:update:all` |
| `KB-ERR-403` | The caller cannot view the Knowledge Base module |
| `AUT-ERR-401` | Missing or invalid JWT |
| `SYS-ERR-500` | Unexpected server failure |

`data` shape:

```json
{
  "events": [],
  "next_cursor": {"at": "2026-01-01T00:00:00Z", "id": "event-uuid"},
  "has_more": true
}
```

Fields on each event. Omitted keys are absent, not null, except inside `actor` where profile names are null when that profile has none.

| JSON field | Meaning |
| --- | --- |
| `id` | Event UUID |
| `event_type` | Event type string |
| `operation` | Stored operation (`create`, `update`, `delete`, …) |
| `subject_kind` | `tree`, `folder`, or `article` |
| `subject_short_id` | Short-id snapshot |
| `subject_title` | Title snapshot |
| `subject_article_id` | Article UUID when the subject is an article |
| `occurred_at` | Event time. There is no `created_at` on the event |
| `actor` | `user_id`, `username`, `account_type`, and optional `first_name`, `last_name`, `display_name`. There is no flat `actor_user_id` |
| `content_version_after` | From meta; omitted when the event did not bump content |
| `event_subtype` | From meta |
| `previous_audience`, `new_audience` | From meta |
| `is_import` | Present and `true` only when meta `import` is true |
| `previous_status`, `new_status` | From `changes.status` from/to |
| `subject_translations` | Language code to the live title |

`tree_id`, `folder_id`, and `article_id` select the feed. They are not columns of the event. There is no `node_id`, `article_short_id`, or `language_code` field. The short id is `subject_short_id`. Language codes are the keys of `subject_translations`.

## Recipes

Service-request timeline, including child activity milestones the caller can read:

```bash
bash scripts/history-list.sh \
  --entity-type service_request \
  --entity-id "$REQUEST_ID" \
  --include-children
```

Attachment changes only, or assignment changes only:

```bash
bash scripts/history-list.sh \
  --entity-type service_request \
  --entity-id "$REQUEST_ID" \
  --category attachments

bash scripts/history-list.sh \
  --entity-type service_request \
  --entity-id "$REQUEST_ID" \
  --category assignment
```

Next page. Read `data.next_cursor` from the previous `WORK-SUC-006` (or `KB-SUC-019`) payload. Stop when `has_more` is false.

```bash
bash scripts/history-list.sh \
  --entity-type service_request \
  --entity-id "$REQUEST_ID" \
  --include-children \
  --before-at "$CURSOR_AT" \
  --before-id "$CURSOR_ID"
```

Audit file. CSV is the default. JSON sets `truncated` when the 5000-row cap applied. Both require `can_export_history`.

```bash
bash scripts/history-export.sh \
  --entity-type service_request \
  --entity-id "$REQUEST_ID" \
  --include-children \
  --output "./sr-history.csv"

bash scripts/history-export.sh \
  --entity-type manual_task \
  --entity-id "$TASK_ID" \
  --format json \
  --output "./task-history.json"
```

A Knowledge Base article page:

```bash
bash scripts/history-list.sh \
  --entity-type kb_article \
  --entity-id "$ARTICLE_ID"
```

A folder subtree needs the tree as well:

```bash
bash scripts/history-list.sh \
  --entity-type kb_folder \
  --entity-id "$FOLDER_ID" \
  --tree-id "$TREE_ID"
```
