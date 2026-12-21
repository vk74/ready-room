# API contract — role-reference-currencies-admin

<!--
version: 0.29.18
Short description: Write contract for role-reference-currencies-admin.
File: api-contract.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial contract for POST /api/reference/currencies/update.
-->

Reference for `role-reference-currencies-admin`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

The catalog bundle gate applies: Products or Services must be enabled. Both disabled is HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

Listing currencies is documented in `role-reference-currencies-auditor`.

## Response envelope

Success:

```json
{
  "success": true,
  "code": "REF_CUR-SUC-002",
  "data": {
    "created": 1,
    "updated": 1,
    "deleted": 0
  }
}
```

Failure:

```json
{
  "success": false,
  "code": "REF_CUR-ERR-003"
}
```

## Permissions

| Operation | Route gate | Role grant |
|---|---|---|
| Batch create / update / delete | `reference:currencies:update` | `reference:currencies:update:all` |

## Field names

The request body is snake_case: `created`, `updated`, `deleted`, and on each row `code`, `name`, `symbol`, `active`, `rounding_precision`. Success counts use the same keys.

## POST /api/reference/currencies/update

Script: `scripts/reference-currencies-update.sh`. Success `REF_CUR-SUC-002`. The handler runs create, then update, then delete in one transaction.

```json
{
  "created": [
    {
      "code": "CHF",
      "name": "Swiss Franc",
      "symbol": "Fr",
      "active": true,
      "rounding_precision": 2
    }
  ],
  "updated": [
    {
      "code": "EUR",
      "name": "Euro",
      "active": true
    }
  ],
  "deleted": ["XXX"]
}
```

Create (`created[]` uses the same shape as the GET DTO):

- `code` is trimmed and upper-cased; rune count must be 3, otherwise `VAL-ERR-001`.
- `name` is required after trim.
- Empty `symbol` becomes the code. Symbol rune count above 3 is `VAL-ERR-001`.
- `rounding_precision` outside 0..8 is stored as 2. There is no `VAL-ERR-001` for an out-of-range create precision.
- A duplicate `code` currently surfaces as `SYS-ERR-500`.

Update (`updated[]`):

- `code` is required, trimmed, upper-cased, and must be 3 runes (`VAL-ERR-001` from the handler; the struct tag is `len=3`).
- Unknown code is HTTP 404 `REF_CUR-ERR-002`.
- Omitted `name`, `symbol`, `active`, and `rounding_precision` stay unchanged (`COALESCE`).
- `rounding_precision` on update must be 0..8 when present.

Delete (`deleted[]`):

- Empty codes after trim are skipped.
- Unknown code is HTTP 404 `REF_CUR-ERR-002`.
- A code stored on `app.price_lists_info.currency_code` is HTTP 409 `REF_CUR-ERR-003`.
- The script refuses to send a non-empty `deleted` array without `--confirm`.

The whole batch rolls back on the first handler error.

## Error codes

| Code | HTTP | Meaning |
|---|---|---|
| `REQ-ERR-001` | 400 | Body did not bind. Send `Content-Type: application/json`. |
| `VAL-ERR-001` | 400 | Code length, empty name, symbol length, or update precision. |
| `REF_CUR-ERR-002` | 404 | Unknown currency code on update or delete. |
| `REF_CUR-ERR-003` | 409 | Currency is used by a price list. |
| `AUT-ERR-401` | 401 | Missing or expired JWT. |
| `AZN-ERR-403` | 403 | Caller lacks `reference:currencies:update`. |
| `CAT-ERR-403-MODULE-DISABLED` | 403 | Products and Services are both disabled. |
| `SYS-ERR-500` | 500 | Server failure, including a duplicate insert. |

## Non-goals

- Shipping `GET /api/reference/currencies/fetchall` as a script in this skill
- Price-list CRUD
