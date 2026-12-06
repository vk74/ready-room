-- Version: 0.28.18
-- Description: Recreate app.work_item_history_events on the unified event-bus projector schema, drop the unused work item history event type, add optional work_notes to work.service_request schema version 1, register work history event types, seed history.retention.days.work, replace service-request permissions and service role groups with the Work module RBAC seed, and seed three service-request attachment notification templates, plus six removed and changed attachment templates. Allows app.org_logo ids 1, 2, and 3 and seeds the separate-theme organisation logo settings. Adds reference-dictionary entity source columns, checks, comments, and index, seeds adminReference:dictionaries:manage_acl:all for reference admins, editors, and sysadmins, and seeds the groups and organizations entity dictionaries with read ACL. Adds app.groups.object_version, registers the groups domain with object groups.group and seven event types, and registers four users group-membership event types. Creates app.org_history_events with an immutability trigger and indexes, seeds adminOrg:groups:history:read:all and deletes adminOrg:groups:history:export:all, removes history.enabled from app.app_settings, and moves history.retention.days.kb and history.retention.days.work into Application.System.RetentionPolicies while seeding history.retention.days.org. Seeds email.log.retention.days, webhook.log.retention.days, notifications.retention.read.hours, and notifications.retention.unread.days under Application.System.RetentionPolicies. Adds app.organizations.object_version, registers the organizations domain with object organizations.organization and six event types, notes organization deletion on users.user.organization_changed and users.bot.organization_changed, allows group, organization, user, and bot in app.org_history_events, and describes history.retention.days.org as covering groups, organizations, users, and bots. Replaces app.tgr_organization_staff_guard so a bot membership DELETE is allowed when the parent organization no longer exists while direct bot membership edits stay rejected, and seeds adminOrg:organizations:history:read:all and deletes adminOrg:organizations:history:export:all. Seeds adminOrg:users:history:read:all and adminOrg:bots:history:read:all for sysadmins, role.adminOrg.admin, role.adminOrg.auditor, and role.adminOrg.editor. Upserts the process procedure catalog, including namespace groups and groups.group get, create, update, delete, add_members, remove_members, and change_owner. Upserts namespace organizations and organizations.organization get, create, update, delete, add_staff, and remove_staff.
-- Backend file: m_0.28.18_work_item_history.sql
-- Destructive-affects: TABLE app.work_item_history_events; TYPE app.work_item_history_event_type; TABLE app.permissions; TABLE app.groups; TABLE app.app_settings; TABLE app.group_permissions
-- Destructive-data-loss: drops the unused legacy app.work_item_history_events placeholder table and app.work_item_history_event_type enum and recreates app.work_item_history_events on the unified event-bus projector schema; deletes permission rows service:requests:read:all, service:requests:update:all, and service:requests:delete:all and their grants; renames role.service.auditor to role.adminServices.auditor, role.service.practiceManager to role.work.servicePracticeManager (max_members cleared), and role.service.coordinator to role.work.serviceCoordinator, preserving group_id and membership when the new name is absent; removes history.enabled from app.app_settings; when an Application.System.RetentionPolicies row already exists, deletes the leftover Application.System.Modules history.retention.days.kb or history.retention.days.work row; deletes grants and permission rows adminOrg:groups:history:export:all and adminOrg:organizations:history:export:all when those rows are present
--
-- Changes in v0.28.18:
-- - Dropped app.work_item_history_events and app.work_item_history_event_type, then recreated the table on the unified event-bus projector schema. Table, comments, and checks match db/init/05_tables.sql.
-- - app.tgr_work_item_history_events_immutable rejects every UPDATE except re-pointing actor_user_id to the Deleted User. The function and trigger match db/init/05_tables.sql.
-- - idx_work_item_history_entity, idx_work_item_history_parent, idx_work_item_history_occurred, and idx_work_item_history_chain match db/init/06_indexes.sql.
-- - work.service_request schema version 1 gains optional work_notes and example_core.work_notes. work.service_request.updated notes work_notes, attachments, and the work history projector. Statements match db/init/08_system_entities.sql.
-- - Registered work.manual_task.updated, work.manual_task.deleted, work.approval.updated, work.approval.deleted, work.acceptance.updated, work.acceptance.deleted, and work.service_request.deleted (introduced_in 0.28.18).
-- - work.service_request.deleted, work.manual_task.deleted, work.approval.deleted, and work.acceptance.deleted state that object_version is the object's previous object_version plus 1.
-- - Seeded Application.System.Modules history.retention.days.work. ON CONFLICT refreshes metadata and does not overwrite value.
-- - schema_version set to 0.28.18.
-- - Seeded 66 module work permissions and removed service:requests:read:all, service:requests:update:all, and service:requests:delete:all.
-- - Renamed role.service.auditor to role.adminServices.auditor, role.service.practiceManager to role.work.servicePracticeManager (max_members NULL), and role.service.coordinator to role.work.serviceCoordinator, preserving group_id and membership. Seeded role.work.admin and role.work.auditor.
-- - role.adminServices.admin keeps only adminServices grants. role.adminServices.auditor keeps the four design-time read grants. Work role grants and role.users.registered own-scope grants match db/init/09_authorization.sql. sysadmins receives every permission.
-- - service.practice_manager description matches db/init/08_system_entities.sql and names role.work.servicePracticeManager.
-- - Seeded notification templates work.sr.requester_attachments_added, work.sr.requester_attachments_added_group, and work.sr.support_attachments_added. ON CONFLICT (template_key) refreshes the row.
-- - Seeded notification templates work.sr.requester_attachments_removed, work.sr.requester_attachments_removed_group, work.sr.requester_attachments_changed, work.sr.requester_attachments_changed_group, work.sr.support_attachments_removed, and work.sr.support_attachments_changed. ON CONFLICT (template_key) refreshes the row.
-- - app.org_logo accepts ids 1, 2, and 3. Comments match db/init/05_tables.sql. Application.Appearance org.logo.exists, org.logo.version, and org.logo.show.in.navdrawer descriptions match db/init/11_app_settings.sql. Seeded org.logo.separate.themes, org.logo.light.exists, org.logo.light.version, org.logo.dark.exists, and org.logo.dark.version with ON CONFLICT DO NOTHING.
-- - app.reference_dictionaries gains source_type, source_key, and source_config. The four source checks, three column comments, and idx_reference_dictionaries_source_type match db/init/05_tables.sql and db/init/06_indexes.sql.
-- - Seeded adminReference:dictionaries:manage_acl:all and granted it to role.adminReference.admin, role.adminReference.editor, and sysadmins. role.adminReference.auditor is not granted.
-- - Seeded entity dictionaries groups and organizations. Statements match db/init/08_system_entities.sql. Read ACL is registered for groups and staff for organizations, then every other reference dictionary without a read ACL row is backfilled as registered.
-- - app.groups.object_version INTEGER NOT NULL DEFAULT 1, with chk_groups_object_version_min CHECK (object_version >= 1). Column comment and constraint comment match db/init/05_tables.sql.
-- - users.user and users.bot schema version 1 gain optional group_id, group_name, and group_display_name. introduced_in stays 0.28.13. Statements match db/init/08_system_entities.sql.
-- - Registered users.user.added_to_group, users.user.removed_from_group, users.bot.added_to_group, and users.bot.removed_from_group (introduced_in 0.28.18).
-- - Registered event domain groups, object groups.group (has_custom false) at schema version 1, and groups.group.created, updated, status_changed, owner_changed, members_added, members_removed, and deleted (introduced_in 0.28.18).
-- - Created app.org_history_events with comments, app.tgr_org_history_events_immutable, and idx_org_history_entity, idx_org_history_type_occurred, idx_org_history_occurred, and idx_org_history_chain. Statements match db/init/05_tables.sql and db/init/06_indexes.sql.
-- - Seeded adminOrg:groups:history:read:all for sysadmins, role.adminOrg.admin, role.adminOrg.auditor, and role.adminOrg.editor. Deleted grants and the permission row adminOrg:groups:history:export:all.
-- - Removed history.enabled. Moved history.retention.days.kb and history.retention.days.work from Application.System.Modules to Application.System.RetentionPolicies, preserving an edited value, and seeded history.retention.days.org. ON CONFLICT refreshes metadata and does not overwrite value.
-- - Seeded email.log.retention.days, webhook.log.retention.days, notifications.retention.read.hours, and notifications.retention.unread.days under Application.System.RetentionPolicies. ON CONFLICT refreshes metadata and does not overwrite value.
-- - app.organizations.object_version INTEGER NOT NULL DEFAULT 1, with chk_organizations_object_version_min CHECK (object_version >= 1). Column comment and constraint comment match db/init/05_tables.sql.
-- - users.user.organization_changed and users.bot.organization_changed note that deleting an organization publishes the event for each surviving member, with organization_id changing to null. introduced_in stays 0.28.13. Statements match db/init/08_system_entities.sql.
-- - Registered event domain organizations, object organizations.organization (has_custom true) at schema version 1, and organizations.organization.created, updated, status_changed, staff_added, staff_removed, and deleted (introduced_in 0.28.18). Statements match db/init/08_system_entities.sql.
-- - app.org_history_events.entity_type allows group and organization. Comments name event:groups and event:organizations and match db/init/05_tables.sql. An existing check that allowed only group is replaced.
-- - history.retention.days.org description names groups and organizations. ON CONFLICT refreshes description and does not overwrite value.
-- - Replaced app.tgr_organization_staff_guard so a bot membership DELETE is allowed when the parent organization no longer exists. Direct bot membership edits stay rejected. Function body and COMMENT ON FUNCTION match db/init/05_tables.sql.
-- - Seeded adminOrg:organizations:history:read:all for sysadmins, role.adminOrg.admin, role.adminOrg.auditor, and role.adminOrg.editor. Deleted grants and the permission row adminOrg:organizations:history:export:all.
-- - Seeded adminOrg:users:history:read:all and adminOrg:bots:history:read:all for sysadmins, role.adminOrg.admin, role.adminOrg.auditor, and role.adminOrg.editor.
-- - app.org_history_events.entity_type allows group, organization, user, and bot. Comments name event:groups, event:organizations, and event:users and match db/init/05_tables.sql. An existing check that does not allow user and bot is replaced.
-- - history.retention.days.org description names groups, organizations, users, and bots. ON CONFLICT refreshes description and does not overwrite value.
-- - Upserted the process procedure catalog, including namespace groups and groups.group get, create, update, delete, add_members, remove_members, and change_owner. Statements match db/init/17_process_procedures.sql.
-- - Upserted namespace organizations and organizations.organization get, create, update, delete, add_staff, and remove_staff into the process procedure catalog. Statements match db/init/17_process_procedures.sql.

BEGIN;

-- The legacy placeholder is unused. Recreate it on the projector schema.
-- History written after this migration uses the domain event id as the primary key.
DROP TABLE IF EXISTS app.work_item_history_events CASCADE;

DROP TYPE IF EXISTS app.work_item_history_event_type;

CREATE TABLE IF NOT EXISTS app.work_item_history_events (
    id                 UUID PRIMARY KEY,
    event_type         VARCHAR(120) NOT NULL,
    operation          VARCHAR(16) NOT NULL,
    entity_type        VARCHAR(32) NOT NULL,
    entity_id          UUID NOT NULL,
    entity_number      VARCHAR(32),
    entity_title       VARCHAR(500),
    parent_entity_type VARCHAR(32),
    parent_entity_id   UUID,
    occurred_at        TIMESTAMPTZ NOT NULL DEFAULT now(),
    actor_user_id      UUID NOT NULL DEFAULT '00000000-0000-0000-0000-00000000dead'
                       REFERENCES app.users(user_id) ON DELETE SET DEFAULT,
    object_version     BIGINT NOT NULL DEFAULT 1,
    chain_id           UUID NOT NULL,
    cause_event_id     UUID,
    chain_depth        INTEGER NOT NULL DEFAULT 0,
    trace_id           VARCHAR(64),
    changes            JSONB NOT NULL DEFAULT '{}'::jsonb,
    meta               JSONB NOT NULL DEFAULT '{}'::jsonb,
    CONSTRAINT chk_work_item_history_event_type_not_blank CHECK (btrim(event_type) <> ''),
    CONSTRAINT chk_work_item_history_operation CHECK (operation IN ('create', 'update', 'complete', 'cancel', 'delete')),
    CONSTRAINT chk_work_item_history_entity_type CHECK (entity_type IN ('service_request', 'manual_task', 'approval', 'acceptance')),
    CONSTRAINT chk_work_item_history_parent_entity_type CHECK (parent_entity_type IS NULL OR parent_entity_type IN ('service_order', 'service_request', 'process')),
    CONSTRAINT chk_work_item_history_object_version_positive CHECK (object_version >= 1),
    CONSTRAINT chk_work_item_history_chain_depth_non_negative CHECK (chain_depth >= 0),
    CONSTRAINT chk_work_item_history_changes_object CHECK (jsonb_typeof(changes) = 'object'),
    CONSTRAINT chk_work_item_history_meta_object CHECK (jsonb_typeof(meta) = 'object')
);

COMMENT ON TABLE app.work_item_history_events IS 'Immutable work item history stream projected from event:work. One row per domain event (id = event_id); no foreign key to the work item so history survives deletion.';
COMMENT ON COLUMN app.work_item_history_events.id IS 'Domain event id (event_id from the event-bus envelope). Primary key for idempotent projection.';
COMMENT ON COLUMN app.work_item_history_events.event_type IS 'Full domain event type from app.event_types (for example work.service_request.updated or work.manual_task.deleted).';
COMMENT ON COLUMN app.work_item_history_events.operation IS 'Coarse operation category: create, update, complete, cancel, or delete.';
COMMENT ON COLUMN app.work_item_history_events.entity_type IS 'Work item kind this row is about: service_request, manual_task, approval, or acceptance.';
COMMENT ON COLUMN app.work_item_history_events.entity_id IS 'UUID of the work item (object_id from the event envelope). Stored without a foreign key so history survives deletion.';
COMMENT ON COLUMN app.work_item_history_events.entity_number IS 'Human-readable number snapshotted at event time (request, task, approval, or acceptance number).';
COMMENT ON COLUMN app.work_item_history_events.entity_title IS 'Title snapshotted at event time. Later renames do not rewrite this value.';
COMMENT ON COLUMN app.work_item_history_events.parent_entity_type IS 'Parent kind at event time: service_order, service_request, or process. NULL when the work item has no parent.';
COMMENT ON COLUMN app.work_item_history_events.parent_entity_id IS 'UUID of the parent at event time, stored without a foreign key. NULL when parent_entity_type is NULL.';
COMMENT ON COLUMN app.work_item_history_events.occurred_at IS 'Timestamp when the domain event occurred.';
COMMENT ON COLUMN app.work_item_history_events.actor_user_id IS 'Account that initiated the event. Re-pointed to Deleted User (00000000-0000-0000-0000-00000000dead) when that account is hard-deleted; that re-point is the only update the immutability trigger allows.';
COMMENT ON COLUMN app.work_item_history_events.object_version IS 'State revision of the work item after the event (for deletion events, the previous object_version plus 1).';
COMMENT ON COLUMN app.work_item_history_events.chain_id IS 'Reaction chain this event belongs to. The first event uses its own event id; a reaction copies chain_id from the cause.';
COMMENT ON COLUMN app.work_item_history_events.cause_event_id IS 'Event id of the event this one reacts to. NULL on the first event of a chain.';
COMMENT ON COLUMN app.work_item_history_events.chain_depth IS 'Zero for the first event of a chain. A reaction stores the cause chain_depth plus one.';
COMMENT ON COLUMN app.work_item_history_events.trace_id IS 'W3C trace id of the technical operation that published the event. A later reaction starts a new trace id.';
COMMENT ON COLUMN app.work_item_history_events.changes IS 'Attribute changes ({from, to} pairs) projected from payload.changes. Empty object when the event carries no changes block.';
COMMENT ON COLUMN app.work_item_history_events.meta IS 'Additional projector metadata that is not part of the domain payload.';

CREATE OR REPLACE FUNCTION app.tgr_work_item_history_events_immutable()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.actor_user_id IS DISTINCT FROM NEW.actor_user_id
       AND NEW.actor_user_id = '00000000-0000-0000-0000-00000000dead'::uuid
       AND NEW.id IS NOT DISTINCT FROM OLD.id
       AND NEW.event_type IS NOT DISTINCT FROM OLD.event_type
       AND NEW.operation IS NOT DISTINCT FROM OLD.operation
       AND NEW.entity_type IS NOT DISTINCT FROM OLD.entity_type
       AND NEW.entity_id IS NOT DISTINCT FROM OLD.entity_id
       AND NEW.entity_number IS NOT DISTINCT FROM OLD.entity_number
       AND NEW.entity_title IS NOT DISTINCT FROM OLD.entity_title
       AND NEW.parent_entity_type IS NOT DISTINCT FROM OLD.parent_entity_type
       AND NEW.parent_entity_id IS NOT DISTINCT FROM OLD.parent_entity_id
       AND NEW.occurred_at IS NOT DISTINCT FROM OLD.occurred_at
       AND NEW.object_version IS NOT DISTINCT FROM OLD.object_version
       AND NEW.chain_id IS NOT DISTINCT FROM OLD.chain_id
       AND NEW.cause_event_id IS NOT DISTINCT FROM OLD.cause_event_id
       AND NEW.chain_depth IS NOT DISTINCT FROM OLD.chain_depth
       AND NEW.trace_id IS NOT DISTINCT FROM OLD.trace_id
       AND NEW.changes IS NOT DISTINCT FROM OLD.changes
       AND NEW.meta IS NOT DISTINCT FROM OLD.meta
    THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'work_item_history_events rows are immutable'
        USING ERRCODE = '23514';
END;
$$;

DROP TRIGGER IF EXISTS tgr_work_item_history_events_immutable ON app.work_item_history_events;

CREATE TRIGGER tgr_work_item_history_events_immutable
BEFORE UPDATE ON app.work_item_history_events
FOR EACH ROW EXECUTE FUNCTION app.tgr_work_item_history_events_immutable();

-- work_item_history_events
CREATE INDEX IF NOT EXISTS idx_work_item_history_entity
    ON app.work_item_history_events USING btree (entity_type, entity_id, occurred_at DESC, id DESC);

CREATE INDEX IF NOT EXISTS idx_work_item_history_parent
    ON app.work_item_history_events USING btree (parent_entity_type, parent_entity_id, occurred_at DESC, id DESC)
    WHERE parent_entity_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_work_item_history_occurred
    ON app.work_item_history_events USING btree (occurred_at DESC);

CREATE INDEX IF NOT EXISTS idx_work_item_history_chain
    ON app.work_item_history_events USING btree (chain_id, occurred_at DESC);

-- Event schema version 1 stays in place. work_notes is optional, so producers
-- that omit it remain valid. Statements match db/init/08_system_entities.sql.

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
    $work_sr_example${"request_number": "sr-00012k", "service_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "form_version_id": "9e4a1d36-8c0f-4b53-9e27-4a8d0c3f6b92", "status": "in_progress", "approval_status": "not_required", "urgency": "high", "impact": "medium", "priority": 2, "title": "VPN access for a new hire", "description": "The requester needs VPN access on the first day.", "kb_article_id": null, "requester_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "requested_for_user_id": null, "assigned_group_id": "c3b1e8a4-6d2f-4a91-8e55-0b7c2d4f1a63", "assigned_user_id": "1b9e4c72-5a30-4d8f-9c16-2e7a0b5d3f84", "watch_list": [], "pause_reason": null, "estimated_minutes": 60, "actual_minutes": null, "work_notes": null, "requester_attachments": [], "support_attachments": []}$work_sr_example$::jsonb,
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
    'work.manual_task.updated',
    'work.manual_task',
    'updated',
    'active',
    true,
    false,
    '{"english":"Manual task updated","russian":"Ручная задача обновлена"}'::jsonb,
    '{"english":"A manual task was updated.","russian":"Ручная задача обновлена."}'::jsonb,
    $work_mt_updated${"english":"Published by the work module in the same transaction that updates the manual task when at least one core attribute changes. object_id is the manual task id; object_version is the manual task object_version after that update.\n\ncore carries the full manual task snapshot after the update. There is no custom block. changes carries the core attributes that differ from the previous state. An update that changes no core attribute is not published.\n\nTypical subscribers: the work history projector, notifications, and reporting replicas.","russian":"Публикуется модулем work в той же транзакции, которая обновляет ручную задачу, если изменился хотя бы один атрибут core. object_id — id ручной задачи; object_version — номер состояния ручной задачи после этого обновления.\n\ncore содержит полный снимок ручной задачи после обновления. Блока custom нет. changes содержит атрибуты core, которые отличаются от предыдущего состояния. Обновление без изменений core не публикуется.\n\nТипичные подписчики: проектор истории модуля work, уведомления и реплики для отчётов."}$work_mt_updated$::jsonb,
    '0.28.18'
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
    'work.manual_task.deleted',
    'work.manual_task',
    'deleted',
    'active',
    false,
    true,
    '{"english":"Manual task deleted","russian":"Ручная задача удалена"}'::jsonb,
    '{"english":"A manual task was deleted.","russian":"Ручная задача удалена."}'::jsonb,
    $work_mt_deleted${"english":"Published by the work module when the manual task is deleted by a manual delete, a process delete, or scheduled retention cleanup. object_id is the deleted manual task id; object_version is the object's previous object_version plus 1 (object_version + 1). initiator_user_id is the acting account, or the scheduler system account for scheduled retention cleanup.\n\ncore carries the final snapshot of the manual task right before deletion. custom is null and changes is null.\n\nTypical subscribers: the work history projector, notifications, and reporting replicas.","russian":"Публикуется модулем work при удалении ручной задачи: ручное удаление, удаление процессом или плановая очистка по сроку хранения. object_id — id удалённой ручной задачи; object_version — предыдущий номер состояния объекта плюс 1 (object_version + 1). initiator_user_id — учётная запись, выполнившая удаление, или системная учётная запись scheduler при плановой очистке по сроку хранения.\n\ncore содержит финальный снимок ручной задачи непосредственно перед удалением. custom равен null и changes равен null.\n\nТипичные подписчики: проектор истории модуля work, уведомления и реплики для отчётов."}$work_mt_deleted$::jsonb,
    '0.28.18'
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
    'work.approval.updated',
    'work.approval',
    'updated',
    'active',
    true,
    false,
    '{"english":"Approval updated","russian":"Согласование обновлено"}'::jsonb,
    '{"english":"An approval was updated.","russian":"Согласование обновлено."}'::jsonb,
    $work_ap_updated${"english":"Published by the work module in the same transaction that updates the approval when at least one core attribute changes. object_id is the approval id; object_version is the approval object_version after that update.\n\ncore carries the full approval snapshot after the update. There is no custom block. changes carries the core attributes that differ from the previous state. An update that changes no core attribute is not published.\n\nTypical subscribers: the work history projector, notifications, and reporting replicas.","russian":"Публикуется модулем work в той же транзакции, которая обновляет согласование, если изменился хотя бы один атрибут core. object_id — id согласования; object_version — номер состояния согласования после этого обновления.\n\ncore содержит полный снимок согласования после обновления. Блока custom нет. changes содержит атрибуты core, которые отличаются от предыдущего состояния. Обновление без изменений core не публикуется.\n\nТипичные подписчики: проектор истории модуля work, уведомления и реплики для отчётов."}$work_ap_updated$::jsonb,
    '0.28.18'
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
    'work.approval.deleted',
    'work.approval',
    'deleted',
    'active',
    false,
    true,
    '{"english":"Approval deleted","russian":"Согласование удалено"}'::jsonb,
    '{"english":"An approval was deleted.","russian":"Согласование удалено."}'::jsonb,
    $work_ap_deleted${"english":"Published by the work module when the approval is deleted by a manual delete, a process delete, or scheduled retention cleanup. object_id is the deleted approval id; object_version is the object's previous object_version plus 1 (object_version + 1). initiator_user_id is the acting account, or the scheduler system account for scheduled retention cleanup.\n\ncore carries the final snapshot of the approval right before deletion. custom is null and changes is null.\n\nTypical subscribers: the work history projector, notifications, and reporting replicas.","russian":"Публикуется модулем work при удалении согласования: ручное удаление, удаление процессом или плановая очистка по сроку хранения. object_id — id удалённого согласования; object_version — предыдущий номер состояния объекта плюс 1 (object_version + 1). initiator_user_id — учётная запись, выполнившая удаление, или системная учётная запись scheduler при плановой очистке по сроку хранения.\n\ncore содержит финальный снимок согласования непосредственно перед удалением. custom равен null и changes равен null.\n\nТипичные подписчики: проектор истории модуля work, уведомления и реплики для отчётов."}$work_ap_deleted$::jsonb,
    '0.28.18'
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
    'work.acceptance.updated',
    'work.acceptance',
    'updated',
    'active',
    true,
    false,
    '{"english":"Acceptance updated","russian":"Приёмка обновлена"}'::jsonb,
    '{"english":"An acceptance was updated.","russian":"Приёмка обновлена."}'::jsonb,
    $work_ac_updated${"english":"Published by the work module in the same transaction that updates the acceptance when at least one core attribute changes. object_id is the acceptance id; object_version is the acceptance object_version after that update.\n\ncore carries the full acceptance snapshot after the update. There is no custom block. changes carries the core attributes that differ from the previous state. An update that changes no core attribute is not published.\n\nTypical subscribers: the work history projector, notifications, and reporting replicas.","russian":"Публикуется модулем work в той же транзакции, которая обновляет приёмку, если изменился хотя бы один атрибут core. object_id — id приёмки; object_version — номер состояния приёмки после этого обновления.\n\ncore содержит полный снимок приёмки после обновления. Блока custom нет. changes содержит атрибуты core, которые отличаются от предыдущего состояния. Обновление без изменений core не публикуется.\n\nТипичные подписчики: проектор истории модуля work, уведомления и реплики для отчётов."}$work_ac_updated$::jsonb,
    '0.28.18'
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
    'work.acceptance.deleted',
    'work.acceptance',
    'deleted',
    'active',
    false,
    true,
    '{"english":"Acceptance deleted","russian":"Приёмка удалена"}'::jsonb,
    '{"english":"An acceptance was deleted.","russian":"Приёмка удалена."}'::jsonb,
    $work_ac_deleted${"english":"Published by the work module when the acceptance is deleted by a manual delete, a process delete, or scheduled retention cleanup. object_id is the deleted acceptance id; object_version is the object's previous object_version plus 1 (object_version + 1). initiator_user_id is the acting account, or the scheduler system account for scheduled retention cleanup.\n\ncore carries the final snapshot of the acceptance right before deletion. custom is null and changes is null.\n\nTypical subscribers: the work history projector, notifications, and reporting replicas.","russian":"Публикуется модулем work при удалении приёмки: ручное удаление, удаление процессом или плановая очистка по сроку хранения. object_id — id удалённой приёмки; object_version — предыдущий номер состояния объекта плюс 1 (object_version + 1). initiator_user_id — учётная запись, выполнившая удаление, или системная учётная запись scheduler при плановой очистке по сроку хранения.\n\ncore содержит финальный снимок приёмки непосредственно перед удалением. custom равен null и changes равен null.\n\nТипичные подписчики: проектор истории модуля work, уведомления и реплики для отчётов."}$work_ac_deleted$::jsonb,
    '0.28.18'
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
    'work.service_request.updated',
    'work.service_request',
    'updated',
    'active',
    true,
    false,
    $nt${"english":"Service request updated","russian":"Сервисная заявка обновлена"}$nt$::jsonb,
    $nt${"english":"A service request was updated.","russian":"Сервисная заявка обновлена."}$nt$::jsonb,
    $nt${"english":"Published by the work module in the same transaction that updates the service request when at least one core attribute changes. object_id is the service request id; object_version is the service request object_version after that update.\n\ncore carries the full service request snapshot after the update, including work_notes and attachments alongside the standard attributes. There is no custom block. changes carries the core attributes that differ from the previous state. An update that changes no core attribute is not published.\n\nTypical subscribers: the work history projector, notifications, and reporting replicas.","russian":"Публикуется модулем work в той же транзакции, которая обновляет сервисную заявку, если изменился хотя бы один атрибут core. object_id — id сервисной заявки; object_version — номер состояния заявки после этого обновления.\n\ncore содержит полный снимок заявки после обновления, включая work_notes и вложения наряду со стандартными атрибутами. Блока custom нет. changes содержит атрибуты core, которые отличаются от предыдущего состояния. Обновление без изменений core не публикуется.\n\nТипичные подписчики: проектор истории модуля work, уведомления и реплики для отчётов."}$nt$::jsonb,
    '0.28.2'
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
    'work.service_request.deleted',
    'work.service_request',
    'deleted',
    'active',
    false,
    true,
    $nt${"english":"Service request deleted","russian":"Сервисная заявка удалена"}$nt$::jsonb,
    $nt${"english":"A service request was deleted.","russian":"Сервисная заявка удалена."}$nt$::jsonb,
    $work_sr_deleted${"english":"Published by the work module when the service request is deleted by a manual delete, a process delete, or scheduled retention cleanup. object_id is the deleted service request id; object_version is the object's previous object_version plus 1 (object_version + 1). initiator_user_id is the acting account, or the scheduler system account for scheduled retention cleanup.\n\ncore carries the final snapshot of the service request right before deletion, including work_notes and attachments alongside the standard attributes. custom is null and changes is null.\n\nTypical subscribers: the work history projector, notifications, and reporting replicas.","russian":"Публикуется модулем work при удалении сервисной заявки: ручное удаление, удаление процессом или плановая очистка по сроку хранения. object_id — id удалённой сервисной заявки; object_version — предыдущий номер состояния объекта плюс 1 (object_version + 1). initiator_user_id — учётная запись, выполнившая удаление, или системная учётная запись scheduler при плановой очистке по сроку хранения.\n\ncore содержит финальный снимок сервисной заявки непосредственно перед удалением, включая work_notes и вложения наряду со стандартными атрибутами. custom равен null и changes равен null.\n\nТипичные подписчики: проектор истории модуля work, уведомления и реплики для отчётов."}$work_sr_deleted$::jsonb,
    '0.28.18'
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

