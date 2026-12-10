-- Version: 0.29.7
-- Description: Allows entity_kind group on app.participants and seeds the system participant group.owner, the accountable owner of a target group. Drops app.work_item_forms.catalog_status, chk_work_item_forms_catalog_status, tgr_work_item_forms_demote_catalog_status, and app.work_item_form_catalog_status. tgr_work_item_forms_reset_catalog_order resets catalog_order to 0 when service_id is cleared. idx_work_item_forms_service_order indexes bound forms by (service_id, catalog_order). Seeds chats:module:access and chats:channels:create for sysadmins and role.users.registered, and seeds public Application.System.Modules chats.module.enabled without overwriting an existing value. Widens Application.System.Modules default.module.registered.users validation_schema so the enum includes chats. The stored value is left unchanged. Adds channel home organization, posting policy, member can_post, visibility and posting checks, and the channel discovery indexes. Adds app.organizations.head_user_id, its guard triggers and partial index, backfills the system organization hierarchy head, registers organizations.organization.head_changed, seeds adminOrg:organizations:change_head:all for sysadmins and role.adminOrg.admin, seeds organizations.organization.change_head, seeds adminOrg:users:manage_status:all, adminOrg:users:manage_roles:all, adminOrg:users:transfer_root:all, and adminOrg:bots:manage_status:all for sysadmins and role.adminOrg.admin, seeds role.adminOrg.userHelpdesk and role.adminOrg.userAdmin, and deletes role.adminOrg.editor after clearing is_system and disabling tgr_process_tokens_guard_update so a frozen process token can release assigned_group_id. Seeds adminOrg:groups:manage_system:all for sysadmins and role.adminOrg.admin, and seeds role.adminOrg.groupOperator. Seeds adminOrg:organizations:manage_system:all for sysadmins and role.adminOrg.admin, and seeds role.adminOrg.organizationOperator. Renames display_name and description of role.adminOrg.admin and role.adminOrg.auditor to Organization Management. Seeds adminOrg:apikeys:manage_privileged:all for sysadmins and role.adminOrg.admin, and seeds role.adminOrg.apiKeyOperator.
-- Backend file: m_0.29.7_group_owner_participant.sql
--
-- Changes in v0.29.7:
-- - chk_participants_entity_kind allows entity_kind group. COMMENT ON COLUMN app.participants.entity_kind matches db/init/05_tables.sql.
-- - Seeds system participant group.owner. The row values match db/init/08_system_entities.sql.
-- - Drops app.work_item_forms.catalog_status, chk_work_item_forms_catalog_status, tgr_work_item_forms_demote_catalog_status, app.tgr_work_item_forms_demote_catalog_status(), idx_work_item_forms_service_status_order, and type app.work_item_form_catalog_status.
-- - tgr_work_item_forms_reset_catalog_order fires BEFORE UPDATE OF service_id and sets catalog_order to 0 when the service binding is cleared. Function body and COMMENT ON FUNCTION match db/init/05_tables.sql.
-- - idx_work_item_forms_service_order (service_id, catalog_order) replaces idx_work_item_forms_service_status_order and matches db/init/06_indexes.sql.
-- - Seeded chats:module:access. sysadmins and role.users.registered receive it. granted_by is the seeded admin principal (app.users.username = 'admin'). ON CONFLICT refreshes the permission row and does not duplicate grants.
-- - Seeded Application.System.Modules chats.module.enabled (public boolean, value true, default true). ON CONFLICT (section_path, setting_name, environment) DO NOTHING so an existing value is kept. Disabling the Chats module leaves contextual entity chats in Work unaffected.
-- - COMMENT ON TYPE app.comm_channel_visibility matches db/init/04_enums.sql.
-- - app.comm_conversations.home_organization_id and posting_policy, chk_comm_conversations_posting_policy, and chk_comm_conversations_visibility_kind match db/init/05_tables.sql. Column comments match.
-- - app.comm_conversation_members.can_post and its column comment match db/init/05_tables.sql.
-- - idx_comm_conversations_kind_visibility_org, idx_comm_conversations_linked_group, and idx_comm_messages_top_level match db/init/06_indexes.sql.
-- - Seeded chats:channels:create. sysadmins and role.users.registered receive it. granted_by is the seeded admin principal (app.users.username = 'admin'). ON CONFLICT refreshes the permission row and does not duplicate grants. granted_count must be 2.
-- - app.organizations.head_user_id UUID, last column, with fk_organizations_head_user_id REFERENCES app.users(user_id) ON DELETE RESTRICT. COMMENT ON COLUMN matches db/init/05_tables.sql.
-- - idx_organizations_head_user_id matches db/init/06_indexes.sql.
-- - Backfills head_user_id on the system organization when it is NULL, from the standard staff root (is_staff, manager_user_id IS NULL) that already belongs to that organization, ordered by created_at ASC NULLS LAST, user_id ASC. Leaves NULL when no such member exists.
-- - app.tgr_organizations_head_guard, its COMMENT ON FUNCTION, and trigger tgr_organizations_head_guard match db/init/05_tables.sql. The backfill runs after the trigger.
-- - app.tgr_users_standard_profiles_manager_no_cycle and its COMMENT ON FUNCTION match db/init/05_tables.sql. A non-NULL manager on an organization hierarchy head is rejected unless app.manager_root_transfer=1.
-- - app.tgr_organization_staff_guard and its COMMENT ON FUNCTION match db/init/05_tables.sql. DELETE, or an UPDATE that changes org_id or user_id, cannot remove the hierarchy head. A cascade DELETE succeeds when the organization row is already gone.
-- - organizations.organization schema version 1 adds optional head_user_id. example_core includes head_user_id null. schema_version stays 1. The row matches db/init/08_system_entities.sql.
-- - Seeds organizations.organization.head_changed (introduced_in 0.29.7). The row matches db/init/08_system_entities.sql.
-- - Seeded adminOrg:organizations:change_head:all. sysadmins and role.adminOrg.admin receive it. granted_by is the seeded admin principal (app.users.username = 'admin'). ON CONFLICT refreshes the permission row and does not duplicate grants. granted_count must be 2. role.adminOrg.auditor does not receive it.
-- - organizations.organization.get output_schema adds head_user_id and matches db/init/17_process_procedures.sql.
-- - Seeds organizations.organization.change_head. Inputs are target_id and new_head_id. Outputs are organization_id and head_user_id. The row matches db/init/17_process_procedures.sql.
-- - Seeded adminOrg:users:manage_status:all, adminOrg:users:manage_roles:all, adminOrg:users:transfer_root:all, and adminOrg:bots:manage_status:all. sysadmins and role.adminOrg.admin receive all four. granted_by is the seeded admin principal (app.users.username = 'admin'). ON CONFLICT refreshes the permission rows and does not duplicate grants. granted_count must be 8.
-- - Seeds role.adminOrg.userHelpdesk with 8 permissions (module access, standard and bot account read and history read, password reset, and account status) and role.adminOrg.userAdmin with those 8 plus standard-account create, update, delete, and group membership, and bot create, update, and delete. A re-run clears stale grants on those two groups. Exact counts must be 8 and 15.
-- - Deletes role.adminOrg.editor. prevent_system_group_deletion rejects the delete while is_system is true, so the flag is cleared first. tgr_process_tokens_guard_update is disabled around the delete so ON DELETE SET NULL can clear assigned_group_id on a frozen token. The delete is idempotent when the row is already gone.
-- - Seeded adminOrg:groups:manage_system:all. sysadmins and role.adminOrg.admin receive it. granted_by is the seeded admin principal (app.users.username = 'admin'). ON CONFLICT refreshes the permission row and does not duplicate grants. granted_count must be 2. role.adminOrg.auditor does not receive it.
-- - Seeds role.adminOrg.groupOperator with 8 permissions (module access, group read, history read, create, update, delete, manage members, and change owner). A re-run clears stale grants on that group. Exact count must be 8. The group does not receive adminOrg:groups:manage_system:all.
-- - Widens Application.System.Modules default.module.registered.users validation_schema enum to include chats. The stored value is left unchanged.
-- - Seeded adminOrg:organizations:manage_system:all. sysadmins and role.adminOrg.admin receive it. granted_by is the seeded admin principal (app.users.username = 'admin'). ON CONFLICT refreshes the permission row and does not duplicate grants. granted_count must be 2. role.adminOrg.auditor does not receive it.
-- - Seeds role.adminOrg.organizationOperator with 8 permissions (module access, organization read, history read, create, update, delete, manage staff, and change head). A re-run clears stale grants on that group. Exact count must be 8. The group does not receive adminOrg:organizations:manage_system:all, adminOrg:users:transfer_root:all, or organization settings.
-- - Renames role.adminOrg.admin display name to Role Organization Management Administrators and role.adminOrg.auditor display name to Role Organization Management Auditors, and updates their descriptions to match db/init/09_authorization.sql.
-- - Seeded adminOrg:apikeys:manage_privileged:all. sysadmins and role.adminOrg.admin receive it. granted_by is the seeded admin principal (app.users.username = 'admin'). ON CONFLICT refreshes the permission row and does not duplicate grants. granted_count must be 2. role.adminOrg.auditor does not receive it.
-- - Seeds role.adminOrg.apiKeyOperator with 5 permissions (module access, API key read, create, and revoke, and bot read). A re-run clears stale grants on that group. Exact count must be 5. The group does not receive adminOrg:apikeys:manage_privileged:all, bot history, user management, or organization settings.
--
-- Destructive-affects: COLUMN app.work_item_forms.catalog_status; CONSTRAINT app.work_item_forms.chk_work_item_forms_catalog_status; TRIGGER app.work_item_forms.tgr_work_item_forms_demote_catalog_status; FUNCTION app.tgr_work_item_forms_demote_catalog_status; INDEX app.idx_work_item_forms_service_status_order; TYPE app.work_item_form_catalog_status; GROUP app.groups role.adminOrg.editor
-- Destructive-data-loss: offering status values in app.work_item_forms.catalog_status (catalog visibility is derived from form active version and bound service status); memberships and grants of role.adminOrg.editor

