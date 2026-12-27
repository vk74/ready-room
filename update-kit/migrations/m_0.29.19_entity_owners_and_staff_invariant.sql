-- Version: 0.29.19
-- Description: Adds required staff owners on organizations, products, and product lines; hardens nullable owners on reference dictionaries, catalog sections, and price lists; enforces the staff-owner invariant on 10 admin/platform tables; allows staff bots as owners of regular groups; moves product and product-line ownership off the user-role junction tables; seeds change-owner permissions, the organizations.organization.owner_changed event, the matching process procedures, process execution contract tables, and process.contract events and notification templates; keeps private product and product-line form owners equal to the parent owner; removes role.adminApp.productsSpecialist and the four adminApp:products:*:own permissions; adds local price_analyst assignments on price lists via price_list_users and price_list_groups; adds reference dictionary read_scope and local dictionary_editor assignments via reference_dictionary_users and reference_dictionary_groups; removes reference_dictionary ACL rows and the three obsolete dictionary :own / manage_acl permissions; seeds adminApp:processes:*:all permissions and role.adminApp.processesAdmin / role.adminApp.processesAuditor; adds local process role assignments via process_users and process_groups with designer, operator, and viewer roles.
-- Backend file: m_0.29.19_entity_owners_and_staff_invariant.sql
--
-- Changes in v0.29.19:
-- - app.organizations.owner_user_id, app.products.owner_user_id, and app.product_lines.owner_user_id are required last columns with ON DELETE RESTRICT. Column comments match db/init/05_tables.sql.
-- - app.product_users.role_type and app.product_line_users.role_type default to specialist. chk_product_users_no_owner_role and chk_product_line_users_no_owner_role reject role_type owner. Existing owner-role rows are copied onto the new owner columns and then deleted.
-- - app.reference_dictionaries.owner_id, app.catalog_sections.owner, and app.price_lists_info.owner_id are required. Dictionary and price-list owner FKs are ON DELETE RESTRICT. catalog_sections.created_by defaults to the Deleted User and uses ON DELETE SET DEFAULT.
-- - Staff-owner guards reject a non-staff owner on the 10 admin/platform tables. Regular groups allow a staff bot owner; system groups reject bot owners. Clearing is_staff is rejected while the account still owns one of those rows.
-- - app.process_version_status adds pending_approval. app.activity_parent_kind adds process_contract. app.process_versions gains contract_bounds as the last column. Process versions freeze through app.tgr_process_version_frozen_immutable on INSERT and UPDATE. That function also rejects a second pending_approval version of the same process. Adds process_version_contracts, process_contract_clauses, process_contract_clause_events, matching indexes, process.contract events, and process.contract notification templates. Active process versions without an active contract are paused.
-- - Product-line owner changes and membership writes copy the line owner onto member products. A direct product owner change is rejected while the product belongs to a line.
-- - Seeds adminOrg:organizations:change_owner:all and reference:pricelists:change_owner:all. organizations.organization schema version 1 adds optional owner_user_id. Seeds organizations.organization.owner_changed and organizations.organization.change_owner.
-- - Sets app.instance.schema_version to 0.29.19.
-- - process.contract schema version 1 adds optional clause_id, target_entity_type, target_entity_id, target_title, target_owner_user_id, decision_note, group_ids, and process_owner_user_id. They are not required. schema_version stays 1.
-- - chk_work_item_history_parent_entity_type accepts process_contract. COMMENT ON COLUMN app.work_item_history_events.parent_entity_type and COMMENT ON COLUMN app.activity_approvals.parent_kind list process_contract. COMMENT ON COLUMN app.activity_approvals.parent_id names the parent service order, service request, process, or process contract. work.approval schema version 1 parent_kind enum adds process_contract.
-- - app.tgr_products_sync_private_form_owner and app.tgr_product_lines_sync_private_form_owner keep a private product or product-line form owner equal to the parent owner. Existing mismatched private forms are backfilled.
-- - Removes role.adminApp.productsSpecialist and the four adminApp:products:*:own permissions. prevent_system_group_deletion rejects the group delete while is_system is true, so the flag is cleared first. tgr_process_tokens_guard_update is disabled around the delete so ON DELETE SET NULL can clear assigned_group_id on a frozen token.
-- - Adds app.price_list_user_role, app.price_list_group_role, app.price_list_users, app.price_list_groups, and matching indexes for local price_analyst assignments. Being a pricing analyst does not affect app.user_owns_staff_entities.
-- - Adds app.reference_dictionaries.read_scope as the last column, backfills it from reference_dictionary read ACL rows, deletes those ACL rows, and adds app.reference_dictionary_user_role, app.reference_dictionary_group_role, app.reference_dictionary_users, app.reference_dictionary_groups, and matching indexes for local dictionary_editor assignments. Being a dictionary editor does not affect app.user_owns_staff_entities.
-- - Removes reference:dictionaries:read:own, reference:dictionaries:update:own, and reference:dictionaries:manage_acl:all. Updates role.reference.dictionariesAdmin description to drop dictionary ACLs.
-- - Seeds adminApp:processes:read:all, create:all, update:all, delete:all, and change_owner:all. Seeds role.adminApp.processesAdmin with those five keys plus adminApp:module:access, and role.adminApp.processesAuditor with adminApp:module:access and adminApp:processes:read:all. Grants the five process keys to sysadmins.
-- - Adds app.process_user_role, app.process_group_role, app.process_users, app.process_groups, and matching indexes for local designer, operator, and viewer assignments. Being a process designer, operator, or viewer does not affect app.user_owns_staff_entities.
--
-- Destructive-affects: ROWS app.product_users (role_type = 'owner'); ROWS app.product_line_users (role_type = 'owner'); COLUMN app.product_users.role_type default; COLUMN app.product_line_users.role_type default; CONSTRAINT app.reference_dictionaries.reference_dictionaries_owner_id_fkey; CONSTRAINT app.catalog_sections.catalog_sections_created_by_fkey; CONSTRAINT app.price_lists_info.fk_price_lists_owner_id; INDEX app.idx_reference_dictionaries_owner_id; GROUP app.groups role.adminApp.productsSpecialist; ROWS app.permissions (adminApp:products:read:own, adminApp:products:update:own, adminApp:products:change_owner:own, adminApp:products:manage_form:own); ROWS app.entity_acl (entity_type = 'reference_dictionary'); ROWS app.permissions (reference:dictionaries:read:own, reference:dictionaries:update:own, reference:dictionaries:manage_acl:all)
-- Destructive-data-loss: product_users and product_line_users rows with role_type owner, after those owners are copied onto app.products.owner_user_id and app.product_lines.owner_user_id; memberships and grants of role.adminApp.productsSpecialist; four adminApp:products:*:own permission rows; reference_dictionary ACL rows and cascaded entity_acl_groups / entity_acl_users; three obsolete dictionary permission rows and their group_permissions grants

BEGIN;

-- Staff check used by the backfill and later by the owner guards.
-- Body matches db/init/05_tables.sql.
CREATE OR REPLACE FUNCTION app.is_staff_account(p_user_id uuid, p_allow_bots boolean DEFAULT true)
RETURNS boolean
LANGUAGE sql
STABLE
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM app.users_standard_profiles sp
        WHERE sp.user_id = p_user_id
          AND sp.is_staff = true
    ) OR (
        p_allow_bots
        AND EXISTS (
            SELECT 1
            FROM app.users_bot_profiles bp
            WHERE bp.user_id = p_user_id
              AND bp.is_staff = true
        )
    );
$$;

COMMENT ON FUNCTION app.is_staff_account(uuid, boolean) IS
    'True when p_user_id is a staff standard account, or when p_allow_bots is true and p_user_id is a staff bot. Staff means users_standard_profiles.is_staff or users_bot_profiles.is_staff. Used by the staff-owner guards.';

-- New owner columns start nullable so the backfill can fill them.
ALTER TABLE app.organizations ADD COLUMN IF NOT EXISTS owner_user_id UUID;
ALTER TABLE app.product_lines ADD COLUMN IF NOT EXISTS owner_user_id UUID;
ALTER TABLE app.products ADD COLUMN IF NOT EXISTS owner_user_id UUID;

DO $$
DECLARE
    admin_id UUID;
    invalid_count INTEGER;
BEGIN
    SELECT user_id INTO admin_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF admin_id IS NULL THEN
        RAISE EXCEPTION 'entity owners migration failed: admin user is missing.';
    END IF;

    -- Organizations: keep a current staff owner; otherwise created_by when staff, else admin.
    UPDATE app.organizations o
    SET owner_user_id = CASE
        WHEN app.is_staff_account(o.created_by, true) THEN o.created_by
        ELSE admin_id
    END
    WHERE o.owner_user_id IS NULL
       OR NOT app.is_staff_account(o.owner_user_id, true);

    -- Product lines: prefer the earliest staff owner-role member, then created_by, then admin.
    UPDATE app.product_lines pl
    SET owner_user_id = COALESCE(
        (
            SELECT plu.user_id
            FROM app.product_line_users plu
            WHERE plu.line_id = pl.line_id
              AND plu.role_type = 'owner'::app.product_user_role
              AND app.is_staff_account(plu.user_id, true)
            ORDER BY plu.created_at ASC, plu.id ASC
            LIMIT 1
        ),
        CASE
            WHEN app.is_staff_account(pl.created_by, true) THEN pl.created_by
            ELSE admin_id
        END
    )
    WHERE pl.owner_user_id IS NULL
       OR NOT app.is_staff_account(pl.owner_user_id, true);

    -- Products that belong to a line inherit the line owner.
    UPDATE app.products p
    SET owner_user_id = pl.owner_user_id
    FROM app.product_line_products plp
    JOIN app.product_lines pl ON pl.line_id = plp.line_id
    WHERE plp.product_id = p.product_id
      AND p.owner_user_id IS DISTINCT FROM pl.owner_user_id;

    -- Remaining products: earliest staff owner-role member, then created_by, then admin.
    UPDATE app.products p
    SET owner_user_id = COALESCE(
        (
            SELECT pu.user_id
            FROM app.product_users pu
            WHERE pu.product_id = p.product_id
              AND pu.role_type = 'owner'::app.product_user_role
              AND app.is_staff_account(pu.user_id, true)
            ORDER BY pu.created_at ASC, pu.id ASC
            LIMIT 1
        ),
        CASE
            WHEN app.is_staff_account(p.created_by, true) THEN p.created_by
            ELSE admin_id
        END
    )
    WHERE NOT EXISTS (
        SELECT 1
        FROM app.product_line_products plp
        WHERE plp.product_id = p.product_id
    )
      AND (
        p.owner_user_id IS NULL
        OR NOT app.is_staff_account(p.owner_user_id, true)
      );

    DELETE FROM app.product_users
    WHERE role_type = 'owner'::app.product_user_role;

    DELETE FROM app.product_line_users
    WHERE role_type = 'owner'::app.product_user_role;

    UPDATE app.reference_dictionaries d
    SET owner_id = CASE
        WHEN d.created_by IS NOT NULL AND app.is_staff_account(d.created_by, true) THEN d.created_by
        ELSE admin_id
    END
    WHERE d.owner_id IS NULL
       OR NOT app.is_staff_account(d.owner_id, true);

    UPDATE app.catalog_sections s
    SET owner = CASE
        WHEN app.is_staff_account(s.created_by, true) THEN s.created_by
        ELSE admin_id
    END
    WHERE s.owner IS NULL
       OR NOT app.is_staff_account(s.owner, true);

    UPDATE app.price_lists_info p
    SET owner_id = CASE
        WHEN p.created_by IS NOT NULL AND app.is_staff_account(p.created_by, true) THEN p.created_by
        ELSE admin_id
    END
    WHERE p.owner_id IS NULL
       OR NOT app.is_staff_account(p.owner_id, true);

    UPDATE app.services
    SET owner_user_id = admin_id
    WHERE NOT app.is_staff_account(owner_user_id, true);

    UPDATE app.work_item_forms
    SET owner_user_id = admin_id
    WHERE NOT app.is_staff_account(owner_user_id, true);

    UPDATE app.processes
    SET owner_user_id = admin_id
    WHERE NOT app.is_staff_account(owner_user_id, true);

    UPDATE app.groups
    SET group_owner = admin_id
    WHERE group_owner IS NULL
       OR (is_system AND NOT app.is_staff_account(group_owner, false))
       OR (NOT is_system AND NOT app.is_staff_account(group_owner, true));

    SELECT COUNT(*) INTO invalid_count
    FROM (
        SELECT 1 FROM app.organizations
        WHERE owner_user_id IS NULL OR NOT app.is_staff_account(owner_user_id, true)
        UNION ALL
        SELECT 1 FROM app.products
        WHERE owner_user_id IS NULL OR NOT app.is_staff_account(owner_user_id, true)
        UNION ALL
        SELECT 1 FROM app.product_lines
        WHERE owner_user_id IS NULL OR NOT app.is_staff_account(owner_user_id, true)
        UNION ALL
        SELECT 1 FROM app.reference_dictionaries
        WHERE owner_id IS NULL OR NOT app.is_staff_account(owner_id, true)
        UNION ALL
        SELECT 1 FROM app.catalog_sections
        WHERE owner IS NULL OR NOT app.is_staff_account(owner, true)
        UNION ALL
        SELECT 1 FROM app.price_lists_info
        WHERE owner_id IS NULL OR NOT app.is_staff_account(owner_id, true)
        UNION ALL
        SELECT 1 FROM app.services
        WHERE owner_user_id IS NULL OR NOT app.is_staff_account(owner_user_id, true)
        UNION ALL
        SELECT 1 FROM app.work_item_forms
        WHERE owner_user_id IS NULL OR NOT app.is_staff_account(owner_user_id, true)
        UNION ALL
        SELECT 1 FROM app.processes
        WHERE owner_user_id IS NULL OR NOT app.is_staff_account(owner_user_id, true)
        UNION ALL
        SELECT 1 FROM app.groups
        WHERE group_owner IS NULL
           OR (is_system AND NOT app.is_staff_account(group_owner, false))
           OR (NOT is_system AND NOT app.is_staff_account(group_owner, true))
        UNION ALL
        SELECT 1 FROM app.products p
        JOIN app.product_line_products plp ON plp.product_id = p.product_id
        JOIN app.product_lines pl ON pl.line_id = plp.line_id
        WHERE p.owner_user_id IS DISTINCT FROM pl.owner_user_id
    ) invalid_rows;

    IF invalid_count <> 0 THEN
        RAISE EXCEPTION 'entity owners migration failed: % invalid staff-owner rows remain.', invalid_count;
    END IF;
END $$;

ALTER TABLE app.organizations ALTER COLUMN owner_user_id SET NOT NULL;
ALTER TABLE app.product_lines ALTER COLUMN owner_user_id SET NOT NULL;
ALTER TABLE app.products ALTER COLUMN owner_user_id SET NOT NULL;
ALTER TABLE app.reference_dictionaries ALTER COLUMN owner_id SET NOT NULL;
ALTER TABLE app.catalog_sections ALTER COLUMN owner SET NOT NULL;
ALTER TABLE app.price_lists_info ALTER COLUMN owner_id SET NOT NULL;

ALTER TABLE app.product_users ALTER COLUMN role_type SET DEFAULT 'specialist'::app.product_user_role;
ALTER TABLE app.product_line_users ALTER COLUMN role_type SET DEFAULT 'specialist'::app.product_user_role;

ALTER TABLE app.product_users DROP CONSTRAINT IF EXISTS chk_product_users_no_owner_role;
ALTER TABLE app.product_users
    ADD CONSTRAINT chk_product_users_no_owner_role
    CHECK (role_type <> 'owner'::app.product_user_role);

ALTER TABLE app.product_line_users DROP CONSTRAINT IF EXISTS chk_product_line_users_no_owner_role;
ALTER TABLE app.product_line_users
    ADD CONSTRAINT chk_product_line_users_no_owner_role
    CHECK (role_type <> 'owner'::app.product_user_role);

ALTER TABLE app.organizations DROP CONSTRAINT IF EXISTS fk_organizations_owner_user_id;
ALTER TABLE app.organizations
    ADD CONSTRAINT fk_organizations_owner_user_id
    FOREIGN KEY (owner_user_id) REFERENCES app.users(user_id) ON DELETE RESTRICT;

