# evi API contract - Admin Products editor

<!--
version: 0.29.19
Short description: Editor-scope Admin Products endpoint contract for role-admin-app-products-editor.
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- This skill also serves a local card-role bot with no global role.adminApp.products* group. Documented capabilities, create, assign-owner, and GET /products/forms.
- Removed visibility.* from update fields. region_id examples are UUID strings. Specialists never grant admin access.

Changes in v0.29.16:
- Rename this skill to role-admin-app-products-editor and map it to role.adminApp.productsEditor.
- Replace adminProducts permission keys with adminApp:module:access and adminApp:products:*.
- Document adminApp:products:create:all and adminApp:products:manage_form:all on this role. Create scripts stay in role-admin-app-products-specialist.

Changes in v0.28.13:
- Routes are under /api/admin/app/products and /api/admin/app/product-lines.
- Auth and file helpers point at role-basic.
- Product and product-line updates document technicalOwner, commercialOwner, and specialist lists.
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
- Added editor-scope product-line list/get/search/update endpoint contracts.
- Updated import validation: `shortDesc` is optional when `name` is present.
- Declared product-line create/delete/assign-owner out of scope for this role.

Changes in v1.4.0:
- Updated option-pairs create/update payloads from `isRequired` to
  `relationKind` (`optional | required | incompatible | list`).
- Clarified `read-product-option-pairs` `records` mode response shape
  (`relationKind`, `unitsCount`) and count behavior (excludes `incompatible`).

Changes in v1.3.0:
- Added import success response data summary (`imported_count`, `row_results`,
  `errors`) used by editor/admin import clients.
- Added practical note: read-product-option-pairs can return `VAL-ERR-001`
  when main product has no pairs in some deployments.

Changes in v1.2.0:
- Added explicit payload schemas and examples for update/import and option-pair
  write endpoints.
- Documented strict update id field name (`productId`) and translation update
  caveat (language entry applied only with both `name` and `shortDesc`).
- Added practical read-route parameter notes for fetch-options and
  read-product-option-pairs modes.
- Added explicit response envelope examples (`success`, `code`, `data`) to match
  skill authoring contract requirements.

Changes in v1.1.0:
- Realigned endpoint set to role.adminProducts.editor (read:all + update:all + import:all).
- Removed create/delete/assign-owner contracts from this role.
- Added reader endpoint group because the editor skill is now standalone.

Changes in v1.0.0:
- Initial Admin Products editor API contract reference.
- Documented write endpoints, authoritative-field semantics, helper recipes, and error codes.
-->

Reference for `role-admin-app-products-editor`.

All routes are protected and require:

```http
Authorization: Bearer <JWT>
```

## Response envelope

Success:

```json
{
  "success": true,
  "code": "ADM_PRD-SUC-003",
  "data": {}
}
```

Failure:

```json
{
  "success": false,
  "code": "VAL-ERR-001"
}
```

Use `role-basic` for JWT acquisition and the shared `role-request.sh` wrapper (vendored at `scripts/_lib/`).

## Role scope

This skill maps to `role.adminApp.productsEditor`:

- `adminApp:module:access`
- `adminApp:products:read:all`
- `adminApp:products:create:all`
- `adminApp:products:update:all`
- `adminApp:products:import:all`
- `adminApp:products:manage_form:all`

It also serves any active bot with no global `role.adminApp.products*` group that holds a local card role (`owner`, `technical_owner`, `commercial_owner`) on a standalone product or on a product line. Check `products.canViewSection` with `role-basic/scripts/admin-app-access-get.sh` first. Create and import still require the global create/import grants. Specialists (`specialist` users and `product_specialists` groups) are catalog contacts only and never grant admin access.

List rows and fetch payloads include `capabilities` (`can_update`, `can_delete`, `can_change_owner`, `can_manage_form`). Read them before writing. Local `owner` has `can_update`, `can_manage_form`, and `can_change_owner` on standalone products and lines (`can_change_owner` is false on line members) and `can_delete=false`. Local `technical_owner` / `commercial_owner` have `can_update=true` and the other three flags false (they may edit custom form `answers`). `role.adminApp.productsEditor` has `can_update` and `can_manage_form` on every product/line; `can_change_owner` is true only when `IsOwner` on a standalone product or a line. When `can_change_owner` is false, omit `owner` on `POST /update`. Local denials are `403 AZN-ERR-403` without `meta.required`. A manage-form denial is `403 ADM_PRD-ERR-004` (`meta.reason = "manage_form_forbidden"`). Owner create/assign validates an active staff principal (`OWN-ERR-400-*`).

## Endpoints in scope

Read endpoints (global scope):

