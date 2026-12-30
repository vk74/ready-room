-- Version: 0.29.20
-- Description: Adds optional work_notes and outcome_notes on app.activity_manual_tasks, reopen_count, last_reopened_at, and drop_reason on app.service_requests, race_group_id on app.process_tokens, shrinks work and activity status enums, adds status-transition triggers, auto-close settings and the work-auto-close cron job, and six Work permissions for service-request and manual-task execute, manual-task assign, and manual-task work notes. Removes work:requests:history:export, work:manual_tasks:history:export, work:approvals:history:export, and work:acceptances:history:export.
-- Backend file: m_0.29.20_work_assignment_and_manual_task_work_notes.sql
--
-- Changes in v0.29.20:
-- - Appends app.activity_manual_tasks.work_notes TEXT as the last column. COMMENT ON COLUMN matches db/init/05_tables.sql.
-- - work.manual_task schema version 1 adds optional work_notes, and example_core includes work_notes as null. schema_version stays 1; work_notes is not required. The row matches db/init/08_system_entities.sql.
-- - Seeds work:requests:work:execute:all, work:manual_tasks:execute:all, work:manual_tasks:assign:all, work:manual_tasks:work_notes:read, work:manual_tasks:work_notes:update:own, and work:manual_tasks:work_notes:update:all.
-- - Grants the six keys to sysadmins and role.work.admin. Grants work:manual_tasks:work_notes:read to role.work.auditor. Grants work:manual_tasks:assign:all, work:manual_tasks:work_notes:read, and work:manual_tasks:work_notes:update:all to role.work.serviceCoordinator and role.work.servicePracticeManager. Grants work:manual_tasks:work_notes:update:own to role.users.registered. role.work.serviceCoordinator and role.work.servicePracticeManager do not receive work:requests:work:execute:all or work:manual_tasks:execute:all.
-- - Appends reopen_count, last_reopened_at, and drop_reason on app.service_requests, outcome_notes on app.activity_manual_tasks, and race_group_id on app.process_tokens. Drops approval pause_reason and actual_start_at, and acceptance actual_start_at.
-- - Recreates app.work_item_status, app.activity_approval_status, and app.activity_acceptance_status. Drops app.activity_approval_pause_reason. Recreates the four status-transition triggers and the open-queue indexes. Adds idx_service_requests_resolved_autoclose and idx_process_tokens_race_group.
-- - Upserts work.service_request, work.manual_task, work.approval, and work.acceptance schema version 1, registers work.service_request.reopened and work.service_request.dropped, seeds AdminApp.Practices lifecycle.auto_close_enabled and lifecycle.auto_close_after_hours, upserts the work procedure catalog rows, and schedules work-auto-close.
-- - Sets app.instance.schema_version to 0.29.20.
-- - Upserts work.incident, work.problem, and work.change procedure catalog rows whose status enums use dropped in place of reopened, matching db/init/17_process_procedures.sql.
-- - Upserts work.approval.created so the description no longer lists pause reason on the approval snapshot, matching db/init/08_system_entities.sql.
-- - Removes work:requests:history:export, work:manual_tasks:history:export, work:approvals:history:export, and work:acceptances:history:export, and their group_permissions grants. Matching *:history:read keys stay. Updates role.work.auditor group_description so it no longer mentions history export, matching db/init/09_authorization.sql.
--
-- Destructive-affects: ROWS app.permissions (work:requests:history:export, work:manual_tasks:history:export, work:approvals:history:export, work:acceptances:history:export); ROWS app.group_permissions for those four keys
-- Destructive-data-loss: four Work history-export permission rows and every group grant of those keys

BEGIN;

-- Last column so attnum matches a fresh CREATE TABLE in db/init/05_tables.sql.
ALTER TABLE app.activity_manual_tasks ADD COLUMN IF NOT EXISTS work_notes TEXT;

COMMENT ON COLUMN app.activity_manual_tasks.work_notes IS 'Internal support notes on a manual task. Nullable; max 4000 runes enforced by the API.';

-- Event schema version 1 stays in place. work_notes is optional, so producers
-- that omit it remain valid. Statements match db/init/08_system_entities.sql.
INSERT INTO app.event_object_schemas (
    object_key, schema_version, core_schema, example_core, change_note, introduced_in
) VALUES (
    'work.manual_task',
    1,
    $work_mt_schema${
  "type": "object",
  "additionalProperties": false,
  "required": ["task_number", "parent_kind", "parent_id", "process_token_id", "title", "description", "kb_article_id", "assigned_group_id", "assigned_user_id", "status", "outcome", "pause_reason", "completed_by", "completed_at", "estimated_effort_minutes", "actual_effort_minutes", "wbs_path", "phase", "work_stream", "execution_calendar_window_start_at", "execution_calendar_window_end_at", "actual_start_at", "predecessor_ids"],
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
    "estimated_effort_minutes": {"type": ["integer", "null"], "x-label": {"english": "Estimated effort (min)", "russian": "Оценка трудозатрат (мин)"}, "x-description": {"english": "Estimated work effort in whole minutes. Effort, not an execution calendar window.", "russian": "Оценка трудозатрат в целых минутах. Трудозатраты, а не календарное окно выполнения."}},
    "actual_effort_minutes": {"type": ["integer", "null"], "x-label": {"english": "Actual effort (min)", "russian": "Фактические трудозатраты (мин)"}, "x-description": {"english": "Actual work effort in whole minutes. Effort, not an execution calendar window.", "russian": "Фактические трудозатраты в целых минутах. Трудозатраты, а не календарное окно выполнения."}},
    "wbs_path": {"type": ["string", "null"], "x-label": {"english": "WBS path", "russian": "Позиция в WBS"}, "x-description": {"english": "Position in the work breakdown structure (for example 1.1 or 1.2.1). Not a billing code.", "russian": "Позиция в структуре работ WBS (например 1.1 или 1.2.1). Не код биллинга."}},
    "wbs_billing_code": {"type": ["string", "null"], "x-label": {"english": "WBS billing code", "russian": "Код биллинга WBS"}, "x-description": {"english": "Billing code for the WBS position. A billing identifier, not the WBS path.", "russian": "Код биллинга позиции WBS. Идентификатор биллинга, а не позиция в WBS."}},
    "phase": {"type": ["string", "null"], "x-label": {"english": "Phase", "russian": "Фаза"}, "x-description": {"english": "Phase used to group the work.", "russian": "Фаза, по которой группируется работа."}},
    "work_stream": {"type": ["string", "null"], "x-label": {"english": "Work stream", "russian": "Поток работ"}, "x-description": {"english": "Work stream used to group the work.", "russian": "Поток работ, по которому группируется работа."}},
    "execution_calendar_window_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window start", "russian": "Начало календарного окна выполнения"}, "x-description": {"english": "Start of the execution calendar window. A calendar bound, not work effort.", "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."}},
    "execution_calendar_window_end_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window end", "russian": "Конец календарного окна выполнения"}, "x-description": {"english": "End of the execution calendar window. A calendar bound, not work effort. Not before the start when both are set.", "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты. Не раньше начала, если заданы оба конца."}},
    "actual_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Actual start", "russian": "Фактическое начало"}, "x-description": {"english": "When the work actually started. Not the start of the execution calendar window.", "russian": "Фактическое начало работы. Не начало календарного окна выполнения."}},
    "predecessor_ids": {"type": ["array", "null"], "items": {"type": "string", "format": "uuid"}, "x-label": {"english": "Predecessors", "russian": "Предшественники"}},
    "work_notes": {"type": ["string", "null"], "x-label": {"english": "Work notes", "russian": "Рабочие заметки"}, "x-description": {"english": "Internal support notes on the manual task, up to 4000 characters; restricted to managers and auditors.", "russian": "Внутренние рабочие заметки поддержки по ручной задаче, до 4000 символов; доступны только менеджерам задачи и аудиторам."}},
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
    '{"task_number": "ma-00012k", "parent_kind": "service_request", "parent_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "process_token_id": "7c2e9b14-6a8d-4f31-9c05-2e6b8a1d4f70", "title": "Confirm VPN access", "description": "Check that the contractor can connect.", "kb_article_id": null, "assigned_group_id": "770e8400-e29b-41d4-a716-446655440001", "assigned_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "status": "complete", "outcome": "succeeded", "pause_reason": null, "completed_by": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "completed_at": "2026-10-26T09:30:00Z", "estimated_effort_minutes": 60, "actual_effort_minutes": 45, "wbs_path": "1.1", "wbs_billing_code": null, "phase": "Implementation", "work_stream": "Network", "execution_calendar_window_start_at": null, "execution_calendar_window_end_at": null, "actual_start_at": "2026-10-26T08:45:00Z", "predecessor_ids": null, "work_notes": null, "attachments": []}'::jsonb,
    NULL,
    '0.25.2'
)
ON CONFLICT (object_key, schema_version) DO UPDATE SET
    core_schema = EXCLUDED.core_schema,
    example_core = EXCLUDED.example_core,
    change_note = EXCLUDED.change_note,
    introduced_in = EXCLUDED.introduced_in;

-- Work execute, assign, and manual-task work-notes permissions.
-- granted_by is the seeded admin principal (app.users.username = 'admin'),
-- the same row 09_authorization.sql records.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('work:requests:work:execute:all', 'work', 'Execute lifecycle transitions and log actual effort on all service requests (administrative override)'),
    ('work:manual_tasks:execute:all', 'work', 'Execute lifecycle transitions, complete, and log actual effort on all manual tasks (administrative override)'),
    ('work:manual_tasks:assign:all', 'work', 'Assign group or specialist on all manual tasks'),
    ('work:manual_tasks:work_notes:read', 'work', 'View internal work notes on manual tasks and in history'),
    ('work:manual_tasks:work_notes:update:own', 'work', 'Edit internal work notes on managed manual tasks'),
    ('work:manual_tasks:work_notes:update:all', 'work', 'Edit internal work notes on all manual tasks')
ON CONFLICT (permission_key) DO NOTHING;

DO $$
DECLARE
    sys_user_id UUID;
    sysadmins_group_id UUID;
    work_admin_group_id UUID;
    work_auditor_group_id UUID;
    work_coordinator_group_id UUID;
    work_pm_group_id UUID;
    reg_users_group_id UUID;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'work assignment and manual task work notes migration failed: admin user is missing.';
    END IF;

    SELECT group_id INTO sysadmins_group_id FROM app.groups WHERE group_name = 'sysadmins' LIMIT 1;
    SELECT group_id INTO work_admin_group_id FROM app.groups WHERE group_name = 'role.work.admin' LIMIT 1;
    SELECT group_id INTO work_auditor_group_id FROM app.groups WHERE group_name = 'role.work.auditor' LIMIT 1;
    SELECT group_id INTO work_coordinator_group_id FROM app.groups WHERE group_name = 'role.work.serviceCoordinator' LIMIT 1;
    SELECT group_id INTO work_pm_group_id FROM app.groups WHERE group_name = 'role.work.servicePracticeManager' LIMIT 1;
    SELECT group_id INTO reg_users_group_id FROM app.groups WHERE group_name = 'role.users.registered' LIMIT 1;
    IF sysadmins_group_id IS NULL
       OR work_admin_group_id IS NULL
       OR work_auditor_group_id IS NULL
       OR work_coordinator_group_id IS NULL
       OR work_pm_group_id IS NULL
       OR reg_users_group_id IS NULL THEN
        RAISE EXCEPTION 'work assignment and manual task work notes migration failed: a required group is missing.';
    END IF;

    -- sysadmins and role.work.admin: all six new keys.
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT sysadmins_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'work:requests:work:execute:all',
        'work:manual_tasks:execute:all',
        'work:manual_tasks:assign:all',
        'work:manual_tasks:work_notes:read',
        'work:manual_tasks:work_notes:update:own',
        'work:manual_tasks:work_notes:update:all'
    )
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT work_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'work:requests:work:execute:all',
        'work:manual_tasks:execute:all',
        'work:manual_tasks:assign:all',
        'work:manual_tasks:work_notes:read',
        'work:manual_tasks:work_notes:update:own',
        'work:manual_tasks:work_notes:update:all'
    )
    ON CONFLICT DO NOTHING;

    -- role.work.auditor: read internal work notes on manual tasks.
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT work_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'work:manual_tasks:work_notes:read'
    )
    ON CONFLICT DO NOTHING;

    -- role.work.serviceCoordinator: assign and edit work notes. No execute:all.
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT work_coordinator_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'work:manual_tasks:assign:all',
        'work:manual_tasks:work_notes:read',
        'work:manual_tasks:work_notes:update:all'
    )
    ON CONFLICT DO NOTHING;

    -- role.work.servicePracticeManager: same new grants as the coordinator. No execute:all.
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT work_pm_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'work:manual_tasks:assign:all',
        'work:manual_tasks:work_notes:read',
        'work:manual_tasks:work_notes:update:all'
    )
    ON CONFLICT DO NOTHING;

    -- role.users.registered: edit work notes on managed manual tasks.
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT reg_users_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'work:manual_tasks:work_notes:update:own'
    )
    ON CONFLICT DO NOTHING;