BEGIN;

ALTER TABLE app.participants DROP CONSTRAINT IF EXISTS chk_participants_entity_kind;

ALTER TABLE app.participants ADD CONSTRAINT chk_participants_entity_kind CHECK (entity_kind IN ('order', 'service', 'product', 'catalog', 'process', 'group'));

COMMENT ON COLUMN app.participants.entity_kind IS
    'Subject category the participant belongs to: order, service, product, catalog, process, or group.';

INSERT INTO app.participants (
    id, participant_key, entity_kind, resolution_kind, name, description, is_system
) VALUES
(
    '880e8400-e29b-41d4-a716-446655440029',
    'group.owner',
    'group',
    'user',
    '{"english":"Group owner","russian":"Владелец группы"}'::jsonb,
    $pdesc${"english":"The group owner is the accountable owner of a target group (app.groups.group_owner). Assign an approval, a manual task, an acceptance, a service request, or a watch-list entry to this participant when the step must reach the owner of a specific group, or the owner of a group passed through process context.\n\nThe step configures the target group id as either a literal group or a process context $ref binding (for example start.object_id, start.payload.answers.<field>.id, or activities.<step>.id). The engine resolves that UUID and reads app.groups.group_owner.\n\nWhen the target group id is missing, invalid, or matches no row in app.groups, the participant does not resolve. There is no fallback.","russian":"Владелец группы — ответственный владелец целевой группы (app.groups.group_owner). Назначайте этому участнику согласование, ручную задачу, приёмку, сервисную заявку или запись в списке наблюдателей, когда шаг должен дойти до владельца конкретной группы или группы, переданной через контекст процесса.\n\nШаг задаёт идентификатор целевой группы либо как литерал группы, либо как привязку $ref к контексту процесса (например, start.object_id, start.payload.answers.<field>.id или activities.<step>.id). Движок разрешает этот UUID и читает app.groups.group_owner.\n\nКогда идентификатор целевой группы отсутствует, недействителен или не соответствует ни одной строке в app.groups, участник не разрешается. Запасного разрешения нет."}$pdesc$::jsonb,
    true
)
ON CONFLICT (participant_key) DO UPDATE SET
    entity_kind = EXCLUDED.entity_kind,
    resolution_kind = EXCLUDED.resolution_kind,
    name = EXCLUDED.name,
    description = EXCLUDED.description,
    is_system = EXCLUDED.is_system;

DROP TRIGGER IF EXISTS tgr_work_item_forms_demote_catalog_status ON app.work_item_forms;

DROP FUNCTION IF EXISTS app.tgr_work_item_forms_demote_catalog_status();

-- When the service binding is cleared, including FK ON DELETE SET NULL,
-- catalog_order returns to 0. INSERT does not clear a binding.
CREATE OR REPLACE FUNCTION app.tgr_work_item_forms_reset_catalog_order()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.service_id IS NULL AND OLD.service_id IS NOT NULL THEN
        NEW.catalog_order := 0;
    END IF;
    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_work_item_forms_reset_catalog_order() IS
    'BEFORE UPDATE OF service_id on app.work_item_forms. When the service binding is cleared, including a foreign key ON DELETE SET NULL, sets catalog_order to 0. Returns NEW unchanged otherwise. Not used on INSERT.';

DROP TRIGGER IF EXISTS tgr_work_item_forms_reset_catalog_order ON app.work_item_forms;

CREATE TRIGGER tgr_work_item_forms_reset_catalog_order
BEFORE UPDATE OF service_id ON app.work_item_forms
FOR EACH ROW EXECUTE FUNCTION app.tgr_work_item_forms_reset_catalog_order();

DROP INDEX IF EXISTS app.idx_work_item_forms_service_status_order;

-- Catalog service page: bound forms of one service, by grid order.
CREATE INDEX IF NOT EXISTS idx_work_item_forms_service_order
    ON app.work_item_forms USING btree (service_id, catalog_order);

ALTER TABLE app.work_item_forms DROP CONSTRAINT IF EXISTS chk_work_item_forms_catalog_status;

ALTER TABLE app.work_item_forms DROP COLUMN IF EXISTS catalog_status;

DROP TYPE IF EXISTS app.work_item_form_catalog_status;

-- Chats module access. Fresh installs get the same key and grants from
-- db/init/09_authorization.sql. Re-running this block keeps an upgraded
-- database on that same end state. granted_by is the seeded admin principal
-- (app.users.username = 'admin'), the same row 09_authorization.sql records.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('chats:module:access', 'chats', 'Access to the Chats module')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

DO $$
DECLARE
    sys_user_id UUID;
    granted_count INTEGER;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'Chats module permission grant failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'chats:module:access', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN ('sysadmins', 'role.users.registered')
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE g.group_name IN ('sysadmins', 'role.users.registered')
      AND gp.permission_key = 'chats:module:access';

    IF granted_count <> 2 THEN
        RAISE EXCEPTION 'Chats module permission grant failed: a required system group is missing.';
    END IF;
END $$;

-- Public module toggle. ON CONFLICT DO NOTHING keeps a value an operator already changed.
INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES
    ('Application.System.Modules', 'chats.module.enabled', 'all', 'true', '{"type":"boolean"}', 'true', 'Enable Chats module in this installation. When disabled, the Chats module is turned off for all users (contextual entity chats in Work stay unaffected).', true)
ON CONFLICT (section_path, setting_name, environment) DO NOTHING;

-- Channel contour, posting policy, and discovery indexes. Fresh installs get the
-- same columns, checks, comments, and indexes from db/init. Re-running this
-- block keeps an upgraded database on that same end state. New columns are
-- appended, matching CREATE TABLE order in db/init/05_tables.sql.
COMMENT ON TYPE app.comm_channel_visibility IS
    'Access visibility of a conversation: entity_bound (governed by the parent entity module resolver), public (joinable within the channel organization visibility contour), private (members only), or direct (explicit participants only).';

ALTER TABLE app.comm_conversations ADD COLUMN IF NOT EXISTS home_organization_id UUID REFERENCES app.organizations(org_id) ON DELETE SET NULL;