- `GET /api/admin/app/products/fetch-all-products`
- `GET /api/admin/app/products/fetch`
- `GET /api/admin/app/products/search`
- `GET /api/admin/app/products/fetch-options`
- `GET /api/admin/app/products/fetch-statuses`
- `GET /api/admin/app/products/forms`
- `GET /api/admin/app/products/:productId/regions`
- `GET /api/admin/app/products/:productId/linked-kb-articles`
- `POST /api/admin/app/products/read-product-option-pairs`
- `POST /api/admin/app/products/count-product-option-pairs`
- `GET /api/admin/app/products/taxable-categories/by-region/:regionId`

Write endpoints:

- `POST /api/admin/app/products/create`
- `POST /api/admin/app/products/update`
- `POST /api/admin/app/products/assign-owner`
- `POST /api/admin/app/products/import`
- `GET /api/admin/app/product-lines/fetch-all`
- `GET /api/admin/app/product-lines/fetch`
- `GET /api/admin/app/product-lines/search`
- `POST /api/admin/app/product-lines/create`
- `POST /api/admin/app/product-lines/update`
- `POST /api/admin/app/product-lines/assign-owner`
- `PUT /api/admin/app/products/:productId/regions`
- `PUT /api/admin/app/products/:productId/linked-kb-articles`
- `POST /api/admin/app/products/create-product-option-pairs`
- `POST /api/admin/app/products/update-product-option-pairs`
- `POST /api/admin/app/products/delete-product-option-pairs`

## Read endpoint notes (practical gotchas)

### `GET /api/admin/app/products/fetch-options`

- Query params mirror list plus `excludeProductId`, `statusFilter`, `language`.
- In practical usage treat `excludeProductId` as required; omitting it can fail in some deployments.

### `POST /api/admin/app/products/read-product-option-pairs`

```json
{
  "mainProductId": "uuid",
  "optionProductIds": ["uuid1", "uuid2"],
  "mode": "records"
}
```

- `mainProductId` required.
- `optionProductIds` required for `records` (default) and `exists`.
- `ids` mode works without `optionProductIds`.
- In some deployments, products with no pairs return `VAL-ERR-001` instead of empty result sets.

## Write endpoint payloads

### `POST /api/admin/app/products/create`

