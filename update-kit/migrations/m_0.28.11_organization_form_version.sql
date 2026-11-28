-- Version: 0.28.11
-- Description: Pin each organization to a work item form version. Add app.organizations.form_version_id, a RESTRICT foreign key to app.work_item_form_versions, an index, and backfill existing rows from the region's current active organization form. Convert app.work_item_forms.work_item_kind to VARCHAR(64) with chk_work_item_forms_kind_format, replace app.work_item_id_prefix with the literal 'sr-' in app.tgr_service_requests_assign_number(), and drop app.work_item_id_prefix and app.work_item_kind. Add app.service_requests.kb_article_id (nullable UUID referencing app.kb_articles ON DELETE SET NULL), update the work.service_request v1 event object schema with kb_article_id, and update the work.service_request.create procedure row with an optional kb_article input. Add app.reference_dictionaries, app.reference_dictionary_items, and app.work_item_form_version_dictionaries tables, triggers, and indexes. Seed adminReference:dictionaries:* permissions and grant them to sysadmins, role.adminReference.admin, and role.adminReference.editor, and grant adminReference:dictionaries:read:all to role.adminReference.auditor. Drop app.users_standard_profiles.position. Add app.users_standard_profiles.answers and form_version_id, fk_users_standard_profiles_form_version_id, idx_users_standard_profiles_form_version_id, and uq_work_item_forms_single_user. Seed the positions dictionary and the default user form v1, link the position field to that dictionary, and backfill users_standard_profiles.form_version_id.
-- Backend file: m_0.28.11_organization_form_version.sql
-- Destructive-affects: app.work_item_forms.work_item_kind constraint recreation, app.work_item_id_prefix function, app.work_item_kind enum type, COLUMN app.users_standard_profiles.position
-- Destructive-data-loss: values of app.users_standard_profiles.position (free-text job titles are dropped and are not copied into answers; the positions dictionary is seeded empty). app.work_item_forms.work_item_kind values are preserved in-place via USING work_item_kind::text; app.tgr_service_requests_assign_number uses literal 'sr-'
--
-- Changes in v0.28.11:
-- - app.organizations.form_version_id UUID. NULL means the product skeleton applies.
-- - fk_organizations_form_version_id references app.work_item_form_versions(id) ON DELETE RESTRICT.
-- - idx_organizations_form_version_id on app.organizations (form_version_id).
-- - COMMENT ON COLUMN app.organizations.form_version_id, and app.organizations.answers now says answers are validated against the pinned form_version_id (or the organization skeleton when form_version_id is NULL).
-- - Existing organizations are backfilled to their region's current active organization form version when that version is set.
-- - app.work_item_forms.work_item_kind is VARCHAR(64) with chk_work_item_forms_kind_format (^[a-z][a-z0-9_]{0,63}$). chk_work_item_forms_catalog_service_kind and chk_work_item_forms_region_kind compare plain text.
-- - app.tgr_service_requests_assign_number() uses the literal 'sr-' prefix. Dropped app.work_item_id_prefix(app.work_item_kind) and the app.work_item_kind enum.
-- - COMMENT ON TYPE app.work_item_status no longer names app.work_item_kind.
-- - app.service_requests.kb_article_id UUID REFERENCES app.kb_articles(id) ON DELETE SET NULL.
-- - work.service_request event object schema version 1 required, properties, and example_core include kb_article_id.
-- - work.service_request.create procedure description and input_schema include optional kb_article.
-- - schema_version set to 0.28.11.
-- - app.reference_dictionaries, app.reference_dictionary_items, and app.work_item_form_version_dictionaries tables, triggers, and indexes.
-- - adminReference:dictionaries:* permissions and group grants for role.adminReference.admin, role.adminReference.editor, role.adminReference.auditor, and sysadmins.
-- - Dropped app.users_standard_profiles.position. Stored free-text job titles are not copied forward.
-- - app.users_standard_profiles.answers JSONB NOT NULL DEFAULT '{}' and form_version_id UUID.
-- - fk_users_standard_profiles_form_version_id references app.work_item_form_versions(id) ON DELETE RESTRICT.
-- - idx_users_standard_profiles_form_version_id and uq_work_item_forms_single_user (at most one user form).
-- - Seed the empty system dictionary positions and the default user form v1, link the position field to that dictionary, and backfill users_standard_profiles.form_version_id where it is NULL.

