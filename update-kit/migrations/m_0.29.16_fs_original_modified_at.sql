-- Version: 0.29.16
-- Description: Adds nullable app.fs.original_modified_at (client file modification time at upload-request; existing rows stay NULL), product dynamic-form columns, checks, foreign keys, indexes, unified adminApp:* permissions and role.adminApp.* role groups, app.work_item_forms.form_scope with scope checks, uq_work_item_forms_single_global_product, permission system:work_data:purge granted only to sysadmins, and the one-row watermark table app.work_data_purge.
-- Backend file: m_0.29.16_fs_original_modified_at.sql
--
-- Changes in v0.29.16:
-- - Adds app.fs.original_modified_at TIMESTAMPTZ NULL as the last column, after source_file_id, with the same column comment as db/init/05_tables.sql.
-- - Existing rows stay NULL. The column is not a creation date.
-- - Adds uq_work_item_form_versions_form_id_id UNIQUE (form_id, id) on app.work_item_form_versions.
-- - Appends app.products.form_id, form_version_id, and answers after updated_at, with chk_products_form_pair, chk_products_answers_object, chk_products_answers_empty_without_form, the same column comments as db/init/05_tables.sql, fk_products_form_id, fk_products_form_version_id, idx_products_form_id, and idx_products_form_version_id.
-- - Appends app.product_lines.default_form_mode and default_form_id after updated_at, with chk_product_lines_default_form_mode, chk_product_lines_default_form_pair, the same column comments as db/init/05_tables.sql, fk_product_lines_default_form_id, and idx_product_lines_default_form_id.
-- - Seeds 37 adminApp:* permissions, replacing adminCatalog, adminProducts, and adminServices. Drops unused adminProducts:items:delete:own. Seeds adminApp:products:manage_form:all and adminApp:products:manage_form:own.
-- - Renames role.adminCatalog.*, role.adminProducts.*, and role.adminServices.* to role.adminApp.* in place, preserving group_id and memberships. Seeds role.adminApp.formsAdmin and role.adminApp.formsAuditor. On the first upgrade, copies active members from servicesAdmin into formsAdmin and from servicesAuditor into formsAuditor. Maps legacy keys on custom groups, grants all 37 keys to sysadmins, reconciles the 11 role.adminApp.* grant sets, restores referencePricing:settings:access on role.referencePricing.auditor and adminOrg:settings:access on role.adminOrg.auditor, removes leaked cross-module settings:access grants, and deletes the legacy permission rows.
-- - Appends app.work_item_forms.form_scope VARCHAR(16) NOT NULL DEFAULT 'global' as the last column, after region_id, with chk_work_item_forms_scope, chk_work_item_forms_scope_kind, the same column comment as db/init/05_tables.sql, and uq_work_item_forms_single_global_product.
-- - Seeds permission system:work_data:purge (module system) and grants it only to sysadmins. Asserts that exactly one group holds the permission and that group is sysadmins.
-- - Creates app.work_data_purge with the same column order, constraint, comments, and singleton seed row as db/init/05_tables.sql.
-- - Sets app.instance.schema_version to 0.29.16.
--
-- Destructive-affects: ROWS app.permissions (module IN ('adminCatalog', 'adminProducts', 'adminServices')); ROWS app.groups (role.adminCatalog.*, role.adminProducts.*, role.adminServices.* renamed to role.adminApp.*)
-- Destructive-data-loss: removes unused adminProducts:items:delete:own permission and leaked cross-module settings:access grants; replaces legacy adminCatalog/adminProducts/adminServices keys with adminApp:* and renames the 9 system role groups in place preserving group_id and group memberships

BEGIN;

ALTER TABLE app.fs ADD COLUMN IF NOT EXISTS original_modified_at TIMESTAMPTZ;

COMMENT ON COLUMN app.fs.original_modified_at IS
    'Client file modification time captured at upload-request from the browser File.lastModified. NULL when the client omits it, sends null, or sends the zero time. Not a creation date. Server-side ingest leaves it NULL. Logical clones copy the source value.';

-- Composite foreign keys from app.products need a unique key on (form_id, id).
-- id is already the primary key; this extra unique constraint is the FK target.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'uq_work_item_form_versions_form_id_id'
          AND conrelid = 'app.work_item_form_versions'::regclass
    ) THEN
        ALTER TABLE app.work_item_form_versions
            ADD CONSTRAINT uq_work_item_form_versions_form_id_id
            UNIQUE (form_id, id);
    END IF;
END $$;