Requires `adminApp:products:create:all`. Required fields: `productCode`, `translationKey`, `owner`, `translations`. Optional: `technicalOwner`, `commercialOwner`, `statusCode`, `showAsProductCard`, `memberLineId` / `catalogSectionId`, `specialistsGroups`, `specialistsUsers`, `regions`, `articleIds`. Success `ADM_PRD-SUC-002` with `data.id`. Owner validation failures are `OWN-ERR-400-*`.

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
  }
}
```

### `POST /api/admin/app/products/assign-owner`

Payload: `{ "productIds": ["uuid"], "newOwnerUsername": "username" }`. Without `change_owner:all`, every matched product must be owned by the caller; the batch is denied atomically with `AZN-ERR-403` before any write. Owner validation failures are `OWN-ERR-400-*`.

### `POST /api/admin/app/products/update`

Required fields:

- `productId` (UUID, required; field name must be `productId`).

Optional fields:

- Scalars: `productCode`, `translationKey`, `owner`, `statusCode`, `showAsProductCard`, `memberLineId`, `catalogSectionId`.
- Arrays/objects: `specialistsGroups`, `translations`.
- Images: `detailImageFileId`, `thumbnailImageFileId`.
- `regions` (authoritative full replace when present; omit to preserve bindings)
- `articleIds` (authoritative full replace when present; `[]` unlinks all; omit to preserve links)

Minimal payload:

```json
{
  "productId": "uuid",
  "productCode": "PRD-EDIT-001",
  "catalogSectionId": "section-uuid",
  "showAsProductCard": true
}
```

`memberLineId` / `catalogSectionId` set placement when present (XOR). Omit both to leave placement unchanged.

Translations payload (per-language entry needs both `name` and `shortDesc`):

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

### `POST /api/admin/app/products/import`

Required fields:

- `items` (array, min 1)
- each item requires `productCode` and `translations`

Important validation behavior:

- at least one translation row per item must have `name`; `shortDesc` is
  optional for import rows. Rows without any named translation are skipped with
  `reason_code=NO_VALID_TRANSLATIONS`.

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

## Product line endpoint contracts

Product-line routes in this skill use the same product grants and local card roles as product routes. Create requires `adminApp:products:create:all`. Delete stays in `role-admin-app-products-admin`.

### `GET /api/admin/app/product-lines/fetch-all`

Query params: `language`, `searchQuery`, `statusFilter`.
Success code: `ADM_PRD-SUC-021`; data contains `{ "productLines": [...] }`.

### `GET /api/admin/app/product-lines/fetch`

Query param: `id` (required line UUID). Success code: `ADM_PRD-SUC-027`; data
contains `productLine`, `translations`, `members`, and `statuses`.

### `GET /api/admin/app/product-lines/search`

Query params: `q`, `limit`, `language`. Success code: `ADM_PRD-SUC-026`.

### `GET /api/admin/app/products/forms`

Script: `admin-products-forms-list.sh`. Success `ADM_PRD-SUC-035`. `data.global_form` is the active global product form, or `null`. `data.line_forms` lists readable product lines (`read:all`, or local `owner` / `technical_owner` / `commercial_owner`). Each line entry has `line_id`, `line_code`, `name`, `default_form_mode` (`inherit`, `none`, or `form`), `default_form_id`, and optional `form`.

### `POST /api/admin/app/product-lines/create`

Requires `adminApp:products:create:all`. Success `ADM_PRD-SUC-022`. Payload uses `lineCode`, `translations`, optional `owner`, `technicalOwner`, `commercialOwner`, `specialistsGroups`, `specialistsUsers`, `catalogSectionId`, and `memberProductIds`.

### `POST /api/admin/app/product-lines/assign-owner`

Payload: `{ "lineIds": ["line-uuid"], "newOwnerUsername": "username" }`. Success `ADM_PRD-SUC-013`. Without `change_owner:all`, every matched line must be owned by the caller; the batch is denied atomically.

### `POST /api/admin/app/product-lines/update`

Payload:

```json
{
  "lineId": "line-uuid",
  "lineCode": "LINE-001",
  "statusCode": "active",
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

Success code: `ADM_PRD-SUC-023`. `memberProductIds` is authoritative when
present; omit it to preserve current line membership.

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

### `PUT /api/admin/app/products/:productId/regions`

Alternative to `regions` on POST create/update (preferred for additive script updates).

Payload (`region_id`, `category_id` are snake_case here):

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

Payload:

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

## Authoritative vs partial semantics

| Operation | Semantics |
|---|---|
| `POST /update` — scalar fields | Partial merge (omitted fields preserve values) |
| `POST /update` — `translations` | Language entry applied only when both `name` and `shortDesc` are present |
| `POST /update` — `specialistsGroups` | Present = authoritative replace; `[]` clears all groups |
| `POST /update` — `memberLineId` / `catalogSectionId` | UUID set / `""` clear / omit unchanged (XOR) |
| `POST /product-lines/update` — `memberProductIds` | Present = authoritative replace for line members |
| `POST /update` — image file ids | Omitted = preserve; empty string = clear |
| `PUT .../regions` | Authoritative full replace |
| `PUT .../linked-kb-articles` | Authoritative full replace (`[]` unlinks all) |
| `delete-product-option-pairs` with `all: true` | Deletes all pairs for `mainProductId` |

Additional pair semantics:

- `relationKind` values are `optional`, `required`, `incompatible`, and `list`. One `list` pair in a request is `VAL-ERR-001`.
- `unitsCount` and optional positive `maxUnitsCount` are persisted only for `required`. `maxUnitsCount` must be >= `unitsCount` (default 1).
- `read-product-option-pairs` `records` mode returns `relationKind`, `unitsCount`, and `maxUnitsCount`.
- `count-product-option-pairs` counts `optional`, `required`, and `list`, and excludes `incompatible`.

Helper scripts for preserve-and-add flows:

- `admin-products-linked-kb-add.sh`
- `admin-products-regions-set-category.sh`
- `admin-products-specialists-add.sh`

## Field naming

- Request payloads: camelCase.
- Exception: `PUT /:productId/regions` items use `region_id`, `category_id`.
- Response entities: snake_case.

## Common error codes

- `AUT-ERR-401`: missing/invalid/expired JWT.
- `AZN-ERR-403`: permission denied. Local card-role denials omit `meta.required`.
- `ADM_PRD-ERR-004`: manage_form forbidden (`meta.reason = "manage_form_forbidden"`).
- `OWN-ERR-400-*`: owner is missing, inactive, not staff, a bot, or a system account.
- `USR-ERR-404`: product not found.
- `VAL-ERR-001`: validation failed (wrong body fields/types, bad UUID, missing required fields).
- `VAL-ERR-400`: missing required endpoint-specific value.
- `REQ-ERR-001`: malformed JSON body.
- `FILE-ERR-*`: FS reconcile/upload errors for image fields.
- `SYS-ERR-500`: internal error.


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

## Non-goals for this skill

`role-admin-app-products-editor` does not call product or product-line delete, clear-all, or settings routes.
