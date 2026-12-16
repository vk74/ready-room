-- Version: 0.29.15
-- Description: Store catalog service orders on app.service_requests, migrate submitted app.service_orders rows into service requests, drop the service order table, and register work.service_request.activate_work_order.
-- Backend file: m_0.29.15_composite_service_request.sql
--
-- Changes in v0.29.15:
-- - Appends app.service_requests.submitted_at and app.service_requests.work_order_opened_at, in that order, and copies the column comments from db/init/05_tables.sql.
-- - Backfills existing service requests so submitted_at and work_order_opened_at are created_at when still NULL. Those rows already are work orders.
-- - When app.service_orders still exists, maps each order to an existing service request through a process instance whose context activities name that request, then inserts one new service request for every submitted order that has no such map. Unsubmitted drafts are not copied.
-- - Reparents manual tasks, approvals, acceptances, and process-instance subjects from the mapped order id to the service request id. The four immutability triggers are disabled only for those updates and enabled again immediately.
-- - Retargets live service_order files onto the mapped service request, deletes draft and unmapped service_order files, and deletes a service_order file when the same storage key is already live on that service request.
-- - Drops app.idx_service_orders_unsubmitted, app.service_orders, app.tgr_service_orders_assign_number, and app.seq_service_order_number.
-- - Replaces app.tgr_service_requests_stamp_immutable so a non-NULL submitted_at or work_order_opened_at cannot change. The function body matches db/init/05_tables.sql.
-- - Creates idx_service_requests_unsubmitted. The index matches db/init/06_indexes.sql.
-- - Removes catalog.service_order.update, catalog.service_order.delete, the catalog.service_order procedure object, and the catalog procedure namespace. Upserts work.service_request.activate_work_order. The row matches db/init/17_process_procedures.sql.
-- - Updates catalog.service_order, its schema version 1, and catalog.service_order.submitted so orders are stored in app.service_requests, object_id is the service request id, and order_number is sr- plus 6 base36 characters. schema_version stays 1. The rows match db/init/08_system_entities.sql.
-- - Updates work.service_request schema version 1 with optional work_order_opened_at. schema_version stays 1 and the property is not required. The row matches db/init/08_system_entities.sql.
-- - Sets app.instance.schema_version to 0.29.15.
-- - Creates idx_process_tokens_wait_event. The index matches db/init/06_indexes.sql.
--
-- Destructive-affects: TABLE app.service_orders; SEQUENCE app.seq_service_order_number; FUNCTION app.tgr_service_orders_assign_number; INDEX app.idx_service_orders_unsubmitted; PROCEDURE app.process_procedures catalog.service_order.update, catalog.service_order.delete; OBJECT app.process_procedure_objects catalog.service_order; NAMESPACE app.process_procedure_namespaces catalog
-- Destructive-data-loss: unsubmitted draft rows in app.service_orders and their draft files (submitted orders are migrated into app.service_requests before drop); unimplemented catalog.service_order procedure catalog rows

BEGIN;

ALTER TABLE app.service_requests ADD COLUMN IF NOT EXISTS submitted_at TIMESTAMPTZ;
ALTER TABLE app.service_requests ADD COLUMN IF NOT EXISTS work_order_opened_at TIMESTAMPTZ;

COMMENT ON COLUMN app.service_requests.submitted_at IS 'Timestamp when the service request order was finalized and catalog.service_order.submitted was enqueued. NULL while awaiting initial attachment uploads.';
COMMENT ON COLUMN app.service_requests.work_order_opened_at IS 'Timestamp when the Work Order part of the composite service request was activated. NULL while only the Service Order part is open.';

-- Existing service requests are already work orders. New rows inserted below
-- for submitted orders that never opened a work order keep work_order_opened_at NULL.
UPDATE app.service_requests
SET submitted_at = COALESCE(submitted_at, created_at),
    work_order_opened_at = COALESCE(work_order_opened_at, created_at)
WHERE submitted_at IS NULL OR work_order_opened_at IS NULL;

-- app.service_orders is absent on a re-run after this migration has committed.
-- SQL that names the table is reached only while to_regclass still finds it.
DO $composite_orders$
DECLARE
    order_row RECORD;
    new_request_id UUID;
    qty INTEGER;
    watchers UUID[];