BEGIN;

ALTER TABLE app.organizations ADD COLUMN IF NOT EXISTS form_version_id UUID;

-- Deferred FK: app.organizations is created earlier than app.work_item_form_versions.
-- RESTRICT prevents deleting a form version still referenced by an organization.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fk_organizations_form_version_id'
          AND conrelid = 'app.organizations'::regclass
    ) THEN
        ALTER TABLE app.organizations
            ADD CONSTRAINT fk_organizations_form_version_id
            FOREIGN KEY (form_version_id)
            REFERENCES app.work_item_form_versions(id) ON DELETE RESTRICT;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_organizations_form_version_id
    ON app.organizations USING btree (form_version_id);

COMMENT ON COLUMN app.organizations.form_version_id IS 'Pinned work item form version used to render and validate this organization. NULL means the product skeleton applies. ON DELETE RESTRICT prevents deleting a form version still referenced by an organization.';
COMMENT ON COLUMN app.organizations.answers IS 'Custom regional form answers as {fieldKey: value}. Validated against the pinned form_version_id (or the organization skeleton when form_version_id is NULL).';

-- Prefix and width are product-owned ('sr-' + 6-char base36 via app.int_to_base36_6).
-- Replaced before app.work_item_id_prefix and app.work_item_kind are dropped.
CREATE OR REPLACE FUNCTION app.tgr_service_requests_assign_number()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.request_number IS NOT NULL AND btrim(NEW.request_number) <> '' THEN
        RETURN NEW;
    END IF;

    NEW.request_number := 'sr-' || app.int_to_base36_6(nextval('app.seq_service_request_number'));
    RETURN NEW;
END;
$$;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM pg_type t
        JOIN pg_namespace n ON n.oid = t.typnamespace
        WHERE n.nspname = 'app' AND t.typname = 'work_item_kind'
    ) THEN
        EXECUTE 'DROP FUNCTION IF EXISTS app.work_item_id_prefix(app.work_item_kind)';
    END IF;
END $$;

ALTER TABLE app.work_item_forms DROP CONSTRAINT IF EXISTS chk_work_item_forms_catalog_service_kind;
ALTER TABLE app.work_item_forms DROP CONSTRAINT IF EXISTS chk_work_item_forms_region_kind;
ALTER TABLE app.work_item_forms DROP CONSTRAINT IF EXISTS chk_work_item_forms_kind_format;
ALTER TABLE app.work_item_forms
    ALTER COLUMN work_item_kind TYPE VARCHAR(64) USING work_item_kind::text;
ALTER TABLE app.work_item_forms
    ADD CONSTRAINT chk_work_item_forms_kind_format
        CHECK (work_item_kind ~ '^[a-z][a-z0-9_]{0,63}$'),
    ADD CONSTRAINT chk_work_item_forms_catalog_service_kind
        CHECK (service_id IS NULL OR work_item_kind = 'service_request'),
    ADD CONSTRAINT chk_work_item_forms_region_kind
        CHECK ((work_item_kind = 'organization' AND region_id IS NOT NULL) OR (work_item_kind <> 'organization' AND region_id IS NULL));

DROP TYPE IF EXISTS app.work_item_kind;

COMMENT ON TYPE app.work_item_status IS
    'Practice-neutral lifecycle status for a work item: new, in_progress, paused, resolved, reopened, closed, cancelled, failed. Reusable across work item practices (service_request, incident, problem, change, release) even though only service_request has a table today.';

UPDATE app.organizations o
SET form_version_id = f.current_version_id
FROM app.work_item_forms f
WHERE f.work_item_kind = 'organization'
  AND f.region_id = o.region_id
  AND f.current_version_id IS NOT NULL
  AND o.form_version_id IS NULL;

ALTER TABLE app.service_requests
    ADD COLUMN IF NOT EXISTS kb_article_id UUID REFERENCES app.kb_articles(id) ON DELETE SET NULL;

COMMENT ON COLUMN app.service_requests.kb_article_id IS
    'Optional linked KB article. ON DELETE SET NULL.';

