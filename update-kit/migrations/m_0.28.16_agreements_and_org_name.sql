-- Version: 0.28.16
-- Description: Add canonical agreement documents, an append-only agreement acceptance ledger, instance agreement fingerprints, the system notification category, and a one-time system organization name backfill. Migrate app.regions into the regions system tree dictionary and remap the six region foreign keys to UUID. Seed the users process-procedure namespace, the users.user object, and the six users.user.* system procedures. Drop app.users_bot_profiles.metadata, add app.users_bot_profiles.answers and form_version_id (with fk_users_bot_profiles_form_version_id and idx_users_bot_profiles_form_version_id), add uq_work_item_forms_single_bot, seed the default bot form form-bot1 v1, and backfill users_bot_profiles.form_version_id. Set users.bot has_custom = true and update the users.bot and users.bot.* event catalog descriptions.
-- Backend file: m_0.28.16_agreements_and_org_name.sql
-- Destructive-affects: TABLE app.regions; COLUMN app.users.location_id; COLUMN app.organizations.region_id; COLUMN app.work_item_forms.region_id; COLUMN app.price_lists_info.region_id; TABLE app.price_list_regions; COLUMN app.regions_taxable_categories.region_id; COLUMN app.product_regions.region_id; COLUMN app.users_bot_profiles.metadata
-- Destructive-data-loss: existing app.regions rows are migrated without loss into app.reference_dictionary_items under the regions system dictionary and all 6 foreign keys are remapped to their new UUIDs; non-null app.price_lists_info.region_id values are copied into app.price_list_regions before the column is dropped, so no price-list region binding is lost; values of app.users_bot_profiles.metadata are dropped when replacing metadata with typed form answers
--
-- Changes in v0.28.16:
-- - app.notification_category gains system, appended after team_queue. The new value is not used again in this transaction.
-- - app.instance gains license_text_sha256, license_locale, service_text_sha256, service_locale, and last_acceptance_source after sent_pulse_count, with the same checks and column comments as db/init/02_schema.sql.
-- - app.agreement_documents stores canonical license 2.0 and service 1.0 texts in en and ru. app.agreement_acceptances is an append-only ledger guarded by app.tgr_agreement_acceptances_immutable.
-- - idx_agreement_acceptances_type_accepted_at indexes (agreement_type, accepted_at DESC).
-- - When license_accepted is already true for version 2.0, stamp the English license digest and locale and insert one historical app_user acceptance when the ledger has none. When service_accepted is already true for version 1.0, stamp the English service digest and locale and insert one historical acceptance when the ledger has no accepted row.
-- - app.agreement_acceptances.actor_type is app_user for an application user.
-- - When the instance organization name is non-empty, the system organization is still named System Organization, and no other organization already has that name, copy the instance name onto the system organization.
-- - schema_version set to 0.28.16.
-- - app.reference_dictionaries.selection_mode VARCHAR(16) NOT NULL DEFAULT 'any', with chk_reference_dictionaries_selection_mode CHECK (selection_mode IN ('any', 'leaf_only')), chk_reference_dictionaries_flat_selection_mode CHECK (structure_type = 'tree' OR selection_mode = 'any'), and the column comment.
-- - Set structure_type = 'tree' on the system reference dictionary positions (00000000-0000-0000-0000-000000000071).
-- - Migrate app.regions into the regions system tree dictionary (00000000-0000-0000-0000-000000000074) and remap the six region foreign keys to UUID references to app.reference_dictionary_items(item_id). users.user schema version 1 location_id becomes a UUID string.
-- - users.user object description states that payload.custom includes enabled administrator-defined fields and resolved reference dictionary items.
-- - Upsert the users process-procedure namespace, the users.user and users.bot objects, and the six system procedures users.user.get, users.user.create, users.user.update, users.user.delete, users.user.add_to_group, and users.user.remove_from_group, and the six system procedures users.bot.get, users.bot.create, users.bot.update, users.bot.delete, users.bot.add_to_group, and users.bot.remove_from_group. Gender enums are m, f, and n, matching app.gender.
-- - Dropped app.users_bot_profiles.metadata. Added app.users_bot_profiles.answers JSONB NOT NULL DEFAULT '{}' and form_version_id UUID, fk_users_bot_profiles_form_version_id (ON DELETE RESTRICT), idx_users_bot_profiles_form_version_id, and uq_work_item_forms_single_bot.
-- - Seeded the default bot work item form form-bot1 (00000000-0000-0000-0000-000000000075) and its active version v1 (00000000-0000-0000-0000-000000000076), and backfilled users_bot_profiles.form_version_id where it was NULL.
-- - users.bot now sets has_custom = true and the users.bot and users.bot.* event catalog descriptions are updated.
-- - app.price_list_regions binds a price list to many regions-dictionary items. uq_price_list_regions_region_id keeps each region on at most one price list. After app.price_lists_info.region_id is converted to UUID, non-null values are copied into the junction, then app.idx_price_lists_info_region_id_unique, fk_price_lists_info_region_id, and the column are dropped. fk_price_list_regions_price_list and fk_price_list_regions_region both ON DELETE CASCADE. No price-list region binding is lost.
-- app_service already receives SELECT, INSERT, UPDATE, DELETE on future app tables from ALTER DEFAULT PRIVILEGES in db/init/01_init.sql. Migrations run as postgres, the role that set those defaults, so the new tables are covered. A narrower GRANT would not change that ACL.
-- - The retired price-list region unique index is dropped as app.idx_price_lists_info_region_id_unique.

BEGIN;

-- The new label is not referenced again in this transaction. PostgreSQL 12 and
-- later accept ALTER TYPE ... ADD VALUE inside a transaction when the new value
-- is not used until after COMMIT.
ALTER TYPE app.notification_category ADD VALUE IF NOT EXISTS 'system';

COMMENT ON TYPE app.notification_category IS
    'Subscription category of an in-app or external notification: assigned_to_me, my_requests, mentions_and_replies, watched_items, team_queue, or system.';

ALTER TABLE app.instance
    ADD COLUMN IF NOT EXISTS license_text_sha256 VARCHAR(64),
    ADD COLUMN IF NOT EXISTS license_locale VARCHAR(16),
    ADD COLUMN IF NOT EXISTS service_text_sha256 VARCHAR(64),
    ADD COLUMN IF NOT EXISTS service_locale VARCHAR(16),
    ADD COLUMN IF NOT EXISTS last_acceptance_source VARCHAR(32);

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_instance_license_text_sha256'
          AND conrelid = 'app.instance'::regclass
    ) THEN
        ALTER TABLE app.instance
            ADD CONSTRAINT chk_instance_license_text_sha256
            CHECK (license_text_sha256 IS NULL OR license_text_sha256 ~ '^[0-9a-f]{64}$');
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_instance_license_locale'
          AND conrelid = 'app.instance'::regclass
    ) THEN
        ALTER TABLE app.instance
            ADD CONSTRAINT chk_instance_license_locale
            CHECK (license_locale IS NULL OR char_length(btrim(license_locale)) BETWEEN 2 AND 16);
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_instance_service_text_sha256'
          AND conrelid = 'app.instance'::regclass
    ) THEN
        ALTER TABLE app.instance
            ADD CONSTRAINT chk_instance_service_text_sha256
            CHECK (service_text_sha256 IS NULL OR service_text_sha256 ~ '^[0-9a-f]{64}$');
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_instance_service_locale'
          AND conrelid = 'app.instance'::regclass
    ) THEN
        ALTER TABLE app.instance
            ADD CONSTRAINT chk_instance_service_locale
            CHECK (service_locale IS NULL OR char_length(btrim(service_locale)) BETWEEN 2 AND 16);
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_instance_last_acceptance_source'
          AND conrelid = 'app.instance'::regclass
    ) THEN
        ALTER TABLE app.instance
            ADD CONSTRAINT chk_instance_last_acceptance_source
            CHECK (last_acceptance_source IS NULL OR last_acceptance_source IN ('first_login', 'settings', 'cockpit_update', 'cli_update', 'post_upgrade_gate'));
    END IF;
END $$;