-- Last column on app.work_item_forms, so attnum matches db/init/05_tables.sql.
-- Existing rows become global. Non-global scopes are valid only for product forms.
ALTER TABLE app.work_item_forms ADD COLUMN IF NOT EXISTS form_scope VARCHAR(16) NOT NULL DEFAULT 'global';

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_work_item_forms_scope'
          AND conrelid = 'app.work_item_forms'::regclass
    ) THEN
        ALTER TABLE app.work_item_forms
            ADD CONSTRAINT chk_work_item_forms_scope
            CHECK (form_scope IN ('global', 'product_line', 'product'));
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_work_item_forms_scope_kind'
          AND conrelid = 'app.work_item_forms'::regclass
    ) THEN
        ALTER TABLE app.work_item_forms
            ADD CONSTRAINT chk_work_item_forms_scope_kind
            CHECK (form_scope = 'global' OR work_item_kind = 'product');
    END IF;
END $$;

COMMENT ON COLUMN app.work_item_forms.form_scope IS 'Ownership scope of the form: global (managed in the Forms library), product_line (private custom-attributes form owned by a product line), or product (private local custom-attributes form owned by one product). Non-global scopes apply only to work_item_kind = ''product''.';

-- At most one global product form per installation.
CREATE UNIQUE INDEX IF NOT EXISTS uq_work_item_forms_single_global_product
    ON app.work_item_forms (work_item_kind)
    WHERE (work_item_kind = 'product' AND form_scope = 'global');

-- Last columns, in ADD COLUMN order, so attnum matches db/init/05_tables.sql.
-- Existing products stay unbound: both form ids NULL and answers {}.
ALTER TABLE app.products ADD COLUMN IF NOT EXISTS form_id UUID;
ALTER TABLE app.products ADD COLUMN IF NOT EXISTS form_version_id UUID;
ALTER TABLE app.products ADD COLUMN IF NOT EXISTS answers JSONB NOT NULL DEFAULT '{}'::jsonb;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_products_form_pair'
          AND conrelid = 'app.products'::regclass
    ) THEN
        ALTER TABLE app.products
            ADD CONSTRAINT chk_products_form_pair
            CHECK ((form_id IS NULL AND form_version_id IS NULL) OR (form_id IS NOT NULL AND form_version_id IS NOT NULL));
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_products_answers_object'
          AND conrelid = 'app.products'::regclass
    ) THEN
        ALTER TABLE app.products
            ADD CONSTRAINT chk_products_answers_object
            CHECK (jsonb_typeof(answers) = 'object');
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_products_answers_empty_without_form'
          AND conrelid = 'app.products'::regclass
    ) THEN
        ALTER TABLE app.products
            ADD CONSTRAINT chk_products_answers_empty_without_form
            CHECK (form_version_id IS NOT NULL OR answers = '{}'::jsonb);
    END IF;
END $$;

COMMENT ON COLUMN app.products.form_id IS 'Reusable work item form assigned to this product. NULL when the product has no custom form. One form may be shared by one, several, or all products. ON DELETE RESTRICT prevents deleting a form still referenced by a product.';
COMMENT ON COLUMN app.products.form_version_id IS 'Pinned work item form version used to render and validate this product. Set together with form_id, and it must be a version of that form. NULL when the product has no custom form. ON DELETE RESTRICT prevents deleting a form version still referenced by a product.';
COMMENT ON COLUMN app.products.answers IS 'Custom product form answers as {fieldKey: value}. Must be a JSON object. Empty object when form_version_id is NULL. Validated against the pinned form_version_id.';

-- Deferred FK: app.products is created earlier than app.work_item_forms.
-- RESTRICT prevents deleting a form still referenced by a product.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fk_products_form_id'
          AND conrelid = 'app.products'::regclass
    ) THEN
        ALTER TABLE app.products
            ADD CONSTRAINT fk_products_form_id
            FOREIGN KEY (form_id)
            REFERENCES app.work_item_forms(id) ON DELETE RESTRICT;
    END IF;
END $$;

-- Deferred FK: app.products.form_version_id must be a version of app.products.form_id.
-- Requires uq_work_item_form_versions_form_id_id. RESTRICT prevents deleting a
-- form version still referenced by a product.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fk_products_form_version_id'
          AND conrelid = 'app.products'::regclass
    ) THEN
        ALTER TABLE app.products
            ADD CONSTRAINT fk_products_form_version_id
            FOREIGN KEY (form_id, form_version_id)
            REFERENCES app.work_item_form_versions(form_id, id) ON DELETE RESTRICT;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_products_form_id ON app.products USING btree (form_id) WHERE (form_id IS NOT NULL);
CREATE INDEX IF NOT EXISTS idx_products_form_version_id ON app.products USING btree (form_version_id) WHERE (form_version_id IS NOT NULL);

-- Last columns, in ADD COLUMN order, so attnum matches db/init/05_tables.sql.
-- Existing product lines inherit the global default and store no form id.
ALTER TABLE app.product_lines ADD COLUMN IF NOT EXISTS default_form_mode VARCHAR(16) NOT NULL DEFAULT 'inherit';
ALTER TABLE app.product_lines ADD COLUMN IF NOT EXISTS default_form_id UUID;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_product_lines_default_form_mode'
          AND conrelid = 'app.product_lines'::regclass
    ) THEN
        ALTER TABLE app.product_lines
            ADD CONSTRAINT chk_product_lines_default_form_mode
            CHECK (default_form_mode IN ('inherit', 'none', 'form'));
    END IF;
