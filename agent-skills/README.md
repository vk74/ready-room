# evi Agent Skills

<!--
version: 0.29.20
Short description: Index of vendor-neutral agent skills.
File: README.md
Last release: 0.29.20

Changes in v0.29.20:
- Unified Work and Knowledge Base history is history-list.sh. The role-basic table row, Work composition, endpoint index, and smoke checklist no longer name a Work history export.
- Skill table last_release is 0.29.20 for role-basic and the four role-work-* queue skills.

Changes in v0.29.19:
- Skill table lists 38 skills. The former products specialist skill is gone. Sixteen skills are at 0.29.19: role-basic, the three remaining products skills, both services skills, both forms skills, the five role-admin-app-processes-* skills, role-reference-events, role-reference-currencies-auditor, and role-work-approvals.
- Admin Products composition and the endpoint index use Auditor, Editor, and Admin. Editor serves role.adminApp.productsEditor and local product or line owner, technical_owner, and commercial_owner. Specialist users and product_specialists groups are catalog contacts only.
- Work and Admin Services composition adds local service card roles and local form owners. The endpoint index adds GET /api/admin/app/access, GET /api/admin/app/forms/:id/usage, and POST /api/admin/app/forms/assign-owner.
- Migration maps the legacy products specialist skill to role-admin-app-products-editor. Smoke step 24 uses the editor product-line create script, and a new step checks admin-app-access-get.sh.
- role-reference-currencies-auditor is at 0.29.19. GET /api/reference/currencies/fetchall accepts reference:currencies:read, reference:pricelists:read, or local price-list access (owner or active staff price analyst). Seven remaining role-reference-* skills stay at 0.29.18.
- role-basic covers Ownership transfer on /api/core/owners/*, the five /api/core/process-contracts/* routes, core-search-users.sh --only-bots, and admin-app-access-get.sh processes and catalogSections.
- role-work-approvals documents parent_kind process_contract, contract_summary, and the transactional contract decision hook on PATCH complete.
- Admin Processes composition covers six personas: local viewer with can_read_instances false, global role.adminApp.processesAuditor, local designer, local operator, local owner, and global role.adminApp.processesAdmin. Endpoint ownership is 12 auditor reads, 3 designer draft routes, 3 operator runtime writes, 10 owner scripts on 9 unique routes, and 3 admin routes, with zero duplicated process endpoints.
- role-reference-events owns GET /api/reference/events/fetch-all and GET /api/reference/events/:eventType for any active user. Designer and future event-driven skills reuse it. catalogBundle does not apply.
- Smoke checklist adds processes access, roles and capabilities, draft save and contract preview, publish / pending_approval / withdraw, reference-events, owners and process-contracts, and work-approvals process_contract. Directory layout lists the six new skills.

Changes in v0.29.18:
- Skill table lists 33 skills. The eight role-reference-* skills are new at 0.29.18. role-admin-app-products-auditor is at 0.29.18 after the regions permission comment in its api-contract.
- Reference role composition uses B1 zero-duplication: auditor skills own reads, admin skills own writes, and consumer dictionary options and items stay in role-basic. catalogBundle applies to Tax, Currencies, and Price Lists, and does not apply to Dictionaries.
- Reference endpoint index maps the 25 administrative and owner routes, including reference_dictionary Visibility ACL, each to one owning skill.
- Roadmap keeps unregistered bots and adminCatalog. Smoke checklist adds tax, currencies, pricelists, and dictionaries reads plus safe dry and destructive checks. Directory layout lists the eight new skills.

Changes in v0.29.16:
- Skill table lists 25 skills. The four products skills and two services skills are renamed to role-admin-app-*. role-admin-app-forms-auditor and role-admin-app-forms-admin are new.
- Products, services, and forms composition uses role.adminApp.*. Form routes and AdminApp.Forms settings move from the services skills to the forms skills.
- Endpoint index, migration notes, smoke checklist, and directory layout use the new skill names.
- Cross-references in role-catalog, role-work-admin, and role-admin-org-admin name role-admin-app-products-*, role-admin-app-services-*, and role-admin-app-forms-*. Those three skills are at last_release 0.29.16.

Changes in v0.29.14:
- Skill table lists 23 skills. role-catalog is new. Last-release values match each skill's frontmatter: thirteen skills are at 0.29.14, three at 0.29.12, three Work queue skills at 0.29.8, three Admin Org skills at 0.29.7, and role-work-admin at 0.28.18.
- Catalog role composition is role-basic plus role-catalog. The route index lists the 12 /api/catalog routes and the three /api/auth/location routes.
- Smoke checklist adds location, catalog init, section content, and a deferred service order. Directory layout lists role-catalog.

Changes in v0.29.12:
- Skill table lists 22 skills. role-basic, role-chats, role-chats-admin, role-kb-admin, role-admin-org-users, and role-admin-org-groups are at 0.29.12. role-admin-services-admin is at 0.29.9. The four Work queue skills are at 0.29.8. Last-release counts match each skill's frontmatter.
- Chats role composition covers registered users, moderators, auditors, channel owners, and role.comms.admin. The module flag is comms.module.enabled.
- Chats endpoint index lists Communications routes, comm_channel Visibility, and Communications settings, each with one owning skill.
- Smoke checklist adds role-chats discover, thread, subscriptions, and search, and role-chats-admin settings, channel, and ACL checks. Directory layout lists role-chats-admin.

Changes in v0.29.7:
- Skill table lists 21 skills. role-basic and role-chats are at 0.29.7. role-chats wraps the direct-message subset: participants, conversation list and read, 1:1 open, post, and mute. Message edit, delete, pin, reaction, read, and comm_message files stay in role-basic.
- Chats role composition, endpoint index, directory layout, and smoke checklist name those six scripts.
- Skill table lists 20 skills. The five role-admin-org-* skills are at 0.29.7. Both admin-services table rows match their existing frontmatter at 0.29.7. The other thirteen keep their existing last-release markers.
- Admin Org role composition maps the seven adminOrg system groups onto role-basic and the five composable skills. Bot notifications and GET /api/admin/org/bot/self/keys stay in role-basic.
- Admin Org endpoint index lists the 50 wrapped routes plus the role-basic bot self-keys and bot notification routes.
- Roadmap drops adminOrg. Smoke checklist adds users, groups, organizations, API keys, and org settings reads. Directory layout lists the five new skills.

Changes in v0.28.18:
- Skill table lists 15 skills. role-basic, role-kb-reader, both admin-services skills, the four work queue skills, and role-work-admin are at 0.28.18. KB author, KB admin, and the four products skills keep their existing last-release markers.
- Work and Admin Services composition uses the 0.28.18 persona map, including role.work.admin decision override and the practice-manager limit.
- Endpoint index names the admin-services skills and adds work access, requester attachments, the four bulk deletes, Work settings updates, and unified history.
- Migration notes name the former split auth, discussion, and file skills and the former design-time service skills.
- Smoke checklist uses history-list.sh for Knowledge Base history and adds Work history, export, access, and role-work-admin checks.
- Directory layout lists the 15 skills plus tools/skills.list and tools/check-skills.sh.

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

Skills for AI agents to wnable their work with EVI via the public API. They follow the [Agent Skills](https://agentskills.io/specification) open standard and work with compatible skill hosts.

This directory lives at the repository root (`agent-skills/`) so hosts can point skill directories directly at a GitHub clone or sparse checkout.

## Available skills

| Skill | Last release | Description |
|-------|--------------|-------------|
| [role-basic](role-basic/SKILL.md) | 0.29.20 | Bot API-key exchange, per-bot JWT cache, directory search (`core-search-users.sh --only-bots`), reference dictionaries, notifications inbox and mutes (`NTF-ERR-007` when a webhook is on without in-app), discussion channels, link unfurls, moderation delete `--reason`, `ch-XXXXXX` read, 14-glyph reactions, `/api/fs` including `service_request_support`, unified history (`history-list.sh` for Work and Knowledge Base), `GET /api/admin/app/access` (`admin-app-access-get.sh`, including `processes` and `catalogSections`), Ownership transfer (`/api/core/owners/*`), and process-contract review and clause decisions (`/api/core/process-contracts/*`) |
| [role-chats](role-chats/SKILL.md) | 0.29.14 | Communications participation: 1:1 and group direct messages, channel discover, join, leave, and shelf order, threads, subscriptions, mute, search, unread, presence and typing, entity discussions, and moderator or auditor reads. Channel create, owner transfer, delete, ACL, and Communications settings stay in `role-chats-admin`. Message edit, delete, pin, reaction, read, and `comm_message` files stay in `role-basic` |
| [role-chats-admin](role-chats-admin/SKILL.md) | 0.29.14 | Channel creation, owner transfer, deletion, `comm_channel` Visibility ACL, and `Communications`, `Communications.Moderation`, and `Communications.Fs.Quotas` settings |
| [role-catalog](role-catalog/SKILL.md) | 0.29.16 | Consumer catalog: sections, products, product lines, services, offerings and forms, prices, VAT, and service orders, including a deferred draft for `service_order` attachments. Any active account. Six routes need `location_id` |
| [role-kb-reader](role-kb-reader/SKILL.md) | 0.29.14 | KB read/search, personal shelf (`canExport`), trees scope shelf or accessible, favorites, related-article lookup, `content_version`, rich content (entityLink, externalLink, mermaid). Knowledge Base history moved to `role-basic` `history-list.sh` |
| [role-kb-author](role-kb-author/SKILL.md) | 0.29.14 | Author-level KB write: nodes, articles, `content_version` on responses, inline article links, related reconcile (including after admin import), link preview |
| [role-kb-admin](role-kb-admin/SKILL.md) | 0.29.12 | Admin-only KB governance: tree lifecycle, .kbz export/import, owner changes, KB tree ACL management, protected system-tree delete behavior |
| [role-admin-app-products-auditor](role-admin-app-products-auditor/SKILL.md) | 0.29.19 | Auditor: read products/lines (status + placement fields), catalog-section-options, `GET /api/admin/app/products/forms`, AdminApp.Products settings read. Local card roles combine with this role |
| [role-admin-app-products-editor](role-admin-app-products-editor/SKILL.md) | 0.29.19 | Editor: read, create, update, assign-owner, import, manage form, and placement/status/bulk helpers for `role.adminApp.productsEditor` and for local product or line `owner` / `technical_owner` / `commercial_owner` |
| [role-admin-app-products-admin](role-admin-app-products-admin/SKILL.md) | 0.29.19 | Admin: full adminApp products scope (`:all` only), placement/status/bulk, clear-all, settings, and `GET /api/admin/app/products/forms` |
| [role-admin-app-services-admin](role-admin-app-services-admin/SKILL.md) | 0.29.19 | Design-time administration (`role.adminApp.servicesAdmin`, or local service `owner` / `technical_owner`): catalog services, owner assignment, and `AdminApp.Services` and `AdminApp.Practices` settings. Strictly design-time |
| [role-admin-app-services-auditor](role-admin-app-services-auditor/SKILL.md) | 0.29.19 | Design-time read oversight (`role.adminApp.servicesAuditor`, or local service `dispatcher`): catalog services and `AdminApp.Services` and `AdminApp.Practices` settings. Strictly design-time |
| [role-admin-app-forms-admin](role-admin-app-forms-admin/SKILL.md) | 0.29.19 | Design-time administration (`role.adminApp.formsAdmin`, or a local global-form owner / bound-service `owner` or `technical_owner`): work-item forms and versions, catalog binding, usage, owner assignment, and `AdminApp.Forms` settings. Strictly design-time |
| [role-admin-app-forms-auditor](role-admin-app-forms-auditor/SKILL.md) | 0.29.19 | Design-time read oversight (`role.adminApp.formsAuditor`, or a local bound-service `dispatcher`): work-item forms, usage, and `AdminApp.Forms` settings. Strictly design-time |
| [role-admin-app-processes-auditor](role-admin-app-processes-auditor/SKILL.md) | 0.29.19 | Read-only Admin Processes oversight (`role.adminApp.processesAuditor`, process `owner`, or staff local `designer` / `operator` / `viewer`): list, get, roles, version contract, active forms, procedure catalogs, catalog service search (`writable=false`), and instances. A local `viewer` has `can_read_instances` false. Writes stay in the sibling process skills |
| [role-admin-app-processes-designer](role-admin-app-processes-designer/SKILL.md) | 0.29.19 | Draft authoring when `can_edit_draft` is true (`adminApp:processes:update:all`, process owner, or staff local `designer`): ensure, save (`--preserve-from-process`), and discard. Compose with the auditor skill, `role-reference-events`, and `role-basic` |
| [role-admin-app-processes-operator](role-admin-app-processes-operator/SKILL.md) | 0.29.19 | Runtime instance control when `can_operate_instances` is true (`update:all`, process owner, or staff local `operator`): start, cancel, and incident-token retry. Instance reads stay in the auditor skill |
| [role-admin-app-processes-owner](role-admin-app-processes-owner/SKILL.md) | 0.29.19 | Owner and `update:all` lifecycle: rename, publish (`active` or `pending_approval`), pause, resume, withdraw, bulk status, role assignment, assign-owner, and delete a process with zero instances. Local owner or the matching global grant |
| [role-admin-app-processes-admin](role-admin-app-processes-admin/SKILL.md) | 0.29.19 | Global `role.adminApp.processesAdmin`: create a process and delete selected or all instances. Compose with the other four process skills, `role-reference-events`, and `role-basic` |
| [role-work-service-requests](role-work-service-requests/SKILL.md) | 0.29.20 | Work service requests: queues, detail, work-tab updates, assignment, status, watchers, escalation, requester cancel, requester and support attachment reconcile, and `GET /api/work/access` |
| [role-work-manual-activities](role-work-manual-activities/SKILL.md) | 0.29.20 | Work manual tasks: queues, detail, status and outcome, time tracking, WBS and schedule, KB link, and attachment add and remove |
| [role-work-approvals](role-work-approvals/SKILL.md) | 0.29.20 | Work approvals: queues, detail with the service-order snapshot or `contract_summary` when `parent_kind` is `process_contract`, and decisions when `can_manage` is true (assigned user, assigned-group member, or `role.work.admin`). Completing a `process_contract` approval runs the contract decision hook in the same transaction |
| [role-work-acceptances](role-work-acceptances/SKILL.md) | 0.29.20 | Work acceptances: queues, detail, decisions when `can_manage` is true (assigned user, assigned-group member, or `role.work.admin`), and attachment add and remove |
| [role-work-admin](role-work-admin/SKILL.md) | 0.29.16 | Bulk delete of service requests, manual tasks, approvals, and acceptances, plus `Work.Visibility`, `Work.Retention`, and `Work.Fs.Quotas`, for `role.work.admin` and `role.work.servicePracticeManager` |
| [role-admin-org-users](role-admin-org-users/SKILL.md) | 0.29.12 | Standard accounts and bots: list, read, create, update, delete, password reset, bulk edit, user-group membership, and user and bot history. Bot create and update accept `is_staff`; `true` outside the system organization is `ADM_ORG-ERR-048`. For `role.adminOrg.userHelpdesk`, `role.adminOrg.userAdmin`, `role.adminOrg.auditor`, and `role.adminOrg.admin` |
| [role-admin-org-groups](role-admin-org-groups/SKILL.md) | 0.29.12 | Groups: list, read, create, update, delete, members, owner change, candidate search, and group history. For `role.adminOrg.groupOperator`, `role.adminOrg.auditor`, and `role.adminOrg.admin` |
| [role-admin-org-organizations](role-admin-org-organizations/SKILL.md) | 0.29.7 | Organizations: list, regional forms, create, update, delete, staff, hierarchy head, and organization history. For `role.adminOrg.organizationOperator`, `role.adminOrg.auditor`, and `role.adminOrg.admin` |
| [role-admin-org-api-keys](role-admin-org-api-keys/SKILL.md) | 0.29.7 | Bot API keys: cross-bot list, per-bot list, issue, rotate, revoke, and delete. For `role.adminOrg.apiKeyOperator`, `role.adminOrg.auditor` (list only), and `role.adminOrg.admin` |
| [role-admin-org-admin](role-admin-org-admin/SKILL.md) | 0.29.16 | Staff hierarchy root transfer and `AdminOrgMgmt` settings for `role.adminOrg.admin` |
| [role-reference-tax-auditor](role-reference-tax-auditor/SKILL.md) | 0.29.18 | Read-only tax: `GET /api/reference/tax-regions/fetchall` for `role.reference.taxAuditor`. Catalog bundle required |
| [role-reference-tax-admin](role-reference-tax-admin/SKILL.md) | 0.29.18 | Tax writes: `POST /api/reference/tax-regions/update` full-set replace and the preserve-and-upsert helper. Compose with `role-reference-tax-auditor` |
| [role-reference-currencies-auditor](role-reference-currencies-auditor/SKILL.md) | 0.29.19 | Read-only currencies: `GET /api/reference/currencies/fetchall` accepts `reference:currencies:read`, `reference:pricelists:read`, or local price-list access (owner or active staff price analyst) |
| [role-reference-currencies-admin](role-reference-currencies-admin/SKILL.md) | 0.29.18 | Currency batch delta: `POST /api/reference/currencies/update`. Compose with `role-reference-currencies-auditor`. A non-empty `deleted` list requires `--confirm` |
| [role-reference-pricing-auditor](role-reference-pricing-auditor/SKILL.md) | 0.29.18 | Read-only price lists, one price list with items, and item types. Catalog bundle required |
| [role-reference-pricing-admin](role-reference-pricing-admin/SKILL.md) | 0.29.18 | Price-list and item create, update, delete, and import. Compose with `role-reference-pricing-auditor`. Deletes require `--confirm` |
| [role-reference-dictionaries-auditor](role-reference-dictionaries-auditor/SKILL.md) | 0.29.18 | Management reads: dictionary list, editor payload, form usage, entity sources, and source-item search. Consumer options and items stay in `role-basic` |
| [role-reference-dictionaries-admin](role-reference-dictionaries-admin/SKILL.md) | 0.29.18 | Dictionary create, editor save, owner change, delete, static-item upsert, and `reference_dictionary` Visibility ACL |
| [role-reference-events](role-reference-events/SKILL.md) | 0.29.19 | Read-only Events Library: `GET /api/reference/events/fetch-all` and `GET /api/reference/events/:eventType`. Any active standard account or bot (`RequireActiveUser`). Reused by process designers and future event-driven skills |

Each skill's `SKILL.md` frontmatter includes `last_release` — the evi app
release when that skill was last updated. Bump it whenever the skill changes
ship with an evi release. The catalog is 38 skills. Five are at `0.29.20`:
`role-basic`, `role-work-service-requests`, `role-work-manual-activities`,
`role-work-approvals`, and `role-work-acceptances`. Fourteen stay at `0.29.19`:
`role-admin-app-products-auditor`, `role-admin-app-products-editor`,
`role-admin-app-products-admin`, both `role-admin-app-services-*` skills,
both `role-admin-app-forms-*` skills, the five `role-admin-app-processes-*` skills,
`role-reference-events`, and `role-reference-currencies-auditor`. Seven stay at
`0.29.18`: the other seven `role-reference-*` skills. Three stay at `0.29.16`:
`role-catalog`, `role-work-admin`, and `role-admin-org-admin`. Four stay at
`0.29.14`: `role-chats`, `role-chats-admin`, `role-kb-reader`, and
`role-kb-author`. Three are at `0.29.12`: `role-kb-admin`,
`role-admin-org-users`, and `role-admin-org-groups`. Two stay at `0.29.7`:
`role-admin-org-organizations` and `role-admin-org-api-keys`.

More skills will be added here as separate directories.

## Role composition

- **Reader role**: `role-kb-reader`
- **Author role**: `role-kb-reader` + `role-kb-author`
- **Author with attachments**: `role-kb-reader` + `role-kb-author` + `role-basic`
- **Admin role**: `role-kb-reader` + `role-kb-author` + `role-kb-admin`

This model keeps scopes unique and avoids method/script duplication across role skills.

### Chats role composition

Install the skills a persona needs. One route has one owning skill. The hub flag is `Application.System.Modules` / `comms.module.enabled`. Contextual entity chats keep working when that flag is false. They stay in `role-basic`.

- **`role.users.registered`**: `role-basic` + `role-chats` when the hub is on. 1:1 and group direct messages, channels the caller can read, threads, subscriptions, mute, search, unread, presence, and typing. Message edit, delete, pin, reaction, mark-read, link unfurls, and `comm_message` files stay in `role-basic`.
- **`role.comms.moderator` and `role.comms.globalModerator`**: `role-basic` + `role-chats`. Do not install `role-chats-admin`. Delete someone else's channel message with `role-basic` `chat-message-delete.sh --reason`. Pin and unpin stay in `role-basic`. `role.comms.globalModerator` can read any channel, including private and archived, through `comms:channels:read:all`.
- **`role.comms.auditor`**: `role-basic` + `role-chats` + `role-chats-admin`. Read settings with `chats-settings-get.sh`. Discover and search with `--include-archived`. Private channels use `comms:channels:read:all`. No channel writes, no ACL writes, and no settings updates.
- **Channel creator or owner**: `role-basic` + `role-chats` + `role-chats-admin`. Create a channel when permitted, manage that channel's ACL, change owner, and delete. Topic and archive updates stay in `role-chats` `chats-conversation-update.sh`.
- **`role.comms.admin`**: `role-basic` + `role-chats` + `role-chats-admin`. Every `comms:*` key: governance, settings, moderation, and chatting.

### Chats endpoint index

One row per route. The skill column is the directory that wraps it. `GET` and `POST` `/api/core/visibility/*` with `entity_type=kb_tree` stay in `role-kb-admin`. `GET /api/core/settings` and `POST /api/admin/settings/update` for other sections stay in the skill that names those sections.

| Endpoint | Skill |
| --- | --- |
| `GET /api/communications/entity/:entityType/:entityId/channels/:channelKey` | `role-basic` |
| `POST /api/communications/entity/:entityType/:entityId/channels/:channelKey/messages` | `role-basic` |
| `PATCH /api/communications/messages/:messageId` | `role-basic` |
| `DELETE /api/communications/messages/:messageId` | `role-basic` |
| `POST /api/communications/messages/:messageId/reactions` | `role-basic` |
| `POST /api/communications/messages/:messageId/pin` | `role-basic` |
| `DELETE /api/communications/messages/:messageId/pin` | `role-basic` |
| `POST /api/communications/conversations/:conversationId/read` | `role-basic` |
| `POST /api/communications/link-unfurls` | `role-basic` |
| `GET /api/communications/access` | `role-chats` |
| `GET /api/communications/participants` | `role-chats` |
| `GET /api/communications/conversations` | `role-chats` |
| `GET /api/communications/entity-discussions` | `role-chats` |
| `POST /api/communications/conversations/direct` | `role-chats` |
| `POST /api/communications/conversations/group-direct` | `role-chats` |
| `GET /api/communications/channels/discover` | `role-chats` |
| `GET /api/communications/conversations/:conversationId` | `role-chats` |
| `POST /api/communications/conversations/:conversationId/messages` | `role-chats` |
| `GET /api/communications/conversations/:conversationId/messages/:messageId/thread` | `role-chats` |
| `PATCH /api/communications/conversations/:conversationId` | `role-chats` |
| `POST /api/communications/conversations/:conversationId/members` | `role-chats` |
| `DELETE /api/communications/conversations/:conversationId/members/:userId` | `role-chats` |
| `POST /api/communications/conversations/:conversationId/join` | `role-chats` |
| `PUT /api/communications/conversations/:conversationId/shelf-order` | `role-chats` |
| `PATCH /api/communications/conversations/:conversationId/mute` | `role-chats` |
| `GET /api/communications/subscriptions` | `role-chats` |
| `POST /api/communications/subscriptions` | `role-chats` |
| `DELETE /api/communications/subscriptions/:scopeType/:scopeId` | `role-chats` |
| `GET /api/communications/unread-summary` | `role-chats` |
| `POST /api/communications/presence` | `role-chats` |
| `POST /api/communications/conversations/:conversationId/typing` | `role-chats` |
| `GET /api/communications/messages/search` | `role-chats` |
| `POST /api/communications/conversations/channels` | `role-chats-admin` |
| `POST /api/communications/conversations/:conversationId/change-owner` | `role-chats-admin` |
| `DELETE /api/communications/conversations/:conversationId` | `role-chats-admin` |
| `GET /api/core/visibility/fetch` (`entity_type=comm_channel`) | `role-chats-admin` |
| `POST /api/core/visibility/update` (`entity_type=comm_channel`) | `role-chats-admin` |
| `GET /api/core/settings` (`Communications.Moderation`, `Communications.Fs.Quotas`) | `role-chats-admin` |
| `GET /api/public/settings` (`Communications` public keys, `Application.System.Modules` / `comms.module.enabled`) | `role-basic` |
| `POST /api/admin/settings/update` (`Communications`, `Communications.Moderation`, `Communications.Fs.Quotas`) | `role-chats-admin` |
| `POST /api/admin/settings/update` (`Application.System.Modules` / `comms.module.enabled`, `Application.System.RetentionPolicies` / `retention.days.comm_direct`, `retention.days.comm_channel`) | not wrapped; requires `system:settings:update:all` |

`DELETE /api/communications/conversations/:conversationId` is channel delete, not a shelf leave. Shelf leave is `DELETE .../members/:userId` in `role-chats`.

### Catalog role composition

Any active account can read the consumer catalog and submit a service order. There is no catalog permission key. Install `role-basic` + `role-catalog`. Add `role-work-service-requests` when the same agent also tracks the Work request opened after a submitted order. Design-time product, service, and form administration stays in `role-admin-app-products-*`, `role-admin-app-services-*`, and `role-admin-app-forms-*`.

The catalog bundle is on when `products.module.enabled` or `services.module.enabled` is true. Service routes also need `services.module.enabled`. Six catalog routes return HTTP 428 `CAT-ERR-002` until `location_id` resolves. Set it with the three `role-basic` location scripts.

### Catalog endpoint index

One row per route. The skill column is the directory that wraps it.

| Endpoint | Skill |
| --- | --- |
| `GET /api/auth/location` | `role-basic` |
| `GET /api/auth/location/regions` | `role-basic` |
| `POST /api/auth/location/update` | `role-basic` |
| `GET /api/catalog/init` | `role-catalog` |
| `GET /api/catalog/sections/:sectionId/content` | `role-catalog` |
| `GET /api/catalog/products/:productId` | `role-catalog` |
| `GET /api/catalog/product-lines/:lineId` | `role-catalog` |
| `GET /api/catalog/services/:serviceId` | `role-catalog` |
| `GET /api/catalog/services/:serviceId/offerings` | `role-catalog` |
| `POST /api/catalog/services/:serviceId/offerings/:offeringId/orders` | `role-catalog` |
| `POST /api/catalog/orders/:orderId/submit` | `role-catalog` |
| `DELETE /api/catalog/orders/:orderId` | `role-catalog` |
| `POST /api/catalog/pricelist/items` | `role-catalog` |
| `POST /api/catalog/vat-rates` | `role-catalog` |
| `POST /api/catalog/items/by-codes` | `role-catalog` |

`GET /api/catalog/sections/:sectionId/content` needs a section UUID in the path. `location_id` is required on section content, product, product line, pricelist items, VAT rates, and items by codes.

### Admin Products role composition

- **`role.adminApp.productsAuditor`**: `role-admin-app-products-auditor`
- **`role.adminApp.productsEditor`**: `role-admin-app-products-editor`. The role also holds `adminApp:products:create:all` and `adminApp:products:manage_form:all`. The same skill serves a local product or line `owner`, `technical_owner`, or `commercial_owner`.
- **Local product or line card role** (`owner`, `technical_owner`, `commercial_owner`): `role-basic` + `role-admin-app-products-editor`
- **`specialist` users and `product_specialists` groups**: catalog contacts only. They grant no admin access.
- **`role.adminApp.productsAdmin`**: `role-admin-app-products-admin`. Product grants are `:all` only. There is no `adminApp:products:delete:own`.

### Admin Products endpoint index

Route-to-skill coverage matrix. Editor serves both `role.adminApp.productsEditor` and local product or line `owner` / `technical_owner` / `commercial_owner`.

| Endpoint | Auditor | Editor | Admin |
|---|---|---|---|
| `GET /api/admin/app/access` | `role-basic` | `role-basic` | `role-basic` |
| `GET /api/admin/app/products/forms` | yes | yes | yes |
| `GET /api/admin/app/products/fetch-all-products` | yes | yes | yes |
| `GET /api/admin/app/products/fetch` | yes | yes | yes |
| `GET /api/admin/app/products/search` | yes | yes | yes |
| `GET /api/admin/app/products/fetch-options` | yes | yes | yes |
| `GET /api/admin/app/products/fetch-statuses` | yes | yes | yes |
| `GET /api/admin/app/products/catalog-section-options` | yes | yes | yes |
| `GET /api/admin/app/products/:productId/regions` | yes | yes | yes |
| `PUT /api/admin/app/products/:productId/regions` | no | yes | yes |
| `GET /api/admin/app/products/:productId/linked-kb-articles` | yes | yes | yes |
| `PUT /api/admin/app/products/:productId/linked-kb-articles` | no | yes | yes |
| `POST /api/admin/app/products/read-product-option-pairs` | yes | yes | yes |
| `POST /api/admin/app/products/count-product-option-pairs` | yes | yes | yes |
| `POST /api/admin/app/products/create-product-option-pairs` | no | yes | yes |
| `POST /api/admin/app/products/update-product-option-pairs` | no | yes | yes |
| `POST /api/admin/app/products/delete-product-option-pairs` | no | yes | yes |
| `GET /api/admin/app/products/taxable-categories/by-region/:regionId` | yes | yes | yes |
| `POST /api/admin/app/products/create` | no | yes | yes |
| `POST /api/admin/app/products/update` | no | yes | yes |
| `POST /api/admin/app/products/import` | no | yes | yes |
| `POST /api/admin/app/products/delete` | no | no | yes |
| `POST /api/admin/app/products/assign-owner` | no | yes (own) | yes (all) |
| `POST /api/admin/app/products/bulk-status` | no | yes | yes |
| `POST /api/admin/app/products/bulk-placement` | no | yes | yes |
| `POST /api/admin/app/products/bulk-product-card` | no | yes | yes |
| `POST /api/admin/app/products/bulk-regions` | no | yes | yes |
| `POST /api/admin/app/products/bulk-specialists` | no | yes | yes |
| `GET /api/admin/app/product-lines/fetch-all` | yes | yes | yes |
| `GET /api/admin/app/product-lines/fetch` | yes | yes | yes |
| `GET /api/admin/app/product-lines/search` | yes | yes | yes |
| `POST /api/admin/app/product-lines/create` | no | yes | yes |
| `POST /api/admin/app/product-lines/update` | no | yes | yes |
| `POST /api/admin/app/product-lines/delete` | no | no | yes |
| `POST /api/admin/app/product-lines/assign-owner` | no | yes (own) | yes (all) |
| `POST /api/admin/app/product-lines/bulk-status` | no | yes | yes |
| `POST /api/admin/app/product-lines/bulk-placement` | no | yes | yes |
| `POST /api/admin/app/products/clear-all/start` | no | no | yes |
| `GET /api/admin/app/products/clear-all/status/:operationId` | no | no | yes |
| `GET /api/core/settings` | yes (`adminApp:settings:products` read) | no | yes |
| `POST /api/admin/settings/update` (`AdminApp.Products` section) | no | no | yes |

### Work and Admin Services role composition

Install the skills a persona needs. Work routes, discussion, directory search, and files each have one owning skill. Design-time catalog service administration is `role-admin-app-services-admin`. Design-time catalog service reads are `role-admin-app-services-auditor`. Design-time form administration is `role-admin-app-forms-admin`. Design-time form reads are `role-admin-app-forms-auditor`. Each admin/auditor pair is strictly design-time and ships the same GET scripts for its domain.

- **`role.users.registered` (requester / beneficiary)**: `role-basic` + `role-work-service-requests` (+ `role-work-acceptances` when needed)
- **Service support, dispatcher, and owners** (`owner`, `technical_owner`, `dispatcher`, `support_tier1` .. `support_tier3`) and activity assignees: `role-basic` + `role-work-service-requests` + the needed `role-work-manual-activities`, `role-work-approvals`, and `role-work-acceptances`
- **`role.work.serviceCoordinator`**: `role-basic` + `role-work-service-requests` + `role-work-manual-activities` (+ `role-work-approvals` and `role-work-acceptances` for read-only oversight and history read). This set has no `role-work-admin`: no bulk delete, no `Work.*` settings writes, no `work:requests:cancel:all`, and no approval or acceptance decision override
- **`role.work.auditor`**: `role-basic` + all four `role-work-*` queue skills. Read-only across all queues. Reads both the `requester` and `internal` service-request chats. Reads history with `role-basic` `history-list.sh`. Reads standard `Work.*` settings with `role-work-service-requests` `work-practices-settings-get.sh`. This set has no `role-work-admin`
- **`role.work.servicePracticeManager`**: the coordinator set + `role-work-admin`. That adds the four bulk deletes and `Work.*` settings. Approval and acceptance decision override and `work:requests:cancel:all` stay with `role.work.admin`
- **`role.work.admin`**: `role-basic` + all four `role-work-*` queue skills + `role-work-admin`. Holds all 66 `work:*` permissions, including approval and acceptance decision override, `work:requests:cancel:all`, and `work:requests:attachments_requester:update:all`
- **`role.adminApp.servicesAuditor`**: `role-basic` + `role-admin-app-services-auditor` (strictly design-time)
- **`role.adminApp.servicesAdmin`**: `role-basic` + `role-admin-app-services-admin` (strictly design-time). Directory search is `role-basic/scripts/core-search-users.sh` and `role-basic/scripts/core-search-groups.sh`
- **Local service `owner` or `technical_owner`**: `role-basic` + `role-admin-app-services-admin`
- **Local service `dispatcher`**: `role-basic` + `role-admin-app-services-auditor`
- **Local service `support_tier1` .. `support_tier3`**: no Admin Services access
- **`role.adminApp.formsAuditor`**: `role-basic` + `role-admin-app-forms-auditor` (strictly design-time)
- **`role.adminApp.formsAdmin`**: `role-basic` + `role-admin-app-forms-admin` (strictly design-time). Catalog binding looks up a service with `admin-services-search.sh`, which accepts `adminApp:forms:read`
- **Local global-form owner, or bound-service `owner` / `technical_owner`**: `role-basic` + `role-admin-app-forms-admin`
- **Local bound-service `dispatcher`**: `role-basic` + `role-admin-app-forms-auditor`

Approval and acceptance decisions stay in `role-work-approvals` and `role-work-acceptances`. `can_manage` is true for the assigned user, a member of the assigned group, and for `role.work.admin` (`work:approvals:update:all` / `work:acceptances:update:all`), which is the admin decision override. A coordinator, practice manager, or auditor decides an approval or acceptance when that same assignment makes `can_manage` true.

A Work approval whose `parent_kind` is `process_contract` has no service-request parent. Detail includes `data.contract_summary`. Review the version with `role-basic` `process-contracts-review-get.sh` before deciding. Completing that PATCH runs the contract decision hook in the same database transaction. Clause approve, reject, and revoke scripts stay in `role-basic`.

### Work and Admin Services endpoint index

One row per route. The skill column is the directory that wraps it.

| Endpoint | Skill |
|---|---|
| `GET /api/admin/app/access` | `role-basic` |
| `GET /api/admin/app/services/fetchallservices` | `role-admin-app-services-auditor`, `role-admin-app-services-admin` |
| `GET /api/admin/app/services/fetchsingleservice` | `role-admin-app-services-auditor`, `role-admin-app-services-admin` |
| `GET /api/admin/app/services/services/search` | `role-admin-app-services-auditor`, `role-admin-app-services-admin`, `role-admin-app-forms-auditor`, `role-admin-app-forms-admin`, `role-admin-app-processes-auditor` (`writable=false`) |
| `GET /api/admin/app/services/forms/search` | `role-admin-app-forms-auditor`, `role-admin-app-forms-admin` |
| `GET /api/admin/app/services/catalog-section-options` | `role-admin-app-services-auditor`, `role-admin-app-services-admin` |
| `POST /api/admin/app/services/create` | `role-admin-app-services-admin` |
| `POST /api/admin/app/services/update` | `role-admin-app-services-admin` |
| `POST /api/admin/app/services/deleteservices` | `role-admin-app-services-admin` |
| `POST /api/admin/app/services/assign-owner` | `role-admin-app-services-admin` |
| `GET /api/admin/app/forms/fetch-all` | `role-admin-app-forms-auditor`, `role-admin-app-forms-admin` |
| `GET /api/admin/app/forms/:id` | `role-admin-app-forms-auditor`, `role-admin-app-forms-admin` |
| `GET /api/admin/app/forms/:id/usage` | `role-admin-app-forms-auditor`, `role-admin-app-forms-admin` |
| `POST /api/admin/app/forms/assign-owner` | `role-admin-app-forms-admin` |
| `GET /api/admin/app/forms/regions` | `role-admin-app-forms-auditor`, `role-admin-app-forms-admin` |
| `POST /api/admin/app/forms/create` | `role-admin-app-forms-admin` |
| `PUT /api/admin/app/forms/:id` | `role-admin-app-forms-admin` |
| `PUT /api/admin/app/forms/:id/catalog` | `role-admin-app-forms-admin` |
| `DELETE /api/admin/app/forms/:id` | `role-admin-app-forms-admin` |
| `POST /api/admin/app/forms/:id/draft` | `role-admin-app-forms-admin` |
| `PUT /api/admin/app/forms/versions/:id` | `role-admin-app-forms-admin` |
| `POST /api/admin/app/forms/versions/:id/publish` | `role-admin-app-forms-admin` |
| `DELETE /api/admin/app/forms/versions/:id` | `role-admin-app-forms-admin` |
| `GET /api/core/settings` | `role-admin-app-services-auditor` and `role-admin-app-services-admin` (`AdminApp.Services`, `AdminApp.Practices`); `role-admin-app-forms-auditor` and `role-admin-app-forms-admin` (`AdminApp.Forms`); `role-work-service-requests` reads `AdminApp.Practices` and standard `Work.Retention` / `Work.Fs.Quotas` (`work-practices-settings-get.sh`) |
| `POST /api/admin/settings/update` | `role-admin-app-services-admin` (`AdminApp.Services`, `AdminApp.Practices`); `role-admin-app-forms-admin` (`AdminApp.Forms`) |
| `POST /api/admin/settings/update` (`Work.Visibility`, `Work.Retention`, `Work.Fs.Quotas`) | `role-work-admin` |
| `GET /api/work/access` | `role-work-service-requests` |
| `GET /api/work/requests` | `role-work-service-requests` |
| `GET /api/work/requests/:id` | `role-work-service-requests` |
| `PATCH /api/work/requests/:id/work` | `role-work-service-requests` |
| `PATCH /api/work/requests/:id/requester-attachments` | `role-work-service-requests` |
| `POST /api/work/requests/:id/cancel` | `role-work-service-requests` |
| `POST /api/work/requests/delete` | `role-work-admin` |
| `GET /api/work/services/search` | `role-work-service-requests` |
| `GET /api/work/activities/manual-tasks` | `role-work-manual-activities` |
| `GET /api/work/activities/manual-tasks/:id` | `role-work-manual-activities` |
| `PATCH /api/work/activities/manual-tasks/:id` | `role-work-manual-activities` |
| `POST /api/work/activities/manual-tasks/delete` | `role-work-admin` |
| `GET /api/work/activities/approvals` | `role-work-approvals` |
| `GET /api/work/activities/approvals/:id` | `role-work-approvals` |
| `PATCH /api/work/activities/approvals/:id` | `role-work-approvals` |
| `POST /api/work/activities/approvals/delete` | `role-work-admin` |
| `GET /api/work/activities/acceptances` | `role-work-acceptances` |
| `GET /api/work/activities/acceptances/:id` | `role-work-acceptances` |
| `PATCH /api/work/activities/acceptances/:id` | `role-work-acceptances` |
| `POST /api/work/activities/acceptances/delete` | `role-work-admin` |
| `GET /api/work/history` | `role-basic` |
| `GET /api/kb/history` | `role-basic` |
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

Hub participation, channel governance, and Communications settings are in the Chats endpoint index. The message command rows above stay in `role-basic`.

Requester and support attachment reconcile uses the add and remove helpers in `role-work-service-requests`. Preserve-and-add on a manual task or an acceptance lists files through `role-basic`, then PATCHes the activity in its own skill. Message files use `entity_type` `comm_message` on the same skill. Unified history is `role-basic`: `history-list.sh` for Work and Knowledge Base.

### Admin Processes role composition

Install the skills a persona needs. One process route has one owning skill among the five `role-admin-app-processes-*` skills. `role-basic` obtains the JWT, probes `GET /api/admin/app/access`, searches users (`--only-bots` for bots), lists owned entities, transfers ownership, and decides process-contract clauses. `role-reference-events` lists event types and schemas. There is no `AdminApp.Processes` settings section and no processes module-enabled toggle.

Open Admin Processes when `data.processes.canViewSection` is true. Read `capabilities` on the process row before writing.

- **Local `viewer`**: `role-basic` + `role-admin-app-processes-auditor`. Staff is required for the assignment to be effective. The viewer can read the process, versions, roles, and contract. `can_read_instances` is false, so instance list and get return `403 AZN-ERR-403`.
- **`role.adminApp.processesAuditor`**: `role-basic` + `role-admin-app-processes-auditor`. `adminApp:processes:read:all` grants `CanReadProcess` and `CanReadInstances` on every process. Every write flag is false. Do not install designer, operator, owner, or admin.
- **Local `designer`**: `role-basic` + `role-admin-app-processes-auditor` + `role-admin-app-processes-designer` + `role-reference-events`. Staff is required. `can_edit_draft` is true. Publishing, pause, resume, and withdraw stay with the owner skill.
- **Local `operator`**: `role-basic` + `role-admin-app-processes-auditor` + `role-admin-app-processes-operator`. Staff is required. `can_operate_instances` is true: start, cancel, and incident-token retry. Instance reads stay in the auditor skill. A local designer or viewer cannot operate instances.
- **Local `owner`**: `role-basic` + `role-admin-app-processes-auditor` + `role-admin-app-processes-designer` + `role-admin-app-processes-operator` + `role-admin-app-processes-owner` + `role-reference-events`. Staff is not required. The owner can edit drafts, operate instances, rename, publish, pause, resume, withdraw, manage roles, assign owner, and delete a never-published process with zero instances. Instance deletion stays with `role.adminApp.processesAdmin`. Self-service transfer of one owned process is `role-basic` `owners-transfer.sh --entity-type process`.
- **`role.adminApp.processesAdmin`**: `role-basic` + all five `role-admin-app-processes-*` skills + `role-reference-events`. Holds `read:all`, `create:all`, `update:all`, `delete:all`, and `change_owner:all`. Create a process and delete selected or all instances. Add `role-work-approvals` when deciding Work rows whose `parent_kind` is `process_contract`.

### Admin Processes endpoint index

One row per route. The skill column is the directory that wraps it. The five process skills own 12 auditor reads, 3 designer draft routes, 3 operator runtime writes, 10 owner scripts on 9 unique routes (`admin-processes-roles-update.sh` and `admin-processes-roles-modify.sh` share `PUT /:id/roles`), and 3 admin routes. `GET /api/admin/app/services/services/search` with `writable=false` is the auditor process lookup; the same route with other callers stays in the services and forms skills.

| Endpoint | Skill |
| --- | --- |
| `GET /api/admin/app/access` | `role-basic` |
| `GET /api/core/owners/my` | `role-basic` |
| `POST /api/core/owners/transfer` | `role-basic` |
| `GET /api/core/process-contracts/ownership` | `role-basic` |
| `GET /api/core/process-contracts/versions/:versionId/review` | `role-basic` |
| `POST /api/core/process-contracts/clauses/:clauseId/approve` | `role-basic` |
| `POST /api/core/process-contracts/clauses/:clauseId/reject` | `role-basic` |
| `POST /api/core/process-contracts/clauses/:clauseId/revoke` | `role-basic` |
| `GET /api/admin/app/processes/fetch-all` | `role-admin-app-processes-auditor` |
| `GET /api/admin/app/processes/:id` | `role-admin-app-processes-auditor` |
| `GET /api/admin/app/processes/:id/roles` | `role-admin-app-processes-auditor` |
| `GET /api/admin/app/processes/versions/:versionId/contract` | `role-admin-app-processes-auditor` |
| `GET /api/admin/app/processes/forms/active` | `role-admin-app-processes-auditor` |
| `GET /api/admin/app/processes/forms/:id/active-definition` | `role-admin-app-processes-auditor` |
| `GET /api/admin/app/processes/procedures/fetch-all` | `role-admin-app-processes-auditor` |
| `GET /api/admin/app/processes/manual-procedures/fetch-all` | `role-admin-app-processes-auditor` |
| `GET /api/admin/app/processes/external-procedures/fetch-all` | `role-admin-app-processes-auditor` |
| `GET /api/admin/app/services/services/search` (`writable=false`) | `role-admin-app-processes-auditor` |
| `GET /api/admin/app/processes/:id/instances` | `role-admin-app-processes-auditor` |
| `GET /api/admin/app/processes/instances/:instanceId` | `role-admin-app-processes-auditor` |
| `POST /api/admin/app/processes/:id/draft` | `role-admin-app-processes-designer` |
| `PUT /api/admin/app/processes/versions/:versionId` | `role-admin-app-processes-designer` |
| `DELETE /api/admin/app/processes/versions/:versionId` | `role-admin-app-processes-designer` |
| `POST /api/admin/app/processes/:id/instances` | `role-admin-app-processes-operator` |
| `POST /api/admin/app/processes/instances/:instanceId/cancel` | `role-admin-app-processes-operator` |
| `POST /api/admin/app/processes/tokens/:tokenId/retry` | `role-admin-app-processes-operator` |
| `PUT /api/admin/app/processes/:id` | `role-admin-app-processes-owner` |
| `POST /api/admin/app/processes/versions/:versionId/publish` | `role-admin-app-processes-owner` |
| `POST /api/admin/app/processes/versions/:versionId/pause` | `role-admin-app-processes-owner` |
| `POST /api/admin/app/processes/versions/:versionId/resume` | `role-admin-app-processes-owner` |
| `POST /api/admin/app/processes/versions/:versionId/withdraw` | `role-admin-app-processes-owner` |
| `POST /api/admin/app/processes/bulk-status` | `role-admin-app-processes-owner` |
| `PUT /api/admin/app/processes/:id/roles` | `role-admin-app-processes-owner` |
| `POST /api/admin/app/processes/assign-owner` | `role-admin-app-processes-owner` |
| `DELETE /api/admin/app/processes/:id` | `role-admin-app-processes-owner` |
| `POST /api/admin/app/processes/create` | `role-admin-app-processes-admin` |
| `POST /api/admin/app/processes/:id/instances/delete` | `role-admin-app-processes-admin` |
| `DELETE /api/admin/app/processes/:id/instances` | `role-admin-app-processes-admin` |

Publish returns `ADM_PRS-SUC-020` when every clause is self-approved, or `ADM_PRS-SUC-038` when the version parks as `pending_approval`. Withdraw retires a `pending_approval` version (`ADM_PRS-SUC-040`). A draft contract preview is `GET /api/admin/app/processes/versions/:versionId/contract` with `contract.status` `"draft"`.

### Admin Org role composition

Install the skills a persona needs. User, group, organization, API-key, and settings routes each have one owning skill. Bot outbound notifications (`notifications-bot-get.sh`, `notifications-bot-update.sh`, `notifications-bot-test.sh` on `/api/admin/org/bot/:id/notifications*`) and `GET /api/admin/org/bot/self/keys` stay in `role-basic`.

- **`role.adminOrg.userHelpdesk`**: `role-basic` + `role-admin-org-users`. Read standard accounts and bots, both histories, password reset, and status or expiration. No create, delete, or group-membership writes.
- **`role.adminOrg.userAdmin`**: `role-basic` + `role-admin-org-users`. Helpdesk plus create, update, and delete of standard accounts and bots, and membership in non-system groups. No system role groups and no API keys.
- **`role.adminOrg.groupOperator`**: `role-basic` + `role-admin-org-groups`. Full lifecycle, membership, and ownership of non-system groups.
- **`role.adminOrg.organizationOperator`**: `role-basic` + `role-admin-org-organizations`. Full lifecycle, staff, and hierarchy head for non-system organizations. No system organization, no root transfer, and no organization settings.
- **`role.adminOrg.apiKeyOperator`**: `role-basic` + `role-admin-org-api-keys`. Read, issue, rotate, revoke, and delete keys for non-privileged bots. Optional `role-admin-org-users` only for `GET /api/admin/org/bot/<uuid>` when a bot has zero keys.
- **`role.adminOrg.auditor`**: `role-basic` + `role-admin-org-users` + `role-admin-org-groups` + `role-admin-org-organizations` + `role-admin-org-api-keys` (list scripts only). Read-only. Does not install `role-admin-org-admin`.
- **`role.adminOrg.admin`**: `role-basic` + all five `role-admin-org-*` skills. Every `adminOrg:*` permission, including root transfer, `AdminOrgMgmt` settings, system groups, the system organization, and privileged bot keys. An active `sysadmins` membership is still required to modify `sysadmins` membership, metadata, or owner.

### Admin Org endpoint index

One row per route. The skill column is the directory that wraps it. The 50 organization-administration routes are the five `role-admin-org-*` skills. `role-basic` keeps the calling bot's own key metadata and bot notification channel.

| Endpoint | Skill |
|---|---|
| `GET /api/admin/org/users` | `role-admin-org-users` |
| `GET /api/admin/org/users/manager-root` | `role-admin-org-users` |
| `GET /api/admin/org/user-form` | `role-admin-org-users` |
| `GET /api/admin/org/user/:id` | `role-admin-org-users` |
| `POST /api/admin/org/user` | `role-admin-org-users` |
| `PUT /api/admin/org/user/:id` | `role-admin-org-users` |
| `POST /api/admin/org/users/delete` | `role-admin-org-users` |
| `POST /api/admin/org/users/bulk` | `role-admin-org-users` |
| `POST /api/core/users/admin-change-password` | `role-admin-org-users` |
| `GET /api/admin/org/user/:id/groups` | `role-admin-org-users` |
| `POST /api/admin/org/user/:id/groups` | `role-admin-org-users` |
| `POST /api/admin/org/user/:id/groups/remove` | `role-admin-org-users` |
| `GET /api/admin/org/users/history` | `role-admin-org-users` |
| `GET /api/admin/org/bot-form` | `role-admin-org-users` |
| `GET /api/admin/org/bot/:id` | `role-admin-org-users` |
| `POST /api/admin/org/bot` | `role-admin-org-users` |
| `PUT /api/admin/org/bot/:id` | `role-admin-org-users` |
| `GET /api/admin/org/bots/history` | `role-admin-org-users` |
| `GET /api/admin/org/groups` | `role-admin-org-groups` |
| `GET /api/admin/org/group/:id` | `role-admin-org-groups` |
| `POST /api/admin/org/group` | `role-admin-org-groups` |
| `PUT /api/admin/org/group/:id` | `role-admin-org-groups` |
| `DELETE /api/admin/org/group/:id` | `role-admin-org-groups` |
| `POST /api/admin/org/groups/delete` | `role-admin-org-groups` |
| `GET /api/admin/org/group/:id/members` | `role-admin-org-groups` |
| `POST /api/admin/org/group/:id/members` | `role-admin-org-groups` |
| `POST /api/admin/org/group/:id/members/delete` | `role-admin-org-groups` |
| `PUT /api/admin/org/group/:id/owner` | `role-admin-org-groups` |
| `GET /api/admin/org/group/search-users` | `role-admin-org-groups` |
| `GET /api/admin/org/groups/history` | `role-admin-org-groups` |
| `GET /api/admin/org/organizations` | `role-admin-org-organizations` |
| `GET /api/admin/org/organization-forms` | `role-admin-org-organizations` |
| `GET /api/admin/org/organization/:id` | `role-admin-org-organizations` |
| `POST /api/admin/org/organization` | `role-admin-org-organizations` |
| `PUT /api/admin/org/organization/:id` | `role-admin-org-organizations` |
| `POST /api/admin/org/organizations/delete` | `role-admin-org-organizations` |
| `PUT /api/admin/org/organization/:id/head` | `role-admin-org-organizations` |
| `GET /api/admin/org/organization/:id/staff` | `role-admin-org-organizations` |
| `POST /api/admin/org/organization/:id/staff` | `role-admin-org-organizations` |
| `POST /api/admin/org/organization/:id/staff/remove` | `role-admin-org-organizations` |
| `GET /api/admin/org/organizations/history` | `role-admin-org-organizations` |
| `GET /api/admin/org/api-keys` | `role-admin-org-api-keys` |
| `GET /api/admin/org/bot/:id/keys` | `role-admin-org-api-keys` |
| `POST /api/admin/org/bot/:id/keys` | `role-admin-org-api-keys` |
| `POST /api/admin/org/bot/:id/keys/:keyId/rotate` | `role-admin-org-api-keys` |
| `POST /api/admin/org/bot/:id/keys/:keyId/revoke` | `role-admin-org-api-keys` |
| `DELETE /api/admin/org/bot/:id/keys/:keyId` | `role-admin-org-api-keys` |
| `POST /api/admin/org/users/transfer-root` | `role-admin-org-admin` |
| `GET /api/core/settings` (`AdminOrgMgmt`) | `role-admin-org-admin` |
| `POST /api/admin/settings/update` (`AdminOrgMgmt`) | `role-admin-org-admin` |
| `GET /api/admin/org/bot/self/keys` | `role-basic` |
| `GET /api/admin/org/bot/:id/notifications` | `role-basic` (`notifications-bot-get.sh`) |
| `PUT /api/admin/org/bot/:id/notifications` | `role-basic` (`notifications-bot-update.sh`) |
| `POST /api/admin/org/bot/:id/notifications/send-test` | `role-basic` (`notifications-bot-test.sh`) |
| `GET /api/admin/org/bot/:id/notifications/test-status` | `role-basic` (`notifications-bot-test.sh --status`) |

### Reference role composition

Install the skills a persona needs. One route has one owning skill. Auditor skills own reads. Admin skills own writes and do not duplicate the companion GET scripts. `role-basic` obtains the JWT. Region item UUIDs come from `role-basic` `scripts/reference-dictionary-items.sh` on dictionary `00000000-0000-0000-0000-000000000074`. Consumer lookups `GET /api/reference/dictionaries/options` and `GET /api/reference/dictionaries/:id/items` stay in `role-basic`.

`catalogBundle` applies to Tax, Currencies, and Price Lists: Products or Services must be enabled, otherwise those routes return HTTP 403 `CAT-ERR-403-MODULE-DISABLED`. `catalogBundle` does not apply to Dictionaries or Events.

- **`role.reference.taxAuditor`**: `role-basic` + `role-reference-tax-auditor`
- **`role.reference.taxAdmin`**: `role-basic` + `role-reference-tax-auditor` + `role-reference-tax-admin`
- **`role.reference.currenciesAuditor`**: `role-basic` + `role-reference-currencies-auditor`
- **`role.reference.currenciesAdmin`**: `role-basic` + `role-reference-currencies-auditor` + `role-reference-currencies-admin`
- **`role.reference.pricingAuditor`**: `role-basic` + `role-reference-pricing-auditor`, plus optionally `role-reference-currencies-auditor` since `GET /api/reference/currencies/fetchall` accepts `reference:pricelists:read`
- **`role.reference.pricingAdmin`**: `role-basic` + `role-reference-pricing-auditor` + `role-reference-pricing-admin`, plus optionally `role-reference-currencies-auditor`
- **Local price-list owner or active staff `price_analyst`**: may install `role-basic` + `role-reference-currencies-auditor` alongside the pricing skills, because `GET /api/reference/currencies/fetchall` also accepts local price-list access (owner, or active staff `price_analyst` assigned directly or through an active non-system group). Currency writes stay closed.
- **`role.reference.dictionariesAuditor`**: `role-basic` + `role-reference-dictionaries-auditor`
- **`role.reference.dictionariesAdmin`**: `role-basic` + `role-reference-dictionaries-auditor` + `role-reference-dictionaries-admin`
- **Dictionary owner** (`:own` dynamic permissions via `AppendOwnedDictionaryPermissions`): `role-basic` + `role-reference-dictionaries-auditor` + `role-reference-dictionaries-admin`. Reads and updates owned dictionaries and manages their Visibility ACL. Create, delete, and change-owner return 403 `AZN-ERR-403`.
- **Any active standard account or bot** (`RequireActiveUser`): `role-basic` + `role-reference-events`. There is no dedicated `role.reference.events*` system group. A disabled account is 403 `AZN-ERR-403`.
- **Process designer, owner, or `role.adminApp.processesAdmin`**: add `role-reference-events` when choosing a `startEvent` event trigger, an `intermediateCatchEvent` event trigger and correlation attribute, or `$ref` payload paths. Future event-driven workflow skills should read this library instead of guessing payload JSON.

### Reference endpoint index

One row per route. The skill column is the directory that wraps it. The 27 administrative, owner, and Events Library routes are the nine `role-reference-*` skills plus `reference_dictionary` Visibility ACL. `GET /api/reference/dictionaries/options` and `GET /api/reference/dictionaries/:id/items` stay in `role-basic`.

| Endpoint | Skill |
| --- | --- |
| `GET /api/reference/tax-regions/fetchall` | `role-reference-tax-auditor` |
| `POST /api/reference/tax-regions/update` | `role-reference-tax-admin` |
| `GET /api/reference/currencies/fetchall` | `role-reference-currencies-auditor` |
| `POST /api/reference/currencies/update` | `role-reference-currencies-admin` |
| `GET /api/reference/pricing/pricelists/fetchall` | `role-reference-pricing-auditor` |
| `GET /api/reference/pricing/pricelists/fetch` | `role-reference-pricing-auditor` |
| `GET /api/reference/pricing/item-types` | `role-reference-pricing-auditor` |
| `POST /api/reference/pricing/pricelists/create` | `role-reference-pricing-admin` |
| `POST /api/reference/pricing/pricelists/update` | `role-reference-pricing-admin` |
| `POST /api/reference/pricing/pricelists/delete` | `role-reference-pricing-admin` |
| `POST /api/reference/pricing/pricelists/:priceListId/createItem` | `role-reference-pricing-admin` |
| `POST /api/reference/pricing/pricelists/:priceListId/updateItems` | `role-reference-pricing-admin` |
| `POST /api/reference/pricing/pricelists/:priceListId/deleteItems` | `role-reference-pricing-admin` |
| `POST /api/reference/pricing/pricelists/:priceListId/importItems` | `role-reference-pricing-admin` |
| `GET /api/reference/dictionaries` | `role-reference-dictionaries-auditor` |
| `GET /api/reference/dictionaries/:id/editor` | `role-reference-dictionaries-auditor` |
| `GET /api/reference/dictionaries/:id/usage` | `role-reference-dictionaries-auditor` |
| `GET /api/reference/dictionaries/sources` | `role-reference-dictionaries-auditor` |
| `GET /api/reference/dictionaries/sources/:key/items` | `role-reference-dictionaries-auditor` |
| `POST /api/reference/dictionaries` | `role-reference-dictionaries-admin` |
| `PUT /api/reference/dictionaries/:id/editor` | `role-reference-dictionaries-admin` |
| `PUT /api/reference/dictionaries/:id/owner` | `role-reference-dictionaries-admin` |
| `DELETE /api/reference/dictionaries/:id` | `role-reference-dictionaries-admin` |
| `GET /api/core/visibility/fetch` (`entity_type=reference_dictionary`) | `role-reference-dictionaries-admin` |
| `POST /api/core/visibility/update` (`entity_type=reference_dictionary`) | `role-reference-dictionaries-admin` |
| `GET /api/reference/events/fetch-all` | `role-reference-events` |
| `GET /api/reference/events/:eventType` | `role-reference-events` |
| `GET /api/reference/dictionaries/options` | `role-basic` |
| `GET /api/reference/dictionaries/:id/items` | `role-basic` |

## Connect skills to your host

### From a local clone

1. Clone the evi only this folder
2. In your agent host settings, add this directory as a skills directory:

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

Important: many hosts cache skills for the current run. After adding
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
| the former split auth, discussion, and file skills | one skill, `role-basic` |
| the former design-time service skills | `role-admin-app-services-admin` and `role-admin-app-services-auditor` |
| `role-admin-products-auditor` | `role-admin-app-products-auditor` |
| `role-admin-products-editor` | `role-admin-app-products-editor` |
| `role-admin-products-specialist` | `role-admin-app-products-editor` (local card-role access; the former specialist role was removed in favor of local card roles) |
| `role-admin-products-admin` | `role-admin-app-products-admin` |
| `role-admin-services-auditor` | `role-admin-app-services-auditor` plus `role-admin-app-forms-auditor` for form reads |
| `role-admin-services-admin` | `role-admin-app-services-admin` plus `role-admin-app-forms-admin` for form lifecycle |

The token cache is isolated per bot key: `~/.agent-skills/cache/role-auth-<key_id>-<host>.json` (`AGENT_HOME` overrides `~/.agent-skills`). A new key does not reuse another bot's JWT file.

## Roadmap

Later packs add skills for unregistered bots, and dedicated admin skills for `adminCatalog`. Those directories are not in this release.

## Testing checklist

1. Create a bot account in evi and issue an API key (copy plaintext once).
2. Run `role-basic/scripts/role-setup.sh --base-url ... --api-key ...` (or export `BASE_URL` / `API_KEY`).
3. Load this folder as a skills directory in your host.
4. Run `role-basic/scripts/role-auth.sh` and confirm successful token exchange.
5. Verify auth with `role-basic/scripts/role-request.sh GET /api/auth/permissions`.
5a. Verify App Management section visibility with `role-basic/scripts/admin-app-access-get.sh`.
6. Verify reader skill with `role-kb-reader/scripts/kb-library-list.sh`.
7. Verify reader shelf with `role-kb-reader/scripts/kb-library-shelf-add.sh <tree_id>`.
8. Verify reader shelf reorder with `role-kb-reader/scripts/kb-trees-reorder.sh <payload.json>`.
9. Verify reader trees with `role-kb-reader/scripts/kb-trees-list.sh`.
10. Verify reader trees accessible with `role-kb-reader/scripts/kb-trees-list.sh accessible`.
11. Verify Knowledge Base history with `role-basic/scripts/history-list.sh --entity-type kb_tree --entity-id <tree_id>`.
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
22. Verify products auditor skill with `role-admin-app-products-auditor/scripts/admin-product-lines-list.sh`.
23. Verify products catalog-section-options with `role-admin-app-products-admin/scripts/admin-products-catalog-section-options.sh`.
24. Verify products editor create with `role-admin-app-products-editor/scripts/admin-product-lines-create.sh <payload.json>`.
25. Verify products editor skill with `role-admin-app-products-editor/scripts/admin-product-lines-update.sh <payload.json>`.
26. Verify products bulk-status with `role-admin-app-products-editor/scripts/admin-products-bulk-status.sh <payload.json>`.
27. Verify products admin skill with `role-admin-app-products-admin/scripts/admin-products-settings-get.sh` (requires `adminApp:settings:products:read:all` or update permission).
28. Verify admin-app services admin skill with `role-admin-app-services-admin/scripts/admin-services-list.sh`.
29. Verify admin-app forms with `role-admin-app-forms-admin/scripts/admin-forms-list.sh`.
30. Verify admin-app services settings with `role-admin-app-services-admin/scripts/admin-services-settings-get.sh`.
31. Verify admin-app services auditor catalog read with `role-admin-app-services-auditor/scripts/admin-services-list.sh`.
32. Verify admin-app forms auditor read with `role-admin-app-forms-auditor/scripts/admin-forms-list.sh`.
33. Verify admin-app forms settings with `role-admin-app-forms-admin/scripts/admin-forms-settings-get.sh`.
34. Verify work service requests with `role-work-service-requests/scripts/work-requests-list.sh`.
35. Verify work access with `role-work-service-requests/scripts/work-access-get.sh`.
36. Verify work manual tasks with `role-work-manual-activities/scripts/work-manual-tasks-list.sh`.
37. Verify work approvals with `role-work-approvals/scripts/work-approvals-list.sh`.
38. Verify work acceptances with `role-work-acceptances/scripts/work-acceptances-list.sh`.
39. Verify Work history with `role-basic/scripts/history-list.sh --entity-type service_request --entity-id <request_uuid>`.
40. Verify role-work-admin settings read with `role-work-admin/scripts/work-settings-get.sh`.
41. Verify discussion with `role-basic/scripts/chat-channel-get.sh service_request <request_uuid> requester`.
42. Verify directory search with `role-basic/scripts/core-search-users.sh <query>`.
43. Verify admin-org users with `role-admin-org-users/scripts/org-users-list.sh`.
44. Verify admin-org groups with `role-admin-org-groups/scripts/org-groups-list.sh`.
45. Verify admin-org organizations with `role-admin-org-organizations/scripts/org-organizations-list.sh`.
46. Verify admin-org API keys with `role-admin-org-api-keys/scripts/org-api-keys-list.sh`.
47. Verify admin-org settings with `role-admin-org-admin/scripts/org-settings-get.sh` (`adminOrg:settings:read:all`).
48. Verify Chats direct messages with `role-chats/scripts/chats-participants-list.sh --account-type standard`, then `role-chats/scripts/chats-direct-open.sh <target_user_id>` and `role-chats/scripts/chats-message-post.sh <conversation_id> --body "..."`.
49. Verify Chats discover, threads, subscriptions, and search with `role-chats/scripts/chats-channels-discover.sh --include-archived`, `role-chats/scripts/chats-thread-get.sh <conversation_id> <root_message_uuid>`, `role-chats/scripts/chats-subscriptions-add.sh channel <channel_uuid>`, and `role-chats/scripts/chats-messages-search.sh --query "<text>" --include-archived`.
50. Verify Communications settings with `role-chats-admin/scripts/chats-settings-get.sh` (`comms:settings:read:all` or `settings:read:common`). Public create flags stay on `role-basic/scripts/core-public-settings-get.sh`.
51. Verify channel create and owner transfer with `role-chats-admin/scripts/chats-channel-create.sh --topic "<topic>"`, then `role-chats-admin/scripts/chats-channel-change-owner.sh <conversation_id> <new_owner_uuid>`.
52. Verify channel ACL with `role-chats-admin/scripts/chats-channel-acl-fetch.sh <channel_uuid> read`. Resolve `ch-XXXXXX` through `role-chats/scripts/chats-conversation-get.sh` and use `data.conversation.id`.
53. Delete a channel only with `role-chats-admin/scripts/chats-channel-delete.sh <conversation_id> --confirm`.
54. Verify location with `role-basic/scripts/auth-location-get.sh`. When `data.location` is null, list regions with `role-basic/scripts/auth-location-regions.sh` and set one with `role-basic/scripts/auth-location-update.sh <region_item_uuid>`.
55. Verify catalog init with `role-catalog/scripts/catalog-init.sh`.
56. Verify a section with `role-catalog/scripts/catalog-section-content.sh <section_uuid>`.
57. Verify offerings with `role-catalog/scripts/catalog-service-offerings.sh <service_id>`. A deferred order is `role-catalog/scripts/catalog-order-create.sh <service_id> <offering_uuid> --answers-file <answers.json> --defer-submit`, then `role-basic/scripts/attachments-upload-flow.sh service_order <order_uuid> <file>`, then `role-catalog/scripts/catalog-order-submit.sh <order_uuid>`. Abort with `role-catalog/scripts/catalog-order-draft-delete.sh <order_uuid>`.
58. Verify tax list with `role-reference-tax-auditor/scripts/reference-tax-regions-list.sh`.
59. Verify currencies list with `role-reference-currencies-auditor/scripts/reference-currencies-list.sh`.
60. Verify pricelists list with `role-reference-pricing-auditor/scripts/reference-pricelists-list.sh`.
61. Verify dictionaries list, sources, and editor with `role-reference-dictionaries-auditor/scripts/reference-dictionaries-list.sh`, `role-reference-dictionaries-auditor/scripts/reference-dictionary-sources-list.sh`, and `role-reference-dictionaries-auditor/scripts/reference-dictionary-editor-get.sh --id <dictionary_uuid>`.
62. Safe dry and destructive checks: `role-reference-tax-admin/scripts/reference-tax-region-update.sh` refuses to run without `--replace-all`; tax binding delete, currency delete, price-list delete, price-list item delete, and dictionary delete require `--confirm`. Prefer `role-reference-tax-admin/scripts/reference-tax-region-upsert.sh` for a partial binding edit.
63. Verify Admin Processes section visibility with `role-basic/scripts/admin-app-access-get.sh`. Open Admin Processes when `data.processes.canViewSection` is true. The same probe reports `catalogSections`.
64. Verify process list, get, roles, and capabilities with `role-admin-app-processes-auditor/scripts/admin-processes-list.sh`, `admin-processes-get.sh <process_uuid>`, and `admin-processes-roles-get.sh <process_uuid>`. A local `viewer` has `can_read_instances` false; instance list then returns `403 AZN-ERR-403`.
65. Verify draft authoring with `role-admin-app-processes-designer/scripts/admin-processes-draft-ensure.sh <process_uuid>` and `admin-processes-draft-save.sh`, then preview the contract with `role-admin-app-processes-auditor/scripts/admin-processes-version-contract-get.sh <version_uuid>`. A draft has `contract.status` `"draft"`.
66. Verify publish with `role-admin-app-processes-owner/scripts/admin-processes-version-publish.sh <version_uuid>`. Immediate publish is `ADM_PRS-SUC-020`. External approvals park the version as `pending_approval` (`ADM_PRS-SUC-038`). Withdraw that pending version with `admin-processes-version-withdraw.sh <version_uuid> --confirm`.
67. Verify Events Library list and detail with `role-reference-events/scripts/reference-events-list.sh` and `role-reference-events/scripts/reference-event-get.sh <event_type>`.
68. Verify owned entities and process-contract ownership with `role-basic/scripts/owners-my-list.sh` and `role-basic/scripts/process-contracts-ownership-list.sh`. Review one version with `role-basic/scripts/process-contracts-review-get.sh <version_uuid>`.
69. Verify a `process_contract` Work approval with `role-work-approvals/scripts/work-approvals-get.sh <approval_uuid>`. Detail includes `data.contract_summary` and a null `service_order`. Review `data.contract_summary.version_id` with `role-basic/scripts/process-contracts-review-get.sh` before deciding.
70. After skill changes: run `bash agent-skills/tools/sync-lib.sh --check` and `bash agent-skills/tools/check-skills.sh`, and verify `dist/*.sha256` manifests match regenerated bundles. Do not reconstruct scripts; install from download or `dist/`.
71. Optional: force an expired token and verify auto re-auth on next request.

## Directory layout

Each skill is a folder with a required `SKILL.md` plus optional `scripts/`, `references/`, and `assets/`. Dependent skills vendor the auth helpers in `scripts/_lib/`:

```text
agent-skills/
├── README.md
├── tools/
│   ├── skills.list        # ordered manifest; source of truth for sync, pack, and check
│   ├── sync-lib.sh        # refresh vendored _lib copies (--check to verify)
│   ├── pack-skills.sh     # regenerate dist/ bundles + sha256 manifests
│   └── check-skills.sh    # static validator
├── dist/
│   ├── <skill>.tar.gz.b64 # base64 bundle per skill (content-filter-safe)
│   └── <skill>.sha256     # per-skill integrity manifest
├── role-basic/
│   ├── SKILL.md
│   ├── scripts/           # canonical role-auth.sh + role-request.sh + role-setup.sh
│   └── references/
├── role-chats/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-chats-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-catalog/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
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
├── role-admin-app-products-auditor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-app-products-editor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-app-products-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-app-services-auditor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-app-services-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-app-forms-auditor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-app-forms-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-app-processes-auditor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-app-processes-designer/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-app-processes-operator/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-app-processes-owner/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-app-processes-admin/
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
├── role-work-acceptances/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-work-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-org-users/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-org-groups/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-org-organizations/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-org-api-keys/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-admin-org-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-reference-tax-auditor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-reference-tax-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-reference-currencies-auditor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-reference-currencies-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-reference-pricing-auditor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-reference-pricing-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-reference-dictionaries-auditor/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
├── role-reference-dictionaries-admin/
│   ├── SKILL.md
│   ├── scripts/
│   │   └── _lib/
│   └── references/
└── role-reference-events/
    ├── SKILL.md
    ├── scripts/
    │   └── _lib/
    └── references/
```