COMMENT ON COLUMN app.instance.license_text_sha256 IS 'Lowercase SHA-256 hex digest of the canonical license text this installation accepted. NULL until the license is accepted.';
COMMENT ON COLUMN app.instance.license_locale IS 'Locale of the license text identified by license_text_sha256, such as en or ru. NULL until the license is accepted.';
COMMENT ON COLUMN app.instance.service_text_sha256 IS 'Lowercase SHA-256 hex digest of the canonical service agreement this installation accepted. NULL until the service agreement is accepted.';
COMMENT ON COLUMN app.instance.service_locale IS 'Locale of the service agreement identified by service_text_sha256, such as en or ru. NULL until the service agreement is accepted.';
COMMENT ON COLUMN app.instance.last_acceptance_source IS 'Channel of the latest license or service agreement decision: first_login, settings, cockpit_update, cli_update, or post_upgrade_gate. NULL until a decision is recorded.';

-- ===========================================================================
-- Agreement documents and append-only acceptances
-- ===========================================================================

CREATE TABLE IF NOT EXISTS app.agreement_documents (
    agreement_type    VARCHAR(16) NOT NULL,
    agreement_version VARCHAR(32) NOT NULL,
    locale            VARCHAR(16) NOT NULL,
    canonical_sha256  VARCHAR(64) NOT NULL,
    title             VARCHAR(255) NOT NULL,
    changes_summary   TEXT NOT NULL DEFAULT '',
    body_text         TEXT NOT NULL,
    created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    PRIMARY KEY (agreement_type, agreement_version, locale),
    CONSTRAINT chk_agreement_documents_type
        CHECK (agreement_type IN ('license', 'service')),
    CONSTRAINT chk_agreement_documents_version
        CHECK (char_length(btrim(agreement_version)) BETWEEN 1 AND 32),
    CONSTRAINT chk_agreement_documents_locale
        CHECK (char_length(btrim(locale)) BETWEEN 2 AND 16),
    CONSTRAINT chk_agreement_documents_sha256
        CHECK (canonical_sha256 ~ '^[0-9a-f]{64}$'),
    CONSTRAINT chk_agreement_documents_title
        CHECK (char_length(btrim(title)) BETWEEN 1 AND 255),
    CONSTRAINT chk_agreement_documents_body
        CHECK (char_length(btrim(body_text)) >= 1)
);

COMMENT ON TABLE app.agreement_documents IS
    'Canonical license and service agreement texts, one row per type, version, and locale. Acceptance rows store the digest and do not reference this table, so a published text stays addressable after a later version is added.';
COMMENT ON COLUMN app.agreement_documents.agreement_type IS
    'Agreement kind: license or service.';
COMMENT ON COLUMN app.agreement_documents.agreement_version IS
    'Document version label, such as 2.0 for the license or 1.0 for the service agreement.';
COMMENT ON COLUMN app.agreement_documents.locale IS
    'Language of this document text, such as en or ru.';
COMMENT ON COLUMN app.agreement_documents.canonical_sha256 IS
    'Lowercase SHA-256 hex digest of body_text. body_text is UTF-8, LF-only, trimmed, and ends with a single newline.';
COMMENT ON COLUMN app.agreement_documents.title IS
    'Short title shown when the document is presented for acceptance.';
COMMENT ON COLUMN app.agreement_documents.changes_summary IS
    'Short summary of what changed in this version. Empty when there is no summary.';
COMMENT ON COLUMN app.agreement_documents.body_text IS
    'Canonical agreement text. canonical_sha256 is the digest of this value.';
COMMENT ON COLUMN app.agreement_documents.created_at IS
    'When this document row was inserted.';

INSERT INTO app.agreement_documents (
    agreement_type, agreement_version, locale, canonical_sha256, title, changes_summary, body_text
) VALUES
    ('license', '2.0', 'en', '717dde4004280dadd6068b0fa0885e010003a3625ec594655ac6fd2097cad89d', 'Software License (Version 2.0)', '', $license_en_body$Software License
Version 2.0

Software: evi

## Acceptance

By installing or using the software, you accept these terms on your own behalf and on behalf of the organization you act for.

## 1. License

The licensor grants you a free, non-exclusive, non-transferable, worldwide license, for the full term of copyright, to install, copy, use, host and administer the software for any purpose, including commercial purposes, for yourself or for others.

## 2. Registration

Each installation must be registered with the licensor through the registration function of the software, where the software provides it. Registration is free and sends the licensor the organization's name and technical data about the installation. If registration is impossible for reasons on the licensor's side, your license is not affected.

## 3. Services and updates

The software is free. The licensor may offer paid services for it, such as updates, under separate terms. You may stop any service at any time and keep using every version of the software you already have.

## 4. Installing for others

You may install, host and administer the software for others, including for a fee. You do so in your own name and at your own risk, and you will compensate the licensor for losses from claims by your clients. Anyone who receives the software from you gets their license directly from the licensor under these terms, which are shown in the software.

## 5. Restrictions

You may not:

(a) modify, decompile, disassemble or reverse engineer the software, except where the law allows this regardless of these terms; configuring the software through its settings and configuration files is not a modification;
(b) charge for the software itself, as opposed to your own services;
(c) remove or change licensing, copyright or trademark notices, or distribute the software under another name or as your own product;
(d) bypass, disable or falsify registration, or access controls of the licensor's services.

## 6. Other rights and third-party components

These terms grant no other rights, including no rights to the licensor's trademarks. Open-source components included with the software are licensed under their own licenses, listed in the System Components section of the software. These terms do not limit your rights under those licenses.

## 7. Compliance with laws

You are responsible for complying with the laws that apply to your use of the software, including personal data laws.

## 8. Termination

If you violate these terms, your license ends automatically. It is restored if you stop the violation within 30 days after the licensor's notice. A repeated violation ends it permanently.

## 9. No warranty, no liability

As far as the law allows, the software is provided as is, without any warranty, and the licensor is not liable for any damages arising from these terms or from the use of, or inability to use, the software. These terms do not oblige the licensor to provide support, updates or other services.

## 10. Language

These terms are written in English. If a translation differs from the English text, the English text applies.

Licensor: Vitaliy Kindyakov
Copyright 2024-2026 Vitaliy Kindyakov
$license_en_body$),
    ('license', '2.0', 'ru', '35d00f7936be1bd094c5b24b46d9a3349bf82f4d6f6d92ccb29a8770ceb5f218', 'Лицензия на программное обеспечение (Версия 2.0)', '', $license_ru_body$Лицензия на программное обеспечение
Версия 2.0

Программа: evi

## Принятие условий

Устанавливая или используя программу, вы принимаете эти условия от своего имени и от имени организации, в интересах которой действуете.

## 1. Лицензия

Лицензиар безвозмездно предоставляет вам простую (неисключительную) лицензию без права передачи, действующую по всему миру на весь срок действия исключительного права: устанавливать, копировать, использовать, размещать (хостить) и администрировать программу для любых целей, включая коммерческие, — для себя или для других.

## 2. Регистрация

Каждая установка должна быть зарегистрирована у лицензиара через функцию регистрации в программе, если программа её предоставляет. Регистрация бесплатна; при ней лицензиару передаются название организации и технические данные об установке. Если регистрация невозможна по причинам на стороне лицензиара, это не ограничивает вашу лицензию.

## 3. Сервисы и обновления

Программа бесплатна. Лицензиар может предлагать к ней платные сервисы, например обновления, на отдельных условиях. Вы можете в любой момент отказаться от любого сервиса и продолжать использовать все уже имеющиеся у вас версии программы.

## 4. Установка для других

Вы можете устанавливать, размещать и администрировать программу для других лиц, в том числе за плату. Вы делаете это от своего имени и на свой риск и возмещаете лицензиару потери от претензий ваших заказчиков. Каждый, кто получает программу от вас, получает лицензию напрямую от лицензиара на этих условиях; они показаны в программе.

## 5. Ограничения

Запрещается:

(а) изменять, декомпилировать, дизассемблировать программу или иным образом исследовать её устройство, кроме случаев, когда закон разрешает это независимо от этих условий; настройка программы через её параметры и конфигурационные файлы изменением не считается;
(б) брать плату за саму программу, а не за собственные услуги;
(в) удалять или изменять уведомления о лицензии, авторских правах и товарных знаках, распространять программу под другим названием или как собственный продукт;
(г) обходить, отключать или подделывать регистрацию и контроль доступа к сервисам лицензиара.

## 6. Прочие права и сторонние компоненты

Эти условия не предоставляют иных прав, в том числе прав на товарные знаки лицензиара. Компоненты с открытым исходным кодом в составе программы распространяются по своим лицензиям, перечисленным в разделе «Компоненты системы» программы. Эти условия не ограничивают ваших прав по этим лицензиям.

## 7. Соблюдение законов

Вы отвечаете за соблюдение законов, применимых к вашему использованию программы, включая законы о персональных данных.

## 8. Прекращение

При нарушении этих условий ваша лицензия прекращается автоматически. Она восстанавливается, если вы устраните нарушение в течение 30 дней после уведомления от лицензиара. Повторное нарушение прекращает лицензию окончательно.

## 9. Без гарантий и ответственности

В максимальной степени, допустимой законом, программа предоставляется «как есть», без каких-либо гарантий, и лицензиар не несёт ответственности за любые убытки, связанные с этими условиями, использованием программы или невозможностью её использования. Эти условия не обязывают лицензиара оказывать поддержку, выпускать обновления или предоставлять иные сервисы.

## 10. Язык

Эти условия составлены на английском языке. При расхождении перевода с английским текстом применяется английский текст.

Лицензиар: Vitaliy Kindyakov
Copyright 2024-2026 Vitaliy Kindyakov
$license_ru_body$),
    ('service', '1.0', 'en', 'c7e0092fbb2ceb49d2eb9f8a009c265b01abbe1c6d392845202a0adc628e09db', 'Service and Updates Agreement (Version 1.0)', '', $service_en_body$Service and Updates Agreement
Version 1.0

Software: evi

The full text of the Service and Updates Agreement (version 1.0) is currently being prepared for publication. Accepting this optional agreement enables automatic and on-demand update checks, update delivery through Cockpit, and anonymized operational statistics exchange.
$service_en_body$),
    ('service', '1.0', 'ru', 'd7acb2c6de867a27188b01788f993c2de56983957a2a03255500f29f9069c87c', 'Сервисное соглашение и подписка на обновления (Версия 1.0)', '', $service_ru_body$Сервисное соглашение и подписка на обновления
Версия 1.0

Программа: evi

Полный текст Сервисного соглашения и условий получения обновлений (версия 1.0) готовится к публикации. Принятие этого опционального соглашения включает автоматическую и ручную проверку обновлений, получение обновлений через Cockpit и передачу обезличенной эксплуатационной статистики.
$service_ru_body$)
ON CONFLICT (agreement_type, agreement_version, locale) DO NOTHING;

