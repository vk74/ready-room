---
name: role-reference-tax-auditor
description: >
  Lists tax regions and category-VAT bindings for bots mapped to
  role.reference.taxAuditor. Use when a tax auditor or tax admin bot needs
  the current regional VAT bindings.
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

# role-reference-tax-auditor

<!--
version: 0.29.18
Short description: Read-only tax-region skill for role.reference.taxAuditor.
File: SKILL.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial skill for role.reference.taxAuditor. Owns GET /api/reference/tax-regions/fetchall.
-->

Read-only tax skill for bots assigned to `role.reference.taxAuditor`. `role.reference.taxAdmin` also installs this skill.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role mapping

This skill is the agent counterpart of system group `role.reference.taxAuditor`.

Permissions the group holds:

- `reference:module:access`
- `reference:tax:read:all`

`reference:tax:read:all` satisfies the route gate `reference:tax:read`.

The group has no `reference:tax:update` grant. Writes stay in `role-reference-tax-admin`.

Every route in this skill requires the catalog bundle: Products or Services must be enabled. When both are disabled the gate returns HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

## Role composition

- `role-basic` obtains and refreshes the JWT. This skill calls `/api/*` only through `role-request.sh`.
- Region item UUIDs come from the `regions` dictionary `00000000-0000-0000-0000-000000000074`. Look them up with `role-basic` `scripts/reference-dictionary-items.sh`. This skill does not duplicate that lookup.
- Tax writes belong to `role-reference-tax-admin`. An admin bot installs `role-basic` + `role-reference-tax-auditor` + `role-reference-tax-admin`.

## Scope

- `reference.tax.regions.list` -> `GET /api/reference/tax-regions/fetchall`

Explicitly excluded:

- `POST /api/reference/tax-regions/update` (`role-reference-tax-admin`)
- Currency, price-list, and dictionary administration
- Region dictionary writes

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/` when the skill is packed; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

`BASE_URL` and `API_KEY` do not have to be exported in the calling shell. `role-request.sh` loads `${AGENT_HOME:-$HOME/.agent-skills}/role.env` when they are unset. Real environment variables win over that file. Never print `API_KEY` or a JWT.

## Script map

- `scripts/reference-tax-regions-list.sh`

`data.regions` is every regions-dictionary item (`region_id`, `region_name`). `data.categories` is always an empty array. `data.bindings` rows are `id`, `region_id`, `region_name`, `category_name`, `vat_rate` (`vat_rate` may be null). Request and response fields on this route are snake_case.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
