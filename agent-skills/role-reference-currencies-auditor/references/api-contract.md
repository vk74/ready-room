# API contract — role-reference-currencies-auditor

<!--
version: 0.29.19
Short description: Read contract for role-reference-currencies-auditor.
File: api-contract.md
Last release: 0.29.19

Changes in v0.29.19:
- GET /api/reference/currencies/fetchall also accepts local price-list owners and active staff price analysts.
- Route gate is RequireActiveUser plus a custom currencies read check. AZN-ERR-403 omits meta.required.

Changes in v0.29.18:
- Initial contract for GET /api/reference/currencies/fetchall.
- Documents that the route accepts reference:currencies:read or reference:pricelists:read.
-->

Reference for `role-reference-currencies-auditor`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

The catalog bundle gate applies: Products or Services must be enabled. Both disabled is HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

## Response envelope

Success:

```json
{
  "success": true,
  "code": "REF_CUR-SUC-001",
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

| Operation | Route gate | Who can call |
|---|---|---|
| List currencies | `reference:currencies:read`, `reference:pricelists:read`, **or** local price-list access (price-list owner or active staff `price_analyst`, direct or via active non-system group) | `role.reference.currenciesAuditor`, `role.reference.currenciesAdmin`, `role.reference.pricingAuditor`, `role.reference.pricingAdmin`, local price-list owners, and active staff price analysts |

`RequireActiveUser` runs first. The custom currencies read gate then allows the request when `ResolveScope` is non-empty for `reference:currencies:read` or `reference:pricelists:read`, or when the local price-list access callback returns true. Pricing roles hold `reference:pricelists:read:all`, which satisfies `reference:pricelists:read`. A denial is HTTP 403 `AZN-ERR-403` without `meta.required`.

## Field names

Query parameter `activeOnly` is camelCase. Response currency rows are snake_case (`rounding_precision`).

## GET /api/reference/currencies/fetchall

Script: `scripts/reference-currencies-list.sh [--active-only]`. Success `REF_CUR-SUC-001`.

Without `--active-only` the handler returns every currency. `--active-only` sends `activeOnly=true` and returns only `active = true` rows. Any other `activeOnly` value is treated as false.

```json
{
  "success": true,
  "code": "REF_CUR-SUC-001",
  "data": {
    "currencies": [
      {
        "code": "EUR",
        "name": "Euro",
        "symbol": "€",
        "active": true,
        "rounding_precision": 2
      }
    ]
  }
}
```

Rows are ordered by `code` ascending. `code` is stored as `CHAR(3)`. `rounding_precision` is 0..8.

## Error codes

| Code | HTTP | Meaning |
|---|---|---|
| `AUT-ERR-401` | 401 | Missing or expired JWT. Re-auth via `role-basic`. |
| `AZN-ERR-403` | 403 | Caller has neither `reference:currencies:read` nor `reference:pricelists:read`, and does not have local price-list access (price-list owner or active staff `price_analyst`). `meta.required` is omitted. |
| `CAT-ERR-403-MODULE-DISABLED` | 403 | Products and Services are both disabled. |
| `SYS-ERR-500` | 500 | Server failure. |

## Non-goals

- `POST /api/reference/currencies/update`
- Price-list CRUD