-- Rejects DELETE and every UPDATE on the append-only agreement ledger.
-- The one allowed UPDATE clears accepted_by_user_id when the referenced
-- app.users row is deleted (ON DELETE SET NULL). Every other column must stay unchanged.
CREATE OR REPLACE FUNCTION app.tgr_agreement_acceptances_immutable()
RETURNS trigger
LANGUAGE plpgsql
AS $$
BEGIN
    IF TG_OP = 'DELETE' THEN
        RAISE EXCEPTION 'app.agreement_acceptances is append-only; rows cannot be deleted';
    END IF;

    IF NEW.accepted_by_user_id IS NULL
       AND OLD.accepted_by_user_id IS NOT NULL
       AND NEW.id IS NOT DISTINCT FROM OLD.id
       AND NEW.agreement_type IS NOT DISTINCT FROM OLD.agreement_type
       AND NEW.agreement_version IS NOT DISTINCT FROM OLD.agreement_version
       AND NEW.action IS NOT DISTINCT FROM OLD.action
       AND NEW.document_sha256 IS NOT DISTINCT FROM OLD.document_sha256
       AND NEW.document_locale IS NOT DISTINCT FROM OLD.document_locale
       AND NEW.organization_name IS NOT DISTINCT FROM OLD.organization_name
       AND NEW.region IS NOT DISTINCT FROM OLD.region
       AND NEW.app_version IS NOT DISTINCT FROM OLD.app_version
       AND NEW.accepted_at IS NOT DISTINCT FROM OLD.accepted_at
       AND NEW.source IS NOT DISTINCT FROM OLD.source
       AND NEW.actor_type IS NOT DISTINCT FROM OLD.actor_type
       AND NEW.accepted_by_username IS NOT DISTINCT FROM OLD.accepted_by_username
       AND NEW.accepted_by_full_name IS NOT DISTINCT FROM OLD.accepted_by_full_name
       AND NEW.accepted_by_email IS NOT DISTINCT FROM OLD.accepted_by_email
       AND NEW.accepted_by_os_user IS NOT DISTINCT FROM OLD.accepted_by_os_user
       AND NEW.actor_ip IS NOT DISTINCT FROM OLD.actor_ip
       AND NEW.authority_confirmed IS NOT DISTINCT FROM OLD.authority_confirmed
    THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'app.agreement_acceptances is append-only; rows cannot be modified';
END;
$$;

COMMENT ON FUNCTION app.tgr_agreement_acceptances_immutable() IS
    'BEFORE UPDATE OR DELETE guard for app.agreement_acceptances. Deletes are rejected. The only allowed update sets accepted_by_user_id to NULL when it was not NULL and leaves every other column unchanged, which is the ON DELETE SET NULL action from app.users.';

CREATE TABLE IF NOT EXISTS app.agreement_acceptances (
    id                    UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    agreement_type        VARCHAR(16) NOT NULL,
    agreement_version     VARCHAR(32) NOT NULL,
    action                VARCHAR(16) NOT NULL,
    document_sha256       VARCHAR(64) NOT NULL,
    document_locale       VARCHAR(16) NOT NULL,
    organization_name     VARCHAR(255) NOT NULL,
    region                VARCHAR(10) NOT NULL,
    app_version           VARCHAR(32) NOT NULL,
    accepted_at           TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    source                VARCHAR(32) NOT NULL,
    actor_type            VARCHAR(24) NOT NULL,
    accepted_by_user_id   UUID REFERENCES app.users(user_id) ON DELETE SET NULL,
    accepted_by_username  VARCHAR(255),
    accepted_by_full_name VARCHAR(255),
    accepted_by_email     VARCHAR(255),
    accepted_by_os_user   VARCHAR(128),
    actor_ip              INET,
    authority_confirmed   BOOLEAN NOT NULL DEFAULT true,
    CONSTRAINT chk_agreement_acceptances_type
        CHECK (agreement_type IN ('license', 'service')),
    CONSTRAINT chk_agreement_acceptances_version
        CHECK (char_length(btrim(agreement_version)) BETWEEN 1 AND 32),
    CONSTRAINT chk_agreement_acceptances_action
        CHECK (
            (agreement_type = 'license' AND action = 'accepted')
            OR (agreement_type = 'service' AND action IN ('accepted', 'revoked'))
        ),
    CONSTRAINT chk_agreement_acceptances_sha256
        CHECK (document_sha256 ~ '^[0-9a-f]{64}$'),
    CONSTRAINT chk_agreement_acceptances_locale
        CHECK (char_length(btrim(document_locale)) BETWEEN 2 AND 16),
    CONSTRAINT chk_agreement_acceptances_org_name
        CHECK (char_length(btrim(organization_name)) BETWEEN 1 AND 255),
    CONSTRAINT chk_agreement_acceptances_region
        CHECK (region IN ('KZ', 'RU', 'ROW')),
    CONSTRAINT chk_agreement_acceptances_app_version
        CHECK (char_length(btrim(app_version)) BETWEEN 1 AND 32),
    CONSTRAINT chk_agreement_acceptances_source
        CHECK (source IN ('first_login', 'settings', 'cockpit_update', 'cli_update', 'post_upgrade_gate')),
    CONSTRAINT chk_agreement_acceptances_actor
        CHECK (
            (actor_type = 'app_user' AND btrim(COALESCE(accepted_by_username, '')) <> '')
            OR (actor_type IN ('cockpit_os_user', 'cli_os_user') AND btrim(COALESCE(accepted_by_os_user, '')) <> '')
        ),
    CONSTRAINT chk_agreement_acceptances_authority
        CHECK (action = 'revoked' OR authority_confirmed = true)
);

