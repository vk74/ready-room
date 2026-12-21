---
name: role-reference-pricing-admin
description: >
  Creates, updates, deletes, and imports price lists and price-list items for
  bots mapped to role.reference.pricingAdmin. Use when a pricing admin bot
  must change catalog prices.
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

# role-reference-pricing-admin

<!--
version: 0.29.18
Short description: Write skill for role.reference.pricingAdmin.
File: SKILL.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial skill for role.reference.pricingAdmin. Owns the seven pricing write routes.
- Documents mixed snake_case and camelCase request bodies and region_ids tri-state semantics.
- Notes that GET /api/reference/currencies/fetchall also accepts reference:pricelists:read.
-->

Pricing write skill for bots assigned to `role.reference.pricingAdmin`.

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Role mapping

This skill is the agent counterpart of system group `role.reference.pricingAdmin`.

Permissions the group holds:

- `reference:module:access`
- `reference:pricelists:read:all`
- `reference:pricelists:create:all`
- `reference:pricelists:update:all`
- `reference:pricelists:delete:all`
- `reference:pricelist_items:read:all`
- `reference:pricelist_items:create:all`
- `reference:pricelist_items:update:all`
- `reference:pricelist_items:delete:all`
- `reference:pricelist_items:import:all`

Reads use the companion auditor skill.

Every route in this skill requires the catalog bundle: Products or Services must be enabled. When both are disabled the gate returns HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

## Role composition

- Install `role-basic` + `role-reference-pricing-auditor` + this skill.
- Optionally install `role-reference-currencies-auditor`. `GET /api/reference/currencies/fetchall` accepts `reference:currencies:read` **or** `reference:pricelists:read`, so a pricing admin can inspect currency codes without a currencies role.
- `role-basic` obtains and refreshes the JWT. Every script calls `/api/*` only through `role-request.sh`.
- Region item UUIDs: `role-basic` `scripts/reference-dictionary-items.sh` on dictionary `00000000-0000-0000-0000-000000000074`.
- Owner username: `role-basic` `scripts/core-search-users.sh`.
- Current lists, items, and item types: `role-reference-pricing-auditor`.

## Mixed request casing

Do not assume one JSON style. Copy response snake_case into a write body only on the snake_case routes.

| Route | Body casing |
|---|---|
| `POST /api/reference/pricing/pricelists/create` | snake_case: `name`, `description`, `currency_code`, `is_active`, `owner`, `region_ids` |
| `POST /api/reference/pricing/pricelists/update` | snake_case: `price_list_id`, `name`, `description`, `currency_code`, `is_active`, `owner`, `region_ids` |
| `POST /api/reference/pricing/pricelists/delete` | camelCase: `priceListIds` |
| `POST /api/reference/pricing/pricelists/:priceListId/createItem` | snake_case: `item_type`, `item_code`, `item_name`, `list_price`, `wholesale_price` |
| `POST /api/reference/pricing/pricelists/:priceListId/updateItems` | camelCase: `updates[].itemCode`, `updates[].changes.itemType`, `itemCode`, `itemName`, `listPrice`, `wholesalePrice` |
| `POST /api/reference/pricing/pricelists/:priceListId/deleteItems` | camelCase: `itemCodes` |
| `POST /api/reference/pricing/pricelists/:priceListId/importItems` | camelCase: `items[].itemCode`, `itemName`, `listPrice`, `itemType`, and `overwriteExisting` |

Success `data` still uses the handler maps: list writes return `priceList` (camelCase wrapper) whose inner fields are snake_case; item create returns `item`; delete and item batch writes return `totalDeleted` / `totalUpdated` / `totalErrors`; import returns `imported_count` / `skipped_count`.

## region_ids tri-state

On **update**, `region_ids` is a pointer:

- omitted or JSON `null` — preserve existing region bindings
- `[]` — clear every binding (`--clear-regions`)
- non-empty array — replace bindings (`--region-id`, repeatable)

On **create**, omitted/`null` and `[]` both create the list with no region bindings.

Each region UUID may belong to at most one price list (`ADM_PRC-ERR-004`). Unknown or blank ids are `ADM_PRC-ERR-009`.

`scripts/reference-pricelist-update.sh` omits `region_ids` unless `--region-id` or `--clear-regions` is passed.

