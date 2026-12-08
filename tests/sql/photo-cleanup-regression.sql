-- Regression tests for private photo cleanup scheduling and dispatch.
INSERT INTO vault.decrypted_secrets(name, decrypted_secret)
VALUES
  ('gift_photo_cleanup_url', 'https://test-project.supabase.co/functions/v1/cleanup-orphaned-gift-photos'),
  ('gift_photo_cleanup_api_key', 'test-photo-api-key'),
  ('gift_photo_cleanup_edge_secret', 'test-photo-edge-secret'),
  ('gift_photo_cleanup_enabled', 'true')
ON CONFLICT (name) DO UPDATE SET decrypted_secret = EXCLUDED.decrypted_secret;

SELECT public.schedule_gift_photo_cleanup_worker();
SELECT public.schedule_gift_photo_cleanup_worker();

DO $photo_schedule$
DECLARE
  v_count integer;
  v_schedule text;
BEGIN
  SELECT count(*), min(schedule)
    INTO v_count, v_schedule
    FROM cron.job
   WHERE jobname = 'cleanup-orphaned-gift-photos' AND active = true;
  IF v_count <> 1 OR v_schedule <> '37 4 * * 0' THEN
    RAISE EXCEPTION 'photo cleanup scheduler must be unique and run weekly';
  END IF;
END;
$photo_schedule$;

SELECT public.dispatch_gift_photo_cleanup_worker();

DO $photo_dispatch$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM net.request_log
     WHERE url = 'https://test-project.supabase.co/functions/v1/cleanup-orphaned-gift-photos'
       AND body = '{"dry_run":false}'::jsonb
       AND headers ->> 'apikey' = 'test-photo-api-key'
       AND headers ->> 'x-edge-secret' = 'test-photo-edge-secret'
  ) THEN
    RAISE EXCEPTION 'photo cleanup dispatcher did not enqueue an authenticated API request';
  END IF;
END;
$photo_dispatch$;

SELECT cron.unschedule(jobid)
FROM cron.job WHERE jobname = 'cleanup-orphaned-gift-photos';
