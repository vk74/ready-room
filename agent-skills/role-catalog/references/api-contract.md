# Catalog API contract

<!--
version: 0.29.14
Short description: HTTP contract for the 12 consumer catalog routes wrapped by role-catalog.
File: api-contract.md
Last release: 0.29.14

Changes in v0.29.14:
- Initial contract verified against back/src/modules/catalog: gates, Visibility, location precondition, maintenance read versus order refusal, and the 12 request and response shapes.
-->

Reference for `role-catalog`. Scripts obtain the JWT through `role-request.sh`. Do not call `curl` against `/api/*`.

Request JSON and query keys that the handlers read are camelCase, with one answer-key exception: `requested_for` lives inside `answers` and is snake_case because it is a form field key, not a body field. Response entities are snake_case. `data.productsPagination` is camelCase. Form `definition` keeps its stored camelCase (`tabKey`, `dictionaryId`, `bindingMode`, `maxLength`, `allowRequesterUrgency`). Do not copy response keys such as `order_number` or `list_price` into a request.

## Envelope

Success:

```json
{"success": true, "code": "CAT-SUC-001", "data": {}}
```

Failure:

```json
{"success": false, "code": "VAL-ERR-400", "meta": {"reason": "answer_required", "field": "site"}}
```

`meta` is omitted when the handler does not set it. Create and submit also return `meta.order_number` on success. HTTP status is 200 for every `CAT-SUC-*` code below.

## Gates

Applied in order. There is no catalog permission key.

| Gate | Failure |
| --- | --- |
| JWT | HTTP 401 `AUT-ERR-401`. The wrapper re-authenticates once |
| Inactive account (`RequireActiveUser`) | HTTP 403 `AZN-ERR-403` with no `meta.required` |
| Catalog bundle off | HTTP 403 `CAT-ERR-403-MODULE-DISABLED` |
| Services module off, on the five service routes only | HTTP 403 `ADM_SRV-ERR-403-MODULE-DISABLED` |
| Standard per-IP limit | HTTP 429 `RTE-ERR-429` with `meta.retryAfter`. The wrapper sleeps and retries at most twice |

The catalog bundle is `Application.System.Modules` / `products.module.enabled` OR `services.module.enabled`. A missing or non-boolean value defaults to true. Both false blocks every `/api/catalog/*` route.

The five service routes are service details, offerings, create order, submit, and draft delete. They add `services.module.enabled`. Section content does not. When services are off it returns `services: []` and still returns products and product lines.

Visibility entity type is `catalog_section`. Init lists only active sections the caller may read (`any_sections` is true when any section row exists, including ones the caller cannot read). A product, product line, service, offering, or order is reachable only when that record is placed in a readable active section. An unreadable section on section content is still HTTP 200 `CAT-SUC-002` with empty `products`, `product_lines`, and `services`, and `any_placements: false`. The same shape is used for a readable section that has no placements. Take section ids from init.

## Region precondition

`location_id` must resolve to a regions-dictionary item. Otherwise these six routes return HTTP 428 `CAT-ERR-002`:

- `GET /api/catalog/sections/:sectionId/content`
- `GET /api/catalog/products/:productId`
- `GET /api/catalog/product-lines/:lineId`
- `POST /api/catalog/pricelist/items`
- `POST /api/catalog/vat-rates`
- `POST /api/catalog/items/by-codes`

`GET /api/catalog/init` does not return 428. `data.region_set` is false, and `region`, `pricelist`, and `language` are omitted. Sections are still returned. Service details, offerings, create, submit, and draft delete do not check `location_id`.

Set the region with `role-basic`: `auth-location-get.sh`, `auth-location-regions.sh`, `auth-location-update.sh` (`POST /api/auth/location/update` body `{"location":"<uuid>"}`).

`POST /api/catalog/pricelist/items` has a second failure: region resolved but no active price list for that region is HTTP 404 `CAT-ERR-001`.

## Maintenance

Service details and offerings include `active`, `planned_maintenance`, and `emergency_maintenance`, and only when the service is placed in a readable active section. Section cards use the same three statuses, and only when the services module is on.

Create order adds `s.status = active`. A maintenance service, a hidden service, or an offering without an active form version is HTTP 404 `CAT-ERR-001`. Offerings can still be listed for a maintenance service. Do not treat a successful offerings call as permission to order.

## Validation meta

HTTP 400 `VAL-ERR-400` carries `meta.reason` and `meta.field` when the dynamic-form checker fails. Other 400s from these handlers omit `meta`.

