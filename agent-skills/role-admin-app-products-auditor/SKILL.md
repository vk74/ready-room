---
name: role-admin-app-products-auditor
description: >
  Admin Products auditor skill for evi. Covers read-only product routes and
  read-only AdminApp.Products settings access for bots mapped to
  role.adminApp.productsAuditor. Local card roles on specific products or
  lines combine with this role; capabilities report the effective write rights.
last_release: "0.29.19"
compatibility: Requires curl, jq, and network access to the evi instance. Self-contained — auth helper scripts are vendored in scripts/_lib (set REQUEST_SCRIPT to override).
required_environment_variables:
  - name: BASE_URL
    prompt: evi instance base URL (e.g. https://evi.example.com or http://localhost:7070)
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
    prompt: Path to a PEM CA certificate for the evi endpoint
    help: Optional. Preferred over TLS_INSECURE for trusted self-hosted certs.
    required_for: custom/private CA deployments
  - name: AGENT_HOME
    prompt: Base directory for local agent cache and state
    help: Optional. Defaults to ~/.agent-skills; used by role-basic cache files.
    required_for: custom local runtime layout
---

# role-admin-app-products-auditor

<!--
version: 0.29.19
Short description: Auditor-scope Admin Products methods for AI agents.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- Documented GET /api/admin/app/products/forms (ADM_PRD-SUC-035) and capabilities on list and fetch.
- role.adminApp.productsAuditor combines with local card roles. Specialists never grant admin access. Check products.canViewSection with role-basic/scripts/admin-app-access-get.sh.

Changes in v0.29.18:
- Updated the regions permission comment in references/api-contract.md.

Changes in v0.29.16:
- Rename this skill to role-admin-app-products-auditor and map it to role.adminApp.productsAuditor.
- Replace adminProducts permission keys with adminApp:module:access, adminApp:products:*, and adminApp:settings:products:*.
- Product fetch-options, fetch-statuses, regions, and taxable-categories reads use adminApp:products:read.

Changes in v0.29.14:
- Wording: auditor-scope methods for AI agents. This skill is the agent counterpart of role.adminProducts.auditor.

Changes in v0.28.16:
- Corrected the v1.0.0 changelog line that still named the pre-0.24.6 admin products route prefix.

Changes in v0.28.13:
- Routes are under /api/admin/app/products and /api/admin/app/product-lines.
- Auth references point at role-basic. Monorepo fallback is ../../role-basic/scripts/role-request.sh.
- Settings section is AdminApp.Products. Quotas are AdminApp.Products.Fs.Quotas.
- Documented the products.module.enabled gate and product-line role inheritance.

Changes in v1.7.3:
- Renamed frontmatter key `last_evi_release` to `last_release` and set it to 0.26.2.

Changes in v1.7.2:
- Renamed skill directory and shared scripts from evi-* to role-*; dropped EVI_ prefix from env vars (BASE_URL, API_KEY, …).

Changes in v1.7.1:
- Renamed API key format prefix from evik_ to bkey_ in API_KEY prompt.
- Updated last_evi_release marker to 0.23.12.

Changes in v1.7.0:
- Documented catalog visibility fields on product reads (status + placement).
- Added catalog-section-options read script; restored admin-products-search.sh.
- Updated `last_evi_release` marker to 0.21.7.

Changes in v1.6.0:
- Updated list-script contracts for statusFilter-only product/line lists.
- Updated `last_evi_release` marker to 0.21.5.

Changes in v1.5.0:
- Added read-only product-line list/get/search operations for evi 0.21.1.
- Explicitly excluded product-line writes outside auditor permissions.

Changes in v1.4.0:
- Updated option-pairs read contract notes to `relationKind`
  (`optional | required | incompatible | list`) instead of `isRequired`.
- Clarified that pair counts exclude `incompatible` and include only
  `optional, required, and list` relations.

Changes in v1.3.1:
- Added last_evi_release frontmatter marker (skills pack sync at evi 0.20.17).

Changes in v1.3.0:
- Added read caveat for `read-product-option-pairs` on products without pairs:
  some deployments return `VAL-ERR-001` instead of empty result payloads.

Changes in v1.2.0:
- Added read-route validation notes for frequently missed required params:
  `excludeProductId` in options list and `optionProductIds` in option-pairs
  records/exists modes.
- Added payload quick-start examples for read-product-option-pairs modes.

Changes in v1.1.0:
- Renamed skill from reader to auditor to match role.adminProducts.auditor.
- Added settings read operation to match adminProducts:settings:read:all scope.
- Reworked role mapping to strict one-skill-per-role model.

Changes in v1.0.0:
- Initial read-only Admin Products reader skill.
- Added JWT contract and method list for the admin products GET/read routes. The live prefix is /api/admin/app/products.
- Added script map and role-composition guidance for reader/editor/admin bundles.
-->

Read-only Admin Products access for bots assigned to `role.adminApp.productsAuditor`.

## Role mapping

This skill is the agent counterpart of evi role `role.adminApp.productsAuditor`.
Allowed permissions in evi:

- `adminApp:module:access`
- `adminApp:products:read:all`
- `adminApp:settings:products:read:all`
- `adminApp:settings:products:access`

Check section visibility first with `role-basic/scripts/admin-app-access-get.sh` (`products.canViewSection`). `role.adminApp.productsAuditor` combines with local card roles (`owner`, `technical_owner`, `commercial_owner`) on specific products or lines. List and fetch `capabilities` (`can_update`, `can_delete`, `can_change_owner`, `can_manage_form`) reflect the effective write rights. This skill stays read-only; writes belong to the editor or admin skill. Specialists (`specialist` users and `product_specialists` groups) never grant admin access.

## Scope

Included methods:

- `adminApp.products.list` -> `GET /api/admin/app/products/fetch-all-products`
- `adminApp.products.get` -> `GET /api/admin/app/products/fetch` (`id`)
- `adminApp.products.search` -> `GET /api/admin/app/products/search`
- `adminApp.products.options.list` -> `GET /api/admin/app/products/fetch-options`
- `adminApp.products.statuses.list` -> `GET /api/admin/app/products/fetch-statuses`
- `adminApp.products.forms.list` -> `GET /api/admin/app/products/forms`
- `adminApp.products.catalogSectionOptions.list` -> `GET /api/admin/app/products/catalog-section-options`
- `adminApp.products.regions.get` -> `GET /api/admin/app/products/:productId/regions`
- `adminApp.products.linkedKbArticles.get` -> `GET /api/admin/app/products/:productId/linked-kb-articles`
- `adminApp.products.optionPairs.read` -> `POST /api/admin/app/products/read-product-option-pairs`
- `adminApp.products.optionPairs.count` -> `POST /api/admin/app/products/count-product-option-pairs`
- `adminApp.products.taxableCategories.byRegion` -> `GET /api/admin/app/products/taxable-categories/by-region/:regionId`
- `adminApp.products.productLines.list` -> `GET /api/admin/app/product-lines/fetch-all`
- `adminApp.products.productLines.get` -> `GET /api/admin/app/product-lines/fetch`
- `adminApp.products.productLines.search` -> `GET /api/admin/app/product-lines/search`
- `adminApp.products.settings.read` -> `GET /api/core/settings`

Explicitly excluded:

- Any product write route (`POST /create`, `/update`, `/delete`, `/assign-owner`, `/import`, bulk-*)
- Any product-line write route (`POST /create`, `/update`, `/delete`, `/assign-owner`, bulk-*)
- Any product `PUT` mutation route
- Option-pair write routes (`create-product-option-pairs`, `update-product-option-pairs`, `delete-product-option-pairs`)
- Clear-all routes (`POST /clear-all/start`, `GET /clear-all/status/:operationId`)
- Settings update (`POST /api/admin/settings/update`)


## Catalog visibility (read)

Product/list responses include `status_code`, `member_line_id`, `catalog_section_id`, and `show_as_product_card`. A product is catalog-visible when `status_code` is `active` and it has reachable placement (section or active line in an active section). Use `admin-products-catalog-section-options.sh` to list placement section options.

## Products module gate

`Application.System.Modules` setting `products.module.enabled` is public. Read it with `role-basic` script `core-public-settings-get.sh` (`GET /api/public/settings`, success `STG-SUC-001`). When the value is false, every `/api/admin/app/products/*` and `/api/admin/app/product-lines/*` route is rejected by `RequireProductsModuleEnabled` with HTTP 403 `ADM_PRD-ERR-403-MODULE-DISABLED`. A missing or non-boolean value is treated as enabled.

```bash
bash ../role-basic/scripts/core-public-settings-get.sh \
  | jq '.data.settings["Application.System.Modules"]["products.module.enabled"]'
```

## Product roles and line inheritance

Create and update bodies use camelCase. Product create and update accept optional `technicalOwner` and `commercialOwner` usernames next to `owner`, plus `specialistsGroups` and `specialistsUsers`. Product-line create and update accept optional `owner`, `technicalOwner`, `commercialOwner`, `specialistsGroups`, and `specialistsUsers`.

`GET /api/admin/app/products/fetch` and `GET /api/admin/app/product-lines/fetch` return those roles as camelCase `owner`, `technicalOwner`, `commercialOwner`, `specialistsGroups`, and `specialistsUsers` (usernames and group names). Stored role types are `owner`, `technical_owner`, `commercial_owner`, and `specialist`. Specialist groups use role type `product_specialists`.

A product that belongs to a line inherits `owner`, `technical_owner`, and `commercial_owner` from the line. Specialists (`specialist` users and `product_specialists` groups) are catalog contacts only and never grant admin access.

`AdminApp.Products` settings `product.roles.require.technical.owner` and `product.roles.require.commercial.owner` default to false. When either is true, product-line create/update and standalone product create/update must send that role. A missing required role is `VAL-ERR-001`.

## JWT contract

All protected requests use:

```http
Authorization: Bearer <JWT>
```

JWT is obtained and refreshed by shared auth scripts (vendored at `scripts/_lib/`; canonical copies in `role-basic`). Resolution order: `REQUEST_SCRIPT` override -> vendored `scripts/_lib` copy -> `../../role-basic/scripts/` (monorepo layout).

## Script map

- `scripts/admin-products-list.sh`
- `scripts/admin-products-get.sh <product_id>`
- `scripts/admin-products-search.sh <query> [--limit N] [--language english|russian]`
- `scripts/admin-products-options-list.sh`
- `scripts/admin-products-statuses-list.sh`
- `scripts/admin-products-forms-list.sh`
- `scripts/admin-products-catalog-section-options.sh`
- `scripts/admin-products-regions-get.sh <product_id>`
- `scripts/admin-products-linked-kb-get.sh <product_id>`
- `scripts/admin-products-option-pairs-read.sh <payload.json>`
- `scripts/admin-products-option-pairs-count.sh <payload.json>`
- `scripts/admin-products-taxable-categories-by-region.sh <region_id>`
- `scripts/admin-product-lines-list.sh [--language english|russian] [--search "<text>"] [--status CODE]`
- `scripts/admin-product-lines-get.sh <line_id>`
- `scripts/admin-product-lines-search.sh <query> [--limit N] [--language english|russian]`
- `scripts/admin-products-settings-get.sh`

## Read payload quick start

`POST /read-product-option-pairs` default (`records`) mode:

```json
{
  "mainProductId": "uuid",
  "optionProductIds": ["uuid1", "uuid2"]
}
```

`POST /read-product-option-pairs` exists mode:

```json
{
  "mainProductId": "uuid",
  "mode": "exists",
  "optionProductIds": ["uuid1", "uuid2"]
}
```

`POST /read-product-option-pairs` ids mode:

```json
{
  "mainProductId": "uuid",
  "mode": "ids"
}
```

Practical note: for `admin-products-options-list.sh`, provide `--exclude-product-id <uuid>` in normal workflows.

Additional caveat: `POST /read-product-option-pairs` may return `VAL-ERR-001` when the selected main product has no option pairs in some deployments.

In `records` mode, pair entries return `optionProductId`, `relationKind`, `unitsCount`, and `maxUnitsCount`.
`count-product-option-pairs` includes `optional`, `required`, and `list`, and excludes `incompatible`.

## References

- [API contract](references/api-contract.md)
- [Auth skill](../role-basic/SKILL.md)