COMMENT ON TABLE app.agreement_acceptances IS
    'Append-only ledger of license and service agreement decisions. Rows cannot be deleted. The only modification is clearing accepted_by_user_id when the acting user is deleted.';
COMMENT ON COLUMN app.agreement_acceptances.id IS
    'Surrogate row id.';
COMMENT ON COLUMN app.agreement_acceptances.agreement_type IS
    'Agreement kind: license or service.';
COMMENT ON COLUMN app.agreement_acceptances.agreement_version IS
    'Version label of the document the decision applies to.';
COMMENT ON COLUMN app.agreement_acceptances.action IS
    'Decision recorded for this document. License allows accepted. Service allows accepted or revoked.';
COMMENT ON COLUMN app.agreement_acceptances.document_sha256 IS
    'Lowercase SHA-256 hex digest of the canonical document text the actor decided on.';
COMMENT ON COLUMN app.agreement_acceptances.document_locale IS
    'Locale of the document text identified by document_sha256, such as en or ru.';
COMMENT ON COLUMN app.agreement_acceptances.organization_name IS
    'Organization name recorded with the decision.';
COMMENT ON COLUMN app.agreement_acceptances.region IS
    'Installation region recorded with the decision: KZ, RU, or ROW.';
COMMENT ON COLUMN app.agreement_acceptances.app_version IS
    'Application version recorded with the decision.';
COMMENT ON COLUMN app.agreement_acceptances.accepted_at IS
    'When the decision was recorded.';
COMMENT ON COLUMN app.agreement_acceptances.source IS
    'Channel that recorded the decision: first_login, settings, cockpit_update, cli_update, or post_upgrade_gate.';
COMMENT ON COLUMN app.agreement_acceptances.actor_type IS
    'Who acted. app_user requires accepted_by_username. cockpit_os_user and cli_os_user require accepted_by_os_user.';
COMMENT ON COLUMN app.agreement_acceptances.accepted_by_user_id IS
    'Acting app.users row when actor_type is app_user. ON DELETE SET NULL is the only permitted update of this ledger.';
COMMENT ON COLUMN app.agreement_acceptances.accepted_by_username IS
    'Username copied at decision time. Kept after the user row is deleted.';
COMMENT ON COLUMN app.agreement_acceptances.accepted_by_full_name IS
    'Full name copied at decision time.';
COMMENT ON COLUMN app.agreement_acceptances.accepted_by_email IS
    'Email copied at decision time. NULL when the actor had no email.';
COMMENT ON COLUMN app.agreement_acceptances.accepted_by_os_user IS
    'Operating-system user for a Cockpit or CLI decision. NULL for an app_user decision.';
COMMENT ON COLUMN app.agreement_acceptances.actor_ip IS
    'Client IP recorded with the decision. NULL when the channel has no client IP.';
COMMENT ON COLUMN app.agreement_acceptances.authority_confirmed IS
    'True when the actor confirmed authority to accept for the organization. A revoke does not require it.';

DROP TRIGGER IF EXISTS tgr_agreement_acceptances_immutable ON app.agreement_acceptances;
CREATE TRIGGER tgr_agreement_acceptances_immutable
    BEFORE UPDATE OR DELETE ON app.agreement_acceptances
    FOR EACH ROW
    EXECUTE FUNCTION app.tgr_agreement_acceptances_immutable();

-- ===========================================================================
-- Agreement acceptances
-- ===========================================================================

CREATE INDEX IF NOT EXISTS idx_agreement_acceptances_type_accepted_at
    ON app.agreement_acceptances USING btree (agreement_type, accepted_at DESC);

-- Historical fingerprints and ledger rows for an installation that already
-- accepted the license and/or the service agreement before this ledger existed.
-- app_version is app.instance.schema_version as it stands before this migration
-- advances it. The acting user is the latest standard profile with
-- user_agreement_accepted, otherwise the built-in admin user
-- 550e8400-e29b-41d4-a716-446655440001. accepted_at uses the instance timestamp.
DO $$
DECLARE
    v_license_accepted BOOLEAN;
    v_license_version VARCHAR(32);
    v_license_text_sha256 VARCHAR(64);
    v_license_locale VARCHAR(16);
    v_license_accepted_at TIMESTAMPTZ;
    v_service_accepted BOOLEAN;
    v_service_version VARCHAR(32);
    v_service_text_sha256 VARCHAR(64);
    v_service_locale VARCHAR(16);
    v_service_updated_at TIMESTAMPTZ;
    v_organization_name VARCHAR(255);
    v_region VARCHAR(10);
    v_schema_version VARCHAR(20);
    actor_user_id UUID;
    actor_username VARCHAR(255);
    actor_full_name VARCHAR(255);
    actor_email VARCHAR(255);
    license_sha VARCHAR(64) := '717dde4004280dadd6068b0fa0885e010003a3625ec594655ac6fd2097cad89d';
    service_sha VARCHAR(64) := 'c7e0092fbb2ceb49d2eb9f8a009c265b01abbe1c6d392845202a0adc628e09db';
    service_version_text VARCHAR(32);
    need_license_row BOOLEAN;
    need_service_row BOOLEAN;
