# Bot API key contract

<!--
version: 0.29.7
Short description: Admin org API-key list, issue, rotate, revoke, and delete contract.
File: api-contract.md
Last release: 0.29.7

Changes in v0.29.7:
- Initial contract for the six admin API-key routes. Self-service GET /bot/self/keys stays in role-basic.
- Rotate has no request body. Issue and rotate return data.token once.
-->

Reference for `role-admin-org-api-keys`.

Install this skill for `role.adminOrg.apiKeyOperator` (*Role API Key Operators*), `role.adminOrg.auditor` (*Role Organization Management Auditors*, list scripts only), or `role.adminOrg.admin` (*Role Organization Management Administrators*). Do not install it for `role.adminOrg.userHelpdesk`, `role.adminOrg.userAdmin`, `role.adminOrg.groupOperator`, or `role.adminOrg.organizationOperator`.

All routes below require:

```http
Authorization: Bearer <JWT>
```

The scripts obtain the JWT through `role-request.sh`. A `401` or `AUT-ERR-401` is retried once after re-auth. Do not call `curl` against `/api/*` yourself.

## Envelope

Success:

```json
{"success": true, "code": "AKEY-SUC-001", "data": {"keys": [], "total": 0}}
```

Failure:

```json
{"success": false, "code": "AKEY-ERR-002"}
```

Failure with detail (`AKEY-ERR-003`, and `AZN-ERR-403` when a permission base is known):

```json
{"success": false, "code": "AZN-ERR-403", "meta": {"required": "adminOrg:apikeys:manage_privileged"}}
```

List query names are camelCase: `page`, `itemsPerPage`, `sortBy`, `sortDesc`, `search`, `status`. Issue body fields are snake_case: `name`, `expires_at`. Response fields are snake_case. Do not send `expiresAt`, and do not copy response keys back into the issue body except `name`.

`data` is omitted when the handler passes a nil payload. Revoke and delete success therefore have no `data` field. That is not JSON `null`.

Every JSON body must send `Content-Type: application/json`. Rotate, revoke, and delete send no body.

## Key object

List, issue, and rotate share `ApiKeyListItem`. List rows fill every field the joins can fill. Issue and rotate return the row just inserted, so `bot_username`, `bot_display_name`, `issued_by_name`, the accountable-user names, `last_used_at`, `last_used_ip`, and `revoked_at` are JSON `null`. `bot_user_id`, `bot_is_privileged`, `name`, `token_prefix`, `status` (`active`), `created_at`, and `expires_at` are set. The new id is `id`. There is no `key_id` field.

| Field | Meaning |
| --- | --- |
| `id` | Key UUID |
| `bot_user_id` | Bot principal UUID |
| `bot_username` | Bot username, or null on issue/rotate |
| `bot_display_name` | Bot display name, or null on issue/rotate |
| `bot_is_privileged` | Active member of any active system group other than `role.users.registered` |
| `name` | Label, at most 255 characters. The server stores the trimmed name |
| `token_prefix` | `bkey_` plus the first six hex characters of the secret. Not the secret |
| `status` | `active`, `expired`, or `revoked`. `revoked` wins when `revoked_at` is set |
| `issued_by_name` | Issuer username, or null on issue/rotate |
| `accountable_user_first_name` | Accountable standard profile, or null |
| `accountable_user_last_name` | Accountable standard profile, or null |
| `accountable_user_name` | Accountable username, or null |
| `created_at` | Insert time |
| `expires_at` | Effective expiry. May be earlier than a requested timestamp that was clamped |
| `last_used_at` | Last use, or null |
| `last_used_ip` | Last use address, or null |
| `revoked_at` | Revoke time, or null |

`data.token` on issue and rotate is `bkey_<key_uuid>_<64 hex characters>`. It is the only copy of the secret. Do not log it, write it to a file, or paste it into chat.

## Privileged bots and sysadmins

A bot is privileged when this predicate is true: active membership in an active system group whose name is not `role.users.registered`. `sysadmins` is one such group.