INSERT INTO app.event_object_schemas (
    object_key, schema_version, core_schema, example_core, change_note, introduced_in
) VALUES (
    'work.service_request',
    1,
    $work_sr_schema${
  "type": "object",
  "additionalProperties": false,
  "required": [
    "request_number",
    "service_id",
    "form_version_id",
    "status",
    "approval_status",
    "urgency",
    "impact",
    "priority",
    "title",
    "description",
    "kb_article_id",
    "requester_user_id",
    "requested_for_user_id",
    "assigned_group_id",
    "assigned_user_id",
    "watch_list",
    "pause_reason",
    "estimated_minutes",
    "actual_minutes"
  ],
  "properties": {
    "request_number": {
      "type": "string",
      "x-label": {
        "english": "Request number",
        "russian": "Номер заявки"
      }
    },
    "service_id": {
      "type": "string",
      "format": "uuid",
      "x-label": {
        "english": "Service ID",
        "russian": "ID услуги"
      }
    },
    "form_version_id": {
      "type": "string",
      "format": "uuid",
      "x-label": {
        "english": "Form version ID",
        "russian": "ID версии формы"
      }
    },
    "status": {
      "type": "string",
      "enum": [
        "new",
        "in_progress",
        "paused",
        "resolved",
        "reopened",
        "closed",
        "cancelled",
        "failed"
      ],
      "x-label": {
        "english": "Status",
        "russian": "Статус"
      }
    },
    "approval_status": {
      "type": "string",
      "enum": [
        "not_required",
        "pending",
        "approved",
        "rejected"
      ],
      "x-label": {
        "english": "Approval status",
        "russian": "Статус согласования"
      }
    },
    "urgency": {
      "type": "string",
      "enum": [
        "low",
        "medium",
        "high",
        "critical"
      ],
      "x-label": {
        "english": "Urgency",
        "russian": "Срочность"
      }
    },
    "impact": {
      "type": [
        "string",
        "null"
      ],
      "enum": [
        "low",
        "medium",
        "high",
        "critical",
        null
      ],
      "x-label": {
        "english": "Impact",
        "russian": "Влияние"
      }
    },
    "priority": {
      "type": [
        "integer",
        "null"
      ],
      "x-label": {
        "english": "Priority",
        "russian": "Приоритет"
      }
    },
    "title": {
      "type": "string",
      "x-label": {
        "english": "Title",
        "russian": "Заголовок"
      }
    },
    "description": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Description",
        "russian": "Описание"
      }
    },
    "kb_article_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "KB article",
        "russian": "Статья базы знаний"
      }
    },
    "requester_user_id": {
      "type": "string",
      "format": "uuid",
      "x-label": {
        "english": "Requester",
        "russian": "Заявитель"
      }
    },
    "requested_for_user_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Recipient",
        "russian": "Получатель"
      }
    },
    "assigned_group_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Assigned group",
        "russian": "Назначенная группа"
      }
    },
    "assigned_user_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Assigned specialist",
        "russian": "Назначенный специалист"
      }
    },
    "watch_list": {
      "type": "array",
      "items": {
        "type": "string",
        "format": "uuid"
      },
      "x-label": {
        "english": "Watch list",
        "russian": "Список наблюдателей"
      }
    },
    "pause_reason": {
      "type": [
        "string",
        "null"
      ],
      "enum": [
        "awaiting_requester",
        "awaiting_third_party",
        "scheduled",
        "other",
        null
      ],
      "x-label": {
        "english": "Pause reason",
        "russian": "Причина паузы"
      }
    },
    "estimated_minutes": {
      "type": [
        "integer",
        "null"
      ],
      "x-label": {
        "english": "Estimated minutes",
        "russian": "Плановое время (мин)"
      }
    },
    "actual_minutes": {
      "type": [
        "integer",
        "null"
      ],
      "x-label": {
        "english": "Actual minutes",
        "russian": "Фактическое время (мин)"
      }
    }
  }
}$work_sr_schema$::jsonb,
    $work_sr_example${"request_number": "sr-00012k", "service_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "form_version_id": "9e4a1d36-8c0f-4b53-9e27-4a8d0c3f6b92", "status": "in_progress", "approval_status": "not_required", "urgency": "high", "impact": "medium", "priority": 2, "title": "VPN access for a new hire", "description": "The requester needs VPN access on the first day.", "kb_article_id": null, "requester_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "requested_for_user_id": null, "assigned_group_id": "c3b1e8a4-6d2f-4a91-8e55-0b7c2d4f1a63", "assigned_user_id": "1b9e4c72-5a30-4d8f-9c16-2e7a0b5d3f84", "watch_list": [], "pause_reason": null, "estimated_minutes": 60, "actual_minutes": null}$work_sr_example$::jsonb,
    NULL,
    '0.28.2'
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
    '990e8400-e29b-41d4-a716-446655440001',
    'work.service_request.create',
    'work.service_request',
    'create',
    'system',
    'json',
    1,
    $pp_work_service_request_create_name${"english": "Create", "russian": "Создать"}$pp_work_service_request_create_name$::jsonb,
    $pp_work_service_request_create_description${"english": "Creates a service request from a title, urgency, and optional description, impact, priority, assignee (user), fulfillment group, watch list, and KB article. Writes the new request id, its human-readable number, and the status after creation.", "russian": "Создаёт сервисный запрос по заголовку, срочности и необязательным описанию, влиянию, приоритету, исполнителю (учётная запись), группе исполнения, списку наблюдателей и статье БЗ. Записывает id нового запроса, его читаемый номер и статус после создания."}$pp_work_service_request_create_description$::jsonb,
    $pp_work_service_request_create_input$
