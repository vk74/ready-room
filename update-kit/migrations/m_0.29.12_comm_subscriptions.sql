-- Version: 0.29.12
-- Description: Add per-user communication watch subscriptions, optional comm.message thread and kind attributes, four chat notification templates, message retention and moderation settings, and the comm-retention-cleanup schedule. Reshape standalone channels onto channel_number, owner_user_id, channel_mode, and comms:* permissions. Add users_bot_profiles.is_staff with the system-organization guard, move non-entity conversation mutes into user_notification_mutes, add optional users.bot is_staff, register users.bot.staff_changed, include is_staff false in the users.bot example, use ветка in comm.chat.thread_reply Russian strings, and upsert users.bot.get, users.bot.create, and users.bot.update so the procedure catalog includes is_staff.
-- Backend file: m_0.29.12_comm_subscriptions.sql
--
-- Changes in v0.29.12:
-- - app.comm_subscriptions, its table comment, idx_comm_subscriptions_scope, and idx_comm_subscriptions_conversation_user match db/init.
-- - idx_comm_messages_body_trgm matches db/init/06_indexes.sql.
-- - comm.message schema version 1 adds optional thread_root_id, thread_root_author_id, and message_kind. schema_version stays 1 and introduced_in stays 0.28.2. The row matches db/init/08_system_entities.sql.
-- - Seeds comm.chat.direct_message, comm.chat.thread_reply, comm.chat.channel_message, and comm.chat.system_alert. The rows match db/init/08_system_entities.sql.
-- - Seeds Application.System.RetentionPolicies retention.days.comm_direct and retention.days.comm_channel (integer 0–3650, default 0). 0 keeps messages indefinitely.
-- - Seeds Communications.Moderation edit.window.minutes (integer 0–43200, default 0) and channel.moderation.enabled (boolean, default true). ON CONFLICT DO UPDATE refreshes validation_schema, default_value, description, and is_public and does not overwrite an operator value. Descriptions name channel owners and moderators with comms:channels:moderate:all.
-- - Schedules comm-retention-cleanup at 47 3 * * * to enqueue comm.retention-cleanup. The block matches db/init/12_pg_cron_setup.sql.
-- - Deletes legacy kind=channel rows only while app.comm_conversations.visibility still exists, then drops visibility, slug, linked_group_id, home_organization_id, posting_policy, can_post, and type app.comm_channel_visibility. topic becomes VARCHAR(100). channel_number, owner_user_id, and channel_mode are appended in that order. Checks, sequence, triggers, indexes, and COMMENT ON text match db/init.
-- - Deletes app.permissions rows with module chats and seeds twelve comms:* keys. Seeds role.comms.admin, role.comms.auditor, role.comms.moderator, and role.comms.globalModerator. sysadmins receives all twelve. role.users.registered receives comms:module:access only. Grant counts are asserted.
-- - Renames Application.System.Modules chats.module.enabled to comms.module.enabled without overwriting value. default.module.registered.users validation_schema uses comms, and a stored value of "chats" becomes "comms". app.users_standard_profiles.preferences defaultLandingModule chats becomes comms. Seeds Communications allow.all.registered.to.create.channels without overwriting value.
-- - Seeds public Communications allow.staff.to.create.channels (boolean, default false). ON CONFLICT DO UPDATE refreshes validation_schema, default_value, description, and is_public and does not overwrite an operator value.
-- - Seeds public KnowledgeBase allow.staff.to.create.trees (boolean, default false). ON CONFLICT DO UPDATE refreshes validation_schema, default_value, description, and is_public and does not overwrite an operator value.
-- - Sets app.instance.schema_version to 0.29.12.
-- - Replaces app.comm_message_reactions primary key (message_id, user_id, emoji) with (message_id, user_id). Fails if a message already has two reactions from the same user. Does not delete or rewrite reaction rows.
-- - Adds app.comm_conversation_members.shelf_order INTEGER NOT NULL DEFAULT 0 after updated_at. Table and column comments match db/init. Backfills each user's channel memberships 1..n by latest activity only when that user has no channel membership with shelf_order <> 0. Direct and entity rows stay 0.
-- - COMMENT ON app.comm_conversation_members.shelf_order names channel order and, after the caller moves a direct, that user's direct order. Lower comes first. Entity memberships stay 0.
-- - app.users_bot_profiles.is_staff BOOLEAN NOT NULL DEFAULT false is appended after form_version_id. COMMENT ON COLUMN, tgr_users_bot_profiles_staff_guard, and its trigger match db/init.
-- - app.sync_bot_org_membership matches db/init, including clearing is_staff on descendant bots when the organization is missing or is not the system organization.
-- - When app.comm_conversation_members.is_muted still exists, copies is_muted = true rows for non-entity conversations into app.user_notification_mutes and drops is_muted. COMMENT ON TABLE matches db/init. app.comm_call_participants.is_muted is not changed.
-- - users.bot schema version 1 adds optional is_staff. schema_version stays 1 and introduced_in stays 0.28.13. The row matches db/init/08_system_entities.sql.
-- - users.bot example_core includes is_staff false. schema_version stays 1 and introduced_in stays 0.28.13. The example matches db/init/08_system_entities.sql.
-- - Registers users.bot.staff_changed (introduced_in 0.29.12). has_changes is true and is_deletion is false. The row matches db/init/08_system_entities.sql.
-- - comm.chat.thread_reply Russian strings say ветка instead of тред. The row matches db/init/08_system_entities.sql.
-- - Upserts users.bot.get, users.bot.create, and users.bot.update so get output_schema includes is_staff and create and update input_schema accept optional is_staff. The rows match db/init/17_process_procedures.sql.
--
-- Destructive-affects: COLUMN app.comm_conversations.visibility; COLUMN app.comm_conversations.slug; COLUMN app.comm_conversations.linked_group_id; COLUMN app.comm_conversations.home_organization_id; COLUMN app.comm_conversations.posting_policy; COLUMN app.comm_conversation_members.can_post; COLUMN app.comm_conversation_members.is_muted; TYPE app.comm_channel_visibility; ROWS app.comm_conversations (kind='channel'); ROWS app.permissions (module='chats')
-- Destructive-data-loss: all legacy channel rows, dropped channel columns/enum, and legacy chats:* permission rows (replaced by comms:*; communications module is pre-production); app.comm_conversation_members.is_muted true rows for non-entity conversations are copied into app.user_notification_mutes and the column is then dropped; entity conversation mute flags are dropped and not copied

BEGIN;

CREATE TABLE IF NOT EXISTS app.comm_subscriptions (
    id              UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id         UUID NOT NULL REFERENCES app.users(user_id) ON DELETE CASCADE,
    scope_type      VARCHAR(16) NOT NULL,
    scope_id        UUID NOT NULL,
    conversation_id UUID NOT NULL REFERENCES app.comm_conversations(id) ON DELETE CASCADE,
    created_at      TIMESTAMPTZ NOT NULL DEFAULT now(),
    CONSTRAINT uq_comm_subscriptions_user_scope
        UNIQUE (user_id, scope_type, scope_id),
    CONSTRAINT chk_comm_subscriptions_scope_type
        CHECK (scope_type IN ('channel', 'thread')),
    CONSTRAINT chk_comm_subscriptions_channel_scope
        CHECK (scope_type <> 'channel' OR scope_id = conversation_id)
);

