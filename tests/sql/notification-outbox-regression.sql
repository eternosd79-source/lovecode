-- Regression tests for transactional order notification outbox.
INSERT INTO public.templates (slug, name)
VALUES ('outbox-test', 'Outbox Test')
ON CONFLICT (slug) DO NOTHING;

CREATE TEMP TABLE notification_test_orders (order_id uuid NOT NULL);

WITH inserted AS (
  INSERT INTO public.orders (
    customer_name, target_name, plan_name, price,
    template_id, template_name, status, photo_urls, dynamic_texts
  )
  SELECT
    'CI Customer', 'CI Recipient', 'Básico ($1.50, 2 semanas)', 1.50,
    id, name, 'pending', ARRAY[]::text[], '{}'::jsonb
  FROM public.templates WHERE slug = 'outbox-test'
  RETURNING id
)
INSERT INTO notification_test_orders SELECT id FROM inserted;

INSERT INTO public.orders (
  customer_name, target_name, plan_name, price,
  template_id, template_name, status, photo_urls, dynamic_texts
)
SELECT
  'CI Customer', 'CI Recipient', 'Básico ($1.50, 2 semanas)', 1.50,
  id, name, 'expired', ARRAY[]::text[], '{}'::jsonb
FROM public.templates WHERE slug = 'outbox-test';

DO $outbox_enqueue$
DECLARE
  v_pending uuid;
  v_expired_count integer;
  v_queue_count integer;
BEGIN
  SELECT order_id INTO v_pending FROM notification_test_orders LIMIT 1;

  SELECT count(*) INTO v_queue_count
    FROM public.order_notification_outbox
   WHERE order_id = v_pending
     AND event_type = 'order_created'
     AND status = 'pending';

  IF v_queue_count <> 1 THEN
    RAISE EXCEPTION 'pending orders must be queued exactly once';
  END IF;

  SELECT count(*) INTO v_expired_count
    FROM public.order_notification_outbox AS n
    JOIN public.orders AS o ON o.id = n.order_id
   WHERE o.status = 'expired';

  IF v_expired_count <> 0 THEN
    RAISE EXCEPTION 'expired orders must not be queued';
  END IF;

  IF has_table_privilege('anon', 'public.order_notification_outbox', 'SELECT')
     OR has_table_privilege('authenticated', 'public.order_notification_outbox', 'SELECT') THEN
    RAISE EXCEPTION 'browser roles must not read the notification outbox';
  END IF;

  IF has_function_privilege('anon', 'public.claim_order_notifications(integer)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.claim_order_notifications(integer)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.claim_order_notifications(integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'outbox claim function privileges are incorrect';
  END IF;
END;
$outbox_enqueue$;

CREATE TEMP TABLE notification_claim_one AS
SELECT * FROM public.claim_order_notifications(1);

DO $claim_one$
DECLARE
  v_order_id uuid;
  v_attempt integer;
BEGIN
  SELECT order_id, attempt_count
    INTO v_order_id, v_attempt
    FROM notification_claim_one;

  IF v_order_id IS NULL OR v_attempt <> 1 THEN
    RAISE EXCEPTION 'first claim must return attempt 1';
  END IF;

  IF NOT public.mark_order_notification_failed(
    v_order_id, 'order_created', 'test transient failure'
  ) THEN
    RAISE EXCEPTION 'failed attempt could not be recorded';
  END IF;

  UPDATE public.order_notification_outbox
     SET next_attempt_at = clock_timestamp() - interval '1 second'
   WHERE order_id = v_order_id AND event_type = 'order_created';

  DROP TABLE notification_claim_one;
  CREATE TEMP TABLE notification_claim_one AS
  SELECT * FROM public.claim_order_notifications(1);

  IF NOT public.mark_order_notification_sent(
    v_order_id, 'order_created', 'resend-test-provider-id'
  ) THEN
    RAISE EXCEPTION 'successful retry could not be marked sent';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.order_notification_outbox
     WHERE order_id = v_order_id
       AND event_type = 'order_created'
       AND status = 'sent'
       AND attempt_count = 2
       AND provider_id = 'resend-test-provider-id'
       AND sent_at IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'outbox sent state was not persisted correctly';
  END IF;
END;
$outbox_enqueue$;

-- A second order remains pending to exercise the server-side dispatcher.
WITH inserted AS (
  INSERT INTO public.orders (
    customer_name, target_name, plan_name, price,
    template_id, template_name, status, photo_urls, dynamic_texts
  )
  SELECT
    'CI Customer 2', 'CI Recipient 2', 'Básico ($1.50, 2 semanas)', 1.50,
    id, name, 'pending', ARRAY[]::text[], '{}'::jsonb
  FROM public.templates WHERE slug = 'outbox-test'
  RETURNING id
)
INSERT INTO notification_test_orders SELECT id FROM inserted;

INSERT INTO vault.decrypted_secrets(name, decrypted_secret)
VALUES
  ('order_email_worker_url', 'https://test-project.supabase.co/functions/v1/send-order-email'),
  ('order_email_worker_api_key', 'test-api-key'),
  ('order_email_worker_edge_secret', 'test-edge-secret')
ON CONFLICT (name) DO UPDATE SET decrypted_secret = EXCLUDED.decrypted_secret;

SELECT public.schedule_order_email_worker();
SELECT public.schedule_order_email_worker();

DO $email_schedule$
DECLARE
  v_count integer;
  v_schedule text;
BEGIN
  SELECT count(*), min(schedule)
    INTO v_count, v_schedule
    FROM cron.job
   WHERE jobname = 'lovecode-order-email-outbox' AND active = true;
  IF v_count <> 1 OR v_schedule <> '*/5 * * * *' THEN
    RAISE EXCEPTION 'email outbox scheduler must be unique and run every five minutes';
  END IF;
END;
$email_schedule$;

SELECT public.dispatch_order_email_worker();

DO $email_dispatch$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM net.request_log
     WHERE url = 'https://test-project.supabase.co/functions/v1/send-order-email'
       AND body = '{"action":"process_pending"}'::jsonb
       AND headers ->> 'apikey' = 'test-api-key'
       AND headers ->> 'x-edge-secret' = 'test-edge-secret'
  ) THEN
    RAISE EXCEPTION 'email worker dispatcher did not enqueue an authenticated API request';
  END IF;
END;
$email_dispatch$;

SELECT cron.unschedule(jobid)
FROM cron.job WHERE jobname = 'lovecode-order-email-outbox';
