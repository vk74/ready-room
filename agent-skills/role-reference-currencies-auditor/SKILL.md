---
name: role-reference-currencies-auditor
description: >
  Lists currencies for bots mapped to role.reference.currenciesAuditor. Use
  when a currencies auditor, currencies admin, pricing bot, or a caller with
  local price-list access needs currency codes, symbols, and rounding precision.
last_release: "0.29.19"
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

# role-reference-currencies-auditor

<!--
version: 0.29.19
Short description: Read-only currencies skill for role.reference.currenciesAuditor.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- GET /api/reference/currencies/fetchall also accepts local price-list owners and active staff price analysts.

Changes in v0.29.18:
- Initial skill for role.reference.currenciesAuditor. Owns GET /api/reference/currencies/fetchall.
- Documents that fetchall accepts reference:currencies:read or reference:pricelists:read.
-->

Read-only currencies skill for bots assigned to `role.reference.currenciesAuditor`. `role.reference.currenciesAdmin` also installs this skill. Pricing bots (`role.reference.pricingAuditor` and `role.reference.pricingAdmin`) may install it as well. A bot with local price-list access — a price-list owner, or an active staff `price_analyst` assigned directly or through an active non-system group — may install it to inspect currency codes without holding a `role.reference.*` role group. That access does not include currency writes.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role mapping

This skill is the agent counterpart of system group `role.reference.currenciesAuditor`.

Permissions the group holds:

- `reference:module:access`
- `reference:currencies:read:all`

The group has no `reference:currencies:update` grant. Writes stay in `role-reference-currencies-admin`.

`GET /api/reference/currencies/fetchall` accepts `reference:currencies:read`, `reference:pricelists:read`, or local price-list access. A pricing auditor or pricing admin therefore satisfies the route gate with `reference:pricelists:read:all` and can install this skill to inspect currency codes. A price-list owner, or an active staff `price_analyst` assigned directly or through an active non-system group, also satisfies the gate without a `role.reference.*` role group. None of those grants include currency writes.

Every route in this skill requires the catalog bundle: Products or Services must be enabled. When both are disabled the gate returns HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

## Role composition

- `role-basic` obtains and refreshes the JWT. This skill calls `/api/*` only through `role-request.sh`.
- Currency writes belong to `role-reference-currencies-admin`. An admin bot installs `role-basic` + `role-reference-currencies-auditor` + `role-reference-currencies-admin`.
- A pricing bot that only needs codes installs `role-basic` + the pricing skill(s) + this skill.
- A local price-list owner, or an active staff `price_analyst` assigned directly or through an active non-system group, installs `role-basic` + this skill to inspect currency codes without a `role.reference.*` role group. This skill still does not include currency writes.

## Scope

- `reference.currencies.list` -> `GET /api/reference/currencies/fetchall` (`activeOnly=true` when `--active-only`)

Explicitly excluded:

- `POST /api/reference/currencies/update` (`role-reference-currencies-admin`)
- Price-list CRUD (`role-reference-pricing-*`)

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/` when the skill is packed; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

`BASE_URL` and `API_KEY` do not have to be exported in the calling shell. `role-request.sh` loads `${AGENT_HOME:-$HOME/.agent-skills}/role.env` when they are unset. Real environment variables win over that file. Never print `API_KEY` or a JWT.

## Script map

- `scripts/reference-currencies-list.sh [--active-only]`

`data.currencies` rows are snake_case: `code`, `name`, `symbol`, `active`, `rounding_precision`. The list is ordered by `code`. `--active-only` sends `activeOnly=true`.

Price-list create and update look up `currency_code` with an exact match and require the currency to be active. Prefer `--active-only` before creating a price list.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
