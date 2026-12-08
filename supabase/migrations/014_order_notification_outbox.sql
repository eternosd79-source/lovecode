-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 014
-- Transactional and idempotent server-side order notification outbox.
-- ============================================================

BEGIN;

CREATE TABLE IF NOT EXISTS public.order_notification_outbox (
  order_id uuid NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  event_type text NOT NULL DEFAULT 'order_created'
    CHECK (event_type = 'order_created'),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'processing', 'sent', 'failed', 'skipped')),
  attempt_count integer NOT NULL DEFAULT 0 CHECK (attempt_count BETWEEN 0 AND 5),
  next_attempt_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  locked_at timestamptz,
  sent_at timestamptz,
  provider_id text,
  last_error text,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (order_id, event_type)
);

ALTER TABLE public.order_notification_outbox ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.order_notification_outbox
  FROM PUBLIC, anon, authenticated, service_role;

CREATE INDEX IF NOT EXISTS idx_order_notification_outbox_ready
  ON public.order_notification_outbox (next_attempt_at, created_at)
  WHERE status IN ('pending', 'failed', 'processing');

CREATE OR REPLACE FUNCTION public.enqueue_order_created_notification()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $enqueue$
BEGIN
  IF NEW.status IN ('pending', 'paid') THEN
    INSERT INTO public.order_notification_outbox (order_id, event_type)
    VALUES (NEW.id, 'order_created')
    ON CONFLICT (order_id, event_type) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$enqueue$;

REVOKE ALL ON FUNCTION public.enqueue_order_created_notification()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_enqueue_order_created_notification ON public.orders;
CREATE TRIGGER trg_enqueue_order_created_notification
AFTER INSERT ON public.orders
FOR EACH ROW
EXECUTE FUNCTION public.enqueue_order_created_notification();

