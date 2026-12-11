-- Version: 0.29.10
-- Description: Promote the user profile job title from the custom answer key position to app.users_standard_profiles.position_id. Align form-user1 v1, other user form versions, dictionary bindings, the users.user v1 event schema, and the users.user get, create, and update procedures with that column. Replace form-bot1 v1 and upgrade other bot form versions with section_identity, field widths, and the person_picker widget on accountable_user_id.
-- Backend file: m_0.29.10_user_form_unification.sql
--
-- Changes in v0.29.10:
-- - app.users_standard_profiles.position_id UUID, last column, with fk_users_standard_profiles_position_id REFERENCES app.reference_dictionary_items(item_id) ON DELETE SET NULL. COMMENT ON COLUMN and idx_users_standard_profiles_position_id match db/init.
-- - Copies a valid positions-dictionary UUID from answers.position into position_id when position_id is NULL, then removes the position key from answers.
-- - Replaces form-user1 v1 (00000000-0000-0000-0000-000000000073) definition with the document in db/init/08_system_entities.sql. The frozen-version trigger is disabled only for that rewrite.
-- - Rewrites other user form versions: organization_id becomes a linked organizations reference, manager_user_id gains the person_picker widget, a legacy position field becomes position_id or is dropped when position_id is already present, a missing position_id is inserted after manager_user_id (or organization_id, or before the contact section, mobile phone, or email), and the two core sections are inserted when missing.
-- - Syncs app.work_item_form_version_dictionaries for every user form version: drops field_key position, and upserts organization_id and position_id.
-- - users.user schema version 1 adds optional position_id. It is not required. introduced_in stays 0.28.13. The row matches db/init/08_system_entities.sql.
-- - users.user.get, users.user.create, and users.user.update match db/init/17_process_procedures.sql.
-- - Replaces form-bot1 v1 (00000000-0000-0000-0000-000000000076) definition with the document in db/init/08_system_entities.sql. The frozen-version trigger stays disabled for that rewrite.
-- - Rewrites other bot form versions: inserts section_identity before the first of username, display_name, accountable_user_id, and description when it is missing (or at index 0 when none of those fields exist), keeps an existing whole-number width or defaults username, display_name, and accountable_user_id to 50 and description to 100, and sets accountable_user_id widget to person_picker. Custom fields, order, labels, hints, and required and enabled flags stay.
-- - Upgrades existing organization form versions (work_item_kind = 'organization') so region_id becomes a linked regions reference (00000000-0000-0000-0000-000000000074), missing default widths and the four core sections (section_basic_info, section_addresses, section_contact_info, section_notes) are inserted, and app.work_item_form_version_dictionaries is synced for region_id.
--
-- Destructive-affects: JSON key position in app.users_standard_profiles.answers
-- Destructive-data-loss: answers.position values that are not the UUID of an item in the positions dictionary (00000000-0000-0000-0000-000000000071). Those keys are removed and are not copied to position_id. Valid positions-dictionary UUIDs are copied to position_id before the key is removed.

BEGIN;

ALTER TABLE app.users_standard_profiles ADD COLUMN IF NOT EXISTS position_id UUID;

-- Deferred FK. app.users_standard_profiles is created before app.reference_dictionary_items.
-- SET NULL clears the job title when the dictionary item is deleted. Re-runnable:
-- the constraint is added only when pg_constraint does not already have this name.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fk_users_standard_profiles_position_id'
          AND conrelid = 'app.users_standard_profiles'::regclass
    ) THEN
        ALTER TABLE app.users_standard_profiles
            ADD CONSTRAINT fk_users_standard_profiles_position_id
            FOREIGN KEY (position_id)
            REFERENCES app.reference_dictionary_items(item_id) ON DELETE SET NULL;
    END IF;
END $$;

COMMENT ON COLUMN app.users_standard_profiles.position_id IS 'Job title / position reference item in the system positions dictionary (app.reference_dictionary_items). NULL when unset. Set to NULL when the dictionary item is deleted.';

CREATE INDEX IF NOT EXISTS idx_users_standard_profiles_position_id ON app.users_standard_profiles USING btree (position_id);

-- Copy a linked position answer when it is a UUID of an item in the positions
-- dictionary. The cast runs only after the text matches a UUID, so a leftover
-- non-UUID answer does not abort the migration. A second run does not overwrite
-- a position_id that is already set.
UPDATE app.users_standard_profiles AS sp
SET position_id = candidate.item_id
FROM (
    SELECT profiles.user_id, (profiles.answers->>'position')::uuid AS item_id
    FROM app.users_standard_profiles AS profiles
    WHERE profiles.position_id IS NULL
      AND profiles.answers ? 'position'
      AND (profiles.answers->>'position') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
) AS candidate
JOIN app.reference_dictionary_items AS items
    ON items.item_id = candidate.item_id
   AND items.dictionary_id = '00000000-0000-0000-0000-000000000071'
WHERE sp.user_id = candidate.user_id
  AND sp.position_id IS NULL;

-- Drop the custom answer key after the copy. Rows whose position value was not
-- a positions-dictionary UUID lose that key and keep position_id NULL.
UPDATE app.users_standard_profiles
SET answers = answers - 'position'
WHERE answers ? 'position';

-- Active and retired versions are frozen. Disable that trigger only for the
-- user, bot, and organization definition rewrites below, then turn it back on.
-- A failure rolls the disable back with the rest of this transaction.
ALTER TABLE app.work_item_form_versions DISABLE TRIGGER tgr_work_item_form_versions_frozen;

UPDATE app.work_item_form_versions
SET definition = $user_form_v1${
  "form": {
    "fields": [
      {
        "key": "section_basic_info",
        "type": "section",
        "required": false,
        "section": "core",
        "label": { "english": "basic information", "russian": "основная информация" },
        "enabled": true
      },
      {
        "key": "username",
        "type": "text",
        "required": true,
        "section": "core",
        "width": 50,
        "label": { "english": "username", "russian": "имя пользователя" },
        "maxLength": 50
      },
      {
        "key": "first_name",
        "type": "text",
        "required": true,
        "section": "core",
        "width": 33,
        "label": { "english": "first name", "russian": "имя" },
        "maxLength": 50
      },
      {
        "key": "middle_name",
        "type": "text",
        "required": false,
        "section": "core",
        "width": 33,
        "label": { "english": "middle name", "russian": "отчество" },
        "enabled": true,
        "maxLength": 50
      },
      {
        "key": "last_name",
        "type": "text",
        "required": true,
        "section": "core",
        "width": 33,
        "label": { "english": "last name", "russian": "фамилия" },
        "maxLength": 50
      },
      {
        "key": "gender",
        "type": "select",
        "required": false,
        "section": "core",
        "width": 33,
        "label": { "english": "gender", "russian": "пол" },
        "enabled": true,
        "defaultValue": "n",
        "options": [
          { "id": "m", "label": { "english": "male", "russian": "мужской" } },
          { "id": "f", "label": { "english": "female", "russian": "женский" } },
          { "id": "n", "label": { "english": "not specified", "russian": "не указан" } }
        ]
      },
      {
        "key": "organization_id",
        "type": "reference",
        "required": false,
        "section": "core",
        "width": 33,
        "label": { "english": "organization", "russian": "организация" },
        "enabled": true,
        "dictionaryId": "00000000-0000-0000-0000-000000000078",
        "bindingMode": "linked",
        "multiple": false
      },
      {
        "key": "manager_user_id",
        "type": "select",
        "required": false,
        "section": "core",
        "width": 33,
        "label": { "english": "manager", "russian": "руководитель" },
        "enabled": true,
        "widget": "person_picker"
      },
      {
        "key": "position_id",
        "type": "reference",
        "required": false,
        "section": "core",
        "width": 33,
        "label": { "english": "position", "russian": "должность" },
        "enabled": true,
        "dictionaryId": "00000000-0000-0000-0000-000000000071",
        "bindingMode": "linked",
        "multiple": false
      },
      {
        "key": "section_contact_info",
        "type": "section",
        "required": false,
        "section": "core",
        "label": { "english": "contact information", "russian": "контактная информация" },
        "enabled": true
      },
      {
        "key": "mobile_phone",
        "type": "text",
        "required": false,
        "section": "core",
        "width": 50,
        "label": { "english": "mobile phone", "russian": "мобильный телефон" },
        "enabled": true,
        "maxLength": 15
      },
      {
        "key": "email",
        "type": "text",
        "required": true,
        "section": "core",
        "width": 50,
        "label": { "english": "email", "russian": "электронная почта" },
        "maxLength": 255
      }
    ]
  },
  "allowRequesterUrgency": false
}$user_form_v1$::jsonb
WHERE id = '00000000-0000-0000-0000-000000000073';