BEGIN
    -- Read columns by name. A row-type variable would keep the pre-ALTER
    -- composite type when this session already looked up app.instance.
    SELECT license_accepted, license_version, license_text_sha256, license_locale, license_accepted_at,
           service_accepted, service_version, service_text_sha256, service_locale, service_updated_at,
           organization_name, region, schema_version
      INTO v_license_accepted, v_license_version, v_license_text_sha256, v_license_locale, v_license_accepted_at,
           v_service_accepted, v_service_version, v_service_text_sha256, v_service_locale, v_service_updated_at,
           v_organization_name, v_region, v_schema_version
      FROM app.instance
     WHERE id = 1;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'app.instance row id = 1 is missing';
    END IF;

    service_version_text := COALESCE(v_service_version, '1.0');

    need_license_row := v_license_accepted
        AND NOT EXISTS (
            SELECT 1
            FROM app.agreement_acceptances
            WHERE agreement_type = 'license'
              AND agreement_version = v_license_version
        );
    need_service_row := v_service_accepted
        AND NOT EXISTS (
            SELECT 1
            FROM app.agreement_acceptances
            WHERE agreement_type = 'service'
              AND agreement_version = service_version_text
              AND action = 'accepted'
        );

    IF v_license_accepted THEN
        IF btrim(COALESCE(v_license_version, '')) IS DISTINCT FROM '2.0' THEN
            RAISE EXCEPTION 'cannot backfill license acceptance: license_version % is not canonical version 2.0', v_license_version;
        END IF;
        UPDATE app.instance
           SET license_text_sha256 = COALESCE(license_text_sha256, license_sha),
               license_locale = COALESCE(license_locale, 'en'),
               last_acceptance_source = COALESCE(last_acceptance_source, 'first_login')
         WHERE id = 1;
    END IF;

    IF v_service_accepted THEN
        IF service_version_text IS DISTINCT FROM '1.0' THEN
            RAISE EXCEPTION 'cannot backfill service acceptance: service_version % is not canonical version 1.0', v_service_version;
        END IF;
        UPDATE app.instance
           SET service_text_sha256 = COALESCE(service_text_sha256, service_sha),
               service_locale = COALESCE(service_locale, 'en')
         WHERE id = 1;
    END IF;

    IF need_license_row OR need_service_row THEN
        SELECT c.user_id, c.username, c.full_name, c.email
          INTO actor_user_id, actor_username, actor_full_name, actor_email
        FROM (
            SELECT u.user_id,
                   u.username,
                   sp.display_name AS full_name,
                   sp.email,
                   CASE WHEN sp.user_agreement_accepted IS TRUE THEN 0 ELSE 1 END AS sort_group,
                   sp.user_agreement_acceptance_time AS sort_time,
                   u.created_at AS sort_created
            FROM app.users u
            JOIN app.users_standard_profiles sp ON sp.user_id = u.user_id
            WHERE btrim(COALESCE(u.username, '')) <> ''
              AND (
                  sp.user_agreement_accepted IS TRUE
                  OR u.user_id = '550e8400-e29b-41d4-a716-446655440001'
              )
        ) c
        ORDER BY c.sort_group ASC,
                 c.sort_time DESC NULLS LAST,
                 c.sort_created DESC NULLS LAST,
                 c.user_id ASC
        LIMIT 1;

        IF actor_user_id IS NULL THEN
            RAISE EXCEPTION 'cannot backfill agreement acceptance: no user with user_agreement_accepted = true and no built-in admin user';
        END IF;
    END IF;

    IF need_license_row THEN
        IF char_length(btrim(COALESCE(v_organization_name, ''))) NOT BETWEEN 1 AND 255
           OR v_region IS NULL
           OR v_region NOT IN ('KZ', 'RU', 'ROW')
           OR char_length(btrim(COALESCE(v_schema_version, ''))) NOT BETWEEN 1 AND 32
        THEN
            RAISE EXCEPTION 'cannot backfill license acceptance: organization_name, region, or schema_version is not ledger-valid';
        END IF;

        INSERT INTO app.agreement_acceptances (
            agreement_type,
            agreement_version,
            action,
            document_sha256,
            document_locale,
            organization_name,
            region,
            app_version,
            accepted_at,
            source,
            actor_type,
            accepted_by_user_id,
            accepted_by_username,
            accepted_by_full_name,
            accepted_by_email,
            authority_confirmed
        ) VALUES (
            'license',
            v_license_version,
            'accepted',
            COALESCE(v_license_text_sha256, license_sha),
            COALESCE(v_license_locale, 'en'),
            btrim(v_organization_name),
            v_region,
            v_schema_version,
            COALESCE(v_license_accepted_at, NOW()),
            'first_login',
            'app_user',
            actor_user_id,
            actor_username,
            actor_full_name,
            actor_email,
            true
        );
    END IF;

    IF need_service_row THEN
        IF char_length(btrim(COALESCE(v_organization_name, ''))) NOT BETWEEN 1 AND 255
           OR v_region IS NULL
           OR v_region NOT IN ('KZ', 'RU', 'ROW')
           OR char_length(btrim(COALESCE(v_schema_version, ''))) NOT BETWEEN 1 AND 32
        THEN
            -- A service acceptance copied from pre-0.28.13 telemetry can exist
            -- without an organization name or region. Inventing either value
            -- would fail the ledger checks and roll back this migration.
            RAISE NOTICE 'm_0.28.16: service agreement is accepted but organization_name, region, or schema_version is not ledger-valid; historical acceptance row was not inserted';
        ELSE
            INSERT INTO app.agreement_acceptances (
                agreement_type,
                agreement_version,
                action,
                document_sha256,
                document_locale,
                organization_name,
                region,
                app_version,
                accepted_at,
                source,
                actor_type,
                accepted_by_user_id,
                accepted_by_username,
                accepted_by_full_name,
                accepted_by_email,
                authority_confirmed
            ) VALUES (
                'service',
                service_version_text,
                'accepted',
                COALESCE(v_service_text_sha256, service_sha),
                COALESCE(v_service_locale, 'en'),
                btrim(v_organization_name),
                v_region,
                v_schema_version,
                COALESCE(v_service_updated_at, NOW()),
                'first_login',
                'app_user',
                actor_user_id,
                actor_username,
                actor_full_name,
                actor_email,
                true
            );
        END IF;
    END IF;
END $$;

-- Copy a non-empty instance organization name onto the system organization
-- while that row is still the untouched seed name and the name is not already
-- used by another organization (app.organizations.org_name is unique).
UPDATE app.organizations AS org
   SET org_name = btrim(inst.organization_name),
       updated_at = NOW()
  FROM app.instance AS inst
 WHERE inst.id = 1
   AND org.is_system = true
   AND btrim(COALESCE(inst.organization_name, '')) <> ''
   AND org.org_name = 'System Organization'
   AND btrim(inst.organization_name) IS DISTINCT FROM org.org_name
   AND NOT EXISTS (
       SELECT 1
       FROM app.organizations AS other
       WHERE other.is_system = false
         AND other.org_name = btrim(inst.organization_name)
   );

ALTER TABLE app.reference_dictionaries
    ADD COLUMN IF NOT EXISTS selection_mode VARCHAR(16) NOT NULL DEFAULT 'any';

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_reference_dictionaries_selection_mode'
          AND conrelid = 'app.reference_dictionaries'::regclass
    ) THEN
        ALTER TABLE app.reference_dictionaries
            ADD CONSTRAINT chk_reference_dictionaries_selection_mode
            CHECK (selection_mode IN ('any', 'leaf_only'));
    END IF;
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_reference_dictionaries_flat_selection_mode'
          AND conrelid = 'app.reference_dictionaries'::regclass
    ) THEN
        ALTER TABLE app.reference_dictionaries
            ADD CONSTRAINT chk_reference_dictionaries_flat_selection_mode
            CHECK (structure_type = 'tree' OR selection_mode = 'any');
    END IF;
END $$;

COMMENT ON COLUMN app.reference_dictionaries.selection_mode IS
    'Selection rule for tree dictionaries: any node (any) or leaves only (leaf_only). Always any for flat dictionaries.';

UPDATE app.reference_dictionaries
SET structure_type = 'tree',
    updated_at = NOW()
WHERE dictionary_id = '00000000-0000-0000-0000-000000000071'
   OR (code = 'positions' AND is_system = true);

-- Regions system tree dictionary. Each former app.regions row becomes an item
-- whose item_id is 00000000-0000-4000-8000- plus the old region_id as 12 hex
-- digits. The six foreign keys below use the same mapping.
INSERT INTO app.reference_dictionaries (
    dictionary_id, code, structure_type, selection_mode, sort_mode, is_active, is_system,
    owner_id, translations, created_by, updated_by
) VALUES (
    '00000000-0000-0000-0000-000000000074',
    'regions',
    'tree',
    'any',
    'alphabetical',
    true,
    true,
    '550e8400-e29b-41d4-a716-446655440001',
    $dict_rgn${"english":{"name":"Regions","description":"Geographical and organizational regions"},"russian":{"name":"Регионы","description":"Географические и организационные регионы"}}$dict_rgn$::jsonb,
    '550e8400-e29b-41d4-a716-446655440001',
    '550e8400-e29b-41d4-a716-446655440001'
)
ON CONFLICT (code) DO UPDATE SET
    structure_type = EXCLUDED.structure_type,
    is_system = EXCLUDED.is_system,
    translations = EXCLUDED.translations;

DO $$
BEGIN
    IF to_regclass('app.regions') IS NOT NULL THEN
        INSERT INTO app.reference_dictionary_items (
            item_id,
            dictionary_id,
            parent_item_id,
            code,
            translations,
            sort_order,
            is_active,
            created_at,
            updated_at
        )
        SELECT
            ('00000000-0000-4000-8000-' || lpad(to_hex(region_id), 12, '0'))::uuid,
            '00000000-0000-0000-0000-000000000074'::uuid,
            NULL,
            'rgn-' || region_id::text,
            jsonb_build_object(
                'english', jsonb_build_object('label', region_name),
                'russian', jsonb_build_object('label', region_name)
            ),
            0,
            true,
            created_at,
            -- app.regions.updated_at is nullable; reference_dictionary_items.updated_at is NOT NULL.
            COALESCE(updated_at, created_at)
        FROM app.regions
        ON CONFLICT (item_id) DO NOTHING;
    END IF;
END $$;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'users'
          AND column_name = 'location_id'
          AND data_type <> 'uuid'
    ) THEN
        ALTER TABLE app.users DROP CONSTRAINT IF EXISTS fk_users_location_region_id;
        ALTER TABLE app.users
            ALTER COLUMN location_id TYPE UUID
            USING CASE WHEN location_id IS NULL THEN NULL ELSE ('00000000-0000-4000-8000-' || lpad(to_hex(location_id), 12, '0'))::uuid END;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'fk_users_location_region_id'
          AND conrelid = 'app.users'::regclass
    ) THEN
        ALTER TABLE app.users
            ADD CONSTRAINT fk_users_location_region_id
            FOREIGN KEY (location_id)
            REFERENCES app.reference_dictionary_items(item_id)
            ON DELETE SET NULL;
    END IF;