ALTER TABLE app.comm_conversations ADD COLUMN IF NOT EXISTS posting_policy VARCHAR(32) NOT NULL DEFAULT 'all_members';

ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS chk_comm_conversations_posting_policy;

ALTER TABLE app.comm_conversations ADD CONSTRAINT chk_comm_conversations_posting_policy CHECK (posting_policy IN ('all_members', 'announcement') AND (kind = 'channel'::app.comm_conversation_kind OR posting_policy = 'all_members'));

ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS chk_comm_conversations_visibility_kind;

ALTER TABLE app.comm_conversations ADD CONSTRAINT chk_comm_conversations_visibility_kind CHECK ((kind = 'entity'::app.comm_conversation_kind AND visibility = 'entity_bound'::app.comm_channel_visibility) OR (kind = 'direct'::app.comm_conversation_kind AND visibility = 'direct'::app.comm_channel_visibility) OR (kind = 'channel'::app.comm_conversation_kind AND visibility IN ('public'::app.comm_channel_visibility, 'private'::app.comm_channel_visibility)));

COMMENT ON COLUMN app.comm_conversations.home_organization_id IS 'Owning organization contour for policy-scoped public channel discovery and self-join. NULL for entity/direct conversations or unaffiliated private channels.';

COMMENT ON COLUMN app.comm_conversations.posting_policy IS 'Channel posting policy: all_members (every active member may post) or announcement (only channel owner/admin, system accounts, and members with can_post = true may post).';

ALTER TABLE app.comm_conversation_members ADD COLUMN IF NOT EXISTS can_post BOOLEAN NOT NULL DEFAULT false;

COMMENT ON COLUMN app.comm_conversation_members.can_post IS 'Explicit posting grant for a member in an announcement-mode channel (for example a designated bot). Owners, admins, and system accounts may post regardless of this flag.';

CREATE INDEX IF NOT EXISTS idx_comm_conversations_kind_visibility_org
    ON app.comm_conversations USING btree (kind, visibility, home_organization_id)
    WHERE kind = 'channel'::app.comm_conversation_kind AND is_archived = false;

CREATE INDEX IF NOT EXISTS idx_comm_conversations_linked_group
    ON app.comm_conversations USING btree (linked_group_id)
    WHERE linked_group_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_comm_messages_top_level
    ON app.comm_messages USING btree (conversation_id, created_at DESC, id DESC)
    WHERE thread_root_id IS NULL;

-- Standalone channel creation. granted_by is the seeded admin principal.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('chats:channels:create', 'chats', 'Create standalone channels in the Chats module')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

DO $$
DECLARE
    sys_user_id UUID;
    granted_count INTEGER;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'Channel create permission grant failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'chats:channels:create', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN ('sysadmins', 'role.users.registered')
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE g.group_name IN ('sysadmins', 'role.users.registered')
      AND gp.permission_key = 'chats:channels:create';

    IF granted_count <> 2 THEN
        RAISE EXCEPTION 'Channel create permission grant failed: a required system group is missing.';
    END IF;
END $$;

-- Organization hierarchy head. Fresh init and this upgrade converge:
-- column order, fk_organizations_head_user_id, comments, index, trigger and
-- function bodies, events-library rows, the permission grant, and procedure rows.

ALTER TABLE app.organizations ADD COLUMN IF NOT EXISTS head_user_id UUID CONSTRAINT fk_organizations_head_user_id REFERENCES app.users(user_id) ON DELETE RESTRICT;

COMMENT ON COLUMN app.organizations.head_user_id IS 'Hierarchy head of the organization (standard account belonging to this organization with manager_user_id IS NULL). For the system organization this mirrors the single standard-staff hierarchy root. NULL when unassigned or after the last member leaves.';

-- Hierarchy-head lookups. Partial because an unassigned head is NULL.
CREATE INDEX IF NOT EXISTS idx_organizations_head_user_id
    ON app.organizations USING btree (head_user_id)
    WHERE head_user_id IS NOT NULL;

CREATE OR REPLACE FUNCTION app.tgr_organizations_head_guard()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.head_user_id IS NULL THEN
    RETURN NEW;
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM app.users u
    WHERE u.user_id = NEW.head_user_id
      AND u.account_type = 'standard'::app.account_type
  ) THEN
    RAISE EXCEPTION 'organization hierarchy head must be a standard account'
      USING ERRCODE = 'check_violation';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM app.organization_staff os
    WHERE os.org_id = NEW.org_id
      AND os.user_id = NEW.head_user_id
  ) THEN
    RAISE EXCEPTION 'organization hierarchy head must belong to the organization'
      USING ERRCODE = 'check_violation';
  END IF;

  IF NOT EXISTS (
    SELECT 1
    FROM app.users_standard_profiles sp
    WHERE sp.user_id = NEW.head_user_id
      AND sp.manager_user_id IS NULL
  ) THEN
    RAISE EXCEPTION 'organization hierarchy head cannot have a manager'
      USING ERRCODE = 'check_violation';
  END IF;

  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_organizations_head_guard() IS
  'BEFORE INSERT OR UPDATE OF head_user_id on app.organizations. NULL is allowed. A non-NULL head must be a standard account, a member of that organization, and a hierarchy root (manager_user_id IS NULL).';

DROP TRIGGER IF EXISTS tgr_organizations_head_guard ON app.organizations;
CREATE TRIGGER tgr_organizations_head_guard
  BEFORE INSERT OR UPDATE OF head_user_id ON app.organizations
  FOR EACH ROW
  EXECUTE FUNCTION app.tgr_organizations_head_guard();

-- Backfill only the system organization, after tgr_organizations_head_guard is
-- in place. The chosen row is the standard staff root (is_staff, no manager)
-- that already belongs to that organization. NULL stays NULL when no such
-- member exists.
UPDATE app.organizations o
SET head_user_id = (
    SELECT u.user_id
    FROM app.organization_staff os
    JOIN app.users u ON u.user_id = os.user_id
    JOIN app.users_standard_profiles sp ON sp.user_id = u.user_id
    WHERE os.org_id = o.org_id
      AND sp.is_staff = true
      AND sp.manager_user_id IS NULL
      AND u.account_type = 'standard'::app.account_type
    ORDER BY u.created_at ASC NULLS LAST, u.user_id ASC
    LIMIT 1
)
WHERE o.is_system = true
  AND o.head_user_id IS NULL
  AND EXISTS (
    SELECT 1
    FROM app.organization_staff os
    JOIN app.users u ON u.user_id = os.user_id
    JOIN app.users_standard_profiles sp ON sp.user_id = u.user_id
    WHERE os.org_id = o.org_id
      AND sp.is_staff = true
      AND sp.manager_user_id IS NULL
      AND u.account_type = 'standard'::app.account_type
  );

CREATE OR REPLACE FUNCTION app.tgr_users_standard_profiles_manager_no_cycle()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  cur UUID;
  depth INT := 0;
  subject_type app.account_type;