COMMENT ON TABLE app.comm_subscriptions IS
    'Per-user watch subscriptions on communication channels and channel threads. Cascaded when the owning conversation or user is deleted.';

CREATE INDEX IF NOT EXISTS idx_comm_subscriptions_scope
    ON app.comm_subscriptions USING btree (scope_type, scope_id);

CREATE INDEX IF NOT EXISTS idx_comm_subscriptions_conversation_user
    ON app.comm_subscriptions USING btree (conversation_id, user_id);

CREATE INDEX IF NOT EXISTS idx_comm_messages_body_trgm
    ON app.comm_messages USING gin (lower(body) gin_trgm_ops)
    WHERE deleted_at IS NULL AND body <> '';

INSERT INTO app.event_object_schemas (
    object_key, schema_version, core_schema, example_core, change_note, introduced_in
) VALUES (
    'comm.message',
    1,
    $comm_message_schema${
  "type": "object",
  "additionalProperties": false,
  "required": [
    "conversation_id",
    "conversation_kind",
    "entity_type",
    "entity_id",
    "channel_key",
    "subject_number",
    "subject_title",
    "author_user_id",
    "body_preview",
    "reply_to_message_id",
    "reply_to_author_id",
    "mentioned_user_ids",
    "recipient_user_ids",
    "recipient_group_id",
    "has_attachments",
    "revision"
  ],
  "properties": {
    "conversation_id": {
      "type": "string",
      "format": "uuid",
      "x-label": {
        "english": "Conversation ID",
        "russian": "ID диалога"
      }
    },
    "conversation_kind": {
      "type": "string",
      "enum": [
        "entity",
        "channel",
        "direct"
      ],
      "x-label": {
        "english": "Conversation kind",
        "russian": "Вид диалога"
      }
    },
    "entity_type": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Entity type",
        "russian": "Тип объекта"
      }
    },
    "entity_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Entity ID",
        "russian": "ID объекта"
      }
    },
    "channel_key": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Channel key",
        "russian": "Ключ канала"
      }
    },
    "subject_number": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Subject number",
        "russian": "Номер предмета"
      }
    },
    "subject_title": {
      "type": [
        "string",
        "null"
      ],
      "x-label": {
        "english": "Subject title",
        "russian": "Название предмета"
      }
    },
    "author_user_id": {
      "type": "string",
      "format": "uuid",
      "x-label": {
        "english": "Author",
        "russian": "Автор"
      }
    },
    "body_preview": {
      "type": "string",
      "x-label": {
        "english": "Body preview",
        "russian": "Превью текста"
      }
    },
    "reply_to_message_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Reply to message",
        "russian": "Ответ на сообщение"
      }
    },
    "reply_to_author_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Reply to author",
        "russian": "Автор исходного сообщения"
      }
    },
    "mentioned_user_ids": {
      "type": "array",
      "items": {
        "type": "string",
        "format": "uuid"
      },
      "x-label": {
        "english": "Mentioned users",
        "russian": "Упомянутые пользователи"
      }
    },
    "recipient_user_ids": {
      "type": "array",
      "items": {
        "type": "string",
        "format": "uuid"
      },
      "x-label": {
        "english": "Recipient users",
        "russian": "Получатели"
      }
    },
    "recipient_group_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Recipient group",
        "russian": "Группа получателей"
      }
    },
    "has_attachments": {
      "type": "boolean",
      "x-label": {
        "english": "Has attachments",
        "russian": "Есть вложения"
      }
    },
    "revision": {
      "type": "integer",
      "x-label": {
        "english": "Revision",
        "russian": "Ревизия"
      }
    },
    "thread_root_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Thread root",
        "russian": "Корень треда"
      }
    },
    "thread_root_author_id": {
      "type": [
        "string",
        "null"
      ],
      "format": "uuid",
      "x-label": {
        "english": "Thread root author",
        "russian": "Автор корня треда"
      }
    },
    "message_kind": {
      "type": "string",
      "enum": [
        "user",
        "system"
      ],
      "x-label": {
        "english": "Message kind",
        "russian": "Тип сообщения"
      }
    }
  }
}$comm_message_schema$::jsonb,
    $comm_message_example${"conversation_id": "a1c0e001-0000-4000-8000-000000000001", "conversation_kind": "entity", "entity_type": "service_request", "entity_id": "4f6c2a1e-8b3d-4c9a-9e21-7d5b0c3a1f42", "channel_key": "requester", "subject_number": "sr-00012k", "subject_title": "VPN access for a new hire", "author_user_id": "9a1d7c3e-2b4f-4e8a-b6c5-1f0e3d2a7b98", "body_preview": "The access form is attached.", "reply_to_message_id": null, "reply_to_author_id": null, "mentioned_user_ids": [], "recipient_user_ids": ["1b9e4c72-5a30-4d8f-9c16-2e7a0b5d3f84"], "recipient_group_id": null, "has_attachments": true, "revision": 1}$comm_message_example$::jsonb,
    NULL,
    '0.28.2'
)
ON CONFLICT (object_key, schema_version) DO UPDATE SET
    core_schema = EXCLUDED.core_schema,
    example_core = EXCLUDED.example_core,
    change_note = EXCLUDED.change_note,
    introduced_in = EXCLUDED.introduced_in;