END $$;


-- ---------------------------------------------------------------------------
-- Work lifecycle, activity status graphs, auto-close, and eventBasedGateway race.
-- Statements below match db/init/ for a 0.29.19 upgrade and a checksum re-run.
-- ---------------------------------------------------------------------------

-- New columns first so attnum matches a fresh CREATE TABLE in db/init/05_tables.sql.
ALTER TABLE app.service_requests ADD COLUMN IF NOT EXISTS reopen_count INTEGER NOT NULL DEFAULT 0;
ALTER TABLE app.service_requests ADD COLUMN IF NOT EXISTS last_reopened_at TIMESTAMPTZ;
ALTER TABLE app.service_requests ADD COLUMN IF NOT EXISTS drop_reason TEXT;
ALTER TABLE app.service_requests DROP CONSTRAINT IF EXISTS chk_service_requests_reopen_count_nonneg;
ALTER TABLE app.service_requests
    ADD CONSTRAINT chk_service_requests_reopen_count_nonneg
    CHECK (reopen_count >= 0);

COMMENT ON COLUMN app.service_requests.reopen_count IS 'How many times this service request has been reopened from resolved. Default 0; >= 0.';
COMMENT ON COLUMN app.service_requests.last_reopened_at IS 'Timestamp of the most recent reopen from resolved. NULL when the request has never been reopened.';
COMMENT ON COLUMN app.service_requests.drop_reason IS 'Reason recorded when the service request is dropped. Nullable.';

ALTER TABLE app.activity_manual_tasks ADD COLUMN IF NOT EXISTS outcome_notes TEXT;
COMMENT ON COLUMN app.activity_manual_tasks.outcome_notes IS 'Mandatory reason for skipped or failed outcomes (min 10 chars on HTTP), optional note for succeeded.';

ALTER TABLE app.process_tokens ADD COLUMN IF NOT EXISTS race_group_id UUID;
COMMENT ON COLUMN app.process_tokens.race_group_id IS
    'ID of the arriving eventBasedGateway token that spawned this competing catch token; NULL outside an eventBasedGateway race.';

-- Drop dependent trigger and partial indexes before altering enum columns.
DROP TRIGGER IF EXISTS tgr_service_requests_status_transition ON app.service_requests;
DROP TRIGGER IF EXISTS tgr_activity_manual_tasks_status_transition ON app.activity_manual_tasks;
DROP TRIGGER IF EXISTS tgr_activity_approvals_status_transition ON app.activity_approvals;
DROP TRIGGER IF EXISTS tgr_activity_acceptances_status_transition ON app.activity_acceptances;
DROP INDEX IF EXISTS app.idx_service_requests_group_open, app.idx_service_requests_assignee_open, app.idx_activity_approvals_assignee_open, app.idx_activity_approvals_group_open, app.idx_activity_acceptances_assignee_open, app.idx_activity_acceptances_group_open;

-- Rewrite leftover enum labels before shrinking the types.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM pg_enum e
        JOIN pg_type t ON t.oid = e.enumtypid
        JOIN pg_namespace n ON n.oid = t.typnamespace
        WHERE n.nspname = 'app'
          AND t.typname = 'work_item_status'
          AND e.enumlabel = 'reopened'
    ) THEN
        UPDATE app.service_requests
           SET status = 'in_progress',
               reopen_count = GREATEST(reopen_count, 1)
         WHERE status::text = 'reopened';
    END IF;

    IF EXISTS (
        SELECT 1
        FROM pg_enum e
        JOIN pg_type t ON t.oid = e.enumtypid
        JOIN pg_namespace n ON n.oid = t.typnamespace
        WHERE n.nspname = 'app'
          AND t.typname = 'activity_approval_status'
          AND e.enumlabel IN ('in_progress', 'paused')
    ) THEN
        UPDATE app.activity_approvals
           SET status = 'new'
         WHERE status::text IN ('in_progress', 'paused');
    END IF;

    IF EXISTS (
        SELECT 1
        FROM pg_enum e
        JOIN pg_type t ON t.oid = e.enumtypid
        JOIN pg_namespace n ON n.oid = t.typnamespace
        WHERE n.nspname = 'app'
          AND t.typname = 'activity_acceptance_status'
          AND e.enumlabel = 'in_progress'
    ) THEN
        UPDATE app.activity_acceptances
           SET status = 'new'
         WHERE status::text = 'in_progress';
    END IF;
END $$;

-- Recreate shrunk enums. PL/pgSQL casts on the old approval/acceptance types
-- are released first so DROP TYPE can succeed; the original function is
-- restored after the new types are in place.
DO $$
DECLARE
    labels text[];
BEGIN
    SELECT COALESCE(array_agg(e.enumlabel ORDER BY e.enumsortorder), ARRAY[]::text[])
      INTO labels
      FROM pg_type t
      JOIN pg_namespace n ON n.oid = t.typnamespace
      JOIN pg_enum e ON e.enumtypid = t.oid
     WHERE n.nspname = 'app' AND t.typname = 'work_item_status';

    IF labels IS DISTINCT FROM ARRAY['new', 'in_progress', 'paused', 'resolved', 'closed', 'cancelled', 'dropped', 'failed'] THEN
        ALTER TABLE app.service_requests ALTER COLUMN status DROP DEFAULT;
        DROP TYPE IF EXISTS app.work_item_status_v02920;
        CREATE TYPE app.work_item_status_v02920 AS ENUM (
            'new', 'in_progress', 'paused', 'resolved', 'closed', 'cancelled', 'dropped', 'failed'
        );
        ALTER TABLE app.service_requests
            ALTER COLUMN status TYPE app.work_item_status_v02920
            USING status::text::app.work_item_status_v02920;
        DROP TYPE app.work_item_status;
        ALTER TYPE app.work_item_status_v02920 RENAME TO work_item_status;
        ALTER TABLE app.service_requests
            ALTER COLUMN status SET DEFAULT 'new'::app.work_item_status;
    END IF;
END $$;

COMMENT ON TYPE app.work_item_status IS
    'Practice-neutral lifecycle status for a work item: new, in_progress, paused, resolved, closed, cancelled, dropped, failed. Reusable across work item practices (service_request, incident, problem, change, release) even though only service_request has a table today.';

CREATE OR REPLACE FUNCTION app.tgr_users_reattribute_completed_activities()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    deleted_user CONSTANT UUID := '00000000-0000-0000-0000-00000000dead';
BEGIN
    UPDATE app.activity_manual_tasks
       SET assigned_user_id = deleted_user
     WHERE assigned_user_id = OLD.user_id
       AND status::text = 'complete';

    UPDATE app.activity_manual_tasks
       SET completed_by = deleted_user
     WHERE completed_by = OLD.user_id
       AND status::text = 'complete';

    UPDATE app.activity_approvals
       SET assigned_user_id = deleted_user
     WHERE assigned_user_id = OLD.user_id
       AND status::text = 'complete';

    UPDATE app.activity_approvals
       SET completed_by = deleted_user
     WHERE completed_by = OLD.user_id
       AND status::text = 'complete';

    UPDATE app.activity_acceptances
       SET assigned_user_id = deleted_user
     WHERE assigned_user_id = OLD.user_id
       AND status::text = 'complete';

    UPDATE app.activity_acceptances
       SET completed_by = deleted_user
     WHERE completed_by = OLD.user_id
       AND status::text = 'complete';

    RETURN OLD;
END;
$$;

DO $$
DECLARE
    labels text[];
BEGIN
    SELECT COALESCE(array_agg(e.enumlabel ORDER BY e.enumsortorder), ARRAY[]::text[])
      INTO labels
      FROM pg_type t
      JOIN pg_namespace n ON n.oid = t.typnamespace
      JOIN pg_enum e ON e.enumtypid = t.oid
     WHERE n.nspname = 'app' AND t.typname = 'activity_approval_status';

    IF labels IS DISTINCT FROM ARRAY['new', 'complete'] THEN
        ALTER TABLE app.activity_approvals ALTER COLUMN status DROP DEFAULT;
        DROP TYPE IF EXISTS app.activity_approval_status_v02920;
        CREATE TYPE app.activity_approval_status_v02920 AS ENUM ('new', 'complete');
        ALTER TABLE app.activity_approvals
            ALTER COLUMN status TYPE app.activity_approval_status_v02920
            USING status::text::app.activity_approval_status_v02920;
        DROP TYPE app.activity_approval_status;
        ALTER TYPE app.activity_approval_status_v02920 RENAME TO activity_approval_status;
        ALTER TABLE app.activity_approvals
            ALTER COLUMN status SET DEFAULT 'new'::app.activity_approval_status;
    END IF;
END $$;

COMMENT ON TYPE app.activity_approval_status IS
    'Lifecycle status for an approval: new, complete. Own to app.activity_approvals; not app.work_item_status and not app.work_item_approval_status. Stored only; no fill logic in this release.';

DO $$
DECLARE
    labels text[];
BEGIN
    SELECT COALESCE(array_agg(e.enumlabel ORDER BY e.enumsortorder), ARRAY[]::text[])
      INTO labels
      FROM pg_type t
      JOIN pg_namespace n ON n.oid = t.typnamespace
      JOIN pg_enum e ON e.enumtypid = t.oid
     WHERE n.nspname = 'app' AND t.typname = 'activity_acceptance_status';

    IF labels IS DISTINCT FROM ARRAY['new', 'complete'] THEN
        ALTER TABLE app.activity_acceptances ALTER COLUMN status DROP DEFAULT;
        DROP TYPE IF EXISTS app.activity_acceptance_status_v02920;
        CREATE TYPE app.activity_acceptance_status_v02920 AS ENUM ('new', 'complete');
        ALTER TABLE app.activity_acceptances
            ALTER COLUMN status TYPE app.activity_acceptance_status_v02920
            USING status::text::app.activity_acceptance_status_v02920;
        DROP TYPE app.activity_acceptance_status;
        ALTER TYPE app.activity_acceptance_status_v02920 RENAME TO activity_acceptance_status;
        ALTER TABLE app.activity_acceptances
            ALTER COLUMN status SET DEFAULT 'new'::app.activity_acceptance_status;
    END IF;
END $$;

COMMENT ON TYPE app.activity_acceptance_status IS
    'Lifecycle status for an acceptance: new, complete. Own to app.activity_acceptances. Stored only; no fill logic in this release.';

CREATE OR REPLACE FUNCTION app.tgr_users_reattribute_completed_activities()
RETURNS trigger
LANGUAGE plpgsql
AS $$
DECLARE
    deleted_user CONSTANT UUID := '00000000-0000-0000-0000-00000000dead';
