# API contract — role-reference-pricing-admin

<!--
version: 0.29.18
Short description: Write contract for role-reference-pricing-admin.
File: api-contract.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial contract for the seven pricing write routes.
- Documents mixed snake_case and camelCase bodies, region_ids tri-state, and import batching.
-->

Reference for `role-reference-pricing-admin`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

The catalog bundle gate applies: Products or Services must be enabled. Both disabled is HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

Reads are documented in `role-reference-pricing-auditor`. Currency codes can be listed with `role-reference-currencies-auditor` because `GET /api/reference/currencies/fetchall` accepts `reference:pricelists:read`.

## Mixed request casing

| Route | JSON tags from the Go types |
|---|---|
| create price list | `name`, `description`, `currency_code`, `is_active`, `owner`, `region_ids` |
| update price list | `price_list_id`, `name`, `description`, `currency_code`, `is_active`, `owner`, `region_ids` |
| delete price lists | `priceListIds` |
| create item | `item_type`, `item_code`, `item_name`, `list_price`, `wholesale_price` |
| update items | `updates`, `itemCode`, `changes.itemType`, `changes.itemCode`, `changes.itemName`, `changes.listPrice`, `changes.wholesalePrice` |
| delete items | `itemCodes` |
| import items | `items`, `itemCode`, `itemName`, `listPrice`, `itemType`, `overwriteExisting` |

GET responses stay snake_case. Do not paste `item_code` into `updateItems` or `importItems`.

## region_ids tri-state (update)

`UpdatePriceListRequest.RegionIDs` is `*[]string` with tag `region_ids`:

- field omitted or JSON `null` — bindings stay unchanged
- `[]` — bindings are cleared
- non-empty — bindings are replaced in the same transaction as the header write

Create treats nil and `[]` as no bindings.

## Permissions

| Operation | Route gate |
|---|---|
| Create price list | `reference:pricelists:create` |
| Update price list | `reference:pricelists:update` |
| Delete price lists | `reference:pricelists:delete` |
| Create item | `reference:pricelist_items:create` |
| Update items | `reference:pricelist_items:update` |
| Delete items | `reference:pricelist_items:delete` |
| Import items | `reference:pricelist_items:import` |

Role grants add the `:all` suffix.

## POST /api/reference/pricing/pricelists/create

Script: `scripts/reference-pricelist-create.sh`. Success `ADM_PRC-SUC-002`. `data.priceList` is the created header.

`name` and `currency_code` are required. Name shorter than 2 bytes is `ADM_PRC-ERR-010`. Duplicate name is `ADM_PRC-ERR-003`. Unknown or inactive currency is `ADM_PRC-ERR-007`. Unknown owner username is `ADM_PRC-ERR-008`. `is_active` defaults to false. `currency_code` is not upper-cased; send the stored code.

## POST /api/reference/pricing/pricelists/update

Script: `scripts/reference-pricelist-update.sh`. Success `ADM_PRC-SUC-003`.

`price_list_id` is required. Omitted header fields stay unchanged. Unknown id is `ADM_PRC-ERR-002`. Empty `owner` does not clear `owner_id` (`COALESCE`). See the tri-state section for `region_ids`.

## POST /api/reference/pricing/pricelists/delete

Script: `scripts/reference-pricelists-delete.sh` (requires `--confirm`). Success `ADM_PRC-SUC-008`.

```json
{"priceListIds": [4, 5]}
```

`priceListIds` must be a non-empty array of integers >= 1. The handler always returns 200 with `totalDeleted` and `totalErrors`. Missing ids increment `totalErrors`. Deleting a list cascades items and region bindings.

## POST /api/reference/pricing/pricelists/:priceListId/createItem

Script: `scripts/reference-pricelist-item-create.sh`. Success `ADM_PRC-SUC-004`.

Invalid path id is `ADM_PRC-ERR-001`. Unknown list is `ADM_PRC-ERR-002`. Unknown or inactive `item_type` is `ADM_PRC-ERR-006`. Duplicate `item_code` on that list is `ADM_PRC-ERR-005`. `list_price` must be >= 0; 0 is accepted. `wholesale_price` is optional and must be >= 0 when present.