-- Retention policies. history.enabled is retired. An edited kb or work
-- retention value moves from Application.System.Modules to
-- Application.System.RetentionPolicies and is not overwritten. The conflict
-- key is (section_path, setting_name, environment): environment is the column
-- the golden master stores as 'all'.
DELETE FROM app.app_settings
WHERE setting_name = 'history.enabled'
  AND section_path IN ('Application.System.Modules', 'Application.System.RetentionPolicies');

UPDATE app.app_settings AS src
SET section_path = 'Application.System.RetentionPolicies',
    updated_at = NOW()
WHERE src.section_path = 'Application.System.Modules'
  AND src.setting_name IN ('history.retention.days.kb', 'history.retention.days.work')
  AND NOT EXISTS (
      SELECT 1
      FROM app.app_settings AS dst
      WHERE dst.section_path = 'Application.System.RetentionPolicies'
        AND dst.setting_name = src.setting_name
        AND dst.environment = src.environment
  );

DELETE FROM app.app_settings
WHERE section_path = 'Application.System.Modules'
  AND setting_name IN ('history.retention.days.kb', 'history.retention.days.work');

INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES
    ('Application.System.RetentionPolicies', 'history.retention.days.kb', 'all', '365'::jsonb, '{"type":"integer","minimum":1,"maximum":3650}'::jsonb, '365'::jsonb, 'Retention window in days (1–3650) for Knowledge Base change-history log rows in app.kb_history_events. Daily scheduled cleanup deletes only expired history log rows and never deletes articles, folders, or trees.', false),
    ('Application.System.RetentionPolicies', 'history.retention.days.work', 'all', '365'::jsonb, '{"type":"integer","minimum":1,"maximum":3650}'::jsonb, '365'::jsonb, 'Retention window in days (1–3650) for Work module change-history log rows in app.work_item_history_events. Daily scheduled cleanup deletes only expired history log rows and never deletes service requests, tasks, approvals, or acceptances.', false),
    ('Application.System.RetentionPolicies', 'history.retention.days.org', 'all', '365'::jsonb, '{"type":"integer","minimum":1,"maximum":3650}'::jsonb, '365'::jsonb, 'Retention window in days (1–3650) for Organization module change-history log rows in app.org_history_events (groups, organizations, users, and bots). Daily scheduled cleanup deletes only expired history log rows and never deletes live groups, users, bots, or organizations.', false),
    ('Application.System.RetentionPolicies', 'email.log.retention.days', 'all', '90'::jsonb, '{"type":"integer","minimum":7,"maximum":3650}'::jsonb, '90'::jsonb, 'Retention window in days (7–3650) for outbound email delivery log rows in app.email_log. Daily scheduled cleanup deletes only expired delivery log rows (also used as the send_email idempotency guard) and never deletes templates, SMTP settings, or user accounts.', false),
    ('Application.System.RetentionPolicies', 'webhook.log.retention.days', 'all', '90'::jsonb, '{"type":"integer","minimum":7,"maximum":3650}'::jsonb, '90'::jsonb, 'Retention window in days (7–3650) for outbound bot webhook delivery log rows in app.webhook_log. Daily scheduled cleanup deletes only expired delivery log rows (also used as the send_bot_webhook idempotency guard) and never deletes bots, webhook configurations, or API keys.', false),
    ('Application.System.RetentionPolicies', 'notifications.retention.read.hours', 'all', '48'::jsonb, '{"type":"integer","minimum":1,"maximum":720}'::jsonb, '48'::jsonb, 'Retention window in hours (1–720) for read in-app notifications in app.notifications measured from read_at. Hourly scheduled cleanup deletes only expired inbox rows and never deletes articles, requests, tasks, or notification preferences.', false),
    ('Application.System.RetentionPolicies', 'notifications.retention.unread.days', 'all', '30'::jsonb, '{"type":"integer","minimum":1,"maximum":365}'::jsonb, '30'::jsonb, 'Retention window in days (1–365) for unread in-app notifications in app.notifications and dispatch deduplication receipts in app.notification_dispatch_receipts measured from created_at. Hourly scheduled cleanup deletes only expired inbox and receipt rows and never deletes domain entities or notification preferences.', false)
ON CONFLICT (section_path, setting_name, environment) DO UPDATE SET
    validation_schema = EXCLUDED.validation_schema,
    default_value = EXCLUDED.default_value,
    description = EXCLUDED.description,
    is_public = EXCLUDED.is_public,
    updated_at = NOW();


-- Work module RBAC. Fresh installs get the same keys, groups, and grants from
-- db/init/09_authorization.sql. Re-running this block keeps an upgraded
-- database on that same end state.
INSERT INTO app.permissions (permission_key, module, description) VALUES
-- work (Work module access and settings)
('work:module:access', 'work', 'Access to the Work module'),
('work:settings:access', 'work', 'Access Work Settings section in UI'),
('work:settings:read:all', 'work', 'Read Work module settings'),
('work:settings:update:all', 'work', 'Update Work module settings'),
-- work service requests
('work:requests:read:own', 'work', 'Read own and service-related service requests'),
('work:requests:read:all', 'work', 'Read all service requests across all services'),
('work:requests:cancel:own', 'work', 'Cancel own open service requests'),
('work:requests:cancel:all', 'work', 'Cancel any open service request'),
('work:requests:delete:all', 'work', 'Delete service requests across all queues'),
('work:requests:work:read', 'work', 'View the Work tab on service requests'),
('work:requests:work:update:own', 'work', 'Update Work attributes on managed service requests'),
('work:requests:work:update:all', 'work', 'Update Work attributes on all service requests'),
('work:requests:work_notes:read', 'work', 'View internal work notes on service requests and in history'),
('work:requests:work_notes:update:own', 'work', 'Edit internal work notes on managed service requests'),
('work:requests:work_notes:update:all', 'work', 'Edit internal work notes on all service requests'),
('work:requests:assign:own', 'work', 'Assign group or specialist on managed service requests'),
('work:requests:assign:all', 'work', 'Assign group or specialist on all service requests'),
('work:requests:escalate:own', 'work', 'Escalate managed service requests'),
('work:requests:escalate:all', 'work', 'Escalate any service request'),
('work:requests:attachments_requester:read', 'work', 'View and download requester attachments on service requests'),
('work:requests:attachments_requester:update:own', 'work', 'Upload and remove requester attachments on own open service requests'),
('work:requests:attachments_requester:update:all', 'work', 'Upload and remove requester attachments on any open service request'),
('work:requests:attachments_support:read', 'work', 'View and download support attachments on service requests'),
('work:requests:attachments_support:update:own', 'work', 'Upload and remove support attachments on managed open service requests'),
('work:requests:attachments_support:update:all', 'work', 'Upload and remove support attachments on any open service request'),
('work:requests:chat_requester:read', 'work', 'Read requester discussion channel on service requests'),
('work:requests:chat_requester:post:own', 'work', 'Post messages in requester discussion channel on accessible open service requests'),
('work:requests:chat_requester:post:all', 'work', 'Post messages in requester discussion channel on any open service request'),
('work:requests:chat_internal:read', 'work', 'Read internal support chat channel on service requests'),
('work:requests:chat_internal:post:own', 'work', 'Post messages in internal support chat channel on managed service requests'),
('work:requests:chat_internal:post:all', 'work', 'Post messages in internal support chat channel on any service request'),
('work:requests:related:read', 'work', 'View related items tab on service requests'),
('work:requests:process:read', 'work', 'View linked process diagram and tokens on service requests'),
('work:requests:history:read', 'work', 'View change history on service requests'),
('work:requests:history:export', 'work', 'Export service request change history to CSV or JSON'),
-- work manual tasks
('work:manual_tasks:read:own', 'work', 'Read assigned and service-related manual tasks'),
('work:manual_tasks:read:all', 'work', 'Read all manual tasks across all services'),
('work:manual_tasks:update:own', 'work', 'Update and complete assigned or service-managed manual tasks'),
('work:manual_tasks:update:all', 'work', 'Update and complete all manual tasks'),
('work:manual_tasks:delete:all', 'work', 'Delete manual tasks across all queues'),
('work:manual_tasks:attachments:read', 'work', 'View and download attachments on manual tasks'),
('work:manual_tasks:attachments:update:own', 'work', 'Upload and remove attachments on managed open manual tasks'),
('work:manual_tasks:attachments:update:all', 'work', 'Upload and remove attachments on any open manual task'),
('work:manual_tasks:related:read', 'work', 'View related items on manual tasks'),
('work:manual_tasks:history:read', 'work', 'View change history on manual tasks'),
('work:manual_tasks:history:export', 'work', 'Export manual task change history to CSV or JSON'),
-- work approvals
('work:approvals:read:own', 'work', 'Read assigned and service-related approvals'),
('work:approvals:read:all', 'work', 'Read all approvals across all services'),
('work:approvals:update:own', 'work', 'Update and decide assigned approvals'),
('work:approvals:update:all', 'work', 'Update and decide any approval (administrative override)'),
('work:approvals:delete:all', 'work', 'Delete approvals across all queues'),
('work:approvals:parent:read', 'work', 'View parent service order details on approvals'),
('work:approvals:related:read', 'work', 'View related items on approvals'),
('work:approvals:history:read', 'work', 'View change history on approvals'),
('work:approvals:history:export', 'work', 'Export approval change history to CSV or JSON'),
-- work acceptances
('work:acceptances:read:own', 'work', 'Read assigned and service-related acceptances'),
('work:acceptances:read:all', 'work', 'Read all acceptances across all services'),
('work:acceptances:update:own', 'work', 'Update and decide assigned acceptances'),
('work:acceptances:update:all', 'work', 'Update and decide any acceptance (administrative override)'),
('work:acceptances:delete:all', 'work', 'Delete acceptances across all queues'),
('work:acceptances:attachments:read', 'work', 'View and download attachments on acceptances'),
('work:acceptances:attachments:update:own', 'work', 'Upload and remove attachments on assigned open acceptances'),
('work:acceptances:attachments:update:all', 'work', 'Upload and remove attachments on any open acceptance'),
('work:acceptances:related:read', 'work', 'View related items on acceptances'),
('work:acceptances:history:read', 'work', 'View change history on acceptances'),
('work:acceptances:history:export', 'work', 'Export acceptance change history to CSV or JSON')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

-- The three module service runtime keys are replaced by the work keys above.
-- Grants go first. permission_key is referenced by app.group_permissions.
DELETE FROM app.group_permissions
WHERE permission_key IN (
    'service:requests:read:all',
    'service:requests:update:all',
    'service:requests:delete:all'
);

DELETE FROM app.permissions
WHERE permission_key IN (
    'service:requests:read:all',
    'service:requests:update:all',
    'service:requests:delete:all'
);

DO $$
DECLARE
    sys_user_id UUID;
    pair RECORD;
    old_group_id UUID;
    new_group_id UUID;
    admin_services_admin_group_id UUID;
    admin_services_auditor_group_id UUID;
    work_admin_group_id UUID;
    work_auditor_group_id UUID;
    work_coordinator_group_id UUID;
    work_pm_group_id UUID;
    registered_group_id UUID;
    sysadmins_group_id UUID;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'Work RBAC migration failed: system admin user (username=admin) not found.';
    END IF;

    -- Preserve group_id and app.group_members when only the old name exists.
    UPDATE app.groups
    SET group_name = 'role.adminServices.auditor',
        display_name = 'Role Admin Services Auditors',
        group_description = 'Admin Services Auditors (read-only design-time access across catalog services, work-item forms, and service and practice settings)',
        max_members = NULL
    WHERE group_name = 'role.service.auditor'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.adminServices.auditor'
      );
    -- Preserve group_id and app.group_members when only the old name exists.
    UPDATE app.groups
    SET group_name = 'role.work.servicePracticeManager',
        display_name = 'Role Work Service Practice Managers',
        group_description = 'Work Service Practice Managers (cross-service operational control across service requests and manual tasks, read-only oversight across approvals and acceptances, deletion, and Work settings)',
        max_members = NULL
    WHERE group_name = 'role.service.practiceManager'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.work.servicePracticeManager'
      );
    -- Preserve group_id and app.group_members when only the old name exists.
    UPDATE app.groups
    SET group_name = 'role.work.serviceCoordinator',
        display_name = 'Role Work Service Coordinators',
        group_description = 'Work Service Coordinators (cross-service operational coordination across service requests and manual tasks, read-only oversight across approvals and acceptances)',
        max_members = NULL
    WHERE group_name = 'role.service.coordinator'
      AND NOT EXISTS (
          SELECT 1 FROM app.groups WHERE group_name = 'role.work.serviceCoordinator'
      );

    -- Create a missing canonical row, or refresh display name, description, and
    -- the member cap when the new name already exists (including after the rename above).
    INSERT INTO app.groups (
        group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status
    ) VALUES (
        gen_random_uuid(),
        'role.adminServices.admin',
        'Role Admin Services Administrators',
        true,
        sys_user_id,
        sys_user_id,
        'Admin Services Administrators with full design-time access (catalog services, work-item forms, service and practice settings)',
        'active'
    )
    ON CONFLICT (group_name) DO UPDATE SET
        display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description;
    INSERT INTO app.groups (
        group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status
    ) VALUES (
        gen_random_uuid(),
        'role.adminServices.auditor',
        'Role Admin Services Auditors',
        true,
        sys_user_id,
        sys_user_id,
        'Admin Services Auditors (read-only design-time access across catalog services, work-item forms, and service and practice settings)',
        'active'
    )
    ON CONFLICT (group_name) DO UPDATE SET
        display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (
        group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status
    ) VALUES (
        gen_random_uuid(),
        'role.work.admin',
        'Role Work Administrators',
        true,
        sys_user_id,
        sys_user_id,
        'Work Administrators with full access across service requests, manual tasks, approvals, acceptances, and Work settings',
        'active'
    )
    ON CONFLICT (group_name) DO UPDATE SET
        display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description;
    INSERT INTO app.groups (
        group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status
    ) VALUES (
        gen_random_uuid(),
        'role.work.auditor',
        'Role Work Auditors',
        true,
        sys_user_id,
        sys_user_id,
        'Work Auditors (read-only oversight across service requests, manual tasks, approvals, acceptances, history export, and Work settings)',
        'active'
    )
    ON CONFLICT (group_name) DO UPDATE SET
        display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description;
    INSERT INTO app.groups (
        group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status
    ) VALUES (
        gen_random_uuid(),
        'role.work.serviceCoordinator',
        'Role Work Service Coordinators',
        true,
        sys_user_id,
        sys_user_id,
        'Work Service Coordinators (cross-service operational coordination across service requests and manual tasks, read-only oversight across approvals and acceptances)',
        'active'
    )
    ON CONFLICT (group_name) DO UPDATE SET
        display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;
    INSERT INTO app.groups (
        group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status
    ) VALUES (
        gen_random_uuid(),
        'role.work.servicePracticeManager',
        'Role Work Service Practice Managers',
        true,
        sys_user_id,
        sys_user_id,
        'Work Service Practice Managers (cross-service operational control across service requests and manual tasks, read-only oversight across approvals and acceptances, deletion, and Work settings)',
        'active'
    )
    ON CONFLICT (group_name) DO UPDATE SET
        display_name = EXCLUDED.display_name, group_description = EXCLUDED.group_description, max_members = NULL;

    -- Both names exist only on a partial earlier state. Keep the new row, move
    -- membership onto it (earlier joined_at wins), re-point group references,
    -- then drop the old system group. The rename path above does not reach this
    -- loop. Terminal process tokens freeze every column, so ON DELETE SET NULL
    -- cannot clear assigned_group_id; the guard trigger is disabled only for
    -- that re-point and the surrounding transaction restores it on failure.
    FOR pair IN
        SELECT pairs.old_name, pairs.new_name
        FROM (VALUES
            ('role.service.auditor'::text, 'role.adminServices.auditor'::text),
            ('role.service.practiceManager'::text, 'role.work.servicePracticeManager'::text),
            ('role.service.coordinator'::text, 'role.work.serviceCoordinator'::text)
        ) AS pairs(old_name, new_name)
    LOOP
        SELECT group_id INTO old_group_id FROM app.groups WHERE group_name = pair.old_name LIMIT 1;
        IF old_group_id IS NULL THEN
            CONTINUE;
        END IF;
        SELECT group_id INTO new_group_id FROM app.groups WHERE group_name = pair.new_name LIMIT 1;
        IF new_group_id IS NULL THEN
            RAISE EXCEPTION 'Work RBAC migration failed: group % is missing after rename', pair.new_name;
        END IF;
        IF old_group_id = new_group_id THEN
            CONTINUE;
        END IF;

        UPDATE app.groups
        SET max_members = NULL
        WHERE group_id = new_group_id;

        INSERT INTO app.group_members (
            group_id, user_id, joined_at, added_by, is_active, left_at, removed_by
        )
        SELECT new_group_id, user_id, joined_at, added_by, is_active, left_at, removed_by
        FROM app.group_members
        WHERE group_id = old_group_id
        ON CONFLICT (group_id, user_id, is_active)
        DO UPDATE SET joined_at = LEAST(app.group_members.joined_at, EXCLUDED.joined_at);

        DELETE FROM app.service_groups old_row
        USING app.service_groups new_row
        WHERE old_row.group_id = old_group_id
          AND new_row.group_id = new_group_id
          AND new_row.service_id = old_row.service_id
          AND new_row.role_type = old_row.role_type;
        UPDATE app.service_groups
        SET group_id = new_group_id
        WHERE group_id = old_group_id;

        DELETE FROM app.product_groups old_row
        USING app.product_groups new_row
        WHERE old_row.group_id = old_group_id
          AND new_row.group_id = new_group_id
          AND new_row.product_id = old_row.product_id
          AND new_row.role_type = old_row.role_type;
        UPDATE app.product_groups
        SET group_id = new_group_id
        WHERE group_id = old_group_id;

        DELETE FROM app.product_line_groups old_row
        USING app.product_line_groups new_row
        WHERE old_row.group_id = old_group_id
          AND new_row.group_id = new_group_id
          AND new_row.line_id = old_row.line_id
          AND new_row.role_type = old_row.role_type;
        UPDATE app.product_line_groups
        SET group_id = new_group_id
        WHERE group_id = old_group_id;

        DELETE FROM app.entity_acl_groups old_row
        USING app.entity_acl_groups new_row
        WHERE old_row.group_id = old_group_id
          AND new_row.group_id = new_group_id
          AND new_row.entity_acl_id = old_row.entity_acl_id;
        UPDATE app.entity_acl_groups
        SET group_id = new_group_id
        WHERE group_id = old_group_id;

        UPDATE app.service_requests
        SET assigned_group_id = new_group_id
        WHERE assigned_group_id = old_group_id;
        UPDATE app.activity_manual_tasks
        SET assigned_group_id = new_group_id
        WHERE assigned_group_id = old_group_id;
        UPDATE app.activity_approvals
        SET assigned_group_id = new_group_id
        WHERE assigned_group_id = old_group_id;
        UPDATE app.activity_acceptances
        SET assigned_group_id = new_group_id
        WHERE assigned_group_id = old_group_id;
        UPDATE app.comm_conversations
        SET linked_group_id = new_group_id
        WHERE linked_group_id = old_group_id;

        ALTER TABLE app.process_tokens DISABLE TRIGGER tgr_process_tokens_guard_update;
        UPDATE app.process_tokens
        SET assigned_group_id = new_group_id
        WHERE assigned_group_id = old_group_id;
        ALTER TABLE app.process_tokens ENABLE TRIGGER tgr_process_tokens_guard_update;

        UPDATE app.groups
        SET is_system = false
        WHERE group_id = old_group_id;
        DELETE FROM app.groups
        WHERE group_id = old_group_id;
    END LOOP;

    IF EXISTS (
        SELECT 1
        FROM app.groups
        WHERE group_name IN (
            'role.service.auditor',
            'role.service.practiceManager',
            'role.service.coordinator'
        )
    ) THEN
        RAISE EXCEPTION 'Work RBAC migration failed: a legacy service role group is still present.';
    END IF;

    SELECT group_id INTO admin_services_admin_group_id FROM app.groups WHERE group_name = 'role.adminServices.admin' LIMIT 1;
    SELECT group_id INTO admin_services_auditor_group_id FROM app.groups WHERE group_name = 'role.adminServices.auditor' LIMIT 1;
    SELECT group_id INTO work_admin_group_id FROM app.groups WHERE group_name = 'role.work.admin' LIMIT 1;
    SELECT group_id INTO work_auditor_group_id FROM app.groups WHERE group_name = 'role.work.auditor' LIMIT 1;
    SELECT group_id INTO work_coordinator_group_id FROM app.groups WHERE group_name = 'role.work.serviceCoordinator' LIMIT 1;
    SELECT group_id INTO work_pm_group_id FROM app.groups WHERE group_name = 'role.work.servicePracticeManager' LIMIT 1;
    SELECT group_id INTO registered_group_id FROM app.groups WHERE group_name = 'role.users.registered' LIMIT 1;
    SELECT group_id INTO sysadmins_group_id FROM app.groups WHERE group_name = 'sysadmins' LIMIT 1;

    IF admin_services_admin_group_id IS NULL
       OR admin_services_auditor_group_id IS NULL
       OR work_admin_group_id IS NULL
       OR work_auditor_group_id IS NULL
       OR work_coordinator_group_id IS NULL
       OR work_pm_group_id IS NULL
       OR registered_group_id IS NULL
       OR sysadmins_group_id IS NULL
    THEN
        RAISE EXCEPTION 'Work RBAC migration failed: a required system group is missing.';
    END IF;

    -- role.adminServices.admin keeps only design-time adminServices grants.
    DELETE FROM app.group_permissions gp
    USING app.groups g
    WHERE gp.group_id = g.group_id
      AND g.group_name = 'role.adminServices.admin'
      AND NOT EXISTS (
          SELECT 1
          FROM app.permissions p
          WHERE p.permission_key = gp.permission_key
            AND p.module = 'adminServices'
      );

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT admin_services_admin_group_id, p.permission_key, sys_user_id
    FROM app.permissions p
    WHERE p.module = 'adminServices'
    ON CONFLICT DO NOTHING;

    -- role.adminServices.auditor: design-time read grants only. Work and service:requests grants are removed.
    -- Delete grants outside this set so a re-run matches db/init/09_authorization.sql.
    DELETE FROM app.group_permissions gp
    USING app.groups g
    WHERE gp.group_id = g.group_id
      AND g.group_name = 'role.adminServices.auditor'
      AND gp.permission_key NOT IN (
        'adminServices:module:access',
        'adminServices:settings:access',
        'adminServices:settings:read:all',
        'adminServices:items:read:all'
      );

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT admin_services_auditor_group_id, p.permission_key, sys_user_id
    FROM app.permissions p
    WHERE p.permission_key IN (
        'adminServices:module:access',
        'adminServices:settings:access',
        'adminServices:settings:read:all',
        'adminServices:items:read:all'
      )
    ON CONFLICT DO NOTHING;
    -- role.work.admin: every current work permission, and no other module.
    DELETE FROM app.group_permissions gp
    USING app.groups g
    WHERE gp.group_id = g.group_id
      AND g.group_name = 'role.work.admin'
      AND NOT EXISTS (
          SELECT 1
          FROM app.permissions p
          WHERE p.permission_key = gp.permission_key
            AND p.module = 'work'
      );

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT work_admin_group_id, p.permission_key, sys_user_id
    FROM app.permissions p
    WHERE p.module = 'work'
    ON CONFLICT DO NOTHING;

    -- role.work.auditor: read-only oversight, history export, and Work settings read.
    -- Delete grants outside this set so a re-run matches db/init/09_authorization.sql.
    DELETE FROM app.group_permissions gp
    USING app.groups g
    WHERE gp.group_id = g.group_id
      AND g.group_name = 'role.work.auditor'
      AND gp.permission_key NOT IN (
        'work:module:access',
        'work:settings:access',
        'work:settings:read:all',
        'work:requests:read:all',
        'work:requests:work:read',
        'work:requests:work_notes:read',
        'work:requests:attachments_requester:read',
        'work:requests:attachments_support:read',
        'work:requests:chat_requester:read',
        'work:requests:chat_internal:read',
        'work:requests:related:read',
        'work:requests:process:read',
        'work:requests:history:read',
        'work:requests:history:export',
        'work:manual_tasks:read:all',
        'work:manual_tasks:attachments:read',
        'work:manual_tasks:related:read',
        'work:manual_tasks:history:read',
        'work:manual_tasks:history:export',
        'work:approvals:read:all',
        'work:approvals:parent:read',
        'work:approvals:related:read',
        'work:approvals:history:read',
        'work:approvals:history:export',
        'work:acceptances:read:all',
        'work:acceptances:attachments:read',
        'work:acceptances:related:read',
        'work:acceptances:history:read',
        'work:acceptances:history:export'
      );

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT work_auditor_group_id, p.permission_key, sys_user_id
    FROM app.permissions p
    WHERE p.permission_key IN (
        'work:module:access',
        'work:settings:access',
        'work:settings:read:all',
        'work:requests:read:all',
        'work:requests:work:read',
        'work:requests:work_notes:read',
        'work:requests:attachments_requester:read',
        'work:requests:attachments_support:read',
        'work:requests:chat_requester:read',
        'work:requests:chat_internal:read',
        'work:requests:related:read',
        'work:requests:process:read',
        'work:requests:history:read',
        'work:requests:history:export',
        'work:manual_tasks:read:all',
        'work:manual_tasks:attachments:read',
        'work:manual_tasks:related:read',
        'work:manual_tasks:history:read',
        'work:manual_tasks:history:export',
        'work:approvals:read:all',
        'work:approvals:parent:read',
        'work:approvals:related:read',
        'work:approvals:history:read',
        'work:approvals:history:export',
        'work:acceptances:read:all',
        'work:acceptances:attachments:read',
        'work:acceptances:related:read',
        'work:acceptances:history:read',
        'work:acceptances:history:export'
      )
    ON CONFLICT DO NOTHING;
    -- role.work.serviceCoordinator: coordination grants only. Settings, delete, cancel, and approval or acceptance overrides are revoked.
    -- Delete grants outside this set so a re-run matches db/init/09_authorization.sql.
    DELETE FROM app.group_permissions gp
    USING app.groups g
    WHERE gp.group_id = g.group_id
      AND g.group_name = 'role.work.serviceCoordinator'
      AND gp.permission_key NOT IN (
        'work:module:access',
        'work:requests:read:all',
        'work:requests:work:read',
        'work:requests:work:update:all',
        'work:requests:work_notes:read',
        'work:requests:work_notes:update:all',
        'work:requests:assign:all',
        'work:requests:escalate:all',
        'work:requests:attachments_requester:read',
        'work:requests:attachments_support:read',
        'work:requests:attachments_support:update:all',
        'work:requests:chat_requester:read',
        'work:requests:chat_requester:post:all',
        'work:requests:chat_internal:read',
        'work:requests:chat_internal:post:all',
        'work:requests:related:read',
        'work:requests:process:read',
        'work:requests:history:read',
        'work:requests:history:export',
        'work:manual_tasks:read:all',
        'work:manual_tasks:update:all',
        'work:manual_tasks:attachments:read',
        'work:manual_tasks:attachments:update:all',
        'work:manual_tasks:related:read',
        'work:manual_tasks:history:read',
        'work:manual_tasks:history:export',
        'work:approvals:read:all',
        'work:approvals:parent:read',
        'work:approvals:related:read',
        'work:approvals:history:read',
        'work:approvals:history:export',
        'work:acceptances:read:all',
        'work:acceptances:attachments:read',
        'work:acceptances:related:read',
        'work:acceptances:history:read',
        'work:acceptances:history:export'
      );

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT work_coordinator_group_id, p.permission_key, sys_user_id
    FROM app.permissions p
    WHERE p.permission_key IN (
        'work:module:access',
        'work:requests:read:all',
        'work:requests:work:read',
        'work:requests:work:update:all',
        'work:requests:work_notes:read',
        'work:requests:work_notes:update:all',
        'work:requests:assign:all',
        'work:requests:escalate:all',
        'work:requests:attachments_requester:read',
        'work:requests:attachments_support:read',
        'work:requests:attachments_support:update:all',
        'work:requests:chat_requester:read',
        'work:requests:chat_requester:post:all',
        'work:requests:chat_internal:read',
        'work:requests:chat_internal:post:all',
        'work:requests:related:read',
        'work:requests:process:read',
        'work:requests:history:read',
        'work:requests:history:export',
        'work:manual_tasks:read:all',
        'work:manual_tasks:update:all',
        'work:manual_tasks:attachments:read',
        'work:manual_tasks:attachments:update:all',
        'work:manual_tasks:related:read',
        'work:manual_tasks:history:read',
        'work:manual_tasks:history:export',
        'work:approvals:read:all',
        'work:approvals:parent:read',
        'work:approvals:related:read',
        'work:approvals:history:read',
        'work:approvals:history:export',
        'work:acceptances:read:all',
        'work:acceptances:attachments:read',
        'work:acceptances:related:read',
        'work:acceptances:history:read',
        'work:acceptances:history:export'
      )
    ON CONFLICT DO NOTHING;
    -- role.work.servicePracticeManager: coordinator grants plus queue delete and Work settings.
    -- Delete grants outside this set so a re-run matches db/init/09_authorization.sql.
    DELETE FROM app.group_permissions gp
    USING app.groups g
    WHERE gp.group_id = g.group_id
      AND g.group_name = 'role.work.servicePracticeManager'
      AND gp.permission_key NOT IN (
        'work:module:access',
        'work:requests:read:all',
        'work:requests:work:read',
        'work:requests:work:update:all',
        'work:requests:work_notes:read',
        'work:requests:work_notes:update:all',
        'work:requests:assign:all',
        'work:requests:escalate:all',
        'work:requests:attachments_requester:read',
        'work:requests:attachments_support:read',
        'work:requests:attachments_support:update:all',
        'work:requests:chat_requester:read',
        'work:requests:chat_requester:post:all',
        'work:requests:chat_internal:read',
        'work:requests:chat_internal:post:all',
        'work:requests:related:read',
        'work:requests:process:read',
        'work:requests:history:read',
        'work:requests:history:export',
        'work:manual_tasks:read:all',
        'work:manual_tasks:update:all',
        'work:manual_tasks:attachments:read',
        'work:manual_tasks:attachments:update:all',
        'work:manual_tasks:related:read',
        'work:manual_tasks:history:read',
        'work:manual_tasks:history:export',
        'work:approvals:read:all',
        'work:approvals:parent:read',
        'work:approvals:related:read',
        'work:approvals:history:read',
        'work:approvals:history:export',
        'work:acceptances:read:all',
        'work:acceptances:attachments:read',
        'work:acceptances:related:read',
        'work:acceptances:history:read',
        'work:acceptances:history:export',
        'work:requests:delete:all',
        'work:manual_tasks:delete:all',
        'work:approvals:delete:all',
        'work:acceptances:delete:all',
        'work:settings:access',
        'work:settings:read:all',
        'work:settings:update:all'
      );

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT work_pm_group_id, p.permission_key, sys_user_id
    FROM app.permissions p
    WHERE p.permission_key IN (
        'work:module:access',
        'work:requests:read:all',
        'work:requests:work:read',
        'work:requests:work:update:all',
        'work:requests:work_notes:read',
        'work:requests:work_notes:update:all',
        'work:requests:assign:all',
        'work:requests:escalate:all',
        'work:requests:attachments_requester:read',
        'work:requests:attachments_support:read',
        'work:requests:attachments_support:update:all',
        'work:requests:chat_requester:read',
        'work:requests:chat_requester:post:all',
        'work:requests:chat_internal:read',
        'work:requests:chat_internal:post:all',
        'work:requests:related:read',
        'work:requests:process:read',
        'work:requests:history:read',
        'work:requests:history:export',
        'work:manual_tasks:read:all',
        'work:manual_tasks:update:all',
        'work:manual_tasks:attachments:read',
        'work:manual_tasks:attachments:update:all',
        'work:manual_tasks:related:read',
        'work:manual_tasks:history:read',
        'work:manual_tasks:history:export',
        'work:approvals:read:all',
        'work:approvals:parent:read',
        'work:approvals:related:read',
        'work:approvals:history:read',
        'work:approvals:history:export',
        'work:acceptances:read:all',
        'work:acceptances:attachments:read',
        'work:acceptances:related:read',
        'work:acceptances:history:read',
        'work:acceptances:history:export',
        'work:requests:delete:all',
        'work:manual_tasks:delete:all',
        'work:approvals:delete:all',
        'work:acceptances:delete:all',
        'work:settings:access',
        'work:settings:read:all',
        'work:settings:update:all'
      )
    ON CONFLICT DO NOTHING;
    -- role.users.registered: settings:read:common plus own-scope Work access.
    -- Delete grants outside this set so a re-run matches db/init/09_authorization.sql.
    DELETE FROM app.group_permissions gp
    USING app.groups g
    WHERE gp.group_id = g.group_id
      AND g.group_name = 'role.users.registered'
      AND gp.permission_key NOT IN (
        'settings:read:common',
        'work:module:access',
        'work:requests:read:own',
        'work:requests:cancel:own',
        'work:requests:attachments_requester:read',
        'work:requests:attachments_requester:update:own',
        'work:requests:attachments_support:read',
        'work:requests:chat_requester:read',
        'work:requests:chat_requester:post:own',
        'work:requests:history:read',
        'work:manual_tasks:read:own',
        'work:manual_tasks:update:own',
        'work:manual_tasks:attachments:read',
        'work:manual_tasks:attachments:update:own',
        'work:manual_tasks:history:read',
        'work:approvals:read:own',
        'work:approvals:update:own',
        'work:approvals:parent:read',
        'work:approvals:history:read',
        'work:acceptances:read:own',
        'work:acceptances:update:own',
        'work:acceptances:attachments:read',
        'work:acceptances:attachments:update:own',
        'work:acceptances:history:read'
      );

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT registered_group_id, p.permission_key, sys_user_id
    FROM app.permissions p
    WHERE p.permission_key IN (
        'settings:read:common',
        'work:module:access',
        'work:requests:read:own',
        'work:requests:cancel:own',
        'work:requests:attachments_requester:read',
        'work:requests:attachments_requester:update:own',
        'work:requests:attachments_support:read',
        'work:requests:chat_requester:read',
        'work:requests:chat_requester:post:own',
        'work:requests:history:read',
        'work:manual_tasks:read:own',
        'work:manual_tasks:update:own',
        'work:manual_tasks:attachments:read',
        'work:manual_tasks:attachments:update:own',
        'work:manual_tasks:history:read',
        'work:approvals:read:own',
        'work:approvals:update:own',
        'work:approvals:parent:read',
        'work:approvals:history:read',
        'work:acceptances:read:own',
        'work:acceptances:update:own',
        'work:acceptances:attachments:read',
        'work:acceptances:attachments:update:own',
        'work:acceptances:history:read'
      )
    ON CONFLICT DO NOTHING;
    -- sysadmins continues to receive every permission, including the new work keys.
    -- The deleted service:requests keys are already gone, so this cannot grant them back.
    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, p.permission_key, sys_user_id
    FROM app.groups g
    CROSS JOIN app.permissions p
    WHERE g.group_name = 'sysadmins'
    ON CONFLICT DO NOTHING;