END $$;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_product_lines_default_form_pair'
          AND conrelid = 'app.product_lines'::regclass
    ) THEN
        ALTER TABLE app.product_lines
            ADD CONSTRAINT chk_product_lines_default_form_pair
            CHECK ((default_form_mode = 'form' AND default_form_id IS NOT NULL) OR (default_form_mode IN ('inherit', 'none') AND default_form_id IS NULL));
    END IF;
END $$;

COMMENT ON COLUMN app.product_lines.default_form_mode IS 'How this product line chooses the default product form for new products: inherit (the global default), none (no default form), or form (default_form_id).';
COMMENT ON COLUMN app.product_lines.default_form_id IS 'Work item form used as the product line default when default_form_mode is form. NULL when the mode is inherit or none. ON DELETE RESTRICT prevents deleting a form still referenced as a product line default.';

-- Deferred FK: app.product_lines is created earlier than app.work_item_forms.
-- RESTRICT prevents deleting a form still used as a product line default.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fk_product_lines_default_form_id'
          AND conrelid = 'app.product_lines'::regclass
    ) THEN
        ALTER TABLE app.product_lines
            ADD CONSTRAINT fk_product_lines_default_form_id
            FOREIGN KEY (default_form_id)
            REFERENCES app.work_item_forms(id) ON DELETE RESTRICT;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_product_lines_default_form_id ON app.product_lines USING btree (default_form_id) WHERE (default_form_id IS NOT NULL);

-- Unify App Management RBAC onto adminApp:* and role.adminApp.*.
-- ON CONFLICT refreshes module and description. Custom-group mapping runs
-- before the legacy permission DELETE so ON DELETE CASCADE does not drop
-- the source grants first. granted_by is the seeded admin principal
-- (app.users.username = 'admin'), the same row 09_authorization.sql records.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminApp:module:access', 'adminApp', 'Access to App Management module'),
    ('adminApp:catalog_sections:read:all', 'adminApp', 'Read all catalog sections'),
    ('adminApp:catalog_sections:create:all', 'adminApp', 'Create catalog sections'),
    ('adminApp:catalog_sections:update:all', 'adminApp', 'Update all catalog sections'),
    ('adminApp:catalog_sections:delete:all', 'adminApp', 'Delete all catalog sections'),
    ('adminApp:catalog_sections:manage_acl:all', 'adminApp', 'Manage access control (visibility) for all catalog sections'),
    ('adminApp:products:read:all', 'adminApp', 'Read all products and product lines'),
    ('adminApp:products:read:own', 'adminApp', 'Read own products and product lines'),
    ('adminApp:products:create:all', 'adminApp', 'Create new products and product lines'),
    ('adminApp:products:update:all', 'adminApp', 'Update all products and product lines'),
    ('adminApp:products:update:own', 'adminApp', 'Update own products and product lines'),
    ('adminApp:products:delete:all', 'adminApp', 'Delete all products and product lines'),
    ('adminApp:products:change_owner:all', 'adminApp', 'Change owner for all products and product lines'),
    ('adminApp:products:change_owner:own', 'adminApp', 'Change owner for own products and product lines'),
    ('adminApp:products:import:all', 'adminApp', 'Bulk import products from Excel'),
    ('adminApp:products:manage_form:all', 'adminApp', 'Assign, switch, detach, and migrate custom forms on all products and product lines'),
    ('adminApp:products:manage_form:own', 'adminApp', 'Assign, switch, detach, and migrate custom forms on own products and product lines'),
    ('adminApp:services:read:all', 'adminApp', 'Read all catalog services'),
    ('adminApp:services:create:all', 'adminApp', 'Create new catalog services'),
    ('adminApp:services:update:all', 'adminApp', 'Update all catalog services'),
    ('adminApp:services:delete:all', 'adminApp', 'Delete all catalog services'),
    ('adminApp:forms:read:all', 'adminApp', 'Read all work item forms'),
    ('adminApp:forms:create:all', 'adminApp', 'Create new work item forms'),
    ('adminApp:forms:update:all', 'adminApp', 'Update, publish, and bind work item forms'),
    ('adminApp:forms:delete:all', 'adminApp', 'Delete work item forms'),
    ('adminApp:settings:catalog:access', 'adminApp', 'Access to view Catalog settings tab in App Management'),
    ('adminApp:settings:catalog:read:all', 'adminApp', 'Read catalog settings (all)'),
    ('adminApp:settings:catalog:update:all', 'adminApp', 'Update catalog settings (all)'),
    ('adminApp:settings:products:access', 'adminApp', 'Access to view Products settings tab in App Management'),
    ('adminApp:settings:products:read:all', 'adminApp', 'Read product settings (all)'),
    ('adminApp:settings:products:update:all', 'adminApp', 'Update product settings (all)'),
    ('adminApp:settings:services:access', 'adminApp', 'Access to view Services and Practices settings tabs in App Management'),
    ('adminApp:settings:services:read:all', 'adminApp', 'Read service and practice settings (all)'),
    ('adminApp:settings:services:update:all', 'adminApp', 'Update service and practice settings (all)'),
    ('adminApp:settings:forms:access', 'adminApp', 'Access to view Forms settings in App Management'),
    ('adminApp:settings:forms:read:all', 'adminApp', 'Read forms settings (all)'),
    ('adminApp:settings:forms:update:all', 'adminApp', 'Update forms settings (all)')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

