-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 012
-- Correct the cleanup job registration for Supabase Cron.
--
-- Migration 011 reads pg_extension.extnamespace. On Supabase this can be
-- pg_catalog while Cron's job table and scheduling functions live in cron.
-- Keep this as a forward-only migration; never rewrite the historical 011.
-- ============================================================

BEGIN;

DO $gift_delivery_cron$
DECLARE
  v_job_id bigint;
BEGIN
  -- Supabase documents cron.job and cron.schedule in the cron schema.
  -- Skip only when Cron is genuinely unavailable (e.g. a plain local DB).
  IF to_regclass('cron.job') IS NULL
     OR to_regprocedure('cron.schedule(text,text,text)') IS NULL
     OR to_regprocedure('cron.unschedule(bigint)') IS NULL THEN
    RAISE NOTICE
      'pg_cron is unavailable; cleanup-gift-delivery-rate-limits was not scheduled';
    RETURN;
  END IF;

  -- Remove every previous registration with this stable name. This also
  -- repairs any stale schedule left by a partial or earlier deployment.
  FOR v_job_id IN EXECUTE
    'SELECT jobid FROM cron.job WHERE jobname = $1'
    USING 'cleanup-gift-delivery-rate-limits'
  LOOP
    EXECUTE 'SELECT cron.unschedule($1)' USING v_job_id;
  END LOOP;

  -- Run once per hour. The function removes only counters older than 24h.
  EXECUTE 'SELECT cron.schedule($1, $2, $3)'
    INTO v_job_id
    USING
      'cleanup-gift-delivery-rate-limits',
      '17 * * * *',
      'SELECT public.cleanup_gift_delivery_rate_limits();';

  IF v_job_id IS NULL THEN
    RAISE EXCEPTION
      'pg_cron did not return a job id for gift-delivery rate-limit cleanup';
  END IF;
END;
$gift_delivery_cron$;

COMMIT;
