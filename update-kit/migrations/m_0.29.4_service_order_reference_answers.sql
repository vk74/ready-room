-- Version: 0.29.4
-- Description: catalog.service_order.submitted description states that reference answers are resolved dictionary snapshots. Moves retention.days.service_request, retention.days.manual_task, retention.days.approval, and retention.days.acceptance from Work.Retention to Application.System.RetentionPolicies, preserving value. Seeds Work.RequesterActions requester.can_reopen and requester.can_resume_awaiting (boolean, default true, not public) without overwriting an existing row. Sets the products, services, and work default_value to true, and sets value to true only while it is still false and admin.modules.initial.setup.completed is still false. Rewrites that flag description.
-- Backend file: m_0.29.4_service_order_reference_answers.sql
--
-- Changes in v0.29.4:
-- - catalog.service_order.submitted description states that a reference answer is one resolved dictionary item {id, code, label} (path when present) or an array of those items. id is the item UUID. The same shape is used for system entity dictionaries and for dictionaries an administrator defines.
-- - Moves retention.days.service_request, retention.days.manual_task, retention.days.approval, and retention.days.acceptance from Work.Retention to Application.System.RetentionPolicies. An existing destination row is kept and the leftover Work.Retention row is deleted. value is not replaced with the default.
-- - Seeds Work.RequesterActions requester.can_reopen and requester.can_resume_awaiting (boolean, value true, default true, not public). ON CONFLICT (section_path, setting_name, environment) DO NOTHING so a re-run does not replace an administrator's false with true.
-- - work, products, and services default_value is true. value becomes true only when it is still false and admin.modules.initial.setup.completed is still false. reports stays off. The flag row stays, and its description no longer says the first-login wizard reads it.

BEGIN;

UPDATE app.event_types
SET description = $event_type_description${"english":"Published by the catalog module in the same transaction that inserts the order into app.service_orders. object_id is the order id; object_version is 1.\n\ncore carries the full order snapshot: number, service, form, form version, title, description, urgency, impact, quantity, watch list, requester and beneficiary. custom carries the answers to the admin-defined fields of the stamped form version (form_version_id plus a {key, type, value} list; the list may be empty). A reference answer is not a bare id: it is one resolved dictionary item {id, code, label} (path when present) or an array of those items when the field allows several. id is the item UUID. The same shape is used for system entity dictionaries and for dictionaries an administrator defines. core.attachments carries the list of confirmed order attachments.\n\nThere is no changes block: the order is created, not changed. initiator_user_id is the account that submitted the order.\n\nTypical subscribers: the process engine (start a fulfilment process), notifications, reporting replicas.","russian":"Публикуется модулем catalog в той же транзакции, которая вставляет заказ в app.service_orders. object_id — id заказа; object_version равен 1.\n\ncore содержит полный снимок заказа: номер, услугу, форму, версию формы, заголовок, описание, срочность, влияние, количество, список наблюдателей, заказчика и получателя. custom содержит ответы на поля формы, добавленные администратором, для зафиксированной версии формы (form_version_id и список {key, type, value}; список может быть пустым). Ответ поля reference — не голый id: это один раскрытый элемент словаря {id, code, label} (path, когда он присутствует) или массив таких элементов, когда поле допускает несколько. id — UUID элемента. Та же форма используется для словарей системных сущностей и для словарей, которые задаёт администратор. core.attachments содержит список подтверждённых вложений заказа.\n\nБлока changes нет: заказ создаётся, а не изменяется. initiator_user_id — учётная запись, оформившая заказ.\n\nТипичные подписчики: процессный движок (запуск процесса исполнения), уведомления, реплики для отчётов."}$event_type_description$::jsonb
WHERE event_type = 'catalog.service_order.submitted';

-- Work-item retention windows. An edited value moves from Work.Retention to
-- Application.System.RetentionPolicies and is not overwritten. When a
-- destination row with the same setting_name and environment already exists,
-- the leftover Work.Retention row is deleted and that destination value stays.
-- The conflict key is (section_path, setting_name, environment): environment
-- is the column the golden master stores as 'all'. ON CONFLICT refreshes
-- metadata and does not assign value.
UPDATE app.app_settings AS src
SET section_path = 'Application.System.RetentionPolicies',
    updated_at = NOW()
WHERE src.section_path = 'Work.Retention'
  AND src.setting_name IN (
      'retention.days.service_request',
      'retention.days.manual_task',
      'retention.days.approval',
      'retention.days.acceptance'
  )
  AND NOT EXISTS (
      SELECT 1
      FROM app.app_settings AS dst
      WHERE dst.section_path = 'Application.System.RetentionPolicies'
        AND dst.setting_name = src.setting_name
        AND dst.environment = src.environment
  );

DELETE FROM app.app_settings
WHERE section_path = 'Work.Retention'
  AND setting_name IN (
      'retention.days.service_request',
      'retention.days.manual_task',
      'retention.days.approval',
      'retention.days.acceptance'
  );

INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES
    ('Application.System.RetentionPolicies', 'retention.days.service_request', 'all',
        '365'::jsonb,
        '{"type":"integer","minimum":1,"maximum":3650}'::jsonb,
        '365'::jsonb,
        'Retention window in days (1–3650) for terminal service requests (statuses resolved, closed, cancelled, failed) in app.service_requests. Scheduled cleanup deletes those rows older than this window, along with the service-request contextual chat, and marks attachments for later physical delete.',
        false),
    ('Application.System.RetentionPolicies', 'retention.days.manual_task', 'all',
        '365'::jsonb,
        '{"type":"integer","minimum":1,"maximum":3650}'::jsonb,
        '365'::jsonb,
        'Retention window in days (1–3650) for completed manual tasks (status complete) in app.activity_manual_tasks. Scheduled cleanup deletes those rows older than this window and marks attachments for later physical delete.',
        false),
    ('Application.System.RetentionPolicies', 'retention.days.approval', 'all',
        '365'::jsonb,
        '{"type":"integer","minimum":1,"maximum":3650}'::jsonb,
        '365'::jsonb,
        'Retention window in days (1–3650) for completed approvals (status complete) in app.activity_approvals. Scheduled cleanup deletes those rows older than this window.',
        false),
    ('Application.System.RetentionPolicies', 'retention.days.acceptance', 'all',
        '365'::jsonb,
        '{"type":"integer","minimum":1,"maximum":3650}'::jsonb,
        '365'::jsonb,
        'Retention window in days (1–3650) for completed acceptances (status complete) in app.activity_acceptances. Scheduled cleanup deletes those rows older than this window and marks attachments for later physical delete.',
        false)
ON CONFLICT (section_path, setting_name, environment) DO UPDATE SET
    validation_schema = EXCLUDED.validation_schema,
    default_value = EXCLUDED.default_value,
    description = EXCLUDED.description,
    is_public = EXCLUDED.is_public,
    updated_at = NOW();

-- Requester reopen and resume. ON CONFLICT does nothing so a re-run does not
-- turn an administrator's false back to true.
INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES
    ('Work.RequesterActions', 'requester.can_reopen', 'all',
        'true'::jsonb,
        '{"type":"boolean"}'::jsonb,
        'true'::jsonb,
        'When true, the requester and the requested-for user may reopen a resolved service request. When false, that action is hidden and rejected. Other roles are unaffected.',
        false),
    ('Work.RequesterActions', 'requester.can_resume_awaiting', 'all',
        'true'::jsonb,
        '{"type":"boolean"}'::jsonb,
        'true'::jsonb,
        'When true, the requester and the requested-for user may resume a service request that is paused because it is awaiting them. When false, that action is hidden and rejected. Other pause reasons stay with the assignee.',
        false)
ON CONFLICT (section_path, setting_name, environment) DO NOTHING;

-- Products, services, and work default to on. Reports stays off.
-- value flips from the factory false to true only when the old modules
-- onboarding flag is still false, so an administrator who turned a module
-- off after that step keeps the chosen value.
UPDATE app.app_settings AS s
SET
    value = CASE
        WHEN s.value = 'false'::jsonb
         AND EXISTS (
             SELECT 1
             FROM app.app_settings AS f
             WHERE f.section_path = 'Application.System.Onboarding'
               AND f.setting_name = 'admin.modules.initial.setup.completed'
               AND f.environment = 'all'
               AND f.value = 'false'::jsonb
         )
        THEN 'true'::jsonb
        ELSE s.value
    END,
    default_value = 'true'::jsonb,
    updated_at = CURRENT_TIMESTAMP
WHERE s.section_path = 'Application.System.Modules'
  AND s.environment = 'all'
  AND s.setting_name IN (
      'work.module.enabled',
      'products.module.enabled',
      'services.module.enabled'
  );

UPDATE app.app_settings
SET
    description = 'Retained instance flag. First-login onboarding no longer reads it. Module availability is Application.System.Modules.',
    updated_at = CURRENT_TIMESTAMP
WHERE section_path = 'Application.System.Onboarding'
  AND setting_name = 'admin.modules.initial.setup.completed'
  AND environment = 'all';

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.29.4',
        'catalog.service_order.submitted description states that reference answers are resolved dictionary snapshots; retention.days.service_request, retention.days.manual_task, retention.days.approval, and retention.days.acceptance move from Work.Retention to Application.System.RetentionPolicies, preserving value; seeds Work.RequesterActions requester.can_reopen and requester.can_resume_awaiting (default true, not public) without overwriting an existing row; work, products, and services default_value is true, and value becomes true only while it is still false and the modules onboarding flag is still false; that flag description no longer says first-login onboarding reads it'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.29.4', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
