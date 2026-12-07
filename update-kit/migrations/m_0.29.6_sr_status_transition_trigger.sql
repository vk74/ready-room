-- Version: 0.29.6
-- Description: Adds the service request status transition trigger. app.tgr_service_requests_status_transition rejects a status change that is not on the domain graph. The same status is a no-op. closed, cancelled, and failed are terminal. Any other change raises check_violation (23514).
-- Backend file: m_0.29.6_sr_status_transition_trigger.sql
--
-- Changes in v0.29.6:
-- - app.tgr_service_requests_status_transition and trigger tgr_service_requests_status_transition BEFORE UPDATE on app.service_requests. The function body matches db/init/05_tables.sql.

BEGIN;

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
        ('new', 'failed'),
        ('in_progress', 'paused'),
        ('in_progress', 'resolved'),
        ('in_progress', 'cancelled'),
        ('in_progress', 'failed'),
        ('paused', 'in_progress'),
        ('paused', 'resolved'),
        ('paused', 'cancelled'),
        ('paused', 'failed'),
        ('reopened', 'in_progress'),
        ('reopened', 'paused'),
        ('reopened', 'resolved'),
        ('reopened', 'cancelled'),
        ('reopened', 'failed'),
        ('resolved', 'reopened'),
        ('resolved', 'closed'),
        ('resolved', 'failed')
    ) THEN
        RETURN NEW;
    END IF;

    RAISE EXCEPTION 'service request %: invalid status transition from % to %', OLD.id, OLD.status, NEW.status
        USING ERRCODE = '23514';
END;
$$;

DROP TRIGGER IF EXISTS tgr_service_requests_status_transition ON app.service_requests;
CREATE TRIGGER tgr_service_requests_status_transition
BEFORE UPDATE ON app.service_requests
FOR EACH ROW EXECUTE FUNCTION app.tgr_service_requests_status_transition();

DO $$
BEGIN
    PERFORM app.set_migration_output_summary(
        'm_0.29.6',
        'Service request status transition trigger: same status is a no-op; closed, cancelled, and failed are terminal; any other change off the domain graph raises check_violation (23514)'
    );
END $$;

UPDATE app.instance
SET schema_version = '0.29.6', last_updated_at = NOW()
WHERE id = 1;

COMMIT;