BEGIN
  SELECT account_type INTO subject_type
  FROM app.users
  WHERE user_id = NEW.user_id;

  -- Single staff-tree root: only among standard staff (is_staff). End users may have
  -- NULL manager; that is not a second org root. System accounts are excluded.
  -- app.manager_root_transfer=1 (transaction-local) allows a brief second root during takeover.
  IF NEW.manager_user_id IS NULL
     AND subject_type = 'standard'::app.account_type
     AND NEW.is_staff THEN
    IF COALESCE(current_setting('app.manager_root_transfer', true), '') = '1' THEN
      RETURN NEW;
    END IF;
    IF EXISTS (
      SELECT 1
      FROM app.users_standard_profiles sp
      JOIN app.users u ON u.user_id = sp.user_id
      WHERE sp.manager_user_id IS NULL
        AND u.account_type = 'standard'::app.account_type
        AND sp.is_staff
        AND sp.user_id <> NEW.user_id
    ) THEN
      RAISE EXCEPTION 'only one staff-account hierarchy root is allowed'
        USING ERRCODE = 'unique_violation';
    END IF;
    RETURN NEW;
  END IF;

  IF NEW.manager_user_id IS NULL THEN
    RETURN NEW;
  END IF;

  -- A hierarchy head cannot gain a manager. app.manager_root_transfer=1
  -- (transaction-local) allows the takeover that assigns one anyway.
  IF COALESCE(current_setting('app.manager_root_transfer', true), '') <> '1' THEN
    IF EXISTS (
      SELECT 1
      FROM app.organizations o
      WHERE o.head_user_id = NEW.user_id
    ) THEN
      RAISE EXCEPTION 'organization hierarchy head cannot have a manager'
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  IF NEW.manager_user_id = NEW.user_id THEN
    RAISE EXCEPTION 'manager_user_id cannot equal user_id'
      USING ERRCODE = 'check_violation';
  END IF;

  cur := NEW.manager_user_id;
  WHILE cur IS NOT NULL LOOP
    depth := depth + 1;
    IF depth > 64 THEN
      RAISE EXCEPTION 'manager hierarchy depth exceeds 64 (cycle or corrupt data)'
        USING ERRCODE = 'check_violation';
    END IF;
    IF cur = NEW.user_id THEN
      RAISE EXCEPTION 'manager hierarchy cycle detected'
        USING ERRCODE = 'check_violation';
    END IF;
    SELECT p.manager_user_id INTO cur
    FROM app.users_standard_profiles p
    WHERE p.user_id = cur;
  END LOOP;

  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_users_standard_profiles_manager_no_cycle() IS
  'Rejects manager cycles/depth overflow; enforces at most one standard-staff hierarchy root (is_staff; system accounts and end users excluded). Single-root check skipped when app.manager_root_transfer=1 (tx-local hard takeover). Rejects a non-NULL manager on an organization hierarchy head unless app.manager_root_transfer=1.';

CREATE OR REPLACE FUNCTION app.tgr_organization_staff_guard()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
  uid uuid;
  oid uuid;
  acct app.account_type;
  staff boolean;
  mgr uuid;
  org_is_system boolean;
  is_protected boolean;
BEGIN
  IF COALESCE(current_setting('app.org_staff_bot_sync', true), '') = '1' THEN
    IF TG_OP = 'DELETE' THEN
      RETURN OLD;
    END IF;
    RETURN NEW;
  END IF;

  IF TG_OP = 'DELETE' THEN
    uid := OLD.user_id;
    oid := OLD.org_id;
  ELSE
    uid := NEW.user_id;
    oid := NEW.org_id;
  END IF;

  SELECT u.account_type INTO acct
  FROM app.users u
  WHERE u.user_id = uid;

  IF acct = 'bot'::app.account_type THEN
    -- Organization ON DELETE CASCADE runs after the parent row is gone.
    -- That DELETE is not a direct membership edit. INSERT, UPDATE, and a
    -- DELETE while the organization still exists stay rejected.
    IF TG_OP = 'DELETE' AND NOT EXISTS (
      SELECT 1 FROM app.organizations o WHERE o.org_id = oid
    ) THEN
      RETURN OLD;
    END IF;
    RAISE EXCEPTION 'bot organization membership is derived'
      USING ERRCODE = 'check_violation';
  END IF;

  SELECT sp.is_staff, sp.manager_user_id INTO staff, mgr
  FROM app.users_standard_profiles sp
  WHERE sp.user_id = uid;

  is_protected := (acct = 'system'::app.account_type)
    OR (acct = 'standard'::app.account_type AND staff IS TRUE AND mgr IS NULL);

  IF is_protected THEN
    SELECT o.is_system INTO org_is_system
    FROM app.organizations o
    WHERE o.org_id = oid;

    IF TG_OP = 'DELETE' THEN
      IF COALESCE(org_is_system, false) THEN
        RAISE EXCEPTION 'account may only belong to the system organization'
          USING ERRCODE = 'check_violation';
      END IF;
    ELSE
      IF NOT COALESCE(org_is_system, false) THEN
        RAISE EXCEPTION 'account may only belong to the system organization'
          USING ERRCODE = 'check_violation';
      END IF;
    END IF;
  END IF;

  -- The hierarchy head cannot leave, including by moving the membership to
  -- another organization. Organization ON DELETE CASCADE runs after the parent
  -- row is gone, so this EXISTS is false and the cascade succeeds.
  IF TG_OP = 'DELETE'
     OR (
       TG_OP = 'UPDATE'
       AND (NEW.org_id IS DISTINCT FROM OLD.org_id OR NEW.user_id IS DISTINCT FROM OLD.user_id)
     ) THEN
    IF EXISTS (
      SELECT 1
      FROM app.organizations o
      WHERE o.org_id = OLD.org_id
        AND o.head_user_id = OLD.user_id
    ) THEN
      RAISE EXCEPTION 'organization hierarchy head cannot leave the organization'
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_organization_staff_guard() IS
  'BEFORE INSERT OR UPDATE OR DELETE on app.organization_staff. Ignores writes under app.org_staff_bot_sync. Rejects direct bot membership edits. Permits a cascade DELETE of a bot membership when the parent organization no longer exists. System accounts and the standard staff hierarchy root may belong only to the system organization (non-system row delete allowed for legacy cleanup). Rejects DELETE, or an UPDATE that changes org_id or user_id, when the row is the organization hierarchy head. A cascade DELETE of the organization succeeds because the organization row is already gone.';

INSERT INTO app.event_object_schemas (
    object_key, schema_version, core_schema, example_core, change_note, introduced_in
) VALUES (
    'organizations.organization',
    1,
    $organizations_organization_schema$
{
  "type": "object",
  "additionalProperties": false,
  "required": [
    "org_name",
    "org_status",
    "is_system",
    "region_id",
    "address",
    "contact_email",
    "contact_phone",
    "website",
    "notes",
    "staff_count"
  ],
  "properties": {
    "org_name": {
      "type": "string",
      "x-label": {
        "english": "Organization name",
        "russian": "Название организации"
      },
      "x-description": {
        "english": "Official name of the organization (app.organizations.org_name). Unique among organizations and limited to 255 characters.",
        "russian": "Официальное название организации (app.organizations.org_name). Уникально среди организаций и не длиннее 255 символов."
      }
    },
    "org_status": {
      "type": "string",
      "enum": [
        "active",
        "inactive",
        "suspended"
      ],
      "x-label": {
        "english": "Status",
        "russian": "Статус"
      },
      "x-description": {
        "english": "Status of the organization: active, inactive, or suspended.",
        "russian": "Статус организации: active, inactive или suspended."
      }
    },
    "is_system": {
      "type": "boolean",
      "x-label": {
        "english": "System organization",
        "russian": "Системная организация"
      },
      "x-description": {
        "english": "True when this row is the system organization, the deployment owner. At most one organization has this flag.",
        "russian": "Истина, если это системная организация — владелец развёртывания. Такой флаг может быть только у одной организации."
      }
    },
    "head_user_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Hierarchy head",
        "russian": "Глава иерархии"
      },
      "x-description": {
        "english": "User id of the organization hierarchy head (app.organizations.head_user_id). A standard account in this organization with no manager. Null when unassigned.",
        "russian": "Идентификатор пользователя — главы иерархии организации (app.organizations.head_user_id). Учётная запись standard в этой организации без руководителя. Null, если глава не назначена."
      }
    },
    "region_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Region",
        "russian": "Регион"
      },
      "x-description": {
        "english": "Region dictionary item (app.organizations.region_id). Null when no region is set. The region selects the regional organization form.",
        "russian": "Элемент словаря регионов (app.organizations.region_id). Null, если регион не задан. Регион выбирает региональную форму организации."
      }
    },
    "address": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Address",
        "russian": "Адрес"
      },
      "x-description": {
        "english": "General address (app.organizations.address), limited to 500 characters. Null when unset.",
        "russian": "Общий адрес (app.organizations.address), не длиннее 500 символов. Null, если не задан."
      }
    },
    "contact_email": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Contact email",
        "russian": "Контактная электронная почта"
      },
      "x-description": {
        "english": "Contact email address (app.organizations.contact_email), limited to 255 characters. Null when unset.",
        "russian": "Контактный адрес электронной почты (app.organizations.contact_email), не длиннее 255 символов. Null, если не задан."
      }
    },
    "contact_phone": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Contact phone",
        "russian": "Контактный телефон"
      },
      "x-description": {
        "english": "Contact phone (app.organizations.contact_phone), limited to 50 characters. Null when unset.",
        "russian": "Контактный телефон (app.organizations.contact_phone), не длиннее 50 символов. Null, если не задан."
      }
    },
    "website": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Website",
        "russian": "Сайт"
      },
      "x-description": {
        "english": "Website (app.organizations.website), limited to 255 characters. Null when unset.",
        "russian": "Сайт (app.organizations.website), не длиннее 255 символов. Null, если не задан."
      }
    },
    "notes": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Notes",
        "russian": "Заметки"
      },
      "x-description": {
        "english": "Free-form notes (app.organizations.notes), limited to 2000 characters. Null when unset.",
        "russian": "Произвольные заметки (app.organizations.notes), не длиннее 2000 символов. Null, если не заданы."
      }
    },
    "staff_count": {
      "type": "integer",
      "x-label": {
        "english": "Staff count",
        "russian": "Число сотрудников"
      },
      "x-description": {
        "english": "Number of staff rows in app.organization_staff after this event.",
        "russian": "Число строк сотрудников в app.organization_staff после этого события."
      }
    },
    "added_user_ids": {
      "type": "array",
      "items": {
        "type": "string",
        "format": "uuid"
      },
      "x-label": {
        "english": "Added users",
        "russian": "Добавленные пользователи"
      },
      "x-description": {
        "english": "User ids added to the organization by this event. Present only on organizations.organization.staff_added.",
        "russian": "Идентификаторы пользователей, добавленных в организацию этим событием. Присутствует только в organizations.organization.staff_added."
      }
    },
    "removed_user_ids": {
      "type": "array",
      "items": {
        "type": "string",
        "format": "uuid"
      },
      "x-label": {
        "english": "Removed users",
        "russian": "Удалённые пользователи"
      },
      "x-description": {
        "english": "User ids removed from the organization by this event. Present only on organizations.organization.staff_removed.",
        "russian": "Идентификаторы пользователей, удалённых из организации этим событием. Присутствует только в organizations.organization.staff_removed."
      }
    }
  }
}
$organizations_organization_schema$::jsonb,
    $organizations_organization_example${"org_name":"Northwind Trading","org_status":"active","is_system":false,"head_user_id":null,"region_id":"550e8400-e29b-41d4-a716-4466554400aa","address":"12 Harbor Street","contact_email":"office@northwind.example","contact_phone":"+1-555-0100","website":"https://northwind.example","notes":"Regional sales office.","staff_count":8}$organizations_organization_example$::jsonb,
    NULL,
    '0.28.18'
)
ON CONFLICT (object_key, schema_version) DO UPDATE SET
    core_schema = EXCLUDED.core_schema,
    example_core = EXCLUDED.example_core,
    change_note = EXCLUDED.change_note,
    introduced_in = EXCLUDED.introduced_in;

