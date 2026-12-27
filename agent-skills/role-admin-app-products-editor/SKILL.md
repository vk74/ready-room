---
name: role-admin-app-products-editor
description: >
  Admin Products editor skill for evi. Covers read, create, update, assign-owner,
  import, and form listing for bots mapped to role.adminApp.productsEditor and
  for active bots with a local card role on a product or product line.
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

# role-admin-app-products-editor

<!--
version: 0.29.19
Short description: Editor role skill with read-all + update/import Admin Products scope.
File: SKILL.md
Last release: 0.29.19

Changes in v0.29.19:
- This skill also serves an active bot with no global role.adminApp.products* group that holds a local card role (owner, technical_owner, commercial_owner).
- Added create, assign-owner, product-line create/assign-owner, and products/forms scripts. Documented capabilities and the access probe.
- Specialists are catalog contacts only and never grant admin access.

Changes in v0.29.16:
- Rename this skill to role-admin-app-products-editor and map it to role.adminApp.productsEditor.
- Replace adminProducts permission keys with adminApp:module:access and adminApp:products:*.
- Document adminApp:products:create:all and adminApp:products:manage_form:all on this role. Create scripts stay in role-admin-app-products-specialist.

Changes in v0.29.14:
- Wording: this skill is the agent counterpart of role.adminProducts.editor.

Changes in v0.28.13:
- Routes are under /api/admin/app/products and /api/admin/app/product-lines.
- Auth and file helpers point at role-basic. Monorepo fallback is ../../role-basic/scripts/role-request.sh.
- Product update accepts technical and commercial owner flags. Product-line update accepts owner and specialist flags.
- Option-pair scripts accept relationKind list and optional --max-units-count.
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
- Added editor-scope product-line list/get/search/update operations.
- Updated product import guidance: translation `shortDesc` is optional when
  `name` is present.
- Explicitly excluded product-line create/delete/assign-owner outside editor
  permissions.

Changes in v1.4.0:
- Updated option-pairs payload examples to `relationKind`
  (`optional | required | incompatible | list`) instead of `isRequired`.
- Added relation semantics note: `incompatible` is symmetric, and pair count
  endpoints report only `optional, required, and list` relations.

Changes in v1.3.1:
- Added last_evi_release frontmatter marker (skills pack sync at evi 0.20.17).

Changes in v1.3.0:
- Added import success response summary (`imported_count`, `row_results`,
  `errors`) and option-pairs no-records caveat.
- Added explicit quick-start warning that `PUT /regions` and
  `PUT /linked-kb-articles` are authoritative full-replace operations.

Changes in v1.2.0:
- Added explicit write payload quick starts for update/import and option-pair mutations.
- Documented strict update id field name (`productId`) and translation update caveat
  (language entry applied only when both `name` and `shortDesc` are present).
- Clarified import translation minimum requirements to avoid NO_VALID_TRANSLATIONS rows.

Changes in v1.1.0:
- Realigned scope to role.adminProducts.editor in strict 1:1 role mapping.
- Added read routes directly into the editor skill for standalone role usage.
- Removed create/delete/assign-owner operations that are outside editor permissions.

Changes in v1.0.0:
- Initial Admin Products editor skill with CRUD, import, assign-owner, regions,
  KB links, and option-pair write routes.
- Added destructive-safety guidance and preserve-and-add helper scripts.
- Documented image file workflow via role-basic and reader refetch after update.
-->

Admin Products skill for bots assigned to `role.adminApp.productsEditor`, and for any active bot with no global `role.adminApp.products*` group that holds a local card role (`owner`, `technical_owner`, `commercial_owner`) on a standalone product or on a product line.

## Role mapping

This skill is the agent counterpart of evi role `role.adminApp.productsEditor`.
Allowed permissions in evi:

- `adminApp:module:access`
- `adminApp:products:read:all`
- `adminApp:products:create:all`
- `adminApp:products:update:all`
- `adminApp:products:import:all`
- `adminApp:products:manage_form:all`