[
  {
    "key": "title",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Title",
      "russian": "Заголовок"
    },
    "description": {
      "english": "Short title of the service request.",
      "russian": "Краткий заголовок сервисного запроса."
    }
  },
  {
    "key": "description",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Description",
      "russian": "Описание"
    },
    "description": {
      "english": "Detailed description of the request.",
      "russian": "Подробное описание запроса."
    }
  },
  {
    "key": "urgency",
    "type": "enum",
    "required": true,
    "source": "both",
    "enum": [
      "low",
      "medium",
      "high",
      "critical"
    ],
    "label": {
      "english": "Urgency",
      "russian": "Срочность"
    },
    "description": {
      "english": "Urgency level.",
      "russian": "Уровень срочности."
    }
  },
  {
    "key": "impact",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "low",
      "medium",
      "high",
      "critical"
    ],
    "label": {
      "english": "Impact",
      "russian": "Влияние"
    },
    "description": {
      "english": "Impact level.",
      "russian": "Уровень влияния."
    }
  },
  {
    "key": "priority",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "calculated",
      "1",
      "2",
      "3",
      "4",
      "5"
    ],
    "label": {
      "english": "Priority",
      "russian": "Приоритет"
    },
    "description": {
      "english": "Priority level.",
      "russian": "Уровень приоритета."
    }
  },
  {
    "key": "assignee",
    "type": "assignee",
    "required": false,
    "source": "literal_only",
    "label": {
      "english": "Assignee",
      "russian": "Исполнитель"
    },
    "description": {
      "english": "Sets the assigned user only. A user account, or a participant that resolves to a user. A group or a group participant is rejected.",
      "russian": "Задаёт только назначенного пользователя. Учётная запись или участник, который разрешается в учётную запись. Группа или участник, который разрешается в группу, отклоняется."
    }
  },
  {
    "key": "fulfillment_group",
    "type": "assignee_group",
    "required": false,
    "source": "literal_only",
    "label": {
      "english": "Fulfillment group",
      "russian": "Группа исполнения"
    },
    "description": {
      "english": "Support group responsible for the request. A group, or a participant that resolves to a group. A user is rejected.",
      "russian": "Группа поддержки, ответственная за заявку. Группа или участник, который разрешается в группу. Учётная запись отклоняется."
    }
  },
  {
    "key": "watch_list",
    "type": "watch_list",
    "required": false,
    "source": "literal_only",
    "label": {
      "english": "Watch list",
      "russian": "Список наблюдателей"
    },
    "description": {
      "english": "Accounts that follow the request. Each entry is a user or a participant that resolves to a user. On create, entries are merged with the order watch list. On update, the list replaces the stored watch list.",
      "russian": "Учётные записи, которые следят за заявкой. Каждый элемент — учётная запись или участник, который разрешается в учётную запись. При создании список объединяется со списком наблюдателей заказа. При обновлении список заменяет сохранённый."
    }
  },
  {
    "key": "estimated_minutes",
    "type": "integer",
    "required": false,
    "source": "both",
    "label": {
      "english": "Estimated time",
      "russian": "Плановое время"
    },
    "description": {
      "english": "Estimated work time for the service request itself (in minutes).",
      "russian": "Плановое рабочее время по самому сервисному запросу (в минутах)."
    }
  },
  {
    "key": "kb_article",
    "type": "kb_article",
    "required": false,
    "source": "literal_only",
    "label": {
      "english": "KB article",
      "russian": "Статья БЗ"
    },
    "description": {
      "english": "Published Knowledge Base article linked to the service request.",
      "russian": "Опубликованная статья базы знаний, привязанная к сервисному запросу."
    }
  }
]
$pp_work_service_request_create_input$::jsonb,
    $pp_work_service_request_create_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Service request ID",
      "russian": "ID сервисного запроса"
    },
    "description": {
      "english": "UUID of the created service request.",
      "russian": "UUID созданного сервисного запроса."
    },
    "example": "<uuid>"
  },
  {
    "key": "request_number",
    "type": "string",
    "label": {
      "english": "Request number",
      "russian": "Номер запроса"
    },
    "description": {
      "english": "Human-readable reference (sr-XXXXXX).",
      "russian": "Читаемый номер запроса (sr-XXXXXX)."
    },
    "example": "sr-000105"
  },
  {
    "key": "status",
    "type": "enum",
    "enum": [
      "new",
      "in_progress",
      "paused",
      "resolved",
      "reopened",
      "closed",
      "cancelled",
      "failed"
    ],
    "label": {
      "english": "Status",
      "russian": "Статус"
    },
    "description": {
      "english": "Lifecycle status after creation.",
      "russian": "Статус после создания."
    },
    "example": "new"
  }
]
$pp_work_service_request_create_output$::jsonb,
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
-- Reference Dictionaries (flat-first, tree-ready) and Form Version Links
-- ===========================================================================