-- users.bot schema version 1 adds optional is_staff. schema_version stays 1
-- and introduced_in stays 0.28.13. The row matches db/init/08_system_entities.sql.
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
    "is_staff": {
      "type": "boolean",
      "x-label": {
        "english": "Staff member",
        "russian": "Штатный сотрудник"
      },
      "x-description": {
        "english": "True when the bot is staff. Allowed only when its organization is the system organization.",
        "russian": "Истина, если бот является штатным. Допустимо только когда его организация — системная."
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
    $users_bot_example${"username":"catalog-bot","account_type":"bot","account_status":"active","display_name":"Catalog bot","description":"Posts catalog orders into the service desk.","accountable_user_id":"550e8400-e29b-41d4-a716-446655440010","organization_id":"550e8400-e29b-41d4-a716-446655440020","is_staff":false,"expires_at":null,"token_version":2,"active_api_key_id":"550e8400-e29b-41d4-a716-446655440030","active_api_key_name":"default","active_api_key_prefix":"bkey_7f3a","active_api_key_expires_at":"2027-06-01T00:00:00Z","webhook_enabled":true,"webhook_preset":"custom","webhook_url":"https://example.com/hooks/catalog-bot","webhook_secret_configured":true}$users_bot_example$::jsonb,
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
    'users.bot.staff_changed',
    'users.bot',
    'staff_changed',
    'active',
    true,
    false,
    '{"english":"Bot staff flag changed","russian":"Признак штатного сотрудника бота изменён"}'::jsonb,
    '{"english":"The staff flag of a bot was changed.","russian":"Изменён признак штатного сотрудника бота."}'::jsonb,
    $users_bot_staff_changed_desc${"english":"Published by the users module in the same transaction that changes is_staff of a bot account, including automatic clearing when the bot or its accountable user leaves the system organization. object_id is the bot user id. object_version is app.users.object_version after this change. initiator_user_id is the account that caused the staff flag change.\n\ncore carries the full bot snapshot, including the staff flag: username, account type, account status, display name, description, accountable user, organization, staff flag, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. changes carries a {from, to} pair for is_staff.\n\nTypical subscribers: the org history projector, audit, and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет is_staff учётной записи бота, включая автоматическое снятие признака, когда бот или его ответственный пользователь покидает системную организацию. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, из-за которой изменился признак штатного сотрудника.\n\ncore содержит полный снимок бота, включая признак штатного сотрудника: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, признак штатного сотрудника, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пару {from, to} для is_staff.\n\nТипичные подписчики: проектор истории организаций, аудит и уведомления."}$users_bot_staff_changed_desc$::jsonb,
    '0.29.12'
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
    'comm.chat.direct_message',
    'comm',
    'communications',
    'mentions_and_replies'::app.notification_category,
    true,
    21,
    $nt${"english":"New direct message","russian":"Новое личное сообщение"}$nt$::jsonb,
    $nt${"english":"When someone sends a message in your 1:1 or group direct conversation.","russian":"Когда приходит новое сообщение в личный или групповой диалог."}$nt$::jsonb,
    $nt${"english":"direct message: {{title}}","russian":"личное сообщение: {{title}}"}$nt$::jsonb,
    $nt${"english":"direct message: {{title}}","russian":"личное сообщение: {{title}}"}$nt$::jsonb,
    $nt${"english":"You received a new direct message: {{title}}.","russian":"Вы получили новое личное сообщение: {{title}}."}$nt$::jsonb,
    $nt$["title"]$nt$::jsonb,
    true
),
(
    'comm.chat.thread_reply',
    'comm',
    'communications',
    'mentions_and_replies'::app.notification_category,
    true,
    22,
    $nt${"english":"New reply in a thread I follow","russian":"Новый ответ в отслеживаемой ветке"}$nt$::jsonb,
    $nt${"english":"When someone replies in a channel thread you started, replied to, or watch.","russian":"Когда в ветке канала, который вы создали, прокомментировали или отслеживаете, появляется новый ответ."}$nt$::jsonb,
    $nt${"english":"reply in thread: {{title}}","russian":"ответ в ветке: {{title}}"}$nt$::jsonb,
    $nt${"english":"reply in thread: {{title}}","russian":"ответ в ветке: {{title}}"}$nt$::jsonb,
    $nt${"english":"There is a new reply in a thread you follow: {{title}}.","russian":"В отслеживаемой ветке появился новый ответ: {{title}}."}$nt$::jsonb,
    $nt$["title"]$nt$::jsonb,
    true
),
(
    'comm.chat.channel_message',
    'comm',
    'communications',
    'watched_items'::app.notification_category,
    true,
    23,
    $nt${"english":"New message in a channel I watch","russian":"Новое сообщение в отслеживаемом канале"}$nt$::jsonb,
    $nt${"english":"When a new message is posted in a channel you explicitly subscribed to.","russian":"Когда в канале, на который вы подписаны, появляется новое сообщение."}$nt$::jsonb,
    $nt${"english":"new message in channel: {{title}}","russian":"новое сообщение в канале: {{title}}"}$nt$::jsonb,
    $nt${"english":"new message in channel: {{title}}","russian":"новое сообщение в канале: {{title}}"}$nt$::jsonb,
    $nt${"english":"A new message was posted in a channel you watch: {{title}}.","russian":"В отслеживаемом канале появилось новое сообщение: {{title}}."}$nt$::jsonb,
    $nt$["title"]$nt$::jsonb,
    true
),
(
    'comm.chat.system_alert',
    'comm',
    'communications',
    'mentions_and_replies'::app.notification_category,
    true,
    24,
    $nt${"english":"System alert in a chat space","russian":"Системное оповещение в чате"}$nt$::jsonb,
    $nt${"english":"When a system account posts an alert into a conversation you participate in.","russian":"Когда системная учётная запись публикует важное оповещение в вашем диалоге или канале."}$nt$::jsonb,
    $nt${"english":"system alert: {{title}}","russian":"системное оповещение: {{title}}"}$nt$::jsonb,
    $nt${"english":"system alert: {{title}}","russian":"системное оповещение: {{title}}"}$nt$::jsonb,
    $nt${"english":"A system alert was posted in your conversation: {{title}}.","russian":"В вашем чате опубликовано системное оповещение: {{title}}."}$nt$::jsonb,
    $nt$["title"]$nt$::jsonb,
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

-- Retention settings. ON CONFLICT DO NOTHING keeps a value an operator already
-- changed. Fresh installs get the same rows from db/init/11_app_settings.sql.
-- Communications.Moderation rows are upserted with the channel-schema block
-- below so product-owned columns stay current without writing value.
INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES
    ('Application.System.RetentionPolicies', 'retention.days.comm_direct', 'all', '0', '{"type":"integer","minimum":0,"maximum":3650}', '0', 'Retention window in days (0–3650) for messages in 1:1 and group direct conversations. 0 keeps messages indefinitely (auto-cleanup disabled). Daily scheduled cleanup deletes only expired messages and schedules physical deletion of their attachments; conversation rows and membership stay intact.', false),
    ('Application.System.RetentionPolicies', 'retention.days.comm_channel', 'all', '0', '{"type":"integer","minimum":0,"maximum":3650}', '0', 'Retention window in days (0–3650) for messages in standalone channels. 0 keeps messages indefinitely (auto-cleanup disabled). Active threads are kept until their latest reply expires. Contextual entity chats in Work follow their parent work-item retention.', false)
ON CONFLICT (section_path, setting_name, environment) DO NOTHING;

-- Direct and channel message retention. Deletes expired messages in 1:1 and
-- group direct conversations and in standalone channels. 0 days keeps that
-- kind indefinitely. Contextual entity chats are left to work-item retention.
-- comm-retention-cleanup: enqueue the cleanup job daily at 03:47.
-- The DO $$ … cron.schedule block matches db/init/12_pg_cron_setup.sql.
DO $$
BEGIN
    PERFORM cron.unschedule('comm-retention-cleanup');
EXCEPTION WHEN OTHERS THEN
    NULL;
END $$;

SELECT cron.schedule(
    'comm-retention-cleanup',
    '47 3 * * *',
    $$INSERT INTO app.worker_jobs (job_type, payload) VALUES ('comm.retention-cleanup', '{}'::jsonb)$$
);

-- Legacy standalone channels are pre-production. Delete them only while the
-- visibility column still exists, so a checksum re-run does not delete channels
-- created after this migration has committed. Child rows cascade. Orphan
-- entity_acl rows for those channels are removed in the same step.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'comm_conversations'
          AND column_name = 'visibility'
    ) THEN
        DELETE FROM app.entity_acl AS acl
        WHERE acl.entity_type = 'comm_channel'
           OR acl.entity_id IN (
                SELECT conv.id
                FROM app.comm_conversations AS conv
                WHERE conv.kind = 'channel'::app.comm_conversation_kind
           );

        DELETE FROM app.comm_conversations
        WHERE kind = 'channel'::app.comm_conversation_kind;
    END IF;
END $$;

DROP INDEX IF EXISTS app.idx_comm_conversations_kind_visibility_org;
DROP INDEX IF EXISTS app.idx_comm_conversations_linked_group;

ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS uq_comm_conversations_slug;
ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS chk_comm_conversations_slug_format;
ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS chk_comm_conversations_posting_policy;
ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS chk_comm_conversations_visibility_kind;

ALTER TABLE app.comm_conversations DROP COLUMN IF EXISTS visibility;
ALTER TABLE app.comm_conversations DROP COLUMN IF EXISTS slug;
ALTER TABLE app.comm_conversations DROP COLUMN IF EXISTS linked_group_id;
ALTER TABLE app.comm_conversations DROP COLUMN IF EXISTS home_organization_id;
ALTER TABLE app.comm_conversations DROP COLUMN IF EXISTS posting_policy;

ALTER TABLE app.comm_conversation_members DROP COLUMN IF EXISTS can_post;

DROP TYPE IF EXISTS app.comm_channel_visibility;

ALTER TABLE app.comm_conversations
    ALTER COLUMN topic TYPE VARCHAR(100);

-- Append order matches CREATE TABLE in db/init/05_tables.sql so attnum agrees.
ALTER TABLE app.comm_conversations
    ADD COLUMN IF NOT EXISTS channel_number VARCHAR(9);
ALTER TABLE app.comm_conversations
    ADD COLUMN IF NOT EXISTS owner_user_id UUID REFERENCES app.users(user_id) ON DELETE RESTRICT;
ALTER TABLE app.comm_conversations
    ADD COLUMN IF NOT EXISTS channel_mode VARCHAR(32) NOT NULL DEFAULT 'communications';

ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS uq_comm_conversations_channel_number;
ALTER TABLE app.comm_conversations
    ADD CONSTRAINT uq_comm_conversations_channel_number UNIQUE (channel_number);

ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS chk_comm_conversations_channel_number;
ALTER TABLE app.comm_conversations
    ADD CONSTRAINT chk_comm_conversations_channel_number
    CHECK ((kind = 'channel'::app.comm_conversation_kind AND channel_number ~ '^ch-[0-9a-z]{6}$') OR (kind <> 'channel'::app.comm_conversation_kind AND channel_number IS NULL));

ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS chk_comm_conversations_channel_owner;
ALTER TABLE app.comm_conversations
    ADD CONSTRAINT chk_comm_conversations_channel_owner
    CHECK (kind <> 'channel'::app.comm_conversation_kind OR owner_user_id IS NOT NULL);

ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS chk_comm_conversations_channel_mode;
ALTER TABLE app.comm_conversations
    ADD CONSTRAINT chk_comm_conversations_channel_mode
    CHECK (channel_mode IN ('communications', 'announcements') AND (kind = 'channel'::app.comm_conversation_kind OR channel_mode = 'communications'));

ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS chk_comm_conversations_channel_title_empty;
ALTER TABLE app.comm_conversations
    ADD CONSTRAINT chk_comm_conversations_channel_title_empty
    CHECK (kind <> 'channel'::app.comm_conversation_kind OR title = '');

ALTER TABLE app.comm_conversations DROP CONSTRAINT IF EXISTS chk_comm_conversations_channel_topic;
ALTER TABLE app.comm_conversations
    ADD CONSTRAINT chk_comm_conversations_channel_topic
    CHECK (kind <> 'channel'::app.comm_conversation_kind OR (char_length(btrim(topic)) BETWEEN 1 AND 100 AND topic = btrim(topic) AND topic !~ '[[:cntrl:]<>"''`\\;{}\[\]$=]' AND topic NOT LIKE '%..%'));

CREATE SEQUENCE IF NOT EXISTS app.seq_comm_channel_number
    START WITH 1 INCREMENT BY 1
    MINVALUE 1 MAXVALUE 2176782335
    NO CYCLE;

COMMENT ON SEQUENCE app.seq_comm_channel_number IS
    'Counter for channel numbers (base36 suffix, ch-000001..ch-zzzzzz). MAXVALUE = 36^6-1.';

COMMENT ON TYPE app.comm_conversation_kind IS
    'Discriminator for a communication space: entity (contextual chat attached to a business object via entity_type + entity_id + channel_key), channel (standalone channel using channel_mode communications or announcements and Universal Visibility ACL with entity_type = ''comm_channel'', not public or private visibility), or direct (1-on-1 or small-group direct conversation).';

COMMENT ON TABLE app.comm_conversations IS
    'Unified communication spaces covering entity-bound contextual chats (entity_type + entity_id + channel_key), standalone channels, and direct messages. Standalone channels use channel_number, owner_user_id, channel_mode, and topic; access is Universal Visibility ACL with entity_type = ''comm_channel''.';
COMMENT ON COLUMN app.comm_conversations.channel_key IS
    'Channel slot within an entity (for example requester or internal on a service request). Required when kind is entity; NULL otherwise.';
COMMENT ON COLUMN app.comm_conversations.active_call_id IS
    'Currently active voice/video call session (app.comm_calls.id) in this conversation; NULL when no call is live.';
COMMENT ON COLUMN app.comm_conversations.topic IS
    'Channel name when kind is channel (1–100 trimmed characters, case-insensitive unique, no control characters, no HTML or shell special characters, no .. sequence). Empty string for direct and entity conversations.';
COMMENT ON COLUMN app.comm_conversations.channel_number IS
    'Human-readable reference ch- + 6 base36 chars from app.seq_comm_channel_number; assigned by trigger on INSERT when kind is channel. Unique. Immutable after INSERT. NULL for direct and entity conversations.';
COMMENT ON COLUMN app.comm_conversations.owner_user_id IS
    'Owning account of a standalone channel. Required when kind is channel. NULL for direct and entity conversations. ON DELETE RESTRICT.';
COMMENT ON COLUMN app.comm_conversations.channel_mode IS
    'Standalone channel mode: communications or announcements. Immutable after INSERT. Direct and entity conversations stay communications.';

COMMENT ON TABLE app.comm_conversation_members IS
    'Conversation membership and per-user read cursors. Notification mute state lives in app.user_notification_mutes. For channels the row is sidebar shelf membership and read cursors; shelf_order is that user''s personal channel order on the sidebar shelf. Channel access is governed by app.entity_acl for entity_type = ''comm_channel''.';

-- Assigns channel_number on INSERT for kind channel when the caller did not supply one.
-- Direct and entity rows always store NULL. The sequence is the single allocator.
CREATE OR REPLACE FUNCTION app.tgr_comm_conversations_assign_channel_number()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.kind = 'channel'::app.comm_conversation_kind
       AND (NEW.channel_number IS NULL OR btrim(NEW.channel_number) = '') THEN
        NEW.channel_number := 'ch-' || app.int_to_base36_6(nextval('app.seq_comm_channel_number'));
    ELSIF NEW.kind <> 'channel'::app.comm_conversation_kind THEN
        NEW.channel_number := NULL;
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tgr_comm_conversations_assign_channel_number ON app.comm_conversations;
CREATE TRIGGER tgr_comm_conversations_assign_channel_number
BEFORE INSERT ON app.comm_conversations
FOR EACH ROW EXECUTE FUNCTION app.tgr_comm_conversations_assign_channel_number();

-- channel_number and channel_mode are fixed at insert. Any later change is check_violation 23514.
CREATE OR REPLACE FUNCTION app.tgr_comm_conversations_immutable_fields()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF NEW.channel_number IS DISTINCT FROM OLD.channel_number
       OR NEW.channel_mode IS DISTINCT FROM OLD.channel_mode THEN
        RAISE EXCEPTION 'conversation %: channel_number and channel_mode are immutable', OLD.id
            USING ERRCODE = '23514';
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS tgr_comm_conversations_immutable_fields ON app.comm_conversations;
CREATE TRIGGER tgr_comm_conversations_immutable_fields
BEFORE UPDATE ON app.comm_conversations
FOR EACH ROW EXECUTE FUNCTION app.tgr_comm_conversations_immutable_fields();

CREATE UNIQUE INDEX IF NOT EXISTS idx_comm_conversations_channel_topic_unique
    ON app.comm_conversations (lower(topic))
    WHERE kind = 'channel'::app.comm_conversation_kind;

CREATE INDEX IF NOT EXISTS idx_comm_conversations_owner
    ON app.comm_conversations USING btree (owner_user_id)
    WHERE owner_user_id IS NOT NULL;

-- Replace chats:* with the comms catalog. Deleting the permission rows cascades
-- group_permissions. ON CONFLICT DO NOTHING keeps an existing comms row.
DELETE FROM app.permissions WHERE module = 'chats';

INSERT INTO app.permissions (permission_key, module, description) VALUES
    ('comms:module:access', 'comms', 'Access to the Communications module'),
    ('comms:channels:create', 'comms', 'Create standard communications channels'),
    ('comms:channels:announcements:create', 'comms', 'Create announcement channels'),
    ('comms:channels:read:all', 'comms', 'Read any channel including private and archived channels (bypass Visibility)'),
    ('comms:channels:update:all', 'comms', 'Update channel metadata, archive/unarchive, and post in any active channel'),
    ('comms:channels:moderate:all', 'comms', 'Moderate messages and pin/unpin within accessible active channels'),
    ('comms:channels:delete:all', 'comms', 'Delete any channel'),
    ('comms:channels:change_owner:all', 'comms', 'Change owner of any channel'),
    ('comms:channels:manage_acl:all', 'comms', 'Manage Visibility ACL of any channel'),
    ('comms:settings:access', 'comms', 'Access Communications Settings section in UI'),
    ('comms:settings:read:all', 'comms', 'Read Communications module settings'),
    ('comms:settings:update:all', 'comms', 'Update Communications module settings')
ON CONFLICT (permission_key) DO NOTHING;

DO $$
DECLARE
    sys_user_id UUID;
    comms_admin_group_id UUID;
    comms_auditor_group_id UUID;
    comms_moderator_group_id UUID;
    comms_global_moderator_group_id UUID;
    granted_count INTEGER;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'Communications permission grant failed: admin user is missing.';
    END IF;

    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.comms.admin', 'Role Communications Administrators', true, sys_user_id, sys_user_id, 'Communications Administrators with full access across channels and Communications settings', 'active')
    ON CONFLICT (group_name) DO UPDATE SET group_description = EXCLUDED.group_description, display_name = EXCLUDED.display_name RETURNING group_id INTO comms_admin_group_id;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.comms.auditor', 'Role Communications Auditors', true, sys_user_id, sys_user_id, 'Communications Auditors (read every channel, including private and archived channels, and read Communications settings)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET group_description = EXCLUDED.group_description, display_name = EXCLUDED.display_name RETURNING group_id INTO comms_auditor_group_id;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.comms.moderator', 'Role Communications Moderators', true, sys_user_id, sys_user_id, 'Communications Moderators (moderate messages and pin or unpin within channels the account can access)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET group_description = EXCLUDED.group_description, display_name = EXCLUDED.display_name RETURNING group_id INTO comms_moderator_group_id;
    INSERT INTO app.groups (group_id, group_name, display_name, is_system, group_owner, group_created_by, group_description, group_status)
    VALUES (gen_random_uuid(), 'role.comms.globalModerator', 'Role Communications Global Moderators', true, sys_user_id, sys_user_id, 'Communications Global Moderators (read every channel, including private and archived channels, and moderate messages in active channels)', 'active')
    ON CONFLICT (group_name) DO UPDATE SET group_description = EXCLUDED.group_description, display_name = EXCLUDED.display_name RETURNING group_id INTO comms_global_moderator_group_id;

    -- Reload group IDs (RETURNING only works for the last INSERT in a multi-insert, so re-select)
    SELECT group_id INTO comms_admin_group_id FROM app.groups WHERE group_name = 'role.comms.admin' LIMIT 1;
    SELECT group_id INTO comms_auditor_group_id FROM app.groups WHERE group_name = 'role.comms.auditor' LIMIT 1;
    SELECT group_id INTO comms_moderator_group_id FROM app.groups WHERE group_name = 'role.comms.moderator' LIMIT 1;
    SELECT group_id INTO comms_global_moderator_group_id FROM app.groups WHERE group_name = 'role.comms.globalModerator' LIMIT 1;

    IF comms_admin_group_id IS NULL
       OR comms_auditor_group_id IS NULL
       OR comms_moderator_group_id IS NULL
       OR comms_global_moderator_group_id IS NULL THEN
        RAISE EXCEPTION 'Communications role seed failed: a role.comms group is missing.';
    END IF;

    -- Drop stale comms grants so a checksum re-run matches the golden-master sets.
    DELETE FROM app.group_permissions AS gp
    USING app.groups AS g
    WHERE gp.group_id = g.group_id
      AND g.group_name IN (
          'sysadmins',
          'role.comms.admin',
          'role.comms.auditor',
          'role.comms.moderator',
          'role.comms.globalModerator',
          'role.users.registered'
      )
      AND gp.permission_key LIKE 'comms:%';

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, p.permission_key, sys_user_id
    FROM app.groups AS g
    CROSS JOIN app.permissions AS p
    WHERE g.group_name = 'sysadmins'
      AND p.module = 'comms'
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT comms_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE module = 'comms'
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT comms_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'comms:module:access',
        'comms:channels:read:all',
        'comms:settings:access',
        'comms:settings:read:all'
    )
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT comms_moderator_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'comms:module:access',
        'comms:channels:moderate:all'
    )
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT comms_global_moderator_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'comms:module:access',
        'comms:channels:read:all',
        'comms:channels:moderate:all'
    )
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT g.group_id, p.permission_key, sys_user_id
    FROM app.groups AS g
    CROSS JOIN app.permissions AS p
    WHERE g.group_name = 'role.users.registered'
      AND p.permission_key = 'comms:module:access'
    ON CONFLICT DO NOTHING;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions AS gp
    JOIN app.groups AS g ON g.group_id = gp.group_id
    WHERE g.group_name = 'sysadmins'
      AND gp.permission_key LIKE 'comms:%';
    IF granted_count <> 12 THEN
        RAISE EXCEPTION 'Communications permission grant failed: expected 12 grants for sysadmins, found %', granted_count;
    END IF;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions AS gp
    WHERE gp.group_id = comms_admin_group_id
      AND gp.permission_key LIKE 'comms:%';
    IF granted_count <> 12 THEN
        RAISE EXCEPTION 'Communications permission grant failed: expected 12 grants for role.comms.admin, found %', granted_count;
    END IF;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions AS gp
    WHERE gp.group_id = comms_auditor_group_id
      AND gp.permission_key LIKE 'comms:%';
    IF granted_count <> 4 THEN
        RAISE EXCEPTION 'Communications permission grant failed: expected 4 grants for role.comms.auditor, found %', granted_count;
    END IF;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions AS gp
    WHERE gp.group_id = comms_moderator_group_id
      AND gp.permission_key LIKE 'comms:%';
    IF granted_count <> 2 THEN
        RAISE EXCEPTION 'Communications permission grant failed: expected 2 grants for role.comms.moderator, found %', granted_count;
    END IF;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions AS gp
    WHERE gp.group_id = comms_global_moderator_group_id
      AND gp.permission_key LIKE 'comms:%';
    IF granted_count <> 3 THEN
        RAISE EXCEPTION 'Communications permission grant failed: expected 3 grants for role.comms.globalModerator, found %', granted_count;
    END IF;

    SELECT COUNT(*) INTO granted_count
    FROM app.group_permissions AS gp
    JOIN app.groups AS g ON g.group_id = gp.group_id
    WHERE g.group_name = 'role.users.registered'
      AND gp.permission_key LIKE 'comms:%';
    IF granted_count <> 1 THEN
        RAISE EXCEPTION 'Communications permission grant failed: expected 1 comms grant for role.users.registered, found %', granted_count;
    END IF;