| `meta.reason` | When |
| --- | --- |
| `answer_required` | Enabled required custom field is missing or empty |
| `answer_not_string` | Text, textarea, or select answer is not a string |
| `answer_too_long` | Text or textarea exceeds `maxLength` (Unicode code points) |
| `answer_option_invalid` | Select value is not an option `id` |
| `answer_not_boolean` | Checkbox is not a boolean |
| `answer_not_number` | Number is not numeric |
| `answer_below_min` / `answer_above_max` | Number is outside `min` / `max` |
| `answer_invalid_date` | Date is not a real `YYYY-MM-DD` inside the field offsets |
| `answer_invalid_reference` | Reference value is the wrong shape or not a selectable dictionary item |
| `answer_dictionary_forbidden` | The caller cannot read that reference dictionary |
| `required` | `meta.field` is `attachments`: immediate create, or submit, while the enabled attachments field is required and no file is stored |

A missing `title`, a non-object `answers` value, or a `requested_for` value that is not the UUID of an active standard or bot account is HTTP 400 `VAL-ERR-400` with no `meta`. A create body that is not JSON is HTTP 400 `REQ-ERR-001`.

HTTP 409 `CAT-ERR-003` means the order is already submitted. Submit and draft delete both use it. A non-owner or a missing order is HTTP 404 `CAT-ERR-001`, not 403.

## `GET /api/catalog/init`

Query: `language` (optional). An unknown language falls back to `Application.RegionalSettings` / `fallback.language`.

`CAT-SUC-001`:

```json
{
  "region_set": true,
  "region": {"id": "<region-item-uuid>", "name": "North"},
  "pricelist": {"currency_code": "USD", "currency_symbol": "$", "rounding_precision": 2},
  "language": {"allowed": ["english", "russian"], "fallback": "english"},
  "sections": [
    {"id": "<uuid>", "translation_key": "Network", "description": null, "icon_name": null, "color": null, "order": 1}
  ],
  "any_sections": true
}
```

`translation_key` is the localized name, or the key when no translation row exists. `region`, `pricelist`, and `language` are omitted when `region_set` is false. `pricelist` is also omitted when the region has no currency metadata.

## `GET /api/catalog/sections/:sectionId/content`

Path `sectionId` is required. Echo will not route `/api/catalog/sections//content`. The Go branch for an empty id is not a public URL. Send the UUID from `data.sections[].id`.

Query:

| Name | Rule |
| --- | --- |
| `language` | Optional. Same fallback as init |
| `search` | Optional. Case-insensitive substring on product code, name, and short description. Does not filter lines or services |
| `page` | Optional. Default 1. Values below 1 become 1 |
| `itemsPerPage` | Optional. Default 25. Values outside 1..100 become 25 |
| `sortBy` | Optional. `name` (default), `product_code`, or `price`. Anything else becomes `name` |
| `sortDesc` | Optional. The string `true` sorts descending. Any other value is ascending |

There is no `limit`, `sort`, or `type` parameter.

`CAT-SUC-002`:

```json
{
  "products": [
    {"product_id": "<uuid>", "product_code": "SKU-1", "name": "VPN", "short_description": null, "list_price": 10.0}
  ],
  "productsPagination": {"totalItems": 1, "totalPages": 1, "currentPage": 1, "itemsPerPage": 25},
  "product_lines": [
    {"line_id": "<uuid>", "line_code": "LINE-1", "name": "Access", "short_description": null, "products_count": 2}
  ],
  "services": [
    {"service_id": "<row-uuid>", "name": "Access", "short_description": null, "status": "active", "icon_name": null}
  ],
  "any_placements": true
}
```

`service_id` on a card is `app.services.id` (UUID), not the public `svc-` id. `products_count` counts active card products in the caller's region. Prices come from the active regional price list (`item_type` `product`) and are null when that code is absent. Product lines and services are returned only for a real section id, not paginated. `any_placements` is omitted only in the unreachable empty-id branch; a real section always includes it.

## `GET /api/catalog/products/:productId`

Path `productId` is the product UUID. Query: `language`.

`CAT-SUC-003` data: `product_id`, `product_code`, `name`, `short_description`, `long_description`, `tech_specs`, `list_price`, `vat_rate`, `currency` (`code`, `symbol`, `precision`), `owner`, `technical_owner`, `commercial_owner` (each `first_name`, `last_name`, `display_name`), `specialist_groups`, `specialist_users`, `options`, `linked_kb_articles`, `created_at`.

