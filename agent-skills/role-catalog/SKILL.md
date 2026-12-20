---
name: role-catalog
description: >
  Browses catalog sections, products, product lines, and services, inspects
  offerings, prices, VAT, and dynamic forms, and orders a service with an
  optional deferred attachment upload. Use when an authenticated user or bot
  reads the consumer catalog or submits a service order.
last_release: "0.29.16"
compatibility: Requires bash, curl, and jq. Self-contained: ships vendored auth helpers under scripts/_lib/ synced from role-basic.
required_environment_variables:
  - name: BASE_URL
    prompt: Instance base URL (for example https://example.com)
    help: No trailing slash. Scripts strip one trailing slash.
    required_for: full functionality
  - name: API_KEY
    prompt: Bot API key in bkey_<key_id>_<secret> format
    help: Issued once in Admin, Org, Bot Editor, Credentials. Never paste it into chat.
    required_for: full functionality
  - name: TLS_INSECURE
    prompt: Set to 1 to skip TLS verification
    help: Optional. When 1/true/yes/on, curl receives -k. Prefer CA_CERT_FILE.
    required_for: self-signed deployments
  - name: CA_CERT_FILE
    prompt: Path to a PEM CA certificate
    help: Optional. When set, curl receives --cacert and TLS_INSECURE is ignored.
    required_for: private CA deployments
  - name: RESOLVE
    prompt: curl --resolve entries (host:port:address, comma or space separated)
    help: Optional. Passed as one --resolve per entry on API calls and presigned storage transfers.
    required_for: split-horizon or lab DNS
  - name: AGENT_HOME
    prompt: Directory for role.env and the token cache
    help: Optional. Defaults to ~/.agent-skills.
    required_for: non-default home layout
---

# role-catalog

<!--
version: 0.29.16
Short description: Consumer catalog browse, pricing, VAT, offerings, and service orders for any active account.
File: SKILL.md
Last release: 0.29.16

Changes in v0.29.16:
- Role composition names design-time administration as role-admin-app-products-*, role-admin-app-services-*, and role-admin-app-forms-*.

Changes in v0.29.14:
- Initial skill for the 12 /api/catalog routes: init, section content, product, product line, service, offerings, create order, submit draft, delete draft, pricelist items, VAT rates, and items by codes.
- Orders send answers plus deferSubmit. requested_for is an answers key. Attachment upload uses role-basic on entity_type service_order.
-->

Consumer catalog for any active authenticated account. Run the scripts in this directory. Do not retype them. Install by direct download or by `base64 -d | tar xz` of the pack bundle.

There is no catalog RBAC permission. `RequireActiveUser` is the only account gate. An inactive account is HTTP 403 `AZN-ERR-403` with no `meta.required`. A missing JWT is HTTP 401 `AUT-ERR-401`. The wrapper re-authenticates once.

## Role composition

Install `role-basic` beside this skill. Add `role-work-service-requests` only when the same agent also tracks the service request that Work opens after a submitted order. Design-time product, service, and form administration stays in the `role-admin-app-products-*`, `role-admin-app-services-*`, and `role-admin-app-forms-*` skills.

| Skill | Owns |
| --- | --- |
| `role-basic` | JWT, `auth-location-get.sh`, `auth-location-regions.sh`, `auth-location-update.sh`, `reference-dictionary-items.sh`, `core-search-users.sh`, `attachments-upload-flow.sh` |
| `role-catalog` | The 12 scripts below |
| `role-work-service-requests` | The Work request created from `catalog.service_order.submitted`. This skill does not read that request |

## Gates

Every `/api/catalog/*` route requires an active caller and the catalog bundle. The bundle is on when `Application.System.Modules` / `products.module.enabled` or `services.module.enabled` is true. Missing or non-boolean values default to true. When both are false the response is HTTP 403 `CAT-ERR-403-MODULE-DISABLED`.

Service details, offerings, create, submit, and draft delete also require `services.module.enabled`. When that flag is false those five routes return HTTP 403 `ADM_SRV-ERR-403-MODULE-DISABLED`. Section content still succeeds and returns `services: []`.

Section lists and reads use Visibility entity type `catalog_section`. Init returns only sections the caller may read. A section id the caller cannot read still returns HTTP 200 `CAT-SUC-002` with empty arrays.

Six routes need a resolved `location_id`. When `GET /api/auth/location` has `data.location` null, those six return HTTP 428 `CAT-ERR-002`. Init does not. It returns `region_set: false` and still lists readable sections. Service read, offerings, and the three order routes do not check `location_id`.

A service in `planned_maintenance` or `emergency_maintenance` can be read and its offerings can be listed. Creating an order requires `status` `active`. A maintenance service is HTTP 404 `CAT-ERR-001` on create.

## Scope

The section content path is `/api/catalog/sections/<section_uuid>/content`. The handler's empty-id branch is not a URL. Do not call `/api/catalog/sections//content`.

| Method and path | Script | `location_id` |
| --- | --- | --- |
| `GET /api/catalog/init` | `catalog-init.sh` | no (`region_set`) |
| `GET /api/catalog/sections/:sectionId/content` | `catalog-section-content.sh` | yes, else 428 `CAT-ERR-002` |
| `GET /api/catalog/products/:productId` | `catalog-product-get.sh` | yes, else 428 `CAT-ERR-002` |
| `GET /api/catalog/product-lines/:lineId` | `catalog-product-line-get.sh` | yes, else 428 `CAT-ERR-002` |
| `GET /api/catalog/services/:serviceId` | `catalog-service-get.sh` | no |
| `GET /api/catalog/services/:serviceId/offerings` | `catalog-service-offerings.sh` | no |
| `POST /api/catalog/services/:serviceId/offerings/:offeringId/orders` | `catalog-order-create.sh` | no |
| `POST /api/catalog/orders/:orderId/submit` | `catalog-order-submit.sh` | no |
| `DELETE /api/catalog/orders/:orderId` | `catalog-order-draft-delete.sh` | no |
| `POST /api/catalog/pricelist/items` | `catalog-pricelist-items.sh` | yes, else 428 `CAT-ERR-002` |
| `POST /api/catalog/vat-rates` | `catalog-vat-rates.sh` | yes, else 428 `CAT-ERR-002` |
| `POST /api/catalog/items/by-codes` | `catalog-items-by-codes.sh` | yes, else 428 `CAT-ERR-002` |

`:serviceId` is the public id `svc-` plus 5 hex characters, or the row UUID. Section cards put the row UUID in `service_id`. `:offeringId` and `:orderId` are UUIDs. `:sectionId`, `:productId`, and `:lineId` are UUIDs.

## Script map

Paths below are `role-catalog/scripts/` when this skill is installed beside `role-basic`.

| Script | Signature |
| --- | --- |
| `catalog-init.sh` | `[--language LANG]` |
| `catalog-section-content.sh` | `<section_uuid> [--language LANG] [--search TEXT] [--page N] [--items-per-page N] [--sort-by name\|product_code\|price] [--sort-desc]` |
| `catalog-product-get.sh` | `<product_uuid> [--language LANG]` |
| `catalog-product-line-get.sh` | `<line_uuid> [--section-id UUID] [--language LANG]` |
| `catalog-service-get.sh` | `<service_id> [--language LANG]` |
| `catalog-service-offerings.sh` | `<service_id> [--language LANG]` |
| `catalog-order-create.sh` | `<service_id> <offering_uuid> (<payload.json>\|--payload-file <body.json>\|--answers-file <answers.json>\|-) [--defer-submit] [--requested-for <user_uuid>]` |
| `catalog-order-submit.sh` | `<order_uuid>` |
| `catalog-order-draft-delete.sh` | `<order_uuid>` |
| `catalog-pricelist-items.sh` | `<item_code> [item_code...]` or `--file <json>` |
| `catalog-vat-rates.sh` | `<product_uuid> [product_uuid...]` or `--file <json>` |
| `catalog-items-by-codes.sh` | `<item_code> [item_code...] [--language LANG]` or `--file <json> [--language LANG]` |

`--help` on every script exits 0. Query names are `language`, `search`, `page`, `itemsPerPage`, `sortBy`, `sortDesc`, and `sectionId`. `sortBy` is `name` (default), `product_code`, or `price`. `sortDesc=true` is descending. `page` defaults to 1. `itemsPerPage` defaults to 25 and is clamped to 1..100 by the server; the script refuses a value outside that range. Search matches product code, name, and short description only.

Request bodies use `itemCodes`, `productIds`, `answers`, and `deferSubmit`. `requested_for` is inside `answers`, not a sibling of it. Response rows are snake_case. `data.productsPagination` is camelCase: `totalItems`, `totalPages`, `currentPage`, `itemsPerPage`. Do not copy `order_number` or `list_price` into a request body.

## Playbooks

`set -euo pipefail` is assumed. Do not call `curl` yourself. Paths are from `agent-skills/` with `role-basic` installed beside this skill.

### 1. First region, after `428 CAT-ERR-002` or a null location

```bash
LOC="$(bash role-basic/scripts/auth-location-get.sh)"
CURRENT="$(printf '%s' "$LOC" | jq -r '.data.location // empty')"
if [[ -z "$CURRENT" || "$CURRENT" == "null" ]]; then
  REGIONS="$(bash role-basic/scripts/auth-location-regions.sh)"
  REGION_ID="$(printf '%s' "$REGIONS" | jq -r '.data.regions[0] // empty')"
  [[ -n "$REGION_ID" && "$REGION_ID" != "null" ]] || exit 1
  bash role-basic/scripts/auth-location-update.sh "$REGION_ID"
fi
bash role-catalog/scripts/catalog-init.sh
```

Pick `REGION_ID` from `data.regions`. An id that is not in that list is HTTP 400 `VAL-ERR-400`. Success on all three location scripts is `LOC-SUC-001`.

### 2. Browse and price

```bash
INIT="$(bash role-catalog/scripts/catalog-init.sh --language english)"
SECTION_ID="$(printf '%s' "$INIT" | jq -r '.data.sections[0].id')"
PAGE="$(bash role-catalog/scripts/catalog-section-content.sh "$SECTION_ID" --search "vpn" --page 1 --items-per-page 25 --sort-by name)"
PRODUCT_ID="$(printf '%s' "$PAGE" | jq -r '.data.products[0].product_id // empty')"
LINE_ID="$(printf '%s' "$PAGE" | jq -r '.data.product_lines[0].line_id // empty')"
SERVICE_ID="$(printf '%s' "$PAGE" | jq -r '.data.services[0].service_id // empty')"
[[ -n "$PRODUCT_ID" ]] && bash role-catalog/scripts/catalog-product-get.sh "$PRODUCT_ID"
[[ -n "$LINE_ID" ]] && bash role-catalog/scripts/catalog-product-line-get.sh "$LINE_ID" --section-id "$SECTION_ID"
[[ -n "$SERVICE_ID" ]] && bash role-catalog/scripts/catalog-service-get.sh "$SERVICE_ID"
bash role-catalog/scripts/catalog-pricelist-items.sh "SKU-1" "SKU-2"
bash role-catalog/scripts/catalog-vat-rates.sh "$PRODUCT_ID"
bash role-catalog/scripts/catalog-items-by-codes.sh "SKU-1" --language english
```

`data.services[].service_id` is the row UUID. `catalog-service-get.sh` also accepts `svc-` plus 5 hex characters. A card with `status` `planned_maintenance` or `emergency_maintenance` is readable and not orderable. Pricelist omits unknown codes and returns `CAT-SUC-004`. A region with no active price list is HTTP 404 `CAT-ERR-001` on pricelist items. VAT returns every requested id; a missing rate is JSON `null` (`CAT-SUC-006`). Items-by-codes omits codes that are not in the caller's region and a readable active section (`CAT-SUC-007`).

### 3. Read the offering form, then fill answers

```bash
OFFERS="$(bash role-catalog/scripts/catalog-service-offerings.sh "$SERVICE_ID" --language english)"
OFFERING_ID="$(printf '%s' "$OFFERS" | jq -r '.data.offerings[0].id')"
DICT_ID="$(printf '%s' "$OFFERS" | jq -r '.data.offerings[0].definition.form.fields[] | select(.type=="reference") | .dictionaryId' | head -n 1)"
bash role-basic/scripts/reference-dictionary-items.sh "$DICT_ID" --query "ops" --limit 50 --include-ids "$KNOWN_ITEM_UUID"
bash role-basic/scripts/core-search-users.sh "ada" --limit 20
```

`definition.form.tabs[]` is `{key, label}`. Each field's `tabKey` names one of those keys. When `tabs` is empty or omitted, ignore `tabKey`. A field with `type` `section` is a layout heading. Do not put it in `answers`. `answers` is one flat object keyed by `field.key`.

Enabled custom fields: `text` and `textarea` are strings within `maxLength`; `number` is a number inside `min`/`max`; `date` is `YYYY-MM-DD`; `select` is an option `id`; `checkbox` is a boolean. A `reference` field with `bindingMode` omitted or `linked` takes the item UUID (`multiple: true` takes an array of UUIDs). `snapshot` may be sent as that same UUID; the server rewrites it from the dictionary. Resolve options with `reference-dictionary-items.sh`. `--query`, `--limit`, and `--include-ids` apply only when the dictionary is entity-backed (`groups` or `organizations`). A static dictionary ignores them.

Core answer keys, when the field is enabled: `title` (required non-empty string), `description`, `urgency` and `impact` (`low`, `medium`, `high`, `critical`; urgency is applied only when `allowRequesterUrgency` is true), `quantity` (positive whole number), `watch_list` (usernames, and only when `allowRemoveDefaultWatchers` is true), `requested_for` (UUID of an active standard account or bot). Resolve `requested_for` with `core-search-users.sh` and send `data` user id, not a username. Omit `requested_for` to leave the beneficiary unset. Do not send an `attachments` answer. Files use playbook 5.

A bad custom answer is HTTP 400 `VAL-ERR-400` with `meta.reason` and `meta.field`. A dictionary the caller cannot read uses `reason` `answer_dictionary_forbidden`. An unknown item uses `answer_invalid_reference`. A missing required custom field uses `answer_required`.

### 4. Submit an order immediately

```bash
cat > /tmp/order-answers.json <<'EOF'
{"title":"VPN access","description":"Laptop setup","urgency":"low"}
EOF
bash role-catalog/scripts/catalog-order-create.sh "$SERVICE_ID" "$OFFERING_ID" \
  --answers-file /tmp/order-answers.json \
  --requested-for "$BENEFICIARY_USER_UUID"
```

The body is `{"answers":{...},"deferSubmit":false}`. Success is HTTP 200 `CAT-SUC-011` with `data.id`, `data.order_number`, and `meta.order_number`. If the form has an enabled required `attachments` field, immediate create is HTTP 400 `VAL-ERR-400` with `meta.reason` `required` and `meta.field` `attachments`. Use playbook 5.

### 5. Order with attachments, or abort the draft

```bash
DRAFT="$(bash role-catalog/scripts/catalog-order-create.sh "$SERVICE_ID" "$OFFERING_ID" \
  --answers-file /tmp/order-answers.json --defer-submit)"
ORDER_ID="$(printf '%s' "$DRAFT" | jq -r '.data.id')"
bash role-basic/scripts/attachments-upload-flow.sh service_order "$ORDER_ID" ./laptop-photo.png
bash role-catalog/scripts/catalog-order-submit.sh "$ORDER_ID"
```

`--defer-submit` sends `deferSubmit: true` and returns `CAT-SUC-012`. No `catalog.service_order.submitted` event is written yet. Upload with `entity_type` `service_order` and `data.id`. Then `catalog-order-submit.sh` returns `CAT-SUC-011`. Submit with no files, when attachments are required, is HTTP 400 `VAL-ERR-400` `meta.field` `attachments`.

Abort instead of submit:

```bash
bash role-catalog/scripts/catalog-order-draft-delete.sh "$ORDER_ID"
```

Delete returns `CAT-SUC-013` and `data.deleted_id`, and removes the draft files. Only the requester can submit or delete. Another caller gets HTTP 404 `CAT-ERR-001`. A submitted order is HTTP 409 `CAT-ERR-003` on submit and on delete.

## References

- [Catalog API contract](references/api-contract.md) — envelopes, bodies, and error codes for all 12 routes
- `role-basic` — location, dictionaries, user search, and `service_order` uploads
