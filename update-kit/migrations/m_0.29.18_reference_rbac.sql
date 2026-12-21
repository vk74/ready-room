-- Version: 0.29.18
-- Description: Unifies Reference RBAC onto 23 reference:* permissions and 8 role.reference.* role groups, replacing the adminReference and referencePricing modules.
-- Backend file: m_0.29.18_reference_rbac.sql
--
-- Changes in v0.29.18:
-- - Seeds 23 reference:* permissions, replacing adminReference and referencePricing.
-- - Renames role.referencePricing.admin, role.referencePricing.auditor, role.adminReference.admin, and role.adminReference.auditor to role.reference.pricingAdmin, role.reference.pricingAuditor, role.reference.dictionariesAdmin, and role.reference.dictionariesAuditor in place, preserving group_id and memberships. Seeds role.reference.taxAdmin, role.reference.taxAuditor, role.reference.currenciesAdmin, and role.reference.currenciesAuditor. On the first upgrade, copies active members from the former reference admin, auditor, and editor groups and from the former pricing editor and analyst groups into the matching new groups. Maps legacy keys on custom groups, grants all 23 keys to sysadmins, reconciles the 8 role.reference.* grant sets, deletes the retired editor and analyst groups, and deletes the legacy permission rows.
-- - Sets app.instance.schema_version to 0.29.18.
-- - Clears is_system on leftover role.adminReference.* and role.referencePricing.* groups and disables tgr_process_tokens_guard_update around their delete, because prevent_system_group_deletion rejects DELETE while is_system is true and a frozen process token rejects ON DELETE SET NULL of assigned_group_id.
--
-- Destructive-affects: ROWS app.permissions (module IN ('adminReference', 'referencePricing')); ROWS app.groups (role.adminReference.*, role.referencePricing.*)
-- Destructive-data-loss: removes unused referencePricing:settings:* permissions; replaces legacy adminReference/referencePricing keys with reference:*; renames 4 system role groups in place preserving group_id and group memberships; deletes retired role.adminReference.editor, role.referencePricing.editor, and role.referencePricing.analyst after copying their active members

BEGIN;

-- Unify Reference RBAC onto reference:* and role.reference.*.
-- ON CONFLICT refreshes module and description. Custom-group mapping runs
-- before the legacy permission DELETE so ON DELETE CASCADE does not drop
-- the source grants first. granted_by is the seeded admin principal
-- (app.users.username = 'admin'), the same row 09_authorization.sql records.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('reference:module:access', 'reference', 'Access to Reference module'),
    ('reference:settings:access', 'reference', 'Access to view Reference settings section in UI'),
    ('reference:tax:read:all', 'reference', 'Read all tax regions and VAT rate bindings'),
    ('reference:tax:update:all', 'reference', 'Update tax region VAT rate bindings'),
    ('reference:currencies:read:all', 'reference', 'Read all currencies'),
    ('reference:currencies:update:all', 'reference', 'Create, update, and delete currencies'),
    ('reference:pricelists:read:all', 'reference', 'Read all price lists'),
    ('reference:pricelists:create:all', 'reference', 'Create price lists'),
    ('reference:pricelists:update:all', 'reference', 'Update all price lists'),
    ('reference:pricelists:delete:all', 'reference', 'Delete all price lists'),
    ('reference:pricelist_items:read:all', 'reference', 'Read all price list items and item types'),
    ('reference:pricelist_items:create:all', 'reference', 'Create price list items'),
    ('reference:pricelist_items:update:all', 'reference', 'Update all price list items'),
    ('reference:pricelist_items:delete:all', 'reference', 'Delete all price list items'),
    ('reference:pricelist_items:import:all', 'reference', 'Bulk import price list items'),
    ('reference:dictionaries:read:all', 'reference', 'Read all reference dictionaries'),
    ('reference:dictionaries:read:own', 'reference', 'Read own reference dictionaries'),
    ('reference:dictionaries:create:all', 'reference', 'Create reference dictionaries'),
    ('reference:dictionaries:update:all', 'reference', 'Update all reference dictionaries'),
    ('reference:dictionaries:update:own', 'reference', 'Update own reference dictionaries'),
    ('reference:dictionaries:delete:all', 'reference', 'Delete unused reference dictionaries'),
    ('reference:dictionaries:change_owner:all', 'reference', 'Change owner for reference dictionaries'),
    ('reference:dictionaries:manage_acl:all', 'reference', 'Manage access control (visibility) for reference dictionaries')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