INSERT INTO app.event_types (
    event_type, object_key, action, status, has_changes, is_deletion,
    name, summary, description, introduced_in
) VALUES (
    'organizations.organization.head_changed',
    'organizations.organization',
    'head_changed',
    'active',
    true,
    false,
    '{"english":"Organization hierarchy head changed","russian":"Глава иерархии организации изменена"}'::jsonb,
    '{"english":"The hierarchy head of an organization was changed.","russian":"Изменена глава иерархии организации."}'::jsonb,
    $organizations_organization_head_changed_desc${"english":"Published by the organizations module in the same transaction that changes head_user_id. object_id is the organization id. object_version is app.organizations.object_version after this change. initiator_user_id is the account that changed the hierarchy head.\n\ncore carries the full organization snapshot: organization name, status, system flag, hierarchy head, region, address, contact email, contact phone, website, notes, and staff count. added_user_ids and removed_user_ids are absent. custom carries the enabled fields of the regional organization form: form_version_id and fields, each field with a key, a type, and a value. When no regional form is pinned, form_version_id is null and fields is an empty array. changes carries {from, to} pairs for the core and custom attributes that differ, including head_user_id.\n\nTypical subscribers: the org history projector, audit, and notifications.","russian":"Публикуется модулем organizations в той же транзакции, которая меняет head_user_id. object_id — id организации. object_version — значение app.organizations.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила главу иерархии.\n\ncore содержит полный снимок организации: название, статус, признак системной организации, главу иерархии, регион, адрес, контактную электронную почту, контактный телефон, сайт, заметки и число сотрудников. added_user_ids и removed_user_ids отсутствуют. custom содержит включённые поля региональной формы организации: form_version_id и fields, у каждого поля ключ, тип и значение. Когда региональная форма не закреплена, form_version_id равен null, а fields — пустой массив. changes содержит пары {from, to} для атрибутов core и custom, которые отличаются, включая head_user_id.\n\nТипичные подписчики: проектор истории организаций, аудит и уведомления."}$organizations_organization_head_changed_desc$::jsonb,
    '0.29.7'
)
ON CONFLICT (event_type) DO UPDATE SET
    object_key = EXCLUDED.object_key,
    action = EXCLUDED.action,
    status = EXCLUDED.status,
    has_changes = EXCLUDED.has_changes,
    is_deletion = EXCLUDED.is_deletion,
    name = EXCLUDED.name,
    summary = EXCLUDED.summary,
    description = EXCLUDED.description,
    introduced_in = EXCLUDED.introduced_in;

-- Change organization hierarchy head. granted_by is the seeded admin principal.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminOrg:organizations:change_head:all', 'adminOrg', 'Change organization hierarchy head')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

DO $$
DECLARE
    sys_user_id UUID;
    granted_count INTEGER;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'Organization hierarchy head permission grant failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminOrg:organizations:change_head:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN ('sysadmins', 'role.adminOrg.admin')
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE g.group_name IN ('sysadmins', 'role.adminOrg.admin')
      AND gp.permission_key = 'adminOrg:organizations:change_head:all';

    IF granted_count <> 2 THEN
        RAISE EXCEPTION 'Organization hierarchy head permission grant failed: a required system group is missing.';
    END IF;
END $$;

INSERT INTO app.process_procedures (
    id, procedure_key, object_key, action, activity_type,
    payload_format, schema_version, name, description,
    input_schema, output_schema, is_system
) VALUES
(
    '990e8400-e29b-41d4-a716-446655440041',
    'organizations.organization.get',
    'organizations.organization',
    'get',
    'system',
    'json',
    1,
    $pp_organizations_organization_get_name${"english": "Get", "russian": "Получить"}$pp_organizations_organization_get_name$::jsonb,
    $pp_organizations_organization_get_description${"english": "Looks up an organization by organization id (priority 1) or organization name (priority 2). Writes whether an organization was found, the profile fields, the hierarchy head, staff user ids, and custom answers.", "russian": "Ищет организацию по id (приоритет 1) или названию (приоритет 2). Записывает, найдена ли организация, поля профиля, главу иерархии, id сотрудников и пользовательские ответы."}$pp_organizations_organization_get_description$::jsonb,
    $pp_organizations_organization_get_input$
[
  {
    "key": "target_id",
    "type": "organization_id",
    "required": false,
    "source": "both",
    "label": {
      "english": "Organization ID",
      "russian": "ID организации"
    },
    "description": {
      "english": "Organization id. Lookup priority 1.",
      "russian": "ID организации. Приоритет поиска 1."
    }
  },
  {
    "key": "org_name",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Organization name",
      "russian": "Название организации"
    },
    "description": {
      "english": "Organization name. Lookup priority 2.",
      "russian": "Название организации. Приоритет поиска 2."
    }
  }
]
$pp_organizations_organization_get_input$::jsonb,
    $pp_organizations_organization_get_output$