BEGIN
    IF to_regclass('app.service_orders') IS NULL THEN
        RETURN;
    END IF;

    CREATE TEMP TABLE tmp_so_sr_map (
        order_id UUID PRIMARY KEY,
        request_id UUID NOT NULL
    ) ON COMMIT DROP;

    -- An activity output id is a service request only when that row exists.
    -- The earliest request (created_at, then id) wins when several match.
    INSERT INTO tmp_so_sr_map (order_id, request_id)
    SELECT DISTINCT ON (o.id)
        o.id,
        r.id
    FROM app.service_orders o
    JOIN app.process_instances pi
        ON pi.subject_type = 'service_order'
       AND pi.subject_id = o.id
    JOIN LATERAL (
        SELECT (elem.value->>'id')::uuid AS activity_request_id
        FROM jsonb_each(
            CASE
                WHEN jsonb_typeof(pi.context->'activities') = 'object'
                THEN pi.context->'activities'
                ELSE '{}'::jsonb
            END
        ) AS elem(key, value)
        WHERE jsonb_typeof(elem.value) = 'object'
          AND jsonb_typeof(elem.value->'id') = 'string'
          AND (elem.value->>'id') ~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    ) act ON true
    JOIN app.service_requests r
        ON r.id = act.activity_request_id
    ORDER BY o.id, r.created_at, r.id;

    FOR order_row IN
        SELECT *
        FROM app.service_orders o
        WHERE o.submitted_at IS NOT NULL
          AND NOT EXISTS (
              SELECT 1 FROM tmp_so_sr_map m WHERE m.order_id = o.id
          )
    LOOP
        qty := NULL;
        IF jsonb_typeof(order_row.answers->'quantity') = 'number'
           AND (order_row.answers->>'quantity') ~ '^[0-9]+$'
           AND (order_row.answers->>'quantity')::numeric > 0
           AND (order_row.answers->>'quantity')::numeric <= 2147483647
        THEN
            qty := (order_row.answers->>'quantity')::integer;
        END IF;

        watchers := NULL;
        IF jsonb_typeof(order_row.answers->'watch_list') = 'array'
           AND NOT EXISTS (
               SELECT 1
               FROM jsonb_array_elements(order_row.answers->'watch_list') AS w(value)
               WHERE jsonb_typeof(w.value) IS DISTINCT FROM 'string'
                  OR (w.value #>> '{}') !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
           )
        THEN
            SELECT COALESCE(array_agg((w.value #>> '{}')::uuid), ARRAY[]::uuid[])
            INTO watchers
            FROM jsonb_array_elements(order_row.answers->'watch_list') AS w(value);
        END IF;

        INSERT INTO app.service_requests (
            service_id,
            form_version_id,
            urgency,
            impact,
            title,
            description,
            quantity,
            answers,
            requester_user_id,
            requested_for_user_id,
            watch_list,
            created_by,
            created_at,
            updated_at,
            submitted_at,
            work_order_opened_at,
            status,
            object_version
        ) VALUES (
            order_row.service_id,
            order_row.form_version_id,
            order_row.urgency,
            order_row.impact,
            order_row.title,
            order_row.description,
            qty,
            order_row.answers,
            order_row.requester_user_id,
            order_row.requested_for_user_id,
            watchers,
            order_row.requester_user_id,
            order_row.created_at,
            order_row.created_at,
            order_row.submitted_at,
            NULL,
            'new'::app.work_item_status,
            order_row.object_version
        )
        RETURNING id INTO new_request_id;

        INSERT INTO tmp_so_sr_map (order_id, request_id)
        VALUES (order_row.id, new_request_id);
    END LOOP;

    ALTER TABLE app.activity_manual_tasks DISABLE TRIGGER tgr_activity_manual_tasks_stamp_immutable;
    UPDATE app.activity_manual_tasks t
    SET parent_kind = 'service_request'::app.activity_parent_kind,
        parent_id = m.request_id
    FROM tmp_so_sr_map m
    WHERE t.parent_kind = 'service_order'::app.activity_parent_kind
      AND t.parent_id = m.order_id;
    ALTER TABLE app.activity_manual_tasks ENABLE TRIGGER tgr_activity_manual_tasks_stamp_immutable;

    ALTER TABLE app.activity_approvals DISABLE TRIGGER tgr_activity_approvals_stamp_immutable;
    UPDATE app.activity_approvals t
    SET parent_kind = 'service_request'::app.activity_parent_kind,
        parent_id = m.request_id
    FROM tmp_so_sr_map m
    WHERE t.parent_kind = 'service_order'::app.activity_parent_kind
      AND t.parent_id = m.order_id;
    ALTER TABLE app.activity_approvals ENABLE TRIGGER tgr_activity_approvals_stamp_immutable;

    ALTER TABLE app.activity_acceptances DISABLE TRIGGER tgr_activity_acceptances_stamp_immutable;
    UPDATE app.activity_acceptances t
    SET parent_kind = 'service_request'::app.activity_parent_kind,
        parent_id = m.request_id
    FROM tmp_so_sr_map m
    WHERE t.parent_kind = 'service_order'::app.activity_parent_kind
      AND t.parent_id = m.order_id;
    ALTER TABLE app.activity_acceptances ENABLE TRIGGER tgr_activity_acceptances_stamp_immutable;

    ALTER TABLE app.process_instances DISABLE TRIGGER tgr_process_instances_guard_update;
    UPDATE app.process_instances pi
    SET subject_id = m.request_id
    FROM tmp_so_sr_map m
    WHERE pi.subject_type = 'service_order'
      AND pi.subject_id = m.order_id;
    ALTER TABLE app.process_instances ENABLE TRIGGER tgr_process_instances_guard_update;

    -- app.fs.entity_id is UUID. A service_order file is keyed by the order id.
    -- Drop it when the mapped service request already has a live row for the
    -- same storage key (uq_fs_entity_storage_key_live), or when the file
    -- belongs to an unsubmitted draft or to an order that was not mapped.
    DELETE FROM app.fs f
    USING tmp_so_sr_map m
    WHERE f.entity_type = 'service_order'
      AND f.entity_id = m.order_id
      AND EXISTS (
          SELECT 1
          FROM app.fs live
          WHERE live.entity_type = 'service_request'
            AND live.entity_id = m.request_id
            AND live.storage_key = f.storage_key
            AND live.status IN ('pending', 'active')
      );

    DELETE FROM app.fs f
    WHERE f.entity_type = 'service_order'
      AND (
          NOT EXISTS (
              SELECT 1 FROM tmp_so_sr_map m WHERE m.order_id = f.entity_id
          )
          OR EXISTS (
              SELECT 1
              FROM app.service_orders o
              WHERE o.id = f.entity_id
                AND o.submitted_at IS NULL
          )
      );

    UPDATE app.fs f
    SET entity_type = 'service_request',
        entity_id = m.request_id
    FROM tmp_so_sr_map m
    WHERE f.entity_type = 'service_order'
      AND f.entity_id = m.order_id;
END
$composite_orders$;

DROP INDEX IF EXISTS app.idx_service_orders_unsubmitted;
DROP TABLE IF EXISTS app.service_orders;
DROP FUNCTION IF EXISTS app.tgr_service_orders_assign_number();
DROP SEQUENCE IF EXISTS app.seq_service_order_number;

CREATE OR REPLACE FUNCTION app.tgr_service_requests_stamp_immutable()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    deleted_user CONSTANT UUID := '00000000-0000-0000-0000-00000000dead';
BEGIN
    IF NEW.request_number       IS DISTINCT FROM OLD.request_number
       OR NEW.service_id          IS DISTINCT FROM OLD.service_id
       OR NEW.form_version_id     IS DISTINCT FROM OLD.form_version_id
       OR NEW.created_at          IS DISTINCT FROM OLD.created_at
       OR (
            NEW.requester_user_id IS DISTINCT FROM OLD.requester_user_id
            AND NEW.requester_user_id IS DISTINCT FROM deleted_user
          )
       OR (OLD.submitted_at IS NOT NULL AND NEW.submitted_at IS DISTINCT FROM OLD.submitted_at)
       OR (OLD.work_order_opened_at IS NOT NULL AND NEW.work_order_opened_at IS DISTINCT FROM OLD.work_order_opened_at)
    THEN
        RAISE EXCEPTION 'service request %: submission stamp is immutable', OLD.id
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;

CREATE INDEX IF NOT EXISTS idx_service_requests_unsubmitted
    ON app.service_requests (created_at)
    WHERE submitted_at IS NULL;

UPDATE app.process_procedures
SET is_system = false
WHERE procedure_key IN (
    'catalog.service_order.update',
    'catalog.service_order.delete'
);

DELETE FROM app.process_procedures
WHERE procedure_key IN (
    'catalog.service_order.update',
    'catalog.service_order.delete'
);

DELETE FROM app.process_procedure_objects
WHERE object_key = 'catalog.service_order';

DELETE FROM app.process_procedure_namespaces
WHERE namespace_key = 'catalog';

INSERT INTO app.process_procedures (
    id, procedure_key, object_key, action, activity_type,
    payload_format, schema_version, name, description,
    input_schema, output_schema, is_system
) VALUES
(
    '990e8400-e29b-41d4-a716-446655440048',
    'work.service_request.activate_work_order',
    'work.service_request',
    'activate_work_order',
    'system',
    'json',
    1,
    $pp_work_service_request_activate_work_order_name${"english": "Activate work order", "russian": "Активировать наряд на работу"}$pp_work_service_request_activate_work_order_name$::jsonb,
    $pp_work_service_request_activate_work_order_description${"english": "Activates the Work Order part of an existing composite service request identified by target_id from the process context. Sets work_order_opened_at. Optional inputs set priority (calculated or 1..5), the assignee, the fulfillment group, a watch list merged with the existing watch list, estimated effort minutes, a KB article, work notes, and support attachments. Writes the request id, its human-readable number, the status, requester attachments, and support attachments.", "russian": "Активирует часть «наряд на работу» существующей составной сервисной заявки, id которой (target_id) берётся из контекста процесса. Устанавливает work_order_opened_at. Необязательные входы задают приоритет (calculated или 1..5), исполнителя, группу исполнения, список наблюдателей (объединяется с существующим), оценку трудозатрат в минутах, статью БЗ, рабочие заметки и вложения поддержки. Записывает id заявки, её читаемый номер, статус, вложения заявителя и вложения поддержки."}$pp_work_service_request_activate_work_order_description$::jsonb,
    $pp_work_service_request_activate_work_order_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target service request ID",
      "russian": "ID целевого сервисного запроса"
    },
    "description": {
      "english": "UUID of the composite service request whose Work Order part to activate (from process context).",
      "russian": "UUID составной сервисной заявки, у которой активируется часть «наряд на работу» (из контекста процесса)."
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
      "english": "Accounts that follow the request. Each entry is a user or a participant that resolves to a user. The list is merged with the existing watch list.",
      "russian": "Учётные записи, которые следят за заявкой. Каждый элемент — учётная запись или участник, который разрешается в учётную запись. Список объединяется с существующим списком наблюдателей."
    }
  },
  {
    "key": "estimated_effort_minutes",
    "type": "integer",
    "required": false,
    "source": "both",
    "label": {
      "english": "Estimated effort (min)",
      "russian": "Оценка трудозатрат (мин)"
    },
    "description": {
      "english": "Estimated work effort for the service request itself, in whole minutes. Effort, not an execution calendar window.",
      "russian": "Оценка трудозатрат по самому сервисному запросу, в целых минутах. Трудозатраты, а не календарное окно выполнения."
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
  },
  {
    "key": "work_notes",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Work notes",
      "russian": "Рабочие заметки"
    },
    "description": {
      "english": "Internal support note to record.",
      "russian": "Внутренняя рабочая заметка поддержки."
    }
  },
  {
    "key": "support_attachments",
    "type": "attachments",
    "required": false,
    "source": "context_only",
    "label": {
      "english": "Support attachments",
      "russian": "Вложения поддержки"
    },
    "description": {
      "english": "One or more attachment lists from the process context to link into the service request support attachments.",
      "russian": "Один или несколько списков вложений из контекста процесса для привязки во вложения поддержки сервисного запроса."
    }
  }
]
$pp_work_service_request_activate_work_order_input$::jsonb,
    $pp_work_service_request_activate_work_order_output$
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
  },
  {
    "key": "requester_attachments",
    "type": "attachments",
    "label": {
      "english": "Requester attachments",
      "russian": "Вложения заявителя"
    },
    "description": {
      "english": "Active requester attachments on the created service request.",
      "russian": "Активные вложения заявителя созданного сервисного запроса."
    }
  },
  {
    "key": "support_attachments",
    "type": "attachments",
    "label": {
      "english": "Support attachments",
      "russian": "Вложения поддержки"
    },
    "description": {
      "english": "Active support attachments on the created service request.",
      "russian": "Активные вложения поддержки созданного сервисного запроса."
    }
  }
]
$pp_work_service_request_activate_work_order_output$::jsonb,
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