-- Other user-form versions keep their own field order, labels, and required
-- flags. Only the keys named below are rewritten. A second run sees position_id
-- and the section keys already present, so it does not insert them again.
-- When both position and position_id are present, the legacy position field is
-- dropped so the definition matches the dictionary bindings. A missing position
-- is inserted after manager_user_id, or else after organization_id, or else
-- before section_contact_info, mobile_phone, or email. Width uses the existing
-- numeric width, or 33 when width is absent or not a whole number. enabled on
-- a converted position field stays when it is boolean, and is true when absent.
DO $upgrade$
DECLARE
    rec RECORD;
    fields JSONB;
    new_fields JSONB;
    rebuilt JSONB;
    f JSONB;
    has_position BOOLEAN;
    has_position_id BOOLEAN;
    has_basic BOOLEAN;
    has_contact BOOLEAN;
    converted_position BOOLEAN;
    anchor INTEGER;
    place_after BOOLEAN;
    anchor_key TEXT;
    contact_at INTEGER;
    i INTEGER;
    field_width INTEGER;
    field_enabled BOOLEAN;
    section_basic JSONB := $section_basic${
      "key": "section_basic_info",
      "type": "section",
      "required": false,
      "section": "core",
      "label": { "english": "basic information", "russian": "основная информация" },
      "enabled": true
    }$section_basic$::jsonb;
    section_contact JSONB := $section_contact${
      "key": "section_contact_info",
      "type": "section",
      "required": false,
      "section": "core",
      "label": { "english": "contact information", "russian": "контактная информация" },
      "enabled": true
    }$section_contact$::jsonb;
    standard_position JSONB := $standard_position${
      "key": "position_id",
      "type": "reference",
      "required": false,
      "section": "core",
      "width": 33,
      "label": { "english": "position", "russian": "должность" },
      "enabled": true,
      "dictionaryId": "00000000-0000-0000-0000-000000000071",
      "bindingMode": "linked",
      "multiple": false
    }$standard_position$::jsonb;