CREATE TABLE IF NOT EXISTS app.reference_dictionaries (
    dictionary_id  UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    code           VARCHAR(64) NOT NULL,
    structure_type VARCHAR(16) NOT NULL DEFAULT 'flat',
    sort_mode      VARCHAR(16) NOT NULL DEFAULT 'alphabetical',
    is_active      BOOLEAN NOT NULL DEFAULT true,
    is_system      BOOLEAN NOT NULL DEFAULT false,
    owner_id       UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    translations   JSONB NOT NULL DEFAULT '{}'::jsonb,
    created_by     UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    updated_by     UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_reference_dictionaries_code
        UNIQUE (code),
    CONSTRAINT chk_reference_dictionaries_code_format
        CHECK (code ~ '^[a-z0-9][a-z0-9_-]{0,63}$'),
    CONSTRAINT chk_reference_dictionaries_structure_type
        CHECK (structure_type IN ('flat', 'tree')),
    CONSTRAINT chk_reference_dictionaries_sort_mode
        CHECK (sort_mode IN ('alphabetical', 'manual')),
    CONSTRAINT chk_reference_dictionaries_translations_object
        CHECK (jsonb_typeof(translations) = 'object')
);

COMMENT ON TABLE app.reference_dictionaries IS
    'User- and system-defined reference dictionaries (flat lists and future hierarchical trees) consumable by dynamic forms.';

DROP TRIGGER IF EXISTS tgr_reference_dictionaries_set_updated_at ON app.reference_dictionaries;
CREATE TRIGGER tgr_reference_dictionaries_set_updated_at
BEFORE UPDATE ON app.reference_dictionaries
FOR EACH ROW EXECUTE FUNCTION app.tgr_set_updated_at();

CREATE TABLE IF NOT EXISTS app.reference_dictionary_items (
    item_id        UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    dictionary_id  UUID NOT NULL REFERENCES app.reference_dictionaries(dictionary_id) ON DELETE CASCADE,
    parent_item_id UUID REFERENCES app.reference_dictionary_items(item_id) ON DELETE RESTRICT,
    code           VARCHAR(64) NOT NULL,
    translations   JSONB NOT NULL DEFAULT '{}'::jsonb,
    sort_order     INTEGER NOT NULL DEFAULT 0,
    is_active      BOOLEAN NOT NULL DEFAULT true,
    created_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    updated_at     TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_reference_dictionary_items_code
        UNIQUE (dictionary_id, code),
    CONSTRAINT chk_reference_dictionary_items_code_format
        CHECK (code ~ '^[a-zA-Z0-9][a-zA-Z0-9_.-]{0,63}$'),
    CONSTRAINT chk_reference_dictionary_items_translations_object
        CHECK (jsonb_typeof(translations) = 'object'),
    CONSTRAINT chk_reference_dictionary_items_no_self_parent
        CHECK (parent_item_id IS NULL OR parent_item_id <> item_id)
);