ALTER TABLE app.products DROP CONSTRAINT IF EXISTS fk_products_owner_user_id;
ALTER TABLE app.products
    ADD CONSTRAINT fk_products_owner_user_id
    FOREIGN KEY (owner_user_id) REFERENCES app.users(user_id) ON DELETE RESTRICT;

ALTER TABLE app.product_lines DROP CONSTRAINT IF EXISTS fk_product_lines_owner_user_id;
ALTER TABLE app.product_lines
    ADD CONSTRAINT fk_product_lines_owner_user_id
    FOREIGN KEY (owner_user_id) REFERENCES app.users(user_id) ON DELETE RESTRICT;

ALTER TABLE app.reference_dictionaries DROP CONSTRAINT IF EXISTS reference_dictionaries_owner_id_fkey;
ALTER TABLE app.reference_dictionaries DROP CONSTRAINT IF EXISTS fk_reference_dictionaries_owner_id;
ALTER TABLE app.reference_dictionaries
    ADD CONSTRAINT fk_reference_dictionaries_owner_id
    FOREIGN KEY (owner_id) REFERENCES app.users(user_id) ON DELETE RESTRICT;

ALTER TABLE app.price_lists_info DROP CONSTRAINT IF EXISTS fk_price_lists_owner_id;
ALTER TABLE app.price_lists_info
    ADD CONSTRAINT fk_price_lists_owner_id
    FOREIGN KEY (owner_id) REFERENCES app.users(user_id) ON DELETE RESTRICT;

ALTER TABLE app.catalog_sections DROP CONSTRAINT IF EXISTS catalog_sections_created_by_fkey;
ALTER TABLE app.catalog_sections
    ALTER COLUMN created_by SET DEFAULT '00000000-0000-0000-0000-00000000dead'::uuid;
ALTER TABLE app.catalog_sections
    ADD CONSTRAINT catalog_sections_created_by_fkey
    FOREIGN KEY (created_by) REFERENCES app.users(user_id) ON DELETE SET DEFAULT;

COMMENT ON COLUMN app.organizations.owner_user_id IS 'Accountable system-organization staff owner of the organization record. Independent of head_user_id. ON DELETE RESTRICT.';
COMMENT ON COLUMN app.products.owner_user_id IS 'Accountable system-organization staff owner of the product. Mirrors product_lines.owner_user_id while the product belongs to a product line. ON DELETE RESTRICT.';
COMMENT ON COLUMN app.product_lines.owner_user_id IS 'Accountable system-organization staff owner of the product line. Propagated automatically to member products. ON DELETE RESTRICT.';
COMMENT ON COLUMN app.reference_dictionaries.owner_id IS
    'Accountable system-organization staff owner of the dictionary. Required. ON DELETE RESTRICT.';
COMMENT ON COLUMN app.price_lists_info.owner_id IS 'Accountable system-organization staff owner of the price list. Required. ON DELETE RESTRICT.';
COMMENT ON COLUMN app.product_users.role_type IS 'Role type for the user in this product. The owner role is not allowed; ownership lives on app.products.owner_user_id.';
COMMENT ON COLUMN app.product_line_users.role_type IS 'Role type for the user in this product line. The owner role is not allowed; ownership lives on app.product_lines.owner_user_id.';

CREATE INDEX IF NOT EXISTS idx_organizations_owner_user_id
    ON app.organizations USING btree (owner_user_id);
CREATE INDEX IF NOT EXISTS idx_products_owner_user_id ON app.products USING btree (owner_user_id);
CREATE INDEX IF NOT EXISTS idx_product_lines_owner_user_id ON app.product_lines USING btree (owner_user_id);
CREATE INDEX IF NOT EXISTS idx_catalog_sections_owner ON app.catalog_sections USING btree (owner);
CREATE INDEX IF NOT EXISTS idx_pli_owner_id ON app.price_lists_info USING btree (owner_id);
CREATE INDEX IF NOT EXISTS idx_processes_owner_user_id ON app.processes USING btree (owner_user_id);
CREATE INDEX IF NOT EXISTS idx_groups_group_owner ON app.groups USING btree (group_owner);

DROP INDEX IF EXISTS app.idx_reference_dictionaries_owner_id;
CREATE INDEX IF NOT EXISTS idx_reference_dictionaries_owner_id
    ON app.reference_dictionaries USING btree (owner_id);

-- ===========================================================================
-- Staff-owner invariant for the 10 admin/platform tables, plus product-line
-- owner sync. kb_trees, comm_conversations, and users_bot_profiles are exempt.
-- ===========================================================================

CREATE OR REPLACE FUNCTION app.is_staff_account(p_user_id uuid, p_allow_bots boolean DEFAULT true)
RETURNS boolean
LANGUAGE sql
STABLE
AS $$
    SELECT EXISTS (
        SELECT 1
        FROM app.users_standard_profiles sp
        WHERE sp.user_id = p_user_id
          AND sp.is_staff = true
    ) OR (
        p_allow_bots
        AND EXISTS (
            SELECT 1
            FROM app.users_bot_profiles bp
            WHERE bp.user_id = p_user_id
              AND bp.is_staff = true
        )
    );
$$;

COMMENT ON FUNCTION app.is_staff_account(uuid, boolean) IS
    'True when p_user_id is a staff standard account, or when p_allow_bots is true and p_user_id is a staff bot. Staff means users_standard_profiles.is_staff or users_bot_profiles.is_staff. Used by the staff-owner guards.';

CREATE OR REPLACE FUNCTION app.tgr_enforce_staff_owner()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_col text;
    v_allow_bots boolean;
    v_owner_id uuid;
    v_is_bot boolean;
BEGIN
    IF TG_NARGS <> 2 THEN
        RAISE EXCEPTION 'tgr_enforce_staff_owner requires the owner column name and allow_bots, no_bots, or no_bots_when_system'
            USING ERRCODE = 'check_violation';
    END IF;

    v_col := TG_ARGV[0];
    IF TG_ARGV[1] = 'allow_bots' THEN
        v_allow_bots := true;
    ELSIF TG_ARGV[1] = 'no_bots' THEN
        v_allow_bots := false;
    ELSIF TG_ARGV[1] = 'no_bots_when_system' THEN
        IF COALESCE((to_jsonb(NEW)->>'is_system')::boolean, false) THEN
            v_allow_bots := false;
        ELSE
            v_allow_bots := true;
        END IF;
    ELSE
        RAISE EXCEPTION 'tgr_enforce_staff_owner second argument must be allow_bots, no_bots, or no_bots_when_system'
            USING ERRCODE = 'check_violation';
    END IF;

    v_owner_id := NULLIF(to_jsonb(NEW)->>v_col, '')::uuid;

    IF v_owner_id IS NULL THEN
        RAISE EXCEPTION 'owner of %.% must be a staff member of the system organization',
            TG_TABLE_SCHEMA, TG_TABLE_NAME
            USING ERRCODE = 'check_violation';
    END IF;

    IF NOT app.is_staff_account(v_owner_id, v_allow_bots) THEN
        SELECT EXISTS (
            SELECT 1
            FROM app.users u
            WHERE u.user_id = v_owner_id
              AND u.account_type = 'bot'::app.account_type
        ) INTO v_is_bot;

        IF NOT v_allow_bots AND v_is_bot THEN
            RAISE EXCEPTION 'owner of %.% cannot be a bot account',
                TG_TABLE_SCHEMA, TG_TABLE_NAME
                USING ERRCODE = 'check_violation';
        END IF;

        RAISE EXCEPTION 'owner of %.% must be a staff member of the system organization',
            TG_TABLE_SCHEMA, TG_TABLE_NAME
            USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_enforce_staff_owner() IS
    'BEFORE INSERT OR UPDATE OF the owner column. TG_ARGV[0] is the owner column name. TG_ARGV[1] is allow_bots, no_bots, or no_bots_when_system. Rejects a NULL owner and any owner that is not a staff member of the system organization. When no_bots, a bot owner is rejected with a distinct message. When no_bots_when_system, bots are rejected only if NEW.is_system is true.';