An option has `option_product_id`, `name`, `product_code`, `short_description`, `long_description`, `relation_kind` (`optional` or `required`), `units_count`, `max_units_count`, `list_price`, `vat_rate`.

A linked KB article has `article_id`, `short_id`, `title`, `tree_id`, `tree_name`, and only when the caller can read that tree. Not in the caller's region, not active, or not in a readable section: HTTP 404 `CAT-ERR-001`.

## `GET /api/catalog/product-lines/:lineId`

Path `lineId` is the line UUID. Query: `language`, and optional `sectionId` (camelCase). With `sectionId`, the line must be placed in that section and the caller must be able to read it. Without it, the line must be placed in some readable active section. A miss is HTTP 404 `CAT-ERR-001`.

`CAT-SUC-008` data: `line_id`, `line_code`, `name`, `short_description`, `long_description`, `products` (the same card shape as section content, priced for the caller's region).

## `GET /api/catalog/services/:serviceId`

Path `serviceId` is `svc-` plus 5 hex characters, or the row UUID. The comparison is exact, so the scripts send lowercase. Query: `language`. Unlike the product routes, an empty language is `english` and the fallback language is `english`, not the regional fallback setting.

`CAT-SUC-005` data: `id` (row UUID), `name`, `status`, `description_long`, `purpose`, `icon_name`, `created_at`, `roles` (`owner`, `technical_owner`, `dispatcher` usernames), `support` (`tier1`, `tier2`, `tier3` group names). The public `svc-` id is not in this payload. Not visible: HTTP 404 `CAT-ERR-001`. Does not require `location_id`.

## `GET /api/catalog/services/:serviceId/offerings`

Same `serviceId` rule and the same `language` default as service details. No `location_id` check.

`CAT-SUC-009`:

```json
{
  "offerings": [
    {
      "id": "<form-uuid>",
      "service_id": "<service-row-uuid>",
      "title": "VPN access",
      "subject": null,
      "form_version_id": "<uuid>",
      "form_version_number": 3,
      "definition": {"form": {"tabs": [], "fields": []}, "allowRequesterUrgency": false},
      "order": 1,
      "estimated_minutes": null,
      "updated_at": "2026-01-01T00:00:00Z"
    }
  ]
}
```

An offering is a `service_request` work-item form with an active current version, bound to a service in `active`, `planned_maintenance`, or `emergency_maintenance`, placed in a readable active section. `estimated_minutes` sums literal `estimated_effort_minutes` on matching catalog-order processes, or null. An empty `offerings` array is success, not 404.

### Form definition and answers

`definition.form.tabs` is `{key, label}`. `label` is a language map (`english`, `russian`, ...). `field.tabKey` assigns the field to a tab. Tabs do not change the answer document.

`field.type` `section` is a layout heading. It stores no answer. Skip it when building `answers`.

Other field types: `text`, `textarea`, `number`, `date`, `select`, `checkbox`, `attachments`, `watchlist`, `reference`. `field.key` is the answers key. `enabled` omitted means true. `required` applies to enabled custom fields.

`reference` uses `dictionaryId`. `bindingMode` omitted means `linked`. `multiple` omitted means false. Linked answers are an item UUID, or an array of UUIDs. Snapshot answers are stored as `{id, code, label, path?}`, and a UUID (or `{id}`) is accepted on create because the handler loads the dictionary catalog and rewrites the snapshot. Load items with `role-basic` `reference-dictionary-items.sh`. Pass `--query`, `--limit` (1..100), and `--include-ids` only for an entity-backed dictionary.

`select` answers are the option `id`, not the label. `date` is `YYYY-MM-DD`. `checkbox` is boolean.

Core keys the create handler reads from `answers`:

| Key | Rule |
| --- | --- |
| `title` | Required. Non-empty string after trim. Missing title is `VAL-ERR-400` with no `meta` |
| `description` | Optional string. Blank is stored as absent |
| `urgency` | `low`, `medium`, `high`, or `critical`, and only when `allowRequesterUrgency` is true. Otherwise the form default, or `low` |
| `impact` | Same ladder, and only when the impact field is enabled. Otherwise the form default, or absent |
| `quantity` | Positive whole number. Zero, fractions, and non-numbers are dropped, not rejected |
| `watch_list` | Usernames. Used only when `allowRemoveDefaultWatchers` is true. Otherwise the form's `defaultWatchers` are used. Stored user ids are resolved by the server |
| `requested_for` | Optional UUID of an active `standard` or `bot` account. Null, missing, or `""` means unset. Any other value is `VAL-ERR-400` with no `meta`. Resolve the id with `core-search-users.sh` |
| `attachments` | Not an answer. A required enabled attachments field forces `deferSubmit: true`, then file upload, then submit |

## `POST /api/catalog/services/:serviceId/offerings/:offeringId/orders`

`serviceId` is `svc-` plus 5 hex characters or the row UUID. `offeringId` is the offering `id` UUID. A bad offering id is HTTP 400 `VAL-ERR-400`.

```json
{
  "answers": {
    "title": "VPN access",
    "description": "Laptop setup",
    "requested_for": "<user-uuid>"
  },
  "deferSubmit": false
}
```

`answers` missing or JSON `null` becomes `{}`, which then fails the title check. An array or scalar `answers` is `VAL-ERR-400`. `deferSubmit` is camelCase. Omitted means false.

`deferSubmit: false` inserts the order with `submitted_at` set and publishes `catalog.service_order.submitted` in the same transaction. Success `CAT-SUC-011`:

```json
{"id": "<order-uuid>", "order_number": "SO-1"}
```

`meta.order_number` repeats the number. `deferSubmit: true` inserts a draft (`submitted_at` null), does not publish the event, and returns `CAT-SUC-012` with the same `data` and `meta`. The caller must be the requester to submit or delete that draft later.

Not found, not active, or not in a readable section: HTTP 404 `CAT-ERR-001`.

## `POST /api/catalog/orders/:orderId/submit`

No body. `orderId` is the draft UUID. A non-UUID is HTTP 400 `VAL-ERR-400`.

The caller must be `requester_user_id`. Anyone else, or a missing id, is HTTP 404 `CAT-ERR-001`. Already submitted is HTTP 409 `CAT-ERR-003`.

Submit sets `submitted_at`, copies active `service_order` attachment refs into the event, and returns `CAT-SUC-011` with `data.id`, `data.order_number`, and `meta.order_number`. A required attachments field with zero files is HTTP 400 `VAL-ERR-400`, `meta.reason` `required`, `meta.field` `attachments`.

## `DELETE /api/catalog/orders/:orderId`

No body. Same owner and UUID rules as submit. Deletes the draft and its `service_order` files. `CAT-SUC-013`:

```json
{"deleted_id": "<order-uuid>"}
```

Already submitted is HTTP 409 `CAT-ERR-003`. There is no catalog GET for an order. After `CAT-SUC-011`, track the Work request with `role-work-service-requests` if that skill is installed. The order UUID is not a request id.

Files: `role-basic` `attachments-upload-flow.sh service_order <order_uuid> <file>`. Upload only while the order is a draft. Confirm returns before `catalog-order-submit.sh`.

## `POST /api/catalog/pricelist/items`

```json
{"itemCodes": ["SKU-1", "SKU-2"]}
```

`itemCodes` is required and must contain at least one string. There is no maximum on the struct. Empty or invalid JSON is HTTP 400 `VAL-ERR-400`.

`CAT-SUC-004`: `currency_code`, `currency_symbol`, `rounding_precision`, `items` (`item_code`, `list_price`). Only `item_type` `product` rows on the active regional price list are returned, ordered by code. Unknown codes are omitted. When nothing matches, currency metadata is still filled from the region when the region has it. No active price list: HTTP 404 `CAT-ERR-001`.

## `POST /api/catalog/vat-rates`

```json
{"productIds": ["<product-uuid>"]}
```

`productIds` is required and must contain at least one string. Send product UUIDs.

`CAT-SUC-006`: `vat_rates` is a map of product id to an integer rate or JSON `null` when that product has no rate in the caller's region. Every requested id is present.

## `POST /api/catalog/items/by-codes`

Body is the same `itemCodes` array as pricelist items. Query: `language` (optional, same fallback as init).

`CAT-SUC-007`: `items` of `item_code`, `item_type` (`product`), `name`, `short_description`, `long_description`, `list_price`, `vat_rate`, `currency_symbol`, `currency_precision`. A code is omitted when the product is not active, not in the caller's region, or not placed in a readable active section (standalone card or active product line). `item_type` is `product` only.

## Non-goals

This skill does not call admin product or service routes, Work request routes, or `GET` for a service order. It does not upload bytes itself. Presigned PUT stays in `role-basic` and must not send the JWT.