DO $$
DECLARE
    sys_user_id UUID;
    ref_admin_existed BOOLEAN;
    ref_auditor_existed BOOLEAN;
    ref_editor_existed BOOLEAN;
    price_editor_existed BOOLEAN;
    price_analyst_existed BOOLEAN;
    ref_editor_group_id UUID;
    price_editor_group_id UUID;
    price_analyst_group_id UUID;
    tax_admin_group_id UUID;
    tax_auditor_group_id UUID;
    currencies_admin_group_id UUID;
    currencies_auditor_group_id UUID;
    pricing_admin_group_id UUID;
    pricing_auditor_group_id UUID;
    dictionaries_admin_group_id UUID;
    dictionaries_auditor_group_id UUID;
    reference_perm_count INTEGER;
    leftover_perm_count INTEGER;
    leftover_group_count INTEGER;
    granted_count INTEGER;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'reference RBAC migration failed: admin user is missing.';
    END IF;

    -- Detect legacy groups before renaming or deleting so the member
    -- backfill runs only on the first upgrade. Capture retiring group_ids
    -- because those rows are deleted later in this block.
    SELECT EXISTS (
        SELECT 1 FROM app.groups WHERE group_name = 'role.adminReference.admin'
    ) INTO ref_admin_existed;
    SELECT EXISTS (
        SELECT 1 FROM app.groups WHERE group_name = 'role.adminReference.auditor'
    ) INTO ref_auditor_existed;
    SELECT EXISTS (
        SELECT 1 FROM app.groups WHERE group_name = 'role.adminReference.editor'
    ) INTO ref_editor_existed;
    SELECT EXISTS (
        SELECT 1 FROM app.groups WHERE group_name = 'role.referencePricing.editor'
    ) INTO price_editor_existed;
    SELECT EXISTS (
        SELECT 1 FROM app.groups WHERE group_name = 'role.referencePricing.analyst'
    ) INTO price_analyst_existed;

    SELECT group_id INTO ref_editor_group_id
    FROM app.groups WHERE group_name = 'role.adminReference.editor' LIMIT 1;
    SELECT group_id INTO price_editor_group_id
    FROM app.groups WHERE group_name = 'role.referencePricing.editor' LIMIT 1;
    SELECT group_id INTO price_analyst_group_id
    FROM app.groups WHERE group_name = 'role.referencePricing.analyst' LIMIT 1;

    -- Preserve group_id and memberships when only the old name exists.
    UPDATE app.groups
    SET group_name = 'role.reference.pricingAdmin',
        display_name = 'Role Pricing Administrators',
        group_description = 'Pricing Administrators with full access to price lists and price list items'
    WHERE group_name = 'role.referencePricing.admin'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.reference.pricingAdmin'
      );
    UPDATE app.groups
    SET group_name = 'role.reference.pricingAuditor',
        display_name = 'Role Pricing Auditors',
        group_description = 'Pricing Auditors (read-only access to price lists and price list items)'
    WHERE group_name = 'role.referencePricing.auditor'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.reference.pricingAuditor'
      );
    UPDATE app.groups
    SET group_name = 'role.reference.dictionariesAdmin',
        display_name = 'Role Dictionaries Administrators',
        group_description = 'Dictionaries Administrators with full access to reference dictionaries and dictionary ACLs'
    WHERE group_name = 'role.adminReference.admin'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.reference.dictionariesAdmin'
      );
    UPDATE app.groups
    SET group_name = 'role.reference.dictionariesAuditor',
        display_name = 'Role Dictionaries Auditors',
        group_description = 'Dictionaries Auditors (read-only access to reference dictionaries)'
    WHERE group_name = 'role.adminReference.auditor'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.reference.dictionariesAuditor'
      );

    -- Create a missing canonical row, or refresh display name, description,
    -- and the member cap when the new name already exists.
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.reference.taxAdmin', 'Role Tax Administrators', true, sys_user_id, sys_user_id, 'Tax Administrators with full access to tax regions and VAT rate bindings', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.reference.taxAuditor', 'Role Tax Auditors', true, sys_user_id, sys_user_id, 'Tax Auditors (read-only access to tax regions and VAT rate bindings)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.reference.currenciesAdmin', 'Role Currencies Administrators', true, sys_user_id, sys_user_id, 'Currencies Administrators with full access to currencies', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.reference.currenciesAuditor', 'Role Currencies Auditors', true, sys_user_id, sys_user_id, 'Currencies Auditors (read-only access to currencies)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.reference.pricingAdmin', 'Role Pricing Administrators', true, sys_user_id, sys_user_id, 'Pricing Administrators with full access to price lists and price list items', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.reference.pricingAuditor', 'Role Pricing Auditors', true, sys_user_id, sys_user_id, 'Pricing Auditors (read-only access to price lists and price list items)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.reference.dictionariesAdmin', 'Role Dictionaries Administrators', true, sys_user_id, sys_user_id, 'Dictionaries Administrators with full access to reference dictionaries and dictionary ACLs', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.reference.dictionariesAuditor', 'Role Dictionaries Auditors', true, sys_user_id, sys_user_id, 'Dictionaries Auditors (read-only access to reference dictionaries)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;

    SELECT group_id INTO tax_admin_group_id FROM app.groups WHERE group_name = 'role.reference.taxAdmin' LIMIT 1;
    SELECT group_id INTO tax_auditor_group_id FROM app.groups WHERE group_name = 'role.reference.taxAuditor' LIMIT 1;
    SELECT group_id INTO currencies_admin_group_id FROM app.groups WHERE group_name = 'role.reference.currenciesAdmin' LIMIT 1;
    SELECT group_id INTO currencies_auditor_group_id FROM app.groups WHERE group_name = 'role.reference.currenciesAuditor' LIMIT 1;
    SELECT group_id INTO pricing_admin_group_id FROM app.groups WHERE group_name = 'role.reference.pricingAdmin' LIMIT 1;
    SELECT group_id INTO pricing_auditor_group_id FROM app.groups WHERE group_name = 'role.reference.pricingAuditor' LIMIT 1;
    SELECT group_id INTO dictionaries_admin_group_id FROM app.groups WHERE group_name = 'role.reference.dictionariesAdmin' LIMIT 1;
    SELECT group_id INTO dictionaries_auditor_group_id FROM app.groups WHERE group_name = 'role.reference.dictionariesAuditor' LIMIT 1;

    IF tax_admin_group_id IS NULL
       OR tax_auditor_group_id IS NULL
       OR currencies_admin_group_id IS NULL
       OR currencies_auditor_group_id IS NULL
       OR pricing_admin_group_id IS NULL
       OR pricing_auditor_group_id IS NULL
       OR dictionaries_admin_group_id IS NULL
       OR dictionaries_auditor_group_id IS NULL THEN
        RAISE EXCEPTION 'reference RBAC migration failed: a role.reference group is missing.';
    END IF;

    -- One-shot upgrade: former reference administrators and auditors also
    -- managed tax and currencies, so copy their active members into the
    -- new tax and currencies groups. Former editors and analysts are
    -- retired, so copy their active members into the surviving groups.
    -- Re-runs skip this because the legacy names are gone.
    IF ref_admin_existed THEN
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT tax_admin_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = dictionaries_admin_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT currencies_admin_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = dictionaries_admin_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
    END IF;
    IF ref_auditor_existed THEN
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT tax_auditor_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = dictionaries_auditor_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT currencies_auditor_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = dictionaries_auditor_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
    END IF;
    IF ref_editor_existed AND ref_editor_group_id IS NOT NULL THEN
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT tax_admin_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = ref_editor_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT currencies_admin_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = ref_editor_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT dictionaries_admin_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = ref_editor_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
    END IF;
    IF price_editor_existed AND price_editor_group_id IS NOT NULL THEN
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT pricing_admin_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = price_editor_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
    END IF;
    IF price_analyst_existed AND price_analyst_group_id IS NOT NULL THEN
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT pricing_admin_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = price_analyst_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT tax_auditor_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = price_analyst_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
    END IF;

    -- Map legacy keys on custom groups. adminReference:read:all and
    -- adminReference:update:all become both tax and currencies keys.
    -- Dead referencePricing:settings:* keys are not mapped.
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT DISTINCT g.group_id, mapped.new_key, sys_user_id
    FROM app.groups AS g
    JOIN app.group_permissions AS gp ON gp.group_id = g.group_id
    JOIN (
        VALUES
            ('adminReference:module:access', 'reference:module:access'),
            ('referencePricing:module:access', 'reference:module:access'),
            ('adminReference:read:all', 'reference:tax:read:all'),
            ('adminReference:read:all', 'reference:currencies:read:all'),
            ('adminReference:update:all', 'reference:tax:update:all'),
            ('adminReference:update:all', 'reference:currencies:update:all'),
            ('adminReference:settings:access', 'reference:settings:access'),
            ('adminReference:dictionaries:read:all', 'reference:dictionaries:read:all'),
            ('adminReference:dictionaries:read:own', 'reference:dictionaries:read:own'),
            ('adminReference:dictionaries:create:all', 'reference:dictionaries:create:all'),
            ('adminReference:dictionaries:update:all', 'reference:dictionaries:update:all'),
            ('adminReference:dictionaries:update:own', 'reference:dictionaries:update:own'),
            ('adminReference:dictionaries:delete:all', 'reference:dictionaries:delete:all'),
            ('adminReference:dictionaries:change_owner:all', 'reference:dictionaries:change_owner:all'),
            ('adminReference:dictionaries:manage_acl:all', 'reference:dictionaries:manage_acl:all'),
            ('referencePricing:pricelists:read:all', 'reference:pricelists:read:all'),
            ('referencePricing:pricelists:create:all', 'reference:pricelists:create:all'),
            ('referencePricing:pricelists:update:all', 'reference:pricelists:update:all'),
            ('referencePricing:pricelists:delete:all', 'reference:pricelists:delete:all'),
            ('referencePricing:items:read:all', 'reference:pricelist_items:read:all'),
            ('referencePricing:items:create:all', 'reference:pricelist_items:create:all'),
            ('referencePricing:items:update:all', 'reference:pricelist_items:update:all'),
            ('referencePricing:items:delete:all', 'reference:pricelist_items:delete:all'),
            ('referencePricing:items:import:all', 'reference:pricelist_items:import:all'),
            ('referencePricing:taxes:read:all', 'reference:tax:read:all'),
            ('referencePricing:taxes:update:all', 'reference:tax:update:all')
    ) AS mapped(old_key, new_key) ON gp.permission_key = mapped.old_key
    WHERE g.is_system = false
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, p.permission_key, sys_user_id
    FROM app.groups AS g
    CROSS JOIN app.permissions AS p
    WHERE g.group_name = 'sysadmins'
      AND p.module = 'reference'
    ON CONFLICT DO NOTHING;

    -- Reconcile the 8 system groups to the golden-master grant sets.
    DELETE FROM app.group_permissions AS gp
    USING app.groups AS g
    WHERE gp.group_id = g.group_id
      AND g.group_name IN (
          'role.reference.taxAdmin',
          'role.reference.taxAuditor',
          'role.reference.currenciesAdmin',
          'role.reference.currenciesAuditor',
          'role.reference.pricingAdmin',
          'role.reference.pricingAuditor',
          'role.reference.dictionariesAdmin',
          'role.reference.dictionariesAuditor'
      )
      AND (
          gp.permission_key LIKE 'reference:%'
          OR gp.permission_key LIKE 'adminReference:%'
          OR gp.permission_key LIKE 'referencePricing:%'
      );

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT tax_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'reference:module:access',
        'reference:tax:read:all',
        'reference:tax:update:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT tax_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'reference:module:access',
        'reference:tax:read:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT currencies_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'reference:module:access',
        'reference:currencies:read:all',
        'reference:currencies:update:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT currencies_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'reference:module:access',
        'reference:currencies:read:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT pricing_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'reference:module:access',
        'reference:pricelists:read:all',
        'reference:pricelists:create:all',
        'reference:pricelists:update:all',
        'reference:pricelists:delete:all',
        'reference:pricelist_items:read:all',
        'reference:pricelist_items:create:all',
        'reference:pricelist_items:update:all',
        'reference:pricelist_items:delete:all',
        'reference:pricelist_items:import:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT pricing_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'reference:module:access',
        'reference:pricelists:read:all',
        'reference:pricelist_items:read:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT dictionaries_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'reference:module:access',
        'reference:dictionaries:read:all',
        'reference:dictionaries:create:all',
        'reference:dictionaries:update:all',
        'reference:dictionaries:delete:all',
        'reference:dictionaries:change_owner:all',
        'reference:dictionaries:manage_acl:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT dictionaries_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'reference:module:access',
        'reference:dictionaries:read:all'
    )
    ON CONFLICT DO NOTHING;

    -- prevent_system_group_deletion (db/init/05_tables.sql) raises while is_system is true.
    UPDATE app.groups
    SET is_system = false
    WHERE group_name IN (
        'role.adminReference.admin',
        'role.adminReference.editor',
        'role.adminReference.auditor',
        'role.referencePricing.admin',
        'role.referencePricing.editor',
        'role.referencePricing.analyst',
        'role.referencePricing.auditor'
    );

    -- A frozen token rejects every column change, including ON DELETE SET NULL of assigned_group_id.
    ALTER TABLE app.process_tokens DISABLE TRIGGER tgr_process_tokens_guard_update;
    DELETE FROM app.groups
    WHERE group_name IN (
        'role.adminReference.admin',
        'role.adminReference.editor',
        'role.adminReference.auditor',
        'role.referencePricing.admin',
        'role.referencePricing.editor',
        'role.referencePricing.analyst',
        'role.referencePricing.auditor'
    );
    ALTER TABLE app.process_tokens ENABLE TRIGGER tgr_process_tokens_guard_update;

    DELETE FROM app.permissions
    WHERE module IN ('adminReference', 'referencePricing');

    SELECT COUNT(*) INTO reference_perm_count
    FROM app.permissions
    WHERE module = 'reference';
    IF reference_perm_count <> 23 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected 23 reference permissions, found %', reference_perm_count;
    END IF;

    SELECT COUNT(*) INTO leftover_perm_count
    FROM app.permissions
    WHERE module IN ('adminReference', 'referencePricing');
    IF leftover_perm_count <> 0 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected 0 legacy adminReference/referencePricing permissions, found %', leftover_perm_count;
    END IF;

    SELECT COUNT(*) INTO leftover_group_count
    FROM app.groups
    WHERE group_name LIKE 'role.adminReference.%'
       OR group_name LIKE 'role.referencePricing.%';
    IF leftover_group_count <> 0 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected 0 legacy adminReference/referencePricing role groups, found %', leftover_group_count;
    END IF;

    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = tax_admin_group_id;
    IF granted_count <> 3 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected 3 grants for role.reference.taxAdmin, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = tax_auditor_group_id;
    IF granted_count <> 2 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected 2 grants for role.reference.taxAuditor, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = currencies_admin_group_id;
    IF granted_count <> 3 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected 3 grants for role.reference.currenciesAdmin, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = currencies_auditor_group_id;
    IF granted_count <> 2 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected 2 grants for role.reference.currenciesAuditor, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = pricing_admin_group_id;
    IF granted_count <> 10 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected 10 grants for role.reference.pricingAdmin, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = pricing_auditor_group_id;
    IF granted_count <> 3 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected 3 grants for role.reference.pricingAuditor, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = dictionaries_admin_group_id;
    IF granted_count <> 7 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected 7 grants for role.reference.dictionariesAdmin, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = dictionaries_auditor_group_id;
    IF granted_count <> 2 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected 2 grants for role.reference.dictionariesAuditor, found %', granted_count;
    END IF;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions AS gp
    JOIN app.groups AS g ON g.group_id = gp.group_id
    JOIN app.permissions AS p ON p.permission_key = gp.permission_key
    WHERE g.group_name = 'sysadmins'
      AND p.module = 'reference';
    IF granted_count <> 23 THEN
        RAISE EXCEPTION 'reference RBAC migration failed: expected sysadmins to hold 23 reference permissions, found %', granted_count;
    END IF;
END $$;

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.29.18',
        'Unifies Reference RBAC onto 23 reference:* permissions and 8 role.reference.* role groups, replacing the adminReference and referencePricing modules. Renames four system role groups in place, seeds four tax and currencies groups, copies active members from retired editor and analyst groups on the first upgrade, maps legacy keys on custom groups, and deletes the legacy permission rows.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.29.18', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
