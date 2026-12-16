-- Ensure LoveCod's receipt deadline cleanup is scheduled in Supabase's cron schema.
-- Safe to re-run: replaces only this named job and leaves all other jobs untouched.
DO $schedule_expiry$
DECLARE v_job_id bigint;
BEGIN
  IF to_regclass('cron.job') IS NULL
     OR to_regprocedure('cron.schedule(text,text,text)') IS NULL
     OR to_regprocedure('cron.unschedule(bigint)') IS NULL THEN
    RAISE NOTICE 'pg_cron unavailable; expiry remains enforced by public RPCs';
    RETURN;
  END IF;

  FOR v_job_id IN
    SELECT jobid FROM cron.job
    WHERE jobname = 'lovecod-expire-unsubmitted-orders'
  LOOP
    PERFORM cron.unschedule(v_job_id);
  END LOOP;

  PERFORM cron.schedule(
    'lovecod-expire-unsubmitted-orders',
    '*/5 * * * *',
    'SELECT public.expire_unsubmitted_orders();'
  );
EXCEPTION WHEN undefined_table OR invalid_schema_name OR undefined_function THEN
  RAISE NOTICE 'pg_cron unavailable; expiry remains enforced by public RPCs';
END;
$schedule_expiry$;
