---
name: role-admin-app-products-specialist
description: >
  Admin Products specialist skill for evi. Covers specialist-scope read-own,
  create, update-own, and assign-owner-own operations for bots mapped to
  role.adminApp.productsSpecialist.
last_release: "0.29.16"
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

# role-admin-app-products-specialist

<!--
version: 0.29.16
Short description: Specialist role skill for Admin Products own-scope operations.
File: SKILL.md
Last release: 0.29.16

Changes in v0.29.16:
- Rename this skill to role-admin-app-products-specialist and map it to role.adminApp.productsSpecialist.
- Replace adminProducts permission keys with adminApp:module:access and adminApp:products:*.
- Document adminApp:products:manage_form:own on this role.

Changes in v0.29.14:
- Wording: this skill is the agent counterpart of role.adminProducts.specialist.

Changes in v0.28.13:
- Routes are under /api/admin/app/products and /api/admin/app/product-lines.
- Auth and file helpers point at role-basic. Monorepo fallback is ../../role-basic/scripts/role-request.sh.
- Create and update scripts accept technical and commercial owner flags. Product-line scripts accept owner and specialist flags.
- Option-pair scripts accept relationKind list and optional --max-units-count.
- Documented the products.module.enabled gate and product-line role inheritance.

Changes in v1.6.3:
- Renamed frontmatter key `last_evi_release` to `last_release` and set it to 0.26.2.

Changes in v1.6.2:
- Renamed skill directory and shared scripts from evi-* to role-*; dropped EVI_ prefix from env vars (BASE_URL, API_KEY, …).

Changes in v1.6.1:
- Renamed API key format prefix from evik_ to bkey_ in API_KEY prompt.
- Updated last_evi_release marker to 0.23.12.

Changes in v1.6.0:
- Documented catalog visibility via statusCode=active plus placement fields.
- Added catalog-section-options and bulk status/placement/card/regions/specialists
  scripts (backend enforces :own scope).
- Switched product placement contract to scalar memberLineId/catalogSectionId.
- Updated `last_evi_release` marker to 0.21.7.

Changes in v1.5.0:
- Updated list-script contracts for statusFilter-only product/line lists.
- Updated `last_evi_release` marker to 0.21.5.

Changes in v1.4.0:
- Added specialist-scope product-line list/get/search/create/update/assign-owner
  operations for evi 0.21.1.
- Explicitly excluded product-line delete outside specialist permissions.

Changes in v1.3.0:
- Updated option-pairs payload examples to `relationKind`
  (`optional | required | incompatible | list`) replacing `isRequired`.
- Clarified pair semantics: `incompatible` is symmetric and pair count excludes
  `incompatible` relations.

Changes in v1.2.1:
- Added last_evi_release frontmatter marker (skills pack sync at evi 0.20.17).

Changes in v1.2.0:
- Added create payload/response caveats from retest:
  `productType` validation requirement (tested env), create response ID in
  `.data.id`, and owner-null-after-create observation.
- Added quick-start warning that `PUT /regions` and `PUT /linked-kb-articles`
  are authoritative full-replace operations.
- Added option-pairs no-records caveat (`VAL-ERR-001` on some deployments).

Changes in v1.1.0:
- Added explicit write-payload quick starts for create/update/assign-owner and
  option-pair operations.
- Documented required/critical field names to avoid trial-and-error:
  `productId` (update), `newOwnerUsername`, and object-shaped `translations`.
- Clarified translation behavior differences between create/import and update.

Changes in v1.0.0:
- Initial standalone specialist skill aligned with role.adminProducts.specialist.
- Included read-own routes plus create/update/assign-owner own-scope mutations.
- Excluded import/delete/settings/clear-all to match specialist permissions.
-->

Standalone Admin Products skill for bots assigned to `role.adminApp.productsSpecialist`.

## Role mapping

This skill is the agent counterpart of evi role `role.adminApp.productsSpecialist`.
Allowed permissions in evi:

- `adminApp:module:access`
- `adminApp:products:create:all`
- `adminApp:products:read:own`
- `adminApp:products:update:own`
- `adminApp:products:change_owner:own`
- `adminApp:products:manage_form:own`

`adminApp:products:manage_form:own` is granted. This skill has no product-form scripts.

## Scope

Included methods:

- `adminApp.products.list` -> `GET /api/admin/app/products/fetch-all-products` (own-filtered by backend)
- `adminApp.products.get` -> `GET /api/admin/app/products/fetch` (`id`)
- `adminApp.products.search` -> `GET /api/admin/app/products/search`
- `adminApp.products.options.list` -> `GET /api/admin/app/products/fetch-options`
- `adminApp.products.statuses.list` -> `GET /api/admin/app/products/fetch-statuses`
- `adminApp.products.catalogSectionOptions.list` -> `GET /api/admin/app/products/catalog-section-options`
- `adminApp.products.regions.get` -> `GET /api/admin/app/products/:productId/regions`
- `adminApp.products.linkedKbArticles.get` -> `GET /api/admin/app/products/:productId/linked-kb-articles`
- `adminApp.products.optionPairs.read` -> `POST /api/admin/app/products/read-product-option-pairs`
- `adminApp.products.optionPairs.count` -> `POST /api/admin/app/products/count-product-option-pairs`
- `adminApp.products.taxableCategories.byRegion` -> `GET /api/admin/app/products/taxable-categories/by-region/:regionId`
- `adminApp.products.create` -> `POST /api/admin/app/products/create`
- `adminApp.products.update` -> `POST /api/admin/app/products/update`
- `adminApp.products.assignOwner` -> `POST /api/admin/app/products/assign-owner`
- `adminApp.products.bulkStatus` -> `POST /api/admin/app/products/bulk-status` (own-scoped)
- `adminApp.products.bulkPlacement` -> `POST /api/admin/app/products/bulk-placement` (own-scoped)
- `adminApp.products.bulkProductCard` -> `POST /api/admin/app/products/bulk-product-card` (own-scoped)
- `adminApp.products.bulkRegions` -> `POST /api/admin/app/products/bulk-regions` (own-scoped)
- `adminApp.products.bulkSpecialists` -> `POST /api/admin/app/products/bulk-specialists` (own-scoped)
- `adminApp.products.productLines.list` -> `GET /api/admin/app/product-lines/fetch-all` (own-filtered by backend)
- `adminApp.products.productLines.get` -> `GET /api/admin/app/product-lines/fetch`
- `adminApp.products.productLines.search` -> `GET /api/admin/app/product-lines/search`
- `adminApp.products.productLines.create` -> `POST /api/admin/app/product-lines/create`
- `adminApp.products.productLines.update` -> `POST /api/admin/app/product-lines/update`
- `adminApp.products.productLines.assignOwner` -> `POST /api/admin/app/product-lines/assign-owner`
- `adminApp.products.productLines.bulkStatus` -> `POST /api/admin/app/product-lines/bulk-status` (own-scoped)
- `adminApp.products.productLines.bulkPlacement` -> `POST /api/admin/app/product-lines/bulk-placement` (own-scoped)
- `adminApp.products.regions.put` -> `PUT /api/admin/app/products/:productId/regions`
- `adminApp.products.linkedKbArticles.put` -> `PUT /api/admin/app/products/:productId/linked-kb-articles`
- `adminApp.products.optionPairs.create` -> `POST /api/admin/app/products/create-product-option-pairs`
- `adminApp.products.optionPairs.update` -> `POST /api/admin/app/products/update-product-option-pairs`
- `adminApp.products.optionPairs.delete` -> `POST /api/admin/app/products/delete-product-option-pairs`

Explicitly excluded:

- `POST /api/admin/app/products/import`
- `POST /api/admin/app/products/delete`
- `POST /api/admin/app/product-lines/delete`
- Clear-all routes (`POST /clear-all/start`, `GET /clear-all/status/:operationId`)
- Any settings routes (`GET /api/core/settings`, `POST /api/admin/settings/update`)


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

## Destructive-safety

Agents often send partial payloads. Know these semantics before calling write scripts:

| Field / route | Semantics |
|---|---|
| `POST /update` — most fields | **Partial merge**: omitted = preserve current value |
| `POST /update` — `translations` | **Language entry updates only when both `name` and `shortDesc` are provided**. Sending only one field (for example only `name`) is ignored by backend update logic. |
| `POST /update` — `specialistsGroups` | **Present = authoritative replace**; `[]` clears all groups. Use `admin-products-specialists-add.sh` to add without dropping existing groups. |
| `POST /create` / `POST /update` — `memberLineId` / `catalogSectionId` | UUID = set placement; `""` = clear; omit = unchanged. XOR: at most one placement. |
| `POST /product-lines/create|update` — `catalogSectionId` | Same scalar semantics for line section placement. |
| `POST /product-lines/update` — `memberProductIds` | **Present = authoritative replace** for line members; omitted preserves current members. |
| `POST /update` — `detailImageFileId` / `thumbnailImageFileId` | Omitted = preserve; `""` = clear. When either field is sent, FS reconcile runs on both image slots. Upload files via `role-basic` first (`entity_type=product`). |
| `PUT .../regions` | **Authoritative full replace** — deletes all bindings, then inserts from payload. Prefer `admin-products-regions-set-category.sh`. |
| `PUT .../linked-kb-articles` | **Authoritative full replace** — `[]` unlinks all. Prefer `admin-products-linked-kb-add.sh`. |
| `POST delete-product-option-pairs` — `all: true` | Deletes every option pair for the main product (within own scope) |

Request bodies use **camelCase** except `PUT regions` items (`region_id`, `category_id`). Responses use snake_case — do not mirror response keys into requests.

`POST /update` returns success with **empty `data`** — refetch via `scripts/admin-products-get.sh`.

## Products module gate

`Application.System.Modules` setting `products.module.enabled` is public. Read it with `role-basic` script `core-public-settings-get.sh` (`GET /api/public/settings`, success `STG-SUC-001`). When the value is false, every `/api/admin/app/products/*` and `/api/admin/app/product-lines/*` route is rejected by `RequireProductsModuleEnabled` with HTTP 403 `ADM_PRD-ERR-403-MODULE-DISABLED`. A missing or non-boolean value is treated as enabled.

```bash
bash ../role-basic/scripts/core-public-settings-get.sh \
  | jq '.data.settings["Application.System.Modules"]["products.module.enabled"]'
```

## Product roles and line inheritance

Create and update bodies use camelCase. Product create and update accept optional `technicalOwner` and `commercialOwner` usernames next to `owner`, plus `specialistsGroups` and `specialistsUsers`. Product-line create and update accept optional `owner`, `technicalOwner`, `commercialOwner`, `specialistsGroups`, and `specialistsUsers`.

`GET /api/admin/app/products/fetch` and `GET /api/admin/app/product-lines/fetch` return those roles as camelCase `owner`, `technicalOwner`, `commercialOwner`, `specialistsGroups`, and `specialistsUsers` (usernames and group names). Stored role types are `owner`, `technical_owner`, `commercial_owner`, and `specialist`. Specialist groups use role type `product_specialists`.

A product that belongs to a line does not keep its own role rows. Access checks delegate to the line. A user who is the line `owner`, `technical_owner`, or `commercial_owner`, a direct specialist user, or a member of the line specialist groups inherits specialist access to the products in that line.

`AdminApp.Products` settings `product.roles.require.technical.owner` and `product.roles.require.commercial.owner` default to false. When either is true, product-line create/update and standalone product create/update must send that role. A missing required role is `VAL-ERR-001`.

## JWT contract

Every protected backend request uses:

```http
Authorization: Bearer <JWT>
```

JWT lifecycle is delegated to the shared auth scripts (vendored at `scripts/_lib/`). Resolution order: `REQUEST_SCRIPT` → vendored `scripts/_lib/` → `../../role-basic/scripts/`.

Environment variables (`BASE_URL`, `API_KEY`, TLS options) must be **exported**.

All JSON-body requests must send `Content-Type: application/json` (scripts set this automatically).

## Image workflow

1. Upload with `role-basic/scripts/attachments-upload-flow.sh product <product_id> <file_path>`
2. Set `detailImageFileId` and/or `thumbnailImageFileId` in create/update payload
3. `entity_type=product` is registered in the backend FS registry

## Input contract for write scripts

Scripts accept JSON payload files (or product id + payload for PUT routes). See `references/api-contract.md` for field names and examples.

### Write payload quick start

`PUT /regions` and `PUT /linked-kb-articles` are **authoritative full replace** operations. Prefer helper scripts (`admin-products-regions-set-category.sh`, `admin-products-linked-kb-add.sh`) for additive updates.

`POST /create` minimum practical payload:

```json
{
  "productCode": "PRD-NEW-001",
  "productType": "default",
  "translationKey": "product.prd_new_001",
  "owner": "bot_username",
  "translations": {
    "english": {
      "name": "New product",
      "shortDesc": "Short description"
    }
  },
  "statusCode": "draft",
  "catalogSectionId": "section-uuid",
  "showAsProductCard": true
}
```

`POST /create` success shape:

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

Practical note: in tested environments `productType` may be required by API validation, and follow-up reads may still show `owner: null` immediately after create.

`POST /update` minimum payload (note `productId`, not `id`):

```json
{
  "productId": "uuid",
  "productCode": "PRD-NEW-001-UPDATED",
  "statusCode": "active",
  "memberLineId": "line-uuid"
}
```

`POST /api/admin/app/product-lines/create` payload:

```json
{
  "lineCode": "LINE-001",
  "catalogSectionId": "section-uuid",
  "translations": {
    "english": {
      "name": "Product line",
      "shortDesc": "Grouped products"
    }
  },
  "memberProductIds": ["product-uuid"]
}
```

`POST /api/admin/app/product-lines/update` payload:

```json
{
  "lineId": "line-uuid",
  "memberProductIds": ["product-uuid-1", "product-uuid-2"]
}
```

`POST /assign-owner` payload:

```json
{
  "productIds": ["uuid"],
  "newOwnerUsername": "username"
}
```

`POST /create-product-option-pairs` payload:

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

`translations` format is always an **object keyed by language** (`english`, `russian`), not an array.

Practical read note: `POST /read-product-option-pairs` may return `VAL-ERR-001` when the main product has no option pairs in some deployments.

Pairing semantics note: `relationKind` is `optional`, `required`, `incompatible`, or `list`. A single `list` pair in one request is `VAL-ERR-001`. `unitsCount` and optional `maxUnitsCount` are stored only for `required` (`maxUnitsCount` >= `unitsCount`, default 1). `count-product-option-pairs` includes `optional`, `required`, and `list`, and excludes `incompatible`.

## Script map

- `scripts/admin-products-list.sh`
- `scripts/admin-products-get.sh <product_id>`
- `scripts/admin-products-search.sh <query> [--limit N] [--language english|russian]`
- `scripts/admin-products-options-list.sh`
- `scripts/admin-products-statuses-list.sh`
- `scripts/admin-products-catalog-section-options.sh`
- `scripts/admin-products-regions-get.sh <product_id>`
- `scripts/admin-products-linked-kb-get.sh <product_id>`
- `scripts/admin-products-option-pairs-read.sh <payload.json>`
- `scripts/admin-products-option-pairs-count.sh <payload.json>`
- `scripts/admin-products-taxable-categories-by-region.sh <region_id>`
- `scripts/admin-products-create.sh <payload.json> [--technical-owner <username>] [--commercial-owner <username>]`
- `scripts/admin-products-update.sh <payload.json> [--technical-owner <username>] [--commercial-owner <username>]`
- `scripts/admin-products-assign-owner.sh <payload.json>`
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

## Usage examples

```bash
bash scripts/admin-products-list.sh --search "widget"
bash scripts/admin-products-create.sh ./payloads/create-product.json
bash scripts/admin-products-update.sh ./payloads/update-status.json
bash scripts/admin-products-get.sh "b7de7d69-7e16-4f45-a389-8e7f45e4587e"
bash scripts/admin-products-search.sh "widget"
bash scripts/admin-products-assign-owner.sh ./payloads/assign-owner.json
bash scripts/admin-product-lines-list.sh --search "bundle"
bash scripts/admin-product-lines-create.sh ./payloads/create-product-line.json
bash scripts/admin-product-lines-assign-owner.sh ./payloads/assign-product-line-owner.json
bash scripts/admin-products-linked-kb-add.sh "b7de7d69-7e16-4f45-a389-8e7f45e4587e" "article-uuid"
bash scripts/admin-products-regions-set-category.sh "b7de7d69-7e16-4f45-a389-8e7f45e4587e" 1 2
bash scripts/admin-products-specialists-add.sh "b7de7d69-7e16-4f45-a389-8e7f45e4587e" "product_specialists"
bash scripts/admin-products-catalog-section-options.sh
bash scripts/admin-products-bulk-status.sh ./payloads/bulk-status.json
```

## References

- [API contract](references/api-contract.md)
- [Auth skill](../role-basic/SKILL.md)
- [Files and attachments](../role-basic/references/communications-and-attachments.md)
