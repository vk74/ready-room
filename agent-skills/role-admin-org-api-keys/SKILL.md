---
name: role-admin-org-api-keys
description: >
  Lists, issues, rotates, revokes, and deletes bot API keys.
  Use for a bot in role.adminOrg.apiKeyOperator, role.adminOrg.auditor
  (list only), or role.adminOrg.admin. Do not install this skill for
  role.adminOrg.userHelpdesk, role.adminOrg.userAdmin,
  role.adminOrg.groupOperator, or role.adminOrg.organizationOperator.
last_release: "0.29.7"
compatibility: Requires curl, jq, and network access to the running instance. Self-contained — auth helper scripts are vendored in scripts/_lib when the skill pack is built (set REQUEST_SCRIPT to override).
required_environment_variables:
  - name: BASE_URL
    prompt: Instance base URL (e.g. https://example.com or http://localhost:7070)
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
    prompt: Path to a PEM CA certificate for the endpoint
    help: Optional. Preferred over TLS_INSECURE for trusted self-hosted certs.
    required_for: custom/private CA deployments
  - name: AGENT_HOME
    prompt: Base directory for local agent cache and state
    help: Optional. Defaults to ~/.agent-skills; used by role-basic cache files.
    required_for: custom local runtime layout
---

# role-admin-org-api-keys

<!--
version: 0.29.7
Short description: List, issue, rotate, revoke, and delete bot API keys for organization API-key operators, auditors, and administrators.
File: SKILL.md
Last release: 0.29.7

Changes in v0.29.7:
- Initial skill: cross-bot list, per-bot list, issue, rotate, revoke, and delete.
- Rotate sends no body. The server copies the stored name and applies the default lifetime.
- data.token is returned once on issue and rotate and must not be logged or pasted into chat.
-->

Bot API keys for `role.adminOrg.apiKeyOperator` (*Role API Key Operators*), `role.adminOrg.auditor` (*Role Organization Management Auditors*, list only), and `role.adminOrg.admin` (*Role Organization Management Administrators*).

Run the scripts that ship in this skill directory. Do not recreate them by writing their source back out. Install the skill by direct download or, once the pack bundle exists, by `base64 -d | tar xz`.

## Who installs this skill

| Role | Display name | This skill |
| --- | --- | --- |
| `role.adminOrg.apiKeyOperator` | Role API Key Operators | Install. Read, issue, rotate, revoke, and delete keys for non-privileged bots. Holds `adminOrg:bots:read:all`. |
| `role.adminOrg.auditor` | Role Organization Management Auditors | Install. Use the two list scripts. Issue, rotate, revoke, and delete are denied: the role holds read and not create, revoke, or `manage_privileged`. |
| `role.adminOrg.admin` | Role Organization Management Administrators | Install, together with the set in [role-admin-org-admin](../role-admin-org-admin/SKILL.md). Holds every `adminOrg:*` permission, including `adminOrg:apikeys:manage_privileged:all`. |
| `role.adminOrg.userHelpdesk` | Role User Accounts Helpdesk | Do not install. No API-key permission. |
| `role.adminOrg.userAdmin` | Role User Accounts Administrators | Do not install. Bot lifecycle only. No API-key permission. |
| `role.adminOrg.groupOperator` | Role Group Operators | Do not install. |
| `role.adminOrg.organizationOperator` | Role Organization Operators | Do not install. |

`manage_privileged` is not enough for a bot that is an active member of the active `sysadmins` group. The actor must also be an active `sysadmins` member. Otherwise issue, rotate, revoke, and delete return `AKEY-ERR-007`.

## Role composition

Scopes are not duplicated.

1. `role-basic` — JWT exchange, directory search, and `GET /api/admin/org/bot/self/keys` (a bot reading its own key metadata). Find bots with `scripts/core-search-users.sh --include-bots`.
2. `role-admin-org-api-keys` — this skill.
3. Optional `role-admin-org-users` — `GET /api/admin/org/bot/<uuid>` when the bot has zero keys. `data.bot.is_privileged` is the same predicate as `bot_is_privileged` on a key row. Success code `ADM_ORG-SUC-030`. apiKeyOperator and auditor hold `adminOrg:bots:read:all`, so that read is allowed once the users skill is installed.

`role.adminOrg.admin` also installs `role-admin-org-users`, `role-admin-org-groups`, `role-admin-org-organizations`, and `role-admin-org-admin`. Do not add those four for an apiKeyOperator unless a separate task says so.

## Scope

| Script | Method and route | Success | Permission |
| --- | --- | --- | --- |
| `scripts/org-api-keys-list.sh` | `GET /api/admin/org/api-keys` | `AKEY-SUC-001` | `adminOrg:apikeys:read:all` |
| `scripts/org-bot-keys-list.sh` | `GET /api/admin/org/bot/<bot_uuid>/keys` | `AKEY-SUC-001` | `adminOrg:apikeys:read:all` |
| `scripts/org-bot-key-issue.sh` | `POST /api/admin/org/bot/<bot_uuid>/keys` | `AKEY-SUC-002` | `adminOrg:apikeys:create:all`, or `manage_privileged` when the bot is privileged |
| `scripts/org-bot-key-rotate.sh` | `POST .../keys/<key_uuid>/rotate` | `AKEY-SUC-003` | same as issue |
| `scripts/org-bot-key-revoke.sh` | `POST .../keys/<key_uuid>/revoke` | `AKEY-SUC-004` | `adminOrg:apikeys:revoke:all`, or `manage_privileged` when the bot is privileged |
| `scripts/org-bot-key-delete.sh` | `DELETE .../keys/<key_uuid>` | `AKEY-SUC-005` | same as revoke |

The route gate checks the permission base. The seeded grant that satisfies it is the `:all` key. A route denial is HTTP 403 `AZN-ERR-403`. For issue and rotate, `meta.required` is `adminOrg:apikeys:create,adminOrg:apikeys:manage_privileged` when the caller has neither. An apiKeyOperator has create, so the route allows the call and the handler then returns `meta.required` `adminOrg:apikeys:manage_privileged` for a privileged bot.

## Security invariants

`data.token` is the plaintext key `bkey_<key_uuid>_<64 hex secret>`. It is returned once, on issue (`AKEY-SUC-002`) and rotate (`AKEY-SUC-003`). List, revoke, and delete never return it. Do not log it, echo it into a transcript, write it to a file, or paste it into chat. Store it only in the bot's own secret store. `data.key.token_prefix` is `bkey_` plus the first six hex characters of the secret. It is not the secret.

Rotate and revoke bump the bot's `token_version` and drop that bot's L1 authz cache. Every JWT already issued for that bot then fails with `AUT-ERR-401`, including JWTs minted from a different still-active key. A remaining active key can exchange a new JWT. Issue does not bump `token_version`. Delete does not bump `token_version`. Delete does drop the L1 cache. An already-revoked revoke is success and does not bump again.

`delete` removes the row only when the key is already `revoked` or `expired`. An `active` key returns HTTP 409 `AKEY-ERR-006`. Revoke first.

A bot is privileged when it is an active member of any active system group other than `role.users.registered`. That includes every `role.*` system group and `sysadmins`. `bot_is_privileged` on a key row is that fact. Privileged bots require `adminOrg:apikeys:manage_privileged:all` (`role.adminOrg.admin`) for issue, rotate, revoke, and delete. Read does not. A bot that is only in `role.users.registered`, or in no system group, is not privileged.

## Policy settings

The handlers read `Application.Security.ApiKeys`. This skill does not update those keys. They are `is_public=false`. Seeded value and catalog default match. If a stored value is missing or not a positive integer, the handler uses the same numbers.

| Key | Seeded value | Effect |
| --- | --- | --- |
| `max.key.lifetime.days` | `365` | Requested expiry later than now plus this many days is clamped. The call still succeeds. Read `data.key.expires_at`. |
| `default.key.lifetime.days` | `90` | Used when `expires_at` is omitted. Clamped down to the max lifetime when the default is larger. |
| `max.active.keys.per.bot` | `2` | Issue returns HTTP 409 `AKEY-ERR-003` with `meta.max` when the bot already has this many active keys. Rotate does not check the cap. |

`AKEY-ERR-005` is only an `expires_at` that is not strictly after the server clock. A timestamp past the max lifetime is not this error.

Status is derived. `revoked` wins when `revoked_at` is set, even if the key is also past `expires_at`. Otherwise `expired` when `expires_at` is not after now, otherwise `active`.

## Script map

- `scripts/org-api-keys-list.sh [--page N] [--items-per-page N] [--sort-by FIELD] [--sort-desc] [--search "<text>"] [--status active|expired|revoked]`
- `scripts/org-bot-keys-list.sh <bot_uuid>`
- `scripts/org-bot-key-issue.sh <bot_uuid> --name "<label>" [--expires-at "<RFC3339>"]`
- `scripts/org-bot-key-issue.sh <bot_uuid> --payload <payload.json>`
- `scripts/org-bot-key-rotate.sh <bot_uuid> <key_uuid>`
- `scripts/org-bot-key-revoke.sh <bot_uuid> <key_uuid>`
- `scripts/org-bot-key-delete.sh <bot_uuid> <key_uuid>`

`--help` on each script prints usage and exits 0. Delete `--help` includes the destructive warning. List defaults are `page=1` and `itemsPerPage=20` because the server requires both (`1..100`).

`--sort-by` accepts `name`, `token_prefix`, `bot`, `bot_username`, `accountable_user_name`, `status`, `created_at`, `last_used_at`, `expires_at`, `issued_by_name`, `last_used_ip`, `revoked_at`. Omitted, the server sorts by `created_at`.

Rotate refuses `--name`, `--expires-at`, and `--payload`. `RotateBotKey` does not bind a body. It copies the stored name and applies the default lifetime. The new key's id is `data.key.id`.

Issue and rotate request fields are snake_case: `name`, `expires_at`. Do not send `expiresAt`.

## Examples

```bash
bash scripts/org-api-keys-list.sh --status active --sort-by expires_at --sort-desc
bash scripts/org-bot-keys-list.sh 11111111-1111-4111-8111-111111111111
bash scripts/org-bot-key-issue.sh 11111111-1111-4111-8111-111111111111 --name "ops"
bash scripts/org-bot-key-rotate.sh 11111111-1111-4111-8111-111111111111 22222222-2222-4222-8222-222222222222
bash scripts/org-bot-key-revoke.sh 11111111-1111-4111-8111-111111111111 22222222-2222-4222-8222-222222222222
bash scripts/org-bot-key-delete.sh 11111111-1111-4111-8111-111111111111 22222222-2222-4222-8222-222222222222
```

The UUIDs above are shape examples, not records. Do not copy `data.token` from an issue or rotate response into chat. Find the bot with `role-basic` `scripts/core-search-users.sh --include-bots` before issuing a key.

## JWT contract

Protected requests send `Authorization: Bearer <JWT>`. The wrapper in `role-basic` caches the token, refreshes it, and retries once on `401`. Resolution order:

1. `REQUEST_SCRIPT`
2. `scripts/_lib/role-request.sh` (vendored when the skill pack is built)
3. `../../role-basic/scripts/role-request.sh` (this repository layout)

Issue sends `Content-Type: application/json`. Rotate, revoke, and delete send no body. Credentials are read from the environment or from the `role.env` file written by `role-setup.sh` (default directory `~/.agent-skills`, override with `AGENT_HOME`). Do not print `API_KEY`, the JWT, or `data.token`.

## Non-goals

- `GET /api/admin/org/bot/self/keys` belongs to `role-basic`. A non-bot caller receives `AZN-ERR-403`.
- Bot create, update, status, and `GET /api/admin/org/bot/<uuid>` belong to `role-admin-org-users`.
- `Application.Security.ApiKeys` updates require `system:settings:update:all`. This skill does not wrap them.
- User, group, and organization routes, including hierarchy root transfer, belong to the other admin-org skills.
- Account self-service bot keys under `/api/auth/bots` are not these admin routes.

## References

- [API contract](references/api-contract.md)
- [role-basic](../role-basic/SKILL.md)
- [role-admin-org-users](../role-admin-org-users/SKILL.md)
- [role-admin-org-admin](../role-admin-org-admin/SKILL.md)
