# evi Agent Skills

<!--
version: 0.28.16
Short description: Index of external vendor-neutral evi agent skills.
File: README.md
Last release: 0.28.16

Changes in v0.28.16:
- Admin Products endpoint index uses `/api/admin/app/products` and `/api/admin/app/product-lines`. Last release is 0.28.16 for those three skills.

Changes in v0.28.13:
- Catalog is role-basic plus the KB, products, service, and work skills. Last release column is 0.28.13 for all 14 skills.
- Replaced role-auth, role-communications, and role-attachments with role-basic in composition, the endpoint index, install examples, and the directory layout.
- Added the legacy evi-* / role-auth migration notes and a short roadmap for unregistered bots and future admin skills.

Changes in v0.28.3:
- Registered role-auth (directory search and notifications), role-communications, role-service-admin, role-service-auditor, role-work-service-requests, role-work-manual-activities, role-work-approvals, and role-work-acceptances (last release 0.28.3).
- Documented Work and Service role composition and a route-to-skill endpoint index. Work, communications, directory search, and file listing each have one owning skill. Design-time catalog reads are shared by role-service-admin and role-service-auditor.
- Added work and service smoke steps and directory layout entries.

Changes in v0.27.4:
- Sparse-checkout and raw-download examples use the public distribution repository vk74/ready-room.

Changes in v0.27.3:
- Marked role-kb-reader and role-kb-author last release 0.27.3 for the shared fileImage and mermaidDiagram object-container attributes (layout, align, width).
- Documented collapsible document sections and the text-color palette (including light blue and light grey) in role-kb-reader and role-kb-author.

Changes in v2.5.3:
- Skills table column is `last_release`; every listed skill is marked 0.26.2.

Changes in v2.5.2:
- Renamed all skill directories evi-* → role-*; shared scripts and env vars dropped the EVI_ prefix (BASE_URL, API_KEY, …).

Changes in v2.5.1:
- Renamed bot API key format prefix from evik_ to bkey_ in setup examples.

Changes in v2.5.0:
- Synced KB skills to evi 0.23.11: admin tree .kbz export/import, reader
  history and favorites, trees list scope shelf|accessible, library
  canExport, and content_version on tree/node/article responses.
- Updated KB skill table last_evi_release markers to 0.23.11.
- Expanded testing checklist with accessible trees, history, favorites,
  export, and inspect-then-commit import.

Changes in v2.4.0:
- Synced Admin Products role skills to evi 0.21.7: catalog visibility via
  statusCode=active plus placement, scalar memberLineId/catalogSectionId,
  catalog-section-options and bulk status/placement/card/regions/specialists.
- Updated products endpoint index and last_evi_release markers to 0.21.7.

Changes in v2.3.0:
- Updated KB skills for evi 0.21.2: entityLink/externalLink/mermaidDiagram
  content model, related-reconcile workflow, core-link-preview helper.
- Updated role-attachments last_evi_release and non-file node clarification.
- Expanded testing checklist with reconcile and link-preview smoke steps.

Changes in v2.2.0:
- Updated products role skills for product-line CRUD/membership operations and
  product `memberLineIds` membership updates.
- Updated KB reader/author/admin skills for related articles and protected
  system KB tree delete behavior.
- Marked updated product and KB skills as last evi release `0.21.1`.

Changes in v2.1.0:
- Updated Admin Products role skills (auditor/editor/specialist/admin) to the
  option-pairs contract with `relationKind` (`optional|required|incompatible`).
- Marked only updated Admin Products skills as last evi release `0.20.20`.

Changes in v2.0.0:
- KB Library support in role-kb-reader (library list, shelf add/remove, shelf reorder).
- Moved personal shelf reorder from role-kb-admin to role-kb-reader (evi 0.20.17).
- Added last_evi_release column to skills table; all skills marked 0.20.17.
- Expanded testing checklist with KB Library scripts.