BEGIN
    UPDATE app.activity_manual_tasks
       SET assigned_user_id = deleted_user
     WHERE assigned_user_id = OLD.user_id
       AND status = 'complete'::app.activity_manual_task_status;

    UPDATE app.activity_manual_tasks
       SET completed_by = deleted_user
     WHERE completed_by = OLD.user_id
       AND status = 'complete'::app.activity_manual_task_status;

    UPDATE app.activity_approvals
       SET assigned_user_id = deleted_user
     WHERE assigned_user_id = OLD.user_id
       AND status = 'complete'::app.activity_approval_status;

    UPDATE app.activity_approvals
       SET completed_by = deleted_user
     WHERE completed_by = OLD.user_id
       AND status = 'complete'::app.activity_approval_status;

    UPDATE app.activity_acceptances
       SET assigned_user_id = deleted_user
     WHERE assigned_user_id = OLD.user_id
       AND status = 'complete'::app.activity_acceptance_status;

    UPDATE app.activity_acceptances
       SET completed_by = deleted_user
     WHERE completed_by = OLD.user_id
       AND status = 'complete'::app.activity_acceptance_status;

    RETURN OLD;
END;
$$;

DROP TRIGGER IF EXISTS tgr_users_reattribute_completed_activities ON app.users;
CREATE TRIGGER tgr_users_reattribute_completed_activities
BEFORE DELETE ON app.users
FOR EACH ROW EXECUTE FUNCTION app.tgr_users_reattribute_completed_activities();

COMMENT ON FUNCTION app.tgr_users_reattribute_completed_activities() IS
    'BEFORE DELETE on app.users. Re-points assigned_user_id and completed_by on every already-complete activity (manual task / approval / acceptance) at the seeded Deleted User (00000000-0000-0000-0000-00000000dead) so hard-deleting a user does not silently erase who was assigned to, or who completed, a completed row. Still-open manual tasks (new / in_progress / paused) and still-open approvals and acceptances (new) are left pointing at OLD.user_id; when the DELETE proceeds immediately afterward, the assigned_user_id and completed_by ON DELETE SET NULL foreign keys on the three activity tables release those open rows to NULL.';

ALTER TABLE app.activity_approvals DROP COLUMN IF EXISTS pause_reason;
ALTER TABLE app.activity_approvals DROP COLUMN IF EXISTS actual_start_at;
ALTER TABLE app.activity_acceptances DROP COLUMN IF EXISTS actual_start_at;
DROP TYPE IF EXISTS app.activity_approval_pause_reason;

COMMENT ON COLUMN app.activity_approvals.status IS
    'Lifecycle status (app.activity_approval_status): new / complete. Default new. Stored only; no fill logic and no CHECK tying outcome or completed_at to this column in this release.';
COMMENT ON COLUMN app.activity_acceptances.status IS
    'Lifecycle status (app.activity_acceptance_status): new / complete. Default new. Stored only; no fill logic and no CHECK tying outcome or completed_at to this column in this release.';

DROP TRIGGER IF EXISTS tgr_service_requests_status_transition ON app.service_requests;
-- Rejects a service request status change that is not on the domain graph.
-- The same status is a no-op, including a terminal status. closed, cancelled,
-- dropped, and failed have no outgoing edge. Any other change raises check_violation (23514).
CREATE OR REPLACE FUNCTION app.tgr_service_requests_status_transition()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
        RETURN NEW;
    END IF;

    IF (OLD.status::text, NEW.status::text) IN (
        ('new', 'in_progress'),
        ('new', 'paused'),
        ('new', 'resolved'),
        ('new', 'cancelled'),
        ('new', 'dropped'),
        ('new', 'failed'),
        ('in_progress', 'paused'),
        ('in_progress', 'resolved'),
        ('in_progress', 'cancelled'),
        ('in_progress', 'dropped'),
        ('in_progress', 'failed'),
        ('paused', 'in_progress'),
        ('paused', 'resolved'),
        ('paused', 'cancelled'),
        ('paused', 'dropped'),
        ('paused', 'failed'),
        ('resolved', 'in_progress'),
        ('resolved', 'closed'),
        ('resolved', 'failed')
    ) THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'service request %: invalid status transition from % to %', OLD.id, OLD.status, NEW.status
        USING ERRCODE = '23514';
END;
$$;

CREATE TRIGGER tgr_service_requests_status_transition
BEFORE UPDATE ON app.service_requests
FOR EACH ROW EXECUTE FUNCTION app.tgr_service_requests_status_transition();

DROP TRIGGER IF EXISTS tgr_activity_manual_tasks_status_transition ON app.activity_manual_tasks;
-- Rejects a manual task status change that is not on the domain graph.
-- The same status is a no-op, including complete. complete has no outgoing
-- edge. Any other change raises check_violation (23514).
CREATE OR REPLACE FUNCTION app.tgr_activity_manual_tasks_status_transition()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
        RETURN NEW;
    END IF;

    IF (OLD.status::text, NEW.status::text) IN (
        ('new', 'in_progress'),
        ('new', 'paused'),
        ('new', 'complete'),
        ('in_progress', 'paused'),
        ('in_progress', 'complete'),
        ('paused', 'in_progress'),
        ('paused', 'complete')
    ) THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'manual task %: invalid status transition from % to %', OLD.id, OLD.status, NEW.status
        USING ERRCODE = '23514';
END;
$$;

CREATE TRIGGER tgr_activity_manual_tasks_status_transition
BEFORE UPDATE ON app.activity_manual_tasks
FOR EACH ROW EXECUTE FUNCTION app.tgr_activity_manual_tasks_status_transition();

DROP TRIGGER IF EXISTS tgr_activity_approvals_status_transition ON app.activity_approvals;
-- Rejects an approval status change that is not on the domain graph.
-- The same status is a no-op, including complete. complete has no outgoing
-- edge. Any other change raises check_violation (23514).
CREATE OR REPLACE FUNCTION app.tgr_activity_approvals_status_transition()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
        RETURN NEW;
    END IF;

    IF (OLD.status::text, NEW.status::text) IN (
        ('new', 'complete')
    ) THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'approval %: invalid status transition from % to %', OLD.id, OLD.status, NEW.status
        USING ERRCODE = '23514';
END;
$$;

CREATE TRIGGER tgr_activity_approvals_status_transition
BEFORE UPDATE ON app.activity_approvals
FOR EACH ROW EXECUTE FUNCTION app.tgr_activity_approvals_status_transition();

DROP TRIGGER IF EXISTS tgr_activity_acceptances_status_transition ON app.activity_acceptances;
-- Rejects an acceptance status change that is not on the domain graph.
-- The same status is a no-op, including complete. complete has no outgoing
-- edge. Any other change raises check_violation (23514).
CREATE OR REPLACE FUNCTION app.tgr_activity_acceptances_status_transition()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.status IS NOT DISTINCT FROM OLD.status THEN
        RETURN NEW;
    END IF;

    IF (OLD.status::text, NEW.status::text) IN (
        ('new', 'complete')
    ) THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'acceptance %: invalid status transition from % to %', OLD.id, OLD.status, NEW.status
        USING ERRCODE = '23514';
END;
$$;

CREATE TRIGGER tgr_activity_acceptances_status_transition
BEFORE UPDATE ON app.activity_acceptances
FOR EACH ROW EXECUTE FUNCTION app.tgr_activity_acceptances_status_transition();

DROP INDEX IF EXISTS app.idx_service_requests_group_open;
DROP INDEX IF EXISTS app.idx_service_requests_assignee_open;
DROP INDEX IF EXISTS app.idx_service_requests_resolved_autoclose;
DROP INDEX IF EXISTS app.idx_activity_approvals_assignee_open;
DROP INDEX IF EXISTS app.idx_activity_approvals_group_open;
DROP INDEX IF EXISTS app.idx_activity_acceptances_assignee_open;
DROP INDEX IF EXISTS app.idx_activity_acceptances_group_open;
DROP INDEX IF EXISTS app.idx_process_tokens_race_group;

CREATE INDEX IF NOT EXISTS idx_service_requests_group_open
    ON app.service_requests USING btree (assigned_group_id, created_at DESC)
    WHERE status IN ('new', 'in_progress', 'paused');

CREATE INDEX IF NOT EXISTS idx_service_requests_assignee_open
    ON app.service_requests USING btree (assigned_user_id, created_at DESC)
    WHERE status IN ('new', 'in_progress', 'paused');

CREATE INDEX IF NOT EXISTS idx_service_requests_resolved_autoclose
    ON app.service_requests USING btree (resolved_at)
    WHERE status = 'resolved' AND resolved_at IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_activity_approvals_assignee_open
    ON app.activity_approvals USING btree (assigned_user_id, created_at DESC)
    WHERE status = 'new';

CREATE INDEX IF NOT EXISTS idx_activity_approvals_group_open
    ON app.activity_approvals USING btree (assigned_group_id, created_at DESC)
    WHERE status = 'new';

CREATE INDEX IF NOT EXISTS idx_activity_acceptances_assignee_open
    ON app.activity_acceptances USING btree (assigned_user_id, created_at DESC)
    WHERE status = 'new';

CREATE INDEX IF NOT EXISTS idx_activity_acceptances_group_open
    ON app.activity_acceptances USING btree (assigned_group_id, created_at DESC)
    WHERE status = 'new';

CREATE INDEX IF NOT EXISTS idx_process_tokens_race_group
    ON app.process_tokens USING btree (instance_id, race_group_id)
    WHERE race_group_id IS NOT NULL AND state IN ('ready', 'waiting');