END $$;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'organizations'
          AND column_name = 'region_id'
          AND data_type <> 'uuid'
    ) THEN
        ALTER TABLE app.organizations DROP CONSTRAINT IF EXISTS fk_organizations_region_id;
        ALTER TABLE app.organizations
            ALTER COLUMN region_id TYPE UUID
            USING CASE WHEN region_id IS NULL THEN NULL ELSE ('00000000-0000-4000-8000-' || lpad(to_hex(region_id), 12, '0'))::uuid END;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'fk_organizations_region_id'
          AND conrelid = 'app.organizations'::regclass
    ) THEN
        ALTER TABLE app.organizations
            ADD CONSTRAINT fk_organizations_region_id
            FOREIGN KEY (region_id)
            REFERENCES app.reference_dictionary_items(item_id)
            ON DELETE SET NULL;
    END IF;
END $$;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'regions_taxable_categories'
          AND column_name = 'region_id'
          AND data_type <> 'uuid'
    ) THEN
        ALTER TABLE app.regions_taxable_categories DROP CONSTRAINT IF EXISTS fk_regions_taxable_categories_region;
        ALTER TABLE app.regions_taxable_categories
            ALTER COLUMN region_id TYPE UUID
            USING CASE WHEN region_id IS NULL THEN NULL ELSE ('00000000-0000-4000-8000-' || lpad(to_hex(region_id), 12, '0'))::uuid END;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'fk_regions_taxable_categories_region'
          AND conrelid = 'app.regions_taxable_categories'::regclass
    ) THEN
        ALTER TABLE app.regions_taxable_categories
            ADD CONSTRAINT fk_regions_taxable_categories_region
            FOREIGN KEY (region_id)
            REFERENCES app.reference_dictionary_items(item_id)
            ON DELETE CASCADE;
    END IF;
END $$;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'product_regions'
          AND column_name = 'region_id'
          AND data_type <> 'uuid'
    ) THEN
        ALTER TABLE app.product_regions DROP CONSTRAINT IF EXISTS fk_product_regions_region;
        ALTER TABLE app.product_regions
            ALTER COLUMN region_id TYPE UUID
            USING CASE WHEN region_id IS NULL THEN NULL ELSE ('00000000-0000-4000-8000-' || lpad(to_hex(region_id), 12, '0'))::uuid END;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'fk_product_regions_region'
          AND conrelid = 'app.product_regions'::regclass
    ) THEN
        ALTER TABLE app.product_regions
            ADD CONSTRAINT fk_product_regions_region
            FOREIGN KEY (region_id)
            REFERENCES app.reference_dictionary_items(item_id)
            ON DELETE CASCADE;
    END IF;
END $$;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'price_lists_info'
          AND column_name = 'region_id'
          AND data_type <> 'uuid'
    ) THEN
        ALTER TABLE app.price_lists_info DROP CONSTRAINT IF EXISTS fk_price_lists_info_region_id;
        ALTER TABLE app.price_lists_info
            ALTER COLUMN region_id TYPE UUID
            USING CASE WHEN region_id IS NULL THEN NULL ELSE ('00000000-0000-4000-8000-' || lpad(to_hex(region_id), 12, '0'))::uuid END;
    END IF;

    -- Skip once the column has been moved onto app.price_list_regions.
    IF EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'price_lists_info'
          AND column_name = 'region_id'
    ) AND NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'fk_price_lists_info_region_id'
          AND conrelid = 'app.price_lists_info'::regclass
    ) THEN
        ALTER TABLE app.price_lists_info
            ADD CONSTRAINT fk_price_lists_info_region_id
            FOREIGN KEY (region_id)
            REFERENCES app.reference_dictionary_items(item_id)
            ON DELETE SET NULL;
    END IF;
END $$;

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'work_item_forms'
          AND column_name = 'region_id'
          AND data_type <> 'uuid'
    ) THEN
        ALTER TABLE app.work_item_forms DROP CONSTRAINT IF EXISTS fk_work_item_forms_region_id;
        -- The check mentions region_id. Drop it so the type change cannot be rejected, then restore it.
        ALTER TABLE app.work_item_forms DROP CONSTRAINT IF EXISTS chk_work_item_forms_region_kind;
        ALTER TABLE app.work_item_forms
            ALTER COLUMN region_id TYPE UUID
            USING CASE WHEN region_id IS NULL THEN NULL ELSE ('00000000-0000-4000-8000-' || lpad(to_hex(region_id), 12, '0'))::uuid END;
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'chk_work_item_forms_region_kind'
          AND conrelid = 'app.work_item_forms'::regclass
    ) THEN
        ALTER TABLE app.work_item_forms
            ADD CONSTRAINT chk_work_item_forms_region_kind
            CHECK ((work_item_kind = 'organization' AND region_id IS NOT NULL) OR (work_item_kind <> 'organization' AND region_id IS NULL));
    END IF;

    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'fk_work_item_forms_region_id'
          AND conrelid = 'app.work_item_forms'::regclass
    ) THEN
        ALTER TABLE app.work_item_forms
            ADD CONSTRAINT fk_work_item_forms_region_id
            FOREIGN KEY (region_id)
            REFERENCES app.reference_dictionary_items(item_id)
            ON DELETE RESTRICT;
    END IF;
END $$;

COMMENT ON COLUMN app.users.location_id IS
    'Reference to app.reference_dictionary_items(item_id) (regions dictionary). When a region is deleted, user locations are automatically set to NULL.';
COMMENT ON COLUMN app.organizations.region_id IS 'Reference to app.reference_dictionary_items(item_id) (regions dictionary). Determines which regional organization form applies. Set to NULL when the region is deleted.';
COMMENT ON COLUMN app.regions_taxable_categories.region_id IS 'Reference to app.reference_dictionary_items(item_id) (regions dictionary).';
COMMENT ON CONSTRAINT fk_regions_taxable_categories_region ON app.regions_taxable_categories IS
    'Foreign key to app.reference_dictionary_items(item_id) (regions dictionary) with CASCADE delete - when region is deleted, all categories for that region are deleted';
COMMENT ON COLUMN app.product_regions.region_id IS 'Reference to app.reference_dictionary_items(item_id) (regions dictionary).';
COMMENT ON CONSTRAINT fk_product_regions_region ON app.product_regions IS
    'Foreign key to app.reference_dictionary_items(item_id) (regions dictionary) with CASCADE delete - when region is deleted, all product associations are automatically deleted';
-- Copy UUID region bindings, then drop app.price_lists_info.region_id. Non-null values are copied first, so no binding is lost.
CREATE TABLE IF NOT EXISTS app.price_list_regions (
    price_list_id INTEGER NOT NULL,
    region_id UUID NOT NULL,

    PRIMARY KEY (price_list_id, region_id),

    CONSTRAINT uq_price_list_regions_region_id
        UNIQUE (region_id),

    CONSTRAINT fk_price_list_regions_price_list
        FOREIGN KEY (price_list_id)
        REFERENCES app.price_lists_info(price_list_id)
        ON DELETE CASCADE,

    CONSTRAINT fk_price_list_regions_region
        FOREIGN KEY (region_id)
        REFERENCES app.reference_dictionary_items(item_id)
        ON DELETE CASCADE
);

DO $$
BEGIN
    IF EXISTS (
        SELECT 1
        FROM information_schema.columns
        WHERE table_schema = 'app'
          AND table_name = 'price_lists_info'
          AND column_name = 'region_id'
    ) THEN
        INSERT INTO app.price_list_regions (price_list_id, region_id)
        SELECT price_list_id, region_id
        FROM app.price_lists_info
        WHERE region_id IS NOT NULL
        ON CONFLICT (region_id) DO NOTHING;
    END IF;
END $$;

DROP INDEX IF EXISTS app.idx_price_lists_info_region_id_unique;
ALTER TABLE app.price_lists_info DROP CONSTRAINT IF EXISTS fk_price_lists_info_region_id;
ALTER TABLE app.price_lists_info DROP COLUMN IF EXISTS region_id;