COMMENT ON TABLE app.reference_dictionary_items IS
    'Selectable items belonging to a reference dictionary. item_id is immutable and referenced by linked form answers.';

DROP TRIGGER IF EXISTS tgr_reference_dictionary_items_set_updated_at ON app.reference_dictionary_items;
CREATE TRIGGER tgr_reference_dictionary_items_set_updated_at
BEFORE UPDATE ON app.reference_dictionary_items
FOR EACH ROW EXECUTE FUNCTION app.tgr_set_updated_at();

CREATE TABLE IF NOT EXISTS app.work_item_form_version_dictionaries (
    form_version_id UUID NOT NULL REFERENCES app.work_item_form_versions(id) ON DELETE CASCADE,
    field_key       VARCHAR(64) NOT NULL,
    dictionary_id   UUID NOT NULL REFERENCES app.reference_dictionaries(dictionary_id) ON DELETE RESTRICT,
    binding_mode    VARCHAR(16) NOT NULL DEFAULT 'linked',
    multiple        BOOLEAN NOT NULL DEFAULT false,
    PRIMARY KEY (form_version_id, field_key),
    CONSTRAINT chk_wif_version_dictionaries_binding_mode
        CHECK (binding_mode IN ('linked', 'snapshot'))
);

COMMENT ON TABLE app.work_item_form_version_dictionaries IS
    'Tracks which dynamic form versions bind which reference dictionaries, powering dictionary usage inspection and preventing deletion of in-use dictionaries.';

-- ===========================================================================
-- Reference Dictionaries
-- ===========================================================================

CREATE INDEX IF NOT EXISTS idx_reference_dictionaries_owner_id
    ON app.reference_dictionaries USING btree (owner_id)
    WHERE owner_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_reference_dictionaries_is_active
    ON app.reference_dictionaries USING btree (is_active);

CREATE INDEX IF NOT EXISTS idx_reference_dictionary_items_dict_sort
    ON app.reference_dictionary_items USING btree (dictionary_id, sort_order, code);

CREATE INDEX IF NOT EXISTS idx_reference_dictionary_items_parent
    ON app.reference_dictionary_items USING btree (parent_item_id)
    WHERE parent_item_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_wif_version_dictionaries_dict_id
    ON app.work_item_form_version_dictionaries USING btree (dictionary_id);

INSERT INTO app.permissions (permission_key, module, description) VALUES
('adminReference:dictionaries:read:all',         'adminReference', 'Read all reference dictionaries'),
('adminReference:dictionaries:read:own',         'adminReference', 'Read own reference dictionaries'),
('adminReference:dictionaries:create:all',       'adminReference', 'Create reference dictionaries'),
('adminReference:dictionaries:update:all',       'adminReference', 'Update all reference dictionaries'),
('adminReference:dictionaries:update:own',       'adminReference', 'Update own reference dictionaries'),
('adminReference:dictionaries:delete:all',       'adminReference', 'Delete unused reference dictionaries'),
('adminReference:dictionaries:change_owner:all', 'adminReference', 'Change owner for reference dictionaries')
ON CONFLICT (permission_key) DO NOTHING;

-- granted_by is the seeded admin principal (app.users.username = 'admin'), the same row 09_authorization.sql records.
DO $$
DECLARE
    sys_user_id UUID;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'Reference dictionary permission grant failed: system admin user (username=admin) not found.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, p.permission_key, sys_user_id
    FROM app.groups g
    CROSS JOIN app.permissions p
    WHERE g.group_name IN ('sysadmins', 'role.adminReference.admin', 'role.adminReference.editor')
      AND p.permission_key IN (
          'adminReference:dictionaries:read:all',
          'adminReference:dictionaries:read:own',
          'adminReference:dictionaries:create:all',
          'adminReference:dictionaries:update:all',
          'adminReference:dictionaries:update:own',
          'adminReference:dictionaries:delete:all',
          'adminReference:dictionaries:change_owner:all'
      )
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminReference:dictionaries:read:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name = 'role.adminReference.auditor'
    ON CONFLICT DO NOTHING;