Check section visibility first with `role-basic/scripts/admin-app-access-get.sh` (`products.canViewSection`). A local card-role bot uses this skill even without those global grants. Create and import still require `adminApp:products:create:all` and `adminApp:products:import:all`. Specialists (`specialist` users and `product_specialists` groups) are catalog contacts only and never grant admin access.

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
- `adminApp.products.create` -> `POST /api/admin/app/products/create`
- `adminApp.products.update` -> `POST /api/admin/app/products/update`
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
- `adminApp.products.productLines.assignOwner` -> `POST /api/admin/app/product-lines/assign-owner`
- `adminApp.products.productLines.bulkStatus` -> `POST /api/admin/app/product-lines/bulk-status`
- `adminApp.products.productLines.bulkPlacement` -> `POST /api/admin/app/product-lines/bulk-placement`
- `adminApp.products.regions.put` -> `PUT /api/admin/app/products/:productId/regions`
- `adminApp.products.linkedKbArticles.put` -> `PUT /api/admin/app/products/:productId/linked-kb-articles`
- `adminApp.products.optionPairs.create` -> `POST /api/admin/app/products/create-product-option-pairs`
- `adminApp.products.optionPairs.update` -> `POST /api/admin/app/products/update-product-option-pairs`
- `adminApp.products.optionPairs.delete` -> `POST /api/admin/app/products/delete-product-option-pairs`

Explicitly excluded:

- `POST /api/admin/app/products/delete`
- Product-line delete routes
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
| `POST /update` — `translations` | Language entry is applied only when both `name` and `shortDesc` are provided. Sending only one translation field is ignored. |
| `POST /update` — `specialistsGroups` | **Present = authoritative replace**; `[]` clears all groups. Use `admin-products-specialists-add.sh` to add without dropping existing groups. |
| `POST /update` — `memberLineId` / `catalogSectionId` | UUID = set placement; `""` = clear; omit = unchanged. XOR: at most one placement. |
| `POST /product-lines/update` — `catalogSectionId` | Same scalar semantics for line section placement. |
| `POST /product-lines/update` — `memberProductIds` | **Present = authoritative replace** for line members; omitted preserves current line members. |
| `POST /update` — `detailImageFileId` / `thumbnailImageFileId` | Omitted = preserve; `""` = clear. When either field is sent, FS reconcile runs on both image slots. Upload files via `role-basic` first (`entity_type=product`). |
| `PUT .../regions` | **Authoritative full replace** — deletes all bindings, then inserts from payload. Prefer `admin-products-regions-set-category.sh`. |
| `PUT .../linked-kb-articles` | **Authoritative full replace** — `[]` unlinks all. Prefer `admin-products-linked-kb-add.sh`. |
| `POST delete-product-option-pairs` — `all: true` | Deletes every option pair for the main product |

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

A product that belongs to a line inherits `owner`, `technical_owner`, and `commercial_owner` from the line. Specialists (`specialist` users and `product_specialists` groups) are catalog contacts only and never grant admin access.

List rows (`fetch-all-products`, `product-lines/fetch-all`) and fetch payloads (`products/fetch`, `product-lines/fetch`) include `capabilities`: `can_update`, `can_delete`, `can_change_owner`, `can_manage_form`. Read `capabilities` before writing.

- Local `owner`: `can_update=true`, `can_manage_form=true`, `can_change_owner=true` on standalone products and product lines (`false` on line members), `can_delete=false`.
- Local `technical_owner` / `commercial_owner`: `can_update=true`, `can_change_owner=false`, `can_manage_form=false` (can edit custom form `answers`, cannot switch/detach/publish form schema), `can_delete=false`.
- `role.adminApp.productsEditor`: `can_update=true` and `can_manage_form=true` on all products/lines; `can_change_owner=true` only on own standalone products/lines (`IsOwner`).
- When `can_change_owner` is false, omit `owner` on `POST /update` (sending a different username is `403 AZN-ERR-403`).
- Local denials return `403 AZN-ERR-403` without `meta.required`. `manage_form` denial is `403 ADM_PRD-ERR-004` (`meta.reason = "manage_form_forbidden"`).
- Owner create/assign validates an active staff principal via `core/owners` (`OWN-ERR-400-*`).
- Without `update:all`, placing a product into `memberLineId` requires `can_update` on that line, attaching `memberProductIds` on a line requires `can_update` on every product, and `assign-owner` / `bulk-*` check permissions atomically across all matched items before any write.
- Private `product` and `product_line` custom forms inherit `owner_user_id` from the parent product/line.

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
2. Set `detailImageFileId` and/or `thumbnailImageFileId` in update payload
3. `entity_type=product` is registered in the backend FS registry

