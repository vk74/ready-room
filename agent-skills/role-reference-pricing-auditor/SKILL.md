---
name: role-reference-pricing-auditor
description: >
  Lists and reads price lists, price-list items, and item types for bots
  mapped to role.reference.pricingAuditor. Use when a pricing auditor or
  pricing admin bot needs read-only price-list data.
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

# role-reference-pricing-auditor

<!--
version: 0.29.18
Short description: Read-only pricing skill for role.reference.pricingAuditor.
File: SKILL.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial skill for role.reference.pricingAuditor. Owns the three pricing GET routes.
- Notes that GET /api/reference/currencies/fetchall also accepts reference:pricelists:read.
-->

Read-only pricing skill for bots assigned to `role.reference.pricingAuditor`. `role.reference.pricingAdmin` also installs this skill.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role mapping

This skill is the agent counterpart of system group `role.reference.pricingAuditor`.

Permissions the group holds:

- `reference:module:access`
- `reference:pricelists:read:all`
- `reference:pricelist_items:read:all`

Those grants satisfy route gates `reference:pricelists:read` and `reference:pricelist_items:read`.

The group has no create, update, delete, or import grant. Writes stay in `role-reference-pricing-admin`.

Every route in this skill requires the catalog bundle: Products or Services must be enabled. When both are disabled the gate returns HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

## Role composition

- `role-basic` obtains and refreshes the JWT. This skill calls `/api/*` only through `role-request.sh`.
- Region item UUIDs come from `role-basic` `scripts/reference-dictionary-items.sh` on dictionary `00000000-0000-0000-0000-000000000074`. Owner usernames come from `role-basic` `scripts/core-search-users.sh`. This skill does not duplicate those lookups.
- `GET /api/reference/currencies/fetchall` accepts `reference:currencies:read` **or** `reference:pricelists:read`. A pricing bot can install `role-reference-currencies-auditor` to inspect currency codes. That skill is optional; this skill does not wrap the currencies route.
- Price-list writes belong to `role-reference-pricing-admin`. An admin bot installs `role-basic` + `role-reference-pricing-auditor` + `role-reference-pricing-admin`, and optionally `role-reference-currencies-auditor`.

## Scope

- `reference.pricing.pricelists.list` -> `GET /api/reference/pricing/pricelists/fetchall`
- `reference.pricing.pricelists.get` -> `GET /api/reference/pricing/pricelists/fetch`
- `reference.pricing.itemTypes.list` -> `GET /api/reference/pricing/item-types`

Explicitly excluded:

- Price-list and item writes (`role-reference-pricing-admin`)
- Currency writes
- Region dictionary writes

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/` when the skill is packed; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

`BASE_URL` and `API_KEY` do not have to be exported in the calling shell. `role-request.sh` loads `${AGENT_HOME:-$HOME/.agent-skills}/role.env` when they are unset. Real environment variables win over that file. Never print `API_KEY` or a JWT.

## Script map

- `scripts/reference-pricelists-list.sh [--page N] [--items-per-page N] [--search TEXT] [--status active|disabled] [--currency CODE]`
- `scripts/reference-pricelist-get.sh --id <int> [--page N] [--items-per-page N] [--search TEXT] [--sort-by itemCode|itemType|itemName|listPrice] [--sort-desc]`
- `scripts/reference-pricing-item-types-list.sh`

List query parameters are camelCase: `page`, `itemsPerPage`, `searchQuery`, `statusFilter`, `currencyFilter`. Fetch uses `id` plus the same pagination names and `sortBy` / `sortDesc`. `searchQuery` is applied only when its length is at least 2. `itemsPerPage` outside 1..100 becomes 25.

On the list route, `statusFilter` and `currencyFilter` are applied in memory after SQL pagination, and `pagination.totalItems` is the unfiltered count. `data.occupiedRegions` lists every stored region binding, independent of page and filters. List `sortBy` / `sortDesc` are ignored by the handler.

Response price-list and item rows are snake_case. Pagination objects are camelCase. Fetch also returns `rounding_precision` for the list currency.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-reference-currencies-auditor](../role-reference-currencies-auditor/SKILL.md)
