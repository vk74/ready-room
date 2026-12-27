---
name: role-admin-app-products-admin
description: >
  Admin Products admin skill for evi. Covers full admin scope: read, create,
  update, delete, assign-owner, import, clear-all, and AdminApp.Products settings
  governance for bots mapped to role.adminApp.productsAdmin.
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

# role-admin-app-products-admin

<!--
version: 0.29.19
Short description: Full-scope admin role skill for Admin Products.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- Documented GET /api/admin/app/products/forms (ADM_PRD-SUC-035), capabilities, OWN-ERR-400-* owner checks, and private form owner sync.
- Local card owners combine with role.adminApp.productsAdmin, productsEditor, and productsAuditor. Specialists never grant admin access.

Changes in v0.29.16:
- Rename this skill to role-admin-app-products-admin and map it to role.adminApp.productsAdmin.
- Replace adminProducts permission keys with adminApp:module:access, adminApp:products:*:all, and adminApp:settings:products:*.
- Product delete is :all only. There is no adminApp:products:delete:own grant.

Changes in v0.29.14:
- Wording: this skill is the agent counterpart of role.adminProducts.admin.

Changes in v0.28.13:
- Routes are under /api/admin/app/products and /api/admin/app/product-lines.
- Auth and file helpers point at role-basic. Monorepo fallback is ../../role-basic/scripts/role-request.sh.
- Settings section is AdminApp.Products. Quotas are AdminApp.Products.Fs.Quotas.
- Clear-all start and status require adminProducts:settings:update:all, held by role.adminProducts.admin.
- Create and update scripts accept owner flags. Option-pair scripts accept relationKind list and --max-units-count.
- Documented the products.module.enabled gate and product-line role inheritance.

Changes in v1.7.3:
- Renamed frontmatter key `last_evi_release` to `last_release` and set it to 0.26.2.

Changes in v1.7.2:
- Renamed skill directory and shared scripts from evi-* to role-*; dropped EVI_ prefix from env vars (BASE_URL, API_KEY, …).

Changes in v1.7.1:
- Renamed API key format prefix from evik_ to bkey_ in API_KEY prompt.
- Updated last_evi_release marker to 0.23.12.

Changes in v1.7.0:
- Documented catalog visibility via statusCode=active plus placement fields.
- Added catalog-section-options and bulk status/placement/card/regions/specialists
  scripts for products and product lines.
- Switched product placement contract to scalar memberLineId/catalogSectionId.
- Updated `last_evi_release` marker to 0.21.7.

Changes in v1.6.0:
- Updated list-script contracts for statusFilter-only product/line lists.
- Updated `last_evi_release` marker to 0.21.5.

Changes in v1.5.0:
- Added product-line CRUD and membership operations for evi 0.21.1.
- Updated product import guidance: translation `shortDesc` is optional when
  `name` is present.

Changes in v1.4.0:
- Updated option-pairs payloads from `isRequired` to `relationKind`
  (`optional | required | incompatible | list`) to match current backend contracts.
- Documented that `incompatible` relations are symmetric and maintained as
  mirrored reverse rows by the service.
- Clarified that pair counts exclude `incompatible` and include only
  `optional, required, and list` relations.

Changes in v1.3.1:
- Added last_evi_release frontmatter marker (skills pack sync at evi 0.20.17).

Changes in v1.3.0:
- Documented create/import success response shapes (`data.id`,
  `imported_count`, `row_results`, `errors`) and added quick-start caveats.
- Added destructive quick-start warning for `PUT /regions` and
  `PUT /linked-kb-articles` authoritative full-replace semantics.
- Added practical read caveat for option pairs on products without pairs
  (`VAL-ERR-001`) and owner-null-after-create observation.

Changes in v1.2.0:
- Added explicit payload quick starts for delete, assign-owner, create, update,
  import, and option-pair write operations.
- Documented strict field names that caused trial-and-error in testing:
  `productIds`, `newOwnerUsername`, and `productId` for update.
- Clarified translation update caveat and practical read-route parameter gotchas.

Changes in v1.1.0:
- Switched to standalone full-role model aligned with role.adminProducts.admin.
- Added full products read/write operation set to this skill.
- Kept clear-all and settings governance as admin-only flows.