COMMENT ON TABLE app.price_list_regions IS 'Binds price lists to regions-dictionary items. One price list can bind many regions, and each region is assigned to only one price list.';
COMMENT ON COLUMN app.price_list_regions.price_list_id IS 'Price list this binding belongs to. Deleting the price list removes its bindings.';
COMMENT ON COLUMN app.price_list_regions.region_id IS 'The item is a regions-dictionary item. Each region is assigned to only one price list. Deleting the dictionary item removes the binding.';
COMMENT ON COLUMN app.work_item_forms.region_id IS 'Region binding for organization forms (nullable for other kinds; required when work_item_kind is organization). References app.reference_dictionary_items(item_id) (regions dictionary). ON DELETE RESTRICT prevents deleting a region that still has an organization form.';

DO $$
BEGIN
    IF to_regclass('app.regions') IS NOT NULL THEN
        DROP TRIGGER IF EXISTS trg_regions_updated_at ON app.regions;
        DROP TABLE IF EXISTS app.regions;
    END IF;
END $$;

UPDATE app.event_object_schemas
SET
    core_schema = jsonb_set(
        core_schema,
        '{properties,location_id}',
        jsonb_build_object(
            'type', '["string","null"]'::jsonb,
            'format', 'uuid',
            'x-label', core_schema #> '{properties,location_id,x-label}',
            'x-description', core_schema #> '{properties,location_id,x-description}'
        )
    ),
    example_core = jsonb_set(
        example_core,
        '{location_id}',
        '"00000000-0000-4000-8000-000000000001"'::jsonb
    )
WHERE object_key = 'users.user'
  AND schema_version = 1;

UPDATE app.event_objects
SET description = '{"english":"A standard or system user account in app.users and app.users_standard_profiles. payload.custom includes enabled administrator-defined fields and resolves reference dictionary fields, both system and custom, linked and snapshot, with dictionary_id, dictionary_code, binding_mode, multiple, and item { id, code, label, path? }.","russian":"Стандартная или системная учётная запись в app.users и app.users_standard_profiles. payload.custom включает поля, включённые администратором, и раскрывает поля справочников, системные и пользовательские, в режимах linked и snapshot, с dictionary_id, dictionary_code, binding_mode, multiple и элементом { id, code, label, path? }."}'::jsonb
WHERE object_key = 'users.user';

UPDATE app.event_objects
SET
    has_custom = true,
    description = '{"english":"A bot account in app.users and app.users_bot_profiles, including its accountable user, derived organization, active API key metadata, and webhook notification channel settings. payload.custom includes enabled administrator-defined fields and resolves reference dictionary fields, both system and custom, linked and snapshot, with dictionary_id, dictionary_code, binding_mode, multiple, and item { id, code, label, path? }.","russian":"Учётная запись бота в app.users и app.users_bot_profiles, включая ответственного пользователя, производную организацию, метаданные активного API-ключа и настройки вебхук-канала уведомлений. payload.custom включает поля, включённые администратором, и раскрывает поля справочников, системные и пользовательские, в режимах linked и snapshot, с dictionary_id, dictionary_code, binding_mode, multiple и элементом { id, code, label, path? }."}'::jsonb
WHERE object_key = 'users.bot';

