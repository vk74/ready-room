# API contract — role-reference-tax-auditor

<!--
version: 0.29.18
Short description: Read contract for role-reference-tax-auditor.
File: api-contract.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial contract for GET /api/reference/tax-regions/fetchall.
-->

Reference for `role-reference-tax-auditor`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

JWT is acquired via `POST /api/auth/bot/token` (see `role-basic`).

The catalog bundle gate applies: Products or Services must be enabled. Both disabled is HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

## Response envelope

Success:

```json
{
  "success": true,
  "code": "REF_TAX-SUC-001",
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

| Operation | Route gate | Role grant |
|---|---|---|
| List tax regions and bindings | `reference:tax:read` | `reference:tax:read:all` |

## Field names

Request query parameters: none. Response fields are snake_case.

## GET /api/reference/tax-regions/fetchall

Script: `scripts/reference-tax-regions-list.sh`. Success `REF_TAX-SUC-001`.

```json
{
  "success": true,
  "code": "REF_TAX-SUC-001",
  "data": {
    "regions": [
      {"region_id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee", "region_name": "Example"}
    ],
    "categories": [],
    "bindings": [
      {
        "id": 12,
        "region_id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
        "region_name": "Example",
        "category_name": "Standard",
        "vat_rate": 20
      }
    ]
  }
}
```

`data.regions` lists every item of the regions dictionary. `region_name` is the English label, otherwise the Russian label, otherwise the item code. `data.categories` is always `[]`. `vat_rate` is an integer 0..99 or `null`.

## Error codes

| Code | HTTP | Meaning |
|---|---|---|
| `AUT-ERR-401` | 401 | Missing or expired JWT. Re-auth via `role-basic`. |
| `AZN-ERR-403` | 403 | Caller lacks `reference:tax:read`. |
| `CAT-ERR-403-MODULE-DISABLED` | 403 | Products and Services are both disabled. |
| `SYS-ERR-500` | 500 | Server failure. |

## Non-goals

- `POST /api/reference/tax-regions/update`
- Region dictionary item CRUD (`role-basic` reads items; dictionary administration is a different skill)
