-- Version: 0.28.17
-- Description: Allow multiple app.fs rows to share one storage key, record the source row of a logical clone, dedupe live attachments per entity and storage key, record when a service order was submitted, add optional attachment lists to event schema version 1, and add optional attachment inputs and outputs to the work.service_request, work.manual_task, and work.acceptance procedure catalog.
-- Backend file: m_0.28.17_process_attachments.sql
-- Destructive-affects: CONSTRAINT fs_storage_key_key on app.fs
-- Destructive-data-loss: none; dropping the unique constraint on app.fs.storage_key does not delete rows. Existing service orders receive submitted_at equal to created_at where submitted_at is null.
--
-- Changes in v0.28.17:
-- - Dropped unique constraint fs_storage_key_key on app.fs.storage_key. Rows are kept.
-- - app.fs.source_file_id UUID, with fs_source_file_id_fkey REFERENCES app.fs(id) ON DELETE SET NULL.
-- - COMMENT ON COLUMN app.fs.storage_key and app.fs.source_file_id match db/init/05_tables.sql.
-- - app.service_orders.submitted_at TIMESTAMPTZ. Existing rows are backfilled from created_at. The column comment matches db/init/05_tables.sql.
-- - idx_fs_storage_key, uq_fs_entity_storage_key_live, idx_fs_source_file_id, and idx_service_orders_unsubmitted match db/init/06_indexes.sql.
-- - catalog.service_order, work.manual_task, and work.acceptance schema version 1 gain optional attachments. work.service_request schema version 1 gains optional requester_attachments and support_attachments. catalog.service_order.submitted states that core.attachments carries the confirmed order attachments.
-- - work.service_request create and update, work.manual_task create and update, and work.acceptance create and update gain optional attachment inputs and outputs in app.process_procedures.
-- - schema_version set to 0.28.17.

BEGIN;

-- The unique constraint is metadata only. No row is deleted or rewritten.
ALTER TABLE app.fs DROP CONSTRAINT IF EXISTS fs_storage_key_key;

ALTER TABLE app.fs ADD COLUMN IF NOT EXISTS source_file_id UUID;

-- Matches the name Postgres assigns to an inline REFERENCES app.fs(id)
-- ON DELETE SET NULL on column source_file_id: fs_source_file_id_fkey.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fs_source_file_id_fkey'
          AND conrelid = 'app.fs'::regclass
    ) THEN
        ALTER TABLE app.fs
            ADD CONSTRAINT fs_source_file_id_fkey
            FOREIGN KEY (source_file_id)
            REFERENCES app.fs(id) ON DELETE SET NULL;
    END IF;
END $$;

COMMENT ON COLUMN app.fs.storage_key IS
    'Object storage key. Format: {entity_type}/{entity_id}/{uuid}-{slug}.{ext}. Immutable after creation. Multiple rows may share one key across entities; physical object deletion runs only after the last referencing row is removed.';
COMMENT ON COLUMN app.fs.source_file_id IS 'Optional source app.fs.id when this row was logically cloned from another entity attachment. NULL for directly uploaded files. ON DELETE SET NULL.';

ALTER TABLE app.service_orders ADD COLUMN IF NOT EXISTS submitted_at TIMESTAMPTZ;

-- Orders that already exist were finalized when they were created. A fresh
-- install has no rows here; new orders stay NULL until submission.
UPDATE app.service_orders
SET submitted_at = created_at
WHERE submitted_at IS NULL;

COMMENT ON COLUMN app.service_orders.submitted_at IS 'Timestamp when the order was finalized and catalog.service_order.submitted was enqueued. NULL while awaiting initial attachment uploads.';

CREATE INDEX IF NOT EXISTS idx_fs_storage_key
    ON app.fs (storage_key);

CREATE UNIQUE INDEX IF NOT EXISTS uq_fs_entity_storage_key_live
    ON app.fs (entity_type, entity_id, storage_key)
    WHERE status IN ('pending', 'active');

CREATE INDEX IF NOT EXISTS idx_fs_source_file_id
    ON app.fs (source_file_id)
    WHERE source_file_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_service_orders_unsubmitted
    ON app.service_orders (created_at)
    WHERE submitted_at IS NULL;