[
  {
    "key": "found",
    "type": "boolean",
    "label": {
      "english": "Found",
      "russian": "Найдена"
    },
    "description": {
      "english": "Whether an organization matching the lookup was found.",
      "russian": "Найдена ли организация по условиям поиска."
    },
    "example": true
  },
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Organization ID",
      "russian": "ID организации"
    },
    "description": {
      "english": "Organization id.",
      "russian": "ID организации."
    },
    "example": "<uuid>"
  },
  {
    "key": "org_name",
    "type": "string",
    "label": {
      "english": "Organization name",
      "russian": "Название организации"
    },
    "description": {
      "english": "Organization name.",
      "russian": "Название организации."
    },
    "example": "North Region Clinic"
  },
  {
    "key": "org_status",
    "type": "enum",
    "enum": [
      "active",
      "inactive",
      "suspended"
    ],
    "label": {
      "english": "Organization status",
      "russian": "Статус организации"
    },
    "description": {
      "english": "Organization status.",
      "russian": "Статус организации."
    },
    "example": "active"
  },
  {
    "key": "is_system",
    "type": "boolean",
    "label": {
      "english": "System",
      "russian": "Системная"
    },
    "description": {
      "english": "Whether the organization is the system organization.",
      "russian": "Признак того, что организация является системной."
    },
    "example": false
  },
  {
    "key": "head_user_id",
    "type": "uuid",
    "label": {
      "english": "Hierarchy head",
      "russian": "Глава иерархии"
    },
    "description": {
      "english": "User id of the organization hierarchy head. Null when unassigned.",
      "russian": "ID пользователя — главы иерархии организации. Null, если глава не назначена."
    },
    "example": "<uuid>"
  },
  {
    "key": "region_id",
    "type": "uuid",
    "label": {
      "english": "Region",
      "russian": "Регион"
    },
    "description": {
      "english": "Region id from the regions reference dictionary.",
      "russian": "ID региона из справочника регионов."
    },
    "example": "<uuid>"
  },
  {
    "key": "address",
    "type": "string",
    "label": {
      "english": "Address",
      "russian": "Адрес"
    },
    "description": {
      "english": "Address. Null when the organization has none.",
      "russian": "Адрес. Null, если адреса нет."
    },
    "example": "12 Main Street"
  },
  {
    "key": "contact_email",
    "type": "string",
    "label": {
      "english": "Contact email",
      "russian": "Контактный email"
    },
    "description": {
      "english": "Contact email. Null when the organization has none.",
      "russian": "Контактный email. Null, если email нет."
    },
    "example": "office@example.com"
  },
  {
    "key": "contact_phone",
    "type": "string",
    "label": {
      "english": "Contact phone",
      "russian": "Контактный телефон"
    },
    "description": {
      "english": "Contact phone. Null when the organization has none.",
      "russian": "Контактный телефон. Null, если телефона нет."
    },
    "example": "+77011234567"
  },
  {
    "key": "website",
    "type": "string",
    "label": {
      "english": "Website",
      "russian": "Веб-сайт"
    },
    "description": {
      "english": "Website. Null when the organization has none.",
      "russian": "Веб-сайт. Null, если сайта нет."
    },
    "example": "https://example.com"
  },
  {
    "key": "notes",
    "type": "string",
    "label": {
      "english": "Notes",
      "russian": "Примечания"
    },
    "description": {
      "english": "Notes. Null when the organization has none.",
      "russian": "Примечания. Null, если примечаний нет."
    },
    "example": "Main site"
  },
  {
    "key": "staff_user_ids",
    "type": "array",
    "label": {
      "english": "Staff user IDs",
      "russian": "ID сотрудников"
    },
    "description": {
      "english": "User ids of the organization staff.",
      "russian": "ID пользователей, которые состоят в организации."
    },
    "example": [
      "<uuid>"
    ]
  },
  {
    "key": "answers",
    "type": "object",
    "label": {
      "english": "Answers",
      "russian": "Ответы"
    },
    "description": {
      "english": "Custom-field answers object.",
      "russian": "Объект ответов пользовательских полей."
    },
    "example": {}
  }
]
$pp_organizations_organization_get_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440047',
    'organizations.organization.change_head',
    'organizations.organization',
    'change_head',
    'system',
    'json',
    1,
    $pp_organizations_organization_change_head_name${"english": "Change hierarchy head", "russian": "Сменить главу иерархии"}$pp_organizations_organization_change_head_name$::jsonb,
    $pp_organizations_organization_change_head_description${"english": "Sets the hierarchy head of the organization identified by target_id to new_head_id. The new head must be an existing standard account, must already belong to the organization, and must have no manager. Emits organizations.organization.head_changed. Writes the organization id and the hierarchy head user id.", "russian": "Назначает главой иерархии организации, id которой задаёт target_id, учётную запись new_head_id. Новая глава должна быть существующей учётной записью типа standard, уже состоять в организации и не иметь руководителя. Публикует organizations.organization.head_changed. Записывает id организации и id пользователя — главы иерархии."}$pp_organizations_organization_change_head_description$::jsonb,
    $pp_organizations_organization_change_head_input$
[
  {
    "key": "target_id",
    "type": "organization_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Target organization ID",
      "russian": "ID целевой организации"
    },
    "description": {
      "english": "Organization id of the organization whose hierarchy head changes.",
      "russian": "ID организации, у которой меняется глава иерархии."
    }
  },
  {
    "key": "new_head_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "New hierarchy head",
      "russian": "Новая глава иерархии"
    },
    "description": {
      "english": "User id of the new hierarchy head. The account must be standard, must already belong to the organization, and must have no manager.",
      "russian": "ID новой главы иерархии. Учётная запись должна быть типа standard, уже состоять в организации и не иметь руководителя."
    }
  }
]
$pp_organizations_organization_change_head_input$::jsonb,
    $pp_organizations_organization_change_head_output$
[
  {
    "key": "organization_id",
    "type": "uuid",
    "label": {
      "english": "Organization ID",
      "russian": "ID организации"
    },
    "description": {
      "english": "Organization id.",
      "russian": "ID организации."
    },
    "example": "<uuid>"
  },
  {
    "key": "head_user_id",
    "type": "uuid",
    "label": {
      "english": "Hierarchy head",
      "russian": "Глава иерархии"
    },
    "description": {
      "english": "User id of the hierarchy head after the change.",
      "russian": "ID пользователя — главы иерархии после смены."
    },
    "example": "<uuid>"
  }
]
$pp_organizations_organization_change_head_output$::jsonb,
    true
)
ON CONFLICT (procedure_key) DO UPDATE SET
    object_key = EXCLUDED.object_key,
    action = EXCLUDED.action,
    activity_type = EXCLUDED.activity_type,
    payload_format = EXCLUDED.payload_format,
    schema_version = EXCLUDED.schema_version,
    name = EXCLUDED.name,
    description = EXCLUDED.description,
    input_schema = EXCLUDED.input_schema,
    output_schema = EXCLUDED.output_schema,
    is_system = EXCLUDED.is_system;

-- User Accounts permissions and roles. Fresh installs get the same keys and
-- groups from db/init/09_authorization.sql. Re-running this block keeps an
-- upgraded database on that same end state. granted_by is the seeded admin
-- principal (app.users.username = 'admin').
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminOrg:users:manage_status:all', 'adminOrg', 'Change user account status and expiration'),
    ('adminOrg:users:manage_roles:all', 'adminOrg', 'Assign or revoke system role groups for accounts'),
    ('adminOrg:users:transfer_root:all', 'adminOrg', 'Transfer organization staff hierarchy root'),
    ('adminOrg:bots:manage_status:all', 'adminOrg', 'Change bot account status and expiration')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