BEGIN
    FOR rec IN
        SELECT v.id
        FROM app.work_item_form_versions AS v
        JOIN app.work_item_forms AS forms ON forms.id = v.form_id
        WHERE forms.work_item_kind = 'user'
          AND v.id <> '00000000-0000-0000-0000-000000000073'
          AND jsonb_typeof(v.definition #> '{form,fields}') = 'array'
    LOOP
        SELECT v.definition #> '{form,fields}'
        INTO fields
        FROM app.work_item_form_versions AS v
        WHERE v.id = rec.id;

        SELECT
            COALESCE(bool_or(elem->>'key' = 'position'), false),
            COALESCE(bool_or(elem->>'key' = 'position_id'), false),
            COALESCE(bool_or(elem->>'key' = 'section_basic_info'), false),
            COALESCE(bool_or(elem->>'key' = 'section_contact_info'), false)
        INTO has_position, has_position_id, has_basic, has_contact
        FROM jsonb_array_elements(fields) AS elems(elem);

        -- bool_or over an empty array still returns one row, and the aggregate is
        -- NULL. COALESCE turns that into false. NOT FOUND covers a query that
        -- returns no row at all.
        IF NOT FOUND THEN
            has_position := false;
            has_position_id := false;
            has_basic := false;
            has_contact := false;
        END IF;

        new_fields := '[]'::jsonb;
        converted_position := false;

        FOR f IN
            SELECT elem
            FROM jsonb_array_elements(fields) AS elems(elem)
        LOOP
            IF jsonb_typeof(f) = 'object' AND f->>'key' = 'organization_id' THEN
                field_width := CASE
                    WHEN COALESCE(f->>'width', '') ~ '^[0-9]+$' THEN (f->>'width')::integer
                    ELSE 33
                END;
                f := f || jsonb_build_object(
                    'type', 'reference',
                    'section', 'core',
                    'dictionaryId', '00000000-0000-0000-0000-000000000078',
                    'bindingMode', 'linked',
                    'multiple', false,
                    'width', field_width
                );
            ELSIF jsonb_typeof(f) = 'object' AND f->>'key' = 'manager_user_id' THEN
                field_width := CASE
                    WHEN COALESCE(f->>'width', '') ~ '^[0-9]+$' THEN (f->>'width')::integer
                    ELSE 33
                END;
                f := f || jsonb_build_object(
                    'widget', 'person_picker',
                    'width', field_width
                );
            ELSIF jsonb_typeof(f) = 'object'
                  AND f->>'key' = 'position'
                  AND has_position_id THEN
                -- position_id is already on the form. Drop the legacy custom
                -- position field so the definition matches the dictionary rows.
                CONTINUE;
            ELSIF jsonb_typeof(f) = 'object'
                  AND f->>'key' = 'position'
                  AND NOT converted_position THEN
                field_width := CASE
                    WHEN COALESCE(f->>'width', '') ~ '^[0-9]+$' THEN (f->>'width')::integer
                    ELSE 33
                END;
                field_enabled := CASE
                    WHEN jsonb_typeof(f->'enabled') = 'boolean' THEN (f->>'enabled')::boolean
                    ELSE true
                END;
                f := f || jsonb_build_object(
                    'key', 'position_id',
                    'type', 'reference',
                    'section', 'core',
                    'dictionaryId', '00000000-0000-0000-0000-000000000071',
                    'bindingMode', 'linked',
                    'multiple', false,
                    'width', field_width,
                    'enabled', field_enabled
                );
                converted_position := true;
            END IF;

            new_fields := new_fields || jsonb_build_array(f);
        END LOOP;

        IF NOT has_position AND NOT has_position_id THEN
            -- Keep the core position with the identity fields. Fall back toward
            -- the contact block only when those fields are absent. Append only
            -- when none of those anchors exist.
            anchor := NULL;
            place_after := false;
            FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                IF new_fields -> i ->> 'key' = 'manager_user_id' THEN
                    anchor := i;
                    place_after := true;
                    EXIT;
                END IF;
            END LOOP;
            IF anchor IS NULL THEN
                FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                    IF new_fields -> i ->> 'key' = 'organization_id' THEN
                        anchor := i;
                        place_after := true;
                        EXIT;
                    END IF;
                END LOOP;
            END IF;
            IF anchor IS NULL THEN
                FOREACH anchor_key IN ARRAY ARRAY['section_contact_info', 'mobile_phone', 'email'] LOOP
                    FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                        IF new_fields -> i ->> 'key' = anchor_key THEN
                            anchor := i;
                            place_after := false;
                            EXIT;
                        END IF;
                    END LOOP;
                    EXIT WHEN anchor IS NOT NULL;
                END LOOP;
            END IF;
            IF anchor IS NULL THEN
                new_fields := new_fields || jsonb_build_array(standard_position);
            ELSE
                rebuilt := '[]'::jsonb;
                FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                    IF NOT place_after AND i = anchor THEN
                        rebuilt := rebuilt || jsonb_build_array(standard_position);
                    END IF;
                    rebuilt := rebuilt || jsonb_build_array(new_fields -> i);
                    IF place_after AND i = anchor THEN
                        rebuilt := rebuilt || jsonb_build_array(standard_position);
                    END IF;
                END LOOP;
                new_fields := rebuilt;
            END IF;
        END IF;

        IF NOT has_basic THEN
            new_fields := jsonb_build_array(section_basic) || new_fields;
        END IF;

        IF NOT has_contact THEN
            contact_at := NULL;
            FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                IF new_fields -> i ->> 'key' = 'mobile_phone' THEN
                    contact_at := i;
                    EXIT;
                END IF;
            END LOOP;
            IF contact_at IS NULL THEN
                FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                    IF new_fields -> i ->> 'key' = 'email' THEN
                        contact_at := i;
                        EXIT;
                    END IF;
                END LOOP;
            END IF;
            IF contact_at IS NULL THEN
                new_fields := new_fields || jsonb_build_array(section_contact);
            ELSE
                rebuilt := '[]'::jsonb;
                FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                    IF i = contact_at THEN
                        rebuilt := rebuilt || jsonb_build_array(section_contact);
                    END IF;
                    rebuilt := rebuilt || jsonb_build_array(new_fields -> i);
                END LOOP;
                new_fields := rebuilt;
            END IF;
        END IF;

        UPDATE app.work_item_form_versions
        SET definition = jsonb_set(definition, '{form,fields}', new_fields, true)
        WHERE id = rec.id;
    END LOOP;
END
$upgrade$;

-- form-bot1 v1 matches db/init/08_system_entities.sql. The frozen-version
-- trigger is already disabled for this rewrite.
UPDATE app.work_item_form_versions
SET definition = $bot_form_v1${
  "form": {
    "fields": [
      {
        "key": "section_identity",
        "type": "section",
        "required": false,
        "section": "core",
        "label": { "english": "identity", "russian": "идентификация" },
        "enabled": true
      },
      {
        "key": "username",
        "type": "text",
        "required": true,
        "section": "core",
        "width": 50,
        "label": { "english": "username", "russian": "имя пользователя" },
        "maxLength": 50
      },
      {
        "key": "display_name",
        "type": "text",
        "required": true,
        "section": "core",
        "width": 50,
        "label": { "english": "display name", "russian": "отображаемое имя" },
        "maxLength": 255
      },
      {
        "key": "accountable_user_id",
        "type": "select",
        "required": true,
        "section": "core",
        "width": 50,
        "label": { "english": "accountable user", "russian": "ответственный пользователь" },
        "widget": "person_picker"
      },
      {
        "key": "description",
        "type": "textarea",
        "required": false,
        "section": "core",
        "width": 100,
        "label": { "english": "description", "russian": "описание" },
        "enabled": true,
        "maxLength": 5000
      }
    ]
  },
  "allowRequesterUrgency": false
}$bot_form_v1$::jsonb
WHERE id = '00000000-0000-0000-0000-000000000076';

-- Other bot-form versions keep their own field order, labels, hints, and
-- required and enabled flags. username, display_name, accountable_user_id,
-- and description keep an existing whole-number width; otherwise username,
-- display_name, and accountable_user_id default to 50 and description defaults
-- to 100. accountable_user_id gains the person_picker widget. section_identity
-- is inserted once, immediately before the first of those four fields in
-- new_fields, or at index 0 when none of them are present. A second run sees
-- section_identity and does not insert it again.
DO $upgrade_bot$
DECLARE
    rec RECORD;
    fields JSONB;
    new_fields JSONB;
    rebuilt JSONB;
    f JSONB;
    has_identity BOOLEAN;
    anchor INTEGER;
    i INTEGER;
    field_width INTEGER;
    section_identity JSONB := $section_identity${
      "key": "section_identity",
      "type": "section",
      "required": false,
      "section": "core",
      "label": { "english": "identity", "russian": "идентификация" },
      "enabled": true
    }$section_identity$::jsonb;
BEGIN
    FOR rec IN
        SELECT v.id
        FROM app.work_item_form_versions AS v
        JOIN app.work_item_forms AS forms ON forms.id = v.form_id
        WHERE forms.work_item_kind = 'bot'
          AND v.id <> '00000000-0000-0000-0000-000000000076'
          AND jsonb_typeof(v.definition #> '{form,fields}') = 'array'
    LOOP
        SELECT v.definition #> '{form,fields}'
        INTO fields
        FROM app.work_item_form_versions AS v
        WHERE v.id = rec.id;

        SELECT COALESCE(bool_or(elem->>'key' = 'section_identity'), false)
        INTO has_identity
        FROM jsonb_array_elements(fields) AS elems(elem);

        -- bool_or over an empty array still returns one row, and the aggregate is
        -- NULL. COALESCE turns that into false. NOT FOUND covers a query that
        -- returns no row at all.
        IF NOT FOUND THEN
            has_identity := false;
        END IF;

        new_fields := '[]'::jsonb;

        FOR f IN
            SELECT elem
            FROM jsonb_array_elements(fields) AS elems(elem)
        LOOP
            IF jsonb_typeof(f) = 'object' AND f->>'key' = 'username' THEN
                field_width := CASE
                    WHEN COALESCE(f->>'width', '') ~ '^[0-9]+$' THEN (f->>'width')::integer
                    ELSE 50
                END;
                f := f || jsonb_build_object('width', field_width);
            ELSIF jsonb_typeof(f) = 'object' AND f->>'key' = 'display_name' THEN
                field_width := CASE
                    WHEN COALESCE(f->>'width', '') ~ '^[0-9]+$' THEN (f->>'width')::integer
                    ELSE 50
                END;
                f := f || jsonb_build_object('width', field_width);
            ELSIF jsonb_typeof(f) = 'object' AND f->>'key' = 'accountable_user_id' THEN
                field_width := CASE
                    WHEN COALESCE(f->>'width', '') ~ '^[0-9]+$' THEN (f->>'width')::integer
                    ELSE 50
                END;
                f := f || jsonb_build_object(
                    'widget', 'person_picker',
                    'width', field_width
                );
            ELSIF jsonb_typeof(f) = 'object' AND f->>'key' = 'description' THEN
                field_width := CASE
                    WHEN COALESCE(f->>'width', '') ~ '^[0-9]+$' THEN (f->>'width')::integer
                    ELSE 100
                END;
                f := f || jsonb_build_object('width', field_width);
            END IF;

            new_fields := new_fields || jsonb_build_array(f);
        END LOOP;

        IF NOT has_identity THEN
            -- Earliest identity field in new_fields. Prepend when none of the
            -- anchors exist, including an empty field list.
            anchor := NULL;
            FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                IF new_fields -> i ->> 'key' IN (
                    'username',
                    'display_name',
                    'accountable_user_id',
                    'description'
                ) THEN
                    anchor := i;
                    EXIT;
                END IF;
            END LOOP;
            IF anchor IS NULL THEN
                new_fields := jsonb_build_array(section_identity) || new_fields;
            ELSE
                rebuilt := '[]'::jsonb;
                FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                    IF i = anchor THEN
                        rebuilt := rebuilt || jsonb_build_array(section_identity);
                    END IF;
                    rebuilt := rebuilt || jsonb_build_array(new_fields -> i);
                END LOOP;
                new_fields := rebuilt;
            END IF;
        END IF;

        UPDATE app.work_item_form_versions
        SET definition = jsonb_set(definition, '{form,fields}', new_fields, true)
        WHERE id = rec.id;
    END LOOP;
END
$upgrade_bot$;

-- Organization form versions keep their own field order, labels, hints, and
-- required and enabled flags. region_id becomes a linked regions reference:
-- a whole-number width is kept, otherwise width is 33, a leftover options key
-- is removed, and type, section, dictionaryId, bindingMode, and multiple are
-- set. org_name, org_status, address, contact_email, contact_phone, website,
-- and notes gain a default width only when width is missing or not a whole
-- number. The four core sections are inserted when their keys are absent:
-- section_basic_info at index 0; section_addresses before region_id, or else
-- before address, or else at the end; section_contact_info before
-- contact_email, or else contact_phone, or else website, or else at the end;
-- section_notes before notes, or else at the end. A second run sees those
-- section keys, a numeric width on every listed core field, and region_id
-- already linked with no options key, so it inserts nothing and does not
-- replace a numeric width. The frozen-version trigger is still disabled.
DO $upgrade_org$
DECLARE
    rec RECORD;
    fields JSONB;
    new_fields JSONB;
    rebuilt JSONB;
    f JSONB;
    has_basic BOOLEAN;
    has_addresses BOOLEAN;
    has_contact BOOLEAN;
    has_notes BOOLEAN;
    anchor INTEGER;
    anchor_key TEXT;
    i INTEGER;
    field_width INTEGER;
    section_basic JSONB := $section_basic${
      "key": "section_basic_info",
      "type": "section",
      "required": false,
      "section": "core",
      "label": { "english": "basic information", "russian": "основная информация" },
      "enabled": true
    }$section_basic$::jsonb;
    section_addresses JSONB := $section_addresses${
      "key": "section_addresses",
      "type": "section",
      "required": false,
      "section": "core",
      "label": { "english": "addresses", "russian": "адреса" },
      "enabled": true
    }$section_addresses$::jsonb;
    section_contact JSONB := $section_contact${
      "key": "section_contact_info",
      "type": "section",
      "required": false,
      "section": "core",
      "label": { "english": "contact information", "russian": "контактная информация" },
      "enabled": true
    }$section_contact$::jsonb;
    section_notes JSONB := $section_notes${
      "key": "section_notes",
      "type": "section",
      "required": false,
      "section": "core",
      "label": { "english": "notes", "russian": "заметки" },
      "enabled": true
    }$section_notes$::jsonb;
BEGIN
    FOR rec IN
        SELECT v.id
        FROM app.work_item_form_versions AS v
        JOIN app.work_item_forms AS forms ON forms.id = v.form_id
        WHERE forms.work_item_kind = 'organization'
          AND jsonb_typeof(v.definition #> '{form,fields}') = 'array'
    LOOP
        SELECT v.definition #> '{form,fields}'
        INTO fields
        FROM app.work_item_form_versions AS v
        WHERE v.id = rec.id;

        SELECT
            COALESCE(bool_or(elem->>'key' = 'section_basic_info'), false),
            COALESCE(bool_or(elem->>'key' = 'section_addresses'), false),
            COALESCE(bool_or(elem->>'key' = 'section_contact_info'), false),
            COALESCE(bool_or(elem->>'key' = 'section_notes'), false)
        INTO has_basic, has_addresses, has_contact, has_notes
        FROM jsonb_array_elements(fields) AS elems(elem);

        -- bool_or over an empty array still returns one row, and the aggregate is
        -- NULL. COALESCE turns that into false. NOT FOUND covers a query that
        -- returns no row at all.
        IF NOT FOUND THEN
            has_basic := false;
            has_addresses := false;
            has_contact := false;
            has_notes := false;
        END IF;

        new_fields := '[]'::jsonb;

        FOR f IN
            SELECT elem
            FROM jsonb_array_elements(fields) AS elems(elem)
        LOOP
            IF jsonb_typeof(f) = 'object' AND f->>'key' = 'region_id' THEN
                field_width := CASE
                    WHEN COALESCE(f->>'width', '') ~ '^[0-9]+$' THEN (f->>'width')::integer
                    ELSE 33
                END;
                f := f - 'options';
                f := f || jsonb_build_object(
                    'type', 'reference',
                    'section', 'core',
                    'dictionaryId', '00000000-0000-0000-0000-000000000074',
                    'bindingMode', 'linked',
                    'multiple', false,
                    'width', field_width
                );
            ELSIF jsonb_typeof(f) = 'object'
                  AND NOT (COALESCE(f->>'width', '') ~ '^[0-9]+$') THEN
                field_width := CASE f->>'key'
                    WHEN 'org_name' THEN 67
                    WHEN 'org_status' THEN 33
                    WHEN 'address' THEN 67
                    WHEN 'contact_email' THEN 33
                    WHEN 'contact_phone' THEN 33
                    WHEN 'website' THEN 33
                    WHEN 'notes' THEN 100
                    ELSE NULL
                END;
                IF field_width IS NOT NULL THEN
                    f := f || jsonb_build_object('width', field_width);
                END IF;
            END IF;

            new_fields := new_fields || jsonb_build_array(f);
        END LOOP;

        IF NOT has_basic THEN
            new_fields := jsonb_build_array(section_basic) || new_fields;
        END IF;

        IF NOT has_addresses THEN
            -- Array order is the search priority: region_id, then address.
            anchor := NULL;
            FOREACH anchor_key IN ARRAY ARRAY['region_id', 'address'] LOOP
                FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                    IF new_fields -> i ->> 'key' = anchor_key THEN
                        anchor := i;
                        EXIT;
                    END IF;
                END LOOP;
                EXIT WHEN anchor IS NOT NULL;
            END LOOP;
            IF anchor IS NULL THEN
                new_fields := new_fields || jsonb_build_array(section_addresses);
            ELSE
                rebuilt := '[]'::jsonb;
                FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                    IF i = anchor THEN
                        rebuilt := rebuilt || jsonb_build_array(section_addresses);
                    END IF;
                    rebuilt := rebuilt || jsonb_build_array(new_fields -> i);
                END LOOP;
                new_fields := rebuilt;
            END IF;
        END IF;

        IF NOT has_contact THEN
            -- Array order is the search priority: contact_email, then
            -- contact_phone, then website.
            anchor := NULL;
            FOREACH anchor_key IN ARRAY ARRAY['contact_email', 'contact_phone', 'website'] LOOP
                FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                    IF new_fields -> i ->> 'key' = anchor_key THEN
                        anchor := i;
                        EXIT;
                    END IF;
                END LOOP;
                EXIT WHEN anchor IS NOT NULL;
            END LOOP;
            IF anchor IS NULL THEN
                new_fields := new_fields || jsonb_build_array(section_contact);
            ELSE
                rebuilt := '[]'::jsonb;
                FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                    IF i = anchor THEN
                        rebuilt := rebuilt || jsonb_build_array(section_contact);
                    END IF;
                    rebuilt := rebuilt || jsonb_build_array(new_fields -> i);
                END LOOP;
                new_fields := rebuilt;
            END IF;
        END IF;

        IF NOT has_notes THEN
            anchor := NULL;
            FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                IF new_fields -> i ->> 'key' = 'notes' THEN
                    anchor := i;
                    EXIT;
                END IF;
            END LOOP;
            IF anchor IS NULL THEN
                new_fields := new_fields || jsonb_build_array(section_notes);
            ELSE
                rebuilt := '[]'::jsonb;
                FOR i IN 0 .. jsonb_array_length(new_fields) - 1 LOOP
                    IF i = anchor THEN
                        rebuilt := rebuilt || jsonb_build_array(section_notes);
                    END IF;
                    rebuilt := rebuilt || jsonb_build_array(new_fields -> i);
                END LOOP;
                new_fields := rebuilt;
            END IF;
        END IF;

        UPDATE app.work_item_form_versions
        SET definition = jsonb_set(definition, '{form,fields}', new_fields, true)
        WHERE id = rec.id;
    END LOOP;
END
$upgrade_org$;

ALTER TABLE app.work_item_form_versions ENABLE TRIGGER tgr_work_item_form_versions_frozen;

-- Stale custom-field binding. The position key is no longer a dictionary field.
DELETE FROM app.work_item_form_version_dictionaries AS d
USING app.work_item_form_versions AS v
JOIN app.work_item_forms AS forms ON forms.id = v.form_id
WHERE d.form_version_id = v.id
  AND forms.work_item_kind = 'user'
  AND d.field_key = 'position';

INSERT INTO app.work_item_form_version_dictionaries (
    form_version_id, field_key, dictionary_id, binding_mode, multiple
)
SELECT v.id, bindings.field_key, bindings.dictionary_id, 'linked', false
FROM app.work_item_form_versions AS v
JOIN app.work_item_forms AS forms ON forms.id = v.form_id
CROSS JOIN (
    VALUES
        ('organization_id'::varchar, '00000000-0000-0000-0000-000000000078'::uuid),
        ('position_id'::varchar, '00000000-0000-0000-0000-000000000071'::uuid)
) AS bindings(field_key, dictionary_id)
WHERE forms.work_item_kind = 'user'
ON CONFLICT (form_version_id, field_key) DO UPDATE SET
    dictionary_id = EXCLUDED.dictionary_id,
    binding_mode = EXCLUDED.binding_mode,
    multiple = EXCLUDED.multiple;

-- Every organization form version binds region_id to the regions dictionary.
-- A second run updates the same three columns to the same values.
INSERT INTO app.work_item_form_version_dictionaries (
    form_version_id, field_key, dictionary_id, binding_mode, multiple
)
SELECT
    v.id,
    'region_id'::varchar,
    '00000000-0000-0000-0000-000000000074'::uuid,
    'linked',
    false
FROM app.work_item_form_versions AS v
JOIN app.work_item_forms AS forms ON forms.id = v.form_id
WHERE forms.work_item_kind = 'organization'
ON CONFLICT (form_version_id, field_key) DO UPDATE SET
    dictionary_id = EXCLUDED.dictionary_id,
    binding_mode = EXCLUDED.binding_mode,
    multiple = EXCLUDED.multiple;

INSERT INTO app.event_object_schemas (
    object_key, schema_version, core_schema, example_core, change_note, introduced_in
) VALUES (
    'users.user',
    1,
    $users_user_schema$
{
  "type": "object",
  "additionalProperties": false,
  "required": [
    "username",
    "account_type",
    "account_status",
    "email",
    "first_name",
    "middle_name",
    "last_name",
    "display_name",
    "mobile_phone",
    "gender",
    "is_staff",
    "manager_user_id",
    "organization_id",
    "expires_at",
    "location_id",
    "preferred_language",
    "user_timezone",
    "preferred_date_time_format",
    "cookie_accepted",
    "user_agreement_accepted",
    "user_agreement_version",
    "token_version"
  ],
  "properties": {
    "username": {
      "type": "string",
      "x-label": {
        "english": "Username",
        "russian": "Имя пользователя"
      },
      "x-description": {
        "english": "Unique sign-in name of the account.",
        "russian": "Уникальное имя входа учётной записи."
      }
    },
    "account_type": {
      "type": "string",
      "enum": [
        "standard",
        "system"
      ],
      "x-label": {
        "english": "Account type",
        "russian": "Тип учётной записи"
      },
      "x-description": {
        "english": "Whether the account is a standard interactive account or a system account.",
        "russian": "Стандартная интерактивная учётная запись или системная."
      }
    },
    "account_status": {
      "type": "string",
      "enum": [
        "active",
        "disabled",
        "requires_user_action",
        "expired",
        "pending",
        "awaiting_activation"
      ],
      "x-label": {
        "english": "Account status",
        "russian": "Статус учётной записи"
      },
      "x-description": {
        "english": "Access state of the account.",
        "russian": "Состояние доступа учётной записи."
      }
    },
    "email": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Email",
        "russian": "Электронная почта"
      },
      "x-description": {
        "english": "Email address of the standard or system profile. Null when unset.",
        "russian": "Адрес электронной почты стандартного или системного профиля. Null, если не задан."
      }
    },
    "first_name": {
      "type": "string",
      "x-label": {
        "english": "First name",
        "russian": "Имя"
      },
      "x-description": {
        "english": "Given name stored on the standard profile.",
        "russian": "Имя в стандартном профиле."
      }
    },
    "middle_name": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Middle name",
        "russian": "Отчество"
      },
      "x-description": {
        "english": "Patronymic or middle name. Null when unset.",
        "russian": "Отчество. Null, если не задано."
      }
    },
    "last_name": {
      "type": "string",
      "x-label": {
        "english": "Last name",
        "russian": "Фамилия"
      },
      "x-description": {
        "english": "Family name stored on the standard profile.",
        "russian": "Фамилия в стандартном профиле."
      }
    },
    "display_name": {
      "type": "string",
      "x-label": {
        "english": "Display name",
        "russian": "Отображаемое имя"
      },
      "x-description": {
        "english": "Name shown in the interface, generated from the first name and the last name.",
        "russian": "Имя, которое показывается в интерфейсе. Составляется из имени и фамилии."
      }
    },
    "mobile_phone": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Mobile phone",
        "russian": "Мобильный телефон"
      },
      "x-description": {
        "english": "Mobile phone number. Null when unset.",
        "russian": "Номер мобильного телефона. Null, если не задан."
      }
    },
    "gender": {
      "type": [
        "string",
        "null"
      ],
      "enum": [
        "m",
        "f",
        "n",
        null
      ],
      "x-label": {
        "english": "Gender",
        "russian": "Пол"
      },
      "x-description": {
        "english": "Gender code: m, f, or n. Null when unset.",
        "russian": "Код пола: m, f или n. Null, если не задан."
      }
    },
    "is_staff": {
      "type": "boolean",
      "x-label": {
        "english": "Staff member",
        "russian": "Штатный сотрудник"
      },
      "x-description": {
        "english": "True when the account is a staff member.",
        "russian": "Истина, если учётная запись принадлежит штатному сотруднику."
      }
    },
    "manager_user_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Manager",
        "russian": "Руководитель"
      },
      "x-description": {
        "english": "User id of the direct manager. Null when the account has no manager.",
        "russian": "Идентификатор непосредственного руководителя. Null, если руководитель не назначен."
      }
    },
    "organization_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Organization",
        "russian": "Организация"
      },
      "x-description": {
        "english": "Organization the account belongs to. Null when the account has no organization.",
        "russian": "Организация, к которой относится учётная запись. Null, если организация не назначена."
      }
    },
    "position_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Position",
        "russian": "Должность"
      },
      "x-description": {
        "english": "Job title / position dictionary item (app.users_standard_profiles.position_id). Null when unset.",
        "russian": "Элемент справочника должностей (app.users_standard_profiles.position_id). Null, если должность не указана."
      }
    },
    "expires_at": {
      "type": [
        "string",
        "null"
      ],
      "format": "date-time",
      "x-label": {
        "english": "Expiration time",
        "russian": "Срок действия"
      },
      "x-description": {
        "english": "When the account expires. Null means the account does not expire.",
        "russian": "Момент истечения срока действия учётной записи. Null означает, что срок не ограничен."
      }
    },
    "location_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Location ID",
        "russian": "Идентификатор локации"
      },
      "x-description": {
        "english": "Location identifier. Null when unset.",
        "russian": "Идентификатор локации. Null, если не задан."
      }
    },
    "preferred_language": {
      "type": [
        "string",
        "null"
      ],
      "enum": [
        "english",
        "russian",
        null
      ],
      "x-label": {
        "english": "Preferred language",
        "russian": "Предпочитаемый язык"
      },
      "x-description": {
        "english": "Preferred interface language of the account.",
        "russian": "Предпочитаемый язык интерфейса учётной записи."
      }
    },
    "user_timezone": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Timezone",
        "russian": "Часовой пояс"
      },
      "x-description": {
        "english": "Preferred timezone name of the account.",
        "russian": "Предпочитаемый часовой пояс учётной записи."
      }
    },
    "preferred_date_time_format": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Date and time format",
        "russian": "Формат даты и времени"
      },
      "x-description": {
        "english": "Preferred date and time display pattern.",
        "russian": "Предпочитаемый шаблон отображения даты и времени."
      }
    },
    "cookie_accepted": {
      "type": "boolean",
      "x-label": {
        "english": "Cookie consent accepted",
        "russian": "Согласие на cookie принято"
      },
      "x-description": {
        "english": "True when the account has accepted the cookie notice.",
        "russian": "Истина, если учётная запись приняла уведомление о cookie."
      }
    },
    "user_agreement_accepted": {
      "type": "boolean",
      "x-label": {
        "english": "User agreement accepted",
        "russian": "Пользовательское соглашение принято"
      },
      "x-description": {
        "english": "True when the account has accepted the user agreement.",
        "russian": "Истина, если учётная запись приняла пользовательское соглашение."
      }
    },
    "user_agreement_version": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "User agreement version",
        "russian": "Версия пользовательского соглашения"
      },
      "x-description": {
        "english": "Version of the accepted user agreement. Null when none is recorded.",
        "russian": "Версия принятого пользовательского соглашения. Null, если версия не записана."
      }
    },
    "token_version": {
      "type": "integer",
      "x-label": {
        "english": "Session token version",
        "russian": "Версия токенов сессии"
      },
      "x-description": {
        "english": "Session epoch. Increasing it rejects every previously issued token on its next request.",
        "russian": "Эпоха сессии. Увеличение отклоняет каждый ранее выданный токен при следующем запросе."
      }
    },
    "group_id": {
      "type": "string",
      "format": "uuid",
      "x-label": {
        "english": "Group",
        "russian": "Группа"
      },
      "x-description": {
        "english": "Group affected by a group membership event. Present only on added_to_group and removed_from_group.",
        "russian": "Группа, затронутая событием членства в группе. Присутствует только в событиях added_to_group и removed_from_group."
      }
    },
    "group_name": {
      "type": "string",
      "x-label": {
        "english": "Group name",
        "russian": "Имя группы"
      },
      "x-description": {
        "english": "Machine name of the group affected by a group membership event. Present only on added_to_group and removed_from_group.",
        "russian": "Системное имя группы, затронутой событием членства в группе. Присутствует только в событиях added_to_group и removed_from_group."
      }
    },
    "group_display_name": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Group display name",
        "russian": "Отображаемое имя группы"
      },
      "x-description": {
        "english": "Optional display name of the group affected by a group membership event. Present only on added_to_group and removed_from_group.",
        "russian": "Необязательное отображаемое имя группы, затронутой событием членства в группе. Присутствует только в событиях added_to_group и removed_from_group."
      }
    }
  }
}
$users_user_schema$::jsonb,
    $users_user_example${"username":"a.ivanova","account_type":"standard","account_status":"active","email":"a.ivanova@example.com","first_name":"Anna","middle_name":"Petrovna","last_name":"Ivanova","display_name":"Anna Ivanova","mobile_phone":"+77011234567","gender":"f","is_staff":true,"manager_user_id":"550e8400-e29b-41d4-a716-446655440010","organization_id":"550e8400-e29b-41d4-a716-446655440020","position_id":null,"expires_at":null,"location_id":"00000000-0000-4000-8000-000000000001","preferred_language":"english","user_timezone":"GMT+5","preferred_date_time_format":"DD.MM.YYYY HH:mm","cookie_accepted":true,"user_agreement_accepted":true,"user_agreement_version":"1.0","token_version":1}$users_user_example$::jsonb,
    NULL,
    '0.28.13'
)
ON CONFLICT (object_key, schema_version) DO UPDATE SET
    core_schema = EXCLUDED.core_schema,
    example_core = EXCLUDED.example_core,
    change_note = EXCLUDED.change_note,
    introduced_in = EXCLUDED.introduced_in;