Changes in v1.0.0:
- Initial Admin Products admin skill with clear-all start/status and module settings.
- Added destructive-safety guidance, polling flow, and languages.scope constraints.
- Added role-composition guidance for the full products admin bundle.
-->

Standalone Admin Products skill for bots assigned to `role.adminApp.productsAdmin`.

## Role mapping

This skill is the agent counterpart of evi role `role.adminApp.productsAdmin`.
Allowed permissions in evi:

- `adminApp:module:access`
- `adminApp:products:read:all`
- `adminApp:products:create:all`
- `adminApp:products:update:all`
- `adminApp:products:delete:all`
- `adminApp:products:change_owner:all`
- `adminApp:products:import:all`
- `adminApp:products:manage_form:all`
- `adminApp:settings:products:access`
- `adminApp:settings:products:read:all`
- `adminApp:settings:products:update:all`

Product delete is `:all` only. There is no `adminApp:products:delete:own` grant.

Check section visibility first with `role-basic/scripts/admin-app-access-get.sh` (`products.canViewSection`). Products roles are `role.adminApp.productsAdmin`, `role.adminApp.productsEditor`, and `role.adminApp.productsAuditor`, plus local card owners (`owner`, `technical_owner`, `commercial_owner`). Specialists are catalog contacts only and never grant admin access.

## Scope (full admin role)

Included methods:

- `adminApp.products.list` -> `GET /api/admin/app/products/fetch-all-products`
- `adminApp.products.get` -> `GET /api/admin/app/products/fetch`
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
- `adminApp.products.create` -> `POST /api/admin/app/products/create`
- `adminApp.products.update` -> `POST /api/admin/app/products/update`
- `adminApp.products.delete` -> `POST /api/admin/app/products/delete`
- `adminApp.products.assignOwner` -> `POST /api/admin/app/products/assign-owner`
- `adminApp.products.import` -> `POST /api/admin/app/products/import`
- `adminApp.products.bulkStatus` -> `POST /api/admin/app/products/bulk-status`
- `adminApp.products.bulkPlacement` -> `POST /api/admin/app/products/bulk-placement`
- `adminApp.products.bulkProductCard` -> `POST /api/admin/app/products/bulk-product-card`
- `adminApp.products.bulkRegions` -> `POST /api/admin/app/products/bulk-regions`
- `adminApp.products.bulkSpecialists` -> `POST /api/admin/app/products/bulk-specialists`
- `adminApp.products.productLines.list` -> `GET /api/admin/app/product-lines/fetch-all`
- `adminApp.products.productLines.get` -> `GET /api/admin/app/product-lines/fetch`
- `adminApp.products.productLines.search` -> `GET /api/admin/app/product-lines/search`
- `adminApp.products.productLines.create` -> `POST /api/admin/app/product-lines/create`
- `adminApp.products.productLines.update` -> `POST /api/admin/app/product-lines/update`
- `adminApp.products.productLines.delete` -> `POST /api/admin/app/product-lines/delete`
- `adminApp.products.productLines.assignOwner` -> `POST /api/admin/app/product-lines/assign-owner`
- `adminApp.products.productLines.bulkStatus` -> `POST /api/admin/app/product-lines/bulk-status`
- `adminApp.products.productLines.bulkPlacement` -> `POST /api/admin/app/product-lines/bulk-placement`
- `adminApp.products.regions.put` -> `PUT /api/admin/app/products/:productId/regions`
- `adminApp.products.linkedKbArticles.put` -> `PUT /api/admin/app/products/:productId/linked-kb-articles`
- `adminApp.products.optionPairs.create` -> `POST /api/admin/app/products/create-product-option-pairs`
- `adminApp.products.optionPairs.update` -> `POST /api/admin/app/products/update-product-option-pairs`
- `adminApp.products.optionPairs.delete` -> `POST /api/admin/app/products/delete-product-option-pairs`
- `adminApp.products.settings.clearAll.start` -> `POST /api/admin/app/products/clear-all/start`
- `adminApp.products.settings.clearAll.status` -> `GET /api/admin/app/products/clear-all/status/:operationId`
- `adminApp.products.settings.read` -> `GET /api/core/settings`
- `adminApp.products.settings.update` -> `POST /api/admin/settings/update` (section `AdminApp.Products`)