-- Event schema version 1 stays in place. Attachment lists are optional properties,
-- so producers that omit them remain valid. Statements match db/init/08_system_entities.sql.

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
    "order_number": {"type": "string", "x-label": {"english": "Order number", "russian": "Номер заказа"}, "x-description": {"english": "Human-readable order reference: so- plus 6 base36 characters.", "russian": "Читаемый номер заказа: so- и 6 символов base36."}},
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
    '{"order_number": "so-00012k", "service_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "form_id": "5a7b9c1d-3e5f-4a2b-8c4d-6e8f0a2b4c6d", "form_version_id": "6b8c0d2e-4f6a-4b3c-9d5e-7f9a1b3c5d7e", "title": "VPN access for a contractor", "description": "Access is needed until the end of the year.", "urgency": "high", "impact": null, "quantity": null, "watch_list": null, "requester_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "requested_for_user_id": null, "attachments": []}'::jsonb,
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
    $event_type_description${"english":"Published by the catalog module in the same transaction that inserts the order into app.service_orders. object_id is the order id; object_version is 1.\n\ncore carries the full order snapshot: number, service, form, form version, title, description, urgency, impact, quantity, watch list, requester and beneficiary. custom carries the answers to the admin-defined fields of the stamped form version (form_version_id plus a {key, type, value} list; the list may be empty). core.attachments carries the list of confirmed order attachments.\n\nThere is no changes block: the order is created, not changed. initiator_user_id is the account that submitted the order.\n\nTypical subscribers: the process engine (start a fulfilment process), notifications, reporting replicas.","russian":"Публикуется модулем catalog в той же транзакции, которая вставляет заказ в app.service_orders. object_id — id заказа; object_version равен 1.\n\ncore содержит полный снимок заказа: номер, услугу, форму, версию формы, заголовок, описание, срочность, влияние, количество, список наблюдателей, заказчика и получателя. custom содержит ответы на поля формы, добавленные администратором, для зафиксированной версии формы (form_version_id и список {key, type, value}; список может быть пустым). core.attachments содержит список подтверждённых вложений заказа.\n\nБлока changes нет: заказ создаётся, а не изменяется. initiator_user_id — учётная запись, оформившая заказ.\n\nТипичные подписчики: процессный движок (запуск процесса исполнения), уведомления, реплики для отчётов."}$event_type_description$::jsonb,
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
    'work.manual_task',
    1,
    $work_mt_schema${
  "type": "object",
  "additionalProperties": false,
  "required": ["task_number", "parent_kind", "parent_id", "process_token_id", "title", "description", "kb_article_id", "assigned_group_id", "assigned_user_id", "status", "outcome", "pause_reason", "completed_by", "completed_at", "estimated_minutes", "actual_minutes", "wbs_code", "phase", "work_stream", "planned_start_at", "planned_end_at", "started_at", "predecessor_ids"],
  "properties": {
    "task_number": {"type": "string", "x-label": {"english": "Task number", "russian": "Номер задачи"}, "x-description": {"english": "Human-readable manual task reference (ma-XXXXXX).", "russian": "Читаемый номер ручной задачи (ma-XXXXXX)."}},
    "parent_kind": {"type": "string", "enum": ["service_order", "service_request", "process"], "x-label": {"english": "Parent kind", "russian": "Тип родителя"}},
    "parent_id": {"type": "string", "format": "uuid", "x-label": {"english": "Parent ID", "russian": "ID родителя"}},
    "process_token_id": {"type": ["string", "null"], "format": "uuid", "x-correlation": true, "x-label": {"english": "Process token ID", "russian": "ID токена процесса"}, "x-description": {"english": "Id of the waiting process token that requested this manual task; null when created outside a process.", "russian": "Идентификатор ждущего токена процесса, запросившего эту ручную задачу; null, если создана вне процесса."}},
    "title": {"type": "string", "x-label": {"english": "Title", "russian": "Заголовок"}},
    "description": {"type": ["string", "null"], "x-label": {"english": "Description", "russian": "Описание"}},
    "kb_article_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "KB article", "russian": "Статья базы знаний"}},
    "assigned_group_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Assigned group", "russian": "Назначенная группа"}},
    "assigned_user_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Assigned user", "russian": "Назначенный исполнитель"}},
    "status": {"type": "string", "enum": ["new", "in_progress", "paused", "complete"], "x-label": {"english": "Status", "russian": "Статус"}},
    "outcome": {"type": ["string", "null"], "enum": ["succeeded", "cancelled", "failed", "skipped", null], "x-label": {"english": "Outcome", "russian": "Результат"}},
    "pause_reason": {"type": ["string", "null"], "enum": ["awaiting_requester", "awaiting_third_party", "awaiting_parts", "scheduled", null], "x-label": {"english": "Pause reason", "russian": "Причина паузы"}},
    "completed_by": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Completed by", "russian": "Кто завершил"}},
    "completed_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Completed at", "russian": "Время завершения"}},
    "estimated_minutes": {"type": ["integer", "null"], "x-label": {"english": "Estimated minutes", "russian": "Плановое время (мин)"}},
    "actual_minutes": {"type": ["integer", "null"], "x-label": {"english": "Actual minutes", "russian": "Фактическое время (мин)"}},
    "wbs_code": {"type": ["string", "null"], "x-label": {"english": "WBS code", "russian": "Код СРР (WBS)"}},
    "phase": {"type": ["string", "null"], "x-label": {"english": "Phase", "russian": "Фаза проекта"}},
    "work_stream": {"type": ["string", "null"], "x-label": {"english": "Work stream", "russian": "Рабочий поток"}},
    "planned_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Planned start", "russian": "Плановое начало"}},
    "planned_end_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Planned end", "russian": "Плановое окончание"}},
    "started_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Started at", "russian": "Фактическое начало"}},
    "predecessor_ids": {"type": ["array", "null"], "items": {"type": "string", "format": "uuid"}, "x-label": {"english": "Predecessors", "russian": "Предшественники"}},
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
      "x-description": {"english": "Confirmed files attached to the manual task.", "russian": "Подтверждённые файлы, приложенные к ручной задаче."}
    }
  }
}$work_mt_schema$::jsonb,
    '{"task_number": "ma-00012k", "parent_kind": "service_request", "parent_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "process_token_id": "7c2e9b14-6a8d-4f31-9c05-2e6b8a1d4f70", "title": "Confirm VPN access", "description": "Check that the contractor can connect.", "kb_article_id": null, "assigned_group_id": "770e8400-e29b-41d4-a716-446655440001", "assigned_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "status": "complete", "outcome": "succeeded", "pause_reason": null, "completed_by": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "completed_at": "2026-10-26T09:30:00Z", "estimated_minutes": 60, "actual_minutes": 45, "wbs_code": "1.1", "phase": "Implementation", "work_stream": "Network", "planned_start_at": null, "planned_end_at": null, "started_at": "2026-10-26T08:45:00Z", "predecessor_ids": null, "attachments": []}'::jsonb,
    NULL,
    '0.25.2'
)
ON CONFLICT (object_key, schema_version) DO UPDATE SET
    core_schema = EXCLUDED.core_schema,
    example_core = EXCLUDED.example_core,
    change_note = EXCLUDED.change_note,
    introduced_in = EXCLUDED.introduced_in;