END $$;

-- service.practice_manager resolves role.work.servicePracticeManager. The description
-- literal matches the service.practice_manager row in db/init/08_system_entities.sql.
INSERT INTO app.participants (
    id, participant_key, entity_kind, resolution_kind, name, description, is_system
) VALUES (
    '880e8400-e29b-41d4-a716-446655440027',
    'service.practice_manager',
    'service',
    'user',
    '{"english":"Practice manager","russian":"Руководитель практики"}'::jsonb,
    $pdesc${"english":"The practice manager is an active member of the system group role.work.servicePracticeManager. Assign a manual task, an approval, or a watch-list entry to this participant when the head of the service practice must be informed or must act.\n\nThe engine reads active members of app.groups where group_name is role.work.servicePracticeManager (app.group_members.is_active true and app.users.account_status active), ordered by joined_at and user_id. For a single-user slot it takes the first member; for a watch list it includes every active member. When the group has no active members, the participant does not resolve. It does not fall back to the company head or to a service owner. When the running instance has no service, the participant does not resolve.","russian":"Руководитель практики — активный участник системной группы role.work.servicePracticeManager. Назначайте этому участнику ручную задачу, согласование или запись в списке наблюдателей, когда руководителя практики нужно уведомить или когда он должен действовать.\n\nДвижок читает активных участников группы app.groups с group_name role.work.servicePracticeManager (app.group_members.is_active истинно и app.users.account_status равен active) в порядке joined_at и user_id. Для одиночного пользовательского поля берётся первый участник, а для списка наблюдателей — все активные участники. Если в группе нет активных участников, участник не разрешается. Он не переходит к главе компании и не переходит к владельцу услуги. Если у выполняемого экземпляра нет услуги, участник не разрешается."}$pdesc$::jsonb,
    true
)
ON CONFLICT (participant_key) DO UPDATE SET
    entity_kind = EXCLUDED.entity_kind,
    resolution_kind = EXCLUDED.resolution_kind,
    name = EXCLUDED.name,
    description = EXCLUDED.description,
    is_system = EXCLUDED.is_system;