Explicitly excluded:

- Settings for other modules (`AdminApp.Catalog`, `KnowledgeBase`, and the rest)

`AdminApp.Products.Fs.Quotas` is in scope. There is no separate quotas script. Read it with `admin-products-settings-get.sh` and update it with `admin-products-settings-update.sh`.


## Catalog visibility

A product appears in the public catalog when:

1. `statusCode` is `active`, and
2. it has placement: either `memberLineId` (line must also be `active` and placed in an active section) **or** `catalogSectionId` (standalone in an active section).

Placement fields on create/update/bulk-placement:

- UUID value = set that placement
- `""` = clear placement
- omit = leave placement unchanged
- set at most one of `memberLineId` / `catalogSectionId` (XOR)

`showAsProductCard` controls card vs option-only display. Use `admin-products-statuses-list.sh` for valid status codes and `admin-products-catalog-section-options.sh` for section IDs.

## Permissions

| Operation | Permission |
|---|---|
| `POST /clear-all/start` and `GET /clear-all/status/:operationId` | `adminApp:settings:products:update:all` (`role.adminApp.productsAdmin` only among the products roles) |
| Settings update (`AdminApp.Products.*`) | `adminApp:settings:products:update:all` |
| Settings read (`GET /api/core/settings`) | `adminApp:settings:products:read:all` (auditor) or `adminApp:settings:products:update:all` (admin) |

`role.adminApp.productsEditor` and `role.adminApp.productsAuditor` do **not** have `adminApp:settings:products:update:all`.

## Destructive operations

**Clear-all** permanently deletes all products (snapshot taken at start), cascades FS files and KB links, and runs asynchronously via worker job `adminProducts.clear_all`.

- Requires `--confirm` CLI flag **and** `"confirm": true` in the request body
- Only one active operation at a time (`ADM_PRD-ERR-409-CLEAR-IN-PROGRESS` if another is running)
- Optional `batchSizeHint`: integer 100–50000 (default 5000 on the server)

**Settings update** changes one key at a time — not an authoritative full-section replace. Values are validated against JSON Schema in the database.

For product writes:

- `POST /delete` requires payload field `productIds` (UUID array).
- `POST /assign-owner` requires `productIds` + `newOwnerUsername`.
- `POST /update` requires `productId` (not `id`).
- `POST /create` and `POST /update` accept scalar placement: `memberLineId` or
  `catalogSectionId` (UUID set / `""` clear / omit unchanged).
- `POST /api/admin/app/product-lines/create|update` accept `catalogSectionId` the same way.
- `POST /api/admin/app/product-lines/update` treats present `memberProductIds` as
  the authoritative member set. Omitted preserves existing line members.

## Settings constraints

`GET /api/core/settings` returns `AdminApp.Products` and `AdminApp.Products.Fs.Quotas`. The permission prefix for both is `AdminApp.Products`, which maps to `adminApp:settings:products`.

`AdminApp.Products` keys: `product.card.default.section`, `product.card.visibility.owner`, `product.card.visibility.specialists`, `product.card.visibility.technical.owner`, `product.card.visibility.commercial.owner`, `product.card.visibility.tech.specs`, `product.card.visibility.long.description`, `product.roles.require.technical.owner`, `product.roles.require.commercial.owner`, `auto.link.by.catalog.number.enabled`, `auto.link.by.catalog.number.prefix.length`, `auto.link.by.catalog.number.match.on.update`, `allowed.languages`.

`AdminApp.Products.Fs.Quotas` keys: `entity.max.bytes`, `entity.max.count`, `user.per.day.max.bytes`, `module.total.storage.max.bytes`. `0` means unlimited, except `entity.max.count`.

`allowed.languages` must be a subset of `Application.RegionalSettings` `allowed.languages`. Before updating it, check scope:

```bash
bash scripts/admin-products-settings-get.sh \
  | jq '.data.settings["Application.RegionalSettings"]["languages.scope"]'
```

When `languages.scope` is `"global"`, per-module `allowed.languages` is ignored by the UI — do not update it unless scope is `"per-module"`.

## Clear-all polling flow

The UI polls every 3 seconds. Typical agent flow:

1. `admin-products-clear-all-start.sh --confirm` — save `operation_id` from response `data`
2. Loop: `admin-products-clear-all-status.sh <operation_id>` while `status` is `pending` or `running`
3. Stop on `completed` or `failed`; on `failed`, inspect `error_msg` in the status payload

## Write payload quick start

`PUT /regions` and `PUT /linked-kb-articles` are **authoritative full replace** operations. Prefer helper scripts (`admin-products-regions-set-category.sh`, `admin-products-linked-kb-add.sh`) when you need additive updates.

`POST /create` minimum payload:

```json
{
  "productCode": "PRD-NEW-001",
  "translationKey": "product.prd_new_001",
  "owner": "bot_username",
  "technicalOwner": "tech_user",
  "commercialOwner": "commercial_user",
  "translations": {
    "english": {
      "name": "New product",
      "shortDesc": "Short description"
    }
  }
}
```

Create success is `ADM_PRD-SUC-002` with `data.id`. Import success is `ADM_PRD-SUC-010` with `imported_count`, `updated_count`, `skipped_count`, `error_count`, `row_results`, and `errors`. Update needs `productId`. Delete and assign-owner need `productIds`; assign-owner also needs `newOwnerUsername`. Full examples are in the API contract.

`technicalOwner` and `commercialOwner` on product create/update are optional usernames. Product-line create/update may also send `owner`, `specialistsGroups`, and `specialistsUsers`. The create/update scripts merge the matching flags into the JSON file.

`memberProductIds` on product-line update is authoritative when present. Omit it to keep current members. Bulk status sends `productIds` plus `statusCode`. Bulk placement sends `productIds` plus `catalogSectionId` (`""` clears).

`POST /create-product-option-pairs` payload:

```json
{
  "mainProductId": "uuid",
  "pairs": [
    { "optionProductId": "uuid", "relationKind": "optional" },
    { "optionProductId": "uuid", "relationKind": "required", "unitsCount": 1, "maxUnitsCount": 4 },
    { "optionProductId": "uuid", "relationKind": "list" },
    { "optionProductId": "uuid", "relationKind": "list" },
    { "optionProductId": "uuid", "relationKind": "incompatible" }
  ]
}
```

Practical read notes:

- `GET /fetch-options`: provide `excludeProductId` in regular workflows.
- `POST /read-product-option-pairs`: `optionProductIds` is required for `records` (default) and `exists` modes.
- `POST /read-product-option-pairs`: when the main product has no option pairs, some deployments return `VAL-ERR-001` instead of an empty list.
- `relationKind` is `optional`, `required`, `incompatible`, or `list`. A request with exactly one `list` pair is `VAL-ERR-001`.
- `maxUnitsCount` is an optional positive integer. The server stores it only for `required`, and it must be greater than or equal to `unitsCount` (default 1).
- `count-product-option-pairs` counts `optional`, `required`, and `list`. It excludes `incompatible`.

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

List and fetch payloads include `capabilities` (`can_update`, `can_delete`, `can_change_owner`, `can_manage_form`). `can_change_owner` is false on line members. Owner create/assign validates an active staff principal (`OWN-ERR-400-*`). Private `product` and `product_line` custom forms inherit `owner_user_id` from the parent.

`AdminApp.Products` settings `product.roles.require.technical.owner` and `product.roles.require.commercial.owner` default to false. When either is true, product-line create/update and standalone product create/update must send that role. A missing required role is `VAL-ERR-001`.

## JWT contract

Every protected backend request uses:

```http
Authorization: Bearer <JWT>
```

JWT lifecycle is delegated to the shared auth scripts (vendored at `scripts/_lib/`). Resolution order: `REQUEST_SCRIPT` → vendored `scripts/_lib/` → `../../role-basic/scripts/`.

Environment variables (`BASE_URL`, `API_KEY`, TLS options) must be **exported**.

All JSON-body requests send `Content-Type: application/json` (scripts set this automatically).

## Script map