-- Event schemas and the two new service-request event types match db/init/08_system_entities.sql.
INSERT INTO app.event_object_schemas (
    object_key, schema_version, core_schema, example_core, change_note, introduced_in
) VALUES (
    'work.manual_task',
    1,
    $work_mt_schema${
  "type": "object",
  "additionalProperties": false,
  "required": ["task_number", "parent_kind", "parent_id", "process_token_id", "title", "description", "kb_article_id", "assigned_group_id", "assigned_user_id", "status", "outcome", "pause_reason", "completed_by", "completed_at", "estimated_effort_minutes", "actual_effort_minutes", "wbs_path", "phase", "work_stream", "execution_calendar_window_start_at", "execution_calendar_window_end_at", "actual_start_at", "predecessor_ids"],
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
    "estimated_effort_minutes": {"type": ["integer", "null"], "x-label": {"english": "Estimated effort (min)", "russian": "Оценка трудозатрат (мин)"}, "x-description": {"english": "Estimated work effort in whole minutes. Effort, not an execution calendar window.", "russian": "Оценка трудозатрат в целых минутах. Трудозатраты, а не календарное окно выполнения."}},
    "actual_effort_minutes": {"type": ["integer", "null"], "x-label": {"english": "Actual effort (min)", "russian": "Фактические трудозатраты (мин)"}, "x-description": {"english": "Actual work effort in whole minutes. Effort, not an execution calendar window.", "russian": "Фактические трудозатраты в целых минутах. Трудозатраты, а не календарное окно выполнения."}},
    "wbs_path": {"type": ["string", "null"], "x-label": {"english": "WBS path", "russian": "Позиция в WBS"}, "x-description": {"english": "Position in the work breakdown structure (for example 1.1 or 1.2.1). Not a billing code.", "russian": "Позиция в структуре работ WBS (например 1.1 или 1.2.1). Не код биллинга."}},
    "wbs_billing_code": {"type": ["string", "null"], "x-label": {"english": "WBS billing code", "russian": "Код биллинга WBS"}, "x-description": {"english": "Billing code for the WBS position. A billing identifier, not the WBS path.", "russian": "Код биллинга позиции WBS. Идентификатор биллинга, а не позиция в WBS."}},
    "phase": {"type": ["string", "null"], "x-label": {"english": "Phase", "russian": "Фаза"}, "x-description": {"english": "Phase used to group the work.", "russian": "Фаза, по которой группируется работа."}},
    "work_stream": {"type": ["string", "null"], "x-label": {"english": "Work stream", "russian": "Поток работ"}, "x-description": {"english": "Work stream used to group the work.", "russian": "Поток работ, по которому группируется работа."}},
    "execution_calendar_window_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window start", "russian": "Начало календарного окна выполнения"}, "x-description": {"english": "Start of the execution calendar window. A calendar bound, not work effort.", "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."}},
    "execution_calendar_window_end_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window end", "russian": "Конец календарного окна выполнения"}, "x-description": {"english": "End of the execution calendar window. A calendar bound, not work effort. Not before the start when both are set.", "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты. Не раньше начала, если заданы оба конца."}},
    "actual_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Actual start", "russian": "Фактическое начало"}, "x-description": {"english": "When the work actually started. Not the start of the execution calendar window.", "russian": "Фактическое начало работы. Не начало календарного окна выполнения."}},
    "predecessor_ids": {"type": ["array", "null"], "items": {"type": "string", "format": "uuid"}, "x-label": {"english": "Predecessors", "russian": "Предшественники"}},
    "work_notes": {"type": ["string", "null"], "x-label": {"english": "Work notes", "russian": "Рабочие заметки"}, "x-description": {"english": "Internal support notes on the manual task, up to 4000 characters; restricted to managers and auditors.", "russian": "Внутренние рабочие заметки поддержки по ручной задаче, до 4000 символов; доступны только менеджерам задачи и аудиторам."}},
    "outcome_notes": {"type": ["string", "null"], "x-label": {"english": "Outcome notes", "russian": "Комментарий к результату"}, "x-description": {"english": "Mandatory reason for skipped or failed outcomes (min 10 chars on HTTP), optional note for succeeded.", "russian": "Обязательная причина для результатов skipped и failed (минимум 10 символов по HTTP); необязательная заметка для succeeded."}},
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
    '{"task_number": "ma-00012k", "parent_kind": "service_request", "parent_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "process_token_id": "7c2e9b14-6a8d-4f31-9c05-2e6b8a1d4f70", "title": "Confirm VPN access", "description": "Check that the contractor can connect.", "kb_article_id": null, "assigned_group_id": "770e8400-e29b-41d4-a716-446655440001", "assigned_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "status": "complete", "outcome": "succeeded", "pause_reason": null, "completed_by": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "completed_at": "2026-10-26T09:30:00Z", "estimated_effort_minutes": 60, "actual_effort_minutes": 45, "wbs_path": "1.1", "wbs_billing_code": null, "phase": "Implementation", "work_stream": "Network", "execution_calendar_window_start_at": null, "execution_calendar_window_end_at": null, "actual_start_at": "2026-10-26T08:45:00Z", "predecessor_ids": null, "work_notes": null, "outcome_notes": null, "attachments": []}'::jsonb,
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
    'work.approval',
    1,
    $work_ap_schema${
  "type": "object",
  "additionalProperties": false,
  "required": ["approval_number", "parent_kind", "parent_id", "process_token_id", "title", "description", "assigned_group_id", "assigned_user_id", "status", "outcome", "approval_notes", "rejection_notes", "completed_by", "completed_at", "wbs_path", "phase", "work_stream", "execution_calendar_window_start_at", "execution_calendar_window_end_at", "predecessor_ids"],
  "properties": {
    "approval_number": {"type": "string", "x-label": {"english": "Approval number", "russian": "Номер согласования"}, "x-description": {"english": "Human-readable approval reference (ap-XXXXXX).", "russian": "Читаемый номер согласования (ap-XXXXXX)."}},
    "parent_kind": {"type": "string", "enum": ["service_order", "service_request", "process", "process_contract"], "x-label": {"english": "Parent kind", "russian": "Тип родителя"}},
    "parent_id": {"type": "string", "format": "uuid", "x-label": {"english": "Parent ID", "russian": "ID родителя"}},
    "process_token_id": {"type": ["string", "null"], "format": "uuid", "x-correlation": true, "x-label": {"english": "Process token ID", "russian": "ID токена процесса"}, "x-description": {"english": "Id of the waiting process token that requested this approval; null when created outside a process.", "russian": "Идентификатор ждущего токена процесса, запросившего это согласование; null, если создано вне процесса."}},
    "title": {"type": "string", "x-label": {"english": "Title", "russian": "Заголовок"}},
    "description": {"type": ["string", "null"], "x-label": {"english": "Description", "russian": "Описание"}},
    "assigned_group_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Assigned group", "russian": "Назначенная группа"}},
    "assigned_user_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Assigned user", "russian": "Назначенный согласующий"}},
    "status": {"type": "string", "enum": ["new", "complete"], "x-label": {"english": "Status", "russian": "Статус"}},
    "outcome": {"type": ["string", "null"], "enum": ["approved", "rejected", "cancelled", null], "x-label": {"english": "Outcome", "russian": "Решение"}},
    "approval_notes": {"type": ["string", "null"], "x-label": {"english": "Approval notes", "russian": "Комментарий к согласованию"}},
    "rejection_notes": {"type": ["string", "null"], "x-label": {"english": "Rejection notes", "russian": "Комментарий к отклонению"}},
    "completed_by": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Completed by", "russian": "Кто завершил"}},
    "completed_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Completed at", "russian": "Время завершения"}},
    "wbs_path": {"type": ["string", "null"], "x-label": {"english": "WBS path", "russian": "Позиция в WBS"}, "x-description": {"english": "Position in the work breakdown structure (for example 1.1 or 1.2.1). Not a billing code.", "russian": "Позиция в структуре работ WBS (например 1.1 или 1.2.1). Не код биллинга."}},
    "phase": {"type": ["string", "null"], "x-label": {"english": "Phase", "russian": "Фаза"}, "x-description": {"english": "Phase used to group the work.", "russian": "Фаза, по которой группируется работа."}},
    "work_stream": {"type": ["string", "null"], "x-label": {"english": "Work stream", "russian": "Поток работ"}, "x-description": {"english": "Work stream used to group the work.", "russian": "Поток работ, по которому группируется работа."}},
    "execution_calendar_window_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window start", "russian": "Начало календарного окна выполнения"}, "x-description": {"english": "Start of the execution calendar window. A calendar bound, not work effort.", "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."}},
    "execution_calendar_window_end_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window end", "russian": "Конец календарного окна выполнения"}, "x-description": {"english": "End of the execution calendar window. A calendar bound, not work effort. Not before the start when both are set.", "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты. Не раньше начала, если заданы оба конца."}},
    "predecessor_ids": {"type": ["array", "null"], "items": {"type": "string", "format": "uuid"}, "x-label": {"english": "Predecessors", "russian": "Предшественники"}}
  }
}$work_ap_schema$::jsonb,
    '{"approval_number": "ap-00012k", "parent_kind": "service_request", "parent_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "process_token_id": "8d3f0c25-7b9e-4a42-8d16-3f7c9b2e5a81", "title": "Approve contractor VPN access", "description": "Line manager approval before access is granted.", "assigned_group_id": null, "assigned_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "status": "complete", "outcome": "approved", "approval_notes": "Approved until the end of the year.", "rejection_notes": null, "completed_by": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "completed_at": "2026-10-26T09:30:00Z", "wbs_path": "1.2", "phase": "Implementation", "work_stream": "Network", "execution_calendar_window_start_at": null, "execution_calendar_window_end_at": null, "predecessor_ids": null}'::jsonb,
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
  "required": ["acceptance_number", "parent_kind", "parent_id", "process_token_id", "title", "description", "assigned_group_id", "assigned_user_id", "status", "outcome", "acceptance_notes", "rejection_notes", "completed_by", "completed_at", "wbs_path", "phase", "work_stream", "execution_calendar_window_start_at", "execution_calendar_window_end_at", "predecessor_ids"],
  "properties": {
    "acceptance_number": {"type": "string", "x-label": {"english": "Acceptance number", "russian": "Номер приёмки"}, "x-description": {"english": "Human-readable acceptance reference (ac-XXXXXX).", "russian": "Читаемый номер приёмки (ac-XXXXXX)."}},
    "parent_kind": {"type": "string", "enum": ["service_order", "service_request", "process"], "x-label": {"english": "Parent kind", "russian": "Тип родителя"}},
    "parent_id": {"type": "string", "format": "uuid", "x-label": {"english": "Parent ID", "russian": "ID родителя"}},
    "process_token_id": {"type": ["string", "null"], "format": "uuid", "x-correlation": true, "x-label": {"english": "Process token ID", "russian": "ID токена процесса"}, "x-description": {"english": "Id of the waiting process token that requested this acceptance; null when created outside a process.", "russian": "Идентификатор ждущего токена процесса, запросившего эту приёмку; null, если создана вне процесса."}},
    "title": {"type": "string", "x-label": {"english": "Title", "russian": "Заголовок"}},
    "description": {"type": ["string", "null"], "x-label": {"english": "Description", "russian": "Описание"}},
    "assigned_group_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Assigned group", "russian": "Назначенная группа"}},
    "assigned_user_id": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Assigned user", "russian": "Назначенный принимающий"}},
    "status": {"type": "string", "enum": ["new", "complete"], "x-label": {"english": "Status", "russian": "Статус"}},
    "outcome": {"type": ["string", "null"], "enum": ["accepted", "rejected", "cancelled", null], "x-label": {"english": "Outcome", "russian": "Результат"}},
    "acceptance_notes": {"type": ["string", "null"], "x-label": {"english": "Acceptance notes", "russian": "Комментарий к приёмке"}},
    "rejection_notes": {"type": ["string", "null"], "x-label": {"english": "Rejection notes", "russian": "Комментарий к отклонению"}},
    "completed_by": {"type": ["string", "null"], "format": "uuid", "x-label": {"english": "Completed by", "russian": "Кто завершил"}},
    "completed_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Completed at", "russian": "Время завершения"}},
    "wbs_path": {"type": ["string", "null"], "x-label": {"english": "WBS path", "russian": "Позиция в WBS"}, "x-description": {"english": "Position in the work breakdown structure (for example 1.1 or 1.2.1). Not a billing code.", "russian": "Позиция в структуре работ WBS (например 1.1 или 1.2.1). Не код биллинга."}},
    "phase": {"type": ["string", "null"], "x-label": {"english": "Phase", "russian": "Фаза"}, "x-description": {"english": "Phase used to group the work.", "russian": "Фаза, по которой группируется работа."}},
    "work_stream": {"type": ["string", "null"], "x-label": {"english": "Work stream", "russian": "Поток работ"}, "x-description": {"english": "Work stream used to group the work.", "russian": "Поток работ, по которому группируется работа."}},
    "execution_calendar_window_start_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window start", "russian": "Начало календарного окна выполнения"}, "x-description": {"english": "Start of the execution calendar window. A calendar bound, not work effort.", "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."}},
    "execution_calendar_window_end_at": {"type": ["string", "null"], "format": "date-time", "x-label": {"english": "Execution calendar window end", "russian": "Конец календарного окна выполнения"}, "x-description": {"english": "End of the execution calendar window. A calendar bound, not work effort. Not before the start when both are set.", "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты. Не раньше начала, если заданы оба конца."}},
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
    '{"acceptance_number": "ac-00012k", "parent_kind": "service_request", "parent_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "process_token_id": "9e4a1d36-8c0f-4b53-9e27-4a8d0c3f6b92", "title": "Accept delivered VPN access", "description": "The requester confirms the access works.", "assigned_group_id": null, "assigned_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "status": "complete", "outcome": "accepted", "acceptance_notes": "Connected successfully.", "rejection_notes": null, "completed_by": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "completed_at": "2026-10-26T09:45:00Z", "wbs_path": "1.3", "phase": "Implementation", "work_stream": "Network", "execution_calendar_window_start_at": null, "execution_calendar_window_end_at": null, "predecessor_ids": null, "attachments": []}'::jsonb,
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
        "closed",
        "cancelled",
        "dropped",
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
    "reopen_count": {
      "type": "integer",
      "x-label": {"english": "Reopen count", "russian": "Число переоткрытий"},
      "x-description": {"english": "How many times this service request has been reopened from resolved.", "russian": "Сколько раз эта сервисная заявка была переоткрыта из статуса resolved."}
    },
    "last_reopened_at": {
      "type": ["string", "null"],
      "format": "date-time",
      "x-label": {"english": "Last reopened at", "russian": "Последнее переоткрытие"},
      "x-description": {"english": "When this service request was last reopened from resolved; null when it has never been reopened.", "russian": "Когда эта сервисная заявка была последний раз переоткрыта из статуса resolved; null, если её ни разу не переоткрывали."}
    },
    "drop_reason": {
      "type": ["string", "null"],
      "x-label": {"english": "Drop reason", "russian": "Причина снятия"},
      "x-description": {"english": "Reason recorded when the service request is dropped; null otherwise.", "russian": "Причина, записанная при снятии сервисной заявки; иначе null."}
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
    $work_sr_example${"request_number": "sr-00012k", "service_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "form_version_id": "9e4a1d36-8c0f-4b53-9e27-4a8d0c3f6b92", "status": "in_progress", "approval_status": "not_required", "urgency": "high", "impact": "medium", "priority": 2, "title": "VPN access for a new hire", "description": "The requester needs VPN access on the first day.", "kb_article_id": null, "requester_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "requested_for_user_id": null, "assigned_group_id": "c3b1e8a4-6d2f-4a91-8e55-0b7c2d4f1a63", "assigned_user_id": "1b9e4c72-5a30-4d8f-9c16-2e7a0b5d3f84", "watch_list": [], "pause_reason": null, "estimated_effort_minutes": 60, "actual_effort_minutes": null, "wbs_path": null, "wbs_billing_code": null, "phase": null, "work_stream": null, "execution_calendar_window_start_at": null, "execution_calendar_window_end_at": null, "actual_start_at": null, "work_order_opened_at": null, "work_notes": null, "reopen_count": 0, "last_reopened_at": null, "drop_reason": null, "requester_attachments": [], "support_attachments": []}$work_sr_example$::jsonb,
    NULL,
    '0.28.2'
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
    'work.service_request.reopened',
    'work.service_request',
    'reopened',
    'active',
    true,
    false,
    $nt${"english":"Service request reopened","russian":"Сервисная заявка переоткрыта"}$nt$::jsonb,
    $nt${"english":"A service request was reopened.","russian":"Сервисная заявка переоткрыта."}$nt$::jsonb,
    $nt${"english":"Published by the work module in the same transaction that reopens the service request. object_id is the service request id; object_version is the service request object_version after reopen.\n\ncore carries the full service request snapshot after reopen. There is no custom block. changes carries the core attributes that differ, and always includes status.\n\nTypical subscribers: notifications and reporting replicas.","russian":"Публикуется модулем work в той же транзакции, которая переоткрывает сервисную заявку. object_id — id сервисной заявки; object_version — номер состояния заявки после переоткрытия.\n\ncore содержит полный снимок заявки после переоткрытия. Блока custom нет. changes содержит отличающиеся атрибуты core и всегда включает status.\n\nТипичные подписчики: уведомления и реплики для отчётов."}$nt$::jsonb,
    '0.29.20'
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

INSERT INTO app.event_types (
    event_type, object_key, action, status, has_changes, is_deletion,
    name, summary, description, introduced_in
) VALUES (
    'work.service_request.dropped',
    'work.service_request',
    'dropped',
    'active',
    true,
    false,
    $nt${"english":"Service request dropped","russian":"Сервисная заявка снята"}$nt$::jsonb,
    $nt${"english":"A service request was dropped.","russian":"Сервисная заявка снята."}$nt$::jsonb,
    $nt${"english":"Published by the work module in the same transaction that drops the service request. object_id is the service request id; object_version is the service request object_version after drop.\n\ncore carries the full service request snapshot after drop. There is no custom block. changes carries the core attributes that differ, and always includes status.\n\nTypical subscribers: notifications and reporting replicas.","russian":"Публикуется модулем work в той же транзакции, которая снимает сервисную заявку. object_id — id сервисной заявки; object_version — номер состояния заявки после снятия.\n\ncore содержит полный снимок заявки после снятия. Блока custom нет. changes содержит отличающиеся атрибуты core и всегда включает status.\n\nТипичные подписчики: уведомления и реплики для отчётов."}$nt$::jsonb,
    '0.29.20'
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

INSERT INTO app.event_types (
    event_type, object_key, action, status, has_changes, is_deletion,
    name, summary, description, introduced_in
) VALUES (
    'work.approval.created',
    'work.approval',
    'created',
    'active',
    false,
    false,
    '{"english":"Approval created","russian":"Согласование создано"}'::jsonb,
    '{"english":"An approval was created.","russian":"Создано согласование."}'::jsonb,
    $work_ap_created${"english":"Published by the work module in the same transaction that inserts the approval into app.activity_approvals. object_id is the approval id; object_version is 1.\n\ncore carries the full approval snapshot: approval number, parent, process token, title, description, assignment, status, outcome, approval notes, rejection notes, completed_by and completed_at. process_token_id correlates this approval to the waiting process token and is null when the approval was created outside a process. There is no custom block. There is no changes block: the approval is created, not changed.\n\nTypical subscribers: the process engine, notifications, and reporting replicas.","russian":"Публикуется модулем work в той же транзакции, которая вставляет согласование в app.activity_approvals. object_id — id согласования; object_version равен 1.\n\ncore содержит полный снимок согласования: номер, родителя, токен процесса, заголовок, описание, назначение, статус, решение, комментарий к согласованию, комментарий к отклонению, completed_by и completed_at. process_token_id связывает согласование с ждущим токеном процесса и равен null, если согласование создано вне процесса. Блока custom нет. Блока changes нет: согласование создаётся, а не изменяется.\n\nТипичные подписчики: процессный движок, уведомления и реплики для отчётов."}$work_ap_created$::jsonb,
    '0.25.2'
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

INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES
    ('AdminApp.Practices', 'lifecycle.auto_close_enabled', 'all',
        'true'::jsonb,
        '{"type":"boolean"}'::jsonb,
        'true'::jsonb,
        'When true, a resolved service request is closed automatically after lifecycle.auto_close_after_hours. When false, resolved requests stay resolved until they are closed manually.',
        false),
    ('AdminApp.Practices', 'lifecycle.auto_close_after_hours', 'all',
        '72'::jsonb,
        '{"type":"integer","minimum":1,"maximum":8760}'::jsonb,
        '72'::jsonb,
        'Hours after resolution before a resolved service request is closed automatically (1–8760). Used only when lifecycle.auto_close_enabled is true.',
        false)
ON CONFLICT (section_path, setting_name, environment) DO UPDATE SET
    validation_schema = EXCLUDED.validation_schema,
    default_value = EXCLUDED.default_value,
    description = EXCLUDED.description,
    is_public = EXCLUDED.is_public,
    updated_at = NOW();

-- Procedure catalog rows match db/init/17_process_procedures.sql.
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
      "closed",
      "cancelled",
      "dropped",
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
    '990e8400-e29b-41d4-a716-446655440002',
    'work.service_request.update',
    'work.service_request',
    'update',
    'system',
    'json',
    1,
    $pp_work_service_request_update_name${"english": "Update", "russian": "Обновить"}$pp_work_service_request_update_name$::jsonb,
    $pp_work_service_request_update_description${"english": "Updates the service request identified by target_id from the process context. Optional inputs set status, approval status, priority, assignee (user), fulfillment group, watch list, a work note, and a drop reason. Writes the request id, the status after the update, reopen_count, and drop_reason.", "russian": "Обновляет сервисный запрос, id которого (target_id) берётся из контекста процесса. Необязательные входы задают статус, статус согласования, приоритет, исполнителя (учётная запись), группу исполнения, список наблюдателей, рабочую заметку и причину снятия. Записывает id запроса, статус после обновления, reopen_count и drop_reason."}$pp_work_service_request_update_description$::jsonb,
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
      "closed",
      "cancelled",
      "dropped",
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
    "key": "drop_reason",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Drop reason",
      "russian": "Причина снятия"
    },
    "description": {
      "english": "Reason recorded when the service request is dropped.",
      "russian": "Причина, записываемая при снятии сервисного запроса."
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
    "key": "actual_effort_minutes",
    "type": "integer",
    "required": false,
    "source": "both",
    "label": {
      "english": "Actual effort (min)",
      "russian": "Фактические трудозатраты (мин)"
    },
    "description": {
      "english": "Actual work effort spent on the service request itself, in whole minutes. Effort, not an execution calendar window.",
      "russian": "Фактические трудозатраты по самому сервисному запросу, в целых минутах. Трудозатраты, а не календарное окно выполнения."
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
      "closed",
      "cancelled",
      "dropped",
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
    "key": "reopen_count",
    "type": "integer",
    "label": {
      "english": "Reopen count",
      "russian": "Число переоткрытий"
    },
    "description": {
      "english": "How many times this service request has been reopened from resolved.",
      "russian": "Сколько раз этот сервисный запрос был переоткрыт из статуса resolved."
    },
    "example": 0
  },
  {
    "key": "drop_reason",
    "type": "string",
    "label": {
      "english": "Drop reason",
      "russian": "Причина снятия"
    },
    "description": {
      "english": "Reason recorded when the service request is dropped.",
      "russian": "Причина, записанная при снятии сервисного запроса."
    }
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
    '990e8400-e29b-41d4-a716-446655440003',
    'work.service_request.delete',
    'work.service_request',
    'delete',
    'system',
    'json',
    1,
    $pp_work_service_request_delete_name${"english": "Delete", "russian": "Удалить"}$pp_work_service_request_delete_name$::jsonb,
    $pp_work_service_request_delete_description${"english": "Deletes the service request identified by target_id from the process context. Writes the id of the deleted request.", "russian": "Удаляет сервисный запрос, id которого (target_id) берётся из контекста процесса. Записывает id удалённого запроса."}$pp_work_service_request_delete_description$::jsonb,
    $pp_work_service_request_delete_input$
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
      "english": "UUID of the service request to delete (from process context).",
      "russian": "UUID удаляемого сервисного запроса (из контекста процесса)."
    }
  }
]
$pp_work_service_request_delete_input$::jsonb,
    $pp_work_service_request_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted service request ID",
      "russian": "ID удалённого сервисного запроса"
    },
    "description": {
      "english": "UUID of the deleted service request.",
      "russian": "UUID удалённого сервисного запроса."
    },
    "example": "<uuid>"
  }
]
$pp_work_service_request_delete_output$::jsonb,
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
      "closed",
      "cancelled",
      "dropped",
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
INSERT INTO app.process_procedures (
    id, procedure_key, object_key, action, activity_type,
    payload_format, schema_version, name, description,
    input_schema, output_schema, is_system
) VALUES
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
    "key": "estimated_effort_minutes",
    "type": "integer",
    "required": false,
    "source": "both",
    "label": {
      "english": "Estimated effort (min)",
      "russian": "Оценка трудозатрат (мин)"
    },
    "description": {
      "english": "Estimated work effort for the manual task, in whole minutes. Effort, not an execution calendar window.",
      "russian": "Оценка трудозатрат по ручной задаче, в целых минутах. Трудозатраты, а не календарное окно выполнения."
    }
  },
  {
    "key": "wbs_path",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "WBS path",
      "russian": "Позиция в WBS"
    },
    "description": {
      "english": "Optional WBS path (for example 1.1 or 1.2.1). The position in the work breakdown, not a billing code.",
      "russian": "Необязательная позиция в WBS (например 1.1 или 1.2.1). Положение в структуре работ, а не код биллинга."
    }
  },
  {
    "key": "phase",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Phase",
      "russian": "Фаза"
    },
    "description": {
      "english": "Optional phase label for grouping the work.",
      "russian": "Необязательная метка фазы для группировки работ."
    }
  },
  {
    "key": "work_stream",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Work stream",
      "russian": "Поток работ"
    },
    "description": {
      "english": "Optional work stream label for grouping the work.",
      "russian": "Необязательная метка потока работ для группировки."
    }
  },
  {
    "key": "execution_calendar_window_start_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window start",
      "russian": "Начало календарного окна выполнения"
    },
    "description": {
      "english": "Start of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."
    }
  },
  {
    "key": "execution_calendar_window_end_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window end",
      "russian": "Конец календарного окна выполнения"
    },
    "description": {
      "english": "End of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты."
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
    "key": "outcome_notes",
    "type": "string",
    "label": {
      "english": "Outcome notes",
      "russian": "Комментарий к результату"
    },
    "description": {
      "english": "Mandatory reason for skipped or failed outcomes (min 10 chars on HTTP), optional note for succeeded.",
      "russian": "Обязательная причина для результатов skipped и failed (минимум 10 символов по HTTP); необязательная заметка для succeeded."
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
    "key": "estimated_effort_minutes",
    "type": "integer",
    "label": {
      "english": "Estimated effort (min)",
      "russian": "Оценка трудозатрат (мин)"
    },
    "description": {
      "english": "Estimated work effort of the manual task, in whole minutes. Effort, not an execution calendar window.",
      "russian": "Оценка трудозатрат ручной задачи, в целых минутах. Трудозатраты, а не календарное окно выполнения."
    },
    "example": 60
  },
  {
    "key": "actual_effort_minutes",
    "type": "integer",
    "label": {
      "english": "Actual effort (min)",
      "russian": "Фактические трудозатраты (мин)"
    },
    "description": {
      "english": "Actual work effort spent on the manual task, in whole minutes. Effort, not an execution calendar window.",
      "russian": "Фактические трудозатраты по ручной задаче, в целых минутах. Трудозатраты, а не календарное окно выполнения."
    },
    "example": 45
  },
  {
    "key": "actual_start_at",
    "type": "date-time",
    "label": {
      "english": "Actual start",
      "russian": "Фактическое начало"
    },
    "description": {
      "english": "When the manual task actually started. Not the start of the execution calendar window.",
      "russian": "Когда ручная задача фактически началась. Это не начало календарного окна выполнения."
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
    '990e8400-e29b-41d4-a716-446655440013',
    'work.manual_task.update',
    'work.manual_task',
    'update',
    'manual',
    'json',
    1,
    $pp_work_manual_task_update_name${"english": "Update", "russian": "Обновить"}$pp_work_manual_task_update_name$::jsonb,
    $pp_work_manual_task_update_description${"english": "Updates the manual task identified by target_id from the process context. Optional inputs set the assignee, the description, the lifecycle status, outcome, pause_reason, and outcome_notes. Explicit outcome is required when status is complete, and pause_reason is required when status is paused. Writes the task id, the status after the update, and outcome_notes.", "russian": "Обновляет ручную задачу, id которой (target_id) берётся из контекста процесса. Необязательные входы задают исполнителя, описание, статус жизненного цикла, outcome, pause_reason и outcome_notes. Явный outcome обязателен, когда status равен complete, а pause_reason обязателен, когда status равен paused. Записывает id задачи, статус после обновления и outcome_notes."}$pp_work_manual_task_update_description$::jsonb,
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
    "key": "outcome",
    "type": "enum",
    "required": false,
    "source": "both",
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
      "english": "Terminal outcome. Required when status is complete.",
      "russian": "Итоговый результат. Обязателен, когда status равен complete."
    }
  },
  {
    "key": "pause_reason",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "awaiting_requester",
      "awaiting_third_party",
      "awaiting_parts",
      "scheduled"
    ],
    "label": {
      "english": "Pause reason",
      "russian": "Причина паузы"
    },
    "description": {
      "english": "Hold reason. Required when status is paused.",
      "russian": "Причина паузы. Обязательна, когда status равен paused."
    }
  },
  {
    "key": "outcome_notes",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Outcome notes",
      "russian": "Комментарий к результату"
    },
    "description": {
      "english": "Mandatory reason for skipped or failed outcomes (min 10 chars on HTTP), optional note for succeeded.",
      "russian": "Обязательная причина для результатов skipped и failed (минимум 10 символов по HTTP); необязательная заметка для succeeded."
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
      "english": "Estimated work effort for the manual task, in whole minutes. Effort, not an execution calendar window.",
      "russian": "Оценка трудозатрат по ручной задаче, в целых минутах. Трудозатраты, а не календарное окно выполнения."
    }
  },
  {
    "key": "actual_effort_minutes",
    "type": "integer",
    "required": false,
    "source": "both",
    "label": {
      "english": "Actual effort (min)",
      "russian": "Фактические трудозатраты (мин)"
    },
    "description": {
      "english": "Actual work effort spent on the manual task, in whole minutes. Effort, not an execution calendar window.",
      "russian": "Фактические трудозатраты по ручной задаче, в целых минутах. Трудозатраты, а не календарное окно выполнения."
    }
  },
  {
    "key": "wbs_path",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "WBS path",
      "russian": "Позиция в WBS"
    },
    "description": {
      "english": "Optional WBS path (for example 1.1 or 1.2.1). The position in the work breakdown, not a billing code.",
      "russian": "Необязательная позиция в WBS (например 1.1 или 1.2.1). Положение в структуре работ, а не код биллинга."
    }
  },
  {
    "key": "phase",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Phase",
      "russian": "Фаза"
    },
    "description": {
      "english": "Optional phase label for grouping the work.",
      "russian": "Необязательная метка фазы для группировки работ."
    }
  },
  {
    "key": "work_stream",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Work stream",
      "russian": "Поток работ"
    },
    "description": {
      "english": "Optional work stream label for grouping the work.",
      "russian": "Необязательная метка потока работ для группировки."
    }
  },
  {
    "key": "execution_calendar_window_start_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window start",
      "russian": "Начало календарного окна выполнения"
    },
    "description": {
      "english": "Start of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."
    }
  },
  {
    "key": "execution_calendar_window_end_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window end",
      "russian": "Конец календарного окна выполнения"
    },
    "description": {
      "english": "End of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты."
    }
  },
  {
    "key": "actual_start_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Actual start",
      "russian": "Фактическое начало"
    },
    "description": {
      "english": "When the work actually started. Not the start of the execution calendar window.",
      "russian": "Когда работа фактически началась. Это не начало календарного окна выполнения."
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
    "key": "outcome_notes",
    "type": "string",
    "label": {
      "english": "Outcome notes",
      "russian": "Комментарий к результату"
    },
    "description": {
      "english": "Mandatory reason for skipped or failed outcomes (min 10 chars on HTTP), optional note for succeeded.",
      "russian": "Обязательная причина для результатов skipped и failed (минимум 10 символов по HTTP); необязательная заметка для succeeded."
    }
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
    '990e8400-e29b-41d4-a716-446655440014',
    'work.manual_task.delete',
    'work.manual_task',
    'delete',
    'manual',
    'json',
    1,
    $pp_work_manual_task_delete_name${"english": "Delete", "russian": "Удалить"}$pp_work_manual_task_delete_name$::jsonb,
    $pp_work_manual_task_delete_description${"english": "Deletes the manual task identified by target_id from the process context. Writes the id of the deleted task.", "russian": "Удаляет ручную задачу, id которой (target_id) берётся из контекста процесса. Записывает id удалённой задачи."}$pp_work_manual_task_delete_description$::jsonb,
    $pp_work_manual_task_delete_input$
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
      "english": "UUID of the manual task to delete (from process context).",
      "russian": "UUID удаляемой ручной задачи (из контекста процесса)."
    }
  }
]
$pp_work_manual_task_delete_input$::jsonb,
    $pp_work_manual_task_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted manual task ID",
      "russian": "ID удалённой ручной задачи"
    },
    "description": {
      "english": "UUID of the deleted manual task.",
      "russian": "UUID удалённой ручной задачи."
    },
    "example": "<uuid>"
  }
]
$pp_work_manual_task_delete_output$::jsonb,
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
    '991e8400-e29b-41d4-a716-446655440002',
    'work.approval.create',
    'work.approval',
    'create',
    'manual',
    'json',
    1,
    $pp_work_approval_create_name${"english": "Create", "russian": "Создать"}$pp_work_approval_create_name$::jsonb,
    $pp_work_approval_create_description${"english": "Creates an approval assigned to a participant, account, or group, with an optional description, and waits until the approver decides. Writes the approval id, number, outcome, approval_notes, rejection_notes, completed_by, and completed_at.", "russian": "Создаёт согласование, назначенное участнику, учётной записи или группе, с необязательным описанием, и переводит токен в ожидание решения. Записывает id согласования, номер, результат, комментарии, кто завершил и время завершения."}$pp_work_approval_create_description$::jsonb,
    $pp_work_approval_create_input$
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
      "english": "Instructions for the approval.",
      "russian": "Описание согласования для согласующего."
    }
  },
  {
    "key": "wbs_path",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "WBS path",
      "russian": "Позиция в WBS"
    },
    "description": {
      "english": "Optional WBS path (for example 1.1 or 1.2.1). The position in the work breakdown, not a billing code.",
      "russian": "Необязательная позиция в WBS (например 1.1 или 1.2.1). Положение в структуре работ, а не код биллинга."
    }
  },
  {
    "key": "phase",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Phase",
      "russian": "Фаза"
    },
    "description": {
      "english": "Optional phase label for grouping the work.",
      "russian": "Необязательная метка фазы для группировки работ."
    }
  },
  {
    "key": "work_stream",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Work stream",
      "russian": "Поток работ"
    },
    "description": {
      "english": "Optional work stream label for grouping the work.",
      "russian": "Необязательная метка потока работ для группировки."
    }
  },
  {
    "key": "execution_calendar_window_start_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window start",
      "russian": "Начало календарного окна выполнения"
    },
    "description": {
      "english": "Start of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."
    }
  },
  {
    "key": "execution_calendar_window_end_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window end",
      "russian": "Конец календарного окна выполнения"
    },
    "description": {
      "english": "End of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты."
    }
  }
]
$pp_work_approval_create_input$::jsonb,
    $pp_work_approval_create_output$