END $$;

-- Rename chats.module.enabled to comms.module.enabled and keep the operator value.
-- Product-owned columns are refreshed by the INSERT below and never write value.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM app.app_settings
        WHERE section_path = 'Application.System.Modules'
          AND setting_name = 'chats.module.enabled'
          AND environment = 'all'
    ) AND NOT EXISTS (
        SELECT 1 FROM app.app_settings
        WHERE section_path = 'Application.System.Modules'
          AND setting_name = 'comms.module.enabled'
          AND environment = 'all'
    ) THEN
        UPDATE app.app_settings
        SET setting_name = 'comms.module.enabled'
        WHERE section_path = 'Application.System.Modules'
          AND setting_name = 'chats.module.enabled'
          AND environment = 'all';
    ELSIF EXISTS (
        SELECT 1 FROM app.app_settings
        WHERE section_path = 'Application.System.Modules'
          AND setting_name = 'chats.module.enabled'
          AND environment = 'all'
    ) AND EXISTS (
        SELECT 1 FROM app.app_settings
        WHERE section_path = 'Application.System.Modules'
          AND setting_name = 'comms.module.enabled'
          AND environment = 'all'
    ) THEN
        DELETE FROM app.app_settings
        WHERE section_path = 'Application.System.Modules'
          AND setting_name = 'chats.module.enabled'
          AND environment = 'all';
    END IF;
