-- Version: 0.29.25
-- Description: Adds automatic rotation policy columns to app.encryption_keys, backfills expiry on the active data key, and registers the daily encryption-rekey pg_cron schedule for system.encryption-rekey.
-- Backend file: m_0.29.25_encryption_rekey_and_hpke.sql
--
-- Changes in v0.29.25:
-- - app.encryption_keys.expires_at defaults to now() + interval '90 days'.
-- - Appends max_operations and operations_count on app.encryption_keys, with chk_encryption_keys_max_operations_positive and chk_encryption_keys_operations_count_nonneg, matching db/init/05_tables.sql.
-- - Sets expires_at to created_at + interval '90 days' on an active data key that has no expiry.
-- - Registers the encryption-rekey pg_cron schedule (19 3 * * *), matching db/init/12_pg_cron_setup.sql.
-- - Sets app.instance.schema_version to 0.29.25.

BEGIN;

-- Automatic DEK rotation policy. New columns are appended so attnum matches
-- a fresh CREATE TABLE in db/init/05_tables.sql.
ALTER TABLE app.encryption_keys ALTER COLUMN expires_at SET DEFAULT (now() + interval '90 days');
ALTER TABLE app.encryption_keys ADD COLUMN IF NOT EXISTS max_operations BIGINT DEFAULT 1000000;
ALTER TABLE app.encryption_keys ADD COLUMN IF NOT EXISTS operations_count BIGINT NOT NULL DEFAULT 0;

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_encryption_keys_max_operations_positive'
          AND conrelid = 'app.encryption_keys'::regclass
    ) THEN
        ALTER TABLE app.encryption_keys
            ADD CONSTRAINT chk_encryption_keys_max_operations_positive
            CHECK (max_operations IS NULL OR max_operations > 0);
    END IF;

    IF NOT EXISTS (
        SELECT 1 FROM pg_constraint
        WHERE conname = 'chk_encryption_keys_operations_count_nonneg'
          AND conrelid = 'app.encryption_keys'::regclass
    ) THEN
        ALTER TABLE app.encryption_keys
            ADD CONSTRAINT chk_encryption_keys_operations_count_nonneg
            CHECK (operations_count >= 0);
    END IF;
END $$;

-- A key created before this release gets the same 90-day lifetime. A key
-- older than that is due on the next encryption-rekey run.
UPDATE app.encryption_keys
SET expires_at = created_at + interval '90 days'
WHERE purpose = 'data' AND status = 'active' AND expires_at IS NULL;

-- encryption-rekey: enqueue the rekey job daily at 03:19 (PostgreSQL server time).
DO $$
BEGIN
    PERFORM cron.unschedule('encryption-rekey');
EXCEPTION WHEN OTHERS THEN
    NULL;
END $$;

SELECT cron.schedule(
    'encryption-rekey',
    '19 3 * * *',
    $$INSERT INTO app.worker_jobs (job_type, payload) VALUES ('system.encryption-rekey', '{}'::jsonb)$$
);

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.29.25',
        'Adds a 90-day default expiry, max_operations, and operations_count to app.encryption_keys, backfills expiry on the active data key, and registers the daily encryption-rekey schedule'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.29.25', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