[
  {
    "key": "activity_id",
    "type": "uuid",
    "label": {
      "english": "Activity id",
      "russian": "Идентификатор активности"
    },
    "description": {
      "english": "Id of the completed approval.",
      "russian": "Идентификатор завершённого согласования."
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
      "english": "Display number of the approval (ap-XXXXXX).",
      "russian": "Номер согласования для отображения (ap-XXXXXX)."
    },
    "example": "ap-000105"
  },
  {
    "key": "outcome",
    "type": "enum",
    "enum": [
      "approved",
      "rejected",
      "cancelled"
    ],
    "label": {
      "english": "Outcome",
      "russian": "Результат"
    },
    "description": {
      "english": "How the approval finished.",
      "russian": "Чем завершилось согласование."
    },
    "example": "approved"
  },
  {
    "key": "approval_notes",
    "type": "string",
    "label": {
      "english": "Approval notes",
      "russian": "Комментарий к согласованию"
    },
    "description": {
      "english": "Notes recorded when approved.",
      "russian": "Комментарий к согласованию."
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
      "english": "Account that completed the approval.",
      "russian": "Учётная запись, которая завершила согласование."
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
      "english": "When the approval was completed.",
      "russian": "Когда согласование было завершено."
    },
    "example": "2026-10-20T12:00:00Z"
  }
]
$pp_work_approval_create_output$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440015',
    'work.approval.update',
    'work.approval',
    'update',
    'manual',
    'json',
    1,
    $pp_work_approval_update_name${"english": "Update", "russian": "Обновить"}$pp_work_approval_update_name$::jsonb,
    $pp_work_approval_update_description${"english": "Updates the approval identified by target_id from the process context. Optional inputs set the assignee, the description, the lifecycle status, outcome, approval_notes, and rejection_notes. An approval has no in_progress or paused state. Writes the approval id and the status after the update.", "russian": "Обновляет согласование, id которого (target_id) берётся из контекста процесса. Необязательные входы задают исполнителя, описание, статус жизненного цикла, outcome, approval_notes и rejection_notes. У согласования нет состояний in_progress и paused. Записывает id согласования и статус после обновления."}$pp_work_approval_update_description$::jsonb,
    $pp_work_approval_update_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target approval ID",
      "russian": "ID целевого согласования"
    },
    "description": {
      "english": "UUID of the approval to update (from process context).",
      "russian": "UUID обновляемого согласования (из контекста процесса)."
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
      "english": "Updated description of the approval.",
      "russian": "Обновлённое описание согласования."
    }
  },
  {
    "key": "status",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "new",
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
    "key": "outcome",
    "type": "enum",
    "required": false,
    "source": "both",
    "enum": [
      "approved",
      "rejected",
      "cancelled"
    ],
    "label": {
      "english": "Outcome",
      "russian": "Решение"
    },
    "description": {
      "english": "Terminal outcome. Required when status is complete.",
      "russian": "Итоговое решение. Обязательно, когда status равен complete."
    }
  },
  {
    "key": "approval_notes",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Approval notes",
      "russian": "Комментарий к согласованию"
    },
    "description": {
      "english": "Notes recorded when approving.",
      "russian": "Комментарий к согласованию."
    }
  },
  {
    "key": "rejection_notes",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Rejection notes",
      "russian": "Комментарий к отклонению"
    },
    "description": {
      "english": "Notes recorded when rejecting.",
      "russian": "Комментарий к отклонению."
    }
  },
  {
    "key": "wbs_path",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "WBS path",
      "russian": "Позиция в WBS"
    },
    "description": {
      "english": "Optional WBS path (for example 1.1 or 1.2.1). The position in the work breakdown, not a billing code.",
      "russian": "Необязательная позиция в WBS (например 1.1 или 1.2.1). Положение в структуре работ, а не код биллинга."
    }
  },
  {
    "key": "phase",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Phase",
      "russian": "Фаза"
    },
    "description": {
      "english": "Optional phase label for grouping the work.",
      "russian": "Необязательная метка фазы для группировки работ."
    }
  },
  {
    "key": "work_stream",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Work stream",
      "russian": "Поток работ"
    },
    "description": {
      "english": "Optional work stream label for grouping the work.",
      "russian": "Необязательная метка потока работ для группировки."
    }
  },
  {
    "key": "execution_calendar_window_start_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window start",
      "russian": "Начало календарного окна выполнения"
    },
    "description": {
      "english": "Start of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."
    }
  },
  {
    "key": "execution_calendar_window_end_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window end",
      "russian": "Конец календарного окна выполнения"
    },
    "description": {
      "english": "End of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты."
    }
  }
]
$pp_work_approval_update_input$::jsonb,
    $pp_work_approval_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Approval ID",
      "russian": "ID согласования"
    },
    "description": {
      "english": "UUID of the updated approval.",
      "russian": "UUID обновлённого согласования."
    },
    "example": "<uuid>"
  },
  {
    "key": "status",
    "type": "enum",
    "enum": [
      "new",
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
    "example": "complete"
  }
]
$pp_work_approval_update_output$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440016',
    'work.approval.delete',
    'work.approval',
    'delete',
    'manual',
    'json',
    1,
    $pp_work_approval_delete_name${"english": "Delete", "russian": "Удалить"}$pp_work_approval_delete_name$::jsonb,
    $pp_work_approval_delete_description${"english": "Deletes the approval identified by target_id from the process context. Writes the id of the deleted approval.", "russian": "Удаляет согласование, id которого (target_id) берётся из контекста процесса. Записывает id удалённого согласования."}$pp_work_approval_delete_description$::jsonb,
    $pp_work_approval_delete_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target approval ID",
      "russian": "ID целевого согласования"
    },
    "description": {
      "english": "UUID of the approval to delete (from process context).",
      "russian": "UUID удаляемого согласования (из контекста процесса)."
    }
  }
]
$pp_work_approval_delete_input$::jsonb,
    $pp_work_approval_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted approval ID",
      "russian": "ID удалённого согласования"
    },
    "description": {
      "english": "UUID of the deleted approval.",
      "russian": "UUID удалённого согласования."
    },
    "example": "<uuid>"
  }
]
$pp_work_approval_delete_output$::jsonb,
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
    "key": "wbs_path",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "WBS path",
      "russian": "Позиция в WBS"
    },
    "description": {
      "english": "Optional WBS path (for example 1.1 or 1.2.1). The position in the work breakdown, not a billing code.",
      "russian": "Необязательная позиция в WBS (например 1.1 или 1.2.1). Положение в структуре работ, а не код биллинга."
    }
  },
  {
    "key": "phase",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Phase",
      "russian": "Фаза"
    },
    "description": {
      "english": "Optional phase label for grouping the work.",
      "russian": "Необязательная метка фазы для группировки работ."
    }
  },
  {
    "key": "work_stream",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Work stream",
      "russian": "Поток работ"
    },
    "description": {
      "english": "Optional work stream label for grouping the work.",
      "russian": "Необязательная метка потока работ для группировки."
    }
  },
  {
    "key": "execution_calendar_window_start_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window start",
      "russian": "Начало календарного окна выполнения"
    },
    "description": {
      "english": "Start of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."
    }
  },
  {
    "key": "execution_calendar_window_end_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window end",
      "russian": "Конец календарного окна выполнения"
    },
    "description": {
      "english": "End of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты."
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
    '990e8400-e29b-41d4-a716-446655440017',
    'work.acceptance.update',
    'work.acceptance',
    'update',
    'manual',
    'json',
    1,
    $pp_work_acceptance_update_name${"english": "Update", "russian": "Обновить"}$pp_work_acceptance_update_name$::jsonb,
    $pp_work_acceptance_update_description${"english": "Updates the acceptance identified by target_id from the process context. Optional inputs set the assignee, the description, the lifecycle status, outcome, acceptance_notes, and rejection_notes. An acceptance has no paused state and no in_progress state. Writes the acceptance id and the status after the update.", "russian": "Обновляет приёмку, id которой (target_id) берётся из контекста процесса. Необязательные входы задают исполнителя, описание, статус жизненного цикла, outcome, acceptance_notes и rejection_notes. У приёмки нет состояния паузы и нет состояния in_progress. Записывает id приёмки и статус после обновления."}$pp_work_acceptance_update_description$::jsonb,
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
    "key": "outcome",
    "type": "enum",
    "required": false,
    "source": "both",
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
      "english": "Terminal outcome. Required when status is complete.",
      "russian": "Итоговый результат. Обязателен, когда status равен complete."
    }
  },
  {
    "key": "acceptance_notes",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Acceptance notes",
      "russian": "Комментарий к приёмке"
    },
    "description": {
      "english": "Notes recorded when accepting.",
      "russian": "Комментарий к приёмке."
    }
  },
  {
    "key": "rejection_notes",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Rejection notes",
      "russian": "Комментарий к отклонению"
    },
    "description": {
      "english": "Notes recorded when rejecting.",
      "russian": "Комментарий к отклонению."
    }
  },
  {
    "key": "wbs_path",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "WBS path",
      "russian": "Позиция в WBS"
    },
    "description": {
      "english": "Optional WBS path (for example 1.1 or 1.2.1). The position in the work breakdown, not a billing code.",
      "russian": "Необязательная позиция в WBS (например 1.1 или 1.2.1). Положение в структуре работ, а не код биллинга."
    }
  },
  {
    "key": "phase",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Phase",
      "russian": "Фаза"
    },
    "description": {
      "english": "Optional phase label for grouping the work.",
      "russian": "Необязательная метка фазы для группировки работ."
    }
  },
  {
    "key": "work_stream",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Work stream",
      "russian": "Поток работ"
    },
    "description": {
      "english": "Optional work stream label for grouping the work.",
      "russian": "Необязательная метка потока работ для группировки."
    }
  },
  {
    "key": "execution_calendar_window_start_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window start",
      "russian": "Начало календарного окна выполнения"
    },
    "description": {
      "english": "Start of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Начало календарного окна выполнения. Календарная граница, а не трудозатраты."
    }
  },
  {
    "key": "execution_calendar_window_end_at",
    "type": "date-time",
    "required": false,
    "source": "both",
    "label": {
      "english": "Execution calendar window end",
      "russian": "Конец календарного окна выполнения"
    },
    "description": {
      "english": "End of the execution calendar window. A calendar bound, not work effort.",
      "russian": "Конец календарного окна выполнения. Календарная граница, а не трудозатраты."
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
    "example": "complete"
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
INSERT INTO app.process_procedures (
    id, procedure_key, object_key, action, activity_type,
    payload_format, schema_version, name, description,
    input_schema, output_schema, is_system
) VALUES
(
    '990e8400-e29b-41d4-a716-446655440018',
    'work.acceptance.delete',
    'work.acceptance',
    'delete',
    'manual',
    'json',
    1,
    $pp_work_acceptance_delete_name${"english": "Delete", "russian": "Удалить"}$pp_work_acceptance_delete_name$::jsonb,
    $pp_work_acceptance_delete_description${"english": "Deletes the acceptance identified by target_id from the process context. Writes the id of the deleted acceptance.", "russian": "Удаляет приёмку, id которой (target_id) берётся из контекста процесса. Записывает id удалённой приёмки."}$pp_work_acceptance_delete_description$::jsonb,
    $pp_work_acceptance_delete_input$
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
      "english": "UUID of the acceptance to delete (from process context).",
      "russian": "UUID удаляемой приёмки (из контекста процесса)."
    }
  }
]
$pp_work_acceptance_delete_input$::jsonb,
    $pp_work_acceptance_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted acceptance ID",
      "russian": "ID удалённой приёмки"
    },
    "description": {
      "english": "UUID of the deleted acceptance.",
      "russian": "UUID удалённой приёмки."
    },
    "example": "<uuid>"
  }
]
$pp_work_acceptance_delete_output$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440004',
    'work.incident.create',
    'work.incident',
    'create',
    'system',
    'json',
    1,
    $pp_work_incident_create_name${"english": "Create", "russian": "Создать"}$pp_work_incident_create_name$::jsonb,
    $pp_work_incident_create_description${"english": "Creates an incident from a title, urgency, and optional description, impact, priority, and assignee. Writes the new incident id, its human-readable number, and the status after creation.", "russian": "Создаёт инцидент по заголовку, срочности и необязательным описанию, влиянию, приоритету и исполнителю. Записывает id нового инцидента, его читаемый номер и статус после создания."}$pp_work_incident_create_description$::jsonb,
    $pp_work_incident_create_input$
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
      "english": "Short title of the incident.",
      "russian": "Краткий заголовок инцидента."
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
      "english": "Detailed description of the incident.",
      "russian": "Подробное описание инцидента."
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
      "low",
      "medium",
      "high",
      "critical"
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
      "english": "Initial support group, account, or participant.",
      "russian": "Начальная группа поддержки, учётная запись или участник."
    }
  }
]
$pp_work_incident_create_input$::jsonb,
    $pp_work_incident_create_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Incident ID",
      "russian": "ID инцидента"
    },
    "description": {
      "english": "UUID of the created incident.",
      "russian": "UUID созданного инцидента."
    },
    "example": "<uuid>"
  },
  {
    "key": "request_number",
    "type": "string",
    "label": {
      "english": "Incident number",
      "russian": "Номер инцидента"
    },
    "description": {
      "english": "Human-readable reference (ir-XXXXXX).",
      "russian": "Читаемый номер инцидента (ir-XXXXXX)."
    },
    "example": "ir-000012"
  },
  {
    "key": "status",
    "type": "enum",
    "enum": [
      "new",
      "in_progress",
      "paused",
      "resolved",
      "dropped",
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
$pp_work_incident_create_output$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440005',
    'work.incident.update',
    'work.incident',
    'update',
    'system',
    'json',
    1,
    $pp_work_incident_update_name${"english": "Update", "russian": "Обновить"}$pp_work_incident_update_name$::jsonb,
    $pp_work_incident_update_description${"english": "Updates the incident identified by target_id from the process context. Optional inputs set status, approval status, priority, assignee, and a work note. Writes the incident id and the status after the update.", "russian": "Обновляет инцидент, id которого (target_id) берётся из контекста процесса. Необязательные входы задают статус, статус согласования, приоритет, исполнителя и рабочую заметку. Записывает id инцидента и статус после обновления."}$pp_work_incident_update_description$::jsonb,
    $pp_work_incident_update_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target incident ID",
      "russian": "ID целевого инцидента"
    },
    "description": {
      "english": "UUID of the incident to update (from process context).",
      "russian": "UUID обновляемого инцидента (из контекста процесса)."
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
      "dropped",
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
      "low",
      "medium",
      "high",
      "critical"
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
      "english": "New assigned group, account, or participant.",
      "russian": "Новая ответственная группа, учётная запись или участник."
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
  }
]
$pp_work_incident_update_input$::jsonb,
    $pp_work_incident_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Incident ID",
      "russian": "ID инцидента"
    },
    "description": {
      "english": "UUID of the updated incident.",
      "russian": "UUID обновлённого инцидента."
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
      "dropped",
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
  }
]
$pp_work_incident_update_output$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440006',
    'work.incident.delete',
    'work.incident',
    'delete',
    'system',
    'json',
    1,
    $pp_work_incident_delete_name${"english": "Delete", "russian": "Удалить"}$pp_work_incident_delete_name$::jsonb,
    $pp_work_incident_delete_description${"english": "Deletes the incident identified by target_id from the process context. Writes the id of the deleted incident.", "russian": "Удаляет инцидент, id которого (target_id) берётся из контекста процесса. Записывает id удалённого инцидента."}$pp_work_incident_delete_description$::jsonb,
    $pp_work_incident_delete_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target incident ID",
      "russian": "ID целевого инцидента"
    },
    "description": {
      "english": "UUID of the incident to delete (from process context).",
      "russian": "UUID удаляемого инцидента (из контекста процесса)."
    }
  }
]
$pp_work_incident_delete_input$::jsonb,
    $pp_work_incident_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted incident ID",
      "russian": "ID удалённого инцидента"
    },
    "description": {
      "english": "UUID of the deleted incident.",
      "russian": "UUID удалённого инцидента."
    },
    "example": "<uuid>"
  }
]
$pp_work_incident_delete_output$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440007',
    'work.problem.create',
    'work.problem',
    'create',
    'system',
    'json',
    1,
    $pp_work_problem_create_name${"english": "Create", "russian": "Создать"}$pp_work_problem_create_name$::jsonb,
    $pp_work_problem_create_description${"english": "Creates a problem from a title, urgency, and optional description, impact, priority, and assignee. Writes the new problem id, its human-readable number, and the status after creation.", "russian": "Создаёт проблему по заголовку, срочности и необязательным описанию, влиянию, приоритету и исполнителю. Записывает id новой проблемы, её читаемый номер и статус после создания."}$pp_work_problem_create_description$::jsonb,
    $pp_work_problem_create_input$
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
      "english": "Short title of the problem.",
      "russian": "Краткий заголовок проблемы."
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
      "english": "Detailed description of the problem.",
      "russian": "Подробное описание проблемы."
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
      "low",
      "medium",
      "high",
      "critical"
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
      "english": "Initial support group, account, or participant.",
      "russian": "Начальная группа поддержки, учётная запись или участник."
    }
  }
]
$pp_work_problem_create_input$::jsonb,
    $pp_work_problem_create_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Problem ID",
      "russian": "ID проблемы"
    },
    "description": {
      "english": "UUID of the created problem.",
      "russian": "UUID созданной проблемы."
    },
    "example": "<uuid>"
  },
  {
    "key": "request_number",
    "type": "string",
    "label": {
      "english": "Problem number",
      "russian": "Номер проблемы"
    },
    "description": {
      "english": "Human-readable reference (pr-XXXXXX).",
      "russian": "Читаемый номер проблемы (pr-XXXXXX)."
    },
    "example": "pr-000004"
  },
  {
    "key": "status",
    "type": "enum",
    "enum": [
      "new",
      "in_progress",
      "paused",
      "resolved",
      "dropped",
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
$pp_work_problem_create_output$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440008',
    'work.problem.update',
    'work.problem',
    'update',
    'system',
    'json',
    1,
    $pp_work_problem_update_name${"english": "Update", "russian": "Обновить"}$pp_work_problem_update_name$::jsonb,
    $pp_work_problem_update_description${"english": "Updates the problem identified by target_id from the process context. Optional inputs set status, approval status, priority, assignee, and a work note. Writes the problem id and the status after the update.", "russian": "Обновляет проблему, id которой (target_id) берётся из контекста процесса. Необязательные входы задают статус, статус согласования, приоритет, исполнителя и рабочую заметку. Записывает id проблемы и статус после обновления."}$pp_work_problem_update_description$::jsonb,
    $pp_work_problem_update_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target problem ID",
      "russian": "ID целевой проблемы"
    },
    "description": {
      "english": "UUID of the problem to update (from process context).",
      "russian": "UUID обновляемой проблемы (из контекста процесса)."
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
      "dropped",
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
      "low",
      "medium",
      "high",
      "critical"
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
      "english": "New assigned group, account, or participant.",
      "russian": "Новая ответственная группа, учётная запись или участник."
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
  }
]
$pp_work_problem_update_input$::jsonb,
    $pp_work_problem_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Problem ID",
      "russian": "ID проблемы"
    },
    "description": {
      "english": "UUID of the updated problem.",
      "russian": "UUID обновлённой проблемы."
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
      "dropped",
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
  }
]
$pp_work_problem_update_output$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440009',
    'work.problem.delete',
    'work.problem',
    'delete',
    'system',
    'json',
    1,
    $pp_work_problem_delete_name${"english": "Delete", "russian": "Удалить"}$pp_work_problem_delete_name$::jsonb,
    $pp_work_problem_delete_description${"english": "Deletes the problem identified by target_id from the process context. Writes the id of the deleted problem.", "russian": "Удаляет проблему, id которой (target_id) берётся из контекста процесса. Записывает id удалённой проблемы."}$pp_work_problem_delete_description$::jsonb,
    $pp_work_problem_delete_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target problem ID",
      "russian": "ID целевой проблемы"
    },
    "description": {
      "english": "UUID of the problem to delete (from process context).",
      "russian": "UUID удаляемой проблемы (из контекста процесса)."
    }
  }
]
$pp_work_problem_delete_input$::jsonb,
    $pp_work_problem_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted problem ID",
      "russian": "ID удалённой проблемы"
    },
    "description": {
      "english": "UUID of the deleted problem.",
      "russian": "UUID удалённой проблемы."
    },
    "example": "<uuid>"
  }
]
$pp_work_problem_delete_output$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440010',
    'work.change.create',
    'work.change',
    'create',
    'system',
    'json',
    1,
    $pp_work_change_create_name${"english": "Create", "russian": "Создать"}$pp_work_change_create_name$::jsonb,
    $pp_work_change_create_description${"english": "Creates a change from a title, urgency, and optional description, impact, priority, and assignee. Writes the new change id, its human-readable number, and the status after creation.", "russian": "Создаёт изменение по заголовку, срочности и необязательным описанию, влиянию, приоритету и исполнителю. Записывает id нового изменения, его читаемый номер и статус после создания."}$pp_work_change_create_description$::jsonb,
    $pp_work_change_create_input$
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
      "english": "Short title of the change.",
      "russian": "Краткий заголовок изменения."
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
      "english": "Detailed description of the change.",
      "russian": "Подробное описание изменения."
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
      "low",
      "medium",
      "high",
      "critical"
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
      "english": "Initial support group, account, or participant.",
      "russian": "Начальная группа поддержки, учётная запись или участник."
    }
  }
]
$pp_work_change_create_input$::jsonb,
    $pp_work_change_create_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Change ID",
      "russian": "ID изменения"
    },
    "description": {
      "english": "UUID of the created change.",
      "russian": "UUID созданного изменения."
    },
    "example": "<uuid>"
  },
  {
    "key": "request_number",
    "type": "string",
    "label": {
      "english": "Change number",
      "russian": "Номер изменения"
    },
    "description": {
      "english": "Human-readable reference (cr-XXXXXX).",
      "russian": "Читаемый номер изменения (cr-XXXXXX)."
    },
    "example": "cr-000009"
  },
  {
    "key": "status",
    "type": "enum",
    "enum": [
      "new",
      "in_progress",
      "paused",
      "resolved",
      "dropped",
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
$pp_work_change_create_output$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440011',
    'work.change.update',
    'work.change',
    'update',
    'system',
    'json',
    1,
    $pp_work_change_update_name${"english": "Update", "russian": "Обновить"}$pp_work_change_update_name$::jsonb,
    $pp_work_change_update_description${"english": "Updates the change identified by target_id from the process context. Optional inputs set status, approval status, priority, assignee, and a work note. Writes the change id and the status after the update.", "russian": "Обновляет изменение, id которого (target_id) берётся из контекста процесса. Необязательные входы задают статус, статус согласования, приоритет, исполнителя и рабочую заметку. Записывает id изменения и статус после обновления."}$pp_work_change_update_description$::jsonb,
    $pp_work_change_update_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target change ID",
      "russian": "ID целевого изменения"
    },
    "description": {
      "english": "UUID of the change to update (from process context).",
      "russian": "UUID обновляемого изменения (из контекста процесса)."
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
      "dropped",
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
      "low",
      "medium",
      "high",
      "critical"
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
      "english": "New assigned group, account, or participant.",
      "russian": "Новая ответственная группа, учётная запись или участник."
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
  }
]
$pp_work_change_update_input$::jsonb,
    $pp_work_change_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Change ID",
      "russian": "ID изменения"
    },
    "description": {
      "english": "UUID of the updated change.",
      "russian": "UUID обновлённого изменения."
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
      "dropped",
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
  }
]
$pp_work_change_update_output$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440012',
    'work.change.delete',
    'work.change',
    'delete',
    'system',
    'json',
    1,
    $pp_work_change_delete_name${"english": "Delete", "russian": "Удалить"}$pp_work_change_delete_name$::jsonb,
    $pp_work_change_delete_description${"english": "Deletes the change identified by target_id from the process context. Writes the id of the deleted change.", "russian": "Удаляет изменение, id которого (target_id) берётся из контекста процесса. Записывает id удалённого изменения."}$pp_work_change_delete_description$::jsonb,
    $pp_work_change_delete_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target change ID",
      "russian": "ID целевого изменения"
    },
    "description": {
      "english": "UUID of the change to delete (from process context).",
      "russian": "UUID удаляемого изменения (из контекста процесса)."
    }
  }
]
$pp_work_change_delete_input$::jsonb,
    $pp_work_change_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted change ID",
      "russian": "ID удалённого изменения"
    },
    "description": {
      "english": "UUID of the deleted change.",
      "russian": "UUID удалённого изменения."
    },
    "example": "<uuid>"
  }
]
$pp_work_change_delete_output$::jsonb,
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