- `scripts/admin-products-clear-all-start.sh --confirm [--batch-size-hint N]`
- `scripts/admin-products-clear-all-status.sh <operation_id>`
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
- `scripts/admin-products-create.sh <payload.json> [--technical-owner <username>] [--commercial-owner <username>]`
- `scripts/admin-products-update.sh <payload.json> [--technical-owner <username>] [--commercial-owner <username>]`
- `scripts/admin-products-delete.sh <payload.json>`
- `scripts/admin-products-assign-owner.sh <payload.json>`
- `scripts/admin-products-import.sh <payload.json>`
- `scripts/admin-products-bulk-status.sh <payload.json>`
- `scripts/admin-products-bulk-placement.sh <payload.json>`
- `scripts/admin-products-bulk-product-card.sh <payload.json>`
- `scripts/admin-products-bulk-regions.sh <payload.json>`
- `scripts/admin-products-bulk-specialists.sh <payload.json>`
- `scripts/admin-product-lines-list.sh [--language english|russian] [--search "<text>"] [--status CODE]`
- `scripts/admin-product-lines-get.sh <line_id>`
- `scripts/admin-product-lines-search.sh <query> [--limit N] [--language english|russian]`
- `scripts/admin-product-lines-create.sh <payload.json> [--owner <username>] [--technical-owner <username>] [--commercial-owner <username>] [--specialists-groups <name,name>] [--specialists-users <username,username>]`
- `scripts/admin-product-lines-update.sh <payload.json> [--owner <username>] [--technical-owner <username>] [--commercial-owner <username>] [--specialists-groups <name,name>] [--specialists-users <username,username>]`
- `scripts/admin-product-lines-delete.sh <payload.json>`
- `scripts/admin-product-lines-assign-owner.sh <payload.json>`
- `scripts/admin-product-lines-bulk-status.sh <payload.json>`
- `scripts/admin-product-lines-bulk-placement.sh <payload.json>`
- `scripts/admin-products-regions-put.sh <product_id> <payload.json>`
- `scripts/admin-products-regions-set-category.sh <product_id> <region_id> <category_id|--clear>`
- `scripts/admin-products-linked-kb-put.sh <product_id> <payload.json>`
- `scripts/admin-products-linked-kb-add.sh <product_id> <article_id> [<article_id>...]`
- `scripts/admin-products-specialists-add.sh <product_id> <group_name> [<group_name>...]`
- `scripts/admin-products-option-pairs-create.sh <payload.json> [--max-units-count <int>]`
- `scripts/admin-products-option-pairs-update.sh <payload.json> [--max-units-count <int>]`
- `scripts/admin-products-option-pairs-delete.sh <payload.json>`
- `scripts/admin-products-settings-get.sh`
- `scripts/admin-products-settings-update.sh <payload.json>`
- `scripts/admin-products-allowed-languages-set.sh <language> [<language>...]`

## Usage examples

```bash
bash scripts/admin-products-list.sh --search "widget"
bash scripts/admin-products-create.sh ./payloads/create-product.json
bash scripts/admin-products-delete.sh ./payloads/delete-products.json
bash scripts/admin-products-import.sh ./payloads/import-batch.json
bash scripts/admin-products-assign-owner.sh ./payloads/assign-owner.json
bash scripts/admin-product-lines-list.sh --search "bundle"
bash scripts/admin-product-lines-create.sh ./payloads/create-product-line.json
bash scripts/admin-product-lines-update.sh ./payloads/update-product-line-members.json
bash scripts/admin-products-catalog-section-options.sh
bash scripts/admin-products-bulk-status.sh ./payloads/bulk-status.json
bash scripts/admin-products-bulk-placement.sh ./payloads/bulk-placement.json

bash scripts/admin-products-settings-get.sh \
  | jq '.data.settings["AdminApp.Products"]["allowed.languages"]'

bash scripts/admin-products-allowed-languages-set.sh english russian

bash scripts/admin-products-settings-update.sh ./payloads/update-setting.json

bash scripts/admin-products-clear-all-start.sh --confirm
bash scripts/admin-products-clear-all-status.sh "operation-uuid-from-start-response"
```

Example settings update payload (`update-setting.json`):

```json
{
  "sectionPath": "AdminApp.Products",
  "settingName": "allowed.languages",
  "value": ["english", "russian"]
}
```

## References

- [API contract](references/api-contract.md)
- [Auth skill](../role-basic/SKILL.md)
- [Editor skill](../role-admin-app-products-editor/SKILL.md)