DO $$
DECLARE
    sys_user_id UUID;
    granted_count INTEGER;
    helpdesk_group_id UUID;
    user_admin_group_id UUID;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'User Accounts role seed failed: admin user is missing.';
    END IF;

    -- Both groups must receive every new key. 2 groups x 4 keys = 8 rows.
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, p.permission_key, sys_user_id
    FROM app.groups g
    CROSS JOIN app.permissions p
    WHERE g.group_name IN ('sysadmins', 'role.adminOrg.admin')
      AND p.permission_key IN (
          'adminOrg:users:manage_status:all',
          'adminOrg:users:manage_roles:all',
          'adminOrg:users:transfer_root:all',
          'adminOrg:bots:manage_status:all'
      )
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE g.group_name IN ('sysadmins', 'role.adminOrg.admin')
      AND gp.permission_key IN (
          'adminOrg:users:manage_status:all',
          'adminOrg:users:manage_roles:all',
          'adminOrg:users:transfer_root:all',
          'adminOrg:bots:manage_status:all'
      );

    IF granted_count <> 8 THEN
        RAISE EXCEPTION 'User Accounts permission grant failed: expected 8 grants for sysadmins and role.adminOrg.admin, found %', granted_count;
    END IF;

    INSERT INTO app.groups (
        group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status
    ) VALUES (
        gen_random_uuid(),
        'role.adminOrg.userHelpdesk',
        'Role User Accounts Helpdesk',
        true,
        sys_user_id,
        sys_user_id,
        'User Accounts Helpdesk (read standard and bot accounts and history, reset passwords, and change account status and expiration)',
        'active'
    )
    ON CONFLICT (group_name) DO UPDATE SET
        display_name = EXCLUDED.display_name,
        group_description = EXCLUDED.group_description,
        is_system = true,
        group_status = 'active';

    INSERT INTO app.groups (
        group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status
    ) VALUES (
        gen_random_uuid(),
        'role.adminOrg.userAdmin',
        'Role User Accounts Administrators',
        true,
        sys_user_id,
        sys_user_id,
        'User Accounts Administrators (full standard and bot account lifecycle and non-system group memberships; excludes system role assignments, hierarchy root transfer, API keys, and organization settings)',
        'active'
    )
    ON CONFLICT (group_name) DO UPDATE SET
        display_name = EXCLUDED.display_name,
        group_description = EXCLUDED.group_description,
        is_system = true,
        group_status = 'active';

    SELECT group_id INTO helpdesk_group_id FROM app.groups WHERE group_name = 'role.adminOrg.userHelpdesk' LIMIT 1;
    SELECT group_id INTO user_admin_group_id FROM app.groups WHERE group_name = 'role.adminOrg.userAdmin' LIMIT 1;
    IF helpdesk_group_id IS NULL OR user_admin_group_id IS NULL THEN
        RAISE EXCEPTION 'User Accounts role seed failed: a required system group is missing.';
    END IF;

    -- Re-run replaces the grant set so a stale key cannot remain.
    DELETE FROM app.group_permissions
    WHERE group_id IN (helpdesk_group_id, user_admin_group_id);

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT helpdesk_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminOrg:module:access',
        'adminOrg:users:read:all',
        'adminOrg:users:history:read:all',
        'adminOrg:users:reset_password:all',
        'adminOrg:users:manage_status:all',
        'adminOrg:bots:read:all',
        'adminOrg:bots:history:read:all',
        'adminOrg:bots:manage_status:all'
    )
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT user_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminOrg:module:access',
        'adminOrg:users:read:all',
        'adminOrg:users:history:read:all',
        'adminOrg:users:reset_password:all',
        'adminOrg:users:manage_status:all',
        'adminOrg:bots:read:all',
        'adminOrg:bots:history:read:all',
        'adminOrg:bots:manage_status:all',
        'adminOrg:users:create:all',
        'adminOrg:users:update:all',
        'adminOrg:users:delete:all',
        'adminOrg:users:manage_groups:all',
        'adminOrg:bots:create',
        'adminOrg:bots:update:all',
        'adminOrg:bots:delete:all'
    )
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions
    WHERE group_id = helpdesk_group_id;
    IF granted_count <> 8 THEN
        RAISE EXCEPTION 'User Accounts helpdesk role seed failed: expected 8 permissions, found %', granted_count;
    END IF;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions
    WHERE group_id = user_admin_group_id;
    IF granted_count <> 15 THEN
        RAISE EXCEPTION 'User Accounts administrator role seed failed: expected 15 permissions, found %', granted_count;
    END IF;

    -- prevent_system_group_deletion (db/init/05_tables.sql) raises while is_system is true.
    UPDATE app.groups
    SET is_system = false
    WHERE group_name = 'role.adminOrg.editor';

    -- A frozen token rejects every column change, including ON DELETE SET NULL of assigned_group_id.
    ALTER TABLE app.process_tokens DISABLE TRIGGER tgr_process_tokens_guard_update;
    DELETE FROM app.groups WHERE group_name = 'role.adminOrg.editor';
    ALTER TABLE app.process_tokens ENABLE TRIGGER tgr_process_tokens_guard_update;

    IF EXISTS (SELECT 1 FROM app.groups WHERE group_name = 'role.adminOrg.editor') THEN
        RAISE EXCEPTION 'User Accounts role seed failed: role.adminOrg.editor is still present.';
    END IF;
END $$;

-- Group Operators permission and role. Fresh installs get the same key and
-- group from db/init/09_authorization.sql. Re-running this block keeps an
-- upgraded database on that same end state. granted_by is the seeded admin
-- principal (app.users.username = 'admin'). role.adminOrg.auditor does not
-- receive adminOrg:groups:manage_system:all.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminOrg:groups:manage_system:all', 'adminOrg', 'Manage system groups metadata and owners')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

DO $$
DECLARE
    sys_user_id UUID;
    granted_count INTEGER;
    group_operator_group_id UUID;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'Group Operators role seed failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminOrg:groups:manage_system:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN ('sysadmins', 'role.adminOrg.admin')
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE g.group_name IN ('sysadmins', 'role.adminOrg.admin')
      AND gp.permission_key = 'adminOrg:groups:manage_system:all';

    IF granted_count <> 2 THEN
        RAISE EXCEPTION 'Group Operators permission grant failed: expected 2 grants for sysadmins and role.adminOrg.admin, found %', granted_count;
    END IF;

    INSERT INTO app.groups (
        group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status
    ) VALUES (
        gen_random_uuid(),
        'role.adminOrg.groupOperator',
        'Role Group Operators',
        true,
        sys_user_id,
        sys_user_id,
        'Group Operators (full lifecycle, membership, and ownership management for non-system groups; excludes system role groups and organization settings)',
        'active'
    )
    ON CONFLICT (group_name) DO UPDATE SET
        display_name = EXCLUDED.display_name,
        group_description = EXCLUDED.group_description,
        is_system = true,
        group_status = 'active';

    SELECT group_id INTO group_operator_group_id FROM app.groups WHERE group_name = 'role.adminOrg.groupOperator' LIMIT 1;
    IF group_operator_group_id IS NULL THEN
        RAISE EXCEPTION 'Group Operators role seed failed: role.adminOrg.groupOperator is missing.';
    END IF;

    -- Re-run replaces the grant set so a stale key cannot remain.
    DELETE FROM app.group_permissions
    WHERE group_id = group_operator_group_id;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT group_operator_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminOrg:module:access',
        'adminOrg:groups:read:all',
        'adminOrg:groups:history:read:all',
        'adminOrg:groups:create:all',
        'adminOrg:groups:update:all',
        'adminOrg:groups:delete:all',
        'adminOrg:groups:manage_members:all',
        'adminOrg:groups:change_owner:all'
    )
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions
    WHERE group_id = group_operator_group_id;
    IF granted_count <> 8 THEN
        RAISE EXCEPTION 'Group Operators role seed failed: expected 8 permissions, found %', granted_count;
    END IF;
END $$;

-- Organization Operators permission and role. Fresh installs get the same key and
-- group from db/init/09_authorization.sql. Re-running this block keeps an
-- upgraded database on that same end state. granted_by is the seeded admin
-- principal (app.users.username = 'admin'). role.adminOrg.auditor and
-- role.adminOrg.organizationOperator do not receive
-- adminOrg:organizations:manage_system:all.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminOrg:organizations:manage_system:all', 'adminOrg', 'Manage system organization details and staff')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