Issue and rotate call `checkAPIKeyCreatePermission`. Revoke and delete call `checkAPIKeyRevokePermission`.

| Bot | Issue / rotate | Revoke / delete |
| --- | --- | --- |
| Not privileged | `adminOrg:apikeys:create` | `adminOrg:apikeys:revoke` |
| Privileged | `adminOrg:apikeys:manage_privileged` | `adminOrg:apikeys:manage_privileged` |
| Active member of active `sysadmins` | The permission above, and the actor must be an active `sysadmins` member | Same |

The `sysadmins` check runs first and returns HTTP 403 `AKEY-ERR-007` with no `meta`. A privileged bot the actor may not manage returns HTTP 403 `AZN-ERR-403` with `meta.required` set to the single missing base (`adminOrg:apikeys:manage_privileged`, `adminOrg:apikeys:create`, or `adminOrg:apikeys:revoke`).

The route middleware is wider than the handler. Issue and rotate use `RequireAny` of `adminOrg:apikeys:create` and `adminOrg:apikeys:manage_privileged`. Revoke and delete use `RequireAny` of `adminOrg:apikeys:revoke` and `adminOrg:apikeys:manage_privileged`. A caller with neither base is HTTP 403 `AZN-ERR-403` and `meta.required` is the two bases joined by a comma, with no space. An apiKeyOperator holds create and revoke, so the route allows the call and the handler applies the privileged check. An auditor holds neither mutation base, so the route denies the call. List uses `Require` of `adminOrg:apikeys:read`. A list denial sets `meta.required` to `adminOrg:apikeys:read`.

Read is allowed for a privileged bot. `bot_is_privileged` is how a list shows that the next mutation needs `manage_privileged`.

## Policy the handlers read

Section `Application.Security.ApiKeys`, `is_public=false`. This skill does not update these keys.

| Key | Schema | Seeded value and default | Handler fallback |
| --- | --- | --- | --- |
| `max.key.lifetime.days` | integer 1..3650 | `365` | `365` when missing or not a positive number |
| `default.key.lifetime.days` | integer 1..3650 | `90` | `90` when missing or not a positive number |
| `max.active.keys.per.bot` | integer 1..10 | `2` | `2` when missing or not a positive number |

Omitted `expires_at` becomes now plus the default lifetime, then clamped to the max lifetime when the default is larger. A requested `expires_at` that is not strictly after the server clock is HTTP 400 `AKEY-ERR-005`. A requested `expires_at` after now plus the max lifetime is clamped to that max and the call succeeds. Read `data.key.expires_at`.

Active means `revoked_at` is null and `expires_at` is after now. Issue counts those rows and returns HTTP 409 `AKEY-ERR-003` with `meta.max` when the count is already at the cap. Rotate does not count them.

## `GET /api/admin/org/api-keys`

Permission `adminOrg:apikeys:read:all`. Success HTTP 200 `AKEY-SUC-001`.

Query:

| Name | Rule |
| --- | --- |
| `page` | Required integer `>= 1`. The script default is `1` |
| `itemsPerPage` | Required integer `1..100`. The script default is `20` |
| `sortBy` | Optional. Known keys: `name`, `token_prefix`, `bot`, `bot_username`, `accountable_user_name`, `status`, `created_at`, `last_used_at`, `expires_at`, `issued_by_name`, `last_used_ip`, `revoked_at`. Empty or unknown sorts by `created_at`. The script rejects unknown keys |
| `sortDesc` | Optional boolean. Omitted is ascending. The script sends `true` only with `--sort-desc`. `NULLS LAST` |
| `search` | Optional. `ILIKE` on bot username, key name, accountable username, accountable first name, and accountable last name |
| `status` | Optional, repeatable. `active`, `expired`, or `revoked`. Several values are OR-ed. `active` is not revoked and not yet expired. `expired` is not revoked and `expires_at` is not after now. `revoked` is `revoked_at` set |

