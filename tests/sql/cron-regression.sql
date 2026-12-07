-- Regression tests for migration 012 and the rate-limit cleanup routine.
DO $test_cron_registration$
DECLARE
  v_job_count integer;
  v_schedule text;
  v_command text;
  v_active boolean;
BEGIN
  SELECT count(*)
    INTO v_job_count
    FROM cron.job
   WHERE jobname = 'cleanup-gift-delivery-rate-limits';

  IF v_job_count <> 1 THEN
    RAISE EXCEPTION
      'expected exactly one cleanup cron job, found %',
      v_job_count;
  END IF;

  SELECT schedule, command, active
    INTO v_schedule, v_command, v_active
    FROM cron.job
   WHERE jobname = 'cleanup-gift-delivery-rate-limits';

  IF v_schedule IS DISTINCT FROM '17 * * * *'
     OR v_command IS DISTINCT FROM
       'SELECT public.cleanup_gift_delivery_rate_limits();'
     OR v_active IS DISTINCT FROM true THEN
    RAISE EXCEPTION
      'cleanup cron job has an unexpected definition: %, %, %',
      v_schedule, v_command, v_active;
  END IF;

  IF has_function_privilege(
       'anon',
       'public.cleanup_gift_delivery_rate_limits()',
       'EXECUTE'
     )
     OR has_function_privilege(
       'authenticated',
       'public.cleanup_gift_delivery_rate_limits()',
       'EXECUTE'
     ) THEN
    RAISE EXCEPTION 'browser roles can execute the private cleanup routine';
  END IF;

  IF NOT has_function_privilege(
    'service_role',
    'public.cleanup_gift_delivery_rate_limits()',
    'EXECUTE'
  ) THEN
    RAISE EXCEPTION 'service_role must retain the cleanup routine grant';
  END IF;
END;
$test_cron_registration$;

-- The cleanup routine removes stale rows from both counter tables, but
-- leaves counters within the 24-hour retention window untouched.
DO $test_rate_limit_cleanup$
DECLARE
  v_old_gift_key text := encode(gen_random_bytes(32), 'hex');
  v_new_gift_key text := encode(gen_random_bytes(32), 'hex');
  v_old_api_key text := encode(gen_random_bytes(32), 'hex');
  v_new_api_key text := encode(gen_random_bytes(32), 'hex');
  v_deleted integer;
BEGIN
  INSERT INTO public.gift_delivery_rate_limits (
    key_hash, window_started_at, request_count, updated_at
  )
  VALUES
    (v_old_gift_key, now() - interval '48 hours', 1, now() - interval '48 hours'),
    (v_new_gift_key, now(), 1, now());

  INSERT INTO private.api_rate_limits (
    scope, key_hash, window_started_at, request_count, updated_at
  )
  VALUES
    ('create-order', v_old_api_key, now() - interval '48 hours', 1, now() - interval '48 hours'),
    ('create-order', v_new_api_key, now(), 1, now());

  v_deleted := public.cleanup_gift_delivery_rate_limits();

  IF v_deleted <> 2 THEN
    RAISE EXCEPTION 'expected 2 stale counters deleted, found %', v_deleted;
  END IF;

  IF EXISTS (
    SELECT 1 FROM public.gift_delivery_rate_limits
    WHERE key_hash = v_old_gift_key
  ) OR EXISTS (
    SELECT 1 FROM private.api_rate_limits
    WHERE key_hash = v_old_api_key
      AND scope = 'create-order'
  ) THEN
    RAISE EXCEPTION 'stale rate-limit counters were not removed';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.gift_delivery_rate_limits
    WHERE key_hash = v_new_gift_key
  ) OR NOT EXISTS (
    SELECT 1 FROM private.api_rate_limits
    WHERE key_hash = v_new_api_key
      AND scope = 'create-order'
  ) THEN
    RAISE EXCEPTION 'recent rate-limit counters were removed too early';
  END IF;
END;
$test_rate_limit_cleanup$;

-- Do not leave a scheduled task behind when running this suite locally.
SELECT cron.unschedule(jobid)
FROM cron.job
WHERE jobname = 'cleanup-gift-delivery-rate-limits';