END $$;

-- ---------------------------------------------------------------------------
-- User profile pin, positions dictionary, and default user form v1
-- ---------------------------------------------------------------------------

ALTER TABLE app.users_standard_profiles DROP COLUMN IF EXISTS position;

ALTER TABLE app.users_standard_profiles
    ADD COLUMN IF NOT EXISTS answers JSONB NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE app.users_standard_profiles
    ADD COLUMN IF NOT EXISTS form_version_id UUID;

COMMENT ON COLUMN app.users_standard_profiles.answers IS
  'Custom field answers keyed by field key from the user profile''s pinned form version (app.users_standard_profiles.form_version_id).';
COMMENT ON COLUMN app.users_standard_profiles.form_version_id IS
  'Work item form version this user profile is currently pinned to. NULL means the default user skeleton applies. Advances only on explicit forward migration.';

-- Deferred FK: app.users_standard_profiles is created earlier than app.work_item_form_versions.
-- RESTRICT prevents deleting a form version still referenced by a user profile.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fk_users_standard_profiles_form_version_id'
          AND conrelid = 'app.users_standard_profiles'::regclass
    ) THEN
        ALTER TABLE app.users_standard_profiles
            ADD CONSTRAINT fk_users_standard_profiles_form_version_id
            FOREIGN KEY (form_version_id)
            REFERENCES app.work_item_form_versions(id) ON DELETE RESTRICT;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_users_standard_profiles_form_version_id
    ON app.users_standard_profiles USING btree (form_version_id);

-- At most one user form per installation.
CREATE UNIQUE INDEX IF NOT EXISTS uq_work_item_forms_single_user
    ON app.work_item_forms (work_item_kind)
    WHERE (work_item_kind = 'user');

-- =============================================================================
-- System Reference Dictionary (positions) and Default User Form (v1)
-- =============================================================================
-- created_by is NOT NULL on app.work_item_forms and app.work_item_form_versions
-- and has no default, so both rows record the seeded admin principal.
-- current_version_id stays NULL until the active version row exists
-- (tgr_work_item_forms_validate_current_version).

INSERT INTO app.reference_dictionaries (
    dictionary_id, code, structure_type, sort_mode, is_active, is_system,
    owner_id, translations, created_by, updated_by
) VALUES (
    '00000000-0000-0000-0000-000000000071',
    'positions',
    'flat',
    'alphabetical',
    true,
    true,
    '550e8400-e29b-41d4-a716-446655440001',
    $dict_pos${"english":{"name":"Positions","description":"Employee job titles and positions"},"russian":{"name":"Должности","description":"Должности и специальности сотрудников"}}$dict_pos$::jsonb,
    '550e8400-e29b-41d4-a716-446655440001',
    '550e8400-e29b-41d4-a716-446655440001'
)
ON CONFLICT (code) DO UPDATE SET
    is_system = EXCLUDED.is_system,
    translations = EXCLUDED.translations;

INSERT INTO app.work_item_forms (
    id, form_id, work_item_kind, name, current_version_id,
    owner_user_id, created_by, updated_by
) VALUES (
    '00000000-0000-0000-0000-000000000072',
    'form-user1',
    'user',
    'User profile',
    NULL,
    '550e8400-e29b-41d4-a716-446655440001',
    '550e8400-e29b-41d4-a716-446655440001',
    '550e8400-e29b-41d4-a716-446655440001'
)
ON CONFLICT (id) DO NOTHING;