CREATE OR REPLACE FUNCTION app.user_owns_staff_entities(p_user_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
AS $$
    SELECT EXISTS (SELECT 1 FROM app.organizations WHERE owner_user_id = p_user_id)
        OR EXISTS (SELECT 1 FROM app.products WHERE owner_user_id = p_user_id)
        OR EXISTS (SELECT 1 FROM app.product_lines WHERE owner_user_id = p_user_id)
        OR EXISTS (SELECT 1 FROM app.reference_dictionaries WHERE owner_id = p_user_id)
        OR EXISTS (SELECT 1 FROM app.catalog_sections WHERE owner = p_user_id)
        OR EXISTS (SELECT 1 FROM app.price_lists_info WHERE owner_id = p_user_id)
        OR EXISTS (SELECT 1 FROM app.services WHERE owner_user_id = p_user_id)
        OR EXISTS (SELECT 1 FROM app.work_item_forms WHERE owner_user_id = p_user_id)
        OR EXISTS (SELECT 1 FROM app.processes WHERE owner_user_id = p_user_id)
        OR EXISTS (SELECT 1 FROM app.groups WHERE group_owner = p_user_id);
$$;

COMMENT ON FUNCTION app.user_owns_staff_entities(uuid) IS
    'True when p_user_id owns at least one row in organizations, products, product_lines, reference_dictionaries, catalog_sections, price_lists_info, services, work_item_forms, processes, or groups.';

CREATE OR REPLACE FUNCTION app.tgr_block_staff_owner_demotion()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.is_staff = true AND NEW.is_staff = false AND app.user_owns_staff_entities(OLD.user_id) THEN
        RAISE EXCEPTION 'staff owner cannot leave the system organization while owning entities'
            USING ERRCODE = 'check_violation';
    END IF;
    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_block_staff_owner_demotion() IS
    'AFTER UPDATE OF is_staff on users_standard_profiles and users_bot_profiles. Rejects clearing is_staff while the account still owns a staff-owned entity.';

CREATE OR REPLACE FUNCTION app.tgr_product_lines_sync_member_owners()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    PERFORM set_config('app.product_line_owner_sync', '1', true);
    BEGIN
        UPDATE app.products p
        SET owner_user_id = NEW.owner_user_id
        FROM app.product_line_products plp
        WHERE plp.product_id = p.product_id
          AND plp.line_id = NEW.line_id
          AND p.owner_user_id IS DISTINCT FROM NEW.owner_user_id;
        PERFORM set_config('app.product_line_owner_sync', '0', true);
    EXCEPTION WHEN OTHERS THEN
        PERFORM set_config('app.product_line_owner_sync', '0', true);
        RAISE;
    END;
    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_product_lines_sync_member_owners() IS
    'AFTER UPDATE OF owner_user_id on app.product_lines. Copies the new line owner onto every member product. Sets transaction-local app.product_line_owner_sync so tgr_products_line_owner_guard allows the write.';

CREATE OR REPLACE FUNCTION app.tgr_product_line_products_sync_owner()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_line_owner uuid;
BEGIN
    SELECT pl.owner_user_id
    INTO v_line_owner
    FROM app.product_lines pl
    WHERE pl.line_id = NEW.line_id;

    IF FOUND THEN
        PERFORM set_config('app.product_line_owner_sync', '1', true);
        BEGIN
            UPDATE app.products
            SET owner_user_id = v_line_owner
            WHERE product_id = NEW.product_id
              AND owner_user_id IS DISTINCT FROM v_line_owner;
            PERFORM set_config('app.product_line_owner_sync', '0', true);
        EXCEPTION WHEN OTHERS THEN
            PERFORM set_config('app.product_line_owner_sync', '0', true);
            RAISE;
        END;
    END IF;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_product_line_products_sync_owner() IS
    'AFTER INSERT OR UPDATE OF line_id, product_id on app.product_line_products. Sets the member product owner to the product line owner.';

CREATE OR REPLACE FUNCTION app.tgr_products_line_owner_guard()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    v_line_owner uuid;
BEGIN
    IF COALESCE(current_setting('app.product_line_owner_sync', true), '') = '1' THEN
        RETURN NEW;
    END IF;

    SELECT pl.owner_user_id
    INTO v_line_owner
    FROM app.product_line_products plp
    JOIN app.product_lines pl ON pl.line_id = plp.line_id
    WHERE plp.product_id = NEW.product_id
    LIMIT 1;

    IF FOUND AND v_line_owner IS DISTINCT FROM NEW.owner_user_id THEN
        RAISE EXCEPTION 'product owner is managed by its product line'
            USING ERRCODE = 'check_violation';
    END IF;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_products_line_owner_guard() IS
    'BEFORE UPDATE OF owner_user_id on app.products. Allows the write when app.product_line_owner_sync is 1. Otherwise rejects a product that belongs to a product line when the new owner differs from the line owner.';

DROP TRIGGER IF EXISTS tgr_organizations_staff_owner_guard ON app.organizations;
CREATE TRIGGER tgr_organizations_staff_owner_guard
BEFORE INSERT OR UPDATE OF owner_user_id ON app.organizations
FOR EACH ROW EXECUTE FUNCTION app.tgr_enforce_staff_owner('owner_user_id', 'allow_bots');

DROP TRIGGER IF EXISTS tgr_products_staff_owner_guard ON app.products;
CREATE TRIGGER tgr_products_staff_owner_guard
BEFORE INSERT OR UPDATE OF owner_user_id ON app.products
FOR EACH ROW EXECUTE FUNCTION app.tgr_enforce_staff_owner('owner_user_id', 'allow_bots');

DROP TRIGGER IF EXISTS tgr_product_lines_staff_owner_guard ON app.product_lines;
CREATE TRIGGER tgr_product_lines_staff_owner_guard
BEFORE INSERT OR UPDATE OF owner_user_id ON app.product_lines
FOR EACH ROW EXECUTE FUNCTION app.tgr_enforce_staff_owner('owner_user_id', 'allow_bots');

DROP TRIGGER IF EXISTS tgr_reference_dictionaries_staff_owner_guard ON app.reference_dictionaries;
CREATE TRIGGER tgr_reference_dictionaries_staff_owner_guard
BEFORE INSERT OR UPDATE OF owner_id ON app.reference_dictionaries
FOR EACH ROW EXECUTE FUNCTION app.tgr_enforce_staff_owner('owner_id', 'allow_bots');

DROP TRIGGER IF EXISTS tgr_catalog_sections_staff_owner_guard ON app.catalog_sections;
CREATE TRIGGER tgr_catalog_sections_staff_owner_guard
BEFORE INSERT OR UPDATE OF owner ON app.catalog_sections
FOR EACH ROW EXECUTE FUNCTION app.tgr_enforce_staff_owner('owner', 'allow_bots');

DROP TRIGGER IF EXISTS tgr_price_lists_info_staff_owner_guard ON app.price_lists_info;
CREATE TRIGGER tgr_price_lists_info_staff_owner_guard
BEFORE INSERT OR UPDATE OF owner_id ON app.price_lists_info
FOR EACH ROW EXECUTE FUNCTION app.tgr_enforce_staff_owner('owner_id', 'allow_bots');

DROP TRIGGER IF EXISTS tgr_services_staff_owner_guard ON app.services;
CREATE TRIGGER tgr_services_staff_owner_guard
BEFORE INSERT OR UPDATE OF owner_user_id ON app.services
FOR EACH ROW EXECUTE FUNCTION app.tgr_enforce_staff_owner('owner_user_id', 'allow_bots');

DROP TRIGGER IF EXISTS tgr_work_item_forms_staff_owner_guard ON app.work_item_forms;
CREATE TRIGGER tgr_work_item_forms_staff_owner_guard
BEFORE INSERT OR UPDATE OF owner_user_id ON app.work_item_forms
FOR EACH ROW EXECUTE FUNCTION app.tgr_enforce_staff_owner('owner_user_id', 'allow_bots');

DROP TRIGGER IF EXISTS tgr_processes_staff_owner_guard ON app.processes;
CREATE TRIGGER tgr_processes_staff_owner_guard
BEFORE INSERT OR UPDATE OF owner_user_id ON app.processes
FOR EACH ROW EXECUTE FUNCTION app.tgr_enforce_staff_owner('owner_user_id', 'allow_bots');

DROP TRIGGER IF EXISTS tgr_groups_staff_owner_guard ON app.groups;
CREATE TRIGGER tgr_groups_staff_owner_guard
BEFORE INSERT OR UPDATE OF group_owner, is_system ON app.groups
FOR EACH ROW EXECUTE FUNCTION app.tgr_enforce_staff_owner('group_owner', 'no_bots_when_system');

DROP TRIGGER IF EXISTS tgr_users_standard_profiles_block_owner_demotion ON app.users_standard_profiles;
CREATE TRIGGER tgr_users_standard_profiles_block_owner_demotion
AFTER UPDATE OF is_staff ON app.users_standard_profiles
FOR EACH ROW
WHEN (OLD.is_staff = true AND NEW.is_staff = false)
EXECUTE FUNCTION app.tgr_block_staff_owner_demotion();

DROP TRIGGER IF EXISTS tgr_users_bot_profiles_block_owner_demotion ON app.users_bot_profiles;
CREATE TRIGGER tgr_users_bot_profiles_block_owner_demotion
AFTER UPDATE OF is_staff ON app.users_bot_profiles
FOR EACH ROW
WHEN (OLD.is_staff = true AND NEW.is_staff = false)
EXECUTE FUNCTION app.tgr_block_staff_owner_demotion();

DROP TRIGGER IF EXISTS tgr_product_lines_sync_member_owners ON app.product_lines;
CREATE TRIGGER tgr_product_lines_sync_member_owners
AFTER UPDATE OF owner_user_id ON app.product_lines
FOR EACH ROW
WHEN (NEW.owner_user_id IS DISTINCT FROM OLD.owner_user_id)
EXECUTE FUNCTION app.tgr_product_lines_sync_member_owners();

DROP TRIGGER IF EXISTS tgr_product_line_products_sync_owner ON app.product_line_products;
CREATE TRIGGER tgr_product_line_products_sync_owner
AFTER INSERT OR UPDATE OF line_id, product_id ON app.product_line_products
FOR EACH ROW EXECUTE FUNCTION app.tgr_product_line_products_sync_owner();

DROP TRIGGER IF EXISTS tgr_products_line_owner_guard ON app.products;
CREATE TRIGGER tgr_products_line_owner_guard
BEFORE UPDATE OF owner_user_id ON app.products
FOR EACH ROW
WHEN (NEW.owner_user_id IS DISTINCT FROM OLD.owner_user_id)
EXECUTE FUNCTION app.tgr_products_line_owner_guard();


-- Change organization owner and price-list owner. granted_by is the seeded admin principal.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminOrg:organizations:change_owner:all', 'adminOrg', 'Change owner for organizations'),
    ('reference:pricelists:change_owner:all', 'reference', 'Change owner for price lists')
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
        RAISE EXCEPTION 'entity owners permission grant failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, p.permission_key, sys_user_id
    FROM app.groups g
    CROSS JOIN (
        VALUES
            ('adminOrg:organizations:change_owner:all'),
            ('reference:pricelists:change_owner:all')
    ) AS p(permission_key)
    WHERE g.group_name = 'sysadmins'
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminOrg:organizations:change_owner:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN ('role.adminOrg.admin', 'role.adminOrg.organizationOperator')
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'reference:pricelists:change_owner:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name = 'role.reference.pricingAdmin'
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE (
            g.group_name IN ('sysadmins', 'role.adminOrg.admin', 'role.adminOrg.organizationOperator')
            AND gp.permission_key = 'adminOrg:organizations:change_owner:all'
        )
        OR (
            g.group_name IN ('sysadmins', 'role.reference.pricingAdmin')
            AND gp.permission_key = 'reference:pricelists:change_owner:all'
        );

    IF granted_count <> 5 THEN
        RAISE EXCEPTION 'entity owners permission grant failed: expected 5 grants, found %.', granted_count;
    END IF;
END $$;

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
    "owner_user_id": {
      "type": "string",
      "format": "uuid",
      "x-label": {
        "english": "Owner",
        "russian": "Владелец"
      },
      "x-description": {
        "english": "User id of the organization owner (app.organizations.owner_user_id).",
        "russian": "Идентификатор пользователя-владельца организации (app.organizations.owner_user_id)."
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
    $organizations_organization_example${"org_name":"Northwind Trading","org_status":"active","is_system":false,"head_user_id":null,"owner_user_id":"550e8400-e29b-41d4-a716-446655440001","region_id":"550e8400-e29b-41d4-a716-4466554400aa","address":"12 Harbor Street","contact_email":"office@northwind.example","contact_phone":"+1-555-0100","website":"https://northwind.example","notes":"Regional sales office.","staff_count":8}$organizations_organization_example$::jsonb,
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
    'organizations.organization.owner_changed',
    'organizations.organization',
    'owner_changed',
    'active',
    true,
    false,
    '{"english":"Organization owner changed","russian":"Владелец организации изменён"}'::jsonb,
    '{"english":"The owner of an organization was changed.","russian":"Изменён владелец организации."}'::jsonb,
    $organizations_organization_owner_changed_desc${"english":"Published by the organizations module in the same transaction that changes owner_user_id. object_id is the organization id. object_version is app.organizations.object_version after this change. initiator_user_id is the account that changed the owner.\n\ncore carries the full organization snapshot: organization name, status, system flag, hierarchy head, owner, region, address, contact email, contact phone, website, notes, and staff count. added_user_ids and removed_user_ids are absent. custom carries the enabled fields of the regional organization form: form_version_id and fields, each field with a key, a type, and a value. When no regional form is pinned, form_version_id is null and fields is an empty array. changes carries {from, to} pairs for the core and custom attributes that differ, including owner_user_id.\n\nTypical subscribers: the org history projector, audit, and notifications.","russian":"Публикуется модулем organizations в той же транзакции, которая меняет owner_user_id. object_id — id организации. object_version — значение app.organizations.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила владельца.\n\ncore содержит полный снимок организации: название, статус, признак системной организации, главу иерархии, владельца, регион, адрес, контактную электронную почту, контактный телефон, сайт, заметки и число сотрудников. added_user_ids и removed_user_ids отсутствуют. custom содержит включённые поля региональной формы организации: form_version_id и fields, у каждого поля ключ, тип и значение. Когда региональная форма не закреплена, form_version_id равен null, а fields — пустой массив. changes содержит пары {from, to} для атрибутов core и custom, которые отличаются, включая owner_user_id.\n\nТипичные подписчики: проектор истории организаций, аудит и уведомления."}$organizations_organization_owner_changed_desc$::jsonb,
    '0.29.19'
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

INSERT INTO app.process_procedures (
    id, procedure_key, object_key, action, activity_type,
    payload_format, schema_version, name, description,
    input_schema, output_schema, is_system
) VALUES
(
    '990e8400-e29b-41d4-a716-446655440034',
    'groups.group.create',
    'groups.group',
    'create',
    'system',
    'json',
    1,
    $pp_groups_group_create_name${"english": "Create", "russian": "Создать"}$pp_groups_group_create_name$::jsonb,
    $pp_groups_group_create_description${"english": "Creates a group. The owner must be an existing non-bot staff member of the system organization (is_staff = true) and is not added to the group membership. A blank email is stored as NULL. Emits groups.group.created. Writes the new group id, group name, and group status.", "russian": "Создаёт группу. Владелец должен быть существующим штатным сотрудником системной организации (is_staff = true) и не ботом; в состав группы он не добавляется. Пустой email сохраняется как NULL. Публикует событие groups.group.created. Записывает id новой группы, имя группы и статус группы."}$pp_groups_group_create_description$::jsonb,
    $pp_groups_group_create_input$
[
  {
    "key": "group_name",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Group name",
      "russian": "Имя группы"
    },
    "description": {
      "english": "Unique name of the new group.",
      "russian": "Уникальное имя новой группы."
    }
  },
  {
    "key": "group_status",
    "type": "enum",
    "required": true,
    "source": "both",
    "enum": [
      "active",
      "disabled",
      "archived"
    ],
    "label": {
      "english": "Group status",
      "russian": "Статус группы"
    },
    "description": {
      "english": "Status of the new group.",
      "russian": "Статус новой группы."
    }
  },
  {
    "key": "owner_user_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Owner",
      "russian": "Владелец"
    },
    "description": {
      "english": "User id of the group owner. Must be a non-bot staff member of the system organization (is_staff = true). A bot account is rejected.",
      "russian": "ID пользователя-владельца группы. Должен быть штатным сотрудником системной организации (is_staff = true) и не ботом. Учётная запись бота отклоняется."
    }
  },
  {
    "key": "group_description",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Description",
      "russian": "Описание"
    },
    "description": {
      "english": "Optional group description.",
      "russian": "Необязательное описание группы."
    }
  },
  {
    "key": "group_email",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Email",
      "russian": "Email"
    },
    "description": {
      "english": "Optional group email. A blank value is stored as NULL.",
      "russian": "Необязательный email группы. Пустое значение сохраняется как NULL."
    }
  }
]
$pp_groups_group_create_input$::jsonb,
    $pp_groups_group_create_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Group ID",
      "russian": "ID группы"
    },
    "description": {
      "english": "Id of the created group.",
      "russian": "ID созданной группы."
    },
    "example": "<uuid>"
  },
  {
    "key": "group_name",
    "type": "string",
    "label": {
      "english": "Group name",
      "russian": "Имя группы"
    },
    "description": {
      "english": "Name of the created group.",
      "russian": "Имя созданной группы."
    },
    "example": "desk.support"
  },
  {
    "key": "group_status",
    "type": "enum",
    "enum": [
      "active",
      "disabled",
      "archived"
    ],
    "label": {
      "english": "Group status",
      "russian": "Статус группы"
    },
    "description": {
      "english": "Group status after creation.",
      "russian": "Статус группы после создания."
    },
    "example": "active"
  }
]
$pp_groups_group_create_output$::jsonb,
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

INSERT INTO app.process_procedures (
    id, procedure_key, object_key, action, activity_type,
    payload_format, schema_version, name, description,
    input_schema, output_schema, is_system
) VALUES
(
    '990e8400-e29b-41d4-a716-446655440039',
    'groups.group.change_owner',
    'groups.group',
    'change_owner',
    'system',
    'json',
    1,
    $pp_groups_group_change_owner_name${"english": "Change owner", "russian": "Сменить владельца"}$pp_groups_group_change_owner_name$::jsonb,
    $pp_groups_group_change_owner_description${"english": "Sets the owner of the group identified by target_id to new_owner_id. System groups are rejected. The new owner must be an existing non-bot staff member of the system organization (is_staff = true). When add.only.active.users.to.groups is enabled, the new owner must be active. The new owner is added to the group when not already a member. Emits groups.group.owner_changed and, when a membership row is inserted, groups.group.members_added. Writes the group id and the owner user id.", "russian": "Назначает владельцем группы, id которой задаёт target_id, учётную запись new_owner_id. Системные группы отклоняются. Новый владелец должен быть существующим штатным сотрудником системной организации (is_staff = true) и не ботом. Если включена настройка add.only.active.users.to.groups, новый владелец должен быть активным. Если нового владельца ещё нет в группе, он добавляется в неё. Публикует groups.group.owner_changed и, если вставлена строка членства, groups.group.members_added. Записывает id группы и id пользователя-владельца."}$pp_groups_group_change_owner_description$::jsonb,
    $pp_groups_group_change_owner_input$
[
  {
    "key": "target_id",
    "type": "group_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Target group ID",
      "russian": "ID целевой группы"
    },
    "description": {
      "english": "Group id of the group whose owner changes.",
      "russian": "ID группы, у которой меняется владелец."
    }
  },
  {
    "key": "new_owner_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "New owner",
      "russian": "Новый владелец"
    },
    "description": {
      "english": "User id of the new owner. Must be a non-bot staff member of the system organization (is_staff = true). A bot account is rejected.",
      "russian": "ID нового владельца. Должен быть штатным сотрудником системной организации (is_staff = true) и не ботом. Учётная запись бота отклоняется."
    }
  }
]
$pp_groups_group_change_owner_input$::jsonb,
    $pp_groups_group_change_owner_output$
[
  {
    "key": "group_id",
    "type": "uuid",
    "label": {
      "english": "Group ID",
      "russian": "ID группы"
    },
    "description": {
      "english": "Group id.",
      "russian": "ID группы."
    },
    "example": "<uuid>"
  },
  {
    "key": "owner_user_id",
    "type": "uuid",
    "label": {
      "english": "Owner",
      "russian": "Владелец"
    },
    "description": {
      "english": "User id of the owner after the change.",
      "russian": "ID пользователя-владельца после смены."
    },
    "example": "<uuid>"
  }
]
$pp_groups_group_change_owner_output$::jsonb,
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
    $pp_organizations_organization_get_description${"english": "Looks up an organization by organization id (priority 1) or organization name (priority 2). Writes whether an organization was found, the profile fields, the hierarchy head, the owner, staff user ids, and custom answers.", "russian": "Ищет организацию по id (приоритет 1) или названию (приоритет 2). Записывает, найдена ли организация, поля профиля, главу иерархии, владельца, id сотрудников и пользовательские ответы."}$pp_organizations_organization_get_description$::jsonb,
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
    "key": "owner_user_id",
    "type": "uuid",
    "label": {
      "english": "Owner",
      "russian": "Владелец"
    },
    "description": {
      "english": "User id of the organization owner.",
      "russian": "ID пользователя-владельца организации."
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

INSERT INTO app.process_procedures (
    id, procedure_key, object_key, action, activity_type,
    payload_format, schema_version, name, description,
    input_schema, output_schema, is_system
) VALUES
(
    '990e8400-e29b-41d4-a716-446655440042',
    'organizations.organization.create',
    'organizations.organization',
    'create',
    'system',
    'json',
    1,
    $pp_organizations_organization_create_name${"english": "Create", "russian": "Создать"}$pp_organizations_organization_create_name$::jsonb,
    $pp_organizations_organization_create_description${"english": "Creates an organization. is_system stays false. When org_status is omitted, the status defaults to active. owner_user_id must be a staff member of the system organization (is_staff = true). region_id is required when the regions dictionary has any items. Custom answers are validated against the active organization form for the region, and that form version is pinned. A duplicate name is rejected. Emits organizations.organization.created. Writes the new organization id, name, and status.", "russian": "Создаёт организацию. is_system остаётся false. Если org_status не указан, статус по умолчанию — active. owner_user_id должен быть штатным сотрудником системной организации (is_staff = true). region_id обязателен, если в справочнике регионов есть хотя бы один элемент. Пользовательские ответы проверяются по активной форме организации для региона, и эта версия формы закрепляется. Повторяющееся название отклоняется. Публикует событие organizations.organization.created. Записывает id новой организации, название и статус."}$pp_organizations_organization_create_description$::jsonb,
    $pp_organizations_organization_create_input$
[
  {
    "key": "org_name",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Organization name",
      "russian": "Название организации"
    },
    "description": {
      "english": "Unique name of the new organization.",
      "russian": "Уникальное название новой организации."
    }
  },
  {
    "key": "owner_user_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Owner",
      "russian": "Владелец"
    },
    "description": {
      "english": "User id of the organization owner. Must be a staff member of the system organization (is_staff = true).",
      "russian": "ID пользователя-владельца организации. Должен быть штатным сотрудником системной организации (is_staff = true)."
    }
  },
  {
    "key": "org_status",
    "type": "enum",
    "required": false,
    "source": "both",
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
      "english": "Organization status. Defaults to active when omitted.",
      "russian": "Статус организации. Если не указан, используется active."
    }
  },
  {
    "key": "region_id",
    "type": "reference",
    "required": false,
    "source": "both",
    "dictionary_id": "00000000-0000-0000-0000-000000000074",
    "dictionary_value_key": "id",
    "label": {
      "english": "Region",
      "russian": "Регион"
    },
    "description": {
      "english": "Region item from the regions reference dictionary. Required when that dictionary has any items.",
      "russian": "Элемент региона из справочника регионов. Обязателен, если в справочнике есть хотя бы один элемент."
    }
  },
  {
    "key": "address",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Address",
      "russian": "Адрес"
    },
    "description": {
      "english": "Optional address.",
      "russian": "Необязательный адрес."
    }
  },
  {
    "key": "contact_email",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Contact email",
      "russian": "Контактный email"
    },
    "description": {
      "english": "Optional contact email.",
      "russian": "Необязательный контактный email."
    }
  },
  {
    "key": "contact_phone",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Contact phone",
      "russian": "Контактный телефон"
    },
    "description": {
      "english": "Optional contact phone.",
      "russian": "Необязательный контактный телефон."
    }
  },
  {
    "key": "website",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Website",
      "russian": "Веб-сайт"
    },
    "description": {
      "english": "Optional website.",
      "russian": "Необязательный веб-сайт."
    }
  },
  {
    "key": "notes",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Notes",
      "russian": "Примечания"
    },
    "description": {
      "english": "Optional notes.",
      "russian": "Необязательные примечания."
    }
  },
  {
    "key": "answers",
    "type": "object",
    "required": false,
    "source": "context_only",
    "label": {
      "english": "Answers",
      "russian": "Ответы"
    },
    "description": {
      "english": "Optional custom-field answers object (merged with individual answers.<key> fields).",
      "russian": "Необязательный объект ответов пользовательских полей (объединяется с отдельными полями answers.<key>)."
    }
  }
]
$pp_organizations_organization_create_input$::jsonb,
    $pp_organizations_organization_create_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Organization ID",
      "russian": "ID организации"
    },
    "description": {
      "english": "Id of the created organization.",
      "russian": "ID созданной организации."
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
      "english": "Name of the created organization.",
      "russian": "Название созданной организации."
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
      "english": "Organization status after creation.",
      "russian": "Статус организации после создания."
    },
    "example": "active"
  }
]
$pp_organizations_organization_create_output$::jsonb,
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