INSERT INTO app.event_object_schemas (
    object_key, schema_version, core_schema, example_core, change_note, introduced_in
) VALUES (
    'work.acceptance',
    1,
    $work_ac_schema${
  "type": "object",
  "additionalProperties": false,
  "required": ["acceptance_number", "parent_kind", "parent_id", "process_token_id", "title", "description", "assigned_group_id", "assigned_user_id", "status", "outcome", "acceptance_notes", "rejection_notes", "completed_by", "completed_at", "wbs_code", "phase", "work_stream", "planned_start_at", "planned_end_at", "started_at", "predecessor_ids"],
  "properties": {
    "acceptance_number": {"type": "string", "x-label": {"english": "Acceptance number", "russian": "Номер приёмки"}, "x-description": {"english": "Human-readable acceptance reference (ac-XXXXXX).", "russian": "Читаемый номер приёмки (ac-XXXXXX)."}},
    "parent_kind": {"type": "string", "enum": ["service_order", "service_request", "process"], "x-label": {"english": "Parent kind", "russian": "Тип родителя"}},
    "parent_id": {"type": "string", "format": "uuid", "x-label": {"english": "Parent ID", "russian": "ID родителя"}},
    "process_token_id": {"type": ["string", "null"], "format": "uuid", "x-correlation": true, "x-label": {"english": "Process token ID", "russian": "ID токена процесса"}, "x-description": {"english": "Id of the waiting process token that requested this acceptance; null when created outside a process.", "russian": "Идентификатор ждущего токена процесса, запросившего эту приёмку; null, если создана вне процесса."}},
    "title": {"type": "string", "x-label": {"english": "Title", "russian": "Заголовок"}},
    "description": {"type": ["string", "null"], "x-label": {"english": "Description", "russian": "Описание"}},
    "assigned_group_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Assigned group", "russian": "Назначенная группа"}},
    "assigned_user_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Assigned user", "russian": "Назначенный принимающий"}},
    "status": {"type": "string", "enum": ["new", "in_progress", "complete"], "x-label": {"english": "Status", "russian": "Статус"}},
    "outcome": {"type": ["string", "null"], "enum": ["accepted", "rejected", "cancelled", null], "x-label": {"english": "Outcome", "russian": "Результат"}},
    "acceptance_notes": {"type": ["string", "null"], "x-label": {"english": "Acceptance notes", "russian": "Комментарий к приёмке"}},
    "rejection_notes": {"type": ["string", "null"], "x-label": {"english": "Rejection notes", "russian": "Комментарий к отклонению"}},
    "completed_by": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Completed by", "russian": "Кто завершил"}},
    "completed_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Completed at", "russian": "Время завершения"}},
    "wbs_code": {"type": ["string", "null"], "x-label": {"english": "WBS code", "russian": "Код СРР (WBS)"}},
    "phase": {"type": ["string", "null"], "x-label": {"english": "Phase", "russian": "Фаза проекта"}},
    "work_stream": {"type": ["string", "null"], "x-label": {"english": "Work stream", "russian": "Рабочий поток"}},
    "planned_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Planned start", "russian": "Плановое начало"}},
    "planned_end_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Planned end", "russian": "Плановое окончание"}},
    "started_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Started at", "russian": "Фактическое начало"}},
    "predecessor_ids": {"type": ["array", "null"], "items": {"type": "string", "format": "uuid"}, "x-label": {"english": "Predecessors", "russian": "Предшественники"}},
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
      "x-description": {"english": "Confirmed files attached to the acceptance.", "russian": "Подтверждённые файлы, приложенные к приёмке."}
    }
  }
}$work_ac_schema$::jsonb,
    '{"acceptance_number": "ac-00012k", "parent_kind": "service_request", "parent_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "process_token_id": "9e4a1d36-8c0f-4b53-9e27-4a8d0c3f6b92", "title": "Accept delivered VPN access", "description": "The requester confirms the access works.", "assigned_group_id": null, "assigned_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "status": "complete", "outcome": "accepted", "acceptance_notes": "Connected successfully.", "rejection_notes": null, "completed_by": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "completed_at": "2026-10-26T09:45:00Z", "wbs_code": "1.3", "phase": "Implementation", "work_stream": "Network", "planned_start_at": null, "planned_end_at": null, "started_at": "2026-10-26T09:15:00Z", "predecessor_ids": null, "attachments": []}'::jsonb,
    NULL,
    '0.25.2'
)
ON CONFLICT (object_key, schema_version) DO UPDATE SET
    core_schema = EXCLUDED.core_schema,
    example_core = EXCLUDED.example_core,
    change_note = EXCLUDED.change_note,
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
    $work_sr_example${"request_number": "sr-00012k", "service_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "form_version_id": "9e4a1d36-8c0f-4b53-9e27-4a8d0c3f6b92", "status": "in_progress", "approval_status": "not_required", "urgency": "high", "impact": "medium", "priority": 2, "title": "VPN access for a new hire", "description": "The requester needs VPN access on the first day.", "kb_article_id": null, "requester_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "requested_for_user_id": null, "assigned_group_id": "c3b1e8a4-6d2f-4a91-8e55-0b7c2d4f1a63", "assigned_user_id": "1b9e4c72-5a30-4d8f-9c16-2e7a0b5d3f84", "watch_list": [], "pause_reason": null, "estimated_minutes": 60, "actual_minutes": null, "requester_attachments": [], "support_attachments": []}$work_sr_example$::jsonb,
    NULL,
    '0.28.2'
)
ON CONFLICT (object_key, schema_version) DO UPDATE SET
    core_schema = EXCLUDED.core_schema,
    example_core = EXCLUDED.example_core,
    change_note = EXCLUDED.change_note,
    introduced_in = EXCLUDED.introduced_in;