INSERT INTO app.work_item_form_versions (
    id, form_id, version_number, status, definition,
    published_at, published_by, created_by
) VALUES (
    '00000000-0000-0000-0000-000000000073',
    '00000000-0000-0000-0000-000000000072',
    1,
    'active'::app.work_item_form_version_status,
    $user_form_v1${
  "form": {
    "fields": [
      {
        "key": "username",
        "type": "text",
        "required": true,
        "section": "core",
        "label": { "english": "username", "russian": "имя пользователя" },
        "maxLength": 50
      },
      {
        "key": "first_name",
        "type": "text",
        "required": true,
        "section": "core",
        "label": { "english": "first name", "russian": "имя" },
        "maxLength": 50
      },
      {
        "key": "middle_name",
        "type": "text",
        "required": false,
        "section": "core",
        "label": { "english": "middle name", "russian": "отчество" },
        "enabled": true,
        "maxLength": 50
      },
      {
        "key": "last_name",
        "type": "text",
        "required": true,
        "section": "core",
        "label": { "english": "last name", "russian": "фамилия" },
        "maxLength": 50
      },
      {
        "key": "gender",
        "type": "select",
        "required": false,
        "section": "core",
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
        "key": "manager_user_id",
        "type": "select",
        "required": false,
        "section": "core",
        "label": { "english": "manager", "russian": "руководитель" },
        "enabled": true
      },
      {
        "key": "organization_id",
        "type": "select",
        "required": false,
        "section": "core",
        "label": { "english": "organization", "russian": "организация" },
        "enabled": true
      },
      {
        "key": "email",
        "type": "text",
        "required": true,
        "section": "core",
        "label": { "english": "email", "russian": "электронная почта" },
        "maxLength": 255
      },
      {
        "key": "mobile_phone",
        "type": "text",
        "required": false,
        "section": "core",
        "label": { "english": "mobile phone", "russian": "мобильный телефон" },
        "enabled": true,
        "maxLength": 15
      },
      {
        "key": "position",
        "type": "reference",
        "required": false,
        "section": "custom",
        "width": 100,
        "label": { "english": "position", "russian": "должность" },
        "dictionaryId": "00000000-0000-0000-0000-000000000071",
        "bindingMode": "linked",
        "multiple": false
      }
    ]
  },
  "allowRequesterUrgency": false
}$user_form_v1$::jsonb,
    NOW(),
    '550e8400-e29b-41d4-a716-446655440001',
    '550e8400-e29b-41d4-a716-446655440001'
)
ON CONFLICT (id) DO NOTHING;

UPDATE app.work_item_forms
SET current_version_id = '00000000-0000-0000-0000-000000000073'
WHERE id = '00000000-0000-0000-0000-000000000072';

INSERT INTO app.work_item_form_version_dictionaries (
    form_version_id, field_key, dictionary_id, binding_mode, multiple
) VALUES (
    '00000000-0000-0000-0000-000000000073',
    'position',
    '00000000-0000-0000-0000-000000000071',
    'linked',
    false
)
ON CONFLICT (form_version_id, field_key) DO UPDATE SET
    dictionary_id = EXCLUDED.dictionary_id,
    binding_mode = EXCLUDED.binding_mode,
    multiple = EXCLUDED.multiple;

UPDATE app.users_standard_profiles
SET form_version_id = '00000000-0000-0000-0000-000000000073'
WHERE form_version_id IS NULL;

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.28.11',
        'Added form_version_id (FK ON DELETE RESTRICT) and idx_organizations_form_version_id on app.organizations, updated answers comment, and backfilled existing organizations to their region''s current active organization form version. Converted app.work_item_forms.work_item_kind to VARCHAR(64) with chk_work_item_forms_kind_format, replaced app.work_item_id_prefix with literal ''sr-'' in app.tgr_service_requests_assign_number(), and dropped app.work_item_id_prefix and app.work_item_kind. Added app.service_requests.kb_article_id (ON DELETE SET NULL to app.kb_articles), updated the work.service_request v1 event object schema with kb_article_id, and updated the work.service_request.create procedure with an optional kb_article input. Added app.reference_dictionaries, app.reference_dictionary_items, and app.work_item_form_version_dictionaries with triggers and indexes, and seeded adminReference:dictionaries:* permissions granted to sysadmins, role.adminReference.admin, and role.adminReference.editor, plus adminReference:dictionaries:read:all for role.adminReference.auditor. Dropped users_standard_profiles.position. Added users_standard_profiles.answers and form_version_id (fk_users_standard_profiles_form_version_id ON DELETE RESTRICT, idx_users_standard_profiles_form_version_id) and uq_work_item_forms_single_user. Seeded the positions dictionary and the user form v1, linked the position field to that dictionary, and backfilled users_standard_profiles.form_version_id where it was null.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.28.11', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