INSERT INTO app.process_procedures (
    id, procedure_key, object_key, action, activity_type,
    payload_format, schema_version, name, description,
    input_schema, output_schema, is_system
) VALUES
(
    '990e8400-e29b-41d4-a716-446655440021',
    'users.user.get',
    'users.user',
    'get',
    'system',
    'json',
    1,
    $pp_users_user_get_name${"english": "Get", "russian": "Получить"}$pp_users_user_get_name$::jsonb,
    $pp_users_user_get_description${"english": "Looks up a user by user id (priority 1), username (priority 2), or email (priority 3). Writes whether a user was found, the account fields, group ids, and custom answers.", "russian": "Ищет пользователя по id (приоритет 1), имени пользователя (приоритет 2) или email (приоритет 3). Записывает, найден ли пользователь, поля учётной записи, id групп и пользовательские ответы."}$pp_users_user_get_description$::jsonb,
    $pp_users_user_get_input$
[
  {
    "key": "target_id",
    "type": "user_id",
    "required": false,
    "source": "both",
    "label": {
      "english": "User ID",
      "russian": "ID пользователя"
    },
    "description": {
      "english": "User id. Lookup priority 1.",
      "russian": "ID пользователя. Приоритет поиска 1."
    }
  },
  {
    "key": "username",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Username",
      "russian": "Имя пользователя"
    },
    "description": {
      "english": "Username. Lookup priority 2.",
      "russian": "Имя пользователя. Приоритет поиска 2."
    }
  },
  {
    "key": "email",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Email",
      "russian": "Email"
    },
    "description": {
      "english": "Email address. Lookup priority 3.",
      "russian": "Адрес электронной почты. Приоритет поиска 3."
    }
  }
]
$pp_users_user_get_input$::jsonb,
    $pp_users_user_get_output$
