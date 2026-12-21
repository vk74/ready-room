---
name: role-reference-tax-admin
description: >
  Updates regional category-VAT bindings for bots mapped to
  role.reference.taxAdmin. Use when a tax admin bot must replace, upsert, or
  delete bindings for one regions-dictionary item.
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

# role-reference-tax-admin

<!--
version: 0.29.18
Short description: Write skill for role.reference.taxAdmin.
File: SKILL.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial skill for role.reference.taxAdmin. Owns POST /api/reference/tax-regions/update and the preserve-and-upsert helper.
-->

Tax write skill for bots assigned to `role.reference.taxAdmin`.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role mapping

This skill is the agent counterpart of system group `role.reference.taxAdmin`.

Permissions the group holds:

- `reference:module:access`
- `reference:tax:read:all`
- `reference:tax:update:all`

`reference:tax:update:all` satisfies the route gate `reference:tax:update`. Reads use the companion auditor skill.

Every route in this skill requires the catalog bundle: Products or Services must be enabled. When both are disabled the gate returns HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

## Role composition

- Install `role-basic` + `role-reference-tax-auditor` + this skill.
- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Region item UUIDs come from `role-basic` `scripts/reference-dictionary-items.sh` on dictionary `00000000-0000-0000-0000-000000000074`.
- Listing current bindings is `role-reference-tax-auditor` `scripts/reference-tax-regions-list.sh`. The upsert helper also calls that GET internally so a partial edit cannot drop untouched ids.

## Scope

- `reference.tax.region.update` -> `POST /api/reference/tax-regions/update` (authoritative full-set replace)
- `reference.tax.region.upsert` -> GET fetchall, merge one change, POST the surviving set

Explicitly excluded:

- `GET /api/reference/tax-regions/fetchall` as a shipped script (`role-reference-tax-auditor`)
- Currency and price-list writes

## Full-set replace

`POST /api/reference/tax-regions/update` is authoritative for one `region_id`. The body is snake_case: `region_id` (regions-dictionary item UUID) and `bindings`. Each binding has `category_name`, `vat_rate` (0..99 or null), optional `id` for an existing row, and optional `_delete: true` with `id`.

Any existing binding `id` omitted from `bindings` is deleted. An empty `bindings` array deletes every binding for that region.

`scripts/reference-tax-region-update.sh` refuses to run unless `--replace-all` is present. For a partial edit use `scripts/reference-tax-region-upsert.sh`.

The upsert helper:

1. `GET /api/reference/tax-regions/fetchall`
2. Keeps every existing binding for `--region-id` with its `id`
3. Upserts `--category` / `--vat-rate`, or removes one binding (`--delete-category` or `--delete-id`, both require `--confirm`)
4. POSTs the full surviving set

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/` when the skill is packed; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

`BASE_URL` and `API_KEY` do not have to be exported in the calling shell. `role-request.sh` loads `${AGENT_HOME:-$HOME/.agent-skills}/role.env` when they are unset. Real environment variables win over that file. Never print `API_KEY` or a JWT.

## Script map

- `scripts/reference-tax-region-update.sh --replace-all --region-id <uuid> --bindings-json <json>`
- `scripts/reference-tax-region-update.sh --replace-all --region-id <uuid> --bindings-file <path>`
- `scripts/reference-tax-region-update.sh --replace-all --payload-file <path>`
- `scripts/reference-tax-region-update.sh --replace-all --payload-json <json>`
- `scripts/reference-tax-region-update.sh --replace-all` (JSON body on stdin)
- `scripts/reference-tax-region-upsert.sh --region-id <uuid> --category <name> --vat-rate <0..99|null>`
- `scripts/reference-tax-region-upsert.sh --region-id <uuid> --delete-category <name> --confirm`
- `scripts/reference-tax-region-upsert.sh --region-id <uuid> --delete-id <int> --confirm`

Success is `REF_TAX-SUC-002`. `data` includes `totalBindings`, `created`, `updated`, `deleted`, and `bindings` (`id`, `category_name`, `vat_rate`).

## References

- [API contract](references/api-contract.md)
- [role-reference-tax-auditor](../role-reference-tax-auditor/SKILL.md)
- [role-basic](../role-basic/SKILL.md)
