---
name: role-reference-currencies-admin
description: >
  Creates, updates, and deletes currencies for bots mapped to
  role.reference.currenciesAdmin. Use when a currencies admin bot must apply
  a batch delta of currency rows.
last_release: "0.29.18"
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

# role-reference-currencies-admin

<!--
version: 0.29.18
Short description: Write skill for role.reference.currenciesAdmin.
File: SKILL.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial skill for role.reference.currenciesAdmin. Owns POST /api/reference/currencies/update.
-->

Currencies write skill for bots assigned to `role.reference.currenciesAdmin`.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role mapping

This skill is the agent counterpart of system group `role.reference.currenciesAdmin`.

Permissions the group holds:

- `reference:module:access`
- `reference:currencies:read:all`
- `reference:currencies:update:all`

`reference:currencies:update:all` satisfies the route gate `reference:currencies:update`. Listing currencies uses the companion auditor skill.

Every route in this skill requires the catalog bundle: Products or Services must be enabled. When both are disabled the gate returns HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

## Role composition

- Install `role-basic` + `role-reference-currencies-auditor` + this skill.
- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Listing current codes is `role-reference-currencies-auditor` `scripts/reference-currencies-list.sh`.

## Scope

- `reference.currencies.update` -> `POST /api/reference/currencies/update`

The body is a batch delta with snake_case arrays `created`, `updated`, and `deleted`. `scripts/reference-currencies-update.sh` requires `--confirm` whenever `deleted` is non-empty. A currency still used by a price list cannot be deleted (`REF_CUR-ERR-003`).

Explicitly excluded:

- `GET /api/reference/currencies/fetchall` as a shipped script (`role-reference-currencies-auditor`)
- Price-list writes

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/` when the skill is packed; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

`BASE_URL` and `API_KEY` do not have to be exported in the calling shell. `role-request.sh` loads `${AGENT_HOME:-$HOME/.agent-skills}/role.env` when they are unset. Real environment variables win over that file. Never print `API_KEY` or a JWT.

## Script map

- `scripts/reference-currencies-update.sh --payload-file <path> [--confirm]`
- `scripts/reference-currencies-update.sh --payload-json <json> [--confirm]`
- `scripts/reference-currencies-update.sh [--confirm]` (JSON body on stdin)
- `scripts/reference-currencies-update.sh [--create-json <json>] [--update-json <json>] [--delete-code CODE]... [--confirm]`

Success is `REF_CUR-SUC-002` with `data.created`, `data.updated`, and `data.deleted` counts.

Create rows need `code` (3 runes after trim and upper-case), `name`, optional `symbol` (defaults to the code, max 3 runes), `active`, and `rounding_precision` (0..8; otherwise the handler stores 2). Update rows need `code`; omitted fields stay unchanged. Delete entries are currency codes.

## References

- [API contract](references/api-contract.md)
- [role-reference-currencies-auditor](../role-reference-currencies-auditor/SKILL.md)
- [role-basic](../role-basic/SKILL.md)