INSERT INTO app.event_objects (
    object_key, domain, object_name, has_custom, name, description
) VALUES (
    'catalog.service_order',
    'catalog',
    'service_order',
    true,
    '{"english":"Service order","russian":"Заказ услуги"}'::jsonb,
    '{"english":"An order for a catalog service submitted by a user. Catalog orders are stored directly in app.service_requests. object_id is the service request id.","russian":"Заказ услуги из каталога, оформленный пользователем. Заказы каталога хранятся непосредственно в app.service_requests. object_id — id сервисной заявки."}'::jsonb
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
    'catalog.service_order',
    1,
    $event_core_schema${
  "type": "object",
  "additionalProperties": false,
  "required": ["order_number", "service_id", "form_id", "form_version_id", "title", "description", "urgency", "impact", "quantity", "watch_list", "requester_user_id", "requested_for_user_id"],
  "properties": {
    "order_number": {"type": "string", "x-label": {"english": "Order number", "russian": "Номер заказа"}, "x-description": {"english": "Human-readable order reference: sr- plus 6 base36 characters.", "russian": "Читаемый номер заказа: sr- и 6 символов base36."}},
    "service_id": {"type": "string", "format": "uuid", "x-label": {"english": "Service", "russian": "Услуга"}, "x-description": {"english": "Id of the ordered service.", "russian": "Идентификатор заказанной услуги."}},
    "form_id": {"type": "string", "format": "uuid", "x-label": {"english": "Form", "russian": "Форма"}, "x-description": {"english": "Id of the work-item form used to submit the order.", "russian": "Идентификатор формы, по которой оформлен заказ."}},
    "form_version_id": {"type": "string", "format": "uuid", "x-label": {"english": "Form version", "russian": "Версия формы"}, "x-description": {"english": "Id of the stamped work-item form version.", "russian": "Идентификатор зафиксированной версии формы."}},
    "title": {"type": "string", "x-label": {"english": "Title", "russian": "Заголовок"}, "x-description": {"english": "Short title of the order, up to 500 characters.", "russian": "Краткий заголовок заказа, до 500 символов."}},
    "description": {"type": ["string", "null"], "x-label": {"english": "Description", "russian": "Описание"}, "x-description": {"english": "Plain-text description, up to 4000 characters; null when empty.", "russian": "Описание простым текстом, до 4000 символов; null, если пусто."}},
    "urgency": {"type": "string", "enum": ["low", "medium", "high", "critical"], "x-label": {"english": "Urgency", "russian": "Срочность"}},
    "impact": {"type": ["string", "null"], "enum": ["low", "medium", "high", "critical", null], "x-label": {"english": "Impact", "russian": "Влияние"}},
    "quantity": {"type": ["integer", "null"], "x-label": {"english": "Quantity", "russian": "Количество"}, "x-description": {"english": "Ordered quantity when collected on the form; null otherwise.", "russian": "Заказанное количество, если оно собирается на форме; иначе null."}},
    "watch_list": {"type": ["array", "null"], "items": {"type": "string", "format": "uuid"}, "x-label": {"english": "Watch list", "russian": "Список наблюдателей"}, "x-description": {"english": "Watcher user ids resolved from the form; null when none.", "russian": "Идентификаторы наблюдателей, разрешённые из формы; null, если нет."}},
    "requester_user_id": {"type": "string", "format": "uuid", "x-label": {"english": "Requester", "russian": "Заказчик"}, "x-description": {"english": "Account that placed the order.", "russian": "Учётная запись, оформившая заказ."}},
    "requested_for_user_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Requested for", "russian": "Получатель"}, "x-description": {"english": "Beneficiary when different from the requester; null means the requester.", "russian": "Получатель, если он отличается от заказчика; null — сам заказчик."}},
    "attachments": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": ["file_id", "file_name", "mime_type", "size_bytes"],
        "properties": {
          "file_id": {"type": "string", "format": "uuid", "x-label": {"english": "File ID", "russian": "ID файла"}},
          "file_name": {"type": "string", "x-label": {"english": "File name", "russian": "Имя файла"}},
          "mime_type": {"type": "string", "x-label": {"english": "MIME type", "russian": "MIME-тип"}},
          "size_bytes": {"type": "integer", "x-label": {"english": "Size (bytes)", "russian": "Размер (байт)"}}
        }
      },
      "x-label": {"english": "Attachments", "russian": "Вложения"},
      "x-description": {"english": "Confirmed files attached to the service order.", "russian": "Подтверждённые файлы, приложенные к заказу услуги."}
    }
  }
}$event_core_schema$::jsonb,
    '{"order_number": "sr-00012k", "service_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "form_id": "5a7b9c1d-3e5f-4a2b-8c4d-6e8f0a2b4c6d", "form_version_id": "6b8c0d2e-4f6a-4b3c-9d5e-7f9a1b3c5d7e", "title": "VPN access for a contractor", "description": "Access is needed until the end of the year.", "urgency": "high", "impact": null, "quantity": null, "watch_list": null, "requester_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "requested_for_user_id": null, "attachments": []}'::jsonb,
    NULL,
    '0.24.4'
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
    'catalog.service_order.submitted',
    'catalog.service_order',
    'submitted',
    'active',
    false,
    false,
    '{"english":"Service order submitted","russian":"Заказ услуги оформлен"}'::jsonb,
    '{"english":"A user placed an order for one of the services available in the catalog.","russian":"Пользователь оформил заказ на одну из услуг, доступных в каталоге."}'::jsonb,
    $event_type_description${"english":"Published by the catalog module in the same transaction that finalizes the order on app.service_requests. object_id is the service request id; object_version is 1.\n\ncore carries the full order snapshot: number, service, form, form version, title, description, urgency, impact, quantity, watch list, requester and beneficiary. custom carries the answers to the admin-defined fields of the stamped form version (form_version_id plus a {key, type, value} list; the list may be empty). A reference answer is not a bare id: it is one resolved dictionary item {id, code, label} (path when present) or an array of those items when the field allows several. id is the item UUID. The same shape is used for system entity dictionaries and for dictionaries an administrator defines. core.attachments carries the list of confirmed order attachments.\n\nThere is no changes block: the order is created, not changed. initiator_user_id is the account that submitted the order.\n\nTypical subscribers: the process engine (start a fulfilment process), notifications, reporting replicas.","russian":"Публикуется модулем catalog в той же транзакции, которая окончательно оформляет заказ в app.service_requests. object_id — id сервисной заявки; object_version равен 1.\n\ncore содержит полный снимок заказа: номер, услугу, форму, версию формы, заголовок, описание, срочность, влияние, количество, список наблюдателей, заказчика и получателя. custom содержит ответы на поля формы, добавленные администратором, для зафиксированной версии формы (form_version_id и список {key, type, value}; список может быть пустым). Ответ поля reference — не голый id: это один раскрытый элемент словаря {id, code, label} (path, когда он присутствует) или массив таких элементов, когда поле допускает несколько. id — UUID элемента. Та же форма используется для словарей системных сущностей и для словарей, которые задаёт администратор. core.attachments содержит список подтверждённых вложений заказа.\n\nБлока changes нет: заказ создаётся, а не изменяется. initiator_user_id — учётная запись, оформившая заказ.\n\nТипичные подписчики: процессный движок (запуск процесса исполнения), уведомления, реплики для отчётов."}$event_type_description$::jsonb,
    '0.24.4'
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
    "estimated_effort_minutes",
    "actual_effort_minutes"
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
    "estimated_effort_minutes": {
      "type": [
        "integer",
        "null"
      ],
      "x-label": {
        "english": "Estimated effort (min)",
        "russian": "Оценка трудозатрат (мин)"
      },
      "x-description": {
        "english": "Estimated work effort in whole minutes. Effort, not an execution calendar window.",
        "russian": "Оценка трудозатрат в целых минутах. Трудозатраты, а не календарное окно выполнения."
      }
    },
    "actual_effort_minutes": {
      "type": [
        "integer",
        "null"
      ],
      "x-label": {
        "english": "Actual effort (min)",
        "russian": "Фактические трудозатраты (мин)"
      },
      "x-description": {
        "english": "Actual work effort in whole minutes. Effort, not an execution calendar window.",
        "russian": "Фактические трудозатраты в целых минутах. Трудозатраты, а не календарное окно выполнения."
      }
    },
    "wbs_path": {"type": ["string", "null"], "x-label": {"english": "WBS path", "russian": "Позиция в WBS"}, "x-description": {"english": "Position in the work breakdown structure (for example 1.1 or 1.2.1). Not a billing code.", "russian": "Позиция в структуре работ WBS (например 1.1 или 1.2.1). Не код биллинга."}},
    "wbs_billing_code": {"type": ["string", "null"], "x-label": {"english": "WBS billing code", "russian": "Код биллинга WBS"}, "x-description": {"english": "Billing code for the WBS position. A billing identifier, not the WBS path.", "russian": "Код биллинга позиции WBS. Идентификатор биллинга, а не позиция в WBS."}},
    "phase": {"type": ["string", "null"], "x-label": {"english": "Phase", "russian": "Фаза"}, "x-description": {"english": "Phase used to group the work.", "russian": "Фаза, по которой группируется работа."}},
    "work_stream": {"type": ["string", "null"], "x-label": {"english": "Work stream", "russian": "Поток работ"}, "x-description": {"english": "Work stream used to group the work.", "russian": "Поток работ, по которому группируется работа."}},
    "execution_calendar_window_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window start", "russian": "Начало календарного окна выполнения"}, "x-description": {"english": "Start of the execution calendar window. A calendar bound, not work effort.", "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."}},
    "execution_calendar_window_end_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window end", "russian": "Конец календарного окна выполнения"}, "x-description": {"english": "End of the execution calendar window. A calendar bound, not work effort. Not before the start when both are set.", "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты. Не раньше начала, если заданы оба конца."}},
    "actual_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Actual start", "russian": "Фактическое начало"}, "x-description": {"english": "When the work actually started. Not the start of the execution calendar window.", "russian": "Фактическое начало работы. Не начало календарного окна выполнения."}},
    "work_order_opened_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Work order opened", "russian": "Наряд на работу открыт"}, "x-description": {"english": "When the Work Order part of the composite service request was activated; null while only the Service Order part is open.", "russian": "Время активации части «наряд на работу» составной сервисной заявки; null, пока открыта только часть «заказ услуги»."}},
    "work_notes": {
      "type": ["string", "null"],
      "x-label": {"english": "Work notes", "russian": "Рабочие заметки"},
      "x-description": {"english": "Internal support notes on the service request, up to 4000 characters; restricted to managers and auditors.", "russian": "Внутренние рабочие заметки поддержки по сервисной заявке, до 4000 символов; доступны только менеджерам заявки и аудиторам."}
    },
    "requester_attachments": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": ["file_id", "file_name", "mime_type", "size_bytes"],
        "properties": {
          "file_id": {"type": "string", "format": "uuid", "x-label": {"english": "File ID", "russian": "ID файла"}},
          "file_name": {"type": "string", "x-label": {"english": "File name", "russian": "Имя файла"}},
          "mime_type": {"type": "string", "x-label": {"english": "MIME type", "russian": "MIME-тип"}},
          "size_bytes": {"type": "integer", "x-label": {"english": "Size (bytes)", "russian": "Размер (байт)"}}
        }
      },
      "x-label": {"english": "Requester attachments", "russian": "Вложения заявителя"},
      "x-description": {"english": "Confirmed files the requester attached to the service request.", "russian": "Подтверждённые файлы, которые заявитель приложил к сервисной заявке."}
    },
    "support_attachments": {
      "type": "array",
      "items": {
        "type": "object",
        "additionalProperties": false,
        "required": ["file_id", "file_name", "mime_type", "size_bytes"],
        "properties": {
          "file_id": {"type": "string", "format": "uuid", "x-label": {"english": "File ID", "russian": "ID файла"}},
          "file_name": {"type": "string", "x-label": {"english": "File name", "russian": "Имя файла"}},
          "mime_type": {"type": "string", "x-label": {"english": "MIME type", "russian": "MIME-тип"}},
          "size_bytes": {"type": "integer", "x-label": {"english": "Size (bytes)", "russian": "Размер (байт)"}}
        }
      },
      "x-label": {"english": "Support attachments", "russian": "Вложения поддержки"},
      "x-description": {"english": "Confirmed files support attached to the service request.", "russian": "Подтверждённые файлы, которые поддержка приложила к сервисной заявке."}
    }
  }
}$work_sr_schema$::jsonb,
    $work_sr_example${"request_number": "sr-00012k", "service_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "form_version_id": "9e4a1d36-8c0f-4b53-9e27-4a8d0c3f6b92", "status": "in_progress", "approval_status": "not_required", "urgency": "high", "impact": "medium", "priority": 2, "title": "VPN access for a new hire", "description": "The requester needs VPN access on the first day.", "kb_article_id": null, "requester_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "requested_for_user_id": null, "assigned_group_id": "c3b1e8a4-6d2f-4a91-8e55-0b7c2d4f1a63", "assigned_user_id": "1b9e4c72-5a30-4d8f-9c16-2e7a0b5d3f84", "watch_list": [], "pause_reason": null, "estimated_effort_minutes": 60, "actual_effort_minutes": null, "wbs_path": null, "wbs_billing_code": null, "phase": null, "work_stream": null, "execution_calendar_window_start_at": null, "execution_calendar_window_end_at": null, "actual_start_at": null, "work_order_opened_at": null, "work_notes": null, "requester_attachments": [], "support_attachments": []}$work_sr_example$::jsonb,
    NULL,
    '0.28.2'
)
ON CONFLICT (object_key, schema_version) DO UPDATE SET
    core_schema = EXCLUDED.core_schema,
    example_core = EXCLUDED.example_core,
    change_note = EXCLUDED.change_note,
    introduced_in = EXCLUDED.introduced_in;