DO $$
DECLARE
    sys_user_id UUID;
    services_admin_existed BOOLEAN;
    services_auditor_existed BOOLEAN;
    catalog_admin_group_id UUID;
    catalog_editor_group_id UUID;
    catalog_auditor_group_id UUID;
    products_admin_group_id UUID;
    products_editor_group_id UUID;
    products_specialist_group_id UUID;
    products_auditor_group_id UUID;
    services_admin_group_id UUID;
    services_auditor_group_id UUID;
    forms_admin_group_id UUID;
    forms_auditor_group_id UUID;
    admin_app_perm_count INTEGER;
    leftover_perm_count INTEGER;
    leftover_group_count INTEGER;
    granted_count INTEGER;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: admin user is missing.';
    END IF;

    -- Detect legacy services groups before renaming so the forms member
    -- backfill runs only on the first upgrade.
    SELECT EXISTS (
        SELECT 1 FROM app.groups WHERE group_name = 'role.adminServices.admin'
    ) INTO services_admin_existed;
    SELECT EXISTS (
        SELECT 1 FROM app.groups WHERE group_name = 'role.adminServices.auditor'
    ) INTO services_auditor_existed;

    -- Preserve group_id and memberships when only the old name exists.
    UPDATE app.groups
    SET group_name = 'role.adminApp.catalogAdmin',
        display_name = 'Role Catalog Administrators',
        group_description = 'Catalog Administrators with full access to catalog sections and catalog settings'
    WHERE group_name = 'role.adminCatalog.admin'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.adminApp.catalogAdmin'
      );
    UPDATE app.groups
    SET group_name = 'role.adminApp.catalogEditor',
        display_name = 'Role Catalog Editors',
        group_description = 'Catalog Editors (catalog sections management, no settings)'
    WHERE group_name = 'role.adminCatalog.editor'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.adminApp.catalogEditor'
      );
    UPDATE app.groups
    SET group_name = 'role.adminApp.catalogAuditor',
        display_name = 'Role Catalog Auditors',
        group_description = 'Catalog Auditors (read-only access to catalog sections and catalog settings)'
    WHERE group_name = 'role.adminCatalog.auditor'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.adminApp.catalogAuditor'
      );
    UPDATE app.groups
    SET group_name = 'role.adminApp.productsAdmin',
        display_name = 'Role Product Administrators',
        group_description = 'Product Administrators with full access to products, product lines, and product settings'
    WHERE group_name = 'role.adminProducts.admin'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.adminApp.productsAdmin'
      );
    UPDATE app.groups
    SET group_name = 'role.adminApp.productsEditor',
        display_name = 'Role Product Editors',
        group_description = 'Product Editors (create, update, import, and manage forms on all products and product lines; no delete or settings)'
    WHERE group_name = 'role.adminProducts.editor'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.adminApp.productsEditor'
      );
    UPDATE app.groups
    SET group_name = 'role.adminApp.productsSpecialist',
        display_name = 'Role Product Specialists',
        group_description = 'Product Specialists (create products and manage own products and product lines)'
    WHERE group_name = 'role.adminProducts.specialist'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.adminApp.productsSpecialist'
      );
    UPDATE app.groups
    SET group_name = 'role.adminApp.productsAuditor',
        display_name = 'Role Product Auditors',
        group_description = 'Product Auditors (read-only access to products, product lines, and product settings)'
    WHERE group_name = 'role.adminProducts.auditor'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.adminApp.productsAuditor'
      );
    UPDATE app.groups
    SET group_name = 'role.adminApp.servicesAdmin',
        display_name = 'Role Services Administrators',
        group_description = 'Services Administrators with full design-time access to catalog services and service and practice settings'
    WHERE group_name = 'role.adminServices.admin'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.adminApp.servicesAdmin'
      );
    UPDATE app.groups
    SET group_name = 'role.adminApp.servicesAuditor',
        display_name = 'Role Services Auditors',
        group_description = 'Services Auditors (read-only design-time access to catalog services and service and practice settings)'
    WHERE group_name = 'role.adminServices.auditor'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.adminApp.servicesAuditor'
      );

    -- Create a missing canonical row, or refresh display name, description,
    -- and the member cap when the new name already exists.
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.catalogAdmin', 'Role Catalog Administrators', true, sys_user_id, sys_user_id, 'Catalog Administrators with full access to catalog sections and catalog settings', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.catalogEditor', 'Role Catalog Editors', true, sys_user_id, sys_user_id, 'Catalog Editors (catalog sections management, no settings)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.catalogAuditor', 'Role Catalog Auditors', true, sys_user_id, sys_user_id, 'Catalog Auditors (read-only access to catalog sections and catalog settings)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.productsAdmin', 'Role Product Administrators', true, sys_user_id, sys_user_id, 'Product Administrators with full access to products, product lines, and product settings', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.productsEditor', 'Role Product Editors', true, sys_user_id, sys_user_id, 'Product Editors (create, update, import, and manage forms on all products and product lines; no delete or settings)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.productsSpecialist', 'Role Product Specialists', true, sys_user_id, sys_user_id, 'Product Specialists (create products and manage own products and product lines)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.productsAuditor', 'Role Product Auditors', true, sys_user_id, sys_user_id, 'Product Auditors (read-only access to products, product lines, and product settings)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.servicesAdmin', 'Role Services Administrators', true, sys_user_id, sys_user_id, 'Services Administrators with full design-time access to catalog services and service and practice settings', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.servicesAuditor', 'Role Services Auditors', true, sys_user_id, sys_user_id, 'Services Auditors (read-only design-time access to catalog services and service and practice settings)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.formsAdmin', 'Role Forms Administrators', true, sys_user_id, sys_user_id, 'Forms Administrators with full access to dynamic work item forms and forms settings', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.adminApp.formsAuditor', 'Role Forms Auditors', true, sys_user_id, sys_user_id, 'Forms Auditors (read-only access to dynamic work item forms and forms settings)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;

    SELECT group_id INTO catalog_admin_group_id FROM app.groups WHERE group_name = 'role.adminApp.catalogAdmin' LIMIT 1;
    SELECT group_id INTO catalog_editor_group_id FROM app.groups WHERE group_name = 'role.adminApp.catalogEditor' LIMIT 1;
    SELECT group_id INTO catalog_auditor_group_id FROM app.groups WHERE group_name = 'role.adminApp.catalogAuditor' LIMIT 1;
    SELECT group_id INTO products_admin_group_id FROM app.groups WHERE group_name = 'role.adminApp.productsAdmin' LIMIT 1;
    SELECT group_id INTO products_editor_group_id FROM app.groups WHERE group_name = 'role.adminApp.productsEditor' LIMIT 1;
    SELECT group_id INTO products_specialist_group_id FROM app.groups WHERE group_name = 'role.adminApp.productsSpecialist' LIMIT 1;
    SELECT group_id INTO products_auditor_group_id FROM app.groups WHERE group_name = 'role.adminApp.productsAuditor' LIMIT 1;
    SELECT group_id INTO services_admin_group_id FROM app.groups WHERE group_name = 'role.adminApp.servicesAdmin' LIMIT 1;
    SELECT group_id INTO services_auditor_group_id FROM app.groups WHERE group_name = 'role.adminApp.servicesAuditor' LIMIT 1;
    SELECT group_id INTO forms_admin_group_id FROM app.groups WHERE group_name = 'role.adminApp.formsAdmin' LIMIT 1;
    SELECT group_id INTO forms_auditor_group_id FROM app.groups WHERE group_name = 'role.adminApp.formsAuditor' LIMIT 1;

    IF catalog_admin_group_id IS NULL
       OR catalog_editor_group_id IS NULL
       OR catalog_auditor_group_id IS NULL
       OR products_admin_group_id IS NULL
       OR products_editor_group_id IS NULL
       OR products_specialist_group_id IS NULL
       OR products_auditor_group_id IS NULL
       OR services_admin_group_id IS NULL
       OR services_auditor_group_id IS NULL
       OR forms_admin_group_id IS NULL
       OR forms_auditor_group_id IS NULL THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: a role.adminApp group is missing.';
    END IF;

    -- One-shot upgrade: former services administrators and auditors also
    -- managed work-item forms, so copy their active members into the new
    -- forms groups. Re-runs skip this because the legacy names are gone.
    IF services_admin_existed THEN
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT forms_admin_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = services_admin_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
    END IF;
    IF services_auditor_existed THEN
        INSERT INTO app.group_members (group_id, user_id, added_by, is_active)
        SELECT forms_auditor_group_id, gm.user_id, sys_user_id, true
        FROM app.group_members AS gm
        WHERE gm.group_id = services_auditor_group_id
          AND gm.is_active = true
        ON CONFLICT (group_id, user_id, is_active) DO NOTHING;
    END IF;

    -- Map legacy keys on custom groups. adminServices item and settings
    -- keys become both services and forms keys so those groups keep working.
    -- adminProducts:items:delete:own is unused and is not mapped.
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT DISTINCT g.group_id, mapped.new_key, sys_user_id
    FROM app.groups AS g
    JOIN app.group_permissions AS gp ON gp.group_id = g.group_id
    JOIN (
        VALUES
            ('adminCatalog:module:access', 'adminApp:module:access'),
            ('adminProducts:module:access', 'adminApp:module:access'),
            ('adminServices:module:access', 'adminApp:module:access'),
            ('adminCatalog:sections:read:all', 'adminApp:catalog_sections:read:all'),
            ('adminCatalog:sections:create:all', 'adminApp:catalog_sections:create:all'),
            ('adminCatalog:sections:update:all', 'adminApp:catalog_sections:update:all'),
            ('adminCatalog:sections:delete:all', 'adminApp:catalog_sections:delete:all'),
            ('adminCatalog:sections:manage_acl:all', 'adminApp:catalog_sections:manage_acl:all'),
            ('adminCatalog:settings:access', 'adminApp:settings:catalog:access'),
            ('adminCatalog:settings:read:all', 'adminApp:settings:catalog:read:all'),
            ('adminCatalog:settings:update:all', 'adminApp:settings:catalog:update:all'),
            ('adminProducts:items:read:all', 'adminApp:products:read:all'),
            ('adminProducts:items:read:own', 'adminApp:products:read:own'),
            ('adminProducts:items:create:all', 'adminApp:products:create:all'),
            ('adminProducts:items:update:all', 'adminApp:products:update:all'),
            ('adminProducts:items:update:own', 'adminApp:products:update:own'),
            ('adminProducts:items:delete:all', 'adminApp:products:delete:all'),
            ('adminProducts:items:change_owner:all', 'adminApp:products:change_owner:all'),
            ('adminProducts:items:change_owner:own', 'adminApp:products:change_owner:own'),
            ('adminProducts:items:import:all', 'adminApp:products:import:all'),
            ('adminProducts:items:manage_form:all', 'adminApp:products:manage_form:all'),
            ('adminProducts:items:manage_form:own', 'adminApp:products:manage_form:own'),
            ('adminProducts:settings:access', 'adminApp:settings:products:access'),
            ('adminProducts:settings:read:all', 'adminApp:settings:products:read:all'),
            ('adminProducts:settings:update:all', 'adminApp:settings:products:update:all'),
            ('adminServices:items:read:all', 'adminApp:services:read:all'),
            ('adminServices:items:read:all', 'adminApp:forms:read:all'),
            ('adminServices:items:create:all', 'adminApp:services:create:all'),
            ('adminServices:items:create:all', 'adminApp:forms:create:all'),
            ('adminServices:items:update:all', 'adminApp:services:update:all'),
            ('adminServices:items:update:all', 'adminApp:forms:update:all'),
            ('adminServices:items:delete:all', 'adminApp:services:delete:all'),
            ('adminServices:items:delete:all', 'adminApp:forms:delete:all'),
            ('adminServices:settings:access', 'adminApp:settings:services:access'),
            ('adminServices:settings:access', 'adminApp:settings:forms:access'),
            ('adminServices:settings:read:all', 'adminApp:settings:services:read:all'),
            ('adminServices:settings:read:all', 'adminApp:settings:forms:read:all'),
            ('adminServices:settings:update:all', 'adminApp:settings:services:update:all'),
            ('adminServices:settings:update:all', 'adminApp:settings:forms:update:all')
    ) AS mapped(old_key, new_key) ON gp.permission_key = mapped.old_key
    WHERE g.is_system = false
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, p.permission_key, sys_user_id
    FROM app.groups AS g
    CROSS JOIN app.permissions AS p
    WHERE g.group_name = 'sysadmins'
      AND p.module = 'adminApp'
    ON CONFLICT DO NOTHING;

    -- Reconcile the 11 system groups to the golden-master grant sets.
    DELETE FROM app.group_permissions AS gp
    USING app.groups AS g
    WHERE gp.group_id = g.group_id
      AND g.group_name IN (
          'role.adminApp.catalogAdmin',
          'role.adminApp.catalogEditor',
          'role.adminApp.catalogAuditor',
          'role.adminApp.productsAdmin',
          'role.adminApp.productsEditor',
          'role.adminApp.productsSpecialist',
          'role.adminApp.productsAuditor',
          'role.adminApp.servicesAdmin',
          'role.adminApp.servicesAuditor',
          'role.adminApp.formsAdmin',
          'role.adminApp.formsAuditor'
      )
      AND (
          gp.permission_key LIKE 'adminApp:%'
          OR gp.permission_key LIKE 'adminCatalog:%'
          OR gp.permission_key LIKE 'adminProducts:%'
          OR gp.permission_key LIKE 'adminServices:%'
      );

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT catalog_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:catalog_sections:read:all',
        'adminApp:catalog_sections:create:all',
        'adminApp:catalog_sections:update:all',
        'adminApp:catalog_sections:delete:all',
        'adminApp:catalog_sections:manage_acl:all',
        'adminApp:settings:catalog:access',
        'adminApp:settings:catalog:read:all',
        'adminApp:settings:catalog:update:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT catalog_editor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:catalog_sections:read:all',
        'adminApp:catalog_sections:create:all',
        'adminApp:catalog_sections:update:all',
        'adminApp:catalog_sections:delete:all',
        'adminApp:catalog_sections:manage_acl:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT catalog_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:catalog_sections:read:all',
        'adminApp:settings:catalog:access',
        'adminApp:settings:catalog:read:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT products_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:products:read:all',
        'adminApp:products:create:all',
        'adminApp:products:update:all',
        'adminApp:products:delete:all',
        'adminApp:products:change_owner:all',
        'adminApp:products:import:all',
        'adminApp:products:manage_form:all',
        'adminApp:settings:products:access',
        'adminApp:settings:products:read:all',
        'adminApp:settings:products:update:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT products_editor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:products:read:all',
        'adminApp:products:create:all',
        'adminApp:products:update:all',
        'adminApp:products:import:all',
        'adminApp:products:manage_form:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT products_specialist_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:products:create:all',
        'adminApp:products:read:own',
        'adminApp:products:update:own',
        'adminApp:products:change_owner:own',
        'adminApp:products:manage_form:own'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT products_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:products:read:all',
        'adminApp:settings:products:access',
        'adminApp:settings:products:read:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT services_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:services:read:all',
        'adminApp:services:create:all',
        'adminApp:services:update:all',
        'adminApp:services:delete:all',
        'adminApp:settings:services:access',
        'adminApp:settings:services:read:all',
        'adminApp:settings:services:update:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT services_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:services:read:all',
        'adminApp:settings:services:access',
        'adminApp:settings:services:read:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT forms_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:forms:read:all',
        'adminApp:forms:create:all',
        'adminApp:forms:update:all',
        'adminApp:forms:delete:all',
        'adminApp:settings:forms:access',
        'adminApp:settings:forms:read:all',
        'adminApp:settings:forms:update:all'
    )
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT forms_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'adminApp:module:access',
        'adminApp:forms:read:all',
        'adminApp:settings:forms:access',
        'adminApp:settings:forms:read:all'
    )
    ON CONFLICT DO NOTHING;

    -- Repair the former CROSS JOIN leak of settings:access keys.
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'referencePricing:settings:access', sys_user_id
    FROM app.groups AS g
    WHERE g.group_name = 'role.referencePricing.auditor'
    ON CONFLICT DO NOTHING;
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminOrg:settings:access', sys_user_id
    FROM app.groups AS g
    WHERE g.group_name = 'role.adminOrg.auditor'
    ON CONFLICT DO NOTHING;

    DELETE FROM app.group_permissions AS gp
    USING app.groups AS g
    WHERE gp.group_id = g.group_id
      AND gp.permission_key = 'referencePricing:settings:access'
      AND (
          g.group_name LIKE 'role.adminApp.%'
          OR g.group_name IN ('role.adminOrg.admin', 'role.adminOrg.auditor')
      );
    DELETE FROM app.group_permissions AS gp
    USING app.groups AS g
    WHERE gp.group_id = g.group_id
      AND gp.permission_key = 'adminOrg:settings:access'
      AND (
          g.group_name LIKE 'role.adminApp.%'
          OR g.group_name IN ('role.referencePricing.admin', 'role.referencePricing.auditor')
      );

    DELETE FROM app.permissions
    WHERE module IN ('adminCatalog', 'adminProducts', 'adminServices');

    SELECT COUNT(*) INTO admin_app_perm_count
    FROM app.permissions
    WHERE module = 'adminApp';
    IF admin_app_perm_count <> 37 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 37 adminApp permissions, found %', admin_app_perm_count;
    END IF;

    SELECT COUNT(*) INTO leftover_perm_count
    FROM app.permissions
    WHERE module IN ('adminCatalog', 'adminProducts', 'adminServices');
    IF leftover_perm_count <> 0 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 0 legacy adminCatalog/adminProducts/adminServices permissions, found %', leftover_perm_count;
    END IF;

    SELECT COUNT(*) INTO leftover_group_count
    FROM app.groups
    WHERE group_name LIKE 'role.adminCatalog.%'
       OR group_name LIKE 'role.adminProducts.%'
       OR group_name LIKE 'role.adminServices.%';
    IF leftover_group_count <> 0 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 0 legacy adminCatalog/adminProducts/adminServices role groups, found %', leftover_group_count;
    END IF;

    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = catalog_admin_group_id;
    IF granted_count <> 9 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 9 grants for role.adminApp.catalogAdmin, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = catalog_editor_group_id;
    IF granted_count <> 6 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 6 grants for role.adminApp.catalogEditor, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = catalog_auditor_group_id;
    IF granted_count <> 4 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 4 grants for role.adminApp.catalogAuditor, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = products_admin_group_id;
    IF granted_count <> 11 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 11 grants for role.adminApp.productsAdmin, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = products_editor_group_id;
    IF granted_count <> 6 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 6 grants for role.adminApp.productsEditor, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = products_specialist_group_id;
    IF granted_count <> 6 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 6 grants for role.adminApp.productsSpecialist, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = products_auditor_group_id;
    IF granted_count <> 4 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 4 grants for role.adminApp.productsAuditor, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = services_admin_group_id;
    IF granted_count <> 8 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 8 grants for role.adminApp.servicesAdmin, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = services_auditor_group_id;
    IF granted_count <> 4 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 4 grants for role.adminApp.servicesAuditor, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = forms_admin_group_id;
    IF granted_count <> 8 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 8 grants for role.adminApp.formsAdmin, found %', granted_count;
    END IF;
    SELECT COUNT(*) INTO granted_count FROM app.group_permissions WHERE group_id = forms_auditor_group_id;
    IF granted_count <> 4 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected 4 grants for role.adminApp.formsAuditor, found %', granted_count;
    END IF;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions AS gp
    JOIN app.groups AS g ON g.group_id = gp.group_id
    JOIN app.permissions AS p ON p.permission_key = gp.permission_key
    WHERE g.group_name = 'sysadmins'
      AND p.module = 'adminApp';
    IF granted_count <> 37 THEN
        RAISE EXCEPTION 'adminApp RBAC migration failed: expected sysadmins to hold 37 adminApp permissions, found %', granted_count;
    END IF;