[
  {
    "key": "found",
    "type": "boolean",
    "label": {
      "english": "Found",
      "russian": "Найден"
    },
    "description": {
      "english": "Whether a user matching the lookup was found.",
      "russian": "Найден ли пользователь по условиям поиска."
    },
    "example": true
  },
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "User ID",
      "russian": "ID пользователя"
    },
    "description": {
      "english": "User id.",
      "russian": "ID пользователя."
    },
    "example": "<uuid>"
  },
  {
    "key": "username",
    "type": "string",
    "label": {
      "english": "Username",
      "russian": "Имя пользователя"
    },
    "description": {
      "english": "Username.",
      "russian": "Имя пользователя."
    },
    "example": "a.ivanova"
  },
  {
    "key": "email",
    "type": "string",
    "label": {
      "english": "Email",
      "russian": "Email"
    },
    "description": {
      "english": "Email address.",
      "russian": "Адрес электронной почты."
    },
    "example": "a.ivanova@example.com"
  },
  {
    "key": "first_name",
    "type": "string",
    "label": {
      "english": "First name",
      "russian": "Имя"
    },
    "description": {
      "english": "First name.",
      "russian": "Имя."
    },
    "example": "Anna"
  },
  {
    "key": "middle_name",
    "type": "string",
    "label": {
      "english": "Middle name",
      "russian": "Отчество"
    },
    "description": {
      "english": "Middle name.",
      "russian": "Отчество."
    },
    "example": "Petrovna"
  },
  {
    "key": "last_name",
    "type": "string",
    "label": {
      "english": "Last name",
      "russian": "Фамилия"
    },
    "description": {
      "english": "Last name.",
      "russian": "Фамилия."
    },
    "example": "Ivanova"
  },
  {
    "key": "display_name",
    "type": "string",
    "label": {
      "english": "Display name",
      "russian": "Отображаемое имя"
    },
    "description": {
      "english": "Display name.",
      "russian": "Отображаемое имя."
    },
    "example": "Anna Ivanova"
  },
  {
    "key": "mobile_phone",
    "type": "string",
    "label": {
      "english": "Mobile phone",
      "russian": "Мобильный телефон"
    },
    "description": {
      "english": "Mobile phone number.",
      "russian": "Номер мобильного телефона."
    },
    "example": "+77011234567"
  },
  {
    "key": "gender",
    "type": "enum",
    "enum": [
      "m",
      "f",
      "n"
    ],
    "label": {
      "english": "Gender",
      "russian": "Пол"
    },
    "description": {
      "english": "Gender of the user.",
      "russian": "Пол пользователя."
    },
    "example": "f"
  },
  {
    "key": "account_status",
    "type": "enum",
    "enum": [
      "active",
      "disabled",
      "requires_user_action",
      "expired",
      "pending",
      "awaiting_activation"
    ],
    "label": {
      "english": "Account status",
      "russian": "Статус учётной записи"
    },
    "description": {
      "english": "Account status.",
      "russian": "Статус учётной записи."
    },
    "example": "active"
  },
  {
    "key": "is_active",
    "type": "boolean",
    "label": {
      "english": "Active",
      "russian": "Активен"
    },
    "description": {
      "english": "Whether the account status is active.",
      "russian": "Признак того, что статус учётной записи — active."
    },
    "example": true
  },
  {
    "key": "is_staff",
    "type": "boolean",
    "label": {
      "english": "Staff",
      "russian": "Сотрудник"
    },
    "description": {
      "english": "Whether the account is a staff account.",
      "russian": "Признак того, что учётная запись является сотрудником."
    },
    "example": false
  },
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
    "key": "position_id",
    "type": "uuid",
    "label": {
      "english": "Position",
      "russian": "Должность"
    },
    "description": {
      "english": "Position id from the positions reference dictionary.",
      "russian": "ID должности из справочника должностей."
    },
    "example": "<uuid>"
  },
  {
    "key": "manager_user_id",
    "type": "uuid",
    "label": {
      "english": "Manager",
      "russian": "Руководитель"
    },
    "description": {
      "english": "User id of the manager.",
      "russian": "ID пользователя-руководителя."
    },
    "example": "<uuid>"
  },
  {
    "key": "location_id",
    "type": "uuid",
    "label": {
      "english": "Location",
      "russian": "Местоположение"
    },
    "description": {
      "english": "Region id from the regions reference dictionary.",
      "russian": "ID региона из справочника регионов."
    },
    "example": "<uuid>"
  },
  {
    "key": "expires_at",
    "type": "date-time",
    "label": {
      "english": "Expires at",
      "russian": "Срок действия"
    },
    "description": {
      "english": "When the account expires.",
      "russian": "Когда истекает срок действия учётной записи."
    },
    "example": "2026-12-31T00:00:00Z"
  },
  {
    "key": "group_ids",
    "type": "array",
    "label": {
      "english": "Group IDs",
      "russian": "ID групп"
    },
    "description": {
      "english": "Group ids the user belongs to.",
      "russian": "ID групп, в которые входит пользователь."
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
$pp_users_user_get_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440022',
    'users.user.create',
    'users.user',
    'create',
    'system',
    'json',
    1,
    $pp_users_user_create_name${"english": "Create", "russian": "Создать"}$pp_users_user_create_name$::jsonb,
    $pp_users_user_create_description${"english": "Creates a standard account without a password (hashed_password = NULL). When account_status is omitted, the account defaults to awaiting_activation. The account joins role.users.registered. Custom answers are validated against the active user form. Emits users.user.created. Writes the new user id, username, and account status.", "russian": "Создаёт стандартную учётную запись без пароля (hashed_password = NULL). Если account_status не указан, статус по умолчанию — awaiting_activation. Учётная запись вступает в role.users.registered. Пользовательские ответы проверяются по активной форме пользователя. Публикует событие users.user.created. Записывает id нового пользователя, имя пользователя и статус учётной записи."}$pp_users_user_create_description$::jsonb,
    $pp_users_user_create_input$
[
  {
    "key": "username",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Username",
      "russian": "Имя пользователя"
    },
    "description": {
      "english": "Unique username of the new standard account.",
      "russian": "Уникальное имя пользователя новой стандартной учётной записи."
    }
  },
  {
    "key": "email",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Email",
      "russian": "Email"
    },
    "description": {
      "english": "Email address of the new standard account.",
      "russian": "Адрес электронной почты новой стандартной учётной записи."
    }
  },
  {
    "key": "first_name",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "First name",
      "russian": "Имя"
    },
    "description": {
      "english": "First name.",
      "russian": "Имя."
    }
  },
  {
    "key": "last_name",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Last name",
      "russian": "Фамилия"
    },
    "description": {
      "english": "Last name.",
      "russian": "Фамилия."
    }
  },
  {
    "key": "middle_name",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Middle name",
      "russian": "Отчество"
    },
    "description": {
      "english": "Middle name.",
      "russian": "Отчество."
    }
  },
  {
    "key": "mobile_phone",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Mobile phone",
      "russian": "Мобильный телефон"
    },
    "description": {
      "english": "Mobile phone number.",
      "russian": "Номер мобильного телефона."
    }
  },
  {
    "key": "gender",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "m",
      "f",
      "n"
    ],
    "label": {
      "english": "Gender",
      "russian": "Пол"
    },
    "description": {
      "english": "Gender of the user.",
      "russian": "Пол пользователя."
    }
  },
  {
    "key": "account_status",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "active",
      "disabled",
      "requires_user_action",
      "expired",
      "pending",
      "awaiting_activation"
    ],
    "label": {
      "english": "Account status",
      "russian": "Статус учётной записи"
    },
    "description": {
      "english": "Account status. Defaults to awaiting_activation when omitted.",
      "russian": "Статус учётной записи. Если не указан, используется awaiting_activation."
    }
  },
  {
    "key": "is_staff",
    "type": "boolean",
    "required": false,
    "source": "both",
    "label": {
      "english": "Staff",
      "russian": "Сотрудник"
    },
    "description": {
      "english": "Whether the account is a staff account.",
      "russian": "Признак того, что учётная запись является сотрудником."
    }
  },
  {
    "key": "organization_id",
    "type": "organization_id",
    "required": false,
    "source": "both",
    "label": {
      "english": "Organization ID",
      "russian": "ID организации"
    },
    "description": {
      "english": "Organization the account belongs to.",
      "russian": "Организация, к которой относится учётная запись."
    }
  },
  {
    "key": "position_id",
    "type": "reference",
    "required": false,
    "source": "both",
    "dictionary_id": "00000000-0000-0000-0000-000000000071",
    "dictionary_value_key": "id",
    "label": {
      "english": "Position",
      "russian": "Должность"
    },
    "description": {
      "english": "Position item from the positions reference dictionary.",
      "russian": "Элемент должности из справочника должностей."
    }
  },
  {
    "key": "manager_user_id",
    "type": "user_id",
    "required": false,
    "source": "both",
    "label": {
      "english": "Manager",
      "russian": "Руководитель"
    },
    "description": {
      "english": "User id of the manager.",
      "russian": "ID пользователя-руководителя."
    }
  },
  {
    "key": "location_id",
    "type": "reference",
    "required": false,
    "source": "both",
    "dictionary_id": "00000000-0000-0000-0000-000000000074",
    "dictionary_value_key": "id",
    "label": {
      "english": "Location",
      "russian": "Местоположение"
    },
    "description": {
      "english": "Region item from the regions reference dictionary.",
      "russian": "Элемент региона из справочника регионов."
    }
  },
  {
    "key": "expires_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Expires at",
      "russian": "Срок действия"
    },
    "description": {
      "english": "When the account expires.",
      "russian": "Когда истекает срок действия учётной записи."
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
$pp_users_user_create_input$::jsonb,
    $pp_users_user_create_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "User ID",
      "russian": "ID пользователя"
    },
    "description": {
      "english": "Id of the created user.",
      "russian": "ID созданного пользователя."
    },
    "example": "<uuid>"
  },
  {
    "key": "username",
    "type": "string",
    "label": {
      "english": "Username",
      "russian": "Имя пользователя"
    },
    "description": {
      "english": "Username of the created user.",
      "russian": "Имя созданного пользователя."
    },
    "example": "a.ivanova"
  },
  {
    "key": "account_status",
    "type": "enum",
    "enum": [
      "active",
      "disabled",
      "requires_user_action",
      "expired",
      "pending",
      "awaiting_activation"
    ],
    "label": {
      "english": "Account status",
      "russian": "Статус учётной записи"
    },
    "description": {
      "english": "Account status after creation.",
      "russian": "Статус учётной записи после создания."
    },
    "example": "awaiting_activation"
  }
]
$pp_users_user_create_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440023',
    'users.user.update',
    'users.user',
    'update',
    'system',
    'json',
    1,
    $pp_users_user_update_name${"english": "Update", "russian": "Обновить"}$pp_users_user_update_name$::jsonb,
    $pp_users_user_update_description${"english": "Patches a standard user identified by target_id. System accounts and bots are rejected. Supports core fields and custom user form answers. Emits the matching users.user.* events. Writes the user id and the account status after the update.", "russian": "Частично обновляет стандартного пользователя, id которого задаёт target_id. Системные учётные записи и боты отклоняются. Поддерживает основные поля и ответы пользовательской формы. Публикует соответствующие события users.user.*. Записывает id пользователя и статус учётной записи после обновления."}$pp_users_user_update_description$::jsonb,
    $pp_users_user_update_input$