-- Procedure catalog attachment inputs and outputs. Statements match
-- db/init/17_process_procedures.sql for the procedures whose schemas changed.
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
  },
  {
    "key": "requester_attachments",
    "type": "attachments",
    "required": false,
    "source": "context_only",
    "label": {
      "english": "Requester attachments",
      "russian": "Вложения заявителя"
    },
    "description": {
      "english": "One or more attachment lists from the process context to link into the service request requester attachments.",
      "russian": "Один или несколько списков вложений из контекста процесса для привязки во вложения заявителя сервисного запроса."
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
$pp_work_service_request_create_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440002',
    'work.service_request.update',
    'work.service_request',
    'update',
    'system',
    'json',
    1,
    $pp_work_service_request_update_name${"english": "Update", "russian": "Обновить"}$pp_work_service_request_update_name$::jsonb,
    $pp_work_service_request_update_description${"english": "Updates the service request identified by target_id from the process context. Optional inputs set status, approval status, priority, assignee (user), fulfillment group, watch list, and a work note. Writes the request id and the status after the update.", "russian": "Обновляет сервисный запрос, id которого (target_id) берётся из контекста процесса. Необязательные входы задают статус, статус согласования, приоритет, исполнителя (учётная запись), группу исполнения, список наблюдателей и рабочую заметку. Записывает id запроса и статус после обновления."}$pp_work_service_request_update_description$::jsonb,
    $pp_work_service_request_update_input$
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
      "english": "UUID of the service request to update (from process context).",
      "russian": "UUID обновляемого сервисного запроса (из контекста процесса)."
    }
  },
  {
    "key": "status",
    "type": "enum",
    "required": false,
    "source": "both",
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
      "english": "New lifecycle status.",
      "russian": "Новый статус жизненного цикла."
    }
  },
  {
    "key": "approval_status",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "not_required",
      "pending",
      "approved",
      "auto_approved",
      "rejected",
      "auto_rejected",
      "cancelled"
    ],
    "label": {
      "english": "Approval status",
      "russian": "Статус согласования"
    },
    "description": {
      "english": "New approval outcome status.",
      "russian": "Новый статус согласования."
    }
  },
  {
    "key": "priority",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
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
      "english": "Updated priority.",
      "russian": "Обновлённый приоритет."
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
    "key": "actual_minutes",
    "type": "integer",
    "required": false,
    "source": "both",
    "label": {
      "english": "Actual time",
      "russian": "Фактическое время"
    },
    "description": {
      "english": "Actual work time spent on the service request itself (in minutes).",
      "russian": "Фактическое рабочее время по самому сервисному запросу (в минутах)."
    }
  },
  {
    "key": "requester_attachments",
    "type": "attachments",
    "required": false,
    "source": "context_only",
    "label": {
      "english": "Requester attachments",
      "russian": "Вложения заявителя"
    },
    "description": {
      "english": "One or more attachment lists from the process context to append to the service request requester attachments. Files already linked to the request are kept, and duplicate files are not added again.",
      "russian": "Один или несколько списков вложений из контекста процесса для добавления во вложения заявителя сервисного запроса. Уже привязанные файлы сохраняются, повторы не добавляются."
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
      "english": "One or more attachment lists from the process context to append to the service request support attachments. Files already linked to the request are kept, and duplicate files are not added again.",
      "russian": "Один или несколько списков вложений из контекста процесса для добавления во вложения поддержки сервисного запроса. Уже привязанные файлы сохраняются, повторы не добавляются."
    }
  }
]
$pp_work_service_request_update_input$::jsonb,
    $pp_work_service_request_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Service request ID",
      "russian": "ID сервисного запроса"
    },
    "description": {
      "english": "UUID of the updated service request.",
      "russian": "UUID обновлённого сервисного запроса."
    },
    "example": "<uuid>"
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
      "english": "Status after update.",
      "russian": "Статус после обновления."
    },
    "example": "in_progress"
  },
  {
    "key": "requester_attachments",
    "type": "attachments",
    "label": {
      "english": "Requester attachments",
      "russian": "Вложения заявителя"
    },
    "description": {
      "english": "Active requester attachments on the service request after the update.",
      "russian": "Активные вложения заявителя сервисного запроса после обновления."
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
      "english": "Active support attachments on the service request after the update.",
      "russian": "Активные вложения поддержки сервисного запроса после обновления."
    }
  }
]
$pp_work_service_request_update_output$::jsonb,
    true
),
(
    '991e8400-e29b-41d4-a716-446655440001',
    'work.manual_task.create',
    'work.manual_task',
    'create',
    'manual',
    'json',
    1,
    $pp_work_manual_task_create_name${"english": "Create", "russian": "Создать"}$pp_work_manual_task_create_name$::jsonb,
    $pp_work_manual_task_create_description${"english": "Creates a manual task assigned to a participant, account, or group, with an optional description and KB article, and waits until the assignee completes it. Writes the task id, number, outcome, completed_by, and completed_at.", "russian": "Создаёт ручную задачу, назначенную участнику, учётной записи или группе, с необязательными описанием и статьёй БЗ, и переводит токен в ожидание до её завершения. Записывает id задачи, номер, результат, кто завершил и время завершения."}$pp_work_manual_task_create_description$::jsonb,
    $pp_work_manual_task_create_input$
[
  {
    "key": "title",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Title",
      "russian": "Заголовок"
    },
    "description": {
      "english": "Short title of the activity; defaults to the step name when omitted.",
      "russian": "Краткий заголовок активности; если не указан, используется название шага."
    }
  },
  {
    "key": "parent_id",
    "type": "uuid",
    "required": false,
    "source": "context_only",
    "label": {
      "english": "Parent object ID",
      "russian": "ID родительского объекта"
    },
    "description": {
      "english": "UUID of the parent object from the process context (for example a service order or service request).",
      "russian": "UUID родительского объекта из контекста процесса (например заказа услуги или сервисного запроса)."
    }
  },
  {
    "key": "assignee",
    "type": "assignee",
    "required": true,
    "source": "literal_only",
    "label": {
      "english": "Assignee",
      "russian": "Исполнитель"
    },
    "description": {
      "english": "Assigned group, account, or participant.",
      "russian": "Ответственная группа, учётная запись или участник."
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
      "english": "Instructions for the manual task.",
      "russian": "Описание ручной задачи для исполнителя."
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
      "english": "Published Knowledge Base article linked to the manual task.",
      "russian": "Опубликованная статья базы знаний, привязанная к задаче."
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
      "english": "Estimated work time for the manual task (in minutes).",
      "russian": "Плановое рабочее время по ручной задаче (в минутах)."
    }
  },
  {
    "key": "wbs_code",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "WBS code",
      "russian": "Код СРР (WBS)"
    },
    "description": {
      "english": "Optional hierarchical WBS code (for example 1.1 or 1.2.1).",
      "russian": "Необязательный иерархический код СРР (WBS), например 1.1 или 1.2.1."
    }
  },
  {
    "key": "phase",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Phase",
      "russian": "Фаза проекта"
    },
    "description": {
      "english": "Optional project phase label for WBS and Gantt grouping.",
      "russian": "Необязательная метка фазы проекта для группировки в СРР и диаграмме Ганта."
    }
  },
  {
    "key": "work_stream",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Work stream",
      "russian": "Рабочий поток"
    },
    "description": {
      "english": "Optional work stream label for WBS and Gantt grouping.",
      "russian": "Необязательная метка рабочего потока для группировки в СРР и диаграмме Ганта."
    }
  },
  {
    "key": "planned_start_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Planned start",
      "russian": "Плановое начало"
    },
    "description": {
      "english": "Planned start timestamp for Gantt scheduling.",
      "russian": "Плановое начало для планирования на диаграмме Ганта."
    }
  },
  {
    "key": "planned_end_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Planned end",
      "russian": "Плановое окончание"
    },
    "description": {
      "english": "Planned end timestamp for Gantt scheduling.",
      "russian": "Плановое окончание для планирования на диаграмме Ганта."
    }
  },
  {
    "key": "attachments",
    "type": "attachments",
    "required": false,
    "source": "context_only",
    "label": {
      "english": "Attachments",
      "russian": "Вложения"
    },
    "description": {
      "english": "One or more attachment lists from the process context to link into the manual task attachments.",
      "russian": "Один или несколько списков вложений из контекста процесса для привязки во вложения ручной задачи."
    }
  }
]
$pp_work_manual_task_create_input$::jsonb,
    $pp_work_manual_task_create_output$
