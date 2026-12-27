# evi API contract - Admin Products admin

<!--
version: 0.29.19
Short description: Full admin-role endpoint contract for role-admin-app-products-admin.
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- Documented GET /api/admin/app/products/forms (ADM_PRD-SUC-035), capabilities, OWN-ERR-400-* owner checks, and private form owner sync.
- region_id examples are UUID strings. Removed obsolete productType. Specialists never grant admin access.

Changes in v0.29.16:
- Rename this skill to role-admin-app-products-admin and map it to role.adminApp.productsAdmin.
- Replace adminProducts permission keys with adminApp:module:access, adminApp:products:*:all, and adminApp:settings:products:*.
- Product delete is :all only. There is no adminApp:products:delete:own grant.
- Product-line CRUD routes name adminApp:products permissions only.

Changes in v0.28.13:
- Routes are under /api/admin/app/products and /api/admin/app/product-lines.
- Auth and file helpers point at role-basic.
- Settings section is AdminApp.Products. Quotas are AdminApp.Products.Fs.Quotas.
- Clear-all start and status require adminProducts:settings:update:all on role.adminProducts.admin.
- relationKind includes list. Pair bodies accept optional maxUnitsCount.
- Documented the products.module.enabled gate and product-line role inheritance.

Changes in v1.8.1:
- Renamed skill/script references evi-* → role-*; env var examples dropped the EVI_ prefix.

Changes in v1.8.0:
- Documented catalog visibility (statusCode=active + placement) and scalar
  memberLineId/catalogSectionId / showAsProductCard contracts.
- Added catalog-section-options and bulk status/placement/card/regions/specialists
  endpoint contracts for products and product lines.

Changes in v1.7.0:
- Documented optional `regions` and `articleIds` on POST create/update for unified
  product editor save; PUT sub-resources remain available for scripts.

Changes in v1.6.0:
- Updated products and product-lines list contracts for statusFilter-only listing.

Changes in v1.5.0:
- Added product-line CRUD/search/assign-owner endpoint contracts.
- Updated product import validation: translation `shortDesc` is optional when
  `name` is present.

Changes in v1.4.0:
- Updated option-pairs create/update payloads to use `relationKind`
  (`optional | required | incompatible | list`) instead of `isRequired`.
- Clarified read `records` shape (`relationKind`, `unitsCount`) and that
  `count-product-option-pairs` excludes `incompatible` relations.

Changes in v1.3.0:
- Added create/import success response data shapes (`data.id`, import counters,
  `row_results`, `errors`) used by tested clients.
- Added practical note about option-pairs read on products without pairs
  (`VAL-ERR-001` in some deployments).
- Added create caveat for `productType` validation and owner-null observation.

Changes in v1.2.0:
- Added explicit payload contracts for admin write endpoints that previously
  required guessing (`delete`, `assign-owner`, `update`, `import`, option pairs).
- Added create/update/import payload examples and translation behavior notes
  for parity with specialist/editor contracts.
- Added practical read-route parameter notes (`excludeProductId`,
  `optionProductIds` requirements by mode).

Changes in v1.1.0:
- Expanded contract from admin-only settings/clear-all to full role.adminProducts.admin scope.
- Added products read/write endpoint groups covered by this standalone skill.
- Kept clear-all and settings sections as privileged admin operations.

Changes in v1.0.0:
- Initial Admin Products admin API contract reference.
- Added clear-all start/status, settings read/update, permissions, and polling notes.
-->

Reference for `role-admin-app-products-admin`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

## Response envelope

Success:

```json
{
  "success": true,
  "code": "ADM_PRD-SUC-019",
  "data": {}
}
```

Failure:

```json
{
  "success": false,
  "code": "AZN-ERR-403"
}
```

## Permissions

This skill maps to `role.adminApp.productsAdmin`. Product grants are `:all` only. There is no `adminApp:products:delete:own` grant.

Effective scope includes:

- `adminApp:module:access`
- full product read (`adminApp:products:read:all`)
- full product writes (`adminApp:products:create:all`, `adminApp:products:update:all`, `adminApp:products:delete:all`, `adminApp:products:import:all`)
- full owner changes (`adminApp:products:change_owner:all`)
- product form management (`adminApp:products:manage_form:all`)
- settings read/update (`adminApp:settings:products:read:all`, `adminApp:settings:products:update:all`, `adminApp:settings:products:access`)

Check `products.canViewSection` with `role-basic/scripts/admin-app-access-get.sh`. Products roles are `role.adminApp.productsAdmin`, `role.adminApp.productsEditor`, and `role.adminApp.productsAuditor`, plus local card owners (`owner`, `technical_owner`, `commercial_owner`). Specialists are catalog contacts only and never grant admin access. List and fetch payloads include `capabilities` (`can_update`, `can_delete`, `can_change_owner`, `can_manage_form`); `can_change_owner` is false on line members. Owner create/assign validates an active staff principal (`OWN-ERR-400-*`). Private `product` and `product_line` custom forms inherit `owner_user_id` from the parent.

## Product endpoints in this skill

Read endpoints:

- `GET /api/admin/app/products/fetch-all-products`
- `GET /api/admin/app/products/fetch`
- `GET /api/admin/app/products/fetch-options`
- `GET /api/admin/app/products/fetch-statuses`
- `GET /api/admin/app/products/forms`
- `GET /api/admin/app/products/catalog-section-options`
- `GET /api/admin/app/products/:productId/regions`
- `GET /api/admin/app/products/:productId/linked-kb-articles`
- `POST /api/admin/app/products/read-product-option-pairs`
- `POST /api/admin/app/products/count-product-option-pairs`
- `GET /api/admin/app/products/taxable-categories/by-region/:regionId`

Write endpoints:

- `POST /api/admin/app/products/create`
- `POST /api/admin/app/products/update`
- `POST /api/admin/app/products/delete`
- `POST /api/admin/app/products/assign-owner`
- `POST /api/admin/app/products/import`
- `POST /api/admin/app/products/bulk-status`
- `POST /api/admin/app/products/bulk-placement`
- `POST /api/admin/app/products/bulk-product-card`
- `POST /api/admin/app/products/bulk-regions`
- `POST /api/admin/app/products/bulk-specialists`
- `GET /api/admin/app/product-lines/fetch-all`
- `GET /api/admin/app/product-lines/fetch`
- `GET /api/admin/app/product-lines/search`
- `POST /api/admin/app/product-lines/create`
- `POST /api/admin/app/product-lines/update`
- `POST /api/admin/app/product-lines/delete`
- `POST /api/admin/app/product-lines/assign-owner`
- `POST /api/admin/app/product-lines/bulk-status`
- `POST /api/admin/app/product-lines/bulk-placement`
- `PUT /api/admin/app/products/:productId/regions`
- `PUT /api/admin/app/products/:productId/linked-kb-articles`
- `POST /api/admin/app/products/create-product-option-pairs`
- `POST /api/admin/app/products/update-product-option-pairs`
- `POST /api/admin/app/products/delete-product-option-pairs`

## Product payload contracts

### `POST /api/admin/app/products/create`

Required fields:

- `productCode`
- `translationKey`
- `owner`
- `translations` (object keyed by language; at least one valid language with both `name` and `shortDesc`)
- Optional: `memberLineId` / `catalogSectionId` (scalar placement; UUID set / `""` clear / omit unchanged)
- Optional: `statusCode`, `showAsProductCard`
- Optional: `regions` (array of `{ region_id, category_id }`; authoritative full replace; rows with `category_id: null` are skipped)
- Optional: `articleIds` (array of KB article UUIDs; authoritative full replace)

Minimal payload:

```json
{
  "productCode": "PRD-NEW-001",
  "translationKey": "product.prd_new_001",
  "owner": "bot_username",
  "translations": {
    "english": {
      "name": "New product",
      "shortDesc": "Short description"
    }
  },
  "catalogSectionId": "section-uuid",
  "showAsProductCard": true
}
```

Success response:

```json
{
  "success": true,
  "code": "ADM_PRD-SUC-002",
  "data": {
    "id": "uuid",
    "productCode": "PRD-NEW-001",
    "translationKey": "product.prd_new_001"
  }
}
```

Practical note: in some runs, follow-up reads still show `owner: null` right after create despite `owner` in payload.

### `POST /api/admin/app/products/update`

Required fields:

- `productId` (UUID, required; not `id`)
- Optional: `memberLineId` / `catalogSectionId` (scalar placement; UUID set / `""` clear / omit unchanged)
- Optional: `statusCode`, `showAsProductCard`
- Optional: `regions` (authoritative full replace when present; omit to preserve bindings)
- Optional: `articleIds` (authoritative full replace when present; `[]` unlinks all; omit to preserve links)

Minimal payload:

```json
{
  "productId": "uuid",
  "productCode": "PRD-NEW-001-UPDATED",
  "memberLineId": "line-uuid",
  "statusCode": "active"
}
```

`memberLineId` / `catalogSectionId` set placement when present (XOR). Omit both to leave placement unchanged.

Translation update payload:

```json
{
  "productId": "uuid",
  "translations": {
    "english": {
      "name": "Updated name",
      "shortDesc": "Updated short description",
      "longDesc": "Updated long description"
    }
  }
}
```

Note: translation language entry is applied only when both `name` and `shortDesc` are present.

### `POST /api/admin/app/products/delete`

Required fields:

- `productIds` (array of UUIDs)

Payload:

```json
{
  "productIds": ["uuid1", "uuid2"]
}
```

Success response summary (`data`):

```json
{
  "imported_count": 1,
  "updated_count": 0,
  "skipped_count": 0,
  "error_count": 0,
  "row_results": [
    {
      "row": 1,
      "product_code": "PRD-IMPORT-001",
      "status": "created"
    }
  ],
  "errors": []
}
```

Success data includes `deletedProducts`, `errors`, `totalRequested`, `totalDeleted`, `totalErrors`.

### `POST /api/admin/app/products/assign-owner`

Required fields:

- `productIds` (array of UUIDs)
- `newOwnerUsername` (username)

Payload:

```json
{
  "productIds": ["uuid1", "uuid2"],
  "newOwnerUsername": "username"
}
```

Success data includes `updatedProducts`, `errors`, `totalRequested`, `totalUpdated`, `totalErrors`. Owner validation failures are `OWN-ERR-400-*`. Without `change_owner:all`, every matched product must be owned by the caller; the batch is denied atomically.

### `GET /api/admin/app/products/forms`

Script: `admin-products-forms-list.sh`. Success `ADM_PRD-SUC-035`. `data.global_form` is the active global product form, or `null`. `data.line_forms` lists readable product lines. Each entry has `line_id`, `line_code`, `name`, `default_form_mode`, `default_form_id`, and optional `form`.

### `POST /api/admin/app/products/import`

Required fields:

- `items` (array, min 1)
- item requires `productCode` and `translations`

Validation note:

- each imported row must include at least one translation with `name`.
  `shortDesc` is optional for import rows; rows without any named translation
  are skipped with `reason_code=NO_VALID_TRANSLATIONS`.

Payload:

```json
{
  "overwriteExisting": false,
  "items": [
    {
      "productCode": "PRD-IMPORT-001",
      "translationKey": "product.prd_import_001",
      "statusCode": "draft",
      "owner": "bot_username",
      "specialistsGroups": ["product_specialists"],
      "translations": {
        "english": {
          "name": "Imported product",
          "shortDesc": "Optional short description"
        }
      }
    }
  ]
}
```

## Product line payload contracts

Product-line CRUD routes require `adminApp:products:*` permissions.
Request payloads are camelCase; response entities are mostly snake_case.

### `GET /api/admin/app/product-lines/fetch-all`

Query params:

- `language` (default `english`)
- `searchQuery`
- `statusFilter`

Success code: `ADM_PRD-SUC-021`.

`data` shape:

```json
{
  "productLines": [
    {
      "line_id": "uuid",
      "line_code": "LINE-001",
      "status_code": "active",
      "catalog_section_id": "section-uuid",
      "order": 0,
      "name": "Line name",
      "owner": "username",
      "members_count": 2
    }
  ]
}
```

### `GET /api/admin/app/product-lines/fetch`

Query param:

- `id` (required product-line UUID)

Success code: `ADM_PRD-SUC-027`.

`data` contains `productLine`, `translations`, `members`, and `statuses`.

### `GET /api/admin/app/product-lines/search`

Query params:

- `q`
- `limit` (default 20, max 100)
- `language` (default `english`)

Success code: `ADM_PRD-SUC-026`.

### `POST /api/admin/app/product-lines/create`

Payload:

```json
{
  "lineCode": "LINE-001",
  "statusCode": "draft",
  "catalogSectionId": "section-uuid",
  "order": 0,
  "translations": {
    "english": {
      "name": "Product line",
      "shortDesc": "Grouped products",
      "longDesc": "Optional long description"
    }
  },
  "memberProductIds": ["product-uuid-1", "product-uuid-2"]
}
```

Success code: `ADM_PRD-SUC-022`; success data contains `id` and optional
`lineCode`.

### `POST /api/admin/app/product-lines/update`

Payload:

```json
{
  "lineId": "line-uuid",
  "lineCode": "LINE-001",
  "statusCode": "active",
  "catalogSectionId": "section-uuid",
  "order": 1,
  "translations": {
    "english": {
      "name": "Updated line",
      "shortDesc": "Updated summary"
    }
  },
  "memberProductIds": ["product-uuid-1", "product-uuid-2"]
}
```

Success code: `ADM_PRD-SUC-023`.

`memberProductIds` is authoritative when present: products not listed are
removed from the line.
Omit the field to preserve line membership.

### `POST /api/admin/app/product-lines/delete`

Payload:

```json
{
  "lineIds": ["line-uuid-1", "line-uuid-2"]
}
```

Success code: `ADM_PRD-SUC-024`; success data includes `deletedLines`,
`errors`, `totalRequested`, `totalDeleted`, and `totalErrors`.

### `POST /api/admin/app/product-lines/assign-owner`

Payload:

```json
{
  "lineIds": ["line-uuid"],
  "newOwnerUsername": "username"
}
```

Success code: `ADM_PRD-SUC-013`; success data includes `updatedLines`,
`errors`, `totalRequested`, `totalUpdated`, and `totalErrors`.

### `PUT /api/admin/app/products/:productId/regions`

Alternative to `regions` on POST create/update (preferred for additive script updates).

```json
{
  "regions": [
    { "region_id": "11111111-1111-4111-8111-111111111111", "category_id": 2 },
    { "region_id": "22222222-2222-4222-8222-222222222222", "category_id": null }
  ]
}
```

### `PUT /api/admin/app/products/:productId/linked-kb-articles`

Alternative to `articleIds` on POST create/update (preferred for additive script updates).

```json
{
  "articleIds": ["uuid1", "uuid2"]
}
```

### `POST /api/admin/app/products/create-product-option-pairs`

```json
{
  "mainProductId": "uuid",
  "pairs": [
    { "optionProductId": "uuid", "relationKind": "optional" },
    { "optionProductId": "uuid", "relationKind": "required", "unitsCount": 1 },
    { "optionProductId": "uuid", "relationKind": "incompatible" }
  ]
}
```

### `POST /api/admin/app/products/update-product-option-pairs`

```json
{
  "mainProductId": "uuid",
  "pairs": [
    { "optionProductId": "uuid", "relationKind": "required", "unitsCount": 2 }
  ]
}
```

### `POST /api/admin/app/products/delete-product-option-pairs`

Delete all:

```json
{
  "mainProductId": "uuid",
  "all": true
}
```

Delete selected:

```json
{
  "mainProductId": "uuid",
  "all": false,
  "selectedOptionIds": ["uuid1", "uuid2"]
}
```

## Read endpoint notes (practical gotchas)