Changes in v1.9.0:
- Added explicit host reload note: after adding/changing external skill dirs,
  restart skill resolution via /reset or by starting a new agent session.
- Added Admin Products endpoint index (route-to-skill matrix) so agents can
  discover the right skill without endpoint brute-force guessing.

Changes in v1.8.0:
- Reworked Admin Products external skills to strict 1:1 role mapping:
  role-admin-products-auditor, role-admin-products-editor,
  role-admin-products-specialist, role-admin-products-admin.
- Removed role-admin-products-reader naming and updated role composition,
  testing checklist, and directory layout for standalone role skills.

Changes in v1.7.0:
- Added role-admin-products-admin skill (clear-all and AdminProducts settings).
- Completed Admin Products role composition; updated testing checklist and layout.

Changes in v1.6.0:
- Added role-admin-products-editor skill (write Admin Products operations).
- Updated Admin Products role composition and testing checklist.

Changes in v1.5.0:
- Added role-admin-products-reader skill (read-only Admin Products access).
- Added Admin Products role composition guidance.

Changes in v1.4.0:
- Credentials section rewritten around role-setup.sh: one-time persisted
  configuration in ${AGENT_HOME:-$HOME/.agent-skills}/role.env with automatic
  fallback in the auth scripts (fresh shells no longer lose settings).
- Vendored _lib now also carries role-setup.sh.

Changes in v1.3.0:
- Skills are now self-contained: role-auth helper scripts are vendored into
  scripts/_lib of every dependent skill (resolution chain: REQUEST_SCRIPT
  env override -> vendored copy -> monorepo path).
- Added tools/ (sync-lib.sh, pack-skills.sh) and dist/ (base64 bundles +
  sha256 manifests) for content-filter-safe distribution to agents.
- Added "Installing via an agent" and integrity verification sections.
- Documented that BASE_URL / API_KEY must be exported.

Changes in v1.2.0:
- Added standalone role-attachments skill for reusable /api/fs file lifecycle.
- Added composition guidance for KB author workflows with attachments.
- Expanded smoke checklist and directory layout with role-attachments.

Changes in v1.1.0:
- Removed host-specific wording and configuration examples.
- Added the role-kb-reader skill to the public skills list.
- Added the role-kb-author skill (strict-author scope) to the public skills list.
- Added the role-kb-admin skill with admin-only KB governance methods.
- Added role composition guidance for reader/author/admin bundles.

Changes in v1.0.0:
- Initial agent-skills index and setup guide.
-->