END $$;

INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES (
    'Application.System.Modules',
    'comms.module.enabled',
    'all',
    'true',
    '{"type":"boolean"}',
    'true',
    'Enable Communications module in this installation. When disabled, the Communications module is turned off for all users (contextual entity chats in Work stay unaffected).',
    true
)
ON CONFLICT (section_path, setting_name, environment) DO UPDATE SET
    validation_schema = EXCLUDED.validation_schema,
    default_value = EXCLUDED.default_value,
    description = EXCLUDED.description,
    is_public = EXCLUDED.is_public;

UPDATE app.app_settings
SET validation_schema = '{"type":"string","enum":["catalog","about","work","comms","knowledgebase","ar"]}'::jsonb
WHERE section_path = 'Application.System.Modules'
  AND setting_name = 'default.module.registered.users'
  AND environment = 'all';

-- "chats" is no longer a valid landing slug. Leave every other operator choice alone.
UPDATE app.app_settings
SET value = '"comms"'::jsonb
WHERE section_path = 'Application.System.Modules'
  AND setting_name = 'default.module.registered.users'
  AND environment = 'all'
  AND value = '"chats"'::jsonb;

-- defaultLandingModule is stored on app.users_standard_profiles.preferences.
UPDATE app.users_standard_profiles
SET preferences = jsonb_set(preferences, '{defaultLandingModule}', '"comms"'::jsonb)
WHERE jsonb_typeof(preferences) = 'object'
  AND preferences->>'defaultLandingModule' = 'chats';

INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES (
    'Communications',
    'allow.all.registered.to.create.channels',
    'all',
    'false',
    '{"type":"boolean"}',
    'false',
    'When true any registered user with Communications module access can create a new communications channel and become its owner. When false channel creation requires comms:channels:create.',
    true
)
ON CONFLICT (section_path, setting_name, environment) DO UPDATE SET
    validation_schema = EXCLUDED.validation_schema,
    default_value = EXCLUDED.default_value,
    description = EXCLUDED.description,
    is_public = EXCLUDED.is_public;

INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES (
    'Communications',
    'allow.staff.to.create.channels',
    'all',
    'false',
    '{"type":"boolean"}',
    'false',
    'When true, a user with is_staff and Communications module access can create a communications channel and become its owner. Announcement channels still require comms:channels:announcements:create.',
    true
)
ON CONFLICT (section_path, setting_name, environment) DO UPDATE SET
    validation_schema = EXCLUDED.validation_schema,
    default_value = EXCLUDED.default_value,
    description = EXCLUDED.description,
    is_public = EXCLUDED.is_public;

INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES
    ('Communications.Moderation', 'edit.window.minutes', 'all', '0', '{"type":"integer","minimum":0,"maximum":43200}', '0', 'Author edit and delete time window in minutes (0–43200) for channel members and Work contextual entity chats. 0 leaves the window open without a time limit. Direct conversations never have an edit window. Channel owners and moderators with comms:channels:moderate:all are exempt on their own channel messages.', false),
    ('Communications.Moderation', 'channel.moderation.enabled', 'all', 'true', '{"type":"boolean"}', 'true', 'When true, channel owners and moderators with comms:channels:moderate:all may soft-delete another member''s message in a channel with a recorded moderation marker. When false, deleting another user''s message in a channel is disabled for everyone (including owners and moderators). Direct conversations never allow moderating another participant''s message.', false)
ON CONFLICT (section_path, setting_name, environment) DO UPDATE SET
    validation_schema = EXCLUDED.validation_schema,
    default_value = EXCLUDED.default_value,
    description = EXCLUDED.description,
    is_public = EXCLUDED.is_public;