-- users.bot event type descriptions match db/init/08_system_entities.sql.
UPDATE app.event_types AS et
SET description = v.description
FROM (VALUES
    ('users.bot.created', $users_bot_created_desc${"english":"Published by the users module in the same transaction that inserts a bot account into app.users and app.users_bot_profiles. object_id is the new bot user id. object_version is 1. initiator_user_id is the account that created the bot.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. There is no changes block: the bot is created, not changed.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая вставляет учётную запись бота в app.users и app.users_bot_profiles. object_id — id новой учётной записи бота. object_version равен 1. initiator_user_id — учётная запись, которая создала бота.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. Блока changes нет: бот создаётся, а не изменяется.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_created_desc$::jsonb),
    ('users.bot.status_changed', $users_bot_status_changed_desc${"english":"Published by the users module in the same transaction that changes account_status of a bot. object_id is the bot user id. object_version is app.users.object_version after this change. initiator_user_id is the account that changed the status.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the attributes that differ, including account_status.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет account_status бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила статус.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов, которые отличаются, включая account_status.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_status_changed_desc$::jsonb),
    ('users.bot.accountable_changed', $users_bot_accountable_changed_desc${"english":"Published by the users module in the same transaction that changes the accountable user of a bot. object_id is the bot user id. object_version is app.users.object_version after this change. initiator_user_id is the account that changed the accountable user.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the attributes that differ, including accountable_user_id. organization_id is included when the derived organization differs as well.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет ответственного пользователя бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, которая сменила ответственного.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов, которые отличаются, включая accountable_user_id. organization_id входит в changes, если изменилась и вычисленная организация.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_accountable_changed_desc$::jsonb),
    ('users.bot.organization_changed', $users_bot_organization_changed_desc${"english":"Published by the users module in the same transaction that changes the organization derived for a bot. object_id is the bot user id. object_version is app.users.object_version after this change. initiator_user_id is the account that caused the organization change.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the attributes that differ, including organization_id.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая меняет организацию, вычисленную для бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого изменения. initiator_user_id — учётная запись, из-за которой изменилась организация.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов, которые отличаются, включая organization_id.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_organization_changed_desc$::jsonb),
    ('users.bot.updated', $users_bot_updated_desc${"english":"Published by the users module in the same transaction that updates a bot account when at least one core or custom attribute changes. object_id is the bot user id. object_version is app.users.object_version after this update. initiator_user_id is the account that saved the bot.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the core and custom attributes that differ. An update that changes nothing is not published.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая обновляет учётную запись бота, если изменился хотя бы один атрибут core или custom. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого обновления. initiator_user_id — учётная запись, которая сохранила бота.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов core и custom, которые отличаются. Обновление без отличий не публикуется.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_updated_desc$::jsonb),
    ('users.bot.api_key_issued', $users_bot_api_key_issued_desc${"english":"Published by the users module in the same transaction that issues an API key for a bot. object_id is the bot user id. object_version is app.users.object_version after the key is issued. initiator_user_id is the account that issued the key.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. active_api_key_id, active_api_key_name, active_api_key_prefix, and active_api_key_expires_at describe the key that is active after issuance. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users в той же транзакции, которая выпускает API-ключ бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после выпуска ключа. initiator_user_id — учётная запись, которая выпустила ключ.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. active_api_key_id, active_api_key_name, active_api_key_prefix и active_api_key_expires_at описывают ключ, который активен после выпуска. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_bot_api_key_issued_desc$::jsonb),
    ('users.bot.api_key_rotated', $users_bot_api_key_rotated_desc${"english":"Published by the users module in the same transaction that replaces the active API key of a bot with a new key. object_id is the bot user id. object_version is app.users.object_version after the rotation. initiator_user_id is the account that rotated the key.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. The active API key fields in core describe the replacement key. The new secret and the previous secret are not included. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users в той же транзакции, которая заменяет активный API-ключ бота новым. object_id — id учётной записи бота. object_version — значение app.users.object_version после перевыпуска. initiator_user_id — учётная запись, которая перевыпустила ключ.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. Поля активного API-ключа в core описывают новый ключ. Новый секрет и прежний секрет не входят в событие. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_bot_api_key_rotated_desc$::jsonb),
    ('users.bot.api_key_revoked', $users_bot_api_key_revoked_desc${"english":"Published by the users module in the same transaction that revokes the active API key of a bot. object_id is the bot user id. object_version is app.users.object_version after the revocation. initiator_user_id is the account that revoked the key.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. The active API key fields in core are null when no key remains active. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users в той же транзакции, которая отзывает активный API-ключ бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после отзыва. initiator_user_id — учётная запись, которая отозвала ключ.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. Поля активного API-ключа в core равны null, если активного ключа не осталось. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_bot_api_key_revoked_desc$::jsonb),
    ('users.bot.api_key_deleted', $users_bot_api_key_deleted_desc${"english":"Published by the users module in the same transaction that deletes an API key of a bot. object_id is the bot user id. object_version is app.users.object_version after the deletion. initiator_user_id is the account that deleted the key.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. The active API key fields in core describe the key that is still active, or are null when none remains. There is no changes block.\n\nTypical subscribers: audit and security monitoring.","russian":"Публикуется модулем users в той же транзакции, которая удаляет API-ключ бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после удаления. initiator_user_id — учётная запись, которая удалила ключ.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. Поля активного API-ключа в core описывают ключ, который ещё активен, или равны null, если активного ключа не осталось. Блока changes нет.\n\nТипичные подписчики: аудит и контроль безопасности."}$users_bot_api_key_deleted_desc$::jsonb),
    ('users.bot.notification_channels_updated', $users_bot_notification_channels_updated_desc${"english":"Published by the users module in the same transaction that updates the webhook notification channel of a bot. object_id is the bot user id. object_version is app.users.object_version after this update. initiator_user_id is the account that saved the channel settings.\n\ncore carries the full bot snapshot: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom carries the administrator-defined fields of the bot form: form_version_id and fields, each field with a key, a type, and a value. changes carries {from, to} pairs for the attributes that differ, including webhook_enabled, webhook_preset, webhook_url, and webhook_secret_configured. The webhook secret itself is not included.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая обновляет вебхук-канал уведомлений бота. object_id — id учётной записи бота. object_version — значение app.users.object_version после этого обновления. initiator_user_id — учётная запись, которая сохранила настройки канала.\n\ncore содержит полный снимок бота: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom содержит поля, которые администратор добавил в форму бота: form_version_id и fields, у каждого поля ключ, тип и значение. changes содержит пары {from, to} для атрибутов, которые отличаются, включая webhook_enabled, webhook_preset, webhook_url и webhook_secret_configured. Сам секрет вебхука не входит в событие.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_notification_channels_updated_desc$::jsonb),
    ('users.bot.deleted', $users_bot_deleted_desc${"english":"Published by the users module in the same transaction that deletes a bot account. object_id is the deleted bot user id. object_version is the object_version the row held when it was deleted. initiator_user_id is the account that deleted the bot.\n\ncore carries the final snapshot of the bot right before deletion: username, account type, account status, display name, description, accountable user, organization, expiration time, session token version, active API key id, name, prefix and expiration, the webhook enabled flag, webhook preset, webhook URL, and whether a webhook secret is stored. The API key secret and the webhook secret are not included. custom is null. There is no changes block.\n\nTypical subscribers: audit and notifications.","russian":"Публикуется модулем users в той же транзакции, которая удаляет учётную запись бота. object_id — id удалённой учётной записи бота. object_version — значение object_version, которое строка имела в момент удаления. initiator_user_id — учётная запись, которая удалила бота.\n\ncore содержит финальный снимок бота непосредственно перед удалением: имя пользователя, тип учётной записи, статус, отображаемое имя, описание, ответственного пользователя, организацию, срок действия, версию токенов сессии, идентификатор, название, префикс и срок действия активного API-ключа, признак включения вебхука, пресет вебхука, URL вебхука и признак того, что секрет вебхука сохранён. Секрет API-ключа и секрет вебхука в снимок не входят. custom равен null. Блока changes нет.\n\nТипичные подписчики: аудит и уведомления."}$users_bot_deleted_desc$::jsonb)
) AS v(event_type, description)
WHERE et.event_type = v.event_type;

-- Process procedure catalog.
-- created_at stays at the first insert: conflict updates do not touch it.
-- Generated by db/procedures/generate_procedures_sql.py. Do not edit by hand.
INSERT INTO app.process_procedure_namespaces (
    namespace_key, kind, name, description, is_system
) VALUES
(
    'users',
    'module',
    $pp_ns_users_name${"english": "Users", "russian": "Пользователи"}$pp_ns_users_name$::jsonb,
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

-- ---------------------------------------------------------------------------
-- Bot profile pin and default bot form v1
-- ---------------------------------------------------------------------------
-- answers and form_version_id are appended after updated_by. ADD COLUMN
-- appends, so metadata is dropped first. NULL form_version_id means the
-- default bot skeleton applies until the backfill below.

ALTER TABLE app.users_bot_profiles DROP COLUMN IF EXISTS metadata;

ALTER TABLE app.users_bot_profiles
    ADD COLUMN IF NOT EXISTS answers JSONB NOT NULL DEFAULT '{}'::jsonb;

ALTER TABLE app.users_bot_profiles
    ADD COLUMN IF NOT EXISTS form_version_id UUID;

COMMENT ON COLUMN app.users_bot_profiles.answers IS
  'Custom field answers keyed by field key from the bot profile''s pinned form version (app.users_bot_profiles.form_version_id).';
COMMENT ON COLUMN app.users_bot_profiles.form_version_id IS
  'Work item form version this bot profile is currently pinned to. NULL means the default bot skeleton applies. Advances only on explicit forward migration.';

-- Deferred FK: app.users_bot_profiles is created earlier than app.work_item_form_versions.
-- RESTRICT prevents deleting a form version still referenced by a bot profile.
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'fk_users_bot_profiles_form_version_id'
          AND conrelid = 'app.users_bot_profiles'::regclass
    ) THEN
        ALTER TABLE app.users_bot_profiles
            ADD CONSTRAINT fk_users_bot_profiles_form_version_id
            FOREIGN KEY (form_version_id)
            REFERENCES app.work_item_form_versions(id) ON DELETE RESTRICT;
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_users_bot_profiles_form_version_id
    ON app.users_bot_profiles USING btree (form_version_id);

-- At most one bot form per installation.
CREATE UNIQUE INDEX IF NOT EXISTS uq_work_item_forms_single_bot
    ON app.work_item_forms (work_item_kind)
    WHERE (work_item_kind = 'bot');

-- =============================================================================
-- Default Bot Form (v1)
-- =============================================================================
-- created_by is NOT NULL on app.work_item_forms and app.work_item_form_versions
-- and has no default, so both rows record the seeded admin principal.
-- current_version_id stays NULL until the active version row exists
-- (tgr_work_item_forms_validate_current_version).

INSERT INTO app.work_item_forms (
    id, form_id, work_item_kind, name, current_version_id,
    owner_user_id, created_by, updated_by
) VALUES (
    '00000000-0000-0000-0000-000000000075',
    'form-bot1',
    'bot',
    'Bot profile',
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
    '00000000-0000-0000-0000-000000000076',
    '00000000-0000-0000-0000-000000000075',
    1,
    'active'::app.work_item_form_version_status,
    $bot_form_v1${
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
        "key": "display_name",
        "type": "text",
        "required": true,
        "section": "core",
        "label": { "english": "display name", "russian": "отображаемое имя" },
        "maxLength": 255
      },
      {
        "key": "accountable_user_id",
        "type": "select",
        "required": true,
        "section": "core",
        "label": { "english": "accountable user", "russian": "ответственный пользователь" }
      },
      {
        "key": "description",
        "type": "textarea",
        "required": false,
        "section": "core",
        "label": { "english": "description", "russian": "описание" },
        "enabled": true,
        "maxLength": 5000
      }
    ]
  },
  "allowRequesterUrgency": false
}$bot_form_v1$::jsonb,
    NOW(),
    '550e8400-e29b-41d4-a716-446655440001',
    '550e8400-e29b-41d4-a716-446655440001'
)
ON CONFLICT (id) DO NOTHING;

UPDATE app.work_item_forms
SET current_version_id = '00000000-0000-0000-0000-000000000076'
WHERE id = '00000000-0000-0000-0000-000000000075';

UPDATE app.users_bot_profiles
SET form_version_id = '00000000-0000-0000-0000-000000000076'
WHERE form_version_id IS NULL;

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.28.16',
        'Added agreement_documents, append-only agreement_acceptances, instance agreement fingerprints, system notification category, system organization name backfill, reference_dictionaries.selection_mode, and users.user.* process procedures; migrated app.regions into the regions system tree dictionary. Dropped users_bot_profiles.metadata. Added users_bot_profiles.answers and form_version_id (fk_users_bot_profiles_form_version_id ON DELETE RESTRICT, idx_users_bot_profiles_form_version_id) and uq_work_item_forms_single_bot. Seeded the default bot form form-bot1 v1 and backfilled users_bot_profiles.form_version_id where it was NULL. Set users.bot has_custom = true and updated the users.bot and users.bot.* event catalog descriptions.'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.28.16', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