-- Service-request attachment templates. Email subjects reuse the in-app title line.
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
    'work.sr.requester_attachments_added',
    'work',
    'service_requests',
    'assigned_to_me'::app.notification_category,
    true,
    12,
    $nt${"english":"Requester attached files to a request assigned to me","russian":"Заявитель приложил файлы к заявке, назначенной мне"}$nt$::jsonb,
    $nt${"english":"When the requester or recipient adds a file to a service request assigned to you.","russian":"Когда заявитель или получатель добавляет файл к сервисной заявке, назначенной вам."}$nt$::jsonb,
    $nt${"english":"files added to request {{subject_number}}: {{title}}","russian":"к заявке {{subject_number}} добавлены файлы: {{title}}"}$nt$::jsonb,
    $nt${"english":"files added to request {{subject_number}}: {{title}}","russian":"к заявке {{subject_number}} добавлены файлы: {{title}}"}$nt$::jsonb,
    $nt${"english":"The requester added files to request {{subject_number}}: {{title}}.","russian":"Заявитель добавил файлы к заявке {{subject_number}}: {{title}}."}$nt$::jsonb,
    $nt$["subject_number","title"]$nt$::jsonb,
    true
),
(
    'work.sr.requester_attachments_added_group',
    'work',
    'service_requests',
    'team_queue'::app.notification_category,
    true,
    13,
    $nt${"english":"Requester attached files to an unassigned request in my group queue","russian":"Заявитель приложил файлы к заявке без исполнителя в очереди моей группы"}$nt$::jsonb,
    $nt${"english":"When the requester or recipient adds a file to a service request in your support group that has no assigned specialist.","russian":"Когда заявитель или получатель добавляет файл к заявке вашей группы поддержки, у которой нет назначенного специалиста."}$nt$::jsonb,
    $nt${"english":"files added to group queue request {{subject_number}}: {{title}}","russian":"к заявке в очереди группы {{subject_number}} добавлены файлы: {{title}}"}$nt$::jsonb,
    $nt${"english":"files added to group queue request {{subject_number}}: {{title}}","russian":"к заявке в очереди группы {{subject_number}} добавлены файлы: {{title}}"}$nt$::jsonb,
    $nt${"english":"The requester added files to an unassigned request in your group queue. Request {{subject_number}}: {{title}}.","russian":"Заявитель добавил файлы к заявке без исполнителя в очереди вашей группы. Заявка {{subject_number}}: {{title}}."}$nt$::jsonb,
    $nt$["subject_number","title"]$nt$::jsonb,
    true
),
(
    'work.sr.support_attachments_added',
    'work',
    'service_requests',
    'my_requests'::app.notification_category,
    true,
    14,
    $nt${"english":"Support attached files to my service request","russian":"Поддержка приложила файлы к моей заявке"}$nt$::jsonb,
    $nt${"english":"When support adds a file to a request you submitted or that was submitted for you.","russian":"Когда поддержка добавляет файл к заявке, которую вы подали или которую подали для вас."}$nt$::jsonb,
    $nt${"english":"support added files to your request {{subject_number}}: {{title}}","russian":"поддержка добавила файлы к вашей заявке {{subject_number}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"support added files to your request {{subject_number}}: {{title}}","russian":"поддержка добавила файлы к вашей заявке {{subject_number}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"Support added files to your request {{subject_number}}: {{title}}.","russian":"Поддержка добавила файлы к вашей заявке {{subject_number}}: {{title}}."}$nt$::jsonb,
    $nt$["subject_number","title"]$nt$::jsonb,
    true
),
(
    'work.sr.requester_attachments_removed',
    'work',
    'service_requests',
    'assigned_to_me'::app.notification_category,
    true,
    15,
    $nt${"english":"Requester removed files from a request assigned to me","russian":"Заявитель удалил файлы из заявки, назначенной мне"}$nt$::jsonb,
    $nt${"english":"When the requester or recipient removes a file from a service request assigned to you.","russian":"Когда заявитель или получатель удаляет файл из сервисной заявки, назначенной вам."}$nt$::jsonb,
    $nt${"english":"files removed from request {{subject_number}}: {{title}}","russian":"из заявки {{subject_number}} удалены файлы: {{title}}"}$nt$::jsonb,
    $nt${"english":"files removed from request {{subject_number}}: {{title}}","russian":"из заявки {{subject_number}} удалены файлы: {{title}}"}$nt$::jsonb,
    $nt${"english":"The requester removed files from request {{subject_number}}: {{title}}.","russian":"Заявитель удалил файлы из заявки {{subject_number}}: {{title}}."}$nt$::jsonb,
    $nt$["subject_number","title"]$nt$::jsonb,
    true
),
(
    'work.sr.requester_attachments_removed_group',
    'work',
    'service_requests',
    'team_queue'::app.notification_category,
    true,
    16,
    $nt${"english":"Requester removed files from an unassigned request in my group queue","russian":"Заявитель удалил файлы из заявки без исполнителя в очереди моей группы"}$nt$::jsonb,
    $nt${"english":"When the requester or recipient removes a file from a service request in your support group that has no assigned specialist.","russian":"Когда заявитель или получатель удаляет файл из заявки вашей группы поддержки, у которой нет назначенного специалиста."}$nt$::jsonb,
    $nt${"english":"files removed from group queue request {{subject_number}}: {{title}}","russian":"из заявки в очереди группы {{subject_number}} удалены файлы: {{title}}"}$nt$::jsonb,
    $nt${"english":"files removed from group queue request {{subject_number}}: {{title}}","russian":"из заявки в очереди группы {{subject_number}} удалены файлы: {{title}}"}$nt$::jsonb,
    $nt${"english":"The requester removed files from an unassigned request in your group queue. Request {{subject_number}}: {{title}}.","russian":"Заявитель удалил файлы из заявки без исполнителя в очереди вашей группы. Заявка {{subject_number}}: {{title}}."}$nt$::jsonb,
    $nt$["subject_number","title"]$nt$::jsonb,
    true
),
(
    'work.sr.requester_attachments_changed',
    'work',
    'service_requests',
    'assigned_to_me'::app.notification_category,
    true,
    17,
    $nt${"english":"Requester changed files on a request assigned to me","russian":"Заявитель изменил набор файлов заявки, назначенной мне"}$nt$::jsonb,
    $nt${"english":"When the requester or recipient both adds and removes files on a service request assigned to you.","russian":"Когда заявитель или получатель и добавляет, и удаляет файлы сервисной заявки, назначенной вам."}$nt$::jsonb,
    $nt${"english":"files changed on request {{subject_number}}: {{title}}","russian":"изменён набор файлов заявки {{subject_number}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"files changed on request {{subject_number}}: {{title}}","russian":"изменён набор файлов заявки {{subject_number}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"The requester changed the files on request {{subject_number}}: {{title}}.","russian":"Заявитель изменил набор файлов заявки {{subject_number}}: {{title}}."}$nt$::jsonb,
    $nt$["subject_number","title"]$nt$::jsonb,
    true
),
(
    'work.sr.requester_attachments_changed_group',
    'work',
    'service_requests',
    'team_queue'::app.notification_category,
    true,
    18,
    $nt${"english":"Requester changed files on an unassigned request in my group queue","russian":"Заявитель изменил набор файлов заявки без исполнителя в очереди моей группы"}$nt$::jsonb,
    $nt${"english":"When the requester or recipient both adds and removes files on a service request in your support group that has no assigned specialist.","russian":"Когда заявитель или получатель и добавляет, и удаляет файлы заявки вашей группы поддержки, у которой нет назначенного специалиста."}$nt$::jsonb,
    $nt${"english":"files changed on group queue request {{subject_number}}: {{title}}","russian":"изменён набор файлов заявки в очереди группы {{subject_number}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"files changed on group queue request {{subject_number}}: {{title}}","russian":"изменён набор файлов заявки в очереди группы {{subject_number}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"The requester changed the files on an unassigned request in your group queue. Request {{subject_number}}: {{title}}.","russian":"Заявитель изменил набор файлов заявки без исполнителя в очереди вашей группы. Заявка {{subject_number}}: {{title}}."}$nt$::jsonb,
    $nt$["subject_number","title"]$nt$::jsonb,
    true
),
(
    'work.sr.support_attachments_removed',
    'work',
    'service_requests',
    'my_requests'::app.notification_category,
    true,
    19,
    $nt${"english":"Support removed files from my service request","russian":"Поддержка удалила файлы из моей заявки"}$nt$::jsonb,
    $nt${"english":"When support removes a file from a request you submitted or that was submitted for you.","russian":"Когда поддержка удаляет файл из заявки, которую вы подали или которую подали для вас."}$nt$::jsonb,
    $nt${"english":"support removed files from your request {{subject_number}}: {{title}}","russian":"поддержка удалила файлы из вашей заявки {{subject_number}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"support removed files from your request {{subject_number}}: {{title}}","russian":"поддержка удалила файлы из вашей заявки {{subject_number}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"Support removed files from your request {{subject_number}}: {{title}}.","russian":"Поддержка удалила файлы из вашей заявки {{subject_number}}: {{title}}."}$nt$::jsonb,
    $nt$["subject_number","title"]$nt$::jsonb,
    true
),
(
    'work.sr.support_attachments_changed',
    'work',
    'service_requests',
    'my_requests'::app.notification_category,
    true,
    20,
    $nt${"english":"Support changed files on my service request","russian":"Поддержка изменила набор файлов моей заявки"}$nt$::jsonb,
    $nt${"english":"When support both adds and removes files on a request you submitted or that was submitted for you.","russian":"Когда поддержка и добавляет, и удаляет файлы заявки, которую вы подали или которую подали для вас."}$nt$::jsonb,
    $nt${"english":"support changed files on your request {{subject_number}}: {{title}}","russian":"поддержка изменила набор файлов вашей заявки {{subject_number}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"support changed files on your request {{subject_number}}: {{title}}","russian":"поддержка изменила набор файлов вашей заявки {{subject_number}}: {{title}}"}$nt$::jsonb,
    $nt${"english":"Support changed the files on your request {{subject_number}}: {{title}}.","russian":"Поддержка изменила набор файлов вашей заявки {{subject_number}}: {{title}}."}$nt$::jsonb,
    $nt$["subject_number","title"]$nt$::jsonb,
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

-- Organisation logo slots: 1 universal, 2 light theme, 3 dark theme.
-- Comments match db/init/05_tables.sql. Existing setting values are left as stored.
-- The five new settings are inserted only when the row is absent.
ALTER TABLE app.org_logo DROP CONSTRAINT IF EXISTS org_logo_id_check;

ALTER TABLE app.org_logo ADD CONSTRAINT org_logo_id_check CHECK (id IN (1, 2, 3));

COMMENT ON TABLE app.org_logo IS
    'Organisation logo slots. At most one row per id: 1 universal, 2 light theme, 3 dark theme. Bytes serve GET /api/public/logo?variant=universal|light|dark and stay outside app.fs so the row and Application.Appearance.org.logo.* flags commit in one transaction. The drawer shows a logo only when org.logo.show.in.navdrawer is true: id 1 when org.logo.separate.themes is false, otherwise id 2 or id 3 for the effective theme.';
COMMENT ON COLUMN app.org_logo.id           IS 'Slot id. 1 is the universal logo, 2 is the light-theme logo, 3 is the dark-theme logo.';
COMMENT ON COLUMN app.org_logo.bytes        IS 'PNG bytes (FE always re-encodes to 256x256 PNG via canvas before upload). Hard cap 200 KB enforced in BE.';
COMMENT ON COLUMN app.org_logo.content_type IS 'Always image/png in v1; column kept for forward-compat if WebP is added later.';
COMMENT ON COLUMN app.org_logo.sha256       IS 'Raw SHA-256 (32 bytes) of bytes. Used as the per-slot ETag for HTTP 304 short-circuit on GET /api/public/logo.';
COMMENT ON COLUMN app.org_logo.version      IS 'Monotonic cache-buster for this slot. Incremented on every upload of the row. Surfaced as Application.Appearance.org.logo.version for id 1, org.logo.light.version for id 2, and org.logo.dark.version for id 3. The FE sends it as v on GET /api/public/logo.';

UPDATE app.app_settings
SET description = 'True when the universal organisation logo row (app.org_logo id=1) is present. Maintained by the branding handler; do not edit by hand.',
    updated_at = NOW()
WHERE section_path = 'Application.Appearance'
  AND environment = 'all'
  AND setting_name = 'org.logo.exists';

UPDATE app.app_settings
SET description = 'Monotonic cache-buster for the universal organisation logo (app.org_logo id=1). Incremented on every upload of that slot. The FE sends it as v on GET /api/public/logo?variant=universal. Maintained by the branding handler.',
    updated_at = NOW()
WHERE section_path = 'Application.Appearance'
  AND environment = 'all'
  AND setting_name = 'org.logo.version';

UPDATE app.app_settings
SET description = 'When true, the navigation drawer replaces the hamburger icon with the organisation logo. With org.logo.separate.themes false that logo is app.org_logo id=1. With it true the logo is id=2 or id=3 for the effective theme. Branding save stores false when separate themes is false and id=1 is absent.',
    updated_at = NOW()
WHERE section_path = 'Application.Appearance'
  AND environment = 'all'
  AND setting_name = 'org.logo.show.in.navdrawer';

INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES
    ('Application.Appearance', 'org.logo.separate.themes', 'all', 'false', '{"type":"boolean"}', 'false', 'When true, the navigation logo is app.org_logo id=2 (light) or id=3 (dark) for the effective theme. When false, id=1 (universal) is used. A true value is rejected unless both themed rows exist.', true),
    ('Application.Appearance', 'org.logo.light.exists', 'all', 'false', '{"type":"boolean"}', 'false', 'True when the light-theme organisation logo row (app.org_logo id=2) is present. Maintained by the branding handler; do not edit by hand.', true),
    ('Application.Appearance', 'org.logo.light.version', 'all', '0', '{"type":"integer","minimum":0}', '0', 'Monotonic cache-buster for the light-theme organisation logo (app.org_logo id=2). Maintained by the branding handler.', true),
    ('Application.Appearance', 'org.logo.dark.exists', 'all', 'false', '{"type":"boolean"}', 'false', 'True when the dark-theme organisation logo row (app.org_logo id=3) is present. Maintained by the branding handler; do not edit by hand.', true),
    ('Application.Appearance', 'org.logo.dark.version', 'all', '0', '{"type":"integer","minimum":0}', '0', 'Monotonic cache-buster for the dark-theme organisation logo (app.org_logo id=3). Maintained by the branding handler.', true)
ON CONFLICT (section_path, setting_name, environment) DO NOTHING;

-- Entity-backed reference dictionaries. New columns are appended after selection_mode,
-- matching CREATE TABLE column order in db/init/05_tables.sql. Existing rows become
-- static dictionaries (source_key NULL, source_config {}).
ALTER TABLE app.reference_dictionaries
    ADD COLUMN IF NOT EXISTS source_type VARCHAR(16) NOT NULL DEFAULT 'static',
    ADD COLUMN IF NOT EXISTS source_key VARCHAR(64),
    ADD COLUMN IF NOT EXISTS source_config JSONB NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE app.reference_dictionaries
    DROP CONSTRAINT IF EXISTS chk_reference_dictionaries_source_type,
    DROP CONSTRAINT IF EXISTS chk_reference_dictionaries_source_key_format,
    DROP CONSTRAINT IF EXISTS chk_reference_dictionaries_source_config_object,
    DROP CONSTRAINT IF EXISTS chk_reference_dictionaries_source_binding;

ALTER TABLE app.reference_dictionaries
    ADD CONSTRAINT chk_reference_dictionaries_source_type
        CHECK (source_type IN ('static', 'entity')),
    ADD CONSTRAINT chk_reference_dictionaries_source_key_format
        CHECK (source_key IS NULL OR source_key ~ '^[a-z][a-z0-9_]{0,63}$'),
    ADD CONSTRAINT chk_reference_dictionaries_source_config_object
        CHECK (jsonb_typeof(source_config) = 'object'),
    ADD CONSTRAINT chk_reference_dictionaries_source_binding
        CHECK (
            (source_type = 'static' AND source_key IS NULL AND source_config = '{}'::jsonb)
            OR (source_type = 'entity' AND source_key IS NOT NULL)
        );

COMMENT ON COLUMN app.reference_dictionaries.source_type IS
    'Dictionary item source: static items in app.reference_dictionary_items (static) or live records from a registered backend entity source (entity).';

COMMENT ON COLUMN app.reference_dictionaries.source_key IS
    'Registered backend entity source key when source_type = ''entity'' (for example groups or organizations). NULL for static dictionaries.';

COMMENT ON COLUMN app.reference_dictionaries.source_config IS
    'Source-specific JSON filter configuration when source_type = ''entity''. Always empty object {} for static dictionaries.';

CREATE INDEX IF NOT EXISTS idx_reference_dictionaries_source_type
    ON app.reference_dictionaries USING btree (source_type, source_key);

INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminReference:dictionaries:manage_acl:all', 'adminReference', 'Manage access control for reference dictionaries')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

-- role.adminReference.auditor is intentionally omitted. Its init grant is an
-- explicit key list that does not include manage_acl.
DO $$
DECLARE
    sys_user_id UUID;
    granted_count INTEGER;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'Reference dictionary ACL permission grant failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminReference:dictionaries:manage_acl:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN (
        'role.adminReference.admin',
        'role.adminReference.editor',
        'sysadmins'
    )
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE gp.permission_key = 'adminReference:dictionaries:manage_acl:all'
      AND g.group_name IN (
          'role.adminReference.admin',
          'role.adminReference.editor',
          'sysadmins'
      );

    IF granted_count <> 3 THEN
        RAISE EXCEPTION 'Reference dictionary ACL permission grant failed: a required system group is missing.';
    END IF;
END $$;

-- Statements match db/init/08_system_entities.sql.
INSERT INTO app.reference_dictionaries (
    dictionary_id, code, structure_type, selection_mode, sort_mode, is_active, is_system,
    owner_id, translations, created_by, updated_by,
    source_type, source_key, source_config
) VALUES (
    '00000000-0000-0000-0000-000000000077',
    'groups',
    'flat',
    'any',
    'alphabetical',
    true,
    true,
    '550e8400-e29b-41d4-a716-446655440001',
    $dict_grp${"english":{"name":"Groups","description":"Active user groups in the system"},"russian":{"name":"Группы","description":"Активные группы пользователей в системе"}}$dict_grp$::jsonb,
    '550e8400-e29b-41d4-a716-446655440001',
    '550e8400-e29b-41d4-a716-446655440001',
    'entity',
    'groups',
    '{"includeSystem":false}'::jsonb
)
ON CONFLICT (code) DO UPDATE SET
    structure_type = EXCLUDED.structure_type,
    selection_mode = EXCLUDED.selection_mode,
    sort_mode = EXCLUDED.sort_mode,
    is_system = EXCLUDED.is_system,
    translations = EXCLUDED.translations,
    source_type = EXCLUDED.source_type,
    source_key = EXCLUDED.source_key,
    source_config = EXCLUDED.source_config;

INSERT INTO app.reference_dictionaries (
    dictionary_id, code, structure_type, selection_mode, sort_mode, is_active, is_system,
    owner_id, translations, created_by, updated_by,
    source_type, source_key, source_config
) VALUES (
    '00000000-0000-0000-0000-000000000078',
    'organizations',
    'flat',
    'any',
    'alphabetical',
    true,
    true,
    '550e8400-e29b-41d4-a716-446655440001',
    $dict_org${"english":{"name":"Organizations","description":"Organizations registered in the system"},"russian":{"name":"Организации","description":"Организации, зарегистрированные в системе"}}$dict_org$::jsonb,
    '550e8400-e29b-41d4-a716-446655440001',
    '550e8400-e29b-41d4-a716-446655440001',
    'entity',
    'organizations',
    '{"includeSystem":true}'::jsonb
)
ON CONFLICT (code) DO UPDATE SET
    structure_type = EXCLUDED.structure_type,
    selection_mode = EXCLUDED.selection_mode,
    sort_mode = EXCLUDED.sort_mode,
    is_system = EXCLUDED.is_system,
    translations = EXCLUDED.translations,
    source_type = EXCLUDED.source_type,
    source_key = EXCLUDED.source_key,
    source_config = EXCLUDED.source_config;

-- Specific audiences first. The backfill below uses ON CONFLICT DO NOTHING, so
-- organizations stays staff and is not overwritten with registered.
INSERT INTO app.entity_acl (entity_type, entity_id, action, audience, created_by)
SELECT
    'reference_dictionary',
    d.dictionary_id,
    'read',
    v.audience,
    '550e8400-e29b-41d4-a716-446655440001'
FROM (
    VALUES
        ('groups', 'registered'),
        ('organizations', 'staff')
) AS v(code, audience)
JOIN app.reference_dictionaries d ON d.code = v.code
ON CONFLICT (entity_type, entity_id, action) DO NOTHING;

INSERT INTO app.entity_acl (entity_type, entity_id, action, audience, created_by)
SELECT
    'reference_dictionary',
    d.dictionary_id,
    'read',
    'registered',
    '550e8400-e29b-41d4-a716-446655440001'
FROM app.reference_dictionaries d
WHERE NOT EXISTS (
    SELECT 1
    FROM app.entity_acl a
    WHERE a.entity_type = 'reference_dictionary'
      AND a.entity_id = d.dictionary_id
      AND a.action = 'read'
)
ON CONFLICT (entity_type, entity_id, action) DO NOTHING;

-- app.groups.object_version, users group-membership event types, and the groups events library.
-- Catalog statements below match db/init/08_system_entities.sql.

ALTER TABLE app.groups
    ADD COLUMN IF NOT EXISTS object_version INTEGER NOT NULL DEFAULT 1;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_groups_object_version_min'
          AND conrelid = 'app.groups'::regclass
    ) THEN
        ALTER TABLE app.groups
            ADD CONSTRAINT chk_groups_object_version_min
            CHECK (object_version >= 1);
    END IF;
END $$;

COMMENT ON COLUMN app.groups.object_version IS 'Monotonic version of the group row for the event bus (1 on creation, incremented by 1 on every published group event). Checked >= 1 by chk_groups_object_version_min.';
COMMENT ON CONSTRAINT chk_groups_object_version_min ON app.groups IS 'Object version starts at 1 and increments on every published event.';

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
    $users_user_example${"username":"a.ivanova","account_type":"standard","account_status":"active","email":"a.ivanova@example.com","first_name":"Anna","middle_name":"Petrovna","last_name":"Ivanova","display_name":"Anna Ivanova","mobile_phone":"+77011234567","gender":"f","is_staff":true,"manager_user_id":"550e8400-e29b-41d4-a716-446655440010","organization_id":"550e8400-e29b-41d4-a716-446655440020","expires_at":null,"location_id":"00000000-0000-4000-8000-000000000001","preferred_language":"english","user_timezone":"GMT+5","preferred_date_time_format":"DD.MM.YYYY HH:mm","cookie_accepted":true,"user_agreement_accepted":true,"user_agreement_version":"1.0","token_version":1}$users_user_example$::jsonb,
    NULL,
    '0.28.13'
)
ON CONFLICT (object_key, schema_version) DO UPDATE SET
    core_schema = EXCLUDED.core_schema,
    example_core = EXCLUDED.example_core,
    change_note = EXCLUDED.change_note,
    introduced_in = EXCLUDED.introduced_in;

INSERT INTO app.event_object_schemas (
    object_key, schema_version, core_schema, example_core, change_note, introduced_in
) VALUES (
    'users.bot',
    1,
    $users_bot_schema$
{
  "type": "object",
  "additionalProperties": false,
  "required": [
    "username",
    "account_type",
    "account_status",
    "display_name",
    "description",
    "accountable_user_id",
    "organization_id",
    "expires_at",
    "token_version",
    "active_api_key_id",
    "active_api_key_name",
    "active_api_key_prefix",
    "active_api_key_expires_at",
    "webhook_enabled",
    "webhook_preset",
    "webhook_url",
    "webhook_secret_configured"
  ],
  "properties": {
    "username": {
      "type": "string",
      "x-label": {
        "english": "Username",
        "russian": "Имя пользователя"
      },
      "x-description": {
        "english": "Unique sign-in name of the bot.",
        "russian": "Уникальное имя входа бота."
      }
    },
    "account_type": {
      "type": "string",
      "enum": [
        "bot"
      ],
      "x-label": {
        "english": "Account type",
        "russian": "Тип учётной записи"
      },
      "x-description": {
        "english": "Always bot for this object.",
        "russian": "Для этого объекта всегда bot."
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
        "english": "Access state of the bot account.",
        "russian": "Состояние доступа учётной записи бота."
      }
    },
    "display_name": {
      "type": "string",
      "x-label": {
        "english": "Display name",
        "russian": "Отображаемое имя"
      },
      "x-description": {
        "english": "Name shown for the bot.",
        "russian": "Имя, которое показывается для бота."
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
      },
      "x-description": {
        "english": "Text description of the bot, limited to the profile column length. Null when unset.",
        "russian": "Текстовое описание бота в пределах длины колонки профиля. Null, если не задано."
      }
    },
    "accountable_user_id": {
      "type": "string",
      "format": "uuid",
      "x-label": {
        "english": "Accountable user",
        "russian": "Ответственный пользователь"
      },
      "x-description": {
        "english": "Standard account responsible for the bot.",
        "russian": "Стандартная учётная запись, ответственная за бота."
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
        "english": "Organization derived for the bot. Null when none is derived.",
        "russian": "Организация, вычисленная для бота. Null, если организация не вычислена."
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
        "english": "When the bot account expires. Null means the bot does not expire.",
        "russian": "Момент истечения срока действия бота. Null означает, что срок не ограничен."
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
    "active_api_key_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Active API key ID",
        "russian": "Идентификатор активного API-ключа"
      },
      "x-description": {
        "english": "Id of the bot active API key. Null when no key is active. The key secret is never included.",
        "russian": "Идентификатор активного API-ключа бота. Null, если активного ключа нет. Секрет ключа не передаётся."
      }
    },
    "active_api_key_name": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Active API key name",
        "russian": "Название активного API-ключа"
      },
      "x-description": {
        "english": "Name of the active API key. Null when no key is active.",
        "russian": "Название активного API-ключа. Null, если активного ключа нет."
      }
    },
    "active_api_key_prefix": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Active API key prefix",
        "russian": "Префикс активного API-ключа"
      },
      "x-description": {
        "english": "Non-secret prefix of the active API key. Null when no key is active. The key secret is never included.",
        "russian": "Несекретный префикс активного API-ключа. Null, если активного ключа нет. Секрет ключа не передаётся."
      }
    },
    "active_api_key_expires_at": {
      "type": [
        "string",
        "null"
      ],
      "format": "date-time",
      "x-label": {
        "english": "Active API key expiration",
        "russian": "Срок действия активного API-ключа"
      },
      "x-description": {
        "english": "When the active API key expires. Null when the bot has no active API key.",
        "russian": "Момент истечения активного API-ключа. Null, если у бота нет активного API-ключа."
      }
    },
    "webhook_enabled": {
      "type": "boolean",
      "x-label": {
        "english": "Webhook enabled",
        "russian": "Вебхук включён"
      },
      "x-description": {
        "english": "True when the bot webhook notification channel is enabled.",
        "russian": "Истина, если вебхук-канал уведомлений бота включён."
      }
    },
    "webhook_preset": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Webhook preset",
        "russian": "Пресет вебхука"
      },
      "x-description": {
        "english": "Preset that shapes the webhook payload. Null when unset.",
        "russian": "Пресет, который задаёт формат тела вебхука. Null, если не задан."
      }
    },
    "webhook_url": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Webhook URL",
        "russian": "URL вебхука"
      },
      "x-description": {
        "english": "Destination URL of the webhook. Null when unset.",
        "russian": "URL назначения вебхука. Null, если не задан."
      }
    },
    "webhook_secret_configured": {
      "type": "boolean",
      "x-label": {
        "english": "Webhook secret configured",
        "russian": "Секрет вебхука настроен"
      },
      "x-description": {
        "english": "True when a webhook secret is stored. The secret itself is never included.",
        "russian": "Истина, если секрет вебхука сохранён. Сам секрет не передаётся."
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
$users_bot_schema$::jsonb,
    $users_bot_example${"username":"catalog-bot","account_type":"bot","account_status":"active","display_name":"Catalog bot","description":"Posts catalog orders into the service desk.","accountable_user_id":"550e8400-e29b-41d4-a716-446655440010","organization_id":"550e8400-e29b-41d4-a716-446655440020","expires_at":null,"token_version":2,"active_api_key_id":"550e8400-e29b-41d4-a716-446655440030","active_api_key_name":"default","active_api_key_prefix":"bkey_7f3a","active_api_key_expires_at":"2027-06-01T00:00:00Z","webhook_enabled":true,"webhook_preset":"custom","webhook_url":"https://example.com/hooks/catalog-bot","webhook_secret_configured":true}$users_bot_example$::jsonb,
    NULL,
    '0.28.13'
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
    'users.user.added_to_group',
    'users.user',
    'added_to_group',
    'active',
    false,
    false,
    '{"english":"User added to a group","russian":"Пользователь добавлен в группу"}'::jsonb,
    '{"english":"A standard or system user was added to a group.","russian":"Стандартный или системный пользователь добавлен в группу."}'::jsonb,
    $users_user_added_to_group_desc${"english":"Published by the users module in the same transaction that adds a standard or system account to a group in app.group_members. object_id is the user id. object_version is app.users.object_version after this membership change. initiator_user_id is the account that added the user to the group.\n\nAutomatic enrollment into role.users.registered when the account is created is not published as this event.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version, plus group_id, group_name, and group_display_name of the group the user joined. custom carries the enabled administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. There is no changes block.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая добавляет стандартную или системную учётную запись в группу в app.group_members. object_id — id учётной записи. object_version — значение app.users.object_version после этого изменения состава. initiator_user_id — учётная запись, которая добавила пользователя в группу.\n\nАвтоматическое включение в role.users.registered при создании учётной записи этим событием не публикуется.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии, а также group_id, group_name и group_display_name группы, в которую пользователь добавлен. custom содержит включённые поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. Блока changes нет.\n\nТипичные подписчики: аудит и уведомления."}$users_user_added_to_group_desc$::jsonb,
    '0.28.18'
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
    'users.user.removed_from_group',
    'users.user',
    'removed_from_group',
    'active',
    false,
    false,
    '{"english":"User removed from a group","russian":"Пользователь удалён из группы"}'::jsonb,
    '{"english":"A standard or system user was removed from a group.","russian":"Стандартный или системный пользователь удалён из группы."}'::jsonb,
    $users_user_removed_from_group_desc${"english":"Published by the users module in the same transaction that removes a standard or system account from a group in app.group_members. object_id is the user id. object_version is app.users.object_version after this membership change. initiator_user_id is the account that removed the user, or the account that deleted the group.\n\nCascade removal from role.users.registered when the account is deleted is not published as this event. Deleting a group publishes this event for each surviving member of that group.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version, plus group_id, group_name, and group_display_name of the group the user left. custom carries the enabled administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. There is no changes block.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая удаляет стандартную или системную учётную запись из группы в app.group_members. object_id — id учётной записи. object_version — значение app.users.object_version после этого изменения состава. initiator_user_id — учётная запись, которая удалила пользователя, или учётная запись, которая удалила группу.\n\nКаскадное удаление из role.users.registered при удалении учётной записи этим событием не публикуется. Удаление группы публикует это событие для каждого оставшегося участника этой группы.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии, а также group_id, group_name и group_display_name группы, из которой пользователь удалён. custom содержит включённые поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. Блока changes нет.\n\nТипичные подписчики: аудит и уведомления."}$users_user_removed_from_group_desc$::jsonb,
    '0.28.18'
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
    'users.bot.added_to_group',
    'users.bot',
    'added_to_group',
    'active',
    false,
    false,
    '{"english":"Bot added to a group","russian":"Бот добавлен в группу"}'::jsonb,
    '{"english":"A bot was added to a group.","russian":"Бот добавлен в группу."}'::jsonb,
    $users_bot_added_to_group_desc${"english":"Published by the users module in the same transaction that adds a bot account to a group in app.group_members. object_id is the bot user id. object_version is app.users.object_version after this membership change. initiator_user_id is the account that added the bot to the group.\n\nAutomatic enrollment into role.users.registered when the bot account is created is not published as this event.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored, plus group_id, group_name, and group_display_name of the group the bot joined. The API key secret and the webhook secret are not included. custom carries the enabled administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. There is no changes block.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая добавляет учётную запись бота в группу в app.group_members. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого изменения состава. initiator_user_id — учётная запись, которая добавила бота в группу.\n\nАвтоматическое включение в role.users.registered при создании учётной записи бота этим событием не публикуется.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён, а также group_id, group_name и group_display_name группы, в которую бот добавлен. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит включённые поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. Блока changes нет.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_added_to_group_desc$::jsonb,
    '0.28.18'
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
    'users.bot.removed_from_group',
    'users.bot',
    'removed_from_group',
    'active',
    false,
    false,
    '{"english":"Bot removed from a group","russian":"Бот удалён из группы"}'::jsonb,
    '{"english":"A bot was removed from a group.","russian":"Бот удалён из группы."}'::jsonb,
    $users_bot_removed_from_group_desc${"english":"Published by the users module in the same transaction that removes a bot account from a group in app.group_members. object_id is the bot user id. object_version is app.users.object_version after this membership change. initiator_user_id is the account that removed the bot, or the account that deleted the group.\n\nCascade removal from role.users.registered when the bot account is deleted is not published as this event. Deleting a group publishes this event for each surviving member of that group.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored, plus group_id, group_name, and group_display_name of the group the bot left. The API key secret and the webhook secret are not included. custom carries the enabled administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. There is no changes block.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая удаляет учётную запись бота из группы в app.group_members. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого изменения состава. initiator_user_id — учётная запись, которая удалила бота, или учётная запись, которая удалила группу.\n\nКаскадное удаление из role.users.registered при удалении учётной записи бота этим событием не публикуется. Удаление группы публикует это событие для каждого оставшегося участника этой группы.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён, а также group_id, group_name и group_display_name группы, из которой бот удалён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит включённые поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. Блока changes нет.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_removed_from_group_desc$::jsonb,
    '0.28.18'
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

-- Groups domain: group rows in app.groups and membership in app.group_members.
-- Insert order matches the catalog seed: domain, object, schema, types.

INSERT INTO app.event_domains (domain, module, name, description)
VALUES (
    'groups',
    'groups',
    '{"english":"Groups","russian":"Группы"}'::jsonb,
    '{"english":"Lifecycle, profile, ownership, status, and membership events for groups stored in app.groups and app.group_members.","russian":"События жизненного цикла, профиля, владельца, статуса и состава групп, которые хранятся в app.groups и app.group_members."}'::jsonb
)
ON CONFLICT (domain) DO UPDATE SET
    module = EXCLUDED.module,
    name = EXCLUDED.name,
    description = EXCLUDED.description;

INSERT INTO app.event_objects (
    object_key, domain, object_name, has_custom, name, description
) VALUES (
    'groups.group',
    'groups',
    'group',
    false,
    '{"english":"Group","russian":"Группа"}'::jsonb,
    '{"english":"A group in app.groups and its members in app.group_members. has_custom is false, so events of this object do not carry a custom block. Membership of a single account is also reported on users.user and users.bot.","russian":"Группа в app.groups и её участники в app.group_members. has_custom равен false, поэтому события этого объекта не содержат блока custom. Членство одной учётной записи также сообщается в событиях users.user и users.bot."}'::jsonb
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
    'groups.group',
    1,
    $groups_group_schema$
{
  "type": "object",
  "additionalProperties": false,
  "required": [
    "group_name",
    "display_name",
    "group_status",
    "owner_user_id",
    "is_system",
    "description",
    "email",
    "max_members",
    "member_count"
  ],
  "properties": {
    "group_name": {
      "type": "string",
      "x-label": {
        "english": "Group name",
        "russian": "Системное имя"
      },
      "x-description": {
        "english": "Machine name of the group (app.groups.group_name). Unique among groups and limited to 100 characters.",
        "russian": "Системное имя группы (app.groups.group_name). Уникально среди групп и не длиннее 100 символов."
      }
    },
    "display_name": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Display name",
        "russian": "Отображаемое имя"
      },
      "x-description": {
        "english": "Optional human-readable name (app.groups.display_name), limited to 100 characters. Null until an administrator sets it.",
        "russian": "Необязательное отображаемое имя (app.groups.display_name), не длиннее 100 символов. Null, пока администратор его не задал."
      }
    },
    "group_status": {
      "type": "string",
      "enum": [
        "active",
        "disabled",
        "archived"
      ],
      "x-label": {
        "english": "Status",
        "russian": "Статус"
      },
      "x-description": {
        "english": "Status of the group: active, disabled, or archived.",
        "russian": "Статус группы: active, disabled или archived."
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
        "english": "User id of the group owner (app.groups.group_owner).",
        "russian": "Идентификатор пользователя-владельца группы (app.groups.group_owner)."
      }
    },
    "is_system": {
      "type": "boolean",
      "x-label": {
        "english": "System group",
        "russian": "Системная группа"
      },
      "x-description": {
        "english": "True when the group is a system group seeded by the product.",
        "russian": "Истина, если группа системная и создана продуктом."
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
      },
      "x-description": {
        "english": "Optional text description of the group (app.groups.group_description), limited to 2000 characters. Null when unset.",
        "russian": "Необязательное текстовое описание группы (app.groups.group_description), не длиннее 2000 символов. Null, если не задано."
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
        "english": "Optional email address of the group (app.groups.group_email), limited to 255 characters. Null when unset.",
        "russian": "Необязательный адрес электронной почты группы (app.groups.group_email), не длиннее 255 символов. Null, если не задан."
      }
    },
    "max_members": {
      "type": [
        "integer",
        "null"
      ],
      "x-label": {
        "english": "Maximum members",
        "russian": "Максимум участников"
      },
      "x-description": {
        "english": "Optional maximum number of active members. Null means unlimited. When set, the value is at least 1.",
        "russian": "Необязательный максимум активных участников. Null означает, что ограничение не задано. Если значение задано, оно не меньше 1."
      }
    },
    "member_count": {
      "type": "integer",
      "x-label": {
        "english": "Member count",
        "russian": "Число участников"
      },
      "x-description": {
        "english": "Number of active members in app.group_members after this event.",
        "russian": "Число активных участников в app.group_members после этого события."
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
        "english": "User ids added to the group by this event. Present only on groups.group.members_added.",
        "russian": "Идентификаторы пользователей, добавленных в группу этим событием. Присутствует только в groups.group.members_added."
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
        "english": "User ids removed from the group by this event. Present only on groups.group.members_removed.",
        "russian": "Идентификаторы пользователей, удалённых из группы этим событием. Присутствует только в groups.group.members_removed."
      }
    }
  }
}
$groups_group_schema$::jsonb,
    $groups_group_example${"group_name":"support_l1","display_name":"Support L1","group_status":"active","owner_user_id":"550e8400-e29b-41d4-a716-446655440010","is_system":false,"description":"First-line support team.","email":"support-l1@example.com","max_members":50,"member_count":12}$groups_group_example$::jsonb,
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
    'groups.group.created',
    'groups.group',
    'created',
    'active',
    false,
    false,
    '{"english":"Group created","russian":"Группа создана"}'::jsonb,
    '{"english":"A group was created.","russian":"Создана группа."}'::jsonb,
    $groups_group_created_desc${"english":"Published by the groups module in the same transaction that inserts a row into app.groups. object_id is the new group id. object_version is 1. initiator_user_id is the account that created the group.\n\ncore carries the full group snapshot: group name, display name, status, owner, system flag, description, email, maximum members, and member count. added_user_ids and removed_user_ids are absent. There is no custom block. There is no changes block: the group is created, not changed.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем groups в той же транзакции, которая вставляет строку в app.groups. object_id — id новой группы. object_version равен 1. initiator_user_id — учётная запись, которая создала группу.\n\ncore содержит полный снимок группы: системное имя, отображаемое имя, статус, владельца, признак системной группы, описание, электронную почту, максимум участников и число участников. added_user_ids и removed_user_ids отсутствуют. Блока custom нет. Блока changes нет: группа создаётся, а не изменяется.\n\nТипичные подписчики: аудит и уведомления."}$groups_group_created_desc$::jsonb,
    '0.28.18'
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
    'groups.group.updated',
    'groups.group',
    'updated',
    'active',
    true,
    false,
    '{"english":"Group updated","russian":"Группа изменена"}'::jsonb,
    '{"english":"A group profile was updated.","russian":"Изменён профиль группы."}'::jsonb,
    $groups_group_updated_desc${"english":"Published by the groups module in the same transaction that updates the profile of a group: group name, display name, description, email, or maximum members. A change of group_status is published as groups.group.status_changed. A change of owner_user_id is published as groups.group.owner_changed. object_id is the group id. object_version is app.groups.object_version after this update. initiator_user_id is the account that saved the group.\n\ncore carries the full group snapshot: group name, display name, status, owner, system flag, description, email, maximum members, and member count. added_user_ids and removed_user_ids are absent. There is no custom block. changes carries {from, to} pairs for the attributes that differ. An update that changes nothing is not published.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем groups в той же транзакции, которая обновляет профиль группы: системное имя, отображаемое имя, описание, электронную почту или максимум участников. Изменение group_status публикуется как groups.group.status_changed. Изменение owner_user_id публикуется как groups.group.owner_changed. object_id — id группы. object_version — значение app.groups.object_version после этого обновления. initiator_user_id — учётная запись, которая сохранила группу.\n\ncore содержит полный снимок группы: системное имя, отображаемое имя, статус, владельца, признак системной группы, описание, электронную почту, максимум участников и число участников. added_user_ids и removed_user_ids отсутствуют. Блока custom нет. changes содержит пары {from, to} для атрибутов, которые отличаются. Обновление без отличий не публикуется.\n\nТипичные подписчики: аудит и уведомления."}$groups_group_updated_desc$::jsonb,
    '0.28.18'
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
    'groups.group.status_changed',
    'groups.group',
    'status_changed',
    'active',
    true,
    false,
    '{"english":"Group status changed","russian":"Статус группы изменён"}'::jsonb,
    '{"english":"The status of a group was changed.","russian":"Изменён статус группы."}'::jsonb,
    $groups_group_status_changed_desc${"english":"Published by the groups module in the same transaction that changes group_status. object_id is the group id. object_version is app.groups.object_version after this change. initiator_user_id is the account that changed the status.\n\ncore carries the full group snapshot: group name, display name, status, owner, system flag, description, email, maximum members, and member count. added_user_ids and removed_user_ids are absent. There is no custom block. changes carries {from, to} pairs for the attributes that differ, including group_status.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем groups в той же транзакции, которая меняет group_status. object_id — id группы. object_version — значение app.groups.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила статус.\n\ncore содержит полный снимок группы: системное имя, отображаемое имя, статус, владельца, признак системной группы, описание, электронную почту, максимум участников и число участников. added_user_ids и removed_user_ids отсутствуют. Блока custom нет. changes содержит пары {from, to} для атрибутов, которые отличаются, включая group_status.\n\nТипичные подписчики: аудит и уведомления."}$groups_group_status_changed_desc$::jsonb,
    '0.28.18'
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
    'groups.group.owner_changed',
    'groups.group',
    'owner_changed',
    'active',
    true,
    false,
    '{"english":"Group owner changed","russian":"Владелец группы изменён"}'::jsonb,
    '{"english":"The owner of a group was changed.","russian":"Изменён владелец группы."}'::jsonb,
    $groups_group_owner_changed_desc${"english":"Published by the groups module in the same transaction that changes owner_user_id. object_id is the group id. object_version is app.groups.object_version after this change. initiator_user_id is the account that changed the owner.\n\ncore carries the full group snapshot: group name, display name, status, owner, system flag, description, email, maximum members, and member count. added_user_ids and removed_user_ids are absent. There is no custom block. changes carries {from, to} pairs for the attributes that differ, including owner_user_id.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем groups в той же транзакции, которая меняет owner_user_id. object_id — id группы. object_version — значение app.groups.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила владельца.\n\ncore содержит полный снимок группы: системное имя, отображаемое имя, статус, владельца, признак системной группы, описание, электронную почту, максимум участников и число участников. added_user_ids и removed_user_ids отсутствуют. Блока custom нет. changes содержит пары {from, to} для атрибутов, которые отличаются, включая owner_user_id.\n\nТипичные подписчики: аудит и уведомления."}$groups_group_owner_changed_desc$::jsonb,
    '0.28.18'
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
    'groups.group.members_added',
    'groups.group',
    'members_added',
    'active',
    false,
    false,
    '{"english":"Group members added","russian":"В группу добавлены участники"}'::jsonb,
    '{"english":"One or more users were added to a group.","russian":"В группу добавлен один или несколько пользователей."}'::jsonb,
    $groups_group_members_added_desc${"english":"Published by the groups module in the same transaction that adds one or more active members to a group in app.group_members. object_id is the group id. object_version is app.groups.object_version after this change. initiator_user_id is the account that added the members.\n\ncore carries the full group snapshot: group name, display name, status, owner, system flag, description, email, maximum members, and member count. core also carries added_user_ids, the user ids added by this event. member_count is the number of active members after the additions. removed_user_ids is absent. There is no custom block. There is no changes block.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем groups в той же транзакции, которая добавляет одного или нескольких активных участников в группу в app.group_members. object_id — id группы. object_version — значение app.groups.object_version после этого изменения. initiator_user_id — учётная запись, которая добавила участников.\n\ncore содержит полный снимок группы: системное имя, отображаемое имя, статус, владельца, признак системной группы, описание, электронную почту, максимум участников и число участников. core также содержит added_user_ids — идентификаторы пользователей, добавленных этим событием. member_count — число активных участников после добавления. removed_user_ids отсутствует. Блока custom нет. Блока changes нет.\n\nТипичные подписчики: аудит и уведомления."}$groups_group_members_added_desc$::jsonb,
    '0.28.18'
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
    'groups.group.members_removed',
    'groups.group',
    'members_removed',
    'active',
    false,
    false,
    '{"english":"Group members removed","russian":"Из группы удалены участники"}'::jsonb,
    '{"english":"One or more users were removed from a group.","russian":"Из группы удалён один или несколько пользователей."}'::jsonb,
    $groups_group_members_removed_desc${"english":"Published by the groups module in the same transaction that removes one or more active members from a group in app.group_members. object_id is the group id. object_version is app.groups.object_version after this change. initiator_user_id is the account that removed the members, or the account that deleted the user or bot when the removal is a cascade.\n\nDeleting a user or a bot removes that account from its groups. Those removals are published as this event, except removal from role.users.registered, which is not published.\n\ncore carries the full group snapshot: group name, display name, status, owner, system flag, description, email, maximum members, and member count. core also carries removed_user_ids, the user ids removed by this event. member_count is the number of active members after the removals. added_user_ids is absent. There is no custom block. There is no changes block.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем groups в той же транзакции, которая удаляет одного или нескольких активных участников из группы в app.group_members. object_id — id группы. object_version — значение app.groups.object_version после этого изменения. initiator_user_id — учётная запись, которая удалила участников, или учётная запись, которая удалила пользователя или бота, если удаление каскадное.\n\nУдаление пользователя или бота убирает эту учётную запись из её групп. Такие удаления публикуются этим событием, кроме удаления из role.users.registered: оно не публикуется.\n\ncore содержит полный снимок группы: системное имя, отображаемое имя, статус, владельца, признак системной группы, описание, электронную почту, максимум участников и число участников. core также содержит removed_user_ids — идентификаторы пользователей, удалённых этим событием. member_count — число активных участников после удаления. added_user_ids отсутствует. Блока custom нет. Блока changes нет.\n\nТипичные подписчики: аудит и уведомления."}$groups_group_members_removed_desc$::jsonb,
    '0.28.18'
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
    'groups.group.deleted',
    'groups.group',
    'deleted',
    'active',
    false,
    true,
    '{"english":"Group deleted","russian":"Группа удалена"}'::jsonb,
    '{"english":"A group was deleted.","russian":"Группа удалена."}'::jsonb,
    $groups_group_deleted_desc${"english":"Published by the groups module in the same transaction that deletes a group from app.groups. object_id is the deleted group id. object_version is the previous object_version of the group plus 1. initiator_user_id is the account that deleted the group.\n\ncore carries the final snapshot of the group right before deletion: group name, display name, status, owner, system flag, description, email, maximum members, and member count. added_user_ids and removed_user_ids are absent. custom is null and changes is null. Each surviving member is reported with users.user.removed_from_group or users.bot.removed_from_group.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем groups в той же транзакции, которая удаляет группу из app.groups. object_id — id удалённой группы. object_version — предыдущий object_version группы плюс 1. initiator_user_id — учётная запись, которая удалила группу.\n\ncore содержит финальный снимок группы непосредственно перед удалением: системное имя, отображаемое имя, статус, владельца, признак системной группы, описание, электронную почту, максимум участников и число участников. added_user_ids и removed_user_ids отсутствуют. custom равен null и changes равен null. Каждый оставшийся участник сообщается событием users.user.removed_from_group или users.bot.removed_from_group.\n\nТипичные подписчики: аудит и уведомления."}$groups_group_deleted_desc$::jsonb,
    '0.28.18'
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

-- app.organizations.object_version. The column is last, after form_version_id,
-- matching db/init/05_tables.sql so pg_dump --schema-only column order agrees.
ALTER TABLE app.organizations
    ADD COLUMN IF NOT EXISTS object_version INTEGER NOT NULL DEFAULT 1;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_organizations_object_version_min'
          AND conrelid = 'app.organizations'::regclass
    ) THEN
        ALTER TABLE app.organizations
            ADD CONSTRAINT chk_organizations_object_version_min
            CHECK (object_version >= 1);
    END IF;
END $$;

COMMENT ON COLUMN app.organizations.object_version IS 'Monotonic version of the organization row for the event bus (1 on creation, incremented by 1 on every published organization event). Checked >= 1 by chk_organizations_object_version_min.';
COMMENT ON CONSTRAINT chk_organizations_object_version_min ON app.organizations IS 'Object version starts at 1 and increments on every published event.';

-- Refresh users organization-changed descriptions. introduced_in stays 0.28.13.
-- Statements match db/init/08_system_entities.sql.

INSERT INTO app.event_types (
    event_type, object_key, action, status, has_changes, is_deletion,
    name, summary, description, introduced_in
) VALUES (
    'users.user.organization_changed',
    'users.user',
    'organization_changed',
    'active',
    true,
    false,
    '{"english":"User organization membership changed","russian":"Организация пользователя изменена"}'::jsonb,
    '{"english":"The organization of a user account was changed.","russian":"Изменена организация учётной записи пользователя."}'::jsonb,
    $users_user_organization_changed_desc${"english":"Published by the users module in the same transaction that changes organization_id of a standard or system account. object_id is the user id. object_version is app.users.object_version after this change. initiator_user_id is the account that changed the organization.\n\nDeleting an organization also cascades and publishes this event for each surviving member of that organization. organization_id changes to null.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the core and custom attributes that differ, including organization_id.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет organization_id стандартной или системной учётной записи. object_id — id учётной записи. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила организацию.\n\nУдаление организации также каскадно публикует это событие для каждого оставшегося участника этой организации. organization_id меняется на null.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов core и custom, которые отличаются, включая organization_id.\n\nТипичные подписчики: аудит и уведомления."}$users_user_organization_changed_desc$::jsonb,
    '0.28.13'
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
    'users.bot.organization_changed',
    'users.bot',
    'organization_changed',
    'active',
    true,
    false,
    '{"english":"Bot organization changed","russian":"Организация бота изменена"}'::jsonb,
    '{"english":"The organization of a bot was changed.","russian":"Изменена организация бота."}'::jsonb,
    $users_bot_organization_changed_desc${"english":"Published by the users module in the same transaction that changes the organization derived for a bot. object_id is the bot user id. object_version is app.users.object_version after this change. initiator_user_id is the account that caused the organization change.\n\nDeleting an organization also cascades and publishes this event for each surviving member of that organization. organization_id changes to null.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the attributes that differ, including organization_id.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет организацию, вычисленную для бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, из-за которой изменилась организация.\n\nУдаление организации также каскадно публикует это событие для каждого оставшегося участника этой организации. organization_id меняется на null.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов, которые отличаются, включая organization_id.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_organization_changed_desc$::jsonb,
    '0.28.13'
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

-- Organizations domain: organization rows in app.organizations and staff in
-- app.organization_staff. Insert order matches the catalog seed: domain,
-- object, schema, types.

INSERT INTO app.event_domains (domain, module, name, description)
VALUES (
    'organizations',
    'organizations',
    '{"english":"Organizations","russian":"Организации"}'::jsonb,
    '{"english":"Lifecycle, profile, custom regional form fields, status, and staff membership events for organizations stored in app.organizations and app.organization_staff.","russian":"События жизненного цикла, профиля, полей региональной формы, статуса и состава сотрудников организаций, которые хранятся в app.organizations и app.organization_staff."}'::jsonb
)
ON CONFLICT (domain) DO UPDATE SET
    module = EXCLUDED.module,
    name = EXCLUDED.name,
    description = EXCLUDED.description;

INSERT INTO app.event_objects (
    object_key, domain, object_name, has_custom, name, description
) VALUES (
    'organizations.organization',
    'organizations',
    'organization',
    true,
    '{"english":"Organization","russian":"Организация"}'::jsonb,
    '{"english":"An organization in app.organizations and its staff in app.organization_staff. has_custom is true, so the custom block carries the enabled fields of the regional form, or form_version_id null and an empty fields array when no regional form is pinned. A change of organization for a single account is also reported on users.user.organization_changed and users.bot.organization_changed.","russian":"Организация в app.organizations и её сотрудники в app.organization_staff. has_custom равен true, поэтому блок custom содержит включённые поля региональной формы, либо form_version_id равный null и пустой массив fields, когда региональная форма не закреплена. Изменение организации одной учётной записи также сообщается в событиях users.user.organization_changed и users.bot.organization_changed."}'::jsonb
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
    $organizations_organization_example${"org_name":"Northwind Trading","org_status":"active","is_system":false,"region_id":"550e8400-e29b-41d4-a716-4466554400aa","address":"12 Harbor Street","contact_email":"office@northwind.example","contact_phone":"+1-555-0100","website":"https://northwind.example","notes":"Regional sales office.","staff_count":8}$organizations_organization_example$::jsonb,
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
    'organizations.organization.created',
    'organizations.organization',
    'created',
    'active',
    false,
    false,
    '{"english":"Organization created","russian":"Организация создана"}'::jsonb,
    '{"english":"An organization was created.","russian":"Создана организация."}'::jsonb,
    $organizations_organization_created_desc${"english":"Published by the organizations module in the same transaction that inserts a row into app.organizations. object_id is the new organization id. object_version is 1. initiator_user_id is the account that created the organization.\n\ncore carries the full organization snapshot: organization name, status, system flag, region, address, contact email, contact phone, website, notes, and staff count. added_user_ids and removed_user_ids are absent. custom carries the enabled fields of the regional organization form: form_version_id and fields, each field with a key, a type, and a value. When no regional form is pinned, form_version_id is null and fields is an empty array. There is no changes block: the organization is created, not changed.\n\nTypical subscribers: the org history projector, audit, and notifications.","russian":"Публикуется модулем organizations в той же транзакции, которая вставляет строку в app.organizations. object_id — id новой организации. object_version равен 1. initiator_user_id — учётная запись, которая создала организацию.\n\ncore содержит полный снимок организации: название, статус, признак системной организации, регион, адрес, контактную электронную почту, контактный телефон, сайт, заметки и число сотрудников. added_user_ids и removed_user_ids отсутствуют. custom содержит включённые поля региональной формы организации: form_version_id и fields, у каждого поля ключ, тип и значение. Когда региональная форма не закреплена, form_version_id равен null, а fields — пустой массив. Блока changes нет: организация создаётся, а не изменяется.\n\nТипичные подписчики: проектор истории организаций, аудит и уведомления."}$organizations_organization_created_desc$::jsonb,
    '0.28.18'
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
    'organizations.organization.updated',
    'organizations.organization',
    'updated',
    'active',
    true,
    false,
    '{"english":"Organization updated","russian":"Организация изменена"}'::jsonb,
    '{"english":"An organization profile was updated.","russian":"Изменён профиль организации."}'::jsonb,
    $organizations_organization_updated_desc${"english":"Published by the organizations module in the same transaction that updates the profile of an organization: organization name, region, address, contact email, contact phone, website, notes, or regional form fields. A change of org_status is published as organizations.organization.status_changed. A change of staff is published as organizations.organization.staff_added or organizations.organization.staff_removed. object_id is the organization id. object_version is app.organizations.object_version after this update. initiator_user_id is the account that saved the organization.\n\ncore carries the full organization snapshot: organization name, status, system flag, region, address, contact email, contact phone, website, notes, and staff count. added_user_ids and removed_user_ids are absent. custom carries the enabled fields of the regional organization form: form_version_id and fields, each field with a key, a type, and a value. When no regional form is pinned, form_version_id is null and fields is an empty array. changes carries {from, to} pairs for the core and custom attributes that differ. An update that changes nothing is not published.\n\nTypical subscribers: the org history projector, audit, and notifications.","russian":"Публикуется модулем organizations в той же транзакции, которая обновляет профиль организации: название, регион, адрес, контактную электронную почту, контактный телефон, сайт, заметки или поля региональной формы. Изменение org_status публикуется как organizations.organization.status_changed. Изменение состава сотрудников публикуется как organizations.organization.staff_added или organizations.organization.staff_removed. object_id — id организации. object_version — значение app.organizations.object_version после этого обновления. initiator_user_id — учётная запись, которая сохранила организацию.\n\ncore содержит полный снимок организации: название, статус, признак системной организации, регион, адрес, контактную электронную почту, контактный телефон, сайт, заметки и число сотрудников. added_user_ids и removed_user_ids отсутствуют. custom содержит включённые поля региональной формы организации: form_version_id и fields, у каждого поля ключ, тип и значение. Когда региональная форма не закреплена, form_version_id равен null, а fields — пустой массив. changes содержит пары {from, to} для атрибутов core и custom, которые отличаются. Обновление без отличий не публикуется.\n\nТипичные подписчики: проектор истории организаций, аудит и уведомления."}$organizations_organization_updated_desc$::jsonb,
    '0.28.18'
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
    'organizations.organization.status_changed',
    'organizations.organization',
    'status_changed',
    'active',
    true,
    false,
    '{"english":"Organization status changed","russian":"Статус организации изменён"}'::jsonb,
    '{"english":"The status of an organization was changed.","russian":"Изменён статус организации."}'::jsonb,
    $organizations_organization_status_changed_desc${"english":"Published by the organizations module in the same transaction that changes org_status. object_id is the organization id. object_version is app.organizations.object_version after this change. initiator_user_id is the account that changed the status.\n\ncore carries the full organization snapshot: organization name, status, system flag, region, address, contact email, contact phone, website, notes, and staff count. added_user_ids and removed_user_ids are absent. custom carries the enabled fields of the regional organization form: form_version_id and fields, each field with a key, a type, and a value. When no regional form is pinned, form_version_id is null and fields is an empty array. changes carries {from, to} pairs for the core and custom attributes that differ, including org_status.\n\nTypical subscribers: the org history projector, audit, and notifications.","russian":"Публикуется модулем organizations в той же транзакции, которая меняет org_status. object_id — id организации. object_version — значение app.organizations.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила статус.\n\ncore содержит полный снимок организации: название, статус, признак системной организации, регион, адрес, контактную электронную почту, контактный телефон, сайт, заметки и число сотрудников. added_user_ids и removed_user_ids отсутствуют. custom содержит включённые поля региональной формы организации: form_version_id и fields, у каждого поля ключ, тип и значение. Когда региональная форма не закреплена, form_version_id равен null, а fields — пустой массив. changes содержит пары {from, to} для атрибутов core и custom, которые отличаются, включая org_status.\n\nТипичные подписчики: проектор истории организаций, аудит и уведомления."}$organizations_organization_status_changed_desc$::jsonb,
    '0.28.18'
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
    'organizations.organization.staff_added',
    'organizations.organization',
    'staff_added',
    'active',
    false,
    false,
    '{"english":"Organization staff added","russian":"В организацию добавлены сотрудники"}'::jsonb,
    '{"english":"One or more users were added to an organization.","russian":"В организацию добавлен один или несколько пользователей."}'::jsonb,
    $organizations_organization_staff_added_desc${"english":"Published by the organizations module in the same transaction that adds one or more staff members to an organization in app.organization_staff. object_id is the organization id. object_version is app.organizations.object_version after this change. initiator_user_id is the account that added the staff.\n\ncore carries the full organization snapshot: organization name, status, system flag, region, address, contact email, contact phone, website, notes, and staff count. core also carries added_user_ids, the user ids added by this event. staff_count is the number of staff rows after the additions. removed_user_ids is absent. custom carries the enabled fields of the regional organization form: form_version_id and fields, each field with a key, a type, and a value. When no regional form is pinned, form_version_id is null and fields is an empty array. There is no changes block.\n\nTypical subscribers: the org history projector, audit, and notifications.","russian":"Публикуется модулем organizations в той же транзакции, которая добавляет одного или нескольких сотрудников в организацию в app.organization_staff. object_id — id организации. object_version — значение app.organizations.object_version после этого изменения. initiator_user_id — учётная запись, которая добавила сотрудников.\n\ncore содержит полный снимок организации: название, статус, признак системной организации, регион, адрес, контактную электронную почту, контактный телефон, сайт, заметки и число сотрудников. core также содержит added_user_ids — идентификаторы пользователей, добавленных этим событием. staff_count — число строк сотрудников после добавления. removed_user_ids отсутствует. custom содержит включённые поля региональной формы организации: form_version_id и fields, у каждого поля ключ, тип и значение. Когда региональная форма не закреплена, form_version_id равен null, а fields — пустой массив. Блока changes нет.\n\nТипичные подписчики: проектор истории организаций, аудит и уведомления."}$organizations_organization_staff_added_desc$::jsonb,
    '0.28.18'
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
    'organizations.organization.staff_removed',
    'organizations.organization',
    'staff_removed',
    'active',
    false,
    false,
    '{"english":"Organization staff removed","russian":"Из организации удалены сотрудники"}'::jsonb,
    '{"english":"One or more users were removed from an organization.","russian":"Из организации удалён один или несколько пользователей."}'::jsonb,
    $organizations_organization_staff_removed_desc${"english":"Published by the organizations module in the same transaction that removes one or more staff members from an organization in app.organization_staff. object_id is the organization id. object_version is app.organizations.object_version after this change. initiator_user_id is the account that removed the staff.\n\ncore carries the full organization snapshot: organization name, status, system flag, region, address, contact email, contact phone, website, notes, and staff count. core also carries removed_user_ids, the user ids removed by this event. staff_count is the number of staff rows after the removals. added_user_ids is absent. custom carries the enabled fields of the regional organization form: form_version_id and fields, each field with a key, a type, and a value. When no regional form is pinned, form_version_id is null and fields is an empty array. There is no changes block.\n\nTypical subscribers: the org history projector, audit, and notifications.","russian":"Публикуется модулем organizations в той же транзакции, которая удаляет одного или нескольких сотрудников из организации в app.organization_staff. object_id — id организации. object_version — значение app.organizations.object_version после этого изменения. initiator_user_id — учётная запись, которая удалила сотрудников.\n\ncore содержит полный снимок организации: название, статус, признак системной организации, регион, адрес, контактную электронную почту, контактный телефон, сайт, заметки и число сотрудников. core также содержит removed_user_ids — идентификаторы пользователей, удалённых этим событием. staff_count — число строк сотрудников после удаления. added_user_ids отсутствует. custom содержит включённые поля региональной формы организации: form_version_id и fields, у каждого поля ключ, тип и значение. Когда региональная форма не закреплена, form_version_id равен null, а fields — пустой массив. Блока changes нет.\n\nТипичные подписчики: проектор истории организаций, аудит и уведомления."}$organizations_organization_staff_removed_desc$::jsonb,
    '0.28.18'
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
    'organizations.organization.deleted',
    'organizations.organization',
    'deleted',
    'active',
    false,
    true,
    '{"english":"Organization deleted","russian":"Организация удалена"}'::jsonb,
    '{"english":"An organization was deleted.","russian":"Организация удалена."}'::jsonb,
    $organizations_organization_deleted_desc${"english":"Published by the organizations module in the same transaction that deletes an organization from app.organizations. object_id is the deleted organization id. object_version is the previous object_version of the organization plus 1. initiator_user_id is the account that deleted the organization.\n\ncore carries the final snapshot of the organization right before deletion: organization name, status, system flag, region, address, contact email, contact phone, website, notes, and staff count. added_user_ids and removed_user_ids are absent. custom is null and changes is null. Each surviving member is reported with users.user.organization_changed or users.bot.organization_changed, and organization_id changes to null.\n\nTypical subscribers: the org history projector, audit, and notifications.","russian":"Публикуется модулем organizations в той же транзакции, которая удаляет организацию из app.organizations. object_id — id удалённой организации. object_version — предыдущий object_version организации плюс 1. initiator_user_id — учётная запись, которая удалила организацию.\n\ncore содержит финальный снимок организации непосредственно перед удалением: название, статус, признак системной организации, регион, адрес, контактную электронную почту, контактный телефон, сайт, заметки и число сотрудников. added_user_ids и removed_user_ids отсутствуют. custom равен null и changes равен null. Каждый оставшийся участник сообщается событием users.user.organization_changed или users.bot.organization_changed, и organization_id меняется на null.\n\nТипичные подписчики: проектор истории организаций, аудит и уведомления."}$organizations_organization_deleted_desc$::jsonb,
    '0.28.18'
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

-- Org history. Statements match db/init/05_tables.sql and db/init/06_indexes.sql.
-- id is the domain event id so redelivery is idempotent. No foreign key to
-- app.groups, app.organizations, or app.users, so history survives deletion.
CREATE TABLE IF NOT EXISTS app.org_history_events (
    id                  UUID PRIMARY KEY,
    event_type          VARCHAR(120) NOT NULL,
    operation           VARCHAR(16) NOT NULL,
    entity_type         VARCHAR(32) NOT NULL,
    entity_id           UUID NOT NULL,
    entity_name         VARCHAR(255),
    entity_display_name VARCHAR(255),
    occurred_at         TIMESTAMPTZ NOT NULL DEFAULT now(),
    actor_user_id       UUID NOT NULL DEFAULT '00000000-0000-0000-0000-00000000dead'
                        REFERENCES app.users(user_id) ON DELETE SET DEFAULT,
    object_version      BIGINT NOT NULL DEFAULT 1,
    chain_id            UUID NOT NULL,
    cause_event_id      UUID,
    chain_depth         INTEGER NOT NULL DEFAULT 0,
    trace_id            VARCHAR(64),
    changes             JSONB NOT NULL DEFAULT '{}'::jsonb,
    meta                JSONB NOT NULL DEFAULT '{}'::jsonb,
    CONSTRAINT chk_org_history_event_type_not_blank CHECK (btrim(event_type) <> ''),
    CONSTRAINT chk_org_history_operation CHECK (operation IN ('create', 'update', 'delete')),
    CONSTRAINT chk_org_history_entity_type CHECK (entity_type IN ('group', 'organization', 'user', 'bot')),
    CONSTRAINT chk_org_history_object_version_positive CHECK (object_version >= 1),
    CONSTRAINT chk_org_history_chain_depth_non_negative CHECK (chain_depth >= 0),
    CONSTRAINT chk_org_history_changes_object CHECK (jsonb_typeof(changes) = 'object'),
    CONSTRAINT chk_org_history_meta_object CHECK (jsonb_typeof(meta) = 'object')
);

-- Replace a check that does not yet allow user and bot.
-- A table created above already allows both, so this leaves that
-- constraint in place and keeps pg_dump --schema-only constraint order.
DO $$
DECLARE
    def text;
BEGIN
    SELECT pg_get_constraintdef(oid) INTO def
    FROM pg_constraint
    WHERE conname = 'chk_org_history_entity_type'
      AND conrelid = 'app.org_history_events'::regclass;

    IF def IS NOT NULL
       AND position('user' IN def) > 0
       AND position('bot' IN def) > 0 THEN
        RETURN;
    END IF;

    ALTER TABLE app.org_history_events
        DROP CONSTRAINT IF EXISTS chk_org_history_entity_type;
    ALTER TABLE app.org_history_events
        ADD CONSTRAINT chk_org_history_entity_type
        CHECK (entity_type IN ('group', 'organization', 'user', 'bot'));
END $$;

COMMENT ON TABLE app.org_history_events IS 'Immutable org history stream projected from event:groups, event:organizations, and event:users (and future org domains). One row per domain event (id = event_id); no foreign key to app.groups, app.organizations, or app.users so history survives deletion.';
COMMENT ON COLUMN app.org_history_events.id IS 'Domain event id (event_id from the event-bus envelope). Primary key for idempotent projection.';
COMMENT ON COLUMN app.org_history_events.event_type IS 'Full domain event type from app.event_types (for example groups.group.updated or groups.group.deleted).';
COMMENT ON COLUMN app.org_history_events.operation IS 'Coarse operation category: create, update, or delete.';
COMMENT ON COLUMN app.org_history_events.entity_type IS 'Org entity kind this row is about: group, organization, user, or bot.';
COMMENT ON COLUMN app.org_history_events.entity_id IS 'UUID of the org entity (object_id from the event envelope). Stored without a foreign key to app.groups, app.organizations, or app.users so history survives deletion.';
COMMENT ON COLUMN app.org_history_events.entity_name IS 'System name snapshotted at event time. Later renames do not rewrite this value.';
COMMENT ON COLUMN app.org_history_events.entity_display_name IS 'Display name snapshotted at event time. Later renames do not rewrite this value.';
COMMENT ON COLUMN app.org_history_events.occurred_at IS 'Timestamp when the domain event occurred.';
COMMENT ON COLUMN app.org_history_events.actor_user_id IS 'Account that initiated the event. Re-pointed to Deleted User (00000000-0000-0000-0000-00000000dead) when that account is hard-deleted; that re-point is the only update the immutability trigger allows.';
COMMENT ON COLUMN app.org_history_events.object_version IS 'State revision of the org entity after the event (for deletion events, the previous object_version plus 1).';
COMMENT ON COLUMN app.org_history_events.chain_id IS 'Reaction chain this event belongs to. The first event uses its own event id; a reaction copies chain_id from the cause.';
COMMENT ON COLUMN app.org_history_events.cause_event_id IS 'Event id of the event this one reacts to. NULL on the first event of a chain.';
COMMENT ON COLUMN app.org_history_events.chain_depth IS 'Zero for the first event of a chain. A reaction stores the cause chain_depth plus one.';
COMMENT ON COLUMN app.org_history_events.trace_id IS 'W3C trace id of the technical operation that published the event. A later reaction starts a new trace id.';
COMMENT ON COLUMN app.org_history_events.changes IS 'Attribute changes ({from, to} pairs) projected from payload.changes. Empty object when the event carries no changes block.';
COMMENT ON COLUMN app.org_history_events.meta IS 'Additional projector metadata that is not part of the domain payload.';

CREATE OR REPLACE FUNCTION app.tgr_org_history_events_immutable()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF OLD.actor_user_id IS DISTINCT FROM NEW.actor_user_id
       AND NEW.actor_user_id = '00000000-0000-0000-0000-00000000dead'::uuid
       AND NEW.id IS NOT DISTINCT FROM OLD.id
       AND NEW.event_type IS NOT DISTINCT FROM OLD.event_type
       AND NEW.operation IS NOT DISTINCT FROM OLD.operation
       AND NEW.entity_type IS NOT DISTINCT FROM OLD.entity_type
       AND NEW.entity_id IS NOT DISTINCT FROM OLD.entity_id
       AND NEW.entity_name IS NOT DISTINCT FROM OLD.entity_name
       AND NEW.entity_display_name IS NOT DISTINCT FROM OLD.entity_display_name
       AND NEW.occurred_at IS NOT DISTINCT FROM OLD.occurred_at
       AND NEW.object_version IS NOT DISTINCT FROM OLD.object_version
       AND NEW.chain_id IS NOT DISTINCT FROM OLD.chain_id
       AND NEW.cause_event_id IS NOT DISTINCT FROM OLD.cause_event_id
       AND NEW.chain_depth IS NOT DISTINCT FROM OLD.chain_depth
       AND NEW.trace_id IS NOT DISTINCT FROM OLD.trace_id
       AND NEW.changes IS NOT DISTINCT FROM OLD.changes
       AND NEW.meta IS NOT DISTINCT FROM OLD.meta
    THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'org_history_events rows are immutable'
        USING ERRCODE = '23514';
END;
$$;

DROP TRIGGER IF EXISTS tgr_org_history_events_immutable ON app.org_history_events;

CREATE TRIGGER tgr_org_history_events_immutable
BEFORE UPDATE ON app.org_history_events
FOR EACH ROW EXECUTE FUNCTION app.tgr_org_history_events_immutable();

-- org_history_events
CREATE INDEX IF NOT EXISTS idx_org_history_entity
    ON app.org_history_events USING btree (entity_type, entity_id, occurred_at DESC, id DESC);

CREATE INDEX IF NOT EXISTS idx_org_history_type_occurred
    ON app.org_history_events USING btree (entity_type, occurred_at DESC, id DESC);

CREATE INDEX IF NOT EXISTS idx_org_history_occurred
    ON app.org_history_events USING btree (occurred_at DESC);

CREATE INDEX IF NOT EXISTS idx_org_history_chain
    ON app.org_history_events USING btree (chain_id, occurred_at DESC);

-- Bot organization membership stays derived. A cascade DELETE is allowed once
-- the parent organization row is already gone. Direct bot membership edits stay
-- rejected. Function body and COMMENT ON FUNCTION match db/init/05_tables.sql.

-- BEFORE INSERT/UPDATE/DELETE: reject direct bot edits unless bot-sync, and
-- permit a cascade DELETE when the parent organization no longer exists. Lock
-- system accounts and the staff hierarchy root to the system organization.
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

  IF TG_OP = 'DELETE' THEN
    RETURN OLD;
  END IF;
  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_organization_staff_guard() IS
  'BEFORE INSERT OR UPDATE OR DELETE on app.organization_staff. Ignores writes under app.org_staff_bot_sync. Rejects direct bot membership edits. Permits a cascade DELETE of a bot membership when the parent organization no longer exists. System accounts and the standard staff hierarchy root may belong only to the system organization (non-system row delete allowed for legacy cleanup).';

-- Group history RBAC. Fresh installs get the same key and grants from
-- db/init/09_authorization.sql. Re-running this block keeps an upgraded
-- database on that same end state.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminOrg:groups:history:read:all', 'adminOrg', 'Read group change history across all groups')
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
        RAISE EXCEPTION 'Org group history permission grant failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminOrg:groups:history:read:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN (
        'sysadmins',
        'role.adminOrg.admin',
        'role.adminOrg.auditor',
        'role.adminOrg.editor'
    )
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE g.group_name IN (
        'sysadmins',
        'role.adminOrg.admin',
        'role.adminOrg.auditor',
        'role.adminOrg.editor'
    )
      AND gp.permission_key = 'adminOrg:groups:history:read:all';

    IF granted_count <> 4 THEN
        RAISE EXCEPTION 'Org group history permission grant failed: a required system group is missing.';
    END IF;
END $$;

-- Organization history RBAC. Fresh installs get the same key and grants from
-- db/init/09_authorization.sql. Re-running this block keeps an upgraded
-- database on that same end state.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminOrg:organizations:history:read:all', 'adminOrg', 'Read organization change history across all organizations')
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
        RAISE EXCEPTION 'Org organization history permission grant failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminOrg:organizations:history:read:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN (
        'sysadmins',
        'role.adminOrg.admin',
        'role.adminOrg.auditor',
        'role.adminOrg.editor'
    )
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE g.group_name IN (
        'sysadmins',
        'role.adminOrg.admin',
        'role.adminOrg.auditor',
        'role.adminOrg.editor'
    )
      AND gp.permission_key = 'adminOrg:organizations:history:read:all';

    IF granted_count <> 4 THEN
        RAISE EXCEPTION 'Org organization history permission grant failed: a required system group is missing.';
    END IF;
END $$;

-- Drop org history export permissions. Delete grants first. A fresh install
-- never inserts these keys; a database that already has them loses them here.
DELETE FROM app.group_permissions
WHERE permission_key IN (
    'adminOrg:groups:history:export:all',
    'adminOrg:organizations:history:export:all'
);

DELETE FROM app.permissions
WHERE permission_key IN (
    'adminOrg:groups:history:export:all',
    'adminOrg:organizations:history:export:all'
);

-- User history RBAC. Fresh installs get the same key and grants from
-- db/init/09_authorization.sql. Re-running this block keeps an upgraded
-- database on that same end state.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminOrg:users:history:read:all', 'adminOrg', 'Read user change history across all users')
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
        RAISE EXCEPTION 'Org user history permission grant failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminOrg:users:history:read:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN (
        'sysadmins',
        'role.adminOrg.admin',
        'role.adminOrg.auditor',
        'role.adminOrg.editor'
    )
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE g.group_name IN (
        'sysadmins',
        'role.adminOrg.admin',
        'role.adminOrg.auditor',
        'role.adminOrg.editor'
    )
      AND gp.permission_key = 'adminOrg:users:history:read:all';

    IF granted_count <> 4 THEN
        RAISE EXCEPTION 'Org user history permission grant failed: a required system group is missing.';
    END IF;
END $$;

-- Bot history RBAC. Fresh installs get the same key and grants from
-- db/init/09_authorization.sql. Re-running this block keeps an upgraded
-- database on that same end state.
INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('adminOrg:bots:history:read:all', 'adminOrg', 'Read bot change history across all bots')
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
        RAISE EXCEPTION 'Org bot history permission grant failed: admin user is missing.';
    END IF;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, 'adminOrg:bots:history:read:all', sys_user_id
    FROM app.groups g
    WHERE g.group_name IN (
        'sysadmins',
        'role.adminOrg.admin',
        'role.adminOrg.auditor',
        'role.adminOrg.editor'
    )
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions gp
    JOIN app.groups g ON g.group_id = gp.group_id
    WHERE g.group_name IN (
        'sysadmins',
        'role.adminOrg.admin',
        'role.adminOrg.auditor',
        'role.adminOrg.editor'
    )
      AND gp.permission_key = 'adminOrg:bots:history:read:all';

    IF granted_count <> 4 THEN
        RAISE EXCEPTION 'Org bot history permission grant failed: a required system group is missing.';
    END IF;
END $$;

-- Process procedure catalog.
-- created_at stays at the first insert: conflict updates do not touch it.
-- Generated by db/procedures/generate_procedures_sql.py. Do not edit by hand.
INSERT INTO app.process_procedure_namespaces (
    namespace_key, kind, name, description, is_system
) VALUES
(
    'work',
    'module',
    $pp_ns_work_name${"english": "Work", "russian": "Работа"}$pp_ns_work_name$::jsonb,
    NULL,
    true
),
(
    'catalog',
    'module',
    $pp_ns_catalog_name${"english": "Catalog", "russian": "Каталог"}$pp_ns_catalog_name$::jsonb,
    NULL,
    true
),
(
    'http',
    'connector',
    $pp_ns_http_name${"english": "HTTP / Webhook", "russian": "HTTP / Вебхук"}$pp_ns_http_name$::jsonb,
    NULL,
    true
),
(
    'users',
    'module',
    $pp_ns_users_name${"english": "Users", "russian": "Пользователи"}$pp_ns_users_name$::jsonb,
    NULL,
    true
),
(
    'groups',
    'module',
    $pp_ns_groups_name${"english": "Groups", "russian": "Группы"}$pp_ns_groups_name$::jsonb,
    NULL,
    true
),
(
    'organizations',
    'module',
    $pp_ns_organizations_name${"english": "Organizations", "russian": "Организации"}$pp_ns_organizations_name$::jsonb,
    NULL,
    true
)
ON CONFLICT (namespace_key) DO UPDATE SET
    kind = EXCLUDED.kind,
    name = EXCLUDED.name,
    description = EXCLUDED.description,
    is_system = EXCLUDED.is_system;

INSERT INTO app.process_procedure_objects (
    object_key, namespace_key, object_name, name, description, is_system
) VALUES
(
    'work.service_request',
    'work',
    'service_request',
    $pp_obj_work_service_request_name${"english": "Service request", "russian": "Сервисный запрос"}$pp_obj_work_service_request_name$::jsonb,
    NULL,
    true
),
(
    'work.incident',
    'work',
    'incident',
    $pp_obj_work_incident_name${"english": "Incident", "russian": "Инцидент"}$pp_obj_work_incident_name$::jsonb,
    NULL,
    true
),
(
    'work.problem',
    'work',
    'problem',
    $pp_obj_work_problem_name${"english": "Problem", "russian": "Проблема"}$pp_obj_work_problem_name$::jsonb,
    NULL,
    true
),
(
    'work.change',
    'work',
    'change',
    $pp_obj_work_change_name${"english": "Change", "russian": "Изменение"}$pp_obj_work_change_name$::jsonb,
    NULL,
    true
),
(
    'work.manual_task',
    'work',
    'manual_task',
    $pp_obj_work_manual_task_name${"english": "Manual task", "russian": "Ручная задача"}$pp_obj_work_manual_task_name$::jsonb,
    NULL,
    true
),
(
    'work.approval',
    'work',
    'approval',
    $pp_obj_work_approval_name${"english": "Approval", "russian": "Согласование"}$pp_obj_work_approval_name$::jsonb,
    NULL,
    true
),
(
    'work.acceptance',
    'work',
    'acceptance',
    $pp_obj_work_acceptance_name${"english": "Acceptance", "russian": "Приёмка"}$pp_obj_work_acceptance_name$::jsonb,
    NULL,
    true
),
(
    'catalog.service_order',
    'catalog',
    'service_order',
    $pp_obj_catalog_service_order_name${"english": "Service order", "russian": "Заказ услуги"}$pp_obj_catalog_service_order_name$::jsonb,
    NULL,
    true
),
(
    'http.webhook',
    'http',
    'webhook',
    $pp_obj_http_webhook_name${"english": "Webhook endpoint", "russian": "Точка вебхука"}$pp_obj_http_webhook_name$::jsonb,
    NULL,
    true
),
(
    'users.user',
    'users',
    'user',
    $pp_obj_users_user_name${"english": "User", "russian": "Пользователь"}$pp_obj_users_user_name$::jsonb,
    NULL,
    true
),
(
    'users.bot',
    'users',
    'bot',
    $pp_obj_users_bot_name${"english": "Bot", "russian": "Бот"}$pp_obj_users_bot_name$::jsonb,
    NULL,
    true
),
(
    'groups.group',
    'groups',
    'group',
    $pp_obj_groups_group_name${"english": "Group", "russian": "Группа"}$pp_obj_groups_group_name$::jsonb,
    NULL,
    true
),
(
    'organizations.organization',
    'organizations',
    'organization',
    $pp_obj_organizations_organization_name${"english": "Organization", "russian": "Организация"}$pp_obj_organizations_organization_name$::jsonb,
    NULL,
    true
)
ON CONFLICT (object_key) DO UPDATE SET
    namespace_key = EXCLUDED.namespace_key,
    object_name = EXCLUDED.object_name,
    name = EXCLUDED.name,
    description = EXCLUDED.description,
    is_system = EXCLUDED.is_system;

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
),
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
$pp_work_incident_create_output$::jsonb,
    true
),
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
  }
]
$pp_work_incident_update_output$::jsonb,
    true
),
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
),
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
$pp_work_problem_create_output$::jsonb,
    true
),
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
  }
]
$pp_work_problem_update_output$::jsonb,
    true
),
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
),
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
$pp_work_change_create_output$::jsonb,
    true
),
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
  }
]
$pp_work_change_update_output$::jsonb,
    true
),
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
),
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
  },
  {
    "key": "started_at",
    "type": "date-time",
    "label": {
      "english": "Started at",
      "russian": "Время начала"
    },
    "description": {
      "english": "When the approval actually started.",
      "russian": "Когда согласование фактически началось."
    },
    "example": "2026-10-20T11:15:00Z"
  }
]
$pp_work_approval_create_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440015',
    'work.approval.update',
    'work.approval',
    'update',
    'manual',
    'json',
    1,
    $pp_work_approval_update_name${"english": "Update", "russian": "Обновить"}$pp_work_approval_update_name$::jsonb,
    $pp_work_approval_update_description${"english": "Updates the approval identified by target_id from the process context. Optional inputs set the assignee, the description, and the lifecycle status. Writes the approval id and the status after the update.", "russian": "Обновляет согласование, id которого (target_id) берётся из контекста процесса. Необязательные входы задают исполнителя, описание и статус жизненного цикла. Записывает id согласования и статус после обновления."}$pp_work_approval_update_description$::jsonb,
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
  }
]
$pp_work_approval_update_output$::jsonb,
    true
),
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
),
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
),
(
    '990e8400-e29b-41d4-a716-446655440019',
    'catalog.service_order.update',
    'catalog.service_order',
    'update',
    'system',
    'json',
    1,
    $pp_catalog_service_order_update_name${"english": "Update", "russian": "Обновить"}$pp_catalog_service_order_update_name$::jsonb,
    $pp_catalog_service_order_update_description${"english": "Updates the catalog service order identified by target_id from the process context. Optional inputs set the title, the description, urgency, and impact. Writes the order id.", "russian": "Обновляет заказ услуги, id которого (target_id) берётся из контекста процесса. Необязательные входы задают заголовок, описание, срочность и влияние. Записывает id заказа."}$pp_catalog_service_order_update_description$::jsonb,
    $pp_catalog_service_order_update_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target service order ID",
      "russian": "ID целевого заказа услуги"
    },
    "description": {
      "english": "UUID of the service order to update (from process context).",
      "russian": "UUID обновляемого заказа услуги (из контекста процесса)."
    }
  },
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
      "english": "Updated title of the service order.",
      "russian": "Обновлённый заголовок заказа услуги."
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
      "english": "Updated description of the service order.",
      "russian": "Обновлённое описание заказа услуги."
    }
  },
  {
    "key": "urgency",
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
      "english": "Urgency",
      "russian": "Срочность"
    },
    "description": {
      "english": "Updated urgency level.",
      "russian": "Обновлённый уровень срочности."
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
      "english": "Updated impact level.",
      "russian": "Обновлённый уровень влияния."
    }
  }
]
$pp_catalog_service_order_update_input$::jsonb,
    $pp_catalog_service_order_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Service order ID",
      "russian": "ID заказа услуги"
    },
    "description": {
      "english": "UUID of the updated service order.",
      "russian": "UUID обновлённого заказа услуги."
    },
    "example": "<uuid>"
  }
]
$pp_catalog_service_order_update_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440020',
    'catalog.service_order.delete',
    'catalog.service_order',
    'delete',
    'system',
    'json',
    1,
    $pp_catalog_service_order_delete_name${"english": "Delete", "russian": "Удалить"}$pp_catalog_service_order_delete_name$::jsonb,
    $pp_catalog_service_order_delete_description${"english": "Deletes the catalog service order identified by target_id from the process context. Writes the id of the deleted order.", "russian": "Удаляет заказ услуги, id которого (target_id) берётся из контекста процесса. Записывает id удалённого заказа."}$pp_catalog_service_order_delete_description$::jsonb,
    $pp_catalog_service_order_delete_input$