- `GET /api/admin/app/products/fetch-options`: provide `excludeProductId` in regular workflows.
- `POST /api/admin/app/products/read-product-option-pairs`: `optionProductIds` is required for `records` (default) and `exists`; not required for `ids`.
- `POST /api/admin/app/products/read-product-option-pairs`: if main product has no pairs, some deployments return `VAL-ERR-001`.
- `POST /api/admin/app/products/read-product-option-pairs` (`records` mode): each pair contains `optionProductId`, `relationKind`, `unitsCount`, and `maxUnitsCount`.
- `relationKind` is `optional`, `required`, `incompatible`, or `list`. One `list` pair in a request is `VAL-ERR-001`. `maxUnitsCount` is stored only for `required` and must be >= `unitsCount` (default 1).
- `POST /api/admin/app/products/count-product-option-pairs`: counts `optional`, `required`, and `list`. It excludes `incompatible`.

## Product semantics summary

- Request payloads are camelCase, except regions items (`region_id`, `category_id`).
- Response entities are snake_case (pagination blocks may remain camelCase).
- `POST /update` is partial for scalar fields.
- `POST /update` `specialistsGroups` is authoritative replace when present.
- `POST /update` `memberLineId` / `catalogSectionId` update placement when present.
- Regions/linked-kb `PUT` endpoints are authoritative full replace.


## Catalog visibility and placement

A product is catalog-visible when `statusCode`/`status_code` is `active` and it has reachable placement:

- standalone: `catalogSectionId` / `catalog_section_id` points at an active section, or
- line member: `memberLineId` / `member_line_id` points at an active line that is itself placed in an active section.

Placement write semantics (create/update/bulk-placement): UUID = set, `""` = clear, omit = unchanged. Set at most one of `memberLineId` / `catalogSectionId`. `showAsProductCard` / `show_as_product_card` controls card vs option-only display.

### `GET /api/admin/app/products/catalog-section-options`

- Success code: `ADM_PRD-SUC-029`
- `data`: array of `{ "section_id", "name", "status" }`

### `POST /api/admin/app/products/bulk-status`

```json
{
  "productIds": ["uuid-1", "uuid-2"],
  "statusCode": "active"
}
```

Success code: `ADM_PRD-SUC-030`. `data` includes `updatedProducts`, `errors`, `totalRequested`, `totalUpdated`, `totalErrors`.

### `POST /api/admin/app/products/bulk-placement`

```json
{
  "productIds": ["uuid-1", "uuid-2"],
  "catalogSectionId": "section-uuid"
}
```

Or `"memberLineId": "line-uuid"`, or `""` on either field to clear. Requires a placement change (not both omitted).

### `POST /api/admin/app/products/bulk-product-card`

```json
{
  "productIds": ["uuid-1", "uuid-2"],
  "showAsProductCard": true
}
```

### `POST /api/admin/app/products/bulk-regions`

```json
{
  "productIds": ["uuid-1", "uuid-2"],
  "regions": [
    { "region_id": "11111111-1111-4111-8111-111111111111", "category_id": 2 }
  ]
}
```

### `POST /api/admin/app/products/bulk-specialists`

```json
{
  "productIds": ["uuid-1", "uuid-2"],
  "specialistsGroups": ["group_name"],
  "specialistsUsers": [],
  "mode": "replace"
}
```

`mode` is `replace` or `add`.

### `POST /api/admin/app/product-lines/bulk-status`

```json
{
  "lineIds": ["line-uuid"],
  "statusCode": "active"
}
```

### `POST /api/admin/app/product-lines/bulk-placement`

```json
{
  "lineIds": ["line-uuid"],
  "catalogSectionId": "section-uuid"
}
```

## Clear-all endpoints

### `POST /api/admin/app/products/clear-all/start`

- Purpose: enqueue async worker job to delete all products (snapshot-based batching)
- Permission: `adminApp:settings:products:update:all`
- Success code: `ADM_PRD-SUC-019`
- Request body (JSON, camelCase):

```json
{
  "confirm": true,
  "batchSizeHint": 5000
}
```

