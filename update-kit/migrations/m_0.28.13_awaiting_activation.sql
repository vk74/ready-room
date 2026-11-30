-- Version: 0.28.13
-- Description: Add awaiting_activation to app.account_status after pending so a self-registered standard account waits for an administrator before it can sign in. Replace app.instance registration consent columns with license and service agreement columns and schedule the monthly instance-pulse job. app.users gains object_version INTEGER NOT NULL DEFAULT 1 with chk_users_object_version_min CHECK (object_version >= 1). Register event domain users, objects users.user and users.bot at schema version 1, and 25 event types. Seed service:requests:delete:all and work:settings permissions, grant them to the service and services-admin roles, seed Work.Retention retention periods, and schedule work-retention-cleanup daily at 03:42.
-- Backend file: m_0.28.13_awaiting_activation.sql
-- Destructive-affects: COLUMN app.instance.registration_accepted; COLUMN app.instance.telemetry_accepted; COLUMN app.instance.consented_at; COLUMN app.instance.last_registration_outcome
-- Destructive-data-loss: values of app.instance.registration_accepted, app.instance.telemetry_accepted, and app.instance.consented_at (migrated into license_accepted, license_accepted_at, service_accepted, and service_updated_at before drop)
--
-- Changes in v0.28.13:
-- - app.account_status gains awaiting_activation, appended after pending.
-- - schema_version set to 0.28.13.
-- - app.instance replaces registration_accepted, telemetry_accepted, and consented_at with license_accepted, license_version, license_accepted_at, service_accepted, service_version, service_updated_at, and sent_pulse_count. last_registration_outcome widens to VARCHAR(32). Existing consent values are copied into the new columns before the old columns are dropped.
-- - chk_instance_registration_data and chk_instance_service_agreement replace the old consent check. app.tgr_instance_protect_instance_id protects license_accepted, organization_name, and region once the license is accepted.
-- - pg_cron job instance-pulse is scheduled (15 4 1 * *) to enqueue system.instance-pulse when license_accepted is true.
-- - app.users gains object_version INTEGER NOT NULL DEFAULT 1 with chk_users_object_version_min CHECK (object_version >= 1).
-- - Register event domain users, objects users.user and users.bot at schema version 1, and 25 event types.
-- - users.user core_schema preferred_language, user_timezone, and preferred_date_time_format accept null. preferred_language enum includes null so an account that inherits the system locale can publish a snapshot.
-- - Seed permission service:requests:delete:all (module service) and work:settings:access, work:settings:read:all, work:settings:update:all (module work).
-- - Grant the four new permissions to sysadmins; service:requests:delete:all and work:settings:access, work:settings:read:all, work:settings:update:all to role.service.practiceManager; service:requests:delete:all to role.service.coordinator; work:settings:access and work:settings:read:all to role.service.auditor; service:requests:read:all, service:requests:delete:all, and the three work:settings permissions to role.adminServices.admin.
-- - Seed Work.Retention retention.days.service_request, retention.days.manual_task, retention.days.approval, and retention.days.acceptance (default 365 days) without overwriting an existing value.
-- - Schedule pg_cron job work-retention-cleanup (42 3 * * *) to enqueue work.retention-cleanup.
-- The new label is not referenced again in this transaction. PostgreSQL exposes an added enum value only after commit.

BEGIN;

ALTER TYPE app.account_status ADD VALUE IF NOT EXISTS 'awaiting_activation';

ALTER TABLE app.instance
    ALTER COLUMN last_registration_outcome TYPE VARCHAR(32),
    ADD COLUMN IF NOT EXISTS license_accepted BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS license_version VARCHAR(32),
    ADD COLUMN IF NOT EXISTS license_accepted_at TIMESTAMP WITH TIME ZONE,
    ADD COLUMN IF NOT EXISTS service_accepted BOOLEAN NOT NULL DEFAULT false,
    ADD COLUMN IF NOT EXISTS service_version VARCHAR(32),
    ADD COLUMN IF NOT EXISTS service_updated_at TIMESTAMP WITH TIME ZONE,
    ADD COLUMN IF NOT EXISTS sent_pulse_count BIGINT NOT NULL DEFAULT 0;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'instance_sent_pulse_count_check'
          AND conrelid = 'app.instance'::regclass
    ) THEN
        ALTER TABLE app.instance
            ADD CONSTRAINT instance_sent_pulse_count_check
            CHECK (sent_pulse_count >= 0);
    END IF;
END $$;

CREATE OR REPLACE FUNCTION app.tgr_instance_protect_instance_id()
RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  IF OLD.instance_id IS DISTINCT FROM NEW.instance_id THEN
    RAISE EXCEPTION 'instance_id must not be changed after installation';
  END IF;
  IF OLD.deployed_at IS DISTINCT FROM NEW.deployed_at THEN
    RAISE EXCEPTION 'deployed_at must not be changed after installation';
  END IF;
  IF OLD.license_accepted = true THEN
    IF NEW.license_accepted IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'license_accepted must not be reverted once accepted';
    END IF;
    IF btrim(COALESCE(NEW.organization_name, '')) = '' THEN
      RAISE EXCEPTION 'organization_name must not be cleared once license is accepted';
    END IF;
    IF NEW.region IS NULL OR NEW.region NOT IN ('KZ', 'RU', 'ROW') THEN
      RAISE EXCEPTION 'region must not be cleared once license is accepted';
    END IF;
  END IF;
  RETURN NEW;