INSERT INTO app.process_procedures (
    id, procedure_key, object_key, action, activity_type,
    payload_format, schema_version, name, description,
    input_schema, output_schema, is_system
) VALUES
(
    '990e8400-e29b-41d4-a716-446655440049',
    'organizations.organization.change_owner',
    'organizations.organization',
    'change_owner',
    'system',
    'json',
    1,
    $pp_organizations_organization_change_owner_name${"english": "Change owner", "russian": "Сменить владельца"}$pp_organizations_organization_change_owner_name$::jsonb,
    $pp_organizations_organization_change_owner_description${"english": "Sets the owner of the organization identified by target_id to new_owner_id. The system organization is rejected. The new owner must be an existing active staff member of the system organization (is_staff = true). Emits organizations.organization.owner_changed. Writes the organization id and the owner user id.", "russian": "Назначает владельцем организации, id которой задаёт target_id, учётную запись new_owner_id. Системная организация отклоняется. Новый владелец должен быть существующим активным штатным сотрудником системной организации (is_staff = true). Публикует organizations.organization.owner_changed. Записывает id организации и id пользователя-владельца."}$pp_organizations_organization_change_owner_description$::jsonb,
    $pp_organizations_organization_change_owner_input$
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
      "english": "Organization id of the organization whose owner changes.",
      "russian": "ID организации, у которой меняется владелец."
    }
  },
  {
    "key": "new_owner_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "New owner",
      "russian": "Новый владелец"
    },
    "description": {
      "english": "User id of the new owner. Must be a staff member of the system organization (is_staff = true).",
      "russian": "ID нового владельца. Должен быть штатным сотрудником системной организации (is_staff = true)."
    }
  }
]
$pp_organizations_organization_change_owner_input$::jsonb,
    $pp_organizations_organization_change_owner_output$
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
    "key": "owner_user_id",
    "type": "uuid",
    "label": {
      "english": "Owner",
      "russian": "Владелец"
    },
    "description": {
      "english": "User id of the owner after the change.",
      "russian": "ID пользователя-владельца после смены."
    },
    "example": "<uuid>"
  }
]
$pp_organizations_organization_change_owner_output$::jsonb,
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


-- ===========================================================================
-- Process execution contracts, pending_approval, and staff bots on regular groups.
-- Function bodies, table definitions, comments, indexes, and seed rows match db/init.
-- ===========================================================================

-- The new labels are referenced later in this transaction only through ::text
-- comparisons, matching m_0.24.5 and m_0.28.16.
ALTER TYPE app.process_version_status ADD VALUE IF NOT EXISTS 'pending_approval' AFTER 'draft';
ALTER TYPE app.activity_parent_kind ADD VALUE IF NOT EXISTS 'process_contract';

COMMENT ON TYPE app.process_version_status IS
    'Lifecycle of one process definition version: draft (editable), pending_approval (frozen body awaiting contract approval), active (frozen; new instances start here), paused (frozen; current version is on hold and new instances cannot start), retired (frozen; keeps serving instances already stamped on it).';

COMMENT ON TYPE app.activity_parent_kind IS
    'Discriminator for an activity''s parent: service_order, service_request, process, or process_contract. Shared by activity_manual_tasks, activity_approvals and activity_acceptances. parent_id is a bare UUID (no FK).';

COMMENT ON COLUMN app.activity_approvals.parent_kind IS 'What the parent is (service_order, service_request, process, or process_contract). Immutable after INSERT.';

COMMENT ON COLUMN app.activity_approvals.parent_id IS 'UUID of the parent service order, service request, process, or process contract (app.process_versions.id). Bare column — intentionally no FK. Immutable after INSERT.';

ALTER TABLE app.work_item_history_events DROP CONSTRAINT IF EXISTS chk_work_item_history_parent_entity_type;
ALTER TABLE app.work_item_history_events ADD CONSTRAINT chk_work_item_history_parent_entity_type CHECK (parent_entity_type IS NULL OR parent_entity_type IN ('service_order', 'service_request', 'process', 'process_contract'));
COMMENT ON COLUMN app.work_item_history_events.parent_entity_type IS 'Parent kind at event time: service_order, service_request, process, or process_contract. NULL when the work item has no parent.';

ALTER TABLE app.process_versions
    ADD COLUMN IF NOT EXISTS contract_bounds JSONB NOT NULL DEFAULT '{}'::jsonb;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_process_versions_contract_bounds_object'
          AND conrelid = 'app.process_versions'::regclass
    ) THEN
        ALTER TABLE app.process_versions
            ADD CONSTRAINT chk_process_versions_contract_bounds_object
            CHECK (jsonb_typeof(contract_bounds) = 'object');
    END IF;
END $$;

ALTER TABLE app.process_versions DROP CONSTRAINT IF EXISTS chk_process_versions_publish_stamp;
ALTER TABLE app.process_versions
    ADD CONSTRAINT chk_process_versions_publish_stamp CHECK (
        (status::text IN ('draft', 'pending_approval') AND published_at IS NULL)
        OR (status::text NOT IN ('draft', 'pending_approval') AND published_at IS NOT NULL)
    );

COMMENT ON TABLE app.process_versions IS
    'One version of a process definition. Draft is editable; pending_approval, active, paused, and retired are frozen by tgr_process_version_frozen_immutable. Retired versions keep serving instances already stamped on them.';
COMMENT ON COLUMN app.process_versions.status IS
    'Lifecycle: draft (editable), pending_approval (frozen body awaiting contract approval), active (frozen; new instances start here), paused (frozen; current version is on hold), retired (frozen).';
COMMENT ON COLUMN app.process_versions.published_at IS
    'Set when the version becomes active. NULL while status is draft or pending_approval.';
COMMENT ON COLUMN app.process_versions.contract_bounds IS
    'JSON object of contract bounds captured with the version. Empty object when none. Frozen with definition and diagram once the version leaves draft.';

CREATE OR REPLACE FUNCTION app.tgr_process_version_frozen_immutable()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    old_status   TEXT;
    new_status   TEXT  := NEW.status::text;
    old_row      JSONB;
    new_row      JSONB;
    publish_keys TEXT[] := ARRAY['status', 'published_at', 'published_by', 'change_note', 'updated_by', 'updated_at'];
    status_keys  TEXT[] := ARRAY['status', 'change_note', 'updated_by', 'updated_at'];
    note_keys    TEXT[] := ARRAY['change_note', 'updated_by', 'updated_at'];
BEGIN
    -- status::text keeps the check valid in the same transaction that adds
    -- the pending_approval enum label. A unique index on that expression
    -- is not IMMUTABLE on PostgreSQL 18.
    IF new_status = 'pending_approval' THEN
        IF EXISTS (
            SELECT 1
            FROM app.process_versions
            WHERE process_id = NEW.process_id
              AND id <> NEW.id
              AND status::text = 'pending_approval'
        ) THEN
            RAISE EXCEPTION 'process_versions: process % already has a pending_approval version', NEW.process_id
                USING ERRCODE = '23505';
        END IF;
    END IF;

    IF TG_OP = 'INSERT' THEN
        RETURN NEW;
    END IF;

    old_status := OLD.status::text;
    old_row := to_jsonb(OLD);
    new_row := to_jsonb(NEW);

    IF old_status = 'draft' THEN
        RETURN NEW;
    END IF;

    IF old_status = 'pending_approval' THEN
        IF new_status IN ('draft', 'paused') THEN
            RAISE EXCEPTION
                'process_versions: version % cannot move from pending_approval to %',
                OLD.id, new_status
                USING ERRCODE = '23514';
        END IF;
        IF new_status = 'active' THEN
            IF (old_row - publish_keys) IS DISTINCT FROM (new_row - publish_keys) THEN
                RAISE EXCEPTION
                    'process_versions: version % is pending_approval; definition, diagram, and contract_bounds stay frozen',
                    OLD.id
                    USING ERRCODE = '23514';
            END IF;
            RETURN NEW;
        END IF;
        IF new_status = 'retired' THEN
            IF (old_row - status_keys) IS DISTINCT FROM (new_row - status_keys) THEN
                RAISE EXCEPTION
                    'process_versions: version % is pending_approval and therefore frozen; create a new version instead of editing it',
                    OLD.id
                    USING ERRCODE = '23514';
            END IF;
            RETURN NEW;
        END IF;
        IF new_status = 'pending_approval' THEN
            IF (old_row - note_keys) IS DISTINCT FROM (new_row - note_keys) THEN
                RAISE EXCEPTION
                    'process_versions: version % is pending_approval; only change_note and audit columns may change',
                    OLD.id
                    USING ERRCODE = '23514';
            END IF;
            RETURN NEW;
        END IF;
        RAISE EXCEPTION
            'process_versions: version % cannot move from pending_approval to %',
            OLD.id, new_status
            USING ERRCODE = '23514';
    END IF;

    IF old_status IN ('active', 'paused') THEN
        IF new_status IN ('draft', 'pending_approval') THEN
            RAISE EXCEPTION
                'process_versions: version % cannot return to % once %',
                OLD.id, new_status, old_status
                USING ERRCODE = '23514';
        END IF;
        IF (old_row - status_keys) IS DISTINCT FROM (new_row - status_keys) THEN
            RAISE EXCEPTION
                'process_versions: version % is % and therefore frozen; create a new version instead of editing it',
                OLD.id, old_status
                USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
    END IF;

    IF old_status = 'retired' THEN
        IF new_status <> 'retired' THEN
            RAISE EXCEPTION 'process_versions: version % is retired and cannot be reactivated', OLD.id
                USING ERRCODE = '23514';
        END IF;
        IF (old_row - note_keys) IS DISTINCT FROM (new_row - note_keys) THEN
            RAISE EXCEPTION
                'process_versions: version % is retired; only change_note and audit columns may change',
                OLD.id
                USING ERRCODE = '23514';
        END IF;
        RETURN NEW;
    END IF;

    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_process_version_frozen_immutable() IS
    'Enforces process-version immutability on app.process_versions. At most one pending_approval version per process. Draft stays editable. pending_approval may become active (status, published_at, published_by, change_note, audit) or retired (status, change_note, audit), or stay pending_approval with only change_note and audit. active and paused may change only status, change_note, and audit, and cannot return to draft or pending_approval. retired cannot leave retired.';


DROP TRIGGER IF EXISTS tgr_process_versions_frozen ON app.process_versions;
CREATE TRIGGER tgr_process_versions_frozen
BEFORE INSERT OR UPDATE ON app.process_versions
FOR EACH ROW EXECUTE FUNCTION app.tgr_process_version_frozen_immutable();

-- Process execution contract for one process version. One row per version.
CREATE TABLE IF NOT EXISTS app.process_version_contracts (
    version_id         UUID PRIMARY KEY REFERENCES app.process_versions(id) ON DELETE CASCADE,
    definition_sha256  CHAR(64) NOT NULL,
    status             TEXT NOT NULL DEFAULT 'pending',
    submitted_by       UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    submitted_at       TIMESTAMPTZ NOT NULL DEFAULT now(),
    activated_at       TIMESTAMPTZ,
    created_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT chk_process_version_contracts_status
        CHECK (status IN ('pending', 'active', 'rejected', 'revoked', 'superseded')),
    CONSTRAINT chk_process_version_contracts_sha256
        CHECK (definition_sha256 ~ '^[0-9a-f]{64}$')
);

DROP TRIGGER IF EXISTS tgr_process_version_contracts_set_updated_at ON app.process_version_contracts;
CREATE TRIGGER tgr_process_version_contracts_set_updated_at
BEFORE UPDATE ON app.process_version_contracts
FOR EACH ROW EXECUTE FUNCTION app.tgr_set_updated_at();

COMMENT ON TABLE app.process_version_contracts IS
    'Execution contract for one process version. The primary key is the version id. status is pending, active, rejected, revoked, or superseded.';
COMMENT ON COLUMN app.process_version_contracts.version_id IS
    'Process version this contract belongs to. ON DELETE CASCADE.';
COMMENT ON COLUMN app.process_version_contracts.definition_sha256 IS
    'SHA-256 hex digest of the frozen process definition at submission.';
COMMENT ON COLUMN app.process_version_contracts.status IS
    'Contract lifecycle: pending, active, rejected, revoked, or superseded.';
COMMENT ON COLUMN app.process_version_contracts.submitted_by IS
    'Account that submitted the contract. ON DELETE SET NULL.';
COMMENT ON COLUMN app.process_version_contracts.submitted_at IS
    'When the contract was submitted.';
COMMENT ON COLUMN app.process_version_contracts.activated_at IS
    'When the contract became active. NULL until activation.';
COMMENT ON COLUMN app.process_version_contracts.created_at IS
    'Row creation timestamp.';
COMMENT ON COLUMN app.process_version_contracts.updated_at IS
    'Last-update timestamp. Maintained by app.tgr_set_updated_at().';

-- One required permission clause of a process execution contract.
CREATE TABLE IF NOT EXISTS app.process_contract_clauses (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    version_id            UUID NOT NULL REFERENCES app.process_version_contracts(version_id) ON DELETE CASCADE,
    clause_key            VARCHAR(256) NOT NULL,
    boundary              TEXT NOT NULL,
    action_key            VARCHAR(160) NOT NULL,
    scope_kind            TEXT NOT NULL,
    target_entity_type    VARCHAR(64),
    target_entity_id      UUID,
    required_perm         VARCHAR(128) NOT NULL,
    source_element_ids    TEXT[] NOT NULL DEFAULT ARRAY[]::text[],
    status                TEXT NOT NULL DEFAULT 'pending',
    approval_mode         TEXT,
    decided_by            UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    decided_at            TIMESTAMPTZ,
    revoked_by            UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    revoked_at            TIMESTAMPTZ,
    decision_note         VARCHAR(1000),
    work_approval_id      UUID,
    work_approval_number  VARCHAR(64),
    created_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at            TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_process_contract_clauses_key UNIQUE (version_id, clause_key),
    CONSTRAINT chk_process_contract_clauses_boundary
        CHECK (boundary IN ('event_ingress', 'procedure_call', 'entity_reference', 'file_clone', 'bot_assignment', 'group_assignment')),
    CONSTRAINT chk_process_contract_clauses_scope_kind
        CHECK (scope_kind IN ('entity', 'all')),
    CONSTRAINT chk_process_contract_clauses_status
        CHECK (status IN ('pending', 'approved', 'rejected', 'revoked')),
    CONSTRAINT chk_process_contract_clauses_approval_mode
        CHECK (approval_mode IS NULL OR approval_mode IN ('self', 'owner', 'admin_override', 'module_admin')),
    CONSTRAINT chk_process_contract_clauses_scope_target
        CHECK (
            (scope_kind = 'all' AND target_entity_type IS NULL AND target_entity_id IS NULL)
            OR (scope_kind = 'entity' AND target_entity_type IS NOT NULL AND target_entity_id IS NOT NULL)
        )
);

