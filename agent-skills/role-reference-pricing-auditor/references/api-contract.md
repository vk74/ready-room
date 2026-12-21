# API contract — role-reference-pricing-auditor

<!--
version: 0.29.18
Short description: Read contract for role-reference-pricing-auditor.
File: api-contract.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial contract for the three pricing GET routes.
- Notes that currency fetchall also accepts reference:pricelists:read.
-->

Reference for `role-reference-pricing-auditor`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

The catalog bundle gate applies: Products or Services must be enabled. Both disabled is HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

`GET /api/reference/currencies/fetchall` accepts `reference:pricelists:read`. That route is wrapped by `role-reference-currencies-auditor`, not by this skill.

## Response envelope

Success:

```json
{
  "success": true,
  "code": "ADM_PRC-SUC-007",
  "data": {}
}
```

Failure:

```json
{
  "success": false,
  "code": "ADM_PRC-ERR-002"
}
```

## Permissions

| Operation | Route gate | Role grant |
|---|---|---|
| List and fetch price lists | `reference:pricelists:read` | `reference:pricelists:read:all` |
| List item types | `reference:pricelist_items:read` | `reference:pricelist_items:read:all` |

## Field names

- Query parameters are camelCase except `id` and `page`.
- Price-list, item, region, and item-type rows are snake_case.
- Pagination objects (`pagination`, `itemsPagination`) are camelCase: `currentPage`, `itemsPerPage`, `totalItems`, `totalPages`.
- Do not copy response keys into a write body. Write casing is documented in `role-reference-pricing-admin`.

## GET /api/reference/pricing/pricelists/fetchall

Script: `scripts/reference-pricelists-list.sh`. Success `ADM_PRC-SUC-007`.

Query: `page` (default 1), `itemsPerPage` (1..100, otherwise 25), `searchQuery` (applied only when length >= 2; matches name or id text), `statusFilter` (`active` or `disabled`), `currencyFilter` (exact `currency_code`; `all` is ignored).

The handler paginates in SQL, then drops rows that fail `statusFilter` or `currencyFilter` in memory. A page can therefore contain fewer rows than `itemsPerPage`, and `totalItems` is the search-filtered SQL count, not the status/currency-filtered count. `sortBy` and `sortDesc` are read and ignored. Order is `price_list_id DESC`.

```json
{
  "priceLists": [
    {
      "price_list_id": 4,
      "name": "EU EUR",
      "description": null,
      "currency_code": "EUR",
      "is_active": true,
      "owner_id": null,
      "owner_username": null,
      "regions": [{"region_id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", "region": "Example"}],
      "created_at": "2026-01-01T00:00:00Z",
      "updated_at": "2026-01-01T00:00:00Z"
    }
  ],
  "occupiedRegions": [
    {"price_list_id": 4, "region_id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee"}
  ],
  "pagination": {
    "currentPage": 1,
    "itemsPerPage": 25,
    "totalItems": 1,
    "totalPages": 1
  }
}
```

Each region may belong to at most one price list. `occupiedRegions` is the full binding table.

## GET /api/reference/pricing/pricelists/fetch

Script: `scripts/reference-pricelist-get.sh`. Success `ADM_PRC-SUC-001`.

Query: required `id` (integer >= 1), plus `page`, `itemsPerPage`, `searchQuery` (length >= 2; matches item code, name, or type), `sortBy` (`itemCode`, `itemType`, `itemName`, `listPrice`), `sortDesc` (`true` or `1`). Invalid `id` is `ADM_PRC-ERR-001`. Unknown id is HTTP 404 `ADM_PRC-ERR-002`. Invalid `sortBy` is `ADM_PRC-ERR-012`. Empty `sortBy` orders by `item_id ASC`.

`data.priceList` is the header (`owner_id`, `regions`, `created_by`, `updated_by`). `data.items` is the current page. `data.rounding_precision` comes from the list currency and may be null. `data.itemsPagination` paginates items.

## GET /api/reference/pricing/item-types

Script: `scripts/reference-pricing-item-types-list.sh`. Success `ADM_PRC-SUC-009`.

Returns active types only, ordered by `type_name`. Each row: `type_code`, `type_name`, `description`, `is_active`, `created_at`, `updated_at`.

## Error codes

| Code | HTTP | Meaning |
|---|---|---|
| `ADM_PRC-ERR-001` | 400 | Fetch `id` missing or not an integer >= 1. |
| `ADM_PRC-ERR-002` | 404 | Price list not found. |
| `ADM_PRC-ERR-012` | 400 | Fetch `sortBy` is not in the whitelist. |
| `AUT-ERR-401` | 401 | Missing or expired JWT. |
| `AZN-ERR-403` | 403 | Caller lacks the read permission. |
| `CAT-ERR-403-MODULE-DISABLED` | 403 | Products and Services are both disabled. |
| `SYS-ERR-500` | 500 | Server failure. |

## Non-goals

- Price-list create, update, delete, item writes, and import
- Wrapping `GET /api/reference/currencies/fetchall`