END $$;

-- Work data purge permission. Module is system so role.work.admin does not
-- receive it from a module = 'work' grant. The fresh-install CROSS JOIN of
-- every permission to sysadmins does not re-run here, so grant sysadmins
-- explicitly. granted_by is the seeded admin principal, the same lookup as
-- the adminApp permission grants above.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('system:work_data:purge', 'system', 'Purge all Work module runtime data')
ON CONFLICT (permission_key) DO NOTHING;

DO $$
DECLARE
    sys_user_id UUID;
    granted_count INTEGER;
    sysadmins_holds BOOLEAN;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'Work data purge permission grant failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'system:work_data:purge', sys_user_id
    FROM app.groups AS g
    WHERE g.group_name = 'sysadmins'
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions AS gp
    WHERE gp.permission_key = 'system:work_data:purge';

    IF granted_count <> 1 THEN
        RAISE EXCEPTION 'Work data purge permission grant failed: expected exactly one group to hold system:work_data:purge, found %', granted_count;
    END IF;

    SELECT EXISTS (
        SELECT 1
        FROM app.group_permissions AS gp
        JOIN app.groups AS g ON g.group_id = gp.group_id
        WHERE gp.permission_key = 'system:work_data:purge'
          AND g.group_name = 'sysadmins'
    ) INTO sysadmins_holds;

    IF NOT sysadmins_holds THEN
        RAISE EXCEPTION 'Work data purge permission grant failed: system:work_data:purge is not held by sysadmins.';
    END IF;