- `confirm` must be `true` (required).
- `batchSizeHint` optional: integer 100–50000; server default 5000.
- `data` shape on success:

```json
{
  "operation_id": "uuid",
  "status": "pending",
  "snapshot_started_at": "2026-06-11T12:00:00Z",
  "batch_size": 5000
}
```

- Only one active operation allowed; concurrent start returns HTTP 409 with `ADM_PRD-ERR-409-CLEAR-IN-PROGRESS`.

Worker job type: `adminProducts.clear_all`. Deletes products in batches, schedules FS cleanup, removes KB article links.

### `GET /api/admin/app/products/clear-all/status/:operationId`

- Purpose: poll async clear-all progress.
- Permission: `adminApp:settings:products:update:all`.
- Success code: `ADM_PRD-SUC-020`.
- Path param: `operationId` (UUID from start response).
- `data` shape:

```json
{
  "operation_id": "uuid",
  "status": "running",
  "snapshot_started_at": "2026-06-11T12:00:00Z",
  "batch_size": 5000,
  "total_candidates": 1200,
  "processed_count": 600,
  "deleted_count": 598,
  "failed_count": 2,
  "last_cursor_product_id": "uuid",
  "error_msg": null,
  "started_at": "2026-06-11T12:00:01Z",
  "finished_at": null,
  "created_at": "2026-06-11T12:00:00Z",
  "updated_at": "2026-06-11T12:00:05Z",
  "progress_percent": 50.0
}
```

- Status values: `pending` -> `running` -> `completed` or `failed`.
- Poll every approximately 3 seconds until terminal state.

### Clear-all error codes

- `ADM_PRD-ERR-409-CLEAR-IN-PROGRESS`: another operation is active.
- `ADM_PRD-ERR-404-CLEAR-OPERATION`: unknown `operationId`.
- `VAL-ERR-001`: invalid input (`confirm`, UUID, `batchSizeHint`).
- `REQ-ERR-001`: malformed JSON body.
- `AZN-ERR-403`: caller lacks `adminApp:settings:products:update:all`.

## Settings endpoints

### `GET /api/core/settings`

- Purpose: fetch standard (non-confidential) app settings as nested map.
- Permission: section-based read via `RequireSettingsPermission("read")`.
- Success code: `STG-SUC-002`.
- Typical extraction:

```bash
jq '.data.settings["AdminApp.Products"]'
jq '.data.settings["AdminApp.Products.Fs.Quotas"]'
```

`AdminApp.Products` keys include `allowed.languages`, `product.card.visibility.*`, `product.card.visibility.technical.owner`, `product.card.visibility.commercial.owner`, `product.roles.require.technical.owner`, `product.roles.require.commercial.owner`, and `auto.link.by.catalog.number.*`.

`AdminApp.Products.Fs.Quotas` keys are `entity.max.bytes`, `entity.max.count`, `user.per.day.max.bytes`, and `module.total.storage.max.bytes`. Both sections use permission prefix `adminApp:settings:products`. When `Application.System.Modules` `products.module.enabled` is false, product and product-line routes return `ADM_PRD-ERR-403-MODULE-DISABLED`. Settings routes are not behind that gate.

### `POST /api/admin/settings/update`

- Purpose: update one app setting by section path and name.
- Permission: `{sectionBase}:settings:update:all` (`AdminApp.Products` -> `adminApp:settings:products:update:all`).
- Success code: `ADM_STG-SUC-001`.
- Payload:

```json
{
  "sectionPath": "AdminApp.Products",
  "settingName": "allowed.languages",
  "value": ["english", "russian"]
}
```

### Settings error codes

- `ADM_STG-ERR-001`: value failed JSON Schema validation.
- `ADM_STG-ERR-002`: setting not found.
- `VAL-ERR-400`: missing `sectionPath` or `settingName`.
- `AZN-ERR-403`: caller lacks update permission for the section.

## Non-goals for this skill

`role-admin-app-products-admin` is intentionally broad for the adminApp productsAdmin role, but it still does not include routes from other modules (`adminCatalog`, `adminPricing`, `kb`, etc.).