[
  {
    "key": "target_id",
    "type": "uuid",
    "required": true,
    "source": "context_only",
    "label": {
      "english": "Target service order ID",
      "russian": "ID целевого заказа услуги"
    },
    "description": {
      "english": "UUID of the service order to delete (from process context).",
      "russian": "UUID удаляемого заказа услуги (из контекста процесса)."
    }
  }
]
$pp_catalog_service_order_delete_input$::jsonb,
    $pp_catalog_service_order_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted service order ID",
      "russian": "ID удалённого заказа услуги"
    },
    "description": {
      "english": "UUID of the deleted service order.",
      "russian": "UUID удалённого заказа услуги."
    },
    "example": "<uuid>"
  }
]
$pp_catalog_service_order_delete_output$::jsonb,
    true
),
(
    'aa0e8400-e29b-41d4-a716-446655440001',
    'http.webhook.post',
    'http.webhook',
    'post',
    'external',
    'json',
    1,
    $pp_http_webhook_post_name${"english": "POST request", "russian": "POST-запрос"}$pp_http_webhook_post_name$::jsonb,
    $pp_http_webhook_post_description${"english": "Sends an HTTP POST request to an external webhook URL with an optional payload, Authorization header, and timeout. Writes the HTTP status code, the response body, and the round-trip duration.", "russian": "Отправляет HTTP POST-запрос на внешний URL вебхука с необязательными телом, заголовком Authorization и таймаутом. Записывает HTTP-код ответа, тело ответа и длительность запроса."}$pp_http_webhook_post_description$::jsonb,
    $pp_http_webhook_post_input$
[
  {
    "key": "url",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Endpoint URL",
      "russian": "URL вебхука"
    },
    "description": {
      "english": "Target HTTPS/HTTP URL of the external webhook endpoint.",
      "russian": "Целевой HTTPS/HTTP адрес внешней точки вебхука."
    }
  },
  {
    "key": "payload",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Request payload",
      "russian": "Тело запроса"
    },
    "description": {
      "english": "JSON body or value sent in the POST request.",
      "russian": "JSON-тело или значение, отправляемое в POST-запросе."
    }
  },
  {
    "key": "auth_header",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Authorization header",
      "russian": "Заголовок авторизации"
    },
    "description": {
      "english": "Optional Authorization header value or bearer token reference.",
      "russian": "Необязательное значение заголовка Authorization или ссылка на токен."
    }
  },
  {
    "key": "timeout_seconds",
    "type": "string",
    "required": false,
    "source": "literal_only",
    "label": {
      "english": "Timeout (seconds)",
      "russian": "Таймаут (секунды)"
    },
    "description": {
      "english": "Request timeout in seconds (default 30).",
      "russian": "Таймаут ожидания ответа в секундах (по умолчанию 30)."
    }
  }
]
$pp_http_webhook_post_input$::jsonb,
    $pp_http_webhook_post_output$