END $$;

ALTER TABLE app.instance DROP CONSTRAINT IF EXISTS chk_instance_registration_data;
ALTER TABLE app.instance DROP CONSTRAINT IF EXISTS chk_instance_service_agreement;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1 FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'instance'
          AND column_name = 'registration_accepted'
    ) THEN
        EXECUTE $sql$
            UPDATE app.instance
               SET license_accepted = COALESCE(registration_accepted, false),
                   license_version = CASE WHEN COALESCE(registration_accepted, false) THEN '2.0' ELSE NULL END,
                   license_accepted_at = CASE WHEN COALESCE(registration_accepted, false) THEN COALESCE(consented_at, NOW()) ELSE NULL END,
                   service_accepted = COALESCE(telemetry_accepted, false),
                   service_version = CASE WHEN COALESCE(telemetry_accepted, false) THEN '1.0' ELSE NULL END,
                   service_updated_at = CASE WHEN COALESCE(telemetry_accepted, false) THEN COALESCE(consented_at, NOW()) ELSE NULL END,
                   sent_pulse_count = CASE
                       WHEN sent_pulse_count > 0 THEN sent_pulse_count
                       WHEN COALESCE(registration_accepted, false) THEN 1
                       ELSE 0
                   END
             WHERE id = 1
        $sql$;
    END IF;
END $$;

ALTER TABLE app.instance
    DROP COLUMN IF EXISTS registration_accepted,
    DROP COLUMN IF EXISTS telemetry_accepted,
    DROP COLUMN IF EXISTS consented_at;

ALTER TABLE app.instance
    ADD CONSTRAINT chk_instance_registration_data CHECK (
        (
            NOT license_accepted
            AND license_version IS NULL
            AND license_accepted_at IS NULL
        ) OR (
            license_accepted
            AND btrim(COALESCE(license_version, '')) <> ''
            AND license_accepted_at IS NOT NULL
            AND btrim(COALESCE(organization_name, '')) <> ''
            AND region IN ('KZ', 'RU', 'ROW')
        )
    ),
    ADD CONSTRAINT chk_instance_service_agreement CHECK (
        (NOT service_accepted) OR (
            btrim(COALESCE(service_version, '')) <> ''
            AND service_updated_at IS NOT NULL
        )
    );

DO $$
BEGIN
    PERFORM cron.unschedule('instance-pulse');
EXCEPTION WHEN OTHERS THEN
    NULL;
END $$;

SELECT cron.schedule(
    'instance-pulse',
    '15 4 1 * *',
    $$INSERT INTO app.worker_jobs (job_type, payload) SELECT 'system.instance-pulse', '{}'::jsonb FROM app.instance WHERE id = 1 AND license_accepted = true$$
);

-- app.users.object_version and the users events library.
ALTER TABLE app.users
    ADD COLUMN IF NOT EXISTS object_version INTEGER NOT NULL DEFAULT 1;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_users_object_version_min'
          AND conrelid = 'app.users'::regclass
    ) THEN
        ALTER TABLE app.users
            ADD CONSTRAINT chk_users_object_version_min
            CHECK (object_version >= 1);
    END IF;
END $$;

COMMENT ON COLUMN app.users.object_version IS 'Monotonic version of the account row for the event bus (1 on creation, incremented by 1 on every published account event). Checked >= 1 by chk_users_object_version_min.';
COMMENT ON CONSTRAINT chk_users_object_version_min ON app.users IS 'Object version starts at 1 and increments on every published event.';

INSERT INTO app.event_domains (domain, module, name, description)
VALUES (
    'users',
    'users',
    '{"english":"Users","russian":"Пользователи"}'::jsonb,
    '{"english":"Lifecycle, profile, hierarchy, credential, session, and security events for standard, system, and bot user accounts.","russian":"События жизненного цикла, профиля, оргструктуры, учётных данных, сессий и безопасности для стандартных, системных и бот-учётных записей."}'::jsonb
)
ON CONFLICT (domain) DO UPDATE SET
    module = EXCLUDED.module,
    name = EXCLUDED.name,
    description = EXCLUDED.description;

INSERT INTO app.event_objects (
    object_key, domain, object_name, has_custom, name, description
) VALUES (
    'users.user',
    'users',
    'user',
    true,
    '{"english":"User account","russian":"Учётная запись пользователя"}'::jsonb,
    '{"english":"A standard or system user account in app.users and app.users_standard_profiles, including custom fields of the user profile form.","russian":"Стандартная или системная учётная запись в app.users и app.users_standard_profiles, включая кастомные поля динамической формы профиля пользователя."}'::jsonb
)
ON CONFLICT (object_key) DO UPDATE SET
    domain = EXCLUDED.domain,
    object_name = EXCLUDED.object_name,
    has_custom = EXCLUDED.has_custom,
    name = EXCLUDED.name,
    description = EXCLUDED.description;