## Other write rules

- Create/update `name` must be at least 2 bytes after trim (`ADM_PRC-ERR-010`). Duplicate name is `ADM_PRC-ERR-003`.
- `currency_code` is an exact 3-character lookup and must be active (`ADM_PRC-ERR-007`). The create handler does not upper-case the code.
- Create `is_active` defaults to false when omitted.
- `owner` is a username (`ADM_PRC-ERR-008` when unknown). Update `owner: ""` does not clear the stored owner, because the SQL uses `COALESCE`.
- Item create rejects a duplicate `item_code` on that list (`ADM_PRC-ERR-005`) and an inactive or unknown `item_type` (`ADM_PRC-ERR-006`). `list_price` 0 is allowed.
- Import conflict key is `(price_list_id, item_type, item_code)`. `overwriteExisting` true updates name and list price; false skips. Import does not set `wholesale_price`. A batch that imports nothing returns HTTP 422 `ADM_PRC-ERR-011`.
- `scripts/reference-pricelists-delete.sh` and `scripts/reference-pricelist-items-delete.sh` require `--confirm`.
- `scripts/reference-pricelist-items-import.sh` splits items into sequential batches of `--batch-size` (default 300, matching the UI `IMPORT_BATCH_SIZE`). It continues after `ADM_PRC-ERR-011`, stops on any other error, and prints `{batches, imported, updated, skipped, errors}`. The API folds overwrite updates into `imported_count`, so `updated` stays 0.

## Scope

- `POST /api/reference/pricing/pricelists/create`
- `POST /api/reference/pricing/pricelists/update`
- `POST /api/reference/pricing/pricelists/delete`
- `POST /api/reference/pricing/pricelists/:priceListId/createItem`
- `POST /api/reference/pricing/pricelists/:priceListId/updateItems`
- `POST /api/reference/pricing/pricelists/:priceListId/deleteItems`
- `POST /api/reference/pricing/pricelists/:priceListId/importItems`

Explicitly excluded:

- The three pricing GET routes (`role-reference-pricing-auditor`)
- Currency writes (`role-reference-currencies-admin`)

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/` when the skill is packed; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

`BASE_URL` and `API_KEY` do not have to be exported in the calling shell. `role-request.sh` loads `${AGENT_HOME:-$HOME/.agent-skills}/role.env` when they are unset. Real environment variables win over that file. Never print `API_KEY` or a JWT.

## Script map

- `scripts/reference-pricelist-create.sh --name NAME --currency-code CODE [--description TEXT] [--active true|false] [--owner USERNAME] [--region-id UUID]...`
- `scripts/reference-pricelist-create.sh --payload-file <path>` / `--payload-json <json>`
- `scripts/reference-pricelist-update.sh --id <int> [--name NAME] [--currency-code CODE] [--description TEXT] [--active true|false] [--owner USERNAME] [--region-id UUID]... [--clear-regions]`
- `scripts/reference-pricelist-update.sh --payload-file <path>` / `--payload-json <json>`
- `scripts/reference-pricelists-delete.sh --id <int> [--id <int>]... --confirm`
- `scripts/reference-pricelist-item-create.sh --price-list-id <int> --item-type TYPE --item-code CODE --item-name NAME --list-price N [--wholesale-price N]`
- `scripts/reference-pricelist-item-create.sh --price-list-id <int> --payload-file <path>` / `--payload-json <json>`
- `scripts/reference-pricelist-items-update.sh --price-list-id <int> --payload-file <path>` / `--payload-json <json>` / stdin
- `scripts/reference-pricelist-items-delete.sh --price-list-id <int> --item-code <code> [--item-code <code>]... --confirm`
- `scripts/reference-pricelist-items-import.sh --price-list-id <int> --items-file <path> [--overwrite] [--batch-size 300]`
- `scripts/reference-pricelist-items-import.sh --price-list-id <int> --payload-file <path> [--overwrite] [--batch-size 300]`

## References

- [API contract](references/api-contract.md)
- [role-reference-pricing-auditor](../role-reference-pricing-auditor/SKILL.md)
- [role-reference-currencies-auditor](../role-reference-currencies-auditor/SKILL.md)
- [role-basic](../role-basic/SKILL.md)