DROP TRIGGER IF EXISTS tgr_process_contract_clauses_set_updated_at ON app.process_contract_clauses;
CREATE TRIGGER tgr_process_contract_clauses_set_updated_at
BEFORE UPDATE ON app.process_contract_clauses
FOR EACH ROW EXECUTE FUNCTION app.tgr_set_updated_at();

COMMENT ON TABLE app.process_contract_clauses IS
    'One permission clause of a process execution contract. clause_key is unique per version. work_approval_id is a soft reference that survives Work retention cleanup.';
COMMENT ON COLUMN app.process_contract_clauses.id IS
    'Row UUID. Assigned by gen_random_uuid() on INSERT.';
COMMENT ON COLUMN app.process_contract_clauses.version_id IS
    'Parent contract version. ON DELETE CASCADE.';
COMMENT ON COLUMN app.process_contract_clauses.clause_key IS
    'Stable key of the clause within the version.';
COMMENT ON COLUMN app.process_contract_clauses.boundary IS
    'Contract boundary: event_ingress, procedure_call, entity_reference, file_clone, bot_assignment, or group_assignment.';
COMMENT ON COLUMN app.process_contract_clauses.action_key IS
    'Action the process requests at this boundary.';
COMMENT ON COLUMN app.process_contract_clauses.scope_kind IS
    'entity when the clause names one target; all when it covers every target of the action.';
COMMENT ON COLUMN app.process_contract_clauses.target_entity_type IS
    'Target entity type when scope_kind is entity. NULL when scope_kind is all.';
COMMENT ON COLUMN app.process_contract_clauses.target_entity_id IS
    'Target entity id when scope_kind is entity. NULL when scope_kind is all.';
COMMENT ON COLUMN app.process_contract_clauses.required_perm IS
    'Permission key the clause requires.';
COMMENT ON COLUMN app.process_contract_clauses.source_element_ids IS
    'Process element ids that produced this clause.';
COMMENT ON COLUMN app.process_contract_clauses.status IS
    'Clause lifecycle: pending, approved, rejected, or revoked.';
COMMENT ON COLUMN app.process_contract_clauses.approval_mode IS
    'How the clause was decided: self, owner, admin_override, or module_admin. NULL while pending.';
COMMENT ON COLUMN app.process_contract_clauses.decided_by IS
    'Account that approved or rejected the clause. ON DELETE SET NULL.';
COMMENT ON COLUMN app.process_contract_clauses.decided_at IS
    'When the clause was approved or rejected.';
COMMENT ON COLUMN app.process_contract_clauses.revoked_by IS
    'Account that revoked the clause. ON DELETE SET NULL.';
COMMENT ON COLUMN app.process_contract_clauses.revoked_at IS
    'When the clause was revoked.';
COMMENT ON COLUMN app.process_contract_clauses.decision_note IS
    'Optional note recorded with the decision.';
COMMENT ON COLUMN app.process_contract_clauses.work_approval_id IS
    'Soft reference to a Work approval. No foreign key, so the id survives Work retention cleanup.';
COMMENT ON COLUMN app.process_contract_clauses.work_approval_number IS
    'Work approval number captured with work_approval_id.';
COMMENT ON COLUMN app.process_contract_clauses.created_at IS
    'Row creation timestamp.';
COMMENT ON COLUMN app.process_contract_clauses.updated_at IS
    'Last-update timestamp. Maintained by app.tgr_set_updated_at().';

-- Append-only ledger of clause decisions. BEFORE UPDATE allows only re-pointing
-- actor_user_id to the Deleted User, matching app.work_item_history_events.
-- There is no BEFORE DELETE trigger, so ON DELETE CASCADE from the parent
-- contract can remove ledger rows.
CREATE OR REPLACE FUNCTION app.tgr_process_contract_clause_events_immutable()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.actor_user_id IS DISTINCT FROM NEW.actor_user_id
       AND NEW.actor_user_id = '00000000-0000-0000-0000-00000000dead'::uuid
       AND NEW.id IS NOT DISTINCT FROM OLD.id
       AND NEW.clause_id IS NOT DISTINCT FROM OLD.clause_id
       AND NEW.version_id IS NOT DISTINCT FROM OLD.version_id
       AND NEW.action IS NOT DISTINCT FROM OLD.action
       AND NEW.approval_mode IS NOT DISTINCT FROM OLD.approval_mode
       AND NEW.acted_at IS NOT DISTINCT FROM OLD.acted_at
       AND NEW.note IS NOT DISTINCT FROM OLD.note
       AND NEW.work_approval_id IS NOT DISTINCT FROM OLD.work_approval_id
       AND NEW.work_approval_number IS NOT DISTINCT FROM OLD.work_approval_number
    THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'process_contract_clause_events rows are immutable'
        USING ERRCODE = '23514';
END;
$$;

COMMENT ON FUNCTION app.tgr_process_contract_clause_events_immutable() IS
    'BEFORE UPDATE guard for app.process_contract_clause_events. The only allowed update re-points actor_user_id to the Deleted User and leaves every other column unchanged.';

CREATE TABLE IF NOT EXISTS app.process_contract_clause_events (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    clause_id             UUID NOT NULL REFERENCES app.process_contract_clauses(id) ON DELETE CASCADE,
    version_id            UUID NOT NULL REFERENCES app.process_version_contracts(version_id) ON DELETE CASCADE,
    action                TEXT NOT NULL,
    approval_mode         TEXT NOT NULL,
    actor_user_id         UUID NOT NULL DEFAULT '00000000-0000-0000-0000-00000000dead'::uuid REFERENCES app.users(user_id) ON DELETE SET DEFAULT,
    acted_at              TIMESTAMPTZ NOT NULL DEFAULT now(),
    note                  VARCHAR(1000),
    work_approval_id      UUID,
    work_approval_number  VARCHAR(64),
    CONSTRAINT chk_process_contract_clause_events_action
        CHECK (action IN ('self_approved', 'approved', 'rejected', 'revoked')),
    CONSTRAINT chk_process_contract_clause_events_approval_mode
        CHECK (approval_mode IN ('self', 'owner', 'admin_override', 'module_admin'))
);

DROP TRIGGER IF EXISTS tgr_process_contract_clause_events_immutable ON app.process_contract_clause_events;
CREATE TRIGGER tgr_process_contract_clause_events_immutable
BEFORE UPDATE ON app.process_contract_clause_events
FOR EACH ROW EXECUTE FUNCTION app.tgr_process_contract_clause_events_immutable();

COMMENT ON TABLE app.process_contract_clause_events IS
    'Append-only ledger of process contract clause decisions. Rows are deleted only when the parent contract or clause is deleted.';
COMMENT ON COLUMN app.process_contract_clause_events.id IS
    'Row UUID. Assigned by gen_random_uuid() on INSERT.';
COMMENT ON COLUMN app.process_contract_clause_events.clause_id IS
    'Clause this decision belongs to. ON DELETE CASCADE.';
COMMENT ON COLUMN app.process_contract_clause_events.version_id IS
    'Contract version this decision belongs to. ON DELETE CASCADE.';
COMMENT ON COLUMN app.process_contract_clause_events.action IS
    'Decision recorded: self_approved, approved, rejected, or revoked.';
COMMENT ON COLUMN app.process_contract_clause_events.approval_mode IS
    'How the decision was taken: self, owner, admin_override, or module_admin.';
COMMENT ON COLUMN app.process_contract_clause_events.actor_user_id IS
    'Account that recorded the decision. Re-pointed to Deleted User (00000000-0000-0000-0000-00000000dead) when that account is hard-deleted.';
COMMENT ON COLUMN app.process_contract_clause_events.acted_at IS
    'When the decision was recorded.';
COMMENT ON COLUMN app.process_contract_clause_events.note IS
    'Optional note recorded with the decision.';
COMMENT ON COLUMN app.process_contract_clause_events.work_approval_id IS
    'Soft reference to a Work approval. No foreign key.';
COMMENT ON COLUMN app.process_contract_clause_events.work_approval_number IS
    'Work approval number captured with work_approval_id.';


CREATE INDEX IF NOT EXISTS idx_process_contract_clauses_target
    ON app.process_contract_clauses (target_entity_type, target_entity_id, status)
    WHERE target_entity_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_process_contract_clauses_version_status
    ON app.process_contract_clauses (version_id, status);

CREATE INDEX IF NOT EXISTS idx_process_contract_clauses_work_approval
    ON app.process_contract_clauses (work_approval_id)
    WHERE work_approval_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_process_contract_clause_events_clause
    ON app.process_contract_clause_events (clause_id, acted_at DESC);

CREATE INDEX IF NOT EXISTS idx_process_contract_clause_events_actor
    ON app.process_contract_clause_events (actor_user_id, acted_at DESC);


INSERT INTO app.event_object_schemas (
    object_key, schema_version, core_schema, example_core, change_note, introduced_in
) VALUES (
    'work.approval',
    1,
    $work_ap_schema${
  "type": "object",
  "additionalProperties": false,
  "required": ["approval_number", "parent_kind", "parent_id", "process_token_id", "title", "description", "assigned_group_id", "assigned_user_id", "status", "outcome", "pause_reason", "approval_notes", "rejection_notes", "completed_by", "completed_at", "wbs_path", "phase", "work_stream", "execution_calendar_window_start_at", "execution_calendar_window_end_at", "actual_start_at", "predecessor_ids"],
  "properties": {
    "approval_number": {"type": "string", "x-label": {"english": "Approval number", "russian": "Номер согласования"}, "x-description": {"english": "Human-readable approval reference (ap-XXXXXX).", "russian": "Читаемый номер согласования (ap-XXXXXX)."}},
    "parent_kind": {"type": "string", "enum": ["service_order", "service_request", "process", "process_contract"], "x-label": {"english": "Parent kind", "russian": "Тип родителя"}},
    "parent_id": {"type": "string", "format": "uuid", "x-label": {"english": "Parent ID", "russian": "ID родителя"}},
    "process_token_id": {"type": ["string", "null"], "format": "uuid", "x-correlation": true, "x-label": {"english": "Process token ID", "russian": "ID токена процесса"}, "x-description": {"english": "Id of the waiting process token that requested this approval; null when created outside a process.", "russian": "Идентификатор ждущего токена процесса, запросившего это согласование; null, если создано вне процесса."}},
    "title": {"type": "string", "x-label": {"english": "Title", "russian": "Заголовок"}},
    "description": {"type": ["string", "null"], "x-label": {"english": "Description", "russian": "Описание"}},
    "assigned_group_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Assigned group", "russian": "Назначенная группа"}},
    "assigned_user_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Assigned user", "russian": "Назначенный согласующий"}},
    "status": {"type": "string", "enum": ["new", "in_progress", "paused", "complete"], "x-label": {"english": "Status", "russian": "Статус"}},
    "outcome": {"type": ["string", "null"], "enum": ["approved", "rejected", "cancelled", null], "x-label": {"english": "Outcome", "russian": "Решение"}},
    "pause_reason": {"type": ["string", "null"], "enum": ["more_info_required", "awaiting_additional_approver", "awaiting_cab", "deferred", null], "x-label": {"english": "Pause reason", "russian": "Причина паузы"}},
    "approval_notes": {"type": ["string", "null"], "x-label": {"english": "Approval notes", "russian": "Комментарий к согласованию"}},
    "rejection_notes": {"type": ["string", "null"], "x-label": {"english": "Rejection notes", "russian": "Комментарий к отклонению"}},
    "completed_by": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Completed by", "russian": "Кто завершил"}},
    "completed_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Completed at", "russian": "Время завершения"}},
    "wbs_path": {"type": ["string", "null"], "x-label": {"english": "WBS path", "russian": "Позиция в WBS"}, "x-description": {"english": "Position in the work breakdown structure (for example 1.1 or 1.2.1). Not a billing code.", "russian": "Позиция в структуре работ WBS (например 1.1 или 1.2.1). Не код биллинга."}},
    "phase": {"type": ["string", "null"], "x-label": {"english": "Phase", "russian": "Фаза"}, "x-description": {"english": "Phase used to group the work.", "russian": "Фаза, по которой группируется работа."}},
    "work_stream": {"type": ["string", "null"], "x-label": {"english": "Work stream", "russian": "Поток работ"}, "x-description": {"english": "Work stream used to group the work.", "russian": "Поток работ, по которому группируется работа."}},
    "execution_calendar_window_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window start", "russian": "Начало календарного окна выполнения"}, "x-description": {"english": "Start of the execution calendar window. A calendar bound, not work effort.", "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."}},
    "execution_calendar_window_end_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window end", "russian": "Конец календарного окна выполнения"}, "x-description": {"english": "End of the execution calendar window. A calendar bound, not work effort. Not before the start when both are set.", "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты. Не раньше начала, если заданы оба конца."}},
    "actual_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Actual start", "russian": "Фактическое начало"}, "x-description": {"english": "When the work actually started. Not the start of the execution calendar window.", "russian": "Фактическое начало работы. Не начало календарного окна выполнения."}},
    "predecessor_ids": {"type": ["array", "null"], "items": {"type": "string", "format": "uuid"}, "x-label": {"english": "Predecessors", "russian": "Предшественники"}}
  }
}$work_ap_schema$::jsonb,
    '{"approval_number": "ap-00012k", "parent_kind": "service_request", "parent_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "process_token_id": "8d3f0c25-7b9e-4a42-8d16-3f7c9b2e5a81", "title": "Approve contractor VPN access", "description": "Line manager approval before access is granted.", "assigned_group_id": null, "assigned_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "status": "complete", "outcome": "approved", "pause_reason": null, "approval_notes": "Approved until the end of the year.", "rejection_notes": null, "completed_by": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "completed_at": "2026-10-26T09:30:00Z", "wbs_path": "1.2", "phase": "Implementation", "work_stream": "Network", "execution_calendar_window_start_at": null, "execution_calendar_window_end_at": null, "actual_start_at": "2026-10-26T09:00:00Z", "predecessor_ids": null}'::jsonb,
    NULL,
    '0.25.2'
)
ON CONFLICT (object_key, schema_version) DO UPDATE SET
    core_schema = EXCLUDED.core_schema,
    example_core = EXCLUDED.example_core,
    change_note = EXCLUDED.change_note,
    introduced_in = EXCLUDED.introduced_in;

-- Process domain: execution contracts for process versions.
-- Insert order matches the catalog seed: domain, object, schema, types.

INSERT INTO app.event_domains (domain, module, name, description)
VALUES (
    'process',
    'processes',
    '{"english":"Processes","russian":"Процессы"}'::jsonb,
    '{"english":"Design-time process execution contracts: submission, approval, rejection, revocation, and admin override.","russian":"Контракты исполнения процессов на этапе проектирования: подача, согласование, отклонение, отзыв и переопределение администратором."}'::jsonb
)
ON CONFLICT (domain) DO UPDATE SET
    module = EXCLUDED.module,
    name = EXCLUDED.name,
    description = EXCLUDED.description;

INSERT INTO app.event_objects (
    object_key, domain, object_name, has_custom, name, description
) VALUES (
    'process.contract',
    'process',
    'contract',
    false,
    '{"english":"Process contract","russian":"Контракт процесса"}'::jsonb,
    '{"english":"The execution contract of one process version in app.process_version_contracts and its clauses in app.process_contract_clauses. has_custom is false.","russian":"Контракт исполнения одной версии процесса в app.process_version_contracts и его пункты в app.process_contract_clauses. has_custom равен false."}'::jsonb
)
ON CONFLICT (object_key) DO UPDATE SET
    domain = EXCLUDED.domain,
    object_name = EXCLUDED.object_name,
    has_custom = EXCLUDED.has_custom,
    name = EXCLUDED.name,
    description = EXCLUDED.description;