INSERT INTO app.event_objects (
    object_key, domain, object_name, has_custom, name, description
) VALUES (
    'users.bot',
    'users',
    'bot',
    false,
    '{"english":"Bot account","russian":"Учётная запись бота"}'::jsonb,
    '{"english":"A bot account in app.users and app.users_bot_profiles, including its accountable user, derived organization, active API key metadata, and webhook notification channel settings.","russian":"Учётная запись бота в app.users и app.users_bot_profiles, включая ответственного пользователя, производную организацию, метаданные активного API-ключа и настройки вебхук-канала уведомлений."}'::jsonb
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
        "integer",
        "null"
      ],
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
    }
  }
}
$users_user_schema$::jsonb,
    $users_user_example${"username":"a.ivanova","account_type":"standard","account_status":"active","email":"a.ivanova@example.com","first_name":"Anna","middle_name":"Petrovna","last_name":"Ivanova","display_name":"Anna Ivanova","mobile_phone":"+77011234567","gender":"f","is_staff":true,"manager_user_id":"550e8400-e29b-41d4-a716-446655440010","organization_id":"550e8400-e29b-41d4-a716-446655440020","expires_at":null,"location_id":1,"preferred_language":"english","user_timezone":"GMT+5","preferred_date_time_format":"DD.MM.YYYY HH:mm","cookie_accepted":true,"user_agreement_accepted":true,"user_agreement_version":"1.0","token_version":1}$users_user_example$::jsonb,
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
    'users.user.created',
    'users.user',
    'created',
    'active',
    false,
    false,
    '{"english":"User account created","russian":"Учётная запись пользователя создана"}'::jsonb,
    '{"english":"A standard or system user account was created.","russian":"Создана стандартная или системная учётная запись пользователя."}'::jsonb,
    $users_user_created_desc${"english":"Published by the users module in the same transaction that inserts a standard or system account into app.users and app.users_standard_profiles. object_id is the new user id. object_version is 1. initiator_user_id is the account that created it.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. There is no changes block: the account is created, not changed.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая вставляет стандартную или системную учётную запись в app.users и app.users_standard_profiles. object_id — id новой учётной записи. object_version равен 1. initiator_user_id — учётная запись, которая её создала.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. Блока changes нет: учётная запись создаётся, а не изменяется.\n\nТипичные подписчики: аудит и уведомления."}$users_user_created_desc$::jsonb,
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
    'users.user.registered',
    'users.user',
    'registered',
    'active',
    false,
    false,
    '{"english":"User self-registered","russian":"Пользователь зарегистрировался самостоятельно"}'::jsonb,
    '{"english":"A user registered an account without an administrator.","russian":"Пользователь зарегистрировал учётную запись без администратора."}'::jsonb,
    $users_user_registered_desc${"english":"Published by the users module in the same transaction that inserts a standard account created by self-registration. object_id is the new user id. object_version is 1. initiator_user_id is the new account. The account cannot sign in until an administrator activates it, so account_status in core is awaiting_activation.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. There is no changes block: the account is created, not changed.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая вставляет стандартную учётную запись, созданную самостоятельной регистрацией. object_id — id новой учётной записи. object_version равен 1. initiator_user_id — новая учётная запись. Войти нельзя, пока администратор не активирует её, поэтому account_status в core равен awaiting_activation.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. Блока changes нет: учётная запись создаётся, а не изменяется.\n\nТипичные подписчики: аудит и уведомления."}$users_user_registered_desc$::jsonb,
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
    'users.user.status_changed',
    'users.user',
    'status_changed',
    'active',
    true,
    false,
    '{"english":"User account status changed","russian":"Статус учётной записи пользователя изменён"}'::jsonb,
    '{"english":"The status of a user account was changed.","russian":"Изменён статус учётной записи пользователя."}'::jsonb,
    $users_user_status_changed_desc${"english":"Published by the users module in the same transaction that changes account_status of a standard or system account. object_id is the user id. object_version is app.users.object_version after this change. initiator_user_id is the account that changed the status, or the system account when a scheduled job expires the account.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the core and custom attributes that differ, including account_status.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет account_status стандартной или системной учётной записи. object_id — id учётной записи. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила статус, или системная учётная запись, если срок истёк по заданию планировщика.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов core и custom, которые отличаются, включая account_status.\n\nТипичные подписчики: аудит и уведомления."}$users_user_status_changed_desc$::jsonb,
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
    'users.user.organization_changed',
    'users.user',
    'organization_changed',
    'active',
    true,
    false,
    '{"english":"User organization membership changed","russian":"Организация пользователя изменена"}'::jsonb,
    '{"english":"The organization of a user account was changed.","russian":"Изменена организация учётной записи пользователя."}'::jsonb,
    $users_user_organization_changed_desc${"english":"Published by the users module in the same transaction that changes organization_id of a standard or system account. object_id is the user id. object_version is app.users.object_version after this change. initiator_user_id is the account that changed the organization.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the core and custom attributes that differ, including organization_id.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет organization_id стандартной или системной учётной записи. object_id — id учётной записи. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила организацию.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов core и custom, которые отличаются, включая organization_id.\n\nТипичные подписчики: аудит и уведомления."}$users_user_organization_changed_desc$::jsonb,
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
    'users.user.manager_changed',
    'users.user',
    'manager_changed',
    'active',
    true,
    false,
    '{"english":"User manager changed","russian":"Руководитель пользователя изменён"}'::jsonb,
    '{"english":"The manager of a user account was changed.","russian":"Изменён руководитель учётной записи пользователя."}'::jsonb,
    $users_user_manager_changed_desc${"english":"Published by the users module in the same transaction that changes manager_user_id of a standard or system account. object_id is the user id. object_version is app.users.object_version after this change. initiator_user_id is the account that changed the manager.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the core and custom attributes that differ, including manager_user_id.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет manager_user_id стандартной или системной учётной записи. object_id — id учётной записи. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила руководителя.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов core и custom, которые отличаются, включая manager_user_id.\n\nТипичные подписчики: аудит и уведомления."}$users_user_manager_changed_desc$::jsonb,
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
    'users.user.updated',
    'users.user',
    'updated',
    'active',
    true,
    false,
    '{"english":"User account updated","russian":"Учётная запись пользователя изменена"}'::jsonb,
    '{"english":"A user account profile was updated.","russian":"Изменён профиль учётной записи пользователя."}'::jsonb,
    $users_user_updated_desc${"english":"Published by the users module in the same transaction that updates profile attributes of a standard or system account. object_id is the user id. object_version is app.users.object_version after this update. initiator_user_id is the account that saved the profile, either the user or an administrator.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the core and custom attributes that differ. An update that changes nothing is not published.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая обновляет атрибуты профиля стандартной или системной учётной записи. object_id — id учётной записи. object_version — значение app.users.object_version после этого обновления. initiator_user_id — учётная запись, которая сохранила профиль: сам пользователь или администратор.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов core и custom, которые отличаются. Обновление без отличий не публикуется.\n\nТипичные подписчики: аудит и уведомления."}$users_user_updated_desc$::jsonb,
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
    'users.user.password_changed',
    'users.user',
    'password_changed',
    'active',
    false,
    false,
    '{"english":"User changed own password","russian":"Пользователь сменил пароль"}'::jsonb,
    '{"english":"A user changed their own password.","russian":"Пользователь сменил свой пароль."}'::jsonb,
    $users_user_password_changed_desc${"english":"Published by the users module in the same transaction that stores a new password chosen by the account itself. object_id is the user id. object_version is app.users.object_version after this change. initiator_user_id is the account that changed its own password.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. The password and the password hash are not included. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users в той же транзакции, которая сохраняет новый пароль, выбранный самой учётной записью. object_id — id учётной записи. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила свой пароль.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. Пароль и хеш пароля не входят в событие. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_user_password_changed_desc$::jsonb,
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
    'users.user.password_reset',
    'users.user',
    'password_reset',
    'active',
    false,
    false,
    '{"english":"User password reset by administrator","russian":"Пароль пользователя сброшен администратором"}'::jsonb,
    '{"english":"An administrator reset a user password.","russian":"Администратор сбросил пароль пользователя."}'::jsonb,
    $users_user_password_reset_desc${"english":"Published by the users module in the same transaction that stores a password set by an administrator. object_id is the user id. object_version is app.users.object_version after the reset. initiator_user_id is the administrator who reset the password.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. The password and the password hash are not included. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users в той же транзакции, которая сохраняет пароль, заданный администратором. object_id — id учётной записи. object_version — значение app.users.object_version после сброса. initiator_user_id — администратор, который сбросил пароль.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. Пароль и хеш пароля не входят в событие. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_user_password_reset_desc$::jsonb,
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
    'users.user.consents_accepted',
    'users.user',
    'consents_accepted',
    'active',
    true,
    false,
    '{"english":"User consents accepted","russian":"Пользователь принял согласия"}'::jsonb,
    '{"english":"A user accepted cookie consent or the user agreement.","russian":"Пользователь принял согласие на cookie или пользовательское соглашение."}'::jsonb,
    $users_user_consents_accepted_desc${"english":"Published by the users module in the same transaction that records cookie consent or acceptance of the user agreement. object_id is the user id. object_version is app.users.object_version after this change. initiator_user_id is the account that accepted.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the attributes that differ, including cookie_accepted, user_agreement_accepted, and user_agreement_version when they differ.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая записывает согласие на cookie или принятие пользовательского соглашения. object_id — id учётной записи. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, которая приняла согласие.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов, которые отличаются, включая cookie_accepted, user_agreement_accepted и user_agreement_version, если они изменились.\n\nТипичные подписчики: аудит и уведомления."}$users_user_consents_accepted_desc$::jsonb,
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
    'users.user.signed_in',
    'users.user',
    'signed_in',
    'active',
    false,
    false,
    '{"english":"User signed in","russian":"Пользователь вошёл в систему"}'::jsonb,
    '{"english":"A user signed in.","russian":"Пользователь вошёл в систему."}'::jsonb,
    $users_user_signed_in_desc${"english":"Published by the users module when a standard or system account signs in successfully. object_id is the user id. object_version is app.users.object_version after this event. initiator_user_id is the account that signed in.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. There is no changes block: sign-in does not report a field diff.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users, когда стандартная или системная учётная запись успешно входит в систему. object_id — id учётной записи. object_version — значение app.users.object_version после этого события. initiator_user_id — учётная запись, которая вошла.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. Блока changes нет: вход не сообщает разницу полей.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_user_signed_in_desc$::jsonb,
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
    'users.user.signed_out',
    'users.user',
    'signed_out',
    'active',
    false,
    false,
    '{"english":"User signed out","russian":"Пользователь вышел из системы"}'::jsonb,
    '{"english":"A user signed out.","russian":"Пользователь вышел из системы."}'::jsonb,
    $users_user_signed_out_desc${"english":"Published by the users module when a standard or system account signs out. object_id is the user id. object_version is app.users.object_version after this event. initiator_user_id is the account that signed out.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. There is no changes block: sign-out does not report a field diff.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users, когда стандартная или системная учётная запись выходит из системы. object_id — id учётной записи. object_version — значение app.users.object_version после этого события. initiator_user_id — учётная запись, которая вышла.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. Блока changes нет: выход не сообщает разницу полей.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_user_signed_out_desc$::jsonb,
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
    'users.user.login_locked',
    'users.user',
    'login_locked',
    'active',
    false,
    false,
    '{"english":"User sign-in locked after failed attempts","russian":"Вход пользователя временно заблокирован после неудачных попыток"}'::jsonb,
    '{"english":"Sign-in was locked after repeated failed attempts.","russian":"Вход временно заблокирован после повторных неудачных попыток."}'::jsonb,
    $users_user_login_locked_desc${"english":"Published by the users module when sign-in for a standard or system account is locked after repeated failed attempts. object_id is the user id. object_version is app.users.object_version after the lock. initiator_user_id is the account that was locked.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. Failed-attempt counters and the password are not included. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users, когда вход стандартной или системной учётной записи блокируется после повторных неудачных попыток. object_id — id учётной записи. object_version — значение app.users.object_version после блокировки. initiator_user_id — учётная запись, вход которой заблокирован.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. Счётчики неудачных попыток и пароль не входят в событие. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_user_login_locked_desc$::jsonb,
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
    'users.user.sessions_revoked',
    'users.user',
    'sessions_revoked',
    'active',
    false,
    false,
    '{"english":"User sessions revoked on token reuse","russian":"Сессии пользователя отозваны при обнаружении повтора токена"}'::jsonb,
    '{"english":"User sessions were revoked after a refresh token was reused.","russian":"Сессии пользователя отозваны после повторного использования токена обновления."}'::jsonb,
    $users_user_sessions_revoked_desc${"english":"Published by the users module in the same transaction that revokes the account sessions because a refresh token was reused. object_id is the user id. object_version is app.users.object_version after the revocation. initiator_user_id is the account whose sessions were revoked.\n\ncore carries the full account snapshot: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom carries the administrator-defined fields of the user profile form: form_version_id and fields, each field with a key, a type, and a value. token_version in core is the session epoch after the revocation, and previously issued tokens are rejected on their next request. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users в той же транзакции, которая отзывает сессии учётной записи из-за повторного использования токена обновления. object_id — id учётной записи. object_version — значение app.users.object_version после отзыва. initiator_user_id — учётная запись, чьи сессии отозваны.\n\ncore содержит полный снимок учётной записи: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom содержит поля, которые администратор добавил в форму профиля пользователя: form_version_id и fields, у каждого поля ключ, тип и значение. token_version в core — эпоха сессии после отзыва, и ранее выданные токены отклоняются при следующем запросе. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_user_sessions_revoked_desc$::jsonb,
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
    'users.user.deleted',
    'users.user',
    'deleted',
    'active',
    false,
    true,
    '{"english":"User account deleted","russian":"Учётная запись пользователя удалена"}'::jsonb,
    '{"english":"A user account was deleted.","russian":"Учётная запись пользователя удалена."}'::jsonb,
    $users_user_deleted_desc${"english":"Published by the users module in the same transaction that deletes a standard or system account. object_id is the deleted user id. object_version is the object_version the row held when it was deleted. initiator_user_id is the account that deleted it.\n\ncore carries the final snapshot of the account right before deletion: username, account type, account status, email, first name, middle name, last name, display name, mobile phone, gender, staff flag, manager, organization, expiration time, location, preferred language, timezone, date and time format, cookie consent, user-agreement acceptance, user-agreement version, and session token version. custom is null. There is no changes block.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая удаляет стандартную или системную учётную запись. object_id — id удалённой учётной записи. object_version — значение object_version, которое строка имела в момент удаления. initiator_user_id — учётная запись, которая её удалила.\n\ncore содержит финальный снимок учётной записи непосредственно перед удалением: имя пользователя, тип учётной записи, статус, электронную почту, имя, отчество, фамилию, отображаемое имя, мобильный телефон, пол, признак штатного сотрудника, руководителя, организацию, срок действия, локацию, предпочитаемый язык, часовой пояс, формат даты и времени, согласие на cookie, принятие пользовательского соглашения, версию соглашения и версию токенов сессии. custom равен null. Блока changes нет.\n\nТипичные подписчики: аудит и уведомления."}$users_user_deleted_desc$::jsonb,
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
    'users.bot.created',
    'users.bot',
    'created',
    'active',
    false,
    false,
    '{"english":"Bot account created","russian":"Учётная запись бота создана"}'::jsonb,
    '{"english":"A bot account was created.","russian":"Создана учётная запись бота."}'::jsonb,
    $users_bot_created_desc${"english":"Published by the users module in the same transaction that inserts a bot account into app.users and app.users_bot_profiles. object_id is the new bot user id. object_version is 1. initiator_user_id is the account that created the bot.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. There is no custom block: a bot account has no administrator-defined form. There is no changes block: the bot is created, not changed.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая вставляет учётную запись бота в app.users и app.users_bot_profiles. object_id — id новой учётной записи бота. object_version равен 1. initiator_user_id — учётная запись, которая создала бота.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. Блока custom нет: у учётной записи бота нет формы с полями, которые добавляет администратор. Блока changes нет: бот создаётся, а не изменяется.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_created_desc$::jsonb,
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
    'users.bot.status_changed',
    'users.bot',
    'status_changed',
    'active',
    true,
    false,
    '{"english":"Bot account status changed","russian":"Статус учётной записи бота изменён"}'::jsonb,
    '{"english":"The status of a bot account was changed.","russian":"Изменён статус учётной записи бота."}'::jsonb,
    $users_bot_status_changed_desc${"english":"Published by the users module in the same transaction that changes account_status of a bot. object_id is the bot user id. object_version is app.users.object_version after this change. initiator_user_id is the account that changed the status.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. There is no custom block: a bot account has no administrator-defined form. changes carries {from, to} pairs for the attributes that differ, including account_status.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет account_status бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила статус.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. Блока custom нет: у учётной записи бота нет формы с полями, которые добавляет администратор. changes содержит пары {from, to} для атрибутов, которые отличаются, включая account_status.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_status_changed_desc$::jsonb,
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
    'users.bot.accountable_changed',
    'users.bot',
    'accountable_changed',
    'active',
    true,
    false,
    '{"english":"Bot accountable user changed","russian":"Ответственный за бота изменён"}'::jsonb,
    '{"english":"The accountable user of a bot was changed.","russian":"Изменён ответственный пользователь бота."}'::jsonb,
    $users_bot_accountable_changed_desc${"english":"Published by the users module in the same transaction that changes the accountable user of a bot. object_id is the bot user id. object_version is app.users.object_version after this change. initiator_user_id is the account that changed the accountable user.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. There is no custom block: a bot account has no administrator-defined form. changes carries {from, to} pairs for the attributes that differ, including accountable_user_id. organization_id is included when the derived organization differs as well.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет ответственного пользователя бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила ответственного.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. Блока custom нет: у учётной записи бота нет формы с полями, которые добавляет администратор. changes содержит пары {from, to} для атрибутов, которые отличаются, включая accountable_user_id. organization_id входит в changes, если изменилась и вычисленная организация.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_accountable_changed_desc$::jsonb,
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
    $users_bot_organization_changed_desc${"english":"Published by the users module in the same transaction that changes the organization derived for a bot. object_id is the bot user id. object_version is app.users.object_version after this change. initiator_user_id is the account that caused the organization change.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. There is no custom block: a bot account has no administrator-defined form. changes carries {from, to} pairs for the attributes that differ, including organization_id.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет организацию, вычисленную для бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, из-за которой изменилась организация.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. Блока custom нет: у учётной записи бота нет формы с полями, которые добавляет администратор. changes содержит пары {from, to} для атрибутов, которые отличаются, включая organization_id.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_organization_changed_desc$::jsonb,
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
    'users.bot.updated',
    'users.bot',
    'updated',
    'active',
    true,
    false,
    '{"english":"Bot account updated","russian":"Учётная запись бота изменена"}'::jsonb,
    '{"english":"A bot account was updated.","russian":"Изменена учётная запись бота."}'::jsonb,
    $users_bot_updated_desc${"english":"Published by the users module in the same transaction that updates a bot account when at least one core attribute changes. object_id is the bot user id. object_version is app.users.object_version after this update. initiator_user_id is the account that saved the bot.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. There is no custom block: a bot account has no administrator-defined form. changes carries {from, to} pairs for the core attributes that differ. An update that changes nothing is not published.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая обновляет учётную запись бота, если изменился хотя бы один атрибут core. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого обновления. initiator_user_id — учётная запись, которая сохранила бота.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. Блока custom нет: у учётной записи бота нет формы с полями, которые добавляет администратор. changes содержит пары {from, to} для атрибутов core, которые отличаются. Обновление без отличий не публикуется.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_updated_desc$::jsonb,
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
    'users.bot.api_key_issued',
    'users.bot',
    'api_key_issued',
    'active',
    false,
    false,
    '{"english":"Bot API key issued","russian":"Выпущен API-ключ бота"}'::jsonb,
    '{"english":"An API key was issued for a bot.","russian":"Для бота выпущен API-ключ."}'::jsonb,
    $users_bot_api_key_issued_desc${"english":"Published by the users module in the same transaction that issues an API key for a bot. object_id is the bot user id. object_version is app.users.object_version after the key is issued. initiator_user_id is the account that issued the key.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. There is no custom block: a bot account has no administrator-defined form. active_api_key_id, active_api_key_name, active_api_key_prefix, and active_api_key_expires_at describe the key that is active after issuance. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users в той же транзакции, которая выпускает API-ключ бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после выпуска ключа. initiator_user_id — учётная запись, которая выпустила ключ.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. Блока custom нет: у учётной записи бота нет формы с полями, которые добавляет администратор. active_api_key_id, active_api_key_name, active_api_key_prefix и active_api_key_expires_at описывают ключ, который активен после выпуска. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_bot_api_key_issued_desc$::jsonb,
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
    'users.bot.api_key_rotated',
    'users.bot',
    'api_key_rotated',
    'active',
    false,
    false,
    '{"english":"Bot API key rotated","russian":"Перевыпущен API-ключ бота"}'::jsonb,
    '{"english":"The active API key of a bot was rotated.","russian":"Активный API-ключ бота перевыпущен."}'::jsonb,
    $users_bot_api_key_rotated_desc${"english":"Published by the users module in the same transaction that replaces the active API key of a bot with a new key. object_id is the bot user id. object_version is app.users.object_version after the rotation. initiator_user_id is the account that rotated the key.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. There is no custom block: a bot account has no administrator-defined form. The active API key fields in core describe the replacement key. The new secret and the previous secret are not included. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users в той же транзакции, которая заменяет активный API-ключ бота новым. object_id — id учётной записи бота. object_version — значение app.users.object_version после перевыпуска. initiator_user_id — учётная запись, которая перевыпустила ключ.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. Блока custom нет: у учётной записи бота нет формы с полями, которые добавляет администратор. Поля активного API-ключа в core описывают новый ключ. Новый секрет и прежний секрет не входят в событие. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_bot_api_key_rotated_desc$::jsonb,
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
    'users.bot.api_key_revoked',
    'users.bot',
    'api_key_revoked',
    'active',
    false,
    false,
    '{"english":"Bot API key revoked","russian":"Отозван API-ключ бота"}'::jsonb,
    '{"english":"The active API key of a bot was revoked.","russian":"Активный API-ключ бота отозван."}'::jsonb,
    $users_bot_api_key_revoked_desc${"english":"Published by the users module in the same transaction that revokes the active API key of a bot. object_id is the bot user id. object_version is app.users.object_version after the revocation. initiator_user_id is the account that revoked the key.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. There is no custom block: a bot account has no administrator-defined form. The active API key fields in core are null when no key remains active. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users в той же транзакции, которая отзывает активный API-ключ бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после отзыва. initiator_user_id — учётная запись, которая отозвала ключ.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. Блока custom нет: у учётной записи бота нет формы с полями, которые добавляет администратор. Поля активного API-ключа в core равны null, если активного ключа не осталось. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_bot_api_key_revoked_desc$::jsonb,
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
    'users.bot.api_key_deleted',
    'users.bot',
    'api_key_deleted',
    'active',
    false,
    false,
    '{"english":"Bot API key deleted","russian":"Удалён API-ключ бота"}'::jsonb,
    '{"english":"An API key of a bot was deleted.","russian":"API-ключ бота удалён."}'::jsonb,
    $users_bot_api_key_deleted_desc${"english":"Published by the users module in the same transaction that deletes an API key of a bot. object_id is the bot user id. object_version is app.users.object_version after the deletion. initiator_user_id is the account that deleted the key.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. There is no custom block: a bot account has no administrator-defined form. The active API key fields in core describe the key that is still active, or are null when none remains. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users в той же транзакции, которая удаляет API-ключ бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после удаления. initiator_user_id — учётная запись, которая удалила ключ.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. Блока custom нет: у учётной записи бота нет формы с полями, которые добавляет администратор. Поля активного API-ключа в core описывают ключ, который ещё активен, или равны null, если активного ключа не осталось. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_bot_api_key_deleted_desc$::jsonb,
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
    'users.bot.notification_channels_updated',
    'users.bot',
    'notification_channels_updated',
    'active',
    true,
    false,
    '{"english":"Bot notification channels updated","russian":"Каналы уведомлений бота изменены"}'::jsonb,
    '{"english":"The webhook notification channel of a bot was updated.","russian":"Изменён вебхук-канал уведомлений бота."}'::jsonb,
    $users_bot_notification_channels_updated_desc${"english":"Published by the users module in the same transaction that updates the webhook notification channel of a bot. object_id is the bot user id. object_version is app.users.object_version after this update. initiator_user_id is the account that saved the channel settings.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. There is no custom block: a bot account has no administrator-defined form. changes carries {from, to} pairs for the attributes that differ, including webhook_enabled, webhook_preset, webhook_url, and webhook_secret_configured. The webhook secret itself is not included.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая обновляет вебхук-канал уведомлений бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого обновления. initiator_user_id — учётная запись, которая сохранила настройки канала.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. Блока custom нет: у учётной записи бота нет формы с полями, которые добавляет администратор. changes содержит пары {from, to} для атрибутов, которые отличаются, включая webhook_enabled, webhook_preset, webhook_url и webhook_secret_configured. Сам секрет вебхука не входит в событие.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_notification_channels_updated_desc$::jsonb,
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
    'users.bot.deleted',
    'users.bot',
    'deleted',
    'active',
    false,
    true,
    '{"english":"Bot account deleted","russian":"Учётная запись бота удалена"}'::jsonb,
    '{"english":"A bot account was deleted.","russian":"Учётная запись бота удалена."}'::jsonb,
    $users_bot_deleted_desc${"english":"Published by the users module in the same transaction that deletes a bot account. object_id is the deleted bot user id. object_version is the object_version the row held when it was deleted. initiator_user_id is the account that deleted the bot.\n\ncore carries the final snapshot of the bot right before deletion: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. There is no custom block: a bot account has no administrator-defined form. There is no changes block.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая удаляет учётную запись бота. object_id — id удалённой учётной записи бота. object_version — значение object_version, которое строка имела в момент удаления. initiator_user_id — учётная запись, которая удалила бота.\n\ncore содержит финальный снимок бота непосредственно перед удалением: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. Блока custom нет: у учётной записи бота нет формы с полями, которые добавляет администратор. Блока changes нет.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_deleted_desc$::jsonb,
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

-- Work retention: delete permission, Work settings permissions, retention periods,
-- and the daily cleanup schedule. Existing setting values are left unchanged.
INSERT INTO app.permissions (permission_key, module, description) VALUES
('service:requests:delete:all', 'service', 'Delete service requests, manual tasks, approvals, and acceptances across all queues'),
('work:settings:access',     'work', 'Access Work Settings section in UI'),
('work:settings:read:all',   'work', 'Read Work module settings'),
('work:settings:update:all', 'work', 'Update Work module settings')
ON CONFLICT (permission_key) DO UPDATE SET
    module = EXCLUDED.module,
    description = EXCLUDED.description;

DO $$
DECLARE
    sys_user_id UUID;
    sysadmins_group_id UUID;
    service_pm_group_id UUID;
    service_coordinator_group_id UUID;
    service_auditor_group_id UUID;
    services_admin_group_id UUID;
BEGIN
    SELECT user_id INTO sys_user_id FROM app.users WHERE username = 'admin' LIMIT 1;
    IF sys_user_id IS NULL THEN
        RAISE EXCEPTION 'Authorization seed failed: system admin user (username=admin) not found.';
    END IF;

    SELECT group_id INTO sysadmins_group_id FROM app.groups WHERE group_name = 'sysadmins' LIMIT 1;
    SELECT group_id INTO service_pm_group_id FROM app.groups WHERE group_name = 'role.service.practiceManager' LIMIT 1;
    SELECT group_id INTO service_coordinator_group_id FROM app.groups WHERE group_name = 'role.service.coordinator' LIMIT 1;
    SELECT group_id INTO service_auditor_group_id FROM app.groups WHERE group_name = 'role.service.auditor' LIMIT 1;
    SELECT group_id INTO services_admin_group_id FROM app.groups WHERE group_name = 'role.adminServices.admin' LIMIT 1;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT sysadmins_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'service:requests:delete:all',
        'work:settings:access',
        'work:settings:read:all',
        'work:settings:update:all'
    )
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT service_pm_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'service:requests:delete:all',
        'work:settings:access',
        'work:settings:read:all',
        'work:settings:update:all'
    )
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT service_coordinator_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN ('service:requests:delete:all')
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT service_auditor_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'work:settings:access',
        'work:settings:read:all'
    )
    ON CONFLICT DO NOTHING;

    INSERT INTO app.group_permissions (group_id, permission_key, granted_by)
    SELECT services_admin_group_id, permission_key, sys_user_id
    FROM app.permissions
    WHERE permission_key IN (
        'service:requests:read:all',
        'service:requests:delete:all',
        'work:settings:access',
        'work:settings:read:all',
        'work:settings:update:all'
    )
    ON CONFLICT DO NOTHING;
END $$;

INSERT INTO app.app_settings (
    section_path, setting_name, environment, value, validation_schema, default_value, description, is_public
) VALUES
    ('Work.Retention', 'retention.days.service_request', 'all',
        '365'::jsonb,
        '{"type":"integer","minimum":1,"maximum":3650}'::jsonb,
        '365'::jsonb,
        'Retention period in days for completed service requests (app.service_requests) before scheduled cleanup.',
        false),
    ('Work.Retention', 'retention.days.manual_task', 'all',
        '365'::jsonb,
        '{"type":"integer","minimum":1,"maximum":3650}'::jsonb,
        '365'::jsonb,
        'Retention period in days for completed manual tasks (app.activity_manual_tasks) before scheduled cleanup.',
        false),
    ('Work.Retention', 'retention.days.approval', 'all',
        '365'::jsonb,
        '{"type":"integer","minimum":1,"maximum":3650}'::jsonb,
        '365'::jsonb,
        'Retention period in days for completed approvals (app.activity_approvals) before scheduled cleanup.',
        false),
    ('Work.Retention', 'retention.days.acceptance', 'all',
        '365'::jsonb,
        '{"type":"integer","minimum":1,"maximum":3650}'::jsonb,
        '365'::jsonb,
        'Retention period in days for completed acceptances (app.activity_acceptances) before scheduled cleanup.',
        false)
ON CONFLICT (section_path, setting_name, environment) DO UPDATE SET
    validation_schema = EXCLUDED.validation_schema,
    default_value = EXCLUDED.default_value,
    description = EXCLUDED.description,
    is_public = EXCLUDED.is_public;

-- ============================================================================
-- Work item retention — periodic cleanup of completed work items and activities.
-- ============================================================================
-- Deletes terminal rows in app.service_requests, app.activity_manual_tasks,
-- app.activity_approvals, and app.activity_acceptances older than their
-- configured Work.Retention window.
-- work-retention-cleanup: enqueue the cleanup job daily at 03:42 (PostgreSQL
-- server time).
DO $$
BEGIN
    PERFORM cron.unschedule('work-retention-cleanup');
EXCEPTION WHEN OTHERS THEN
    NULL;
END $$;

SELECT cron.schedule(
    'work-retention-cleanup',
    '42 3 * * *',
    $$INSERT INTO app.worker_jobs (job_type, payload) VALUES ('work.retention-cleanup', '{}'::jsonb)$$
);

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.28.13',
        'Added awaiting_activation to app.account_status after pending, replaced app.instance registration consent with license and service agreement columns, scheduled instance-pulse, added app.users.object_version with chk_users_object_version_min, registered the users events library (domain users, objects users.user and users.bot at schema version 1, and 25 event types), seeded service:requests:delete:all and work:settings permissions with role grants, seeded Work.Retention retention periods, scheduled work-retention-cleanup, and set schema_version to 0.28.13.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.28.13', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