-- One emoji per user per message. Replace the primary key only while it still
-- includes emoji. A second run leaves (message_id, user_id) in place. Existing
-- reaction rows are not deleted or rewritten. Duplicate (message_id, user_id)
-- rows make ADD PRIMARY KEY fail.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM pg_constraint AS c
        JOIN pg_attribute AS a
            ON a.attrelid = c.conrelid
           AND a.attnum = ANY (c.conkey)
        WHERE c.contype = 'p'
          AND c.conrelid = 'app.comm_message_reactions'::regclass
          AND a.attname = 'emoji'
    ) THEN
        ALTER TABLE app.comm_message_reactions
            DROP CONSTRAINT comm_message_reactions_pkey;
        ALTER TABLE app.comm_message_reactions
            ADD CONSTRAINT comm_message_reactions_pkey
            PRIMARY KEY (message_id, user_id);
    END IF;
END $$;

COMMENT ON TABLE app.comm_message_reactions IS
    'One emoji reaction per user per communication message.';

-- Appended last so attnum matches CREATE TABLE in db/init/05_tables.sql.
-- Direct and entity memberships stay 0 and are not sorted by shelf_order.
ALTER TABLE app.comm_conversation_members
    ADD COLUMN IF NOT EXISTS shelf_order INTEGER NOT NULL DEFAULT 0;

COMMENT ON TABLE app.comm_conversation_members IS
    'Conversation membership and per-user read cursors. Notification mute state lives in app.user_notification_mutes. For channels the row is sidebar shelf membership and read cursors; shelf_order is that user''s personal channel order on the sidebar shelf. Channel access is governed by app.entity_acl for entity_type = ''comm_channel''.';
COMMENT ON COLUMN app.comm_conversation_members.shelf_order IS
    'Personal channel order on one user''s sidebar shelf. Lower comes first. Direct and entity memberships stay 0 and are not sorted by this column.';

-- Number each user's channel memberships 1..n by latest activity only while
-- that user has no channel membership with shelf_order <> 0. A second run
-- does not reshuffle a user who already has a non-zero channel shelf_order.
UPDATE app.comm_conversation_members AS m
SET shelf_order = ranked.shelf_order
FROM (
    SELECT
        membership.conversation_id,
        membership.user_id,
        ROW_NUMBER() OVER (
            PARTITION BY membership.user_id
            ORDER BY COALESCE(c.last_message_at, c.created_at) DESC, c.id DESC
        )::integer AS shelf_order
    FROM app.comm_conversation_members AS membership
    JOIN app.comm_conversations AS c
        ON c.id = membership.conversation_id
    WHERE c.kind = 'channel'::app.comm_conversation_kind
      AND NOT EXISTS (
            SELECT 1
            FROM app.comm_conversation_members AS held
            JOIN app.comm_conversations AS held_conversation
                ON held_conversation.id = held.conversation_id
            WHERE held.user_id = membership.user_id
              AND held_conversation.kind = 'channel'::app.comm_conversation_kind
              AND held.shelf_order <> 0
      )
) AS ranked
WHERE m.conversation_id = ranked.conversation_id
  AND m.user_id = ranked.user_id;

-- Replaces the column comment above. Channel order, and after a direct move that user's direct order.
COMMENT ON COLUMN app.comm_conversation_members.shelf_order IS
    'Personal channel order, and after the caller moves a direct, that user''s direct order. Lower comes first. Entity memberships stay 0.';

INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES (
    'KnowledgeBase',
    'allow.staff.to.create.trees',
    'all',
    'false',
    '{"type":"boolean"}',
    'false',
    'When true a member of the system organization who can enter the KB module can create a new KB tree and become its owner. When false, those accounts need kb:trees:create or allow.all.registered.to.create.trees.',
    true
)
ON CONFLICT (section_path, setting_name, environment) DO UPDATE SET
    validation_schema = EXCLUDED.validation_schema,
    default_value = EXCLUDED.default_value,
    description = EXCLUDED.description,
    is_public = EXCLUDED.is_public;

-- Bot staff flag. Appended last so attnum matches CREATE TABLE in db/init/05_tables.sql.
ALTER TABLE app.users_bot_profiles
    ADD COLUMN IF NOT EXISTS is_staff BOOLEAN NOT NULL DEFAULT false;

COMMENT ON COLUMN app.users_bot_profiles.is_staff IS
  'True when the bot is staff. Allowed only when accountable_user_id belongs to the system organization. Reset to false when that organization is missing or is not the system organization.';

-- is_staff is allowed only while the accountable user belongs to the system
-- organization. Changing accountable_user_id away from that organization while
-- is_staff is already true clears the flag; every other attempt to set it
-- raises check_violation.
CREATE OR REPLACE FUNCTION app.tgr_users_bot_profiles_staff_guard()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
  IF NEW.is_staff = true AND NOT EXISTS (
    SELECT 1
    FROM app.organization_staff os
    JOIN app.organizations o ON o.org_id = os.org_id
    WHERE os.user_id = NEW.accountable_user_id
      AND o.is_system = true
  ) THEN
    IF TG_OP = 'UPDATE'
       AND OLD.is_staff = true
       AND NEW.accountable_user_id IS DISTINCT FROM OLD.accountable_user_id THEN
      NEW.is_staff := false;
    ELSE
      RAISE EXCEPTION 'bot may only have is_staff when its organization is the system organization'
        USING ERRCODE = 'check_violation';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;

COMMENT ON FUNCTION app.tgr_users_bot_profiles_staff_guard() IS
  'BEFORE INSERT OR UPDATE OF is_staff, accountable_user_id on app.users_bot_profiles. is_staff may be true only when accountable_user_id belongs to the system organization. An update that changes accountable_user_id while is_staff is already true resets is_staff to false. Any other attempt raises check_violation.';

DROP TRIGGER IF EXISTS tgr_users_bot_profiles_staff_guard ON app.users_bot_profiles;
CREATE TRIGGER tgr_users_bot_profiles_staff_guard
  BEFORE INSERT OR UPDATE OF is_staff, accountable_user_id ON app.users_bot_profiles
  FOR EACH ROW
  EXECUTE FUNCTION app.tgr_users_bot_profiles_staff_guard();

CREATE OR REPLACE FUNCTION app.sync_bot_org_membership(root_user_id uuid)
RETURNS void
LANGUAGE plpgsql
AS $$
DECLARE
  v_org_id uuid;
  v_added_by uuid;
  v_actor_raw text;
  bot_ids uuid[];