CREATE OR REPLACE FUNCTION public.claim_order_notifications(p_limit integer DEFAULT 10)
RETURNS TABLE (order_id uuid, event_type text, attempt_count integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $claim$
BEGIN
  IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 20 THEN
    RAISE EXCEPTION 'p_limit must be between 1 and 20';
  END IF;

  RETURN QUERY
  WITH candidates AS (
    SELECT o.order_id, o.event_type
      FROM public.order_notification_outbox AS o
     WHERE o.attempt_count < 5
       AND (
         (o.status IN ('pending', 'failed') AND o.next_attempt_at <= clock_timestamp())
         OR (o.status = 'processing' AND o.locked_at < clock_timestamp() - interval '10 minutes')
       )
     ORDER BY o.created_at
     LIMIT p_limit
     FOR UPDATE SKIP LOCKED
  )
  UPDATE public.order_notification_outbox AS o
     SET status = 'processing',
         attempt_count = o.attempt_count + 1,
         locked_at = clock_timestamp(),
         updated_at = clock_timestamp(),
         last_error = NULL
    FROM candidates AS c
   WHERE o.order_id = c.order_id
     AND o.event_type = c.event_type
  RETURNING o.order_id, o.event_type, o.attempt_count;
END;
$claim$;

CREATE OR REPLACE FUNCTION public.mark_order_notification_sent(
  p_order_id uuid, p_event_type text, p_provider_id text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $sent$
BEGIN
  UPDATE public.order_notification_outbox
     SET status = 'sent',
         sent_at = clock_timestamp(),
         provider_id = left(nullif(trim(coalesce(p_provider_id, '')), ''), 255),
         locked_at = NULL,
         last_error = NULL,
         updated_at = clock_timestamp()
   WHERE order_id = p_order_id AND event_type = p_event_type AND status = 'processing';
  RETURN FOUND;
END;
$sent$;

CREATE OR REPLACE FUNCTION public.mark_order_notification_failed(
  p_order_id uuid, p_event_type text, p_error text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $failed$
DECLARE
  v_attempt integer;
  v_delay interval;
BEGIN
  SELECT attempt_count INTO v_attempt
    FROM public.order_notification_outbox
   WHERE order_id = p_order_id AND event_type = p_event_type AND status = 'processing'
   FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;

  v_delay := CASE v_attempt
    WHEN 1 THEN interval '1 minute'
    WHEN 2 THEN interval '5 minutes'
    WHEN 3 THEN interval '15 minutes'
    WHEN 4 THEN interval '1 hour'
    ELSE interval '3650 days'
  END;

  UPDATE public.order_notification_outbox
     SET status = 'failed',
         next_attempt_at = clock_timestamp() + v_delay,
         locked_at = NULL,
         last_error = left(coalesce(nullif(trim(p_error), ''), 'Notification failed'), 500),
         updated_at = clock_timestamp()
   WHERE order_id = p_order_id AND event_type = p_event_type AND status = 'processing';
  RETURN FOUND;
END;
$failed$;

CREATE OR REPLACE FUNCTION public.mark_order_notification_skipped(
  p_order_id uuid, p_event_type text, p_reason text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $skipped$
BEGIN
  UPDATE public.order_notification_outbox
     SET status = 'skipped',
         locked_at = NULL,
         last_error = left(coalesce(nullif(trim(p_reason), ''), 'Notification skipped'), 500),
         updated_at = clock_timestamp()
   WHERE order_id = p_order_id AND event_type = p_event_type AND status = 'processing';
  RETURN FOUND;
END;
$skipped$;

REVOKE ALL ON FUNCTION public.claim_order_notifications(integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.mark_order_notification_sent(uuid, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.mark_order_notification_failed(uuid, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.mark_order_notification_skipped(uuid, text, text) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.claim_order_notifications(integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.mark_order_notification_sent(uuid, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.mark_order_notification_failed(uuid, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.mark_order_notification_skipped(uuid, text, text) TO service_role;

-- The worker is deliberately not scheduled or configured by this migration.
-- It starts only after pg_net, Vault secrets and the server-side key are ready.
CREATE OR REPLACE FUNCTION public.dispatch_order_email_worker()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $dispatch$
DECLARE
  v_url text;
  v_api_key text;
  v_edge_secret text;
  v_request_id bigint;
BEGIN
  IF to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL
     OR to_regclass('vault.decrypted_secrets') IS NULL THEN
    RAISE NOTICE 'Order email worker is not configured; enable pg_net and configure Vault';
    RETURN NULL;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.order_notification_outbox
     WHERE attempt_count < 5
       AND (
         (status IN ('pending', 'failed') AND next_attempt_at <= clock_timestamp())
         OR (status = 'processing' AND locked_at < clock_timestamp() - interval '10 minutes')
       )
  ) THEN RETURN NULL; END IF;

  SELECT
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_url'),
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_api_key'),
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_edge_secret')
    INTO v_url, v_api_key, v_edge_secret
    FROM vault.decrypted_secrets
   WHERE name IN (
     'order_email_worker_url',
     'order_email_worker_api_key',
     'order_email_worker_edge_secret'
   );

  IF coalesce(v_url, '') !~ '^https://[a-z0-9-]+\.supabase\.co/functions/v1/send-order-email$'
     OR coalesce(v_api_key, '') = ''
     OR coalesce(v_edge_secret, '') = '' THEN
    RAISE NOTICE 'Order email worker Vault secrets are missing or invalid';
    RETURN NULL;
  END IF;

  EXECUTE
    'SELECT net.http_post(url := $1, body := $2, headers := $3, timeout_milliseconds := $4)'
    INTO v_request_id
    USING
      v_url,
      jsonb_build_object('action', 'process_pending'),
      jsonb_build_object(
        'Content-Type', 'application/json',
        'apikey', v_api_key,
        'x-edge-secret', v_edge_secret
      ),
      5000;
  RETURN v_request_id;
END;
$dispatch$;

CREATE OR REPLACE FUNCTION public.schedule_order_email_worker()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $schedule$
DECLARE
  v_url text;
  v_api_key text;
  v_edge_secret text;
  v_job_id bigint;
  v_old_job_id bigint;
BEGIN
  IF to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL
     OR to_regclass('vault.decrypted_secrets') IS NULL
     OR to_regclass('cron.job') IS NULL
     OR to_regprocedure('cron.schedule(text,text,text)') IS NULL
     OR to_regprocedure('cron.unschedule(bigint)') IS NULL THEN
    RAISE EXCEPTION 'Enable pg_net and ensure Vault and pg_cron are available before scheduling email';
  END IF;

  SELECT
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_url'),
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_api_key'),
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_edge_secret')
    INTO v_url, v_api_key, v_edge_secret
    FROM vault.decrypted_secrets
   WHERE name IN (
     'order_email_worker_url',
     'order_email_worker_api_key',
     'order_email_worker_edge_secret'
   );

  IF coalesce(v_url, '') !~ '^https://[a-z0-9-]+\.supabase\.co/functions/v1/send-order-email$'
     OR coalesce(v_api_key, '') = ''
     OR coalesce(v_edge_secret, '') = '' THEN
    RAISE EXCEPTION 'Create order email worker URL, API key and edge secret in Vault first';
  END IF;

  FOR v_old_job_id IN
    SELECT jobid FROM cron.job WHERE jobname = 'lovecode-order-email-outbox'
  LOOP
    PERFORM cron.unschedule(v_old_job_id);
  END LOOP;

  SELECT cron.schedule(
    'lovecode-order-email-outbox',
    '*/5 * * * *',
    'SELECT public.dispatch_order_email_worker();'
  ) INTO v_job_id;
  RETURN v_job_id;
END;
$schedule$;

REVOKE ALL ON FUNCTION public.dispatch_order_email_worker() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.schedule_order_email_worker() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.dispatch_order_email_worker() TO postgres;
GRANT EXECUTE ON FUNCTION public.schedule_order_email_worker() TO postgres;

COMMIT;
