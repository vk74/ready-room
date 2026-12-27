---
name: role-reference-events
description: >
  Read-only Events Library inspection: list domains, objects, and event types,
  then fetch one event type with every stored schema and sibling types. Use
  when any active standard account or bot needs payload structure,
  schema_version, or x-correlation fields for event-driven workflows.
last_release: "0.29.19"
compatibility: Requires curl, jq, and network access to the instance. Self-contained — auth helper scripts are vendored in scripts/_lib (set REQUEST_SCRIPT to override).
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

# role-reference-events

<!--
version: 0.29.19
Short description: Read-only Events Library skill for any active standard account or bot.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- Initial skill for GET /api/reference/events/fetch-all and GET /api/reference/events/:eventType.
- Access is RequireActiveUser. No RBAC permission is required.
- Correlation note names the work objects that mark process_token_id.
-->

Read-only Events Library and Event Bus inspection skill. Any active standard account or bot may call the two routes. The handlers use `RequireActiveUser` and do not check an RBAC permission.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

These routes stay available when Products and Services are disabled. They do not require a catalog-bundle module flag.

## Role mapping

There is no dedicated `role.reference.events*` system group. The route gate is an authenticated active user. A disabled account is 403 `AZN-ERR-403`. A missing or invalid JWT is 401 `AUT-ERR-401`.

## Role composition

- `role-basic` obtains and refreshes the JWT. This skill calls `/api/*` only through `role-request.sh`.
- `role-admin-app-processes-designer` reuses this skill when choosing a `startEvent` event trigger, an `intermediateCatchEvent` event trigger and correlation attribute, and `$ref` payload paths.
- Any future event-driven workflow skill should read this library instead of guessing payload JSON.

Process definition writes stay in `role-admin-app-processes-*`. This skill only inspects the published event contract.

## Event Bus model

The Events Library is four Postgres tables, written only by init scripts and migrations:

- `domains` — owner of a stream `event:{domain}`. Fields: `domain`, `module`, localized `name`.
- `objects` — `object_key` is `domain.object_name`. `has_custom` is true when events of that object carry `payload.custom`.
- `event_types` — `event_type` is `<domain>.<object>.<action>` (same as `object_key.action`). `status` is `active`, `deprecated`, or `retired`. `has_changes` and `is_deletion` describe the payload blocks. A type never has both flags true.
- `schemas` — one row per `(object_key, schema_version)`. `core_schema` is JSON Schema for `payload.core`. The current version of an object is `MAX(schema_version)`. Event types of the same object share that schema; they do not have versions of their own.

`schema_version` on a published event is the object's current schema version. `core_schema` properties may carry `x-label`, `x-description`, and boolean `x-correlation`. A top-level property with `x-correlation: true` is a correlation key. Work objects `work.manual_task`, `work.approval`, and `work.acceptance` mark `process_token_id` that way so `manualActivity` on channel `event` can resume the waiting token when a completion event carries a non-empty token id.

An event-mode `intermediateCatchEvent` matches `eventType` plus `correlation.attribute`. The attribute is `object_id` (envelope) or a dot path in `payload.core`. Inspect `schemas[].core_schema` and `attribute_names` before choosing that path. `$ref` values in process definitions read the same payload paths.

Localized text is `{"english": "...", "russian": "..."}`. English is required. `description` on the detail `object` and `domain` is JSON null when the column is NULL.

## Scope

- `reference.events.list` -> `GET /api/reference/events/fetch-all`
- `reference.events.get` -> `GET /api/reference/events/:eventType`

## Non-goals

This skill does not call:

- Any write route. The Events Library is seed- and migration-managed. There is no create, update, or delete API.
- Process definition, instance, or contract routes (`role-admin-app-processes-*`).
- Publishing or consuming Valkey stream entries. This skill reads the library rows, not `event:{domain}`.

## List payload

`GET /api/reference/events/fetch-all` returns `data.domains`, `data.objects`, and `data.event_types`. All three arrays are non-nil. Domains are ordered by `domain`, objects by `object_key`, event types by `event_type`. The list includes every status, including `deprecated` and `retired`.

List `event_types[]` omits `description`. `schema_version` and `attribute_names` come from the object's current schema. `schema_version` is 0 and `attribute_names` is `[]` when the object has no schema row. `attribute_names` is the alphabetically sorted keys of `core_schema.properties`.

## Detail payload

`GET /api/reference/events/:eventType` returns `event_type` (list fields plus `description`), `object`, `domain`, `schemas`, and `sibling_event_types`.

`event_type` must match `^[a-z][A-Za-z0-9]*\.[a-z][a-z0-9_]*\.[a-z][a-z0-9_]*$` and be at most 150 characters. `reference-event-get.sh` checks that locally. The server answers 400 `VAL-ERR-001` with `meta.field` `eventType` for a malformed value, and 404 `ADM_PRS-ERR-016` when the type is unknown.

`schemas[]` is newest `schema_version` first. Each entry has `schema_version`, `core_schema`, `example_core`, `change_note`, and `introduced_in`. `sibling_event_types[]` is the other types of the same object.

## Field names

Responses are snake_case (`event_type`, `object_key`, `has_custom`, `schema_version`, `attribute_names`, `sibling_event_types`, `core_schema`, `example_core`, `change_note`, `introduced_in`). This skill sends no JSON bodies and no query parameters.

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/` when the skill is packed; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

`BASE_URL` and `API_KEY` do not have to be exported in the calling shell. `role-request.sh` loads `${AGENT_HOME:-$HOME/.agent-skills}/role.env` when they are unset. Real environment variables win over that file. Never print `API_KEY` or a JWT.

## Script map

`--help` prints usage and exits 0.

- `scripts/reference-events-list.sh`
- `scripts/reference-event-get.sh <event_type>`

## Usage workflow

1. Run `scripts/reference-events-list.sh` and pick an `event_type` from `data.event_types`. Prefer `status` `active` for new process triggers.
2. Run `scripts/reference-event-get.sh <event_type>` and read `data.event_type`, `data.object.has_custom`, and `data.schemas`.
3. Read the newest `schemas[0].core_schema` for `payload.core` structure. Note properties marked `x-correlation: true`. Use `example_core` as a sample snapshot.
4. Use `sibling_event_types` when the same object publishes related facts (`created`, `updated`, `completed`, `deleted`).
5. For a process `startEvent` or `intermediateCatchEvent`, take `event_type` from this library. For catch correlation, use `object_id` or a `payload.core` path that exists on the current schema. For `$ref` payload paths, use those same `core` keys, or `answers.<key>` when `has_custom` is true.

A published event envelope uses `event_id`, `event_type`, `schema_version`, `occurred_at`, `object_id`, `object_version`, and `payload` (`core`, optional `custom`, optional `changes`). Domain and object names live in `event_type`, not as separate envelope fields. Full envelope fields are in the API contract.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