INSERT INTO app.event_object_schemas (
    object_key, schema_version, core_schema, example_core, change_note, introduced_in
) VALUES (
    'process.contract',
    1,
    $process_contract_schema$
{
  "type": "object",
  "additionalProperties": false,
  "required": [
    "process_id",
    "process_code",
    "version_id",
    "version_number",
    "status",
    "definition_sha256"
  ],
  "properties": {
    "process_id": {
      "type": "string",
      "format": "uuid",
      "x-label": { "english": "Process", "russian": "Процесс" },
      "x-description": { "english": "Row UUID of the parent process (app.processes.id).", "russian": "UUID строки родительского процесса (app.processes.id)." }
    },
    "process_code": {
      "type": "string",
      "x-label": { "english": "Process code", "russian": "Код процесса" },
      "x-description": { "english": "Admin process id (app.processes.process_id), proc- plus 5 hex characters.", "russian": "Административный идентификатор процесса (app.processes.process_id), proc- и 5 шестнадцатеричных символов." }
    },
    "version_id": {
      "type": "string",
      "format": "uuid",
      "x-label": { "english": "Version", "russian": "Версия" },
      "x-description": { "english": "Process version UUID (app.process_versions.id) and contract primary key.", "russian": "UUID версии процесса (app.process_versions.id) и первичный ключ контракта." }
    },
    "version_number": {
      "type": "integer",
      "x-label": { "english": "Version number", "russian": "Номер версии" },
      "x-description": { "english": "Monotonic version number within the process.", "russian": "Монотонный номер версии внутри процесса." }
    },
    "status": {
      "type": "string",
      "enum": ["pending", "active", "rejected", "revoked", "superseded"],
      "x-label": { "english": "Contract status", "russian": "Статус контракта" },
      "x-description": { "english": "Contract lifecycle status after this event.", "russian": "Статус жизненного цикла контракта после этого события." }
    },
    "definition_sha256": {
      "type": "string",
      "x-label": { "english": "Definition digest", "russian": "Дайджест определения" },
      "x-description": { "english": "SHA-256 hex digest of the frozen process definition.", "russian": "SHA-256 шестнадцатеричный дайджест зафиксированного определения процесса." }
    },
    "submitted_by": {
      "type": ["string", "null"],
      "format": "uuid",
      "x-label": { "english": "Submitted by", "russian": "Кем подан" },
      "x-description": { "english": "Account that submitted the contract. Null when that account was deleted.", "russian": "Учётная запись, подавшая контракт. Null, если эта учётная запись удалена." }
    },
    "process_owner_user_id": {
      "type": ["string", "null"],
      "format": "uuid",
      "x-label": { "english": "Process owner", "russian": "Владелец процесса" },
      "x-description": { "english": "Current owner of the parent process. Null when that account was deleted.", "russian": "Текущий владелец родительского процесса. Null, если эта учётная запись удалена." }
    },
    "clause_id": {
      "type": ["string", "null"],
      "format": "uuid",
      "x-label": { "english": "Clause", "russian": "Пункт" },
      "x-description": { "english": "Clause UUID when the event is about one contract clause.", "russian": "UUID пункта, если событие относится к одному пункту контракта." }
    },
    "target_entity_type": {
      "type": ["string", "null"],
      "x-label": { "english": "Target entity type", "russian": "Тип целевой сущности" },
      "x-description": { "english": "Target entity type of the clause. Null when the clause has no entity target.", "russian": "Тип целевой сущности пункта. Null, если у пункта нет целевой сущности." }
    },
    "target_entity_id": {
      "type": ["string", "null"],
      "x-label": { "english": "Target entity", "russian": "Целевая сущность" },
      "x-description": { "english": "Target entity id of the clause. Null when the clause has no entity target.", "russian": "Идентификатор целевой сущности пункта. Null, если у пункта нет целевой сущности." }
    },
    "target_title": {
      "type": ["string", "null"],
      "x-label": { "english": "Target title", "russian": "Название цели" },
      "x-description": { "english": "Display title of the clause target. Null when the target has no title.", "russian": "Отображаемое название цели пункта. Null, если у цели нет названия." }
    },
    "target_owner_user_id": {
      "type": ["string", "null"],
      "format": "uuid",
      "x-label": { "english": "Target owner", "russian": "Владелец цели" },
      "x-description": { "english": "Owner of the clause target. Null when the target has no owner.", "russian": "Владелец цели пункта. Null, если у цели нет владельца." }
    },
    "decision_note": {
      "type": ["string", "null"],
      "x-label": { "english": "Decision note", "russian": "Комментарий к решению" },
      "x-description": { "english": "Note recorded with the clause decision. Null when no note was stored.", "russian": "Комментарий к решению по пункту. Null, если комментарий не сохранён." }
    },
    "group_ids": {
      "type": "array",
      "items": { "type": "string", "format": "uuid" },
      "x-label": { "english": "Groups", "russian": "Группы" },
      "x-description": { "english": "Distinct group ids named by group_assignment clauses of the activated version.", "russian": "Уникальные идентификаторы групп из пунктов group_assignment активированной версии." }
    }
  }
}
$process_contract_schema$::jsonb,
    $process_contract_example${"process_id":"550e8400-e29b-41d4-a716-446655440100","process_code":"proc-a1b2c","version_id":"550e8400-e29b-41d4-a716-446655440101","version_number":2,"status":"pending","definition_sha256":"0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef","submitted_by":"550e8400-e29b-41d4-a716-446655440001"}$process_contract_example$::jsonb,
    NULL,
    '0.29.19'
)
ON CONFLICT (object_key, schema_version) DO UPDATE SET
    core_schema = EXCLUDED.core_schema,
    example_core = EXCLUDED.example_core,
    change_note = EXCLUDED.change_note,
    introduced_in = EXCLUDED.introduced_in;