## Input contract for write scripts

Scripts accept JSON payload files (or product id + payload for PUT routes). See `references/api-contract.md` for field names and examples.

### Write payload quick start

`PUT /regions` and `PUT /linked-kb-articles` are **authoritative full replace** operations. Prefer helper scripts (`admin-products-regions-set-category.sh`, `admin-products-linked-kb-add.sh`) for additive changes.

`POST /update` minimal payload (note `productId`, not `id`):

```json
{
  "productId": "uuid",
  "productCode": "PRD-EDIT-001",
  "statusCode": "active",
  "catalogSectionId": "section-uuid",
  "showAsProductCard": true
}
```

`POST /update` translations payload (include both `name` and `shortDesc` in each updated language entry):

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

`POST /import` payload shape:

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
          "shortDesc": "Optional import short description"
        }
      }
    }
  ]
}
```

`POST /api/admin/app/product-lines/update` payload:

```json
{
  "lineId": "line-uuid",
  "statusCode": "active",
  "catalogSectionId": "section-uuid",
  "memberProductIds": ["product-uuid-1", "product-uuid-2"]
}
```

`memberProductIds` is authoritative when present. Omit it to preserve current
line membership.

`POST /import` success data summary:

```json
{
  "imported_count": 1,
  "updated_count": 0,
  "skipped_count": 0,
  "error_count": 0,
  "row_results": [],
  "errors": []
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

Practical read note: `POST /read-product-option-pairs` may return `VAL-ERR-001` when the main product has no option pairs in some deployments.

Pairing semantics note: `relationKind` is `optional`, `required`, `incompatible`, or `list`. A single `list` pair in one request is `VAL-ERR-001`. `unitsCount` and optional `maxUnitsCount` are stored only for `required` (`maxUnitsCount` >= `unitsCount`, default 1). `count-product-option-pairs` includes `optional`, `required`, and `list`, and excludes `incompatible`.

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
- `scripts/admin-products-create.sh <payload.json> [--technical-owner <username>] [--commercial-owner <username>]`
- `scripts/admin-products-update.sh <payload.json> [--technical-owner <username>] [--commercial-owner <username>]`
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
bash ../role-basic/scripts/admin-app-access-get.sh
bash scripts/admin-products-list.sh --search "widget"
bash scripts/admin-products-create.sh ./payloads/create-product.json
bash scripts/admin-products-update.sh ./payloads/update-status.json
bash scripts/admin-products-get.sh "b7de7d69-7e16-4f45-a389-8e7f45e4587e"
bash scripts/admin-products-search.sh "widget"
bash scripts/admin-products-forms-list.sh
bash scripts/admin-product-lines-list.sh --search "bundle"
bash scripts/admin-product-lines-create.sh ./payloads/create-product-line.json
bash scripts/admin-product-lines-update.sh ./payloads/update-product-line.json
bash scripts/admin-products-assign-owner.sh ./payloads/assign-owner.json
bash scripts/admin-products-linked-kb-add.sh "b7de7d69-7e16-4f45-a389-8e7f45e4587e" "article-uuid"
bash scripts/admin-products-regions-set-category.sh "b7de7d69-7e16-4f45-a389-8e7f45e4587e" "11111111-1111-4111-8111-111111111111" 2
bash scripts/admin-products-specialists-add.sh "b7de7d69-7e16-4f45-a389-8e7f45e4587e" "product_specialists"
bash scripts/admin-products-import.sh ./payloads/import-batch.json
bash scripts/admin-products-catalog-section-options.sh
bash scripts/admin-products-bulk-status.sh ./payloads/bulk-status.json
bash scripts/admin-products-bulk-placement.sh ./payloads/bulk-placement.json
```

## References

- [API contract](references/api-contract.md)
- [Auth skill](../role-basic/SKILL.md)
- [Files and attachments](../role-basic/references/communications-and-attachments.md)
