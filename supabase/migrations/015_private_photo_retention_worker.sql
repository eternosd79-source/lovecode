-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 015
-- Safe retention worker for unreferenced private gift photos.
-- Uses the Storage API from Edge Function; never deletes storage.objects rows.
-- ============================================================

BEGIN;

CREATE OR REPLACE FUNCTION public.dispatch_gift_photo_cleanup_worker()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $dispatch$
DECLARE
  v_url text;
  v_api_key text;
  v_edge_secret text;
  v_enabled text;
  v_request_id bigint;
BEGIN
  IF to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL
     OR to_regclass('vault.decrypted_secrets') IS NULL THEN
    RAISE NOTICE 'Photo cleanup worker is not configured; enable pg_net and configure Vault';
    RETURN NULL;
  END IF;

  SELECT
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_url'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_api_key'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_edge_secret'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_enabled')
    INTO v_url, v_api_key, v_edge_secret, v_enabled
    FROM vault.decrypted_secrets
   WHERE name IN (
     'gift_photo_cleanup_url',
     'gift_photo_cleanup_api_key',
     'gift_photo_cleanup_edge_secret',
     'gift_photo_cleanup_enabled'
   );

  IF coalesce(v_enabled, '') <> 'true' THEN
    RETURN NULL;
  END IF;

  IF coalesce(v_url, '') !~ '^https://[a-z0-9-]+\.supabase\.co/functions/v1/cleanup-orphaned-gift-photos$'
     OR coalesce(v_api_key, '') = ''
     OR coalesce(v_edge_secret, '') = '' THEN
    RAISE NOTICE 'Photo cleanup Vault secrets are missing or invalid';
    RETURN NULL;
  END IF;

  EXECUTE
    'SELECT net.http_post(url := $1, body := $2, headers := $3, timeout_milliseconds := $4)'
    INTO v_request_id
    USING
      v_url,
      jsonb_build_object('dry_run', false),
      jsonb_build_object(
        'Content-Type', 'application/json',
        'apikey', v_api_key,
        'x-edge-secret', v_edge_secret
      ),
      10000;
  RETURN v_request_id;
END;
$dispatch$;

CREATE OR REPLACE FUNCTION public.schedule_gift_photo_cleanup_worker()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $schedule$
DECLARE
  v_url text;
  v_api_key text;
  v_edge_secret text;
  v_enabled text;
  v_job_id bigint;
  v_old_job_id bigint;
BEGIN
  IF to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL
     OR to_regclass('vault.decrypted_secrets') IS NULL
     OR to_regclass('cron.job') IS NULL
     OR to_regprocedure('cron.schedule(text,text,text)') IS NULL
     OR to_regprocedure('cron.unschedule(bigint)') IS NULL THEN
    RAISE EXCEPTION 'Enable pg_net and ensure Vault and pg_cron are available before scheduling photo cleanup';
  END IF;

  SELECT
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_url'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_api_key'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_edge_secret'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_enabled')
    INTO v_url, v_api_key, v_edge_secret, v_enabled
    FROM vault.decrypted_secrets
   WHERE name IN (
     'gift_photo_cleanup_url',
     'gift_photo_cleanup_api_key',
     'gift_photo_cleanup_edge_secret',
     'gift_photo_cleanup_enabled'
   );

  IF coalesce(v_enabled, '') <> 'true' THEN
    RAISE EXCEPTION 'Set gift_photo_cleanup_enabled=true in Vault only after validating a dry run';
  END IF;

  IF coalesce(v_url, '') !~ '^https://[a-z0-9-]+\.supabase\.co/functions/v1/cleanup-orphaned-gift-photos$'
     OR coalesce(v_api_key, '') = ''
     OR coalesce(v_edge_secret, '') = '' THEN
    RAISE EXCEPTION 'Create the photo cleanup URL, API key, edge secret and enabled flag in Vault first';
  END IF;

  FOR v_old_job_id IN
    SELECT jobid FROM cron.job WHERE jobname = 'cleanup-orphaned-gift-photos'
  LOOP
    PERFORM cron.unschedule(v_old_job_id);
  END LOOP;

  SELECT cron.schedule(
    'cleanup-orphaned-gift-photos',
    '37 4 * * 0',
    'SELECT public.dispatch_gift_photo_cleanup_worker();'
  ) INTO v_job_id;
  RETURN v_job_id;
END;
$schedule$;

REVOKE ALL ON FUNCTION public.dispatch_gift_photo_cleanup_worker() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.schedule_gift_photo_cleanup_worker() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.dispatch_gift_photo_cleanup_worker() TO postgres;
GRANT EXECUTE ON FUNCTION public.schedule_gift_photo_cleanup_worker() TO postgres;

COMMIT;