[
  {
    "key": "status_code",
    "type": "string",
    "label": {
      "english": "HTTP status code",
      "russian": "HTTP-код ответа"
    },
    "description": {
      "english": "Numeric HTTP response status code returned by the endpoint.",
      "russian": "Числовой код ответа HTTP, возвращённый внешней системой."
    },
    "example": "200"
  },
  {
    "key": "response_body",
    "type": "string",
    "label": {
      "english": "Response body",
      "russian": "Тело ответа"
    },
    "description": {
      "english": "Response body returned by the webhook endpoint.",
      "russian": "Тело ответа, возвращённое точкой вебхука."
    },
    "example": "{\"status\":\"ok\"}"
  },
  {
    "key": "duration_ms",
    "type": "string",
    "label": {
      "english": "Duration (ms)",
      "russian": "Длительность (мс)"
    },
    "description": {
      "english": "Round-trip request duration in milliseconds.",
      "russian": "Время выполнения запроса в миллисекундах."
    },
    "example": "145"
  }
]
$pp_http_webhook_post_output$::jsonb,
    true
),
(
    'aa0e8400-e29b-41d4-a716-446655440002',
    'http.webhook.get',
    'http.webhook',
    'get',
    'external',
    'json',
    1,
    $pp_http_webhook_get_name${"english": "GET request", "russian": "GET-запрос"}$pp_http_webhook_get_name$::jsonb,
    $pp_http_webhook_get_description${"english": "Sends an HTTP GET request to an external webhook URL with an optional Authorization header and timeout. Writes the HTTP status code, the response body, and the round-trip duration.", "russian": "Отправляет HTTP GET-запрос на внешний URL вебхука с необязательными заголовком Authorization и таймаутом. Записывает HTTP-код ответа, тело ответа и длительность запроса."}$pp_http_webhook_get_description$::jsonb,
    $pp_http_webhook_get_input$
[
  {
    "key": "url",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Endpoint URL",
      "russian": "URL вебхука"
    },
    "description": {
      "english": "Target HTTPS/HTTP URL of the external webhook endpoint.",
      "russian": "Целевой HTTPS/HTTP адрес внешней точки вебхука."
    }
  },
  {
    "key": "auth_header",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Authorization header",
      "russian": "Заголовок авторизации"
    },
    "description": {
      "english": "Optional Authorization header value or bearer token reference.",
      "russian": "Необязательное значение заголовка Authorization или ссылка на токен."
    }
  },
  {
    "key": "timeout_seconds",
    "type": "string",
    "required": false,
    "source": "literal_only",
    "label": {
      "english": "Timeout (seconds)",
      "russian": "Таймаут (секунды)"
    },
    "description": {
      "english": "Request timeout in seconds (default 30).",
      "russian": "Таймаут ожидания ответа в секундах (по умолчанию 30)."
    }
  }
]
$pp_http_webhook_get_input$::jsonb,
    $pp_http_webhook_get_output$
[
  {
    "key": "status_code",
    "type": "string",
    "label": {
      "english": "HTTP status code",
      "russian": "HTTP-код ответа"
    },
    "description": {
      "english": "Numeric HTTP response status code returned by the endpoint.",
      "russian": "Числовой код ответа HTTP, возвращённый внешней системой."
    },
    "example": "200"
  },
  {
    "key": "response_body",
    "type": "string",
    "label": {
      "english": "Response body",
      "russian": "Тело ответа"
    },
    "description": {
      "english": "Response body returned by the webhook endpoint.",
      "russian": "Тело ответа, возвращённое точкой вебхука."
    },
    "example": "{\"status\":\"ok\"}"
  },
  {
    "key": "duration_ms",
    "type": "string",
    "label": {
      "english": "Duration (ms)",
      "russian": "Длительность (мс)"
    },
    "description": {
      "english": "Round-trip request duration in milliseconds.",
      "russian": "Время выполнения запроса в миллисекундах."
    },
    "example": "145"
  }
]
$pp_http_webhook_get_output$::jsonb,
    true
),
(
    'aa0e8400-e29b-41d4-a716-446655440003',
    'http.webhook.put',
    'http.webhook',
    'put',
    'external',
    'json',
    1,
    $pp_http_webhook_put_name${"english": "PUT request", "russian": "PUT-запрос"}$pp_http_webhook_put_name$::jsonb,
    $pp_http_webhook_put_description${"english": "Sends an HTTP PUT request to an external webhook URL with an optional payload, Authorization header, and timeout. Writes the HTTP status code, the response body, and the round-trip duration.", "russian": "Отправляет HTTP PUT-запрос на внешний URL вебхука с необязательными телом, заголовком Authorization и таймаутом. Записывает HTTP-код ответа, тело ответа и длительность запроса."}$pp_http_webhook_put_description$::jsonb,
    $pp_http_webhook_put_input$
[
  {
    "key": "url",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Endpoint URL",
      "russian": "URL вебхука"
    },
    "description": {
      "english": "Target HTTPS/HTTP URL of the external webhook endpoint.",
      "russian": "Целевой HTTPS/HTTP адрес внешней точки вебхука."
    }
  },
  {
    "key": "payload",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Request payload",
      "russian": "Тело запроса"
    },
    "description": {
      "english": "JSON body or value sent in the PUT request.",
      "russian": "JSON-тело или значение, отправляемое в PUT-запросе."
    }
  },
  {
    "key": "auth_header",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Authorization header",
      "russian": "Заголовок авторизации"
    },
    "description": {
      "english": "Optional Authorization header value or bearer token reference.",
      "russian": "Необязательное значение заголовка Authorization или ссылка на токен."
    }
  },
  {
    "key": "timeout_seconds",
    "type": "string",
    "required": false,
    "source": "literal_only",
    "label": {
      "english": "Timeout (seconds)",
      "russian": "Таймаут (секунды)"
    },
    "description": {
      "english": "Request timeout in seconds (default 30).",
      "russian": "Таймаут ожидания ответа в секундах (по умолчанию 30)."
    }
  }
]
$pp_http_webhook_put_input$::jsonb,
    $pp_http_webhook_put_output$