DO $$
DECLARE
    sys_user_id UUID;
    granted_count INTEGER;
    organization_operator_group_id UUID;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'Organization Operators role seed failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminOrg:organizations:manage_system:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN ('sysadmins', 'role.adminOrg.admin')
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE g.group_name IN ('sysadmins', 'role.adminOrg.admin')
      AND gp.permission_key = 'adminOrg:organizations:manage_system:all';

    IF granted_count <> 2 THEN
        RAISE EXCEPTION 'Organization Operators permission grant failed: expected 2 grants for sysadmins and role.adminOrg.admin, found %', granted_count;
    END IF;

    INSERT INTO app.groups (
        group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status
    ) VALUES (
        gen_random_uuid(),
        'role.adminOrg.organizationOperator',
        'Role Organization Operators',
        true,
        sys_user_id,
        sys_user_id,
        'Organization Operators (full lifecycle, staff, and hierarchy head management for non-system organizations; excludes the system organization, staff hierarchy root transfer, and organization settings)',
        'active'
    )
    ON CONFLICT (group_name) DO UPDATE SET
        display_name = EXCLUDED.display_name,
        group_description = EXCLUDED.group_description,
        is_system = true,
        group_status = 'active';

    SELECT group_id INTO organization_operator_group_id FROM app.groups WHERE group_name = 'role.adminOrg.organizationOperator' LIMIT 1;
    IF organization_operator_group_id IS NULL THEN
        RAISE EXCEPTION 'Organization Operators role seed failed: role.adminOrg.organizationOperator is missing.';
    END IF;

    -- Re-run replaces the grant set so a stale key cannot remain.
    DELETE FROM app.group_permissions
    WHERE group_id = organization_operator_group_id;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT organization_operator_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminOrg:module:access',
        'adminOrg:organizations:read:all',
        'adminOrg:organizations:history:read:all',
        'adminOrg:organizations:create:all',
        'adminOrg:organizations:update:all',
        'adminOrg:organizations:delete:all',
        'adminOrg:organizations:manage_staff:all',
        'adminOrg:organizations:change_head:all'
    )
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions
    WHERE group_id = organization_operator_group_id;
    IF granted_count <> 8 THEN
        RAISE EXCEPTION 'Organization Operators role seed failed: expected 8 permissions, found %', granted_count;
    END IF;

    -- Rename the module-wide Organization Management roles. A missing row fails the migration.
    UPDATE app.groups
    SET display_name = 'Role Organization Management Administrators',
        group_description = 'Organization Management Administrators with full access across users, bots, API keys, groups, organizations, and module settings'
    WHERE group_name = 'role.adminOrg.admin';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Organization Management role rename failed: role.adminOrg.admin is missing.';
    END IF;

    UPDATE app.groups
    SET display_name = 'Role Organization Management Auditors',
        group_description = 'Organization Management Auditors (read-only access across users, bots, API keys, groups, organizations, history, and module settings)'
    WHERE group_name = 'role.adminOrg.auditor';
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Organization Management role rename failed: role.adminOrg.auditor is missing.';
    END IF;
END $$;

-- API Key Operators permission and role. Fresh installs get the same key and
-- group from db/init/09_authorization.sql. Re-running this block keeps an
-- upgraded database on that same end state. granted_by is the seeded admin
-- principal (app.users.username = 'admin'). role.adminOrg.auditor does not
-- receive adminOrg:apikeys:manage_privileged:all.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminOrg:apikeys:manage_privileged:all', 'adminOrg', 'Manage API keys for privileged bots (bots in system role groups)')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

DO $$
DECLARE
    sys_user_id UUID;
    granted_count INTEGER;
    api_key_operator_group_id UUID;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'API Key Operators role seed failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminOrg:apikeys:manage_privileged:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN ('sysadmins', 'role.adminOrg.admin')
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE g.group_name IN ('sysadmins', 'role.adminOrg.admin')
      AND gp.permission_key = 'adminOrg:apikeys:manage_privileged:all';

    IF granted_count <> 2 THEN
        RAISE EXCEPTION 'API Key Operators permission grant failed: expected 2 grants for sysadmins and role.adminOrg.admin, found %', granted_count;
    END IF;

    INSERT INTO app.groups (
        group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status
    ) VALUES (
        gen_random_uuid(),
        'role.adminOrg.apiKeyOperator',
        'Role API Key Operators',
        true,
        sys_user_id,
        sys_user_id,
        'API Key Operators (read bot profiles and manage API keys for non-privileged bots; excludes privileged bots, bot history, user management, and organization settings)',
        'active'
    )
    ON CONFLICT (group_name) DO UPDATE SET
        display_name = EXCLUDED.display_name,
        group_description = EXCLUDED.group_description,
        is_system = true,
        group_status = 'active';

    SELECT group_id INTO api_key_operator_group_id FROM app.groups WHERE group_name = 'role.adminOrg.apiKeyOperator' LIMIT 1;
    IF api_key_operator_group_id IS NULL THEN
        RAISE EXCEPTION 'API Key Operators role seed failed: role.adminOrg.apiKeyOperator is missing.';
    END IF;

    -- Re-run replaces the grant set so a stale key cannot remain.
    DELETE FROM app.group_permissions
    WHERE group_id = api_key_operator_group_id;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT api_key_operator_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminOrg:module:access',
        'adminOrg:apikeys:read:all',
        'adminOrg:apikeys:create:all',
        'adminOrg:apikeys:revoke:all',
        'adminOrg:bots:read:all'
    )
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions
    WHERE group_id = api_key_operator_group_id;
    IF granted_count <> 5 THEN
        RAISE EXCEPTION 'API Key Operators role seed failed: expected 5 permissions, found %', granted_count;
    END IF;
END $$;

UPDATE app.app_settings
SET validation_schema = '{"type":"string","enum":["catalog","about","work","chats","knowledgebase","ar"]}'::jsonb
WHERE section_path = 'Application.System.Modules'
  AND setting_name = 'default.module.registered.users'
  AND environment = 'all';

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.29.7',
        'Participants entity_kind allows group. Seeds system participant group.owner, the accountable owner of a target group (app.groups.group_owner). The participant does not resolve when the target group id is missing, invalid, or matches no row. Drops app.work_item_forms.catalog_status and type app.work_item_form_catalog_status. tgr_work_item_forms_reset_catalog_order sets catalog_order to 0 when service_id is cleared. idx_work_item_forms_service_order indexes (service_id, catalog_order). Seeds chats:module:access and chats:channels:create for sysadmins and role.users.registered. Seeds public chats.module.enabled default true and does not overwrite an existing value. Disabling the Chats module leaves contextual entity chats in Work unaffected. Widens default.module.registered.users validation_schema so the enum includes chats. The stored value is left unchanged. Adds comm conversation home_organization_id and posting_policy, member can_post, channel visibility and posting checks, and indexes for public channel discovery, linked groups, and top-level messages. Adds app.organizations.head_user_id, fk_organizations_head_user_id, and idx_organizations_head_user_id. Backfills the system organization hierarchy head from its standard staff root. tgr_organizations_head_guard requires a standard member with no manager. tgr_users_standard_profiles_manager_no_cycle rejects a manager on an organization hierarchy head unless app.manager_root_transfer=1. tgr_organization_staff_guard rejects removing the hierarchy head; cascade delete of the organization still succeeds. organizations.organization schema version 1 adds optional head_user_id and seeds organizations.organization.head_changed. Seeds adminOrg:organizations:change_head:all for sysadmins and role.adminOrg.admin. organizations.organization.get writes head_user_id. Seeds organizations.organization.change_head. Seeds adminOrg:users:manage_status:all, adminOrg:users:manage_roles:all, adminOrg:users:transfer_root:all, and adminOrg:bots:manage_status:all for sysadmins and role.adminOrg.admin. Seeds role.adminOrg.userHelpdesk and role.adminOrg.userAdmin. Deletes role.adminOrg.editor after clearing is_system and disabling tgr_process_tokens_guard_update so a frozen process token can release assigned_group_id. Seeds adminOrg:groups:manage_system:all for sysadmins and role.adminOrg.admin. Seeds role.adminOrg.groupOperator. Seeds adminOrg:organizations:manage_system:all for sysadmins and role.adminOrg.admin. Seeds role.adminOrg.organizationOperator. Renames role.adminOrg.admin and role.adminOrg.auditor display names and descriptions to Organization Management. Seeds adminOrg:apikeys:manage_privileged:all for sysadmins and role.adminOrg.admin. Seeds role.adminOrg.apiKeyOperator.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.29.7', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