A bind failure is HTTP 400 `ADM_ORG-ERR-001`. A failed validation (missing page, itemsPerPage out of range, or a status outside the three values) is HTTP 400 `VAL-ERR-001`.

`data.total` is the filtered count, not the page size. `data.keys` is the page.

## `GET /api/admin/org/bot/<bot_uuid>/keys`

Permission `adminOrg:apikeys:read:all`. Success HTTP 200 `AKEY-SUC-001`.

No query. Ordered by `created_at` descending. `data.total` is `len(data.keys)`. An empty list is success with `keys: []` and `total: 0`.

A bot UUID that does not parse is HTTP 400 `ADM_ORG-ERR-001`. A missing user, a user with no bot profile, or an account that is not `account_type=bot` is HTTP 404 `ADM_ORG-ERR-005`.

## `POST /api/admin/org/bot/<bot_uuid>/keys`

Success HTTP 200 `AKEY-SUC-002`.

```json
{"name": "ops", "expires_at": "2027-06-01T00:00:00Z"}
```

`name` is required, at most 255 characters. `expires_at` is optional. `null` and omission both use the default lifetime. The script omits the field when the caller does not pass it.

```json
{
  "success": true,
  "code": "AKEY-SUC-002",
  "data": {
    "key": {
      "id": "22222222-2222-4222-8222-222222222222",
      "bot_user_id": "11111111-1111-4111-8111-111111111111",
      "name": "ops",
      "token_prefix": "bkey_ab12cd",
      "status": "active",
      "bot_is_privileged": false,
      "expires_at": "2027-06-01T00:00:00Z",
      "created_at": "2026-12-09T12:00:00Z"
    },
    "token": "bkey_<key_uuid>_<secret>"
  }
}
```

The token in that example is a shape, not a usable key. Pointer fields that the insert does not fill are present as JSON `null`, not omitted. The example leaves those keys out. Issue publishes `users.bot.api_key_issued`. It does not bump `token_version`.

A bad bot UUID is HTTP 400 `ADM_ORG-ERR-001`. A body that is not the expected object, or a name that fails `required,max=255`, is HTTP 400 `AKEY-ERR-001`. A bad key path is not used on this route.

## `POST /api/admin/org/bot/<bot_uuid>/keys/<key_uuid>/rotate`

Success HTTP 200 `AKEY-SUC-003`. Same `data` shape as issue: `data.key` is the new key, `data.token` is its one-time secret.

`RotateBotKey` does not bind a body. The replacement name is the name stored on the named key. Expiry is the default lifetime, clamped to the max lifetime. The script sends no body and refuses `--name`, `--expires-at`, and `--payload`.

When the named key is not yet revoked, the handler sets `revoked_at` and then inserts the replacement. When it is already revoked, the handler still inserts a replacement. The active-key cap is not checked. A missing key for that bot is HTTP 404 `AKEY-ERR-002`. A bot UUID that does not parse is HTTP 400 `ADM_ORG-ERR-001`. A key UUID that does not parse is HTTP 400 `AKEY-ERR-001`.

The handler publishes `users.bot.api_key_rotated`, commits, then bumps `token_version` and drops the L1 authz cache. That invalidates every active JWT for the bot. If the post-commit bump fails, the handler logs the error and still returns `AKEY-SUC-003`.

`data.key.id` is the new key. The UUID in the path is the old key.

## `POST /api/admin/org/bot/<bot_uuid>/keys/<key_uuid>/revoke`

Success HTTP 200 `AKEY-SUC-004`. The envelope has no `data` field.

The first revoke sets `revoked_at` and `revoked_by`, increments `token_version` in the same transaction, publishes `users.bot.api_key_revoked`, commits, then drops the L1 authz cache. Existing JWTs for that bot fail with `AUT-ERR-401`. A different key that is still active can exchange a new JWT. A revoke of a key that is already revoked is the same success code and does not bump `token_version` again and does not publish again.