[
  {
    "key": "status_code",
    "type": "string",
    "label": {
      "english": "HTTP status code",
      "russian": "HTTP-код ответа"
    },
    "description": {
      "english": "Numeric HTTP response status code returned by the endpoint.",
      "russian": "Числовой код ответа HTTP, возвращённый внешней системой."
    },
    "example": "200"
  },
  {
    "key": "response_body",
    "type": "string",
    "label": {
      "english": "Response body",
      "russian": "Тело ответа"
    },
    "description": {
      "english": "Response body returned by the webhook endpoint.",
      "russian": "Тело ответа, возвращённое точкой вебхука."
    },
    "example": "{\"status\":\"ok\"}"
  },
  {
    "key": "duration_ms",
    "type": "string",
    "label": {
      "english": "Duration (ms)",
      "russian": "Длительность (мс)"
    },
    "description": {
      "english": "Round-trip request duration in milliseconds.",
      "russian": "Время выполнения запроса в миллисекундах."
    },
    "example": "145"
  }
]
$pp_http_webhook_put_output$::jsonb,
    true
),
(
    'aa0e8400-e29b-41d4-a716-446655440004',
    'http.webhook.patch',
    'http.webhook',
    'patch',
    'external',
    'json',
    1,
    $pp_http_webhook_patch_name${"english": "PATCH request", "russian": "PATCH-запрос"}$pp_http_webhook_patch_name$::jsonb,
    $pp_http_webhook_patch_description${"english": "Sends an HTTP PATCH request to an external webhook URL with an optional payload, Authorization header, and timeout. Writes the HTTP status code, the response body, and the round-trip duration.", "russian": "Отправляет HTTP PATCH-запрос на внешний URL вебхука с необязательными телом, заголовком Authorization и таймаутом. Записывает HTTP-код ответа, тело ответа и длительность запроса."}$pp_http_webhook_patch_description$::jsonb,
    $pp_http_webhook_patch_input$
[
  {
    "key": "url",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Endpoint URL",
      "russian": "URL вебхука"
    },
    "description": {
      "english": "Target HTTPS/HTTP URL of the external webhook endpoint.",
      "russian": "Целевой HTTPS/HTTP адрес внешней точки вебхука."
    }
  },
  {
    "key": "payload",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Request payload",
      "russian": "Тело запроса"
    },
    "description": {
      "english": "JSON body or value sent in the PATCH request.",
      "russian": "JSON-тело или значение, отправляемое в PATCH-запросе."
    }
  },
  {
    "key": "auth_header",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Authorization header",
      "russian": "Заголовок авторизации"
    },
    "description": {
      "english": "Optional Authorization header value or bearer token reference.",
      "russian": "Необязательное значение заголовка Authorization или ссылка на токен."
    }
  },
  {
    "key": "timeout_seconds",
    "type": "string",
    "required": false,
    "source": "literal_only",
    "label": {
      "english": "Timeout (seconds)",
      "russian": "Таймаут (секунды)"
    },
    "description": {
      "english": "Request timeout in seconds (default 30).",
      "russian": "Таймаут ожидания ответа в секундах (по умолчанию 30)."
    }
  }
]
$pp_http_webhook_patch_input$::jsonb,
    $pp_http_webhook_patch_output$
[
  {
    "key": "status_code",
    "type": "string",
    "label": {
      "english": "HTTP status code",
      "russian": "HTTP-код ответа"
    },
    "description": {
      "english": "Numeric HTTP response status code returned by the endpoint.",
      "russian": "Числовой код ответа HTTP, возвращённый внешней системой."
    },
    "example": "200"
  },
  {
    "key": "response_body",
    "type": "string",
    "label": {
      "english": "Response body",
      "russian": "Тело ответа"
    },
    "description": {
      "english": "Response body returned by the webhook endpoint.",
      "russian": "Тело ответа, возвращённое точкой вебхука."
    },
    "example": "{\"status\":\"ok\"}"
  },
  {
    "key": "duration_ms",
    "type": "string",
    "label": {
      "english": "Duration (ms)",
      "russian": "Длительность (мс)"
    },
    "description": {
      "english": "Round-trip request duration in milliseconds.",
      "russian": "Время выполнения запроса в миллисекундах."
    },
    "example": "145"
  }
]
$pp_http_webhook_patch_output$::jsonb,
    true
),
(
    'aa0e8400-e29b-41d4-a716-446655440005',
    'http.webhook.delete',
    'http.webhook',
    'delete',
    'external',
    'json',
    1,
    $pp_http_webhook_delete_name${"english": "DELETE request", "russian": "DELETE-запрос"}$pp_http_webhook_delete_name$::jsonb,
    $pp_http_webhook_delete_description${"english": "Sends an HTTP DELETE request to an external webhook URL with an optional Authorization header and timeout. Writes the HTTP status code, the response body, and the round-trip duration.", "russian": "Отправляет HTTP DELETE-запрос на внешний URL вебхука с необязательными заголовком Authorization и таймаутом. Записывает HTTP-код ответа, тело ответа и длительность запроса."}$pp_http_webhook_delete_description$::jsonb,
    $pp_http_webhook_delete_input$
[
  {
    "key": "url",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Endpoint URL",
      "russian": "URL вебхука"
    },
    "description": {
      "english": "Target HTTPS/HTTP URL of the external webhook endpoint.",
      "russian": "Целевой HTTPS/HTTP адрес внешней точки вебхука."
    }
  },
  {
    "key": "auth_header",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Authorization header",
      "russian": "Заголовок авторизации"
    },
    "description": {
      "english": "Optional Authorization header value or bearer token reference.",
      "russian": "Необязательное значение заголовка Authorization или ссылка на токен."
    }
  },
  {
    "key": "timeout_seconds",
    "type": "string",
    "required": false,
    "source": "literal_only",
    "label": {
      "english": "Timeout (seconds)",
      "russian": "Таймаут (секунды)"
    },
    "description": {
      "english": "Request timeout in seconds (default 30).",
      "russian": "Таймаут ожидания ответа в секундах (по умолчанию 30)."
    }
  }
]
$pp_http_webhook_delete_input$::jsonb,
    $pp_http_webhook_delete_output$
[
  {
    "key": "status_code",
    "type": "string",
    "label": {
      "english": "HTTP status code",
      "russian": "HTTP-код ответа"
    },
    "description": {
      "english": "Numeric HTTP response status code returned by the endpoint.",
      "russian": "Числовой код ответа HTTP, возвращённый внешней системой."
    },
    "example": "200"
  },
  {
    "key": "response_body",
    "type": "string",
    "label": {
      "english": "Response body",
      "russian": "Тело ответа"
    },
    "description": {
      "english": "Response body returned by the webhook endpoint.",
      "russian": "Тело ответа, возвращённое точкой вебхука."
    },
    "example": "{\"status\":\"ok\"}"
  },
  {
    "key": "duration_ms",
    "type": "string",
    "label": {
      "english": "Duration (ms)",
      "russian": "Длительность (мс)"
    },
    "description": {
      "english": "Round-trip request duration in milliseconds.",
      "russian": "Время выполнения запроса в миллисекундах."
    },
    "example": "145"
  }
]
$pp_http_webhook_delete_output$::jsonb,
    true
),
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
),
(
    '990e8400-e29b-41d4-a716-446655440024',
    'users.user.delete',
    'users.user',
    'delete',
    'system',
    'json',
    1,
    $pp_users_user_delete_name${"english": "Delete", "russian": "Удалить"}$pp_users_user_delete_name$::jsonb,
    $pp_users_user_delete_description${"english": "Deletes the user identified by target_id. Optional successor_user_id names the successor account. Writes the id of the deleted user.", "russian": "Удаляет пользователя, id которого задаёт target_id. Необязательный successor_user_id указывает учётную запись-преемника. Записывает id удалённого пользователя."}$pp_users_user_delete_description$::jsonb,
    $pp_users_user_delete_input$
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
      "english": "User id of the account to delete.",
      "russian": "ID удаляемой учётной записи."
    }
  },
  {
    "key": "successor_user_id",
    "type": "user_id",
    "required": false,
    "source": "both",
    "label": {
      "english": "Successor user ID",
      "russian": "ID пользователя-преемника"
    },
    "description": {
      "english": "Optional user id of the successor account.",
      "russian": "Необязательный ID учётной записи-преемника."
    }
  }
]
$pp_users_user_delete_input$::jsonb,
    $pp_users_user_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted user ID",
      "russian": "ID удалённого пользователя"
    },
    "description": {
      "english": "Id of the deleted user.",
      "russian": "ID удалённого пользователя."
    },
    "example": "<uuid>"
  }
]
$pp_users_user_delete_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440025',
    'users.user.add_to_group',
    'users.user',
    'add_to_group',
    'system',
    'json',
    1,
    $pp_users_user_add_to_group_name${"english": "Add to group", "russian": "Добавить в группу"}$pp_users_user_add_to_group_name$::jsonb,
    $pp_users_user_add_to_group_description${"english": "Adds the user identified by target_id to the group identified by group_id. Writes the user id, the group id, and whether the membership was added.", "russian": "Добавляет пользователя, id которого задаёт target_id, в группу, id которой задаёт group_id. Записывает id пользователя, id группы и признак того, что членство добавлено."}$pp_users_user_add_to_group_description$::jsonb,
    $pp_users_user_add_to_group_input$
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
      "english": "User id of the account to add to the group.",
      "russian": "ID учётной записи, которую нужно добавить в группу."
    }
  },
  {
    "key": "group_id",
    "type": "group_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Group ID",
      "russian": "ID группы"
    },
    "description": {
      "english": "Group id.",
      "russian": "ID группы."
    }
  }
]
$pp_users_user_add_to_group_input$::jsonb,
    $pp_users_user_add_to_group_output$
[
  {
    "key": "user_id",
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
    "key": "added",
    "type": "boolean",
    "label": {
      "english": "Added",
      "russian": "Добавлен"
    },
    "description": {
      "english": "Whether the user was added to the group.",
      "russian": "Был ли пользователь добавлен в группу."
    },
    "example": true
  }
]
$pp_users_user_add_to_group_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440026',
    'users.user.remove_from_group',
    'users.user',
    'remove_from_group',
    'system',
    'json',
    1,
    $pp_users_user_remove_from_group_name${"english": "Remove from group", "russian": "Удалить из группы"}$pp_users_user_remove_from_group_name$::jsonb,
    $pp_users_user_remove_from_group_description${"english": "Removes the user identified by target_id from the group identified by group_id. Writes the user id, the group id, and whether the membership was removed.", "russian": "Удаляет пользователя, id которого задаёт target_id, из группы, id которой задаёт group_id. Записывает id пользователя, id группы и признак того, что членство удалено."}$pp_users_user_remove_from_group_description$::jsonb,
    $pp_users_user_remove_from_group_input$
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
      "english": "User id of the account to remove from the group.",
      "russian": "ID учётной записи, которую нужно удалить из группы."
    }
  },
  {
    "key": "group_id",
    "type": "group_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Group ID",
      "russian": "ID группы"
    },
    "description": {
      "english": "Group id.",
      "russian": "ID группы."
    }
  }
]
$pp_users_user_remove_from_group_input$::jsonb,
    $pp_users_user_remove_from_group_output$
[
  {
    "key": "user_id",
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
    "key": "removed",
    "type": "boolean",
    "label": {
      "english": "Removed",
      "russian": "Удалён"
    },
    "description": {
      "english": "Whether the user was removed from the group.",
      "russian": "Был ли пользователь удалён из группы."
    },
    "example": true
  }
]
$pp_users_user_remove_from_group_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440027',
    'users.bot.get',
    'users.bot',
    'get',
    'system',
    'json',
    1,
    $pp_users_bot_get_name${"english": "Get", "russian": "Получить"}$pp_users_bot_get_name$::jsonb,
    $pp_users_bot_get_description${"english": "Looks up a bot by user id (priority 1) or username (priority 2). Writes whether a bot was found, the account and bot profile fields, active API key and webhook metadata, group ids, and custom answers.", "russian": "Ищет бота по id (приоритет 1) или имени пользователя (приоритет 2). Записывает, найден ли бот, поля учётной записи и профиля бота, метаданные активного API-ключа и вебхука, id групп и пользовательские ответы."}$pp_users_bot_get_description$::jsonb,
    $pp_users_bot_get_input$
[
  {
    "key": "target_id",
    "type": "user_id",
    "required": false,
    "source": "both",
    "label": {
      "english": "Bot ID",
      "russian": "ID бота"
    },
    "description": {
      "english": "Bot user id. Lookup priority 1.",
      "russian": "ID учётной записи бота. Приоритет поиска 1."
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
      "english": "Bot username. Lookup priority 2.",
      "russian": "Имя пользователя бота. Приоритет поиска 2."
    }
  }
]
$pp_users_bot_get_input$::jsonb,
    $pp_users_bot_get_output$
[
  {
    "key": "found",
    "type": "boolean",
    "label": {
      "english": "Found",
      "russian": "Найден"
    },
    "description": {
      "english": "Whether a bot matching the lookup was found.",
      "russian": "Найден ли бот по условиям поиска."
    },
    "example": true
  },
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Bot ID",
      "russian": "ID бота"
    },
    "description": {
      "english": "Bot user id.",
      "russian": "ID учётной записи бота."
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
      "english": "Bot username.",
      "russian": "Имя пользователя бота."
    },
    "example": "triage_bot"
  },
  {
    "key": "display_name",
    "type": "string",
    "label": {
      "english": "Display name",
      "russian": "Отображаемое имя"
    },
    "description": {
      "english": "Bot display name.",
      "russian": "Отображаемое имя бота."
    },
    "example": "Triage Bot"
  },
  {
    "key": "description",
    "type": "string",
    "label": {
      "english": "Description",
      "russian": "Описание"
    },
    "description": {
      "english": "Bot description.",
      "russian": "Описание бота."
    },
    "example": "Routes incoming requests"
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
    "key": "accountable_user_id",
    "type": "uuid",
    "label": {
      "english": "Accountable user ID",
      "russian": "ID ответственного пользователя"
    },
    "description": {
      "english": "User id of the accountable user.",
      "russian": "ID ответственного пользователя."
    },
    "example": "<uuid>"
  },
  {
    "key": "organization_id",
    "type": "uuid",
    "label": {
      "english": "Organization ID",
      "russian": "ID организации"
    },
    "description": {
      "english": "Organization id derived from the accountable user.",
      "russian": "ID организации, унаследованной от ответственного пользователя."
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
    "key": "active_api_key_id",
    "type": "uuid",
    "label": {
      "english": "Active API key ID",
      "russian": "ID активного API-ключа"
    },
    "description": {
      "english": "Id of the active API key, if any.",
      "russian": "ID активного API-ключа, если он есть."
    },
    "example": "<uuid>"
  },
  {
    "key": "active_api_key_name",
    "type": "string",
    "label": {
      "english": "Active API key name",
      "russian": "Имя активного API-ключа"
    },
    "description": {
      "english": "Name of the active API key, if any.",
      "russian": "Имя активного API-ключа, если он есть."
    },
    "example": "prod-key"
  },
  {
    "key": "active_api_key_prefix",
    "type": "string",
    "label": {
      "english": "Active API key prefix",
      "russian": "Префикс активного API-ключа"
    },
    "description": {
      "english": "Prefix of the active API key, if any.",
      "russian": "Префикс активного API-ключа, если он есть."
    },
    "example": "ak_live_1234"
  },
  {
    "key": "active_api_key_expires_at",
    "type": "date-time",
    "label": {
      "english": "Active API key expires at",
      "russian": "Срок действия активного API-ключа"
    },
    "description": {
      "english": "When the active API key expires.",
      "russian": "Когда истекает срок действия активного API-ключа."
    },
    "example": "2026-12-31T00:00:00Z"
  },
  {
    "key": "webhook_enabled",
    "type": "boolean",
    "label": {
      "english": "Webhook enabled",
      "russian": "Вебхук включён"
    },
    "description": {
      "english": "Whether the bot webhook channel is enabled.",
      "russian": "Включён ли канал вебхука бота."
    },
    "example": false
  },
  {
    "key": "webhook_preset",
    "type": "string",
    "label": {
      "english": "Webhook preset",
      "russian": "Пресет вебхука"
    },
    "description": {
      "english": "Webhook preset identifier.",
      "russian": "Идентификатор пресета вебхука."
    },
    "example": "openclaw"
  },
  {
    "key": "webhook_url",
    "type": "string",
    "label": {
      "english": "Webhook URL",
      "russian": "URL вебхука"
    },
    "description": {
      "english": "Webhook endpoint URL.",
      "russian": "URL конечной точки вебхука."
    },
    "example": "https://bot.example.com/hook"
  },
  {
    "key": "webhook_secret_configured",
    "type": "boolean",
    "label": {
      "english": "Webhook secret configured",
      "russian": "Секрет вебхука настроен"
    },
    "description": {
      "english": "Whether a webhook secret is configured.",
      "russian": "Настроен ли секрет вебхука."
    },
    "example": true
  },
  {
    "key": "group_ids",
    "type": "array",
    "label": {
      "english": "Group IDs",
      "russian": "ID групп"
    },
    "description": {
      "english": "Group ids the bot belongs to.",
      "russian": "ID групп, в которые входит бот."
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
$pp_users_bot_get_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440028',
    'users.bot.create',
    'users.bot',
    'create',
    'system',
    'json',
    1,
    $pp_users_bot_create_name${"english": "Create", "russian": "Создать"}$pp_users_bot_create_name$::jsonb,
    $pp_users_bot_create_description${"english": "Creates a bot account. When account_status is omitted, the account defaults to active. The account joins role.users.registered and inherits the accountable user's organization. Custom answers are validated against the active bot form. Emits users.bot.created. Writes the new bot id, username, and account status.", "russian": "Создаёт учётную запись бота. Если account_status не указан, статус по умолчанию — active. Учётная запись вступает в role.users.registered и наследует организацию ответственного пользователя. Пользовательские ответы проверяются по активной форме бота. Публикует событие users.bot.created. Записывает id нового бота, имя пользователя и статус учётной записи."}$pp_users_bot_create_description$::jsonb,
    $pp_users_bot_create_input$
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
      "english": "Unique username of the new bot account.",
      "russian": "Уникальное имя пользователя новой учётной записи бота."
    }
  },
  {
    "key": "display_name",
    "type": "string",
    "required": true,
    "source": "both",
    "label": {
      "english": "Display name",
      "russian": "Отображаемое имя"
    },
    "description": {
      "english": "Display name of the bot.",
      "russian": "Отображаемое имя бота."
    }
  },
  {
    "key": "accountable_user_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Accountable user ID",
      "russian": "ID ответственного пользователя"
    },
    "description": {
      "english": "User id of the accountable standard user.",
      "russian": "ID ответственного стандартного пользователя."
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
      "english": "Optional bot description.",
      "russian": "Необязательное описание бота."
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
      "english": "Account status. Defaults to active when omitted.",
      "russian": "Статус учётной записи. Если не указан, используется active."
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
$pp_users_bot_create_input$::jsonb,
    $pp_users_bot_create_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Bot ID",
      "russian": "ID бота"
    },
    "description": {
      "english": "Id of the created bot.",
      "russian": "ID созданного бота."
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
      "english": "Username of the created bot.",
      "russian": "Имя пользователя созданного бота."
    },
    "example": "triage_bot"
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
    "example": "active"
  }
]
$pp_users_bot_create_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440029',
    'users.bot.update',
    'users.bot',
    'update',
    'system',
    'json',
    1,
    $pp_users_bot_update_name${"english": "Update", "russian": "Обновить"}$pp_users_bot_update_name$::jsonb,
    $pp_users_bot_update_description${"english": "Patches a bot account identified by target_id. Standard and system accounts are rejected. Supports core fields and custom bot form answers. Emits the matching users.bot.* events. Writes the bot id and the account status after the update.", "russian": "Частично обновляет учётную запись бота, id которой задаёт target_id. Стандартные и системные учётные записи отклоняются. Поддерживает основные поля и ответы формы бота. Публикует соответствующие события users.bot.*. Записывает id бота и статус учётной записи после обновления."}$pp_users_bot_update_description$::jsonb,
    $pp_users_bot_update_input$
[
  {
    "key": "target_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Target bot ID",
      "russian": "ID целевого бота"
    },
    "description": {
      "english": "User id of the bot account to update.",
      "russian": "ID учётной записи бота, которую нужно обновить."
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
    "key": "display_name",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Display name",
      "russian": "Отображаемое имя"
    },
    "description": {
      "english": "New display name.",
      "russian": "Новое отображаемое имя."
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
      "english": "New description.",
      "russian": "Новое описание."
    }
  },
  {
    "key": "accountable_user_id",
    "type": "user_id",
    "required": false,
    "source": "both",
    "label": {
      "english": "Accountable user ID",
      "russian": "ID ответственного пользователя"
    },
    "description": {
      "english": "User id of the accountable standard user.",
      "russian": "ID ответственного стандартного пользователя."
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
$pp_users_bot_update_input$::jsonb,
    $pp_users_bot_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Bot ID",
      "russian": "ID бота"
    },
    "description": {
      "english": "Id of the updated bot.",
      "russian": "ID обновлённого бота."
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
$pp_users_bot_update_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440030',
    'users.bot.delete',
    'users.bot',
    'delete',
    'system',
    'json',
    1,
    $pp_users_bot_delete_name${"english": "Delete", "russian": "Удалить"}$pp_users_bot_delete_name$::jsonb,
    $pp_users_bot_delete_description${"english": "Deletes the bot account identified by target_id. Writes the id of the deleted bot.", "russian": "Удаляет учётную запись бота, id которой задаёт target_id. Записывает id удалённого бота."}$pp_users_bot_delete_description$::jsonb,
    $pp_users_bot_delete_input$
[
  {
    "key": "target_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Target bot ID",
      "russian": "ID целевого бота"
    },
    "description": {
      "english": "User id of the bot account to delete.",
      "russian": "ID удаляемой учётной записи бота."
    }
  }
]
$pp_users_bot_delete_input$::jsonb,
    $pp_users_bot_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted bot ID",
      "russian": "ID удалённого бота"
    },
    "description": {
      "english": "Id of the deleted bot.",
      "russian": "ID удалённого бота."
    },
    "example": "<uuid>"
  }
]
$pp_users_bot_delete_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440031',
    'users.bot.add_to_group',
    'users.bot',
    'add_to_group',
    'system',
    'json',
    1,
    $pp_users_bot_add_to_group_name${"english": "Add to group", "russian": "Добавить в группу"}$pp_users_bot_add_to_group_name$::jsonb,
    $pp_users_bot_add_to_group_description${"english": "Adds the bot identified by target_id to the group identified by group_id. Writes the bot user id, the group id, and whether the membership was added.", "russian": "Добавляет бота, id которого задаёт target_id, в группу, id которой задаёт group_id. Записывает id бота, id группы и признак того, что членство добавлено."}$pp_users_bot_add_to_group_description$::jsonb,
    $pp_users_bot_add_to_group_input$
[
  {
    "key": "target_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Target bot ID",
      "russian": "ID целевого бота"
    },
    "description": {
      "english": "User id of the bot account to add to the group.",
      "russian": "ID учётной записи бота, которую нужно добавить в группу."
    }
  },
  {
    "key": "group_id",
    "type": "group_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Group ID",
      "russian": "ID группы"
    },
    "description": {
      "english": "Group id.",
      "russian": "ID группы."
    }
  }
]
$pp_users_bot_add_to_group_input$::jsonb,
    $pp_users_bot_add_to_group_output$
[
  {
    "key": "user_id",
    "type": "uuid",
    "label": {
      "english": "Bot ID",
      "russian": "ID бота"
    },
    "description": {
      "english": "Bot user id.",
      "russian": "ID учётной записи бота."
    },
    "example": "<uuid>"
  },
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
    "key": "added",
    "type": "boolean",
    "label": {
      "english": "Added",
      "russian": "Добавлен"
    },
    "description": {
      "english": "Whether the bot was added to the group.",
      "russian": "Был ли бот добавлен в группу."
    },
    "example": true
  }
]
$pp_users_bot_add_to_group_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440032',
    'users.bot.remove_from_group',
    'users.bot',
    'remove_from_group',
    'system',
    'json',
    1,
    $pp_users_bot_remove_from_group_name${"english": "Remove from group", "russian": "Удалить из группы"}$pp_users_bot_remove_from_group_name$::jsonb,
    $pp_users_bot_remove_from_group_description${"english": "Removes the bot identified by target_id from the group identified by group_id. Writes the bot user id, the group id, and whether the membership was removed.", "russian": "Удаляет бота, id которого задаёт target_id, из группы, id которой задаёт group_id. Записывает id бота, id группы и признак того, что членство удалено."}$pp_users_bot_remove_from_group_description$::jsonb,
    $pp_users_bot_remove_from_group_input$
[
  {
    "key": "target_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Target bot ID",
      "russian": "ID целевого бота"
    },
    "description": {
      "english": "User id of the bot account to remove from the group.",
      "russian": "ID учётной записи бота, которую нужно удалить из группы."
    }
  },
  {
    "key": "group_id",
    "type": "group_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "Group ID",
      "russian": "ID группы"
    },
    "description": {
      "english": "Group id.",
      "russian": "ID группы."
    }
  }
]
$pp_users_bot_remove_from_group_input$::jsonb,
    $pp_users_bot_remove_from_group_output$
[
  {
    "key": "user_id",
    "type": "uuid",
    "label": {
      "english": "Bot ID",
      "russian": "ID бота"
    },
    "description": {
      "english": "Bot user id.",
      "russian": "ID учётной записи бота."
    },
    "example": "<uuid>"
  },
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
    "key": "removed",
    "type": "boolean",
    "label": {
      "english": "Removed",
      "russian": "Удалён"
    },
    "description": {
      "english": "Whether the bot was removed from the group.",
      "russian": "Был ли бот удалён из группы."
    },
    "example": true
  }
]
$pp_users_bot_remove_from_group_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440033',
    'groups.group.get',
    'groups.group',
    'get',
    'system',
    'json',
    1,
    $pp_groups_group_get_name${"english": "Get", "russian": "Получить"}$pp_groups_group_get_name$::jsonb,
    $pp_groups_group_get_description${"english": "Looks up a group by group id (priority 1) or group name (priority 2). Writes whether a group was found, the group fields, the active member count, and the active member ids.", "russian": "Ищет группу по id (приоритет 1) или имени группы (приоритет 2). Записывает, найдена ли группа, поля группы, число активных участников и id активных участников."}$pp_groups_group_get_description$::jsonb,
    $pp_groups_group_get_input$
[
  {
    "key": "target_id",
    "type": "group_id",
    "required": false,
    "source": "both",
    "label": {
      "english": "Group ID",
      "russian": "ID группы"
    },
    "description": {
      "english": "Group id. Lookup priority 1.",
      "russian": "ID группы. Приоритет поиска 1."
    }
  },
  {
    "key": "group_name",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Group name",
      "russian": "Имя группы"
    },
    "description": {
      "english": "Group name. Lookup priority 2.",
      "russian": "Имя группы. Приоритет поиска 2."
    }
  }
]
$pp_groups_group_get_input$::jsonb,
    $pp_groups_group_get_output$