INSERT INTO app.event_types (
    event_type, object_key, action, status, has_changes, is_deletion,
    name, summary, description, introduced_in
) VALUES
(
    'process.contract.submitted',
    'process.contract',
    'submitted',
    'active',
    false,
    false,
    '{"english":"Process contract submitted","russian":"Контракт процесса подан"}'::jsonb,
    '{"english":"A process execution contract was submitted for approval.","russian":"Контракт исполнения процесса подан на согласование."}'::jsonb,
    $process_contract_submitted_desc${"english":"Published in the same transaction that inserts or resubmits app.process_version_contracts. object_id is the process version id. initiator_user_id is the account that submitted the contract.\n\ncore carries the contract snapshot: process id, process code, version id, version number, status, definition digest, and submitted_by. custom is absent. There is no changes block.\n\nTypical subscribers: notifications and audit.","russian":"Публикуется в той же транзакции, которая вставляет или повторно подаёт app.process_version_contracts. object_id — id версии процесса. initiator_user_id — учётная запись, подавшая контракт.\n\ncore содержит снимок контракта: id процесса, код процесса, id версии, номер версии, статус, дайджест определения и submitted_by. custom отсутствует. Блока changes нет.\n\nТипичные подписчики: уведомления и аудит."}$process_contract_submitted_desc$::jsonb,
    '0.29.19'
),
(
    'process.contract.approved',
    'process.contract',
    'approved',
    'active',
    true,
    false,
    '{"english":"Process contract approved","russian":"Контракт процесса согласован"}'::jsonb,
    '{"english":"A process execution contract was approved and activated.","russian":"Контракт исполнения процесса согласован и активирован."}'::jsonb,
    $process_contract_approved_desc${"english":"Published in the same transaction that activates app.process_version_contracts. object_id is the process version id. initiator_user_id is the account that approved the contract.\n\ncore carries the contract snapshot after activation. custom is absent. changes carries {from, to} pairs for the core attributes that differ, including status.\n\nTypical subscribers: notifications and audit.","russian":"Публикуется в той же транзакции, которая активирует app.process_version_contracts. object_id — id версии процесса. initiator_user_id — учётная запись, согласовавшая контракт.\n\ncore содержит снимок контракта после активации. custom отсутствует. changes содержит пары {from, to} для атрибутов core, которые отличаются, включая status.\n\nТипичные подписчики: уведомления и аудит."}$process_contract_approved_desc$::jsonb,
    '0.29.19'
),
(
    'process.contract.rejected',
    'process.contract',
    'rejected',
    'active',
    true,
    false,
    '{"english":"Process contract rejected","russian":"Контракт процесса отклонён"}'::jsonb,
    '{"english":"A process execution contract was rejected.","russian":"Контракт исполнения процесса отклонён."}'::jsonb,
    $process_contract_rejected_desc${"english":"Published in the same transaction that rejects app.process_version_contracts. object_id is the process version id. initiator_user_id is the account that rejected the contract.\n\ncore carries the contract snapshot after rejection. custom is absent. changes carries {from, to} pairs for the core attributes that differ, including status.\n\nTypical subscribers: notifications and audit.","russian":"Публикуется в той же транзакции, которая отклоняет app.process_version_contracts. object_id — id версии процесса. initiator_user_id — учётная запись, отклонившая контракт.\n\ncore содержит снимок контракта после отклонения. custom отсутствует. changes содержит пары {from, to} для атрибутов core, которые отличаются, включая status.\n\nТипичные подписчики: уведомления и аудит."}$process_contract_rejected_desc$::jsonb,
    '0.29.19'
),
(
    'process.contract.revoked',
    'process.contract',
    'revoked',
    'active',
    true,
    false,
    '{"english":"Process contract revoked","russian":"Контракт процесса отозван"}'::jsonb,
    '{"english":"A process execution contract was revoked.","russian":"Контракт исполнения процесса отозван."}'::jsonb,
    $process_contract_revoked_desc${"english":"Published in the same transaction that revokes app.process_version_contracts. object_id is the process version id. initiator_user_id is the account that revoked the contract.\n\ncore carries the contract snapshot after revocation. custom is absent. changes carries {from, to} pairs for the core attributes that differ, including status.\n\nTypical subscribers: notifications and audit.","russian":"Публикуется в той же транзакции, которая отзывает app.process_version_contracts. object_id — id версии процесса. initiator_user_id — учётная запись, отозвавшая контракт.\n\ncore содержит снимок контракта после отзыва. custom отсутствует. changes содержит пары {from, to} для атрибутов core, которые отличаются, включая status.\n\nТипичные подписчики: уведомления и аудит."}$process_contract_revoked_desc$::jsonb,
    '0.29.19'
),
(
    'process.contract.overridden',
    'process.contract',
    'overridden',
    'active',
    true,
    false,
    '{"english":"Process contract overridden","russian":"Контракт процесса переопределён"}'::jsonb,
    '{"english":"An administrator overrode a process execution contract decision.","russian":"Администратор переопределил решение по контракту исполнения процесса."}'::jsonb,
    $process_contract_overridden_desc${"english":"Published in the same transaction that records an admin override on app.process_version_contracts or its clauses. object_id is the process version id. initiator_user_id is the administrator who overrode the decision.\n\ncore carries the contract snapshot after the override. custom is absent. changes carries {from, to} pairs for the core attributes that differ.\n\nTypical subscribers: notifications and audit.","russian":"Публикуется в той же транзакции, которая записывает переопределение администратором в app.process_version_contracts или в пунктах контракта. object_id — id версии процесса. initiator_user_id — администратор, переопределивший решение.\n\ncore содержит снимок контракта после переопределения. custom отсутствует. changes содержит пары {from, to} для атрибутов core, которые отличаются.\n\nТипичные подписчики: уведомления и аудит."}$process_contract_overridden_desc$::jsonb,
    '0.29.19'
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


-- Process contract notification templates. Email subjects reuse the in-app title line.
INSERT INTO app.notification_templates (
    template_key,
    module,
    section,
    category,
    default_enabled,
    sort_order,
    name,
    description,
    in_app_title_template,
    email_subject_template,
    email_body_template,
    available_variables,
    is_system
) VALUES
(
    'process.contract.approval_requested',
    'processes',
    'contracts',
    'assigned_to_me'::app.notification_category,
    true,
    25,
    $nt${"english":"Process contract approval requested","russian":"Запрошено согласование контракта процесса"}$nt$::jsonb,
    $nt${"english":"When a process execution contract is submitted and needs your approval.","russian":"Когда контракт исполнения процесса подан и ожидает вашего согласования."}$nt$::jsonb,
    $nt${"english":"approve contract for {{process_code}}: {{title}}","russian":"согласуйте контракт {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"approve contract for {{process_code}}: {{title}}","russian":"согласуйте контракт {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"A process execution contract for {{process_code}} needs your approval: {{title}}.","russian":"Контракт исполнения процесса {{process_code}} ожидает вашего согласования: {{title}}."}$nt$::jsonb,
    $nt$["process_code","title"]$nt$::jsonb,
    true
),
(
    'process.contract.activated',
    'processes',
    'contracts',
    'my_requests'::app.notification_category,
    true,
    26,
    $nt${"english":"Process contract activated","russian":"Контракт процесса активирован"}$nt$::jsonb,
    $nt${"english":"When a process execution contract you submitted is approved and activated.","russian":"Когда поданный вами контракт исполнения процесса согласован и активирован."}$nt$::jsonb,
    $nt${"english":"contract activated for {{process_code}}: {{title}}","russian":"контракт активирован для {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"contract activated for {{process_code}}: {{title}}","russian":"контракт активирован для {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"The process execution contract for {{process_code}} is active: {{title}}.","russian":"Контракт исполнения процесса {{process_code}} активирован: {{title}}."}$nt$::jsonb,
    $nt$["process_code","title"]$nt$::jsonb,
    true
),
(
    'process.contract.rejected',
    'processes',
    'contracts',
    'my_requests'::app.notification_category,
    true,
    27,
    $nt${"english":"Process contract rejected","russian":"Контракт процесса отклонён"}$nt$::jsonb,
    $nt${"english":"When a process execution contract you submitted is rejected.","russian":"Когда поданный вами контракт исполнения процесса отклонён."}$nt$::jsonb,
    $nt${"english":"contract rejected for {{process_code}}: {{title}}","russian":"контракт отклонён для {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"contract rejected for {{process_code}}: {{title}}","russian":"контракт отклонён для {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"The process execution contract for {{process_code}} was rejected: {{title}}.","russian":"Контракт исполнения процесса {{process_code}} отклонён: {{title}}."}$nt$::jsonb,
    $nt$["process_code","title"]$nt$::jsonb,
    true
),
(
    'process.contract.revoked',
    'processes',
    'contracts',
    'watched_items'::app.notification_category,
    true,
    28,
    $nt${"english":"Process contract revoked","russian":"Контракт процесса отозван"}$nt$::jsonb,
    $nt${"english":"When a process execution contract is revoked.","russian":"Когда контракт исполнения процесса отозван."}$nt$::jsonb,
    $nt${"english":"contract revoked for {{process_code}}: {{title}}","russian":"контракт отозван для {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"contract revoked for {{process_code}}: {{title}}","russian":"контракт отозван для {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"The process execution contract for {{process_code}} was revoked: {{title}}.","russian":"Контракт исполнения процесса {{process_code}} отозван: {{title}}."}$nt$::jsonb,
    $nt$["process_code","title"]$nt$::jsonb,
    true
),
(
    'process.contract.overridden_by_admin',
    'processes',
    'contracts',
    'system'::app.notification_category,
    true,
    29,
    $nt${"english":"Process contract overridden by an administrator","russian":"Контракт процесса переопределён администратором"}$nt$::jsonb,
    $nt${"english":"When an administrator overrides a process execution contract decision.","russian":"Когда администратор переопределяет решение по контракту исполнения процесса."}$nt$::jsonb,
    $nt${"english":"contract overridden for {{process_code}}: {{title}}","russian":"контракт переопределён для {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"contract overridden for {{process_code}}: {{title}}","russian":"контракт переопределён для {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"An administrator overrode the process execution contract for {{process_code}}: {{title}}.","russian":"Администратор переопределил контракт исполнения процесса {{process_code}}: {{title}}."}$nt$::jsonb,
    $nt$["process_code","title"]$nt$::jsonb,
    true
),
(
    'process.contract.owner_inherited',
    'processes',
    'contracts',
    'system'::app.notification_category,
    true,
    30,
    $nt${"english":"Process contract owner inherited","russian":"Владелец контракта процесса унаследован"}$nt$::jsonb,
    $nt${"english":"When process contract ownership is inherited after an owner change.","russian":"Когда владение контрактом процесса наследуется после смены владельца."}$nt$::jsonb,
    $nt${"english":"contract owner inherited for {{process_code}}: {{title}}","russian":"владелец контракта унаследован для {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"contract owner inherited for {{process_code}}: {{title}}","russian":"владелец контракта унаследован для {{process_code}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"Ownership of the process execution contract for {{process_code}} was inherited: {{title}}.","russian":"Владение контрактом исполнения процесса {{process_code}} унаследовано: {{title}}."}$nt$::jsonb,
    $nt$["process_code","title"]$nt$::jsonb,
    true
),
(
    'process.contract.group_bot_assigned',
    'processes',
    'contracts',
    'system'::app.notification_category,
    true,
    31,
    $nt${"english":"Staff bot assigned as group owner","russian":"Штатный бот назначен владельцем группы"}$nt$::jsonb,
    $nt${"english":"When a staff bot is assigned as the owner of a regular group named in a process contract.","russian":"Когда штатный бот назначается владельцем обычной группы, указанной в контракте процесса."}$nt$::jsonb,
    $nt${"english":"staff bot assigned as owner of {{group_name}}","russian":"штатный бот назначен владельцем {{group_name}}"}$nt$::jsonb,
    $nt${"english":"staff bot assigned as owner of {{group_name}}","russian":"штатный бот назначен владельцем {{group_name}}"}$nt$::jsonb,
    $nt${"english":"A staff bot was assigned as the owner of regular group {{group_name}}.","russian":"Штатный бот назначен владельцем обычной группы {{group_name}}."}$nt$::jsonb,
    $nt$["group_name"]$nt$::jsonb,
    true
),
(
    'process.contract.bot_joined_automated_group',
    'processes',
    'contracts',
    'system'::app.notification_category,
    true,
    32,
    $nt${"english":"Bot joined an automated group","russian":"Бот вступил в автоматизированную группу"}$nt$::jsonb,
    $nt${"english":"When a bot joins a group that a process contract automates.","russian":"Когда бот вступает в группу, которую автоматизирует контракт процесса."}$nt$::jsonb,
    $nt${"english":"bot joined automated group {{group_name}}","russian":"бот вступил в автоматизированную группу {{group_name}}"}$nt$::jsonb,
    $nt${"english":"bot joined automated group {{group_name}}","russian":"бот вступил в автоматизированную группу {{group_name}}"}$nt$::jsonb,
    $nt${"english":"A bot joined automated group {{group_name}}.","russian":"Бот вступил в автоматизированную группу {{group_name}}."}$nt$::jsonb,
    $nt$["group_name"]$nt$::jsonb,
    true
)
ON CONFLICT (template_key) DO UPDATE SET
    module = EXCLUDED.module,
    section = EXCLUDED.section,
    category = EXCLUDED.category,
    default_enabled = EXCLUDED.default_enabled,
    sort_order = EXCLUDED.sort_order,
    name = EXCLUDED.name,
    description = EXCLUDED.description,
    in_app_title_template = EXCLUDED.in_app_title_template,
    email_subject_template = EXCLUDED.email_subject_template,
    email_body_template = EXCLUDED.email_body_template,
    available_variables = EXCLUDED.available_variables,
    is_system = EXCLUDED.is_system;


-- Pause active process versions that do not yet have an active signed contract.
UPDATE app.process_versions pv
SET status = 'paused'::app.process_version_status,
    updated_at = NOW()
WHERE pv.status = 'active'::app.process_version_status
  AND NOT EXISTS (
      SELECT 1
      FROM app.process_version_contracts pvc
      WHERE pvc.version_id = pv.id
        AND pvc.status = 'active'
  );

-- Private product and product-line form owners follow the parent owner.
-- Bodies match db/init/05_tables.sql.
CREATE OR REPLACE FUNCTION app.tgr_products_sync_private_form_owner()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.form_id IS NOT NULL THEN
        UPDATE app.work_item_forms
        SET owner_user_id = NEW.owner_user_id,
            updated_at = now()
        WHERE id = NEW.form_id
          AND form_scope = 'product'
          AND owner_user_id IS DISTINCT FROM NEW.owner_user_id;
    END IF;
    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_products_sync_private_form_owner() IS
    'AFTER UPDATE OF owner_user_id, form_id on app.products. Keeps a private product form owner equal to the product owner.';

CREATE OR REPLACE FUNCTION app.tgr_product_lines_sync_private_form_owner()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.default_form_id IS NOT NULL THEN
        UPDATE app.work_item_forms
        SET owner_user_id = NEW.owner_user_id,
            updated_at = now()
        WHERE id = NEW.default_form_id
          AND form_scope = 'product_line'
          AND owner_user_id IS DISTINCT FROM NEW.owner_user_id;
    END IF;
    RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_product_lines_sync_private_form_owner() IS
    'AFTER UPDATE OF owner_user_id, default_form_id on app.product_lines. Keeps a private product-line form owner equal to the product line owner.';

DROP TRIGGER IF EXISTS tgr_products_sync_private_form_owner ON app.products;
CREATE TRIGGER tgr_products_sync_private_form_owner
AFTER UPDATE OF owner_user_id, form_id ON app.products
FOR EACH ROW
WHEN (NEW.form_id IS NOT NULL AND (NEW.owner_user_id IS DISTINCT FROM OLD.owner_user_id OR NEW.form_id IS DISTINCT FROM OLD.form_id))
EXECUTE FUNCTION app.tgr_products_sync_private_form_owner();

DROP TRIGGER IF EXISTS tgr_product_lines_sync_private_form_owner ON app.product_lines;
CREATE TRIGGER tgr_product_lines_sync_private_form_owner
AFTER UPDATE OF owner_user_id, default_form_id ON app.product_lines
FOR EACH ROW
WHEN (NEW.default_form_id IS NOT NULL AND (NEW.owner_user_id IS DISTINCT FROM OLD.owner_user_id OR NEW.default_form_id IS DISTINCT FROM OLD.default_form_id))
EXECUTE FUNCTION app.tgr_product_lines_sync_private_form_owner();

UPDATE app.work_item_forms f
SET owner_user_id = p.owner_user_id,
    updated_at = now()
FROM app.products p
WHERE p.form_id = f.id
  AND f.form_scope = 'product'
  AND f.owner_user_id IS DISTINCT FROM p.owner_user_id;

UPDATE app.work_item_forms f
SET owner_user_id = pl.owner_user_id,
    updated_at = now()
FROM app.product_lines pl
WHERE pl.default_form_id = f.id
  AND f.form_scope = 'product_line'
  AND f.owner_user_id IS DISTINCT FROM pl.owner_user_id;

DO $$
DECLARE
    leftover_perm_count INTEGER;
BEGIN
    -- prevent_system_group_deletion (db/init/05_tables.sql) raises while is_system is true.
    UPDATE app.groups
    SET is_system = false
    WHERE group_name = 'role.adminApp.productsSpecialist';

    -- A frozen token rejects every column change, including ON DELETE SET NULL of assigned_group_id.
    ALTER TABLE app.process_tokens DISABLE TRIGGER tgr_process_tokens_guard_update;
    DELETE FROM app.groups
    WHERE group_name = 'role.adminApp.productsSpecialist';
    ALTER TABLE app.process_tokens ENABLE TRIGGER tgr_process_tokens_guard_update;

    DELETE FROM app.permissions
    WHERE permission_key IN (
        'adminApp:products:read:own',
        'adminApp:products:update:own',
        'adminApp:products:change_owner:own',
        'adminApp:products:manage_form:own'
    );

    IF EXISTS (SELECT 1 FROM app.groups WHERE group_name = 'role.adminApp.productsSpecialist') THEN
        RAISE EXCEPTION 'Products RBAC cleanup failed: role.adminApp.productsSpecialist is still present.';
    END IF;

    SELECT COUNT(*) INTO leftover_perm_count
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:products:read:own',
        'adminApp:products:update:own',
        'adminApp:products:change_owner:own',
        'adminApp:products:manage_form:own'
    );
    IF leftover_perm_count <> 0 THEN
        RAISE EXCEPTION 'Products RBAC cleanup failed: expected 0 adminApp:products:*:own permissions, found %', leftover_perm_count;
    END IF;
END $$;

-- Local price-list analyst assignments. DDL matches db/init/04_enums.sql,
-- db/init/05_tables.sql, and db/init/06_indexes.sql.
DO $$ BEGIN
    CREATE TYPE app.price_list_user_role AS ENUM ('price_analyst');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

COMMENT ON TYPE app.price_list_user_role IS 'Per-price-list user role: price_analyst (can view assigned price list and edit its items without global pricing role groups).';

DO $$ BEGIN
    CREATE TYPE app.price_list_group_role AS ENUM ('price_analyst');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

COMMENT ON TYPE app.price_list_group_role IS 'Per-price-list regular group role: price_analyst (active staff members of active non-system groups can view assigned price list and edit its items).';

CREATE TABLE IF NOT EXISTS app.price_list_users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    price_list_id INTEGER NOT NULL,
    user_id UUID NOT NULL,
    role_type app.price_list_user_role NOT NULL DEFAULT 'price_analyst'::app.price_list_user_role,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_by UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    CONSTRAINT uq_price_list_users_pl_user_role UNIQUE (price_list_id, user_id, role_type),
    CONSTRAINT fk_price_list_users_price_list FOREIGN KEY (price_list_id) REFERENCES app.price_lists_info(price_list_id) ON DELETE CASCADE,
    CONSTRAINT fk_price_list_users_user FOREIGN KEY (user_id) REFERENCES app.users(user_id) ON DELETE CASCADE
);

COMMENT ON TABLE app.price_list_users IS 'Direct user assignments on a price list. Each row grants one local role to one account. Currently the only role is price_analyst.';
COMMENT ON COLUMN app.price_list_users.id IS 'Unique identifier of this assignment.';
COMMENT ON COLUMN app.price_list_users.price_list_id IS 'Price list this assignment belongs to. Deleting the price list removes its user assignments.';
COMMENT ON COLUMN app.price_list_users.user_id IS 'Account assigned to the price list. Deleting the account removes the assignment.';
COMMENT ON COLUMN app.price_list_users.role_type IS 'Local role on this price list. Currently price_analyst: view the assigned price list and edit its items without global pricing role groups.';
COMMENT ON COLUMN app.price_list_users.created_at IS 'When this assignment was created.';
COMMENT ON COLUMN app.price_list_users.created_by IS 'Account that created this assignment. ON DELETE SET NULL.';

CREATE TABLE IF NOT EXISTS app.price_list_groups (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    price_list_id INTEGER NOT NULL,
    group_id UUID NOT NULL,
    role_type app.price_list_group_role NOT NULL DEFAULT 'price_analyst'::app.price_list_group_role,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_by UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    CONSTRAINT uq_price_list_groups_pl_group_role UNIQUE (price_list_id, group_id, role_type),
    CONSTRAINT fk_price_list_groups_price_list FOREIGN KEY (price_list_id) REFERENCES app.price_lists_info(price_list_id) ON DELETE CASCADE,
    CONSTRAINT fk_price_list_groups_group FOREIGN KEY (group_id) REFERENCES app.groups(group_id) ON DELETE CASCADE
);

COMMENT ON TABLE app.price_list_groups IS 'Regular-group assignments on a price list. Each row grants one local role to one group. Currently the only role is price_analyst. Active staff members of active non-system groups inherit the role.';
COMMENT ON COLUMN app.price_list_groups.id IS 'Unique identifier of this assignment.';
COMMENT ON COLUMN app.price_list_groups.price_list_id IS 'Price list this assignment belongs to. Deleting the price list removes its group assignments.';
COMMENT ON COLUMN app.price_list_groups.group_id IS 'Regular group assigned to the price list. Deleting the group removes the assignment.';
COMMENT ON COLUMN app.price_list_groups.role_type IS 'Local role on this price list. Currently price_analyst: active staff members of active non-system groups can view the assigned price list and edit its items.';
COMMENT ON COLUMN app.price_list_groups.created_at IS 'When this assignment was created.';
COMMENT ON COLUMN app.price_list_groups.created_by IS 'Account that created this assignment. ON DELETE SET NULL.';

CREATE INDEX IF NOT EXISTS idx_price_list_users_price_list_id
    ON app.price_list_users USING btree (price_list_id);

CREATE INDEX IF NOT EXISTS idx_price_list_users_user_id
    ON app.price_list_users USING btree (user_id);

CREATE INDEX IF NOT EXISTS idx_price_list_groups_price_list_id
    ON app.price_list_groups USING btree (price_list_id);

CREATE INDEX IF NOT EXISTS idx_price_list_groups_group_id
    ON app.price_list_groups USING btree (group_id);

-- Dictionary consumer read_scope and local dictionary_editor assignments.
-- DDL matches db/init/04_enums.sql, db/init/05_tables.sql, and db/init/06_indexes.sql.
DO $$
DECLARE
    read_scope_existed boolean;
    leftover_acl_count INTEGER;
BEGIN
    SELECT EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'reference_dictionaries'
          AND column_name = 'read_scope'
    ) INTO read_scope_existed;

    ALTER TABLE app.reference_dictionaries
        ADD COLUMN IF NOT EXISTS read_scope VARCHAR(16) NOT NULL DEFAULT 'registered';

    ALTER TABLE app.reference_dictionaries
        DROP CONSTRAINT IF EXISTS chk_reference_dictionaries_read_scope;
    ALTER TABLE app.reference_dictionaries
        ADD CONSTRAINT chk_reference_dictionaries_read_scope
            CHECK (read_scope IN ('registered', 'staff'));

    COMMENT ON COLUMN app.reference_dictionaries.read_scope IS
        'Consumer read audience for dictionary items and options: any active authenticated user (registered) or active staff / dictionary admins and local roles (staff).';

    -- Backfill from existing reference_dictionary read ACL rows before those rows
    -- are deleted. First application always backfills, including dictionaries with
    -- no ACL row. A re-run after the ACL delete leaves already-migrated values
    -- unchanged, so an entity dictionary such as groups stays registered.
    IF (NOT read_scope_existed)
       OR EXISTS (
            SELECT 1
            FROM app.entity_acl
            WHERE entity_type = 'reference_dictionary'
              AND action = 'read'
       ) THEN
        UPDATE app.reference_dictionaries d
        SET read_scope = CASE
            WHEN acl.audience IN ('staff', 'custom') THEN 'staff'
            WHEN acl.audience IN ('registered', 'public') THEN 'registered'
            WHEN d.code = 'organizations' OR d.source_type = 'entity' THEN 'staff'
            ELSE 'registered'
        END
        FROM (
            SELECT d2.dictionary_id, a.audience
            FROM app.reference_dictionaries d2
            LEFT JOIN app.entity_acl a
                ON a.entity_type = 'reference_dictionary'
               AND a.entity_id = d2.dictionary_id
               AND a.action = 'read'
        ) acl
        WHERE d.dictionary_id = acl.dictionary_id;
    END IF;

    -- entity_acl_groups and entity_acl_users reference entity_acl(id) ON DELETE CASCADE.
    -- There is no app.entity_acl_subjects table.
    DELETE FROM app.entity_acl
    WHERE entity_type = 'reference_dictionary';

    SELECT COUNT(*) INTO leftover_acl_count
    FROM app.entity_acl
    WHERE entity_type = 'reference_dictionary';
    IF leftover_acl_count <> 0 THEN
        RAISE EXCEPTION 'Dictionary ACL cleanup failed: expected 0 reference_dictionary ACL rows, found %', leftover_acl_count;
    END IF;
END $$;

DO $$ BEGIN
    CREATE TYPE app.reference_dictionary_user_role AS ENUM ('dictionary_editor');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

COMMENT ON TYPE app.reference_dictionary_user_role IS 'Per-dictionary user role: dictionary_editor (can view assigned static dictionary and edit its items without global dictionary role groups).';

DO $$ BEGIN
    CREATE TYPE app.reference_dictionary_group_role AS ENUM ('dictionary_editor');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

COMMENT ON TYPE app.reference_dictionary_group_role IS 'Per-dictionary regular group role: dictionary_editor (active staff members of active non-system groups can view assigned static dictionary and edit its items).';

CREATE TABLE IF NOT EXISTS app.reference_dictionary_users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    dictionary_id UUID NOT NULL,
    user_id UUID NOT NULL,
    role_type app.reference_dictionary_user_role NOT NULL DEFAULT 'dictionary_editor'::app.reference_dictionary_user_role,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_by UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    CONSTRAINT uq_reference_dictionary_users_dict_user_role UNIQUE (dictionary_id, user_id, role_type),
    CONSTRAINT fk_reference_dictionary_users_dictionary FOREIGN KEY (dictionary_id) REFERENCES app.reference_dictionaries(dictionary_id) ON DELETE CASCADE,
    CONSTRAINT fk_reference_dictionary_users_user FOREIGN KEY (user_id) REFERENCES app.users(user_id) ON DELETE CASCADE
);

COMMENT ON TABLE app.reference_dictionary_users IS 'Direct user assignments on a reference dictionary. Each row grants one local role to one account. Currently the only role is dictionary_editor.';
COMMENT ON COLUMN app.reference_dictionary_users.id IS 'Unique identifier of this assignment.';
COMMENT ON COLUMN app.reference_dictionary_users.dictionary_id IS 'Reference dictionary this assignment belongs to. Deleting the dictionary removes its user assignments.';
COMMENT ON COLUMN app.reference_dictionary_users.user_id IS 'Account assigned to the dictionary. Deleting the account removes the assignment.';
COMMENT ON COLUMN app.reference_dictionary_users.role_type IS 'Local role on this dictionary. Currently dictionary_editor: view the assigned static dictionary and edit its items without global dictionary role groups.';
COMMENT ON COLUMN app.reference_dictionary_users.created_at IS 'When this assignment was created.';
COMMENT ON COLUMN app.reference_dictionary_users.created_by IS 'Account that created this assignment. ON DELETE SET NULL.';

CREATE TABLE IF NOT EXISTS app.reference_dictionary_groups (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    dictionary_id UUID NOT NULL,
    group_id UUID NOT NULL,
    role_type app.reference_dictionary_group_role NOT NULL DEFAULT 'dictionary_editor'::app.reference_dictionary_group_role,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_by UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    CONSTRAINT uq_reference_dictionary_groups_dict_group_role UNIQUE (dictionary_id, group_id, role_type),
    CONSTRAINT fk_reference_dictionary_groups_dictionary FOREIGN KEY (dictionary_id) REFERENCES app.reference_dictionaries(dictionary_id) ON DELETE CASCADE,
    CONSTRAINT fk_reference_dictionary_groups_group FOREIGN KEY (group_id) REFERENCES app.groups(group_id) ON DELETE CASCADE
);

COMMENT ON TABLE app.reference_dictionary_groups IS 'Regular-group assignments on a reference dictionary. Each row grants one local role to one group. Currently the only role is dictionary_editor. Active staff members of active non-system groups inherit the role.';
COMMENT ON COLUMN app.reference_dictionary_groups.id IS 'Unique identifier of this assignment.';
COMMENT ON COLUMN app.reference_dictionary_groups.dictionary_id IS 'Reference dictionary this assignment belongs to. Deleting the dictionary removes its group assignments.';
COMMENT ON COLUMN app.reference_dictionary_groups.group_id IS 'Regular group assigned to the dictionary. Deleting the group removes the assignment.';
COMMENT ON COLUMN app.reference_dictionary_groups.role_type IS 'Local role on this dictionary. Currently dictionary_editor: active staff members of active non-system groups can view the assigned static dictionary and edit its items.';
COMMENT ON COLUMN app.reference_dictionary_groups.created_at IS 'When this assignment was created.';
COMMENT ON COLUMN app.reference_dictionary_groups.created_by IS 'Account that created this assignment. ON DELETE SET NULL.';

CREATE INDEX IF NOT EXISTS idx_reference_dictionary_users_dictionary_id
    ON app.reference_dictionary_users USING btree (dictionary_id);

CREATE INDEX IF NOT EXISTS idx_reference_dictionary_users_user_id
    ON app.reference_dictionary_users USING btree (user_id);

CREATE INDEX IF NOT EXISTS idx_reference_dictionary_groups_dictionary_id
    ON app.reference_dictionary_groups USING btree (dictionary_id);

CREATE INDEX IF NOT EXISTS idx_reference_dictionary_groups_group_id
    ON app.reference_dictionary_groups USING btree (group_id);

DO $$
DECLARE
    leftover_perm_count INTEGER;
    leftover_grant_count INTEGER;
BEGIN
    -- app.group_permissions.permission_key REFERENCES app.permissions(permission_key) ON DELETE CASCADE.
    DELETE FROM app.permissions
    WHERE permission_key IN (
        'reference:dictionaries:read:own',
        'reference:dictionaries:update:own',
        'reference:dictionaries:manage_acl:all'
    );

    SELECT COUNT(*) INTO leftover_perm_count
    FROM app.permissions
    WHERE permission_key IN (
        'reference:dictionaries:read:own',
        'reference:dictionaries:update:own',
        'reference:dictionaries:manage_acl:all'
    );
    IF leftover_perm_count <> 0 THEN
        RAISE EXCEPTION 'Dictionary RBAC cleanup failed: expected 0 obsolete dictionary permissions, found %', leftover_perm_count;
    END IF;

    SELECT COUNT(*) INTO leftover_grant_count
    FROM app.group_permissions
    WHERE permission_key IN (
        'reference:dictionaries:read:own',
        'reference:dictionaries:update:own',
        'reference:dictionaries:manage_acl:all'
    );
    IF leftover_grant_count <> 0 THEN
        RAISE EXCEPTION 'Dictionary RBAC cleanup failed: expected 0 obsolete dictionary permission grants, found %', leftover_grant_count;
    END IF;
END $$;

UPDATE app.groups
SET group_description = 'Dictionaries Administrators with full access to reference dictionaries'
WHERE group_name = 'role.reference.dictionariesAdmin';

-- Processes admin RBAC. granted_by is the seeded admin principal.
DO $$
DECLARE
    sys_user_id UUID;
    processes_admin_group_id UUID;
    processes_auditor_group_id UUID;
    sysadmins_group_id UUID;
    perm_count INTEGER;
    admin_grant_count INTEGER;
    auditor_grant_count INTEGER;
    auditor_write_grant_count INTEGER;
    sysadmins_grant_count INTEGER;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'processes RBAC migration failed: admin user is missing.';
    END IF;

    INSERT INTO app.permissions (permission_key, module, description) VALUES
        ('adminApp:processes:read:all', 'adminApp', 'Read all processes, versions, contracts, and instances'),
        ('adminApp:processes:create:all', 'adminApp', 'Create new processes'),
        ('adminApp:processes:update:all', 'adminApp', 'Update processes, drafts, lifecycle transitions, pending contract withdrawal, and runtime instance control'),
        ('adminApp:processes:delete:all', 'adminApp', 'Delete processes and process instances'),
        ('adminApp:processes:change_owner:all', 'adminApp', 'Change owner for all processes')
    ON CONFLICT (permission_key) DO NOTHING;

    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.processesAdmin', 'Role Processes Administrators', true, sys_user_id, sys_user_id, 'Processes Administrators with full access to process definitions, versions, contracts, ownership, and runtime instance control', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.processesAuditor', 'Role Processes Auditors', true, sys_user_id, sys_user_id, 'Processes Auditors (read-only access to process definitions, versions, contracts, and runtime instances)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description;

    SELECT group_id INTO processes_admin_group_id FROM app.groups WHERE group_name = 'role.adminApp.processesAdmin' LIMIT 1;
    SELECT group_id INTO processes_auditor_group_id FROM app.groups WHERE group_name = 'role.adminApp.processesAuditor' LIMIT 1;
    SELECT group_id INTO sysadmins_group_id FROM app.groups WHERE group_name = 'sysadmins' LIMIT 1;
    IF processes_admin_group_id IS NULL OR processes_auditor_group_id IS NULL OR sysadmins_group_id IS NULL THEN
        RAISE EXCEPTION 'processes RBAC migration failed: a required group is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT processes_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:processes:read:all',
        'adminApp:processes:create:all',
        'adminApp:processes:update:all',
        'adminApp:processes:delete:all',
        'adminApp:processes:change_owner:all'
    )
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT processes_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:processes:read:all'
    )
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT sysadmins_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:processes:read:all',
        'adminApp:processes:create:all',
        'adminApp:processes:update:all',
        'adminApp:processes:delete:all',
        'adminApp:processes:change_owner:all'
    )
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO perm_count
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:processes:read:all',
        'adminApp:processes:create:all',
        'adminApp:processes:update:all',
        'adminApp:processes:delete:all',
        'adminApp:processes:change_owner:all'
    );
    IF perm_count <> 5 THEN
        RAISE EXCEPTION 'processes RBAC migration failed: expected 5 adminApp:processes:*:all permissions, found %', perm_count;
    END IF;

    SELECT COUNT(*) INTO admin_grant_count
    FROM app.group_permissions
    WHERE group_id = processes_admin_group_id
      AND permission_key IN (
          'adminApp:module:access',
          'adminApp:processes:read:all',
          'adminApp:processes:create:all',
          'adminApp:processes:update:all',
          'adminApp:processes:delete:all',
          'adminApp:processes:change_owner:all'
      );
    IF admin_grant_count <> 6 THEN
        RAISE EXCEPTION 'processes RBAC migration failed: expected 6 grants on role.adminApp.processesAdmin, found %', admin_grant_count;
    END IF;

    SELECT COUNT(*) INTO auditor_grant_count
    FROM app.group_permissions
    WHERE group_id = processes_auditor_group_id
      AND permission_key IN (
          'adminApp:module:access',
          'adminApp:processes:read:all'
      );
    IF auditor_grant_count <> 2 THEN
        RAISE EXCEPTION 'processes RBAC migration failed: expected 2 grants on role.adminApp.processesAuditor, found %', auditor_grant_count;
    END IF;

    SELECT COUNT(*) INTO auditor_write_grant_count
    FROM app.group_permissions
    WHERE group_id = processes_auditor_group_id
      AND permission_key IN (
          'adminApp:processes:create:all',
          'adminApp:processes:update:all',
          'adminApp:processes:delete:all',
          'adminApp:processes:change_owner:all'
      );
    IF auditor_write_grant_count <> 0 THEN
        RAISE EXCEPTION 'processes RBAC migration failed: expected 0 write grants on role.adminApp.processesAuditor, found %', auditor_write_grant_count;
    END IF;

    SELECT COUNT(*) INTO sysadmins_grant_count
    FROM app.group_permissions
    WHERE group_id = sysadmins_group_id
      AND permission_key IN (
          'adminApp:processes:read:all',
          'adminApp:processes:create:all',
          'adminApp:processes:update:all',
          'adminApp:processes:delete:all',
          'adminApp:processes:change_owner:all'
      );
    IF sysadmins_grant_count <> 5 THEN
        RAISE EXCEPTION 'processes RBAC migration failed: expected 5 adminApp:processes:*:all grants on sysadmins, found %', sysadmins_grant_count;
    END IF;