[
  {
    "key": "target_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Target user ID",
      "russian": "ID целевого пользователя"
    },
    "description": {
      "english": "User id of the standard account to update.",
      "russian": "ID стандартной учётной записи, которую нужно обновить."
    }
  },
  {
    "key": "username",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Username",
      "russian": "Имя пользователя"
    },
    "description": {
      "english": "New username.",
      "russian": "Новое имя пользователя."
    }
  },
  {
    "key": "email",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Email",
      "russian": "Email"
    },
    "description": {
      "english": "New email address.",
      "russian": "Новый адрес электронной почты."
    }
  },
  {
    "key": "first_name",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "First name",
      "russian": "Имя"
    },
    "description": {
      "english": "New first name.",
      "russian": "Новое имя."
    }
  },
  {
    "key": "last_name",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Last name",
      "russian": "Фамилия"
    },
    "description": {
      "english": "New last name.",
      "russian": "Новая фамилия."
    }
  },
  {
    "key": "middle_name",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Middle name",
      "russian": "Отчество"
    },
    "description": {
      "english": "New middle name.",
      "russian": "Новое отчество."
    }
  },
  {
    "key": "mobile_phone",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Mobile phone",
      "russian": "Мобильный телефон"
    },
    "description": {
      "english": "New mobile phone number.",
      "russian": "Новый номер мобильного телефона."
    }
  },
  {
    "key": "gender",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "m",
      "f",
      "n"
    ],
    "label": {
      "english": "Gender",
      "russian": "Пол"
    },
    "description": {
      "english": "Gender of the user.",
      "russian": "Пол пользователя."
    }
  },
  {
    "key": "account_status",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "active",
      "disabled",
      "requires_user_action",
      "expired",
      "pending",
      "awaiting_activation"
    ],
    "label": {
      "english": "Account status",
      "russian": "Статус учётной записи"
    },
    "description": {
      "english": "New account status.",
      "russian": "Новый статус учётной записи."
    }
  },
  {
    "key": "is_staff",
    "type": "boolean",
    "required": false,
    "source": "both",
    "label": {
      "english": "Staff",
      "russian": "Сотрудник"
    },
    "description": {
      "english": "Whether the account is a staff account.",
      "russian": "Признак того, что учётная запись является сотрудником."
    }
  },
  {
    "key": "organization_id",
    "type": "organization_id",
    "required": false,
    "source": "both",
    "label": {
      "english": "Organization ID",
      "russian": "ID организации"
    },
    "description": {
      "english": "Organization the account belongs to.",
      "russian": "Организация, к которой относится учётная запись."
    }
  },
  {
    "key": "position_id",
    "type": "reference",
    "required": false,
    "source": "both",
    "dictionary_id": "00000000-0000-0000-0000-000000000071",
    "dictionary_value_key": "id",
    "label": {
      "english": "Position",
      "russian": "Должность"
    },
    "description": {
      "english": "Position item from the positions reference dictionary.",
      "russian": "Элемент должности из справочника должностей."
    }
  },
  {
    "key": "manager_user_id",
    "type": "user_id",
    "required": false,
    "source": "both",
    "label": {
      "english": "Manager",
      "russian": "Руководитель"
    },
    "description": {
      "english": "User id of the manager.",
      "russian": "ID пользователя-руководителя."
    }
  },
  {
    "key": "location_id",
    "type": "reference",
    "required": false,
    "source": "both",
    "dictionary_id": "00000000-0000-0000-0000-000000000074",
    "dictionary_value_key": "id",
    "label": {
      "english": "Location",
      "russian": "Местоположение"
    },
    "description": {
      "english": "Region item from the regions reference dictionary.",
      "russian": "Элемент региона из справочника регионов."
    }
  },
  {
    "key": "expires_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Expires at",
      "russian": "Срок действия"
    },
    "description": {
      "english": "When the account expires.",
      "russian": "Когда истекает срок действия учётной записи."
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
$pp_users_user_update_input$::jsonb,
    $pp_users_user_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "User ID",
      "russian": "ID пользователя"
    },
    "description": {
      "english": "Id of the updated user.",
      "russian": "ID обновлённого пользователя."
    },
    "example": "<uuid>"
  },
  {
    "key": "account_status",
    "type": "enum",
    "enum": [
      "active",
      "disabled",
      "requires_user_action",
      "expired",
      "pending",
      "awaiting_activation"
    ],
    "label": {
      "english": "Account status",
      "russian": "Статус учётной записи"
    },
    "description": {
      "english": "Account status after the update.",
      "russian": "Статус учётной записи после обновления."
    },
    "example": "active"
  }
]
$pp_users_user_update_output$::jsonb,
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

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.29.10',
        'Adds app.users_standard_profiles.position_id (UUID, ON DELETE SET NULL to app.reference_dictionary_items) and idx_users_standard_profiles_position_id. Copies a positions-dictionary UUID from answers.position into position_id when that column is NULL, then removes the position key. Replaces form-user1 v1 with the unified user profile definition and rewrites other user form versions so organization_id is a linked organizations reference, manager_user_id uses the person_picker widget, and position_id is a linked positions reference, with the basic-information and contact-information sections when they are missing. Syncs work_item_form_version_dictionaries for every user form version. users.user schema version 1 adds optional position_id and keeps introduced_in 0.28.13. users.user.get writes position_id. users.user.create and users.user.update accept optional position_id. Replaces form-bot1 v1 and upgrades other bot form versions with section_identity, widths, and the person_picker widget on accountable_user_id. Upgrades organization form versions so region_id is a linked regions reference (00000000-0000-0000-0000-000000000074), fills missing default widths, inserts section_basic_info, section_addresses, section_contact_info, and section_notes when they are missing, and syncs work_item_form_version_dictionaries for region_id.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.29.10', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