Skills for external AI agents and bots that integrate with evi via the public API. They follow the [Agent Skills](https://agentskills.io/specification) open standard and work with compatible skill hosts.

This directory lives at the repository root (`agent-skills/`) so hosts can point external skill directories directly at a GitHub clone or sparse checkout.

## Available skills

| Skill | Last release | Description |
|-------|--------------|-------------|
| [role-basic](role-basic/SKILL.md) | 0.28.13 | Bot API-key exchange, per-bot JWT cache, directory search, reference dictionaries, notifications inbox and mutes, discussion channels, and `/api/fs` file lifecycle |
| [role-kb-reader](role-kb-reader/SKILL.md) | 0.28.16 | KB read/search, personal shelf (`canExport`), trees scope shelf or accessible, history, favorites, related-article lookup, `content_version`, rich content (entityLink, externalLink, mermaid) |
| [role-kb-author](role-kb-author/SKILL.md) | 0.28.16 | Author-level KB write: nodes, articles, `content_version` on responses, inline article links, related reconcile (including after admin import), link preview |
| [role-kb-admin](role-kb-admin/SKILL.md) | 0.28.13 | Admin-only KB governance: tree lifecycle, .kbz export/import, owner changes, KB tree ACL management, protected system-tree delete behavior |
| [role-admin-products-auditor](role-admin-products-auditor/SKILL.md) | 0.28.16 | Auditor: read products/lines (status + placement fields), catalog-section-options, AdminProducts settings read |
| [role-admin-products-editor](role-admin-products-editor/SKILL.md) | 0.28.13 | Editor: read-all + update/import + placement/status/bulk helpers for products and lines |
| [role-admin-products-specialist](role-admin-products-specialist/SKILL.md) | 0.28.13 | Specialist: read-own + create/update/assign-owner-own + placement/status/bulk helpers |
| [role-admin-products-admin](role-admin-products-admin/SKILL.md) | 0.28.13 | Admin: full adminProducts scope including placement/status/bulk, clear-all, settings |
| [role-service-admin](role-service-admin/SKILL.md) | 0.28.13 | Service Administrator (`role.adminServices.admin`): catalog services CRUD/assign-owner, work-item forms & versions lifecycle, and `AdminApp.{Services,Forms,Practices}` settings |
| [role-service-auditor](role-service-auditor/SKILL.md) | 0.28.13 | Service Auditor (`role.service.auditor`): design-time read oversight across catalog services, work-item forms, and service settings (composes with `role-work-*` and `role-basic` for runtime oversight) |
| [role-work-service-requests](role-work-service-requests/SKILL.md) | 0.28.13 | Work service requests (`/api/work/requests*`, `/api/work/services/search`, `AdminApp.Practices` read): queues, detail, work-tab updates, assignment, status, watchers, functional & hierarchical escalation, and requester cancel |
| [role-work-manual-activities](role-work-manual-activities/SKILL.md) | 0.28.13 | Work manual tasks (`/api/work/activities/manual-tasks*`): queues, detail, status/outcome updates, time tracking, WBS/schedule, KB link, and preserve-and-add attachments |
| [role-work-approvals](role-work-approvals/SKILL.md) | 0.28.13 | Work approvals (`/api/work/activities/approvals*`): queues, detail with `service_order` snapshot, and assignee/group approval or rejection decisions |
| [role-work-acceptances](role-work-acceptances/SKILL.md) | 0.28.13 | Work acceptances (`/api/work/activities/acceptances*`): queues, detail, assignee/group acceptance or rejection decisions, and preserve-and-add attachments |

Each skill's `SKILL.md` frontmatter includes `last_release` — the evi app
release when that skill was last updated. Bump it whenever the skill changes
ship with an evi release. `role-kb-reader`, `role-kb-author`, and `role-admin-products-auditor` are at `0.28.16`. The other 11 skills remain at `0.28.13`.

More skills will be added here as separate directories.

## Role composition

- **Reader role**: `role-kb-reader`
- **Author role**: `role-kb-reader` + `role-kb-author`
- **Author with attachments**: `role-kb-reader` + `role-kb-author` + `role-basic`
- **Admin role**: `role-kb-reader` + `role-kb-author` + `role-kb-admin`

This model keeps scopes unique and avoids method/script duplication across role skills.

### Admin Products role composition

- **Products auditor**: `role-admin-products-auditor`
- **Products editor**: `role-admin-products-editor`
- **Products specialist**: `role-admin-products-specialist`
- **Products specialist with images**: `role-admin-products-specialist` + `role-basic`
- **Products admin**: `role-admin-products-admin`

### Admin Products endpoint index

Route-to-skill coverage matrix:

| Endpoint | Auditor | Editor | Specialist | Admin |
|---|---|---|---|---|
| `GET /api/admin/app/products/fetch-all-products` | yes | yes | yes | yes |
| `GET /api/admin/app/products/fetch` | yes | yes | yes | yes |
| `GET /api/admin/app/products/search` | yes | yes | yes | yes |
| `GET /api/admin/app/products/fetch-options` | yes | yes | yes | yes |
| `GET /api/admin/app/products/fetch-statuses` | yes | yes | yes | yes |
| `GET /api/admin/app/products/catalog-section-options` | yes | yes | yes | yes |
| `GET /api/admin/app/products/:productId/regions` | yes | yes | yes | yes |
| `PUT /api/admin/app/products/:productId/regions` | no | yes | yes | yes |
| `GET /api/admin/app/products/:productId/linked-kb-articles` | yes | yes | yes | yes |
| `PUT /api/admin/app/products/:productId/linked-kb-articles` | no | yes | yes | yes |
| `POST /api/admin/app/products/read-product-option-pairs` | yes | yes | yes | yes |
| `POST /api/admin/app/products/count-product-option-pairs` | yes | yes | yes | yes |
| `POST /api/admin/app/products/create-product-option-pairs` | no | yes | yes | yes |
| `POST /api/admin/app/products/update-product-option-pairs` | no | yes | yes | yes |
| `POST /api/admin/app/products/delete-product-option-pairs` | no | yes | yes | yes |
| `GET /api/admin/app/products/taxable-categories/by-region/:regionId` | yes | yes | yes | yes |
| `POST /api/admin/app/products/create` | no | no | yes | yes |
| `POST /api/admin/app/products/update` | no | yes | yes | yes |
| `POST /api/admin/app/products/import` | no | yes | no | yes |
| `POST /api/admin/app/products/delete` | no | no | no | yes |
| `POST /api/admin/app/products/assign-owner` | no | no | yes (own) | yes (all) |
| `POST /api/admin/app/products/bulk-status` | no | yes | yes (own) | yes |
| `POST /api/admin/app/products/bulk-placement` | no | yes | yes (own) | yes |
| `POST /api/admin/app/products/bulk-product-card` | no | yes | yes (own) | yes |
| `POST /api/admin/app/products/bulk-regions` | no | yes | yes (own) | yes |
| `POST /api/admin/app/products/bulk-specialists` | no | yes | yes (own) | yes |
| `GET /api/admin/app/product-lines/fetch-all` | yes | yes | yes (own) | yes |
| `GET /api/admin/app/product-lines/fetch` | yes | yes | yes (own) | yes |
| `GET /api/admin/app/product-lines/search` | yes | yes | yes | yes |
| `POST /api/admin/app/product-lines/create` | no | no | yes | yes |
| `POST /api/admin/app/product-lines/update` | no | yes | yes (own) | yes |
| `POST /api/admin/app/product-lines/delete` | no | no | no | yes |
| `POST /api/admin/app/product-lines/assign-owner` | no | no | yes (own) | yes (all) |
| `POST /api/admin/app/product-lines/bulk-status` | no | yes | yes (own) | yes |
| `POST /api/admin/app/product-lines/bulk-placement` | no | yes | yes (own) | yes |
| `POST /api/admin/app/products/clear-all/start` | no | no | no | yes |
| `GET /api/admin/app/products/clear-all/status/:operationId` | no | no | no | yes |
| `GET /api/core/settings` | yes (`adminProducts.*` read) | no | no | yes |
| `POST /api/admin/settings/update` (`AdminProducts` section) | no | no | no | yes |

### Work and Service role composition

Install the skills a persona needs. Work, communications, directory search, and file routes each have one owning skill. Design-time catalog reads are the exception: `role-service-admin` is a standalone administrator skill, and `role-service-auditor` is the read-only design-time skill, so both ship the same service and form GET scripts.

- **Base bot capabilities**: `role-basic` (auth, chat, and files)
- **Requester / Beneficiary bot**: `role-basic` + `role-work-service-requests` (+ `role-work-acceptances` when accepting delivered requests)
- **Support Engineer / Tier member / Service Owner / Dispatcher bot**: `role-basic` + `role-work-service-requests` + `role-work-manual-activities`
- **Approver bot**: `role-basic` + `role-work-approvals`
- **Service Coordinator (`role.service.coordinator`) & Service Practice Manager (`role.service.practiceManager`)**: `role-basic` + `role-work-service-requests` + `role-work-manual-activities` + `role-work-approvals` + `role-work-acceptances`
- **Service Auditor (`role.service.auditor`)**: `role-basic` + `role-service-auditor` + the read scripts of `role-work-service-requests`, `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`. Discussion is `role-basic` `chat-channel-get.sh` on channel `requester`. Files are `role-basic` `fs-files-list.sh`. `service:requests:read:all` grants full read-only visibility across all rows. Do not run the write scripts of those skills.
- **Service Administrator (`role.adminServices.admin`)**: `role-basic` + `role-service-admin`. Directory search is `role-basic/scripts/core-search-users.sh` and `role-basic/scripts/core-search-groups.sh`.

Approval and acceptance updates stay in `role-work-approvals` and `role-work-acceptances` and succeed only when `can_manage` is true (the caller, or one of the caller's groups, is the assignee). `service:requests:update:all` does not set that flag. It does set `can_manage` on every service request and every manual task. Coordinator and practice manager hold that permission. The auditor does not.

### Work and Service endpoint index

One row per route. The skill column is the directory that wraps it.

| Endpoint | Skill |
|---|---|
| `GET /api/admin/app/services/fetchallservices` | `role-service-auditor`, `role-service-admin` |
| `GET /api/admin/app/services/fetchsingleservice` | `role-service-auditor`, `role-service-admin` |
| `GET /api/admin/app/services/services/search` | `role-service-auditor`, `role-service-admin` |
| `GET /api/admin/app/services/forms/search` | `role-service-auditor`, `role-service-admin` |
| `GET /api/admin/app/services/catalog-section-options` | `role-service-auditor`, `role-service-admin` |
| `POST /api/admin/app/services/create` | `role-service-admin` |
| `POST /api/admin/app/services/update` | `role-service-admin` |
| `POST /api/admin/app/services/deleteservices` | `role-service-admin` |
| `POST /api/admin/app/services/assign-owner` | `role-service-admin` |
| `GET /api/admin/app/forms/fetch-all` | `role-service-auditor`, `role-service-admin` |
| `GET /api/admin/app/forms/:id` | `role-service-auditor`, `role-service-admin` |
| `GET /api/admin/app/forms/regions` | `role-service-auditor`, `role-service-admin` |
| `POST /api/admin/app/forms/create` | `role-service-admin` |
| `PUT /api/admin/app/forms/:id` | `role-service-admin` |
| `PUT /api/admin/app/forms/:id/catalog` | `role-service-admin` |
| `DELETE /api/admin/app/forms/:id` | `role-service-admin` |
| `POST /api/admin/app/forms/:id/draft` | `role-service-admin` |
| `PUT /api/admin/app/forms/versions/:id` | `role-service-admin` |
| `POST /api/admin/app/forms/versions/:id/publish` | `role-service-admin` |
| `DELETE /api/admin/app/forms/versions/:id` | `role-service-admin` |
| `GET /api/core/settings` | `role-service-auditor` and `role-service-admin` (`AdminApp.Services`, `AdminApp.Forms`, `AdminApp.Practices`); `role-work-service-requests` reads `AdminApp.Practices` |
| `POST /api/admin/settings/update` | `role-service-admin` (`AdminApp.Services`, `AdminApp.Forms`, `AdminApp.Practices`) |
| `GET /api/work/requests` | `role-work-service-requests` |
| `GET /api/work/requests/:id` | `role-work-service-requests` |
| `PATCH /api/work/requests/:id/work` | `role-work-service-requests` |
| `POST /api/work/requests/:id/cancel` | `role-work-service-requests` |
| `GET /api/work/services/search` | `role-work-service-requests` |
| `GET /api/work/activities/manual-tasks` | `role-work-manual-activities` |
| `GET /api/work/activities/manual-tasks/:id` | `role-work-manual-activities` |
| `PATCH /api/work/activities/manual-tasks/:id` | `role-work-manual-activities` |
| `GET /api/work/activities/approvals` | `role-work-approvals` |
| `GET /api/work/activities/approvals/:id` | `role-work-approvals` |
| `PATCH /api/work/activities/approvals/:id` | `role-work-approvals` |
| `GET /api/work/activities/acceptances` | `role-work-acceptances` |
| `GET /api/work/activities/acceptances/:id` | `role-work-acceptances` |
| `PATCH /api/work/activities/acceptances/:id` | `role-work-acceptances` |
| `GET /api/communications/entity/:entityType/:entityId/channels/:channelKey` | `role-basic` |
| `POST /api/communications/entity/:entityType/:entityId/channels/:channelKey/messages` | `role-basic` |
| `PATCH /api/communications/messages/:messageId` | `role-basic` |
| `DELETE /api/communications/messages/:messageId` | `role-basic` |
| `POST /api/communications/messages/:messageId/reactions` | `role-basic` |
| `POST /api/communications/messages/:messageId/pin` | `role-basic` |
| `DELETE /api/communications/messages/:messageId/pin` | `role-basic` |
| `POST /api/communications/conversations/:conversationId/read` | `role-basic` |
| `GET /api/fs` | `role-basic` |
| `GET /api/core/item-selector/search-users` | `role-basic` |
| `GET /api/core/item-selector/search-groups` | `role-basic` |

Preserve-and-add on a manual task or an acceptance lists files through `role-basic`, then PATCHes the activity in its own skill. Message files use `entity_type` `comm_message` on the same skill.

## Connect skills to your host

### From a local clone

1. Clone the evi only this folder
2. In your agent host settings, add this directory as an external skills directory:

```yaml
skills:
  external_dirs:
    - /path/to/evi/agent-skills
```

### From GitHub (sparse checkout)

Minimal checkout of skills only:

```bash
git clone --filter=blob:none --sparse https://github.com/vk74/ready-room.git evi-skills
cd evi-skills
git sparse-checkout set agent-skills
```

Then configure your host to load:

```yaml
skills:
  external_dirs:
    - /path/to/evi-skills/agent-skills
```

Important: many hosts cache external skills for the current run. After adding
or changing `external_dirs`, force a skill reload with `/reset` or start a new
agent session, otherwise newly added skills may not resolve.

Paths can use `~` expansion and `${VAR}` substitution when supported by the host runtime.

### Installing via an agent (content-filter-safe)

Some agent runtimes filter or rewrite file contents written through their
file APIs: `$VAR`, `${...}` and `$(...)` patterns get masked, which silently
corrupts bash scripts. **Never let an agent retype or reconstruct these
scripts.** Install them so the bytes never pass through the agent's
file-write filter:

1. **Preferred — download directly** (bytes go disk-to-disk):

   ```bash
   # sparse checkout (see above), or per skill:
   curl -fsSL https://raw.githubusercontent.com/vk74/ready-room/main/agent-skills/role-kb-reader/scripts/kb-trees-list.sh -o kb-trees-list.sh
   ```

2. **Fallback — base64 bundle.** `dist/` contains one self-extracting bundle
   per skill. Fetch or paste the `.b64` text (it contains no `$` characters,
   so content filters leave it intact), then decode:

   ```bash
   base64 -d < role-basic.tar.gz.b64 | tar xz
   base64 -d < role-kb-reader.tar.gz.b64 | tar xz
   ```

3. **Verify integrity after install** with the per-skill manifest from
   `dist/<skill>.sha256` (paths are relative to the skill directory):

   ```bash
   cd role-kb-reader && shasum -a 256 -c role-kb-reader.sha256
   ```

   If any file fails, the contents were mangled in transit — re-download.
   Do not hand-edit the scripts to "fix" them.

Each skill is self-contained: the shared auth helpers (`role-auth.sh`,
`role-request.sh`, `role-setup.sh`) are vendored into `scripts/_lib/` of every dependent skill,
so skills work in hosts that install each skill into its own directory
(no cross-skill relative paths required). Scripts resolve the auth wrapper
in this order:

1. `REQUEST_SCRIPT` environment variable (explicit override)
2. `scripts/_lib/role-request.sh` (vendored copy)
3. `../../role-basic/scripts/role-request.sh` (monorepo layout)

Maintainers: after changing any script under `role-basic/scripts/`, run
`tools/sync-lib.sh` to refresh vendored copies, then `tools/pack-skills.sh`
to regenerate `dist/`. `tools/sync-lib.sh --check` verifies sync status.

### Credentials

Issue the API key once in evi Admin → Org → Bot Editor → Credentials. Never paste it into chat.

**Recommended: persist the settings once** with the setup script. It writes
`${AGENT_HOME:-$HOME/.agent-skills}/role.env` (mode 600, path overridable via
`ENV_FILE`) and verifies the credentials. The auth scripts read this file
automatically whenever `BASE_URL` / `API_KEY` are missing from the
environment — so hosts that run every tool call in a fresh shell session keep
working with no re-exports:

```bash
bash role-basic/scripts/role-setup.sh --base-url https://your-evi-host --api-key bkey_<key_id>_<secret>
# optional: --tls-insecure | --ca-cert-file /path/ca.pem | --no-verify
```

Alternative: classic exports (current shell only). The skill scripts spawn
child processes (`bash script.sh`), which only inherit **exported** variables:

```bash
export BASE_URL=https://your-evi-host
export API_KEY=bkey_<key_id>_<secret>
```

Real environment variables always take precedence over `role.env` values.

## Migration from legacy `evi-*` / `role-auth` setup

Hosts that still have the old layout should switch names before the next session:

| Legacy | Current |
| --- | --- |
| `evi.env` | `role.env`, written by `bash role-basic/scripts/role-setup.sh --base-url ... --api-key ... [--resolve host:port:ip]` |
| `evik_<id>_<secret>` | `bkey_<key_id>_<secret>` |
| `EVI_BASE_URL` / `EVI_API_KEY` | `BASE_URL` / `API_KEY` |
| `evi-auth`, and the separate `role-auth`, `role-communications`, and `role-attachments` skills | one skill, `role-basic` |

The token cache is isolated per bot key: `~/.agent-skills/cache/role-auth-<key_id>-<host>.json` (`AGENT_HOME` overrides `~/.agent-skills`). A new key does not reuse another bot's JWT file.

## Roadmap

Later packs add skills for external unregistered bots, and dedicated admin skills for `adminOrg`, `adminCatalog`, `adminReference`, and `referencePricing`. Those directories are not in this release.

## Testing checklist

1. Create a bot account in evi and issue an API key (copy plaintext once).
2. Run `role-basic/scripts/role-setup.sh --base-url ... --api-key ...` (or export `BASE_URL` / `API_KEY`).
3. Load this folder as an external skills directory in your host.
4. Run `role-basic/scripts/role-auth.sh` and confirm successful token exchange.
5. Verify auth with `role-basic/scripts/role-request.sh GET /api/auth/permissions`.
6. Verify reader skill with `role-kb-reader/scripts/kb-library-list.sh`.
7. Verify reader shelf with `role-kb-reader/scripts/kb-library-shelf-add.sh <tree_id>`.
8. Verify reader shelf reorder with `role-kb-reader/scripts/kb-trees-reorder.sh <payload.json>`.
9. Verify reader trees with `role-kb-reader/scripts/kb-trees-list.sh`.
10. Verify reader trees accessible with `role-kb-reader/scripts/kb-trees-list.sh accessible`.
11. Verify reader history with `role-kb-reader/scripts/kb-history-list.sh --tree-id <tree_id>`.
12. Verify reader related articles with `role-kb-reader/scripts/kb-articles-related-get.sh <article_id>`.
13. Verify reader favorites with `role-kb-reader/scripts/kb-articles-favorite-add.sh <article_id>` then `role-kb-reader/scripts/kb-articles-favorite-remove.sh <article_id>`.
14. Verify author skill with `role-kb-author/scripts/kb-nodes-create.sh <payload.json>`.
15. Verify author related links with `role-kb-author/scripts/kb-articles-related-add.sh <article_id> <target_article_id>`.
16. Verify author related reconcile with `role-kb-author/scripts/kb-articles-related-reconcile.sh <article_id> <content_payload.json>` after a content PUT that includes `entityLink` nodes.
17. Optional: verify link preview with `role-kb-author/scripts/core-link-preview.sh <url>`.
18. Verify file upload with `role-basic/scripts/attachments-upload-flow.sh kb_article <entity_uuid> <file_path>`.
19. Verify admin skill with `role-kb-admin/scripts/kb-trees-create.sh <payload.json>`.
20. Verify admin export with `role-kb-admin/scripts/kb-trees-export.sh <tree_id>`.
21. Verify admin import inspect with `role-kb-admin/scripts/kb-trees-import.sh <file.kbz> --inspect-only`, then commit with `role-kb-admin/scripts/kb-trees-import-commit.sh <session_id>`.
22. Verify products auditor skill with `role-admin-products-auditor/scripts/admin-product-lines-list.sh`.
23. Verify products catalog-section-options with `role-admin-products-admin/scripts/admin-products-catalog-section-options.sh`.
24. Verify products specialist skill with `role-admin-products-specialist/scripts/admin-product-lines-create.sh <payload.json>`.
25. Verify products editor skill with `role-admin-products-editor/scripts/admin-product-lines-update.sh <payload.json>`.
26. Verify products bulk-status with `role-admin-products-editor/scripts/admin-products-bulk-status.sh <payload.json>`.
27. Verify products admin skill with `role-admin-products-admin/scripts/admin-products-settings-get.sh` (requires `adminProducts:settings:read:all` or update permission).
28. Verify service admin skill with `role-service-admin/scripts/admin-services-list.sh`.
29. Verify service admin forms with `role-service-admin/scripts/admin-forms-list.sh`.
30. Verify service admin settings with `role-service-admin/scripts/admin-services-settings-get.sh`.
31. Verify service auditor catalog read with `role-service-auditor/scripts/admin-services-list.sh`.
32. Verify work service requests with `role-work-service-requests/scripts/work-requests-list.sh`.
33. Verify work manual tasks with `role-work-manual-activities/scripts/work-manual-tasks-list.sh`.
34. Verify work approvals with `role-work-approvals/scripts/work-approvals-list.sh`.
35. Verify work acceptances with `role-work-acceptances/scripts/work-acceptances-list.sh`.
36. Verify discussion with `role-basic/scripts/chat-channel-get.sh service_request <request_uuid> requester`.
37. Verify directory search with `role-basic/scripts/core-search-users.sh <query>`.
38. After skill changes: run `bash agent-skills/tools/sync-lib.sh --check` and verify `dist/*.sha256` manifests match regenerated bundles. Do not reconstruct scripts; install from download or `dist/`.
39. Optional: force an expired token and verify auto re-auth on next request.

## Directory layout

Each skill is a folder with a required `SKILL.md` plus optional `scripts/`, `references/`, and `assets/`. Dependent skills vendor the auth helpers in `scripts/_lib/`:

```text
agent-skills/
├── README.md
├── tools/
│   ├── sync-lib.sh        # refresh vendored _lib copies (--check to verify)
│   └── pack-skills.sh     # regenerate dist/ bundles + sha256 manifests
├── dist/
│   ├── <skill>.tar.gz.b64 # base64 bundle per skill (content-filter-safe)
│   └── <skill>.sha256     # per-skill integrity manifest
├── role-basic/
│   ├── SKILL.md
│   ├── scripts/           # canonical role-auth.sh + role-request.sh + role-setup.sh
│   └── references/
├── role-kb-reader/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-kb-author/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-kb-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-products-auditor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-products-editor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-products-specialist/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-products-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-service-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-service-auditor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-work-service-requests/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-work-manual-activities/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-work-approvals/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
└── role-work-acceptances/
    ├── SKILL.md
    ├── scripts/
    │   └── _lib/
    └── references/
```