END $$;

-- Local process role assignments. DDL matches db/init/04_enums.sql,
-- db/init/05_tables.sql, and db/init/06_indexes.sql.
DO $$ BEGIN
    CREATE TYPE app.process_user_role AS ENUM ('designer', 'operator', 'viewer');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

COMMENT ON TYPE app.process_user_role IS 'Per-process user role: designer (draft editing and read-only instances), operator (runtime instance operations without draft editing), or viewer (read-only design-time access without instances).';

DO $$ BEGIN
    CREATE TYPE app.process_group_role AS ENUM ('designer', 'operator', 'viewer');
EXCEPTION
    WHEN duplicate_object THEN null;
END $$;

COMMENT ON TYPE app.process_group_role IS 'Per-process regular group role: designer, operator, or viewer. Active staff members of active non-system groups inherit the role.';

CREATE TABLE IF NOT EXISTS app.process_users (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    process_id UUID NOT NULL,
    user_id UUID NOT NULL,
    role_type app.process_user_role NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_by UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    CONSTRAINT uq_process_users_process_user_role UNIQUE (process_id, user_id, role_type),
    CONSTRAINT fk_process_users_process FOREIGN KEY (process_id) REFERENCES app.processes(id) ON DELETE CASCADE,
    CONSTRAINT fk_process_users_user FOREIGN KEY (user_id) REFERENCES app.users(user_id) ON DELETE CASCADE
);

COMMENT ON TABLE app.process_users IS 'Direct user role assignments on a process. Each row grants one local role (designer, operator, or viewer) to one active staff account. Does not affect app.user_owns_staff_entities.';
COMMENT ON COLUMN app.process_users.id IS 'Unique identifier of this assignment.';
COMMENT ON COLUMN app.process_users.process_id IS 'Process this assignment belongs to. Deleting the process removes its user assignments.';
COMMENT ON COLUMN app.process_users.user_id IS 'Account assigned to the process. Deleting the account removes the assignment.';
COMMENT ON COLUMN app.process_users.role_type IS 'Local role on this process: designer, operator, or viewer.';
COMMENT ON COLUMN app.process_users.created_at IS 'When this assignment was created.';
COMMENT ON COLUMN app.process_users.created_by IS 'Account that created this assignment. ON DELETE SET NULL.';

CREATE TABLE IF NOT EXISTS app.process_groups (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    process_id UUID NOT NULL,
    group_id UUID NOT NULL,
    role_type app.process_group_role NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    created_by UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    CONSTRAINT uq_process_groups_process_group_role UNIQUE (process_id, group_id, role_type),
    CONSTRAINT fk_process_groups_process FOREIGN KEY (process_id) REFERENCES app.processes(id) ON DELETE CASCADE,
    CONSTRAINT fk_process_groups_group FOREIGN KEY (group_id) REFERENCES app.groups(group_id) ON DELETE CASCADE
);

COMMENT ON TABLE app.process_groups IS 'Regular-group role assignments on a process. Each row grants one local role (designer, operator, or viewer) to one active non-system group. Active staff members of the group inherit the role.';
COMMENT ON COLUMN app.process_groups.id IS 'Unique identifier of this assignment.';
COMMENT ON COLUMN app.process_groups.process_id IS 'Process this assignment belongs to. Deleting the process removes its group assignments.';
COMMENT ON COLUMN app.process_groups.group_id IS 'Regular group assigned to the process. Deleting the group removes the assignment.';
COMMENT ON COLUMN app.process_groups.role_type IS 'Local role on this process: designer, operator, or viewer.';
COMMENT ON COLUMN app.process_groups.created_at IS 'When this assignment was created.';
COMMENT ON COLUMN app.process_groups.created_by IS 'Account that created this assignment. ON DELETE SET NULL.';

CREATE INDEX IF NOT EXISTS idx_process_users_process_id
    ON app.process_users USING btree (process_id);

CREATE INDEX IF NOT EXISTS idx_process_users_user_id
    ON app.process_users USING btree (user_id);

CREATE INDEX IF NOT EXISTS idx_process_groups_process_id
    ON app.process_groups USING btree (process_id);

CREATE INDEX IF NOT EXISTS idx_process_groups_group_id
    ON app.process_groups USING btree (group_id);

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.29.19',
        'Adds required staff owners on organizations, products, and product lines; hardens dictionary, catalog section, and price list owners; enforces the staff-owner invariant on 10 admin/platform tables; allows staff bots as owners of regular groups; moves product and product-line ownership off the user-role junction tables; seeds change-owner permissions, organizations.organization.owner_changed, and organizations.organization.change_owner; adds process execution contracts, pending_approval, process.contract events, and process.contract notification templates; pauses active process versions that have no active contract; syncs private product and product-line form owners to the parent owner; removes role.adminApp.productsSpecialist and adminApp:products:*:own; adds local price_list_users and price_list_groups assignments with the price_analyst role; adds reference dictionary read_scope and local reference_dictionary_users and reference_dictionary_groups assignments with the dictionary_editor role; removes reference_dictionary ACL rows and reference:dictionaries:read:own, update:own, and manage_acl:all; seeds role.adminApp.processesAdmin, role.adminApp.processesAuditor, and adminApp:processes:*:all; adds local process_users and process_groups assignments with the designer, operator, and viewer roles.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.29.19', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