[
  {
    "key": "activity_id",
    "type": "uuid",
    "label": {
      "english": "Activity id",
      "russian": "Идентификатор активности"
    },
    "description": {
      "english": "Id of the completed manual task.",
      "russian": "Идентификатор завершённой ручной задачи."
    },
    "example": "<uuid>"
  },
  {
    "key": "number",
    "type": "string",
    "label": {
      "english": "Number",
      "russian": "Номер"
    },
    "description": {
      "english": "Display number of the manual task (ma-XXXXXX).",
      "russian": "Номер ручной задачи для отображения (ma-XXXXXX)."
    },
    "example": "ma-000105"
  },
  {
    "key": "outcome",
    "type": "enum",
    "enum": [
      "succeeded",
      "cancelled",
      "failed",
      "skipped"
    ],
    "label": {
      "english": "Outcome",
      "russian": "Результат"
    },
    "description": {
      "english": "How the manual task finished.",
      "russian": "Чем завершилась ручная задача."
    },
    "example": "succeeded"
  },
  {
    "key": "completed_by",
    "type": "uuid",
    "label": {
      "english": "Completed by",
      "russian": "Кто завершил"
    },
    "description": {
      "english": "Account that completed the manual task.",
      "russian": "Учётная запись, которая завершила ручную задачу."
    },
    "example": "<uuid>"
  },
  {
    "key": "completed_at",
    "type": "date-time",
    "label": {
      "english": "Completed at",
      "russian": "Время завершения"
    },
    "description": {
      "english": "When the manual task was completed.",
      "russian": "Когда ручная задача была завершена."
    },
    "example": "2026-10-20T12:00:00Z"
  },
  {
    "key": "estimated_minutes",
    "type": "integer",
    "label": {
      "english": "Estimated time (min)",
      "russian": "Плановое время (мин)"
    },
    "description": {
      "english": "Estimated work time of the manual task, in whole minutes.",
      "russian": "Плановое рабочее время ручной задачи, в целых минутах."
    },
    "example": 60
  },
  {
    "key": "actual_minutes",
    "type": "integer",
    "label": {
      "english": "Actual time (min)",
      "russian": "Фактическое время (мин)"
    },
    "description": {
      "english": "Actual work time spent on the manual task, in whole minutes.",
      "russian": "Фактическое рабочее время ручной задачи, в целых минутах."
    },
    "example": 45
  },
  {
    "key": "started_at",
    "type": "date-time",
    "label": {
      "english": "Started at",
      "russian": "Время начала"
    },
    "description": {
      "english": "When the manual task actually started.",
      "russian": "Когда ручная задача фактически началась."
    },
    "example": "2026-10-20T11:15:00Z"
  },
  {
    "key": "attachments",
    "type": "attachments",
    "label": {
      "english": "Attachments",
      "russian": "Вложения"
    },
    "description": {
      "english": "Active attachments on the manual task.",
      "russian": "Активные вложения ручной задачи."
    }
  }
]
$pp_work_manual_task_create_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440013',
    'work.manual_task.update',
    'work.manual_task',
    'update',
    'manual',
    'json',
    1,
    $pp_work_manual_task_update_name${"english": "Update", "russian": "Обновить"}$pp_work_manual_task_update_name$::jsonb,
    $pp_work_manual_task_update_description${"english": "Updates the manual task identified by target_id from the process context. Optional inputs set the assignee, the description, and the lifecycle status. Writes the task id and the status after the update.", "russian": "Обновляет ручную задачу, id которой (target_id) берётся из контекста процесса. Необязательные входы задают исполнителя, описание и статус жизненного цикла. Записывает id задачи и статус после обновления."}$pp_work_manual_task_update_description$::jsonb,
    $pp_work_manual_task_update_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target manual task ID",
      "russian": "ID целевой ручной задачи"
    },
    "description": {
      "english": "UUID of the manual task to update (from process context).",
      "russian": "UUID обновляемой ручной задачи (из контекста процесса)."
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
      "english": "New assigned group, account, or participant.",
      "russian": "Новая ответственная группа, учётная запись или участник."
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
      "english": "Updated description of the manual task.",
      "russian": "Обновлённое описание ручной задачи."
    }
  },
  {
    "key": "status",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "new",
      "in_progress",
      "paused",
      "complete"
    ],
    "label": {
      "english": "Status",
      "russian": "Статус"
    },
    "description": {
      "english": "New lifecycle status.",
      "russian": "Новый статус жизненного цикла."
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
      "english": "Estimated work time for the manual task (in minutes).",
      "russian": "Плановое рабочее время по ручной задаче (в минутах)."
    }
  },
  {
    "key": "actual_minutes",
    "type": "integer",
    "required": false,
    "source": "both",
    "label": {
      "english": "Actual time",
      "russian": "Фактическое время"
    },
    "description": {
      "english": "Actual work time spent on the manual task (in minutes).",
      "russian": "Фактическое рабочее время по ручной задаче (в минутах)."
    }
  },
  {
    "key": "wbs_code",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "WBS code",
      "russian": "Код СРР (WBS)"
    },
    "description": {
      "english": "Optional hierarchical WBS code (for example 1.1 or 1.2.1).",
      "russian": "Необязательный иерархический код СРР (WBS), например 1.1 или 1.2.1."
    }
  },
  {
    "key": "phase",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Phase",
      "russian": "Фаза проекта"
    },
    "description": {
      "english": "Optional project phase label for WBS and Gantt grouping.",
      "russian": "Необязательная метка фазы проекта для группировки в СРР и диаграмме Ганта."
    }
  },
  {
    "key": "work_stream",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Work stream",
      "russian": "Рабочий поток"
    },
    "description": {
      "english": "Optional work stream label for WBS and Gantt grouping.",
      "russian": "Необязательная метка рабочего потока для группировки в СРР и диаграмме Ганта."
    }
  },
  {
    "key": "planned_start_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Planned start",
      "russian": "Плановое начало"
    },
    "description": {
      "english": "Planned start timestamp for Gantt scheduling.",
      "russian": "Плановое начало для планирования на диаграмме Ганта."
    }
  },
  {
    "key": "planned_end_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Planned end",
      "russian": "Плановое окончание"
    },
    "description": {
      "english": "Planned end timestamp for Gantt scheduling.",
      "russian": "Плановое окончание для планирования на диаграмме Ганта."
    }
  },
  {
    "key": "started_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Started at",
      "russian": "Время начала"
    },
    "description": {
      "english": "Actual start timestamp.",
      "russian": "Фактическое время начала."
    }
  },
  {
    "key": "attachments",
    "type": "attachments",
    "required": false,
    "source": "context_only",
    "label": {
      "english": "Attachments",
      "russian": "Вложения"
    },
    "description": {
      "english": "One or more attachment lists from the process context to append to the manual task attachments. Files already linked are kept, and duplicate files are not added again.",
      "russian": "Один или несколько списков вложений из контекста процесса для добавления во вложения ручной задачи. Уже привязанные файлы сохраняются, повторы не добавляются."
    }
  }
]
$pp_work_manual_task_update_input$::jsonb,
    $pp_work_manual_task_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Manual task ID",
      "russian": "ID ручной задачи"
    },
    "description": {
      "english": "UUID of the updated manual task.",
      "russian": "UUID обновлённой ручной задачи."
    },
    "example": "<uuid>"
  },
  {
    "key": "status",
    "type": "enum",
    "enum": [
      "new",
      "in_progress",
      "paused",
      "complete"
    ],
    "label": {
      "english": "Status",
      "russian": "Статус"
    },
    "description": {
      "english": "Status after update.",
      "russian": "Статус после обновления."
    },
    "example": "in_progress"
  },
  {
    "key": "attachments",
    "type": "attachments",
    "label": {
      "english": "Attachments",
      "russian": "Вложения"
    },
    "description": {
      "english": "Active attachments on the manual task after the update.",
      "russian": "Активные вложения ручной задачи после обновления."
    }
  }
]
$pp_work_manual_task_update_output$::jsonb,
    true
),
(
    '991e8400-e29b-41d4-a716-446655440003',
    'work.acceptance.create',
    'work.acceptance',
    'create',
    'manual',
    'json',
    1,
    $pp_work_acceptance_create_name${"english": "Create", "russian": "Создать"}$pp_work_acceptance_create_name$::jsonb,
    $pp_work_acceptance_create_description${"english": "Creates an acceptance assigned to a participant, account, or group, with an optional description, and waits until the recipient accepts or rejects the result. Writes the acceptance id, number, outcome, acceptance_notes, rejection_notes, completed_by, and completed_at.", "russian": "Создаёт приёмку, назначенную участнику, учётной записи или группе, с необязательным описанием, и переводит токен в ожидание решения. Записывает id приёмки, номер, результат, комментарии, кто завершил и время завершения."}$pp_work_acceptance_create_description$::jsonb,
    $pp_work_acceptance_create_input$
[
  {
    "key": "title",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Title",
      "russian": "Заголовок"
    },
    "description": {
      "english": "Short title of the activity; defaults to the step name when omitted.",
      "russian": "Краткий заголовок активности; если не указан, используется название шага."
    }
  },
  {
    "key": "parent_id",
    "type": "uuid",
    "required": false,
    "source": "context_only",
    "label": {
      "english": "Parent object ID",
      "russian": "ID родительского объекта"
    },
    "description": {
      "english": "UUID of the parent object from the process context (for example a service order or service request).",
      "russian": "UUID родительского объекта из контекста процесса (например заказа услуги или сервисного запроса)."
    }
  },
  {
    "key": "assignee",
    "type": "assignee",
    "required": true,
    "source": "literal_only",
    "label": {
      "english": "Assignee",
      "russian": "Исполнитель"
    },
    "description": {
      "english": "Assigned group, account, or participant.",
      "russian": "Ответственная группа, учётная запись или участник."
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
      "english": "Instructions for the acceptance.",
      "russian": "Описание приёмки для принимающего."
    }
  },
  {
    "key": "wbs_code",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "WBS code",
      "russian": "Код СРР (WBS)"
    },
    "description": {
      "english": "Optional hierarchical WBS code (for example 1.1 or 1.2.1).",
      "russian": "Необязательный иерархический код СРР (WBS), например 1.1 или 1.2.1."
    }
  },
  {
    "key": "phase",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Phase",
      "russian": "Фаза проекта"
    },
    "description": {
      "english": "Optional project phase label for WBS and Gantt grouping.",
      "russian": "Необязательная метка фазы проекта для группировки в СРР и диаграмме Ганта."
    }
  },
  {
    "key": "work_stream",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Work stream",
      "russian": "Рабочий поток"
    },
    "description": {
      "english": "Optional work stream label for WBS and Gantt grouping.",
      "russian": "Необязательная метка рабочего потока для группировки в СРР и диаграмме Ганта."
    }
  },
  {
    "key": "planned_start_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Planned start",
      "russian": "Плановое начало"
    },
    "description": {
      "english": "Planned start timestamp for Gantt scheduling.",
      "russian": "Плановое начало для планирования на диаграмме Ганта."
    }
  },
  {
    "key": "planned_end_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Planned end",
      "russian": "Плановое окончание"
    },
    "description": {
      "english": "Planned end timestamp for Gantt scheduling.",
      "russian": "Плановое окончание для планирования на диаграмме Ганта."
    }
  },
  {
    "key": "attachments",
    "type": "attachments",
    "required": false,
    "source": "context_only",
    "label": {
      "english": "Attachments",
      "russian": "Вложения"
    },
    "description": {
      "english": "One or more attachment lists from the process context to link into the acceptance attachments.",
      "russian": "Один или несколько списков вложений из контекста процесса для привязки во вложения приёмки."
    }
  }
]
$pp_work_acceptance_create_input$::jsonb,
    $pp_work_acceptance_create_output$