A missing key is HTTP 404 `AKEY-ERR-002`. UUID errors match rotate. If the cache drop fails, the handler logs it and still returns `AKEY-SUC-004`. The `token_version` change is already committed.

## `DELETE /api/admin/org/bot/<bot_uuid>/keys/<key_uuid>`

Success HTTP 200 `AKEY-SUC-005`. The envelope has no `data` field.

The row is deleted only when `revoked_at` is set or `expires_at` is not after now. An active key is HTTP 409 `AKEY-ERR-006`. A missing key is HTTP 404 `AKEY-ERR-002`. Delete publishes `users.bot.api_key_deleted` and drops the L1 authz cache. It does not bump `token_version`. UUID errors match rotate.

This is permanent. Revoke an active key first.

## Error codes

| Code | HTTP | When | What to do |
| --- | --- | --- | --- |
| `AKEY-SUC-001` | 200 | List succeeded | Read `data.keys` and `data.total`. No secret |
| `AKEY-SUC-002` | 200 | Key issued | Read `data.token` once. Do not log it or paste it into chat |
| `AKEY-SUC-003` | 200 | Key rotated | Same as issue. `data.key.id` is the new key |
| `AKEY-SUC-004` | 200 | Key revoked, including an already-revoked key | No `data`. Active JWTs for the bot are stale after a first revoke |
| `AKEY-SUC-005` | 200 | Revoked or expired key deleted | No `data`. The row is gone |
| `AKEY-ERR-001` | 400 | Issue body failed validation, or the key UUID did not parse | Fix `name` / `expires_at`, or the key UUID. There is no `AKEY-ERR-004` |
| `AKEY-ERR-002` | 404 | Key id is not a key of this bot | List the bot's keys and use `id` |
| `AKEY-ERR-003` | 409 | Issue would exceed `max.active.keys.per.bot`. `meta.max` is the cap | Revoke or wait for expiry. Rotate does not return this code |
| `AKEY-ERR-005` | 400 | `expires_at` is not after the server clock | Send a later RFC3339 timestamp, or omit it |
| `AKEY-ERR-006` | 409 | Delete of an active key | Revoke first, then delete |
| `AKEY-ERR-007` | 403 | Bot is in active `sysadmins` and the actor is not | Stop. `manage_privileged` does not bypass this |
| `ADM_ORG-ERR-001` | 400 | Bot UUID did not parse, or the list query did not bind | Fix the UUID or the query |
| `ADM_ORG-ERR-005` | 404 | Id is missing or is not a bot | Confirm the id with `core-search-users.sh --include-bots` |
| `VAL-ERR-001` | 400 | List query failed validation | Send `page` and `itemsPerPage` 1..100, and a known status |
| `AZN-ERR-403` | 403 | Missing permission, or the caller is inactive (`meta` absent for inactive) | Read `meta.required` when it is present |
| `AUT-ERR-401` | 401 | Missing, invalid, or stale JWT (`token_version` mismatch) | `role-request.sh` re-authenticates once. A revoked key cannot |
| `USR-ERR-404` | 404 | Caller principal no longer exists | Stop |
| `SYS-ERR-500` | 500 | Database or unexpected failure | The mutation is rolled back when it failed before commit |

## Non-goals

- `GET /api/admin/org/bot/self/keys` is an active bot reading its own metadata (`AKEY-SUC-001`). It is wrapped by `role-basic`. A non-bot receives `AZN-ERR-403`. The admin list is the route in this contract.
- `GET /api/admin/org/bot/<bot_uuid>` (`ADM_ORG-SUC-030`, `data.bot.is_privileged`) belongs to `role-admin-org-users`. Use it when the bot has zero keys.
- Account self-service routes under `/api/auth/bots` are a different surface, including their own issue and rotate handlers. This skill does not call them.
- Updating `Application.Security.ApiKeys` requires `system:settings:update:all`. This skill does not call `POST /api/admin/settings/update`.
