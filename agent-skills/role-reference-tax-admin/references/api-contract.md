# API contract — role-reference-tax-admin

<!--
version: 0.29.18
Short description: Write contract for role-reference-tax-admin.
File: api-contract.md
Last release: 0.29.18

Changes in v0.29.18:
- Initial contract for POST /api/reference/tax-regions/update and the upsert helper.
-->

Reference for `role-reference-tax-admin`.

All routes below are protected and require:

```http
Authorization: Bearer <JWT>
```

The catalog bundle gate applies: Products or Services must be enabled. Both disabled is HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

Reads of the current binding set are documented in `role-reference-tax-auditor`. The upsert helper calls `GET /api/reference/tax-regions/fetchall` itself.

## Response envelope

Success:

```json
{
  "success": true,
  "code": "REF_TAX-SUC-002",
  "data": {}
}
```

Failure:

```json
{
  "success": false,
  "code": "REF_TAX-ERR-001"
}
```

## Permissions

| Operation | Route gate | Role grant |
|---|---|---|
| Update bindings for one region | `reference:tax:update` | `reference:tax:update:all` |
| List bindings (upsert helper and auditor skill) | `reference:tax:read` | `reference:tax:read:all` |

## Field names

Request and success `data` on this write are snake_case, except `totalBindings` in the success payload, which is camelCase.

Do not mirror a GET response row back without keeping `id`, `category_name`, and `vat_rate`. Drop `region_id` and `region_name` from each binding; `region_id` belongs on the root object.

## POST /api/reference/tax-regions/update

Scripts: `scripts/reference-tax-region-update.sh` (requires `--replace-all`) and `scripts/reference-tax-region-upsert.sh`. Success `REF_TAX-SUC-002`.

```json
{
  "region_id": "aaaaaaaa-bbbb-cccc-dddd-eeeeeeeeeeee",
  "bindings": [
    {"id": 12, "category_name": "Standard", "vat_rate": 20},
    {"category_name": "Reduced", "vat_rate": 10},
    {"id": 15, "category_name": "Exempt", "vat_rate": null, "_delete": true}
  ]
}
```

Rules verified from the handler:

- `region_id` is required and must be a UUID of a regions-dictionary item. Unknown region is HTTP 404 `REF_TAX-ERR-002`.
- Empty `category_name` after trim, or `vat_rate` outside 0..99, is HTTP 400 `REF_TAX-ERR-001`.
- `vat_rate` may be omitted or null.
- An `id` that is not already on this region is HTTP 404 `REF_TAX-ERR-002`.
- Duplicate `category_name` for the same region is HTTP 409 `REF_TAX-ERR-003`.
- `_delete: true` with `id` deletes that row. `_delete` without `id` is treated as a normal binding and then fails the empty-name check if `category_name` is empty.
- After the submitted rows are applied, every existing id that was not mentioned is deleted. That is the full-set replace.

Success `data`:

```json
{
  "totalBindings": 2,
  "created": 1,
  "updated": 1,
  "deleted": 1,
  "bindings": [
    {"id": 12, "category_name": "Standard", "vat_rate": 20},
    {"id": 18, "category_name": "Reduced", "vat_rate": 10}
  ]
}
```

## Upsert helper

`reference-tax-region-upsert.sh` never sends a partial `bindings` array. It loads the current set, preserves untouched ids, applies one upsert or one confirmed delete, and posts the surviving set. A delete without `--confirm` does not call the API.

## Error codes

| Code | HTTP | Meaning |
|---|---|---|
| `REQ-ERR-001` | 400 | Body did not bind. Send `Content-Type: application/json`. |
| `VAL-ERR-001` | 400 | `region_id` missing or not a UUID. |
| `REF_TAX-ERR-001` | 400 | Empty category name or VAT rate outside 0..99. |
| `REF_TAX-ERR-002` | 404 | Unknown region, or binding `id` not on that region. |
| `REF_TAX-ERR-003` | 409 | Duplicate category name for the region. |
| `AUT-ERR-401` | 401 | Missing or expired JWT. |
| `AZN-ERR-403` | 403 | Caller lacks `reference:tax:update` (or `reference:tax:read` on the helper GET). |
| `CAT-ERR-403-MODULE-DISABLED` | 403 | Products and Services are both disabled. |
| `SYS-ERR-500` | 500 | Server failure. |

## Non-goals

- Shipping `GET /api/reference/tax-regions/fetchall` as a script in this skill
- Currency, pricing, or dictionary writes