[
  {
    "key": "found",
    "type": "boolean",
    "label": {
      "english": "Found",
      "russian": "Найдена"
    },
    "description": {
      "english": "Whether a group matching the lookup was found.",
      "russian": "Найдена ли группа по условиям поиска."
    },
    "example": true
  },
  {
    "key": "id",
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
    "key": "group_name",
    "type": "string",
    "label": {
      "english": "Group name",
      "russian": "Имя группы"
    },
    "description": {
      "english": "Group name.",
      "russian": "Имя группы."
    },
    "example": "desk.support"
  },
  {
    "key": "display_name",
    "type": "string",
    "label": {
      "english": "Display name",
      "russian": "Отображаемое имя"
    },
    "description": {
      "english": "Display name. Null when the group has none.",
      "russian": "Отображаемое имя. Null, если у группы его нет."
    },
    "example": "Support desk"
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
      "english": "Group status.",
      "russian": "Статус группы."
    },
    "example": "active"
  },
  {
    "key": "owner_user_id",
    "type": "uuid",
    "label": {
      "english": "Owner",
      "russian": "Владелец"
    },
    "description": {
      "english": "User id of the group owner.",
      "russian": "ID пользователя-владельца группы."
    },
    "example": "<uuid>"
  },
  {
    "key": "is_system",
    "type": "boolean",
    "label": {
      "english": "System",
      "russian": "Системная"
    },
    "description": {
      "english": "Whether the group is a system group.",
      "russian": "Признак того, что группа является системной."
    },
    "example": false
  },
  {
    "key": "group_description",
    "type": "string",
    "label": {
      "english": "Description",
      "russian": "Описание"
    },
    "description": {
      "english": "Group description. Null when the group has none.",
      "russian": "Описание группы. Null, если описания нет."
    },
    "example": "Handles incoming requests"
  },
  {
    "key": "group_email",
    "type": "string",
    "label": {
      "english": "Email",
      "russian": "Email"
    },
    "description": {
      "english": "Group email. Null when the group has none.",
      "russian": "Email группы. Null, если email нет."
    },
    "example": "desk@example.com"
  },
  {
    "key": "max_members",
    "type": "number",
    "label": {
      "english": "Max members",
      "russian": "Максимум участников"
    },
    "description": {
      "english": "Maximum number of active members. Null means unlimited.",
      "russian": "Максимальное число активных участников. Null означает без ограничения."
    },
    "example": null
  },
  {
    "key": "member_count",
    "type": "number",
    "label": {
      "english": "Member count",
      "russian": "Число участников"
    },
    "description": {
      "english": "Number of active members.",
      "russian": "Число активных участников."
    },
    "example": 3
  },
  {
    "key": "member_ids",
    "type": "array",
    "label": {
      "english": "Member IDs",
      "russian": "ID участников"
    },
    "description": {
      "english": "User ids of the active members.",
      "russian": "ID пользователей, которые являются активными участниками."
    },
    "example": [
      "<uuid>"
    ]
  }
]
$pp_groups_group_get_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440034',
    'groups.group.create',
    'groups.group',
    'create',
    'system',
    'json',
    1,
    $pp_groups_group_create_name${"english": "Create", "russian": "Создать"}$pp_groups_group_create_name$::jsonb,
    $pp_groups_group_create_description${"english": "Creates a group. The owner must be an existing non-bot account and is not added to the group membership. A blank email is stored as NULL. Emits groups.group.created. Writes the new group id, group name, and group status.", "russian": "Создаёт группу. Владелец должен быть существующей учётной записью и не ботом; в состав группы он не добавляется. Пустой email сохраняется как NULL. Публикует событие groups.group.created. Записывает id новой группы, имя группы и статус группы."}$pp_groups_group_create_description$::jsonb,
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
      "english": "User id of the group owner. A bot account is rejected.",
      "russian": "ID пользователя-владельца группы. Учётная запись бота отклоняется."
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
),
(
    '990e8400-e29b-41d4-a716-446655440035',
    'groups.group.update',
    'groups.group',
    'update',
    'system',
    'json',
    1,
    $pp_groups_group_update_name${"english": "Update", "russian": "Обновить"}$pp_groups_group_update_name$::jsonb,
    $pp_groups_group_update_description${"english": "Patches the group identified by target_id. Omitted keys keep the stored value. A system group cannot change name or status. Emits groups.group.updated and groups.group.status_changed when those fields change. Writes the group id and the group status after the update.", "russian": "Частично обновляет группу, id которой задаёт target_id. Пропущенные ключи сохраняют текущее значение. У системной группы нельзя изменить имя или статус. Публикует groups.group.updated и groups.group.status_changed, если эти поля изменились. Записывает id группы и статус группы после обновления."}$pp_groups_group_update_description$::jsonb,
    $pp_groups_group_update_input$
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
      "english": "Group id of the group to update.",
      "russian": "ID группы, которую нужно обновить."
    }
  },
  {
    "key": "group_name",
    "type": "string",
    "required": false,
    "source": "both",
    "label": {
      "english": "Group name",
      "russian": "Имя группы"
    },
    "description": {
      "english": "New group name.",
      "russian": "Новое имя группы."
    }
  },
  {
    "key": "group_status",
    "type": "enum",
    "required": false,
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
      "english": "New group status.",
      "russian": "Новый статус группы."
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
      "english": "New description. Null or blank clears the stored description.",
      "russian": "Новое описание. Null или пустая строка очищают сохранённое описание."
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
      "english": "New email. Null or blank is stored as NULL.",
      "russian": "Новый email. Null или пустая строка сохраняются как NULL."
    }
  }
]
$pp_groups_group_update_input$::jsonb,
    $pp_groups_group_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Group ID",
      "russian": "ID группы"
    },
    "description": {
      "english": "Id of the updated group.",
      "russian": "ID обновлённой группы."
    },
    "example": "<uuid>"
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
      "english": "Group status after the update.",
      "russian": "Статус группы после обновления."
    },
    "example": "active"
  }
]
$pp_groups_group_update_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440036',
    'groups.group.delete',
    'groups.group',
    'delete',
    'system',
    'json',
    1,
    $pp_groups_group_delete_name${"english": "Delete", "russian": "Удалить"}$pp_groups_group_delete_name$::jsonb,
    $pp_groups_group_delete_description${"english": "Deletes the group identified by target_id. System groups are rejected. Emits groups.group.deleted and a removed_from_group event for each active member. Writes the id of the deleted group.", "russian": "Удаляет группу, id которой задаёт target_id. Системные группы отклоняются. Публикует groups.group.deleted и событие removed_from_group для каждого активного участника. Записывает id удалённой группы."}$pp_groups_group_delete_description$::jsonb,
    $pp_groups_group_delete_input$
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
      "english": "Group id of the group to delete.",
      "russian": "ID удаляемой группы."
    }
  }
]
$pp_groups_group_delete_input$::jsonb,
    $pp_groups_group_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted group ID",
      "russian": "ID удалённой группы"
    },
    "description": {
      "english": "Id of the deleted group.",
      "russian": "ID удалённой группы."
    },
    "example": "<uuid>"
  }
]
$pp_groups_group_delete_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440037',
    'groups.group.add_members',
    'groups.group',
    'add_members',
    'system',
    'json',
    1,
    $pp_groups_group_add_members_name${"english": "Add members", "russian": "Добавить участников"}$pp_groups_group_add_members_name$::jsonb,
    $pp_groups_group_add_members_description${"english": "Adds the accounts in user_ids to the group identified by target_id. The sysadmins group is rejected. Accounts that are already members are skipped. When add.only.active.users.to.groups is enabled, every account must be active. The group's max_members limit is honored. Emits groups.group.members_added and added_to_group for each account that was actually added. Writes the group id, the added user ids, and the skipped user ids.", "russian": "Добавляет учётные записи из user_ids в группу, id которой задаёт target_id. Группа sysadmins отклоняется. Учётные записи, которые уже состоят в группе, пропускаются. Если включена настройка add.only.active.users.to.groups, каждая учётная запись должна быть активной. Учитывается предел max_members группы. Публикует groups.group.members_added и added_to_group для каждой учётной записи, которая была действительно добавлена. Записывает id группы, id добавленных пользователей и id пропущенных пользователей."}$pp_groups_group_add_members_description$::jsonb,
    $pp_groups_group_add_members_input$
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
      "english": "Group id of the group that receives the members.",
      "russian": "ID группы, в которую добавляются участники."
    }
  },
  {
    "key": "user_ids",
    "type": "array",
    "required": true,
    "source": "both",
    "label": {
      "english": "User IDs",
      "russian": "ID пользователей"
    },
    "description": {
      "english": "User ids to add. Each item is a user UUID.",
      "russian": "ID пользователей, которых нужно добавить. Каждый элемент — UUID пользователя."
    }
  }
]
$pp_groups_group_add_members_input$::jsonb,
    $pp_groups_group_add_members_output$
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
    "key": "added_user_ids",
    "type": "array",
    "label": {
      "english": "Added user IDs",
      "russian": "ID добавленных пользователей"
    },
    "description": {
      "english": "User ids that were added.",
      "russian": "ID пользователей, которые были добавлены."
    },
    "example": [
      "<uuid>"
    ]
  },
  {
    "key": "skipped_user_ids",
    "type": "array",
    "label": {
      "english": "Skipped user IDs",
      "russian": "ID пропущенных пользователей"
    },
    "description": {
      "english": "User ids that were already members and were not added again.",
      "russian": "ID пользователей, которые уже состояли в группе и не были добавлены повторно."
    },
    "example": [
      "<uuid>"
    ]
  }
]
$pp_groups_group_add_members_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440038',
    'groups.group.remove_members',
    'groups.group',
    'remove_members',
    'system',
    'json',
    1,
    $pp_groups_group_remove_members_name${"english": "Remove members", "russian": "Удалить участников"}$pp_groups_group_remove_members_name$::jsonb,
    $pp_groups_group_remove_members_description${"english": "Removes the accounts in user_ids from the group identified by target_id. The sysadmins group and role.users.registered are protected. The group owner cannot be removed and is skipped. Missing memberships are skipped. Membership rows are hard-deleted. Emits groups.group.members_removed and removed_from_group for each active membership that was actually removed. Writes the group id, the removed user ids, and the skipped user ids.", "russian": "Удаляет учётные записи из user_ids из группы, id которой задаёт target_id. Группы sysadmins и role.users.registered защищены. Владельца группы удалить нельзя: он пропускается. Отсутствующее членство пропускается. Строки членства удаляются физически. Публикует groups.group.members_removed и removed_from_group для каждого активного членства, которое было действительно удалено. Записывает id группы, id удалённых пользователей и id пропущенных пользователей."}$pp_groups_group_remove_members_description$::jsonb,
    $pp_groups_group_remove_members_input$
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
      "english": "Group id of the group that loses the members.",
      "russian": "ID группы, из которой удаляются участники."
    }
  },
  {
    "key": "user_ids",
    "type": "array",
    "required": true,
    "source": "both",
    "label": {
      "english": "User IDs",
      "russian": "ID пользователей"
    },
    "description": {
      "english": "User ids to remove. Each item is a user UUID.",
      "russian": "ID пользователей, которых нужно удалить. Каждый элемент — UUID пользователя."
    }
  }
]
$pp_groups_group_remove_members_input$::jsonb,
    $pp_groups_group_remove_members_output$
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
    "key": "removed_user_ids",
    "type": "array",
    "label": {
      "english": "Removed user IDs",
      "russian": "ID удалённых пользователей"
    },
    "description": {
      "english": "User ids whose membership rows were deleted.",
      "russian": "ID пользователей, чьи строки членства были удалены."
    },
    "example": [
      "<uuid>"
    ]
  },
  {
    "key": "skipped_user_ids",
    "type": "array",
    "label": {
      "english": "Skipped user IDs",
      "russian": "ID пропущенных пользователей"
    },
    "description": {
      "english": "User ids that were missing or protected and were not removed.",
      "russian": "ID пользователей, которые отсутствовали или были защищены и не были удалены."
    },
    "example": [
      "<uuid>"
    ]
  }
]
$pp_groups_group_remove_members_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440039',
    'groups.group.change_owner',
    'groups.group',
    'change_owner',
    'system',
    'json',
    1,
    $pp_groups_group_change_owner_name${"english": "Change owner", "russian": "Сменить владельца"}$pp_groups_group_change_owner_name$::jsonb,
    $pp_groups_group_change_owner_description${"english": "Sets the owner of the group identified by target_id to new_owner_id. System groups are rejected. The new owner must be an existing non-bot account. When add.only.active.users.to.groups is enabled, the new owner must be active. The new owner is added to the group when not already a member. Emits groups.group.owner_changed and, when a membership row is inserted, groups.group.members_added. Writes the group id and the owner user id.", "russian": "Назначает владельцем группы, id которой задаёт target_id, учётную запись new_owner_id. Системные группы отклоняются. Новый владелец должен быть существующей учётной записью и не ботом. Если включена настройка add.only.active.users.to.groups, новый владелец должен быть активным. Если нового владельца ещё нет в группе, он добавляется в неё. Публикует groups.group.owner_changed и, если вставлена строка членства, groups.group.members_added. Записывает id группы и id пользователя-владельца."}$pp_groups_group_change_owner_description$::jsonb,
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
      "english": "User id of the new owner. A bot account is rejected.",
      "russian": "ID нового владельца. Учётная запись бота отклоняется."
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
),
(
    '990e8400-e29b-41d4-a716-446655440041',
    'organizations.organization.get',
    'organizations.organization',
    'get',
    'system',
    'json',
    1,
    $pp_organizations_organization_get_name${"english": "Get", "russian": "Получить"}$pp_organizations_organization_get_name$::jsonb,
    $pp_organizations_organization_get_description${"english": "Looks up an organization by organization id (priority 1) or organization name (priority 2). Writes whether an organization was found, the profile fields, staff user ids, and custom answers.", "russian": "Ищет организацию по id (приоритет 1) или названию (приоритет 2). Записывает, найдена ли организация, поля профиля, id сотрудников и пользовательские ответы."}$pp_organizations_organization_get_description$::jsonb,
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
    '990e8400-e29b-41d4-a716-446655440042',
    'organizations.organization.create',
    'organizations.organization',
    'create',
    'system',
    'json',
    1,
    $pp_organizations_organization_create_name${"english": "Create", "russian": "Создать"}$pp_organizations_organization_create_name$::jsonb,
    $pp_organizations_organization_create_description${"english": "Creates an organization. is_system stays false. When org_status is omitted, the status defaults to active. region_id is required when the regions dictionary has any items. Custom answers are validated against the active organization form for the region, and that form version is pinned. A duplicate name is rejected. Emits organizations.organization.created. Writes the new organization id, name, and status.", "russian": "Создаёт организацию. is_system остаётся false. Если org_status не указан, статус по умолчанию — active. region_id обязателен, если в справочнике регионов есть хотя бы один элемент. Пользовательские ответы проверяются по активной форме организации для региона, и эта версия формы закрепляется. Повторяющееся название отклоняется. Публикует событие organizations.organization.created. Записывает id новой организации, название и статус."}$pp_organizations_organization_create_description$::jsonb,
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
),
(
    '990e8400-e29b-41d4-a716-446655440043',
    'organizations.organization.update',
    'organizations.organization',
    'update',
    'system',
    'json',
    1,
    $pp_organizations_organization_update_name${"english": "Update", "russian": "Обновить"}$pp_organizations_organization_update_name$::jsonb,
    $pp_organizations_organization_update_description${"english": "Patches the organization identified by target_id. Omitted keys keep the stored value. Explicit null clears address, contact email, contact phone, website, and notes. A system organization cannot change status. Renaming the system organization also writes app.instance.organization_name and, when the license is accepted, enqueues system.instance-pulse. Custom answers merge with the stored answers. A region change, or a provided form_version_id, migrates answers forward onto the active organization form. Emits organizations.organization.updated and organizations.organization.status_changed when those fields change. Writes the organization id and the status after the update.", "russian": "Частично обновляет организацию, id которой задаёт target_id. Пропущенные ключи сохраняют текущее значение. Явный null очищает адрес, контактный email, контактный телефон, веб-сайт и примечания. У системной организации нельзя изменить статус. Переименование системной организации также записывает app.instance.organization_name и, если лицензия принята, ставит в очередь system.instance-pulse. Пользовательские ответы объединяются с сохранёнными. Смена региона или указанный form_version_id переносит ответы вперёд на активную форму организации. Публикует organizations.organization.updated и organizations.organization.status_changed, если эти поля изменились. Записывает id организации и статус после обновления."}$pp_organizations_organization_update_description$::jsonb,
    $pp_organizations_organization_update_input$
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
      "english": "Organization id of the organization to update.",
      "russian": "ID организации, которую нужно обновить."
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
      "english": "New organization name.",
      "russian": "Новое название организации."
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
      "english": "New organization status. A system organization cannot change status.",
      "russian": "Новый статус организации. У системной организации статус менять нельзя."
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
      "english": "Region item from the regions reference dictionary. Null or omitted keeps the stored region.",
      "russian": "Элемент региона из справочника регионов. Null или пропуск сохраняют текущий регион."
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
      "english": "New address. Null or blank clears the stored address.",
      "russian": "Новый адрес. Null или пустая строка очищают сохранённый адрес."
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
      "english": "New contact email. Null or blank clears the stored email.",
      "russian": "Новый контактный email. Null или пустая строка очищают сохранённый email."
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
      "english": "New contact phone. Null or blank clears the stored phone.",
      "russian": "Новый контактный телефон. Null или пустая строка очищают сохранённый телефон."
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
      "english": "New website. Null or blank clears the stored website.",
      "russian": "Новый веб-сайт. Null или пустая строка очищают сохранённый сайт."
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
      "english": "New notes. Null or blank clears the stored notes.",
      "russian": "Новые примечания. Null или пустая строка очищают сохранённые примечания."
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
      "english": "Optional custom-field answers object (merged with individual answers.<key> fields and the stored answers).",
      "russian": "Необязательный объект ответов пользовательских полей (объединяется с отдельными полями answers.<key> и с сохранёнными ответами)."
    }
  },
  {
    "key": "form_version_id",
    "type": "uuid",
    "required": false,
    "source": "both",
    "label": {
      "english": "Form version ID",
      "russian": "ID версии формы"
    },
    "description": {
      "english": "Organization form version to migrate forward onto. Null or omitted keeps the pinned version unless the region changes.",
      "russian": "Версия формы организации для переноса вперёд. Null или пропуск сохраняют закреплённую версию, если регион не меняется."
    }
  }
]
$pp_organizations_organization_update_input$::jsonb,
    $pp_organizations_organization_update_output$
[
  {
    "key": "id",
    "type": "uuid",
    "label": {
      "english": "Organization ID",
      "russian": "ID организации"
    },
    "description": {
      "english": "Id of the updated organization.",
      "russian": "ID обновлённой организации."
    },
    "example": "<uuid>"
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
      "english": "Organization status after the update.",
      "russian": "Статус организации после обновления."
    },
    "example": "active"
  }
]
$pp_organizations_organization_update_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440044',
    'organizations.organization.delete',
    'organizations.organization',
    'delete',
    'system',
    'json',
    1,
    $pp_organizations_organization_delete_name${"english": "Delete", "russian": "Удалить"}$pp_organizations_organization_delete_name$::jsonb,
    $pp_organizations_organization_delete_description${"english": "Deletes the organization identified by target_id. The system organization is rejected. Emits organizations.organization.deleted and an organization_changed event for each surviving staff account. Writes the id of the deleted organization.", "russian": "Удаляет организацию, id которой задаёт target_id. Системная организация отклоняется. Публикует organizations.organization.deleted и событие organization_changed для каждой оставшейся учётной записи сотрудника. Записывает id удалённой организации."}$pp_organizations_organization_delete_description$::jsonb,
    $pp_organizations_organization_delete_input$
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
      "english": "Organization id of the organization to delete.",
      "russian": "ID удаляемой организации."
    }
  }
]
$pp_organizations_organization_delete_input$::jsonb,
    $pp_organizations_organization_delete_output$
[
  {
    "key": "deleted_id",
    "type": "uuid",
    "label": {
      "english": "Deleted organization ID",
      "russian": "ID удалённой организации"
    },
    "description": {
      "english": "Id of the deleted organization.",
      "russian": "ID удалённой организации."
    },
    "example": "<uuid>"
  }
]
$pp_organizations_organization_delete_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440045',
    'organizations.organization.add_staff',
    'organizations.organization',
    'add_staff',
    'system',
    'json',
    1,
    $pp_organizations_organization_add_staff_name${"english": "Add staff", "russian": "Добавить сотрудника"}$pp_organizations_organization_add_staff_name$::jsonb,
    $pp_organizations_organization_add_staff_description${"english": "Adds the user identified by user_id to the organization identified by target_id. Bots are rejected. A user who is already a member is not added again. A user who belongs to another organization is rejected unless replace_existing is true, in which case the user is moved. System-organization staff and manager-root rules match adding staff in the organization editor. Writes the organization id, the user id, and whether the membership was added.", "russian": "Добавляет пользователя, id которого задаёт user_id, в организацию, id которой задаёт target_id. Боты отклоняются. Пользователь, который уже состоит в организации, повторно не добавляется. Пользователь из другой организации отклоняется, если replace_existing не равен true; иначе пользователь переносится. Правила системной организации и корня иерархии руководителей совпадают с добавлением сотрудника в редакторе организации. Записывает id организации, id пользователя и признак того, что членство добавлено."}$pp_organizations_organization_add_staff_description$::jsonb,
    $pp_organizations_organization_add_staff_input$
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
      "english": "Organization id that receives the user.",
      "russian": "ID организации, в которую добавляется пользователь."
    }
  },
  {
    "key": "user_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "User ID",
      "russian": "ID пользователя"
    },
    "description": {
      "english": "User id of the account to add. A bot account is rejected.",
      "russian": "ID добавляемой учётной записи. Учётная запись бота отклоняется."
    }
  },
  {
    "key": "replace_existing",
    "type": "boolean",
    "required": false,
    "source": "both",
    "label": {
      "english": "Replace existing",
      "russian": "Заменить текущую"
    },
    "description": {
      "english": "When true, move the user out of another organization. When false or omitted, a user who already belongs to another organization is rejected.",
      "russian": "Если true, пользователь переносится из другой организации. Если false или значение не указано, пользователь, который уже состоит в другой организации, отклоняется."
    }
  }
]
$pp_organizations_organization_add_staff_input$::jsonb,
    $pp_organizations_organization_add_staff_output$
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
    "key": "user_id",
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
    "key": "added",
    "type": "boolean",
    "label": {
      "english": "Added",
      "russian": "Добавлен"
    },
    "description": {
      "english": "Whether the user was added to the organization.",
      "russian": "Был ли пользователь добавлен в организацию."
    },
    "example": true
  }
]
$pp_organizations_organization_add_staff_output$::jsonb,
    true
),
(
    '990e8400-e29b-41d4-a716-446655440046',
    'organizations.organization.remove_staff',
    'organizations.organization',
    'remove_staff',
    'system',
    'json',
    1,
    $pp_organizations_organization_remove_staff_name${"english": "Remove staff", "russian": "Удалить сотрудника"}$pp_organizations_organization_remove_staff_name$::jsonb,
    $pp_organizations_organization_remove_staff_description${"english": "Removes the user identified by user_id from the organization identified by target_id. Bots are rejected. A protected account cannot leave the system organization. When the user is not a member, nothing is removed. Writes the organization id, the user id, and whether the membership was removed.", "russian": "Удаляет пользователя, id которого задаёт user_id, из организации, id которой задаёт target_id. Боты отклоняются. Защищённая учётная запись не может покинуть системную организацию. Если пользователь не состоит в организации, членство не удаляется. Записывает id организации, id пользователя и признак того, что членство удалено."}$pp_organizations_organization_remove_staff_description$::jsonb,
    $pp_organizations_organization_remove_staff_input$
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
      "english": "Organization id that the user leaves.",
      "russian": "ID организации, из которой удаляется пользователь."
    }
  },
  {
    "key": "user_id",
    "type": "user_id",
    "required": true,
    "source": "both",
    "label": {
      "english": "User ID",
      "russian": "ID пользователя"
    },
    "description": {
      "english": "User id of the account to remove. A bot account is rejected.",
      "russian": "ID удаляемой учётной записи. Учётная запись бота отклоняется."
    }
  }
]
$pp_organizations_organization_remove_staff_input$::jsonb,
    $pp_organizations_organization_remove_staff_output$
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
    "key": "user_id",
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
    "key": "removed",
    "type": "boolean",
    "label": {
      "english": "Removed",
      "russian": "Удалён"
    },
    "description": {
      "english": "Whether the user was removed from the organization.",
      "russian": "Был ли пользователь удалён из организации."
    },
    "example": true
  }
]
$pp_organizations_organization_remove_staff_output$::jsonb,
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
        'm_0.28.18',
        'Recreated app.work_item_history_events on the unified event-bus projector schema, dropped app.work_item_history_event_type, added the immutability trigger and history indexes, added optional work_notes to work.service_request schema version 1, registered work activity update and work delete event types, and seeded history.retention.days.work without overwriting an edited retention value. Seeded 66 work permissions, removed service:requests:read:all, service:requests:update:all, and service:requests:delete:all, renamed role.service.auditor to role.adminServices.auditor, role.service.practiceManager to role.work.servicePracticeManager, and role.service.coordinator to role.work.serviceCoordinator, seeded role.work.admin and role.work.auditor, refreshed Work and Admin Services grants including role.users.registered, and updated service.practice_manager to name role.work.servicePracticeManager. Seeded work.sr.requester_attachments_added, work.sr.requester_attachments_added_group, and work.sr.support_attachments_added. Also seeded work.sr.requester_attachments_removed, work.sr.requester_attachments_removed_group, work.sr.requester_attachments_changed, work.sr.requester_attachments_changed_group, work.sr.support_attachments_removed, and work.sr.support_attachments_changed. Allowed app.org_logo ids 1, 2, and 3, updated the universal organisation logo setting descriptions, and seeded org.logo.separate.themes, org.logo.light.exists, org.logo.light.version, org.logo.dark.exists, and org.logo.dark.version without overwriting an existing value. Added reference dictionary source columns source_type, source_key, and source_config with checks, comments, and idx_reference_dictionaries_source_type. Seeded adminReference:dictionaries:manage_acl:all and granted it to role.adminReference.admin, role.adminReference.editor, and sysadmins. Seeded the groups and organizations entity dictionaries and their read ACL, and backfilled registered read ACL for every other reference dictionary that had none. Added app.groups.object_version with chk_groups_object_version_min, registered the groups domain (object groups.group and seven event types), and registered users.user.added_to_group, users.user.removed_from_group, users.bot.added_to_group, and users.bot.removed_from_group. Created app.org_history_events with the immutability trigger and history indexes. Seeded adminOrg:groups:history:read:all, granted it to sysadmins, role.adminOrg.admin, role.adminOrg.auditor, and role.adminOrg.editor, and deleted grants and the permission row adminOrg:groups:history:export:all. Removed history.enabled. Moved history.retention.days.kb and history.retention.days.work into Application.System.RetentionPolicies, preserving an edited value, and seeded history.retention.days.org for groups, organizations, users, and bots without overwriting an edited retention value. Added app.organizations.object_version with chk_organizations_object_version_min, registered the organizations domain with object organizations.organization (has_custom true) and six event types, and updated users.user.organization_changed and users.bot.organization_changed so deleting an organization publishes the event for each surviving member with organization_id changing to null. Allowed group, organization, user, and bot in app.org_history_events.entity_type. Seeded email.log.retention.days, webhook.log.retention.days, notifications.retention.read.hours, and notifications.retention.unread.days under Application.System.RetentionPolicies without overwriting an existing value. Replaced app.tgr_organization_staff_guard so a bot membership DELETE is allowed when the parent organization no longer exists, while direct bot membership edits stay rejected. Seeded adminOrg:organizations:history:read:all, granted it to sysadmins, role.adminOrg.admin, role.adminOrg.auditor, and role.adminOrg.editor, and deleted grants and the permission row adminOrg:organizations:history:export:all. Seeded adminOrg:users:history:read:all and adminOrg:bots:history:read:all, and granted each to sysadmins, role.adminOrg.admin, role.adminOrg.auditor, and role.adminOrg.editor. Upserted the process procedure catalog, including namespace groups and groups.group get, create, update, delete, add_members, remove_members, and change_owner. Upserted namespace organizations and organizations.organization get, create, update, delete, add_staff, and remove_staff.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.28.18', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