-- work-auto-close: enqueue the close job every 5 minutes. The handler closes
-- due resolved rows; leftover rows are picked up on the next tick.
DO $$
BEGIN
    PERFORM cron.unschedule('work-auto-close');
EXCEPTION WHEN OTHERS THEN
    NULL;
END $$;

SELECT cron.schedule(
    'work-auto-close',
    '*/5 * * * *',
    $$INSERT INTO app.worker_jobs (job_type, payload) VALUES ('work.auto-close', '{}'::jsonb)$$
);

-- Drop Work history-export grants first, then the four permission rows.
-- app.group_permissions.permission_key REFERENCES app.permissions(permission_key) ON DELETE CASCADE.
-- Matching *:history:read keys stay. Re-running deletes zero rows once they are gone.
DELETE FROM app.group_permissions
WHERE permission_key IN (
    'work:requests:history:export',
    'work:manual_tasks:history:export',
    'work:approvals:history:export',
    'work:acceptances:history:export'
);

DELETE FROM app.permissions
WHERE permission_key IN (
    'work:requests:history:export',
    'work:manual_tasks:history:export',
    'work:approvals:history:export',
    'work:acceptances:history:export'
);

-- Upgraded installs keep the 0.28.18 auditor description unless this UPDATE runs.
-- Text matches db/init/09_authorization.sql. Re-running writes the same description.
UPDATE app.groups
SET group_description = 'Work Auditors (read-only oversight across service requests, manual tasks, approvals, acceptances, and Work settings)'
WHERE group_name = 'role.work.auditor';

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.29.20',
        'Adds optional work_notes and outcome_notes on app.activity_manual_tasks, reopen_count, last_reopened_at, and drop_reason on app.service_requests, race_group_id on app.process_tokens, shrinks work and activity status enums, adds status-transition triggers, auto-close settings and the work-auto-close cron job, and six Work permissions for service-request and manual-task execute, manual-task assign, and manual-task work notes. Grants those keys to sysadmins, role.work.admin, role.work.auditor, role.work.serviceCoordinator, role.work.servicePracticeManager, and role.users.registered. Removes work:requests:history:export, work:manual_tasks:history:export, work:approvals:history:export, and work:acceptances:history:export.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.29.20', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