## POST /api/reference/pricing/pricelists/:priceListId/updateItems

Script: `scripts/reference-pricelist-items-update.sh`. Success `ADM_PRC-SUC-005`.

```json
{
  "updates": [
    {
      "itemCode": "SKU-1",
      "changes": {
        "itemName": "Renamed",
        "listPrice": 12.5
      }
    }
  ]
}
```

`updates` must contain at least one entry. Lookup is by current `itemCode`. A failed row is counted in `errorItems`; the route still returns 200. `data` has `totalUpdated`, `totalErrors`, `updatedItems`, `errorItems`.

## POST /api/reference/pricing/pricelists/:priceListId/deleteItems

Script: `scripts/reference-pricelist-items-delete.sh` (requires `--confirm`). Success `ADM_PRC-SUC-006`.

```json
{"itemCodes": ["SKU-1", "SKU-2"]}
```

Codes that were not deleted appear in `errorItems`. The route still returns 200.

## POST /api/reference/pricing/pricelists/:priceListId/importItems

Script: `scripts/reference-pricelist-items-import.sh`. Success `ADM_PRC-SUC-010`.

```json
{
  "items": [
    {"itemCode": "SKU-1", "itemName": "Widget", "listPrice": 10, "itemType": "product"}
  ],
  "overwriteExisting": false
}
```

`items` must contain at least one entry. Empty code or name after trim is skipped. Conflict key is `(price_list_id, item_type, item_code)`. `overwriteExisting` false skips conflicts; true updates `item_name` and `list_price`. Import does not write `wholesale_price` and does not check that `itemType` is active. Insert errors are counted as skipped. If `imported_count` is 0 and `skipped_count` > 0, the handler returns HTTP 422 `ADM_PRC-ERR-011` with no `data`.

The UI posts batches of `IMPORT_BATCH_SIZE = 300`. The import script uses the same default, sends batches sequentially, treats `ADM_PRC-ERR-011` as a fully skipped batch, and stops on any other error. It prints:

```json
{
  "success": true,
  "batches": 2,
  "imported": 350,
  "updated": 0,
  "skipped": 4,
  "errors": [],
  "overwriteExisting": false
}
```

`imported` is the sum of `imported_count`. Overwrite updates are included in that count, so `updated` stays 0.

## Error codes

| Code | HTTP | Meaning |
|---|---|---|
| `REQ-ERR-001` | 400 | Body did not bind. Send `Content-Type: application/json`. |
| `VAL-ERR-001` | 400 | Struct validation failed. |
| `ADM_PRC-ERR-001` | 400 | Path or query id is not an integer >= 1. |
| `ADM_PRC-ERR-002` | 404 | Price list not found. |
| `ADM_PRC-ERR-003` | 409 | Duplicate price-list name. |
| `ADM_PRC-ERR-004` | 409 | Region already bound to another price list. |
| `ADM_PRC-ERR-005` | 409 | Duplicate item code on create. |
| `ADM_PRC-ERR-006` | 400 | Unknown or inactive item type. |
| `ADM_PRC-ERR-007` | 400 | Unknown or inactive currency. |
| `ADM_PRC-ERR-008` | 400 | Unknown owner username. |
| `ADM_PRC-ERR-009` | 400 | Blank, non-UUID, or unknown region id. |
| `ADM_PRC-ERR-010` | 400 | Price-list name shorter than 2 bytes. |
| `ADM_PRC-ERR-011` | 422 | Import batch imported nothing. |
| `AUT-ERR-401` | 401 | Missing user id on create/update/item writes, or expired JWT. |
| `AZN-ERR-403` | 403 | Caller lacks the write permission. |
| `CAT-ERR-403-MODULE-DISABLED` | 403 | Products and Services are both disabled. |
| `SYS-ERR-500` | 500 | Server failure. |

## Non-goals

- Shipping the pricing GET scripts
- Currency create/update/delete
- Region dictionary writes