[
  {
    "key": "activity_id",
    "type": "uuid",
    "label": {
      "english": "Activity id",
      "russian": "Идентификатор активности"
    },
    "description": {
      "english": "Id of the completed acceptance.",
      "russian": "Идентификатор завершённой приёмки."
    },
    "example": "<uuid>"
  },
  {
    "key": "number",
    "type": "string",
    "label": {
      "english": "Number",
      "russian": "Номер"
    },
    "description": {
      "english": "Display number of the acceptance (ac-XXXXXX).",
      "russian": "Номер приёмки для отображения (ac-XXXXXX)."
    },
    "example": "ac-000105"
  },
  {
    "key": "outcome",
    "type": "enum",
    "enum": [
      "accepted",
      "rejected",
      "cancelled"
    ],
    "label": {
      "english": "Outcome",
      "russian": "Результат"
    },
    "description": {
      "english": "How the acceptance finished.",
      "russian": "Чем завершилась приёмка."
    },
    "example": "accepted"
  },
  {
    "key": "acceptance_notes",
    "type": "string",
    "label": {
      "english": "Acceptance notes",
      "russian": "Комментарий к приёмке"
    },
    "description": {
      "english": "Notes recorded when accepted.",
      "russian": "Комментарий к приёмке."
    }
  },
  {
    "key": "rejection_notes",
    "type": "string",
    "label": {
      "english": "Rejection notes",
      "russian": "Комментарий к отклонению"
    },
    "description": {
      "english": "Notes recorded when rejected.",
      "russian": "Комментарий к отклонению."
    }
  },
  {
    "key": "completed_by",
    "type": "uuid",
    "label": {
      "english": "Completed by",
      "russian": "Кто завершил"
    },
    "description": {
      "english": "Account that completed the acceptance.",
      "russian": "Учётная запись, которая завершила приёмку."
    },
    "example": "<uuid>"
  },
  {
    "key": "completed_at",
    "type": "date-time",
    "label": {
      "english": "Completed at",
      "russian": "Время завершения"
    },
    "description": {
      "english": "When the acceptance was completed.",
      "russian": "Когда приёмка была завершена."
    },
    "example": "2026-10-20T12:00:00Z"
  },
  {
    "key": "started_at",
    "type": "date-time",
    "label": {
      "english": "Started at",
      "russian": "Время начала"
    },
    "description": {
      "english": "When the acceptance actually started.",
      "russian": "Когда приёмка фактически началась."
    },
    "example": "2026-10-20T11:15:00Z"
  },
  {
    "key": "attachments",
    "type": "attachments",
    "label": {
      "english": "Attachments",
      "russian": "Вложения"
    },
    "description": {
      "english": "Active attachments on the acceptance.",
      "russian": "Активные вложения приёмки."
    }
  }
]
$pp_work_acceptance_create_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440017',
    'work.acceptance.update',
    'work.acceptance',
    'update',
    'manual',
    'json',
    1,
    $pp_work_acceptance_update_name${"english": "Update", "russian": "Обновить"}$pp_work_acceptance_update_name$::jsonb,
    $pp_work_acceptance_update_description${"english": "Updates the acceptance identified by target_id from the process context. Optional inputs set the assignee, the description, and the lifecycle status. An acceptance has no paused state. Writes the acceptance id and the status after the update.", "russian": "Обновляет приёмку, id которой (target_id) берётся из контекста процесса. Необязательные входы задают исполнителя, описание и статус жизненного цикла. У приёмки нет состояния паузы. Записывает id приёмки и статус после обновления."}$pp_work_acceptance_update_description$::jsonb,
    $pp_work_acceptance_update_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target acceptance ID",
      "russian": "ID целевой приёмки"
    },
    "description": {
      "english": "UUID of the acceptance to update (from process context).",
      "russian": "UUID обновляемой приёмки (из контекста процесса)."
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
      "english": "New assigned group, account, or participant.",
      "russian": "Новая ответственная группа, учётная запись или участник."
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
      "english": "Updated description of the acceptance.",
      "russian": "Обновлённое описание приёмки."
    }
  },
  {
    "key": "status",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "new",
      "in_progress",
      "complete"
    ],
    "label": {
      "english": "Status",
      "russian": "Статус"
    },
    "description": {
      "english": "New lifecycle status.",
      "russian": "Новый статус жизненного цикла."
    }
  },
  {
    "key": "wbs_code",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "WBS code",
      "russian": "Код СРР (WBS)"
    },
    "description": {
      "english": "Optional hierarchical WBS code (for example 1.1 or 1.2.1).",
      "russian": "Необязательный иерархический код СРР (WBS), например 1.1 или 1.2.1."
    }
  },
  {
    "key": "phase",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Phase",
      "russian": "Фаза проекта"
    },
    "description": {
      "english": "Optional project phase label for WBS and Gantt grouping.",
      "russian": "Необязательная метка фазы проекта для группировки в СРР и диаграмме Ганта."
    }
  },
  {
    "key": "work_stream",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Work stream",
      "russian": "Рабочий поток"
    },
    "description": {
      "english": "Optional work stream label for WBS and Gantt grouping.",
      "russian": "Необязательная метка рабочего потока для группировки в СРР и диаграмме Ганта."
    }
  },
  {
    "key": "planned_start_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Planned start",
      "russian": "Плановое начало"
    },
    "description": {
      "english": "Planned start timestamp for Gantt scheduling.",
      "russian": "Плановое начало для планирования на диаграмме Ганта."
    }
  },
  {
    "key": "planned_end_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Planned end",
      "russian": "Плановое окончание"
    },
    "description": {
      "english": "Planned end timestamp for Gantt scheduling.",
      "russian": "Плановое окончание для планирования на диаграмме Ганта."
    }
  },
  {
    "key": "started_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Started at",
      "russian": "Время начала"
    },
    "description": {
      "english": "Actual start timestamp.",
      "russian": "Фактическое время начала."
    }
  },
  {
    "key": "attachments",
    "type": "attachments",
    "required": false,
    "source": "context_only",
    "label": {
      "english": "Attachments",
      "russian": "Вложения"
    },
    "description": {
      "english": "One or more attachment lists from the process context to append to the acceptance attachments. Files already linked are kept, and duplicate files are not added again.",
      "russian": "Один или несколько списков вложений из контекста процесса для добавления во вложения приёмки. Уже привязанные файлы сохраняются, повторы не добавляются."
    }
  }
]
$pp_work_acceptance_update_input$::jsonb,
    $pp_work_acceptance_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Acceptance ID",
      "russian": "ID приёмки"
    },
    "description": {
      "english": "UUID of the updated acceptance.",
      "russian": "UUID обновлённой приёмки."
    },
    "example": "<uuid>"
  },
  {
    "key": "status",
    "type": "enum",
    "enum": [
      "new",
      "in_progress",
      "complete"
    ],
    "label": {
      "english": "Status",
      "russian": "Статус"
    },
    "description": {
      "english": "Status after update.",
      "russian": "Статус после обновления."
    },
    "example": "in_progress"
  },
  {
    "key": "attachments",
    "type": "attachments",
    "label": {
      "english": "Attachments",
      "russian": "Вложения"
    },
    "description": {
      "english": "Active attachments on the acceptance after the update.",
      "russian": "Активные вложения приёмки после обновления."
    }
  }
]
$pp_work_acceptance_update_output$::jsonb,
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
        'm_0.28.17',
        'Enabled shared-blob logical file references in app.fs (dropped unique storage_key, added source_file_id and live per-entity dedupe index), added app.service_orders.submitted_at for deferred attachment upload submission, added optional attachment lists to event schema version 1 for catalog.service_order, work.manual_task, work.acceptance, and work.service_request, and added optional attachment inputs and outputs to the procedure catalog for work.service_request, work.manual_task, and work.acceptance.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.28.17', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