BEGIN
  PERFORM set_config('app.org_staff_bot_sync', '1', true);

  WITH RECURSIVE descendants AS (
    SELECT bp.user_id,
           ARRAY[root_user_id, bp.user_id] AS path,
           1 AS depth
    FROM app.users_bot_profiles bp
    WHERE bp.accountable_user_id = root_user_id
    UNION ALL
    SELECT bp.user_id,
           d.path || bp.user_id,
           d.depth + 1
    FROM app.users_bot_profiles bp
    JOIN descendants d ON bp.accountable_user_id = d.user_id
    WHERE d.depth < 16
      AND NOT (bp.user_id = ANY (d.path))
  )
  SELECT COALESCE(array_agg(DISTINCT user_id), ARRAY[]::uuid[])
  INTO bot_ids
  FROM descendants;

  DELETE FROM app.organization_staff
  WHERE user_id = ANY (bot_ids);

  SELECT os.org_id, os.added_by
  INTO v_org_id, v_added_by
  FROM app.organization_staff os
  WHERE os.user_id = root_user_id;

  IF v_org_id IS NOT NULL THEN
    v_actor_raw := current_setting('app.org_staff_actor', true);
    IF v_actor_raw IS NOT NULL AND btrim(v_actor_raw) <> '' THEN
      BEGIN
        v_added_by := v_actor_raw::uuid;
      EXCEPTION
        WHEN invalid_text_representation THEN
          NULL; -- keep accountable user's added_by
      END;
    END IF;

    INSERT INTO app.organization_staff (org_id, user_id, added_by)
    SELECT v_org_id, b.bot_id, COALESCE(v_added_by, root_user_id)
    FROM unnest(bot_ids) AS b(bot_id)
    ON CONFLICT (user_id) DO NOTHING;
  END IF;

  -- Staff on a bot follows the system organization only. A missing membership
  -- or any other organization clears the flag on the bots just rewritten.
  IF v_org_id IS NULL OR NOT EXISTS (
    SELECT 1
    FROM app.organizations o
    WHERE o.org_id = v_org_id
      AND o.is_system = true
  ) THEN
    UPDATE app.users_bot_profiles
    SET is_staff = false
    WHERE user_id = ANY (bot_ids)
      AND is_staff = true;
  END IF;

  PERFORM set_config('app.org_staff_bot_sync', '', true);
END;
$$;

COMMENT ON FUNCTION app.sync_bot_org_membership(uuid) IS
  'Sets app.org_staff_bot_sync, deletes organization_staff for every descendant bot of root_user_id (accountable_user_id walk, depth 16, cycle-safe), then if root has a membership inserts the same org_id for each of those bots. When that organization is missing or is not the system organization, sets is_staff false on those bots. Clears the bot-sync flag immediately after.';

-- Move notification mute off conversation membership. is_muted = true on a
-- direct or channel membership becomes a user_notification_mutes row
-- (subject_type conversation, subject_id the conversation). Entity memberships
-- are not copied. The column is then dropped. A second run finds the column
-- gone and does nothing. app.comm_call_participants.is_muted is not touched.
DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'comm_conversation_members'
          AND column_name = 'is_muted'
    ) THEN
        INSERT INTO app.user_notification_mutes (
            user_id,
            subject_type,
            subject_id,
            subject_number,
            subject_title
        )
        SELECT
            m.user_id,
            'conversation',
            m.conversation_id,
            c.channel_number,
            CASE
                WHEN c.kind = 'channel'::app.comm_conversation_kind THEN c.topic
                ELSE c.title
            END
        FROM app.comm_conversation_members AS m
        JOIN app.comm_conversations AS c
            ON c.id = m.conversation_id
        WHERE m.is_muted = true
          AND c.kind <> 'entity'::app.comm_conversation_kind
        ON CONFLICT DO NOTHING;

        ALTER TABLE app.comm_conversation_members DROP COLUMN IF EXISTS is_muted;
    END IF;
END $$;

-- users.bot.get, users.bot.create, and users.bot.update match db/init/17_process_procedures.sql,
-- including is_staff on get and optional is_staff on create and update.
INSERT INTO app.process_procedures (
    id, procedure_key, object_key, action, activity_type,
    payload_format, schema_version, name, description,
    input_schema, output_schema, is_system
) VALUES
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
    "key": "is_staff",
    "type": "boolean",
    "label": {
      "english": "Staff member",
      "russian": "Сотрудник"
    },
    "description": {
      "english": "True only for bots in the system organization that were explicitly granted staff access.",
      "russian": "Истина только для ботов системной организации, которым явно предоставлен доступ сотрудника."
    },
    "example": false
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
    "key": "is_staff",
    "type": "boolean",
    "required": false,
    "source": "both",
    "label": {
      "english": "Staff member",
      "russian": "Сотрудник"
    },
    "description": {
      "english": "Whether the new bot is a staff member. Defaults to false. True is allowed only for a bot in the system organization.",
      "russian": "Является ли новый бот сотрудником. По умолчанию false. Значение true допустимо только для бота в системной организации."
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
    "key": "is_staff",
    "type": "boolean",
    "required": false,
    "source": "both",
    "label": {
      "english": "Staff member",
      "russian": "Сотрудник"
    },
    "description": {
      "english": "Whether the bot is a staff member. Defaults to false. True is allowed only for a bot in the system organization and is written only when this input is present.",
      "russian": "Является ли бот сотрудником. По умолчанию false. Значение true допустимо только для бота в системной организации и записывается только если это поле передано."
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
        'm_0.29.12',
        'Adds app.comm_subscriptions (per-user channel and channel-thread watches, cascaded with the conversation or user) with idx_comm_subscriptions_scope and idx_comm_subscriptions_conversation_user. Adds idx_comm_messages_body_trgm on lower(app.comm_messages.body) for non-empty live messages. comm.message schema version 1 adds optional thread_root_id, thread_root_author_id, and message_kind and keeps introduced_in 0.28.2. Seeds notification templates comm.chat.direct_message, comm.chat.thread_reply, comm.chat.channel_message, and comm.chat.system_alert. Seeds retention.days.comm_direct and retention.days.comm_channel (default 0, keep indefinitely) and Communications.Moderation edit.window.minutes (default 0) and channel.moderation.enabled (default true) without overwriting existing values. Schedules comm-retention-cleanup daily at 03:47 to enqueue comm.retention-cleanup. Deletes legacy channel rows while visibility still exists, drops the legacy channel columns and app.comm_channel_visibility, shrinks topic to VARCHAR(100), and appends channel_number, owner_user_id, and channel_mode with the channel number sequence, immutability trigger, and channel indexes. Replaces chats:* permissions with twelve comms:* keys, seeds role.comms.admin, role.comms.auditor, role.comms.moderator, and role.comms.globalModerator, and grants comms:module:access only to role.users.registered. Renames chats.module.enabled to comms.module.enabled without overwriting value, maps a stored default module and defaultLandingModule of chats to comms, and seeds Communications allow.all.registered.to.create.channels without overwriting value. app.comm_message_reactions primary key becomes (message_id, user_id); existing reaction rows are not deleted or rewritten. Adds app.comm_conversation_members.shelf_order INTEGER NOT NULL DEFAULT 0 as the personal channel order on one user sidebar shelf and backfills each user''s channel memberships 1..n by latest activity only when that user has no channel membership with shelf_order other than 0, leaving direct and entity rows at 0. Seeds public KnowledgeBase allow.staff.to.create.trees (boolean, default false) without overwriting an existing value. Adds app.users_bot_profiles.is_staff BOOLEAN NOT NULL DEFAULT false and tgr_users_bot_profiles_staff_guard so a bot may have is_staff only when the accountable user belongs to the system organization, and resets is_staff when that user changes away from the system organization. Replaces app.sync_bot_org_membership so descendant bots lose is_staff when the organization is missing or is not the system organization. users.bot schema version 1 adds optional is_staff and keeps introduced_in 0.28.13. Copies is_muted true rows on non-entity app.comm_conversation_members into app.user_notification_mutes and drops is_muted. comm.chat.thread_reply Russian wording uses ветка. Upserts process procedures users.bot.get, users.bot.create, and users.bot.update so get writes is_staff and create and update accept optional is_staff.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.29.12', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