-- Event-catch lookup: find waiting tokens subscribed to a domain event key.
CREATE INDEX IF NOT EXISTS idx_process_tokens_wait_event
    ON app.process_tokens USING btree (wait_ref, arrived_at)
    WHERE state = 'waiting' AND wait_kind = 'event';

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.29.15',
        'Adds app.service_requests.submitted_at and work_order_opened_at and backfills both from created_at on existing service requests. Copies submitted app.service_orders into app.service_requests when no process activity already points at a service request, reparents mapped manual tasks, approvals, acceptances, and process-instance subjects, and retargets or deletes app.fs rows with entity_type service_order. Drops app.service_orders, app.seq_service_order_number, app.tgr_service_orders_assign_number, and idx_service_orders_unsubmitted. Replaces app.tgr_service_requests_stamp_immutable so a non-NULL submitted_at or work_order_opened_at cannot change, and adds idx_service_requests_unsubmitted. Removes the catalog procedure namespace and catalog.service_order procedures, and upserts work.service_request.activate_work_order. catalog.service_order schema version 1 keeps its 13 properties and now describes orders stored on app.service_requests with an sr- order number. work.service_request schema version 1 adds optional work_order_opened_at. Adds idx_process_tokens_wait_event on app.process_tokens for event-mode intermediateCatchEvent lookups.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.29.15', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