END $$;

-- One-row watermark so history and notification subscribers can ignore work
-- events that happened at or before a Work data purge. Column order matches
-- db/init/05_tables.sql. app.users already exists on an upgraded database.
CREATE TABLE IF NOT EXISTS app.work_data_purge (
    singleton      BOOLEAN PRIMARY KEY DEFAULT TRUE,
    purged_at      TIMESTAMPTZ,
    actor_user_id  UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    CONSTRAINT chk_work_data_purge_singleton CHECK (singleton)
);

COMMENT ON TABLE app.work_data_purge IS
    'Single watermark row written by the Work data purge. purged_at NULL means no purge has run. Subscribers skip work-related events whose occurred_at is less than or equal to purged_at.';
COMMENT ON COLUMN app.work_data_purge.singleton IS
    'Always TRUE. Primary key that keeps this table to one row.';
COMMENT ON COLUMN app.work_data_purge.purged_at IS
    'When the Work data purge last ran. NULL means no purge has run. Subscribers skip work-related events whose occurred_at is less than or equal to this timestamp.';
COMMENT ON COLUMN app.work_data_purge.actor_user_id IS
    'User who ran the last Work data purge. NULL when no purge has run, or when that user was deleted.';

INSERT INTO app.work_data_purge (singleton, purged_at, actor_user_id) VALUES (TRUE, NULL, NULL) ON CONFLICT (singleton) DO NOTHING;

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.29.16',
        'Adds nullable app.fs.original_modified_at, the client file modification time captured at upload-request. Existing rows stay NULL. Adds product dynamic-form columns, checks, foreign keys, and indexes on app.products and app.product_lines, uq_work_item_form_versions_form_id_id, unified adminApp:* permissions and role.adminApp.* role groups, app.work_item_forms.form_scope, uq_work_item_forms_single_global_product, permission system:work_data:purge granted only to sysadmins, and the one-row watermark table app.work_data_purge.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.29.16', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
