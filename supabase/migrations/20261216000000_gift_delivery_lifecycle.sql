-- LoveCod gift-delivery lifecycle: private preview, short public code, receipt window.
-- This migration is additive and keeps manual payment approval. Apply on staging first.

BEGIN;

ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS gift_code text,
  ADD COLUMN IF NOT EXISTS preview_token uuid DEFAULT gen_random_uuid(),
  ADD COLUMN IF NOT EXISTS receipt_submitted_at timestamptz;

UPDATE public.orders
   SET preview_token = gen_random_uuid()
 WHERE preview_token IS NULL;

UPDATE public.orders
   SET gift_code = upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12))
 WHERE gift_code IS NULL;

ALTER TABLE public.orders
  ALTER COLUMN preview_token SET DEFAULT gen_random_uuid(),
  ALTER COLUMN preview_token SET NOT NULL,
  ALTER COLUMN gift_code SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS ux_orders_gift_code ON public.orders(gift_code);
DO $gift_code_constraint$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_constraint WHERE conname = 'orders_gift_code_format') THEN
    ALTER TABLE public.orders ADD CONSTRAINT orders_gift_code_format
      CHECK (gift_code ~ '^[A-Z0-9]{12}
CREATE UNIQUE INDEX IF NOT EXISTS ux_orders_preview_token ON public.orders(preview_token);
CREATE INDEX IF NOT EXISTS idx_orders_receipt_deadline
  ON public.orders(created_at) WHERE status = 'pending' AND receipt_submitted_at IS NULL;

CREATE OR REPLACE FUNCTION public.ensure_order_delivery_tokens()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE v_code text;
BEGIN
  IF NEW.preview_token IS NULL THEN
    NEW.preview_token := gen_random_uuid();
  END IF;
  IF NEW.gift_code IS NULL OR btrim(NEW.gift_code) = '' THEN
    LOOP
      v_code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12));
      EXIT WHEN NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.gift_code = v_code);
    END LOOP;
    NEW.gift_code := v_code;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ensure_order_delivery_tokens ON public.orders;
CREATE TRIGGER trg_ensure_order_delivery_tokens
BEFORE INSERT ON public.orders
FOR EACH ROW EXECUTE FUNCTION public.ensure_order_delivery_tokens();

REVOKE ALL ON FUNCTION public.ensure_order_delivery_tokens() FROM PUBLIC, anon, authenticated;

-- Private tracking token is the only way to retrieve the buyer's private preview capability.
CREATE OR REPLACE FUNCTION public.get_order_delivery_bundle(p_tracking_token uuid)
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT jsonb_build_object(
    'gift_code', o.gift_code,
    'preview_token', o.preview_token,
    'status', CASE
      WHEN o.status = 'pending'
       AND o.receipt_submitted_at IS NULL
       AND o.created_at <= now() - interval '60 minutes' THEN 'expired'
      ELSE o.status
    END,
    'receipt_deadline', o.created_at + interval '60 minutes',
    'receipt_submitted_at', o.receipt_submitted_at,
    'template_name', o.template_name
  )
  FROM public.orders o
  WHERE o.tracking_token = p_tracking_token
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.get_order_delivery_bundle(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_order_delivery_bundle(uuid) TO anon, authenticated;

-- Customer marks the moment they hand off their receipt to WhatsApp.
-- The UI then opens WhatsApp so they can attach the actual receipt image.
CREATE OR REPLACE FUNCTION public.submit_order_receipt(p_tracking_token uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE v_order public.orders%ROWTYPE;
BEGIN
  SELECT * INTO v_order
    FROM public.orders
   WHERE tracking_token = p_tracking_token
   FOR UPDATE;

  IF NOT FOUND THEN RAISE EXCEPTION 'Pedido no encontrado'; END IF;

  IF v_order.status = 'pending_review' THEN RETURN 'pending_review'; END IF;
  IF v_order.status = 'paid' THEN RETURN 'paid'; END IF;
  IF v_order.status <> 'pending' THEN
    RAISE EXCEPTION 'Este pedido ya no admite comprobantes';
  END IF;

  IF v_order.created_at <= now() - interval '60 minutes' THEN
    UPDATE public.orders SET status = 'expired' WHERE id = v_order.id;
    RETURN 'expired';
  END IF;

  UPDATE public.orders
     SET status = 'pending_review',
         receipt_submitted_at = now()
   WHERE id = v_order.id;

  RETURN 'pending_review';
END;
$$;
REVOKE ALL ON FUNCTION public.submit_order_receipt(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_order_receipt(uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.expire_unsubmitted_orders()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE v_count integer;
BEGIN
  UPDATE public.orders
     SET status = 'expired'
   WHERE status = 'pending'
     AND receipt_submitted_at IS NULL
     AND created_at <= now() - interval '60 minutes';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION public.expire_unsubmitted_orders() FROM PUBLIC, anon, authenticated;

-- Admin queue includes receipt submissions, while preserving the narrow projection.
CREATE OR REPLACE FUNCTION public.admin_list_orders()
RETURNS TABLE (
  id uuid,
  created_at timestamptz,
  customer_name text,
  target_name text,
  plan_name text,
  status text,
  template_name text,
  template_id uuid,
  dynamic_texts jsonb,
  expires_at timestamptz,
  tracking_token uuid,
  zip_ready boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NOT public.is_app_admin() THEN RAISE EXCEPTION 'No autorizado'; END IF;
  PERFORM public.expire_unsubmitted_orders();
  RETURN QUERY
  SELECT o.id, o.created_at, o.customer_name, o.target_name, o.plan_name,
    o.status, o.template_name, o.template_id,
    CASE WHEN o.dynamic_texts ? 'ultra_benefit'
      THEN jsonb_build_object('ultra_benefit', o.dynamic_texts -> 'ultra_benefit')
      ELSE '{}'::jsonb END,
    o.expires_at, o.tracking_token, o.zip_url IS NOT NULL
  FROM public.orders o
  ORDER BY o.created_at DESC
  LIMIT 500;
END;
$$;
REVOKE ALL ON FUNCTION public.admin_list_orders() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_orders() TO authenticated;

-- Permit admin approval for either a normal pending order or one with receipt submitted.
DO $approve_patch$
DECLARE v_def text;
BEGIN
  SELECT pg_get_functiondef('public.admin_approve_order(uuid,text,boolean)'::regprocedure)
    INTO v_def;
  IF position('pending_review' in v_def) = 0 THEN
    v_def := replace(
      v_def,
      'IF v_order.status <> ''pending'' THEN',
      'IF v_order.status NOT IN (''pending'', ''pending_review'') THEN'
    );
    IF position('pending_review' in v_def) = 0 THEN
      RAISE EXCEPTION 'Could not update admin_approve_order to accept receipt review';
    END IF;
    v_def := replace(
      v_def,
      'IF v_order.status NOT IN (''pending'', ''pending_review'') THEN',
      'IF v_order.status = ''pending'' AND v_order.receipt_submitted_at IS NULL AND v_order.created_at <= now() - interval ''60 minutes'' THEN UPDATE public.orders SET status = ''expired'' WHERE id = p_order_id; RAISE EXCEPTION ''El plazo para enviar el comprobante ha vencido''; END IF; IF v_order.status NOT IN (''pending'', ''pending_review'') THEN'
    );
    IF position('receipt_submitted_at' in v_def) = 0 THEN
      RAISE EXCEPTION 'Could not add the 60-minute approval guard to admin_approve_order';
    END IF;
    EXECUTE v_def;
  END IF;
END;
$approve_patch$;

CREATE OR REPLACE FUNCTION public.admin_reject_order(p_order_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NOT public.is_app_admin() THEN RAISE EXCEPTION 'No autorizado'; END IF;
  UPDATE public.orders
     SET status = 'rejected'
   WHERE id = p_order_id
     AND status IN ('pending', 'pending_review');
  IF NOT FOUND THEN RAISE EXCEPTION 'Solo se pueden rechazar pedidos pendientes o en revisión'; END IF;
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION public.admin_reject_order(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_reject_order(uuid) TO authenticated;

-- Public short-code status lookup never returns personalization or private tokens.
CREATE OR REPLACE FUNCTION public.get_gift_delivery_status_by_code(p_gift_code text)
RETURNS TABLE(status text, template_slug text)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT
    CASE
      WHEN o.status = 'pending'
       AND o.receipt_submitted_at IS NULL
       AND o.created_at <= now() - interval '60 minutes' THEN 'expired'
      WHEN o.status = 'paid' AND o.expires_at IS NOT NULL AND o.expires_at <= now() THEN 'expired'
      ELSE o.status
    END,
    t.slug
  FROM public.orders o
  LEFT JOIN public.templates t ON t.id = o.template_id
  WHERE o.gift_code = upper(trim(coalesce(p_gift_code, '')))
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.get_gift_delivery_status_by_code(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_gift_delivery_status_by_code(text) TO service_role;

CREATE OR REPLACE FUNCTION public.get_gift_by_code(p_gift_code text)
RETURNS TABLE (
  target_name text, custom_date text, custom_message text, photo_urls text[],
  music_url text, music_start integer, music_duration integer, dynamic_texts jsonb
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT o.target_name, o.custom_date, o.custom_message, o.photo_urls,
    o.music_url, o.music_start, o.music_duration, o.dynamic_texts
  FROM public.orders o
  WHERE o.gift_code = upper(trim(coalesce(p_gift_code, '')))
    AND o.status = 'paid'
    AND (o.expires_at IS NULL OR o.expires_at > now())
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.get_gift_by_code(text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_gift_by_code(text) TO service_role;

-- Preview token is private and separate from the QR/public gift code.
CREATE OR REPLACE FUNCTION public.get_gift_preview_by_token(p_preview_token uuid)
RETURNS TABLE (
  target_name text, custom_date text, custom_message text, photo_urls text[],
  music_url text, music_start integer, music_duration integer, dynamic_texts jsonb
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT o.target_name, o.custom_date, o.custom_message, o.photo_urls,
    o.music_url, o.music_start, o.music_duration, o.dynamic_texts
  FROM public.orders o
  WHERE o.preview_token = p_preview_token
    AND o.status IN ('pending', 'pending_review', 'paid')
    AND (o.status <> 'pending' OR o.created_at > now() - interval '60 minutes')
    AND (o.status <> 'paid' OR o.expires_at IS NULL OR o.expires_at > now())
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.get_gift_preview_by_token(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_gift_preview_by_token(uuid) TO service_role;

-- Extend the private tracking RPC with the short share code and receipt window.
DROP FUNCTION IF EXISTS public.search_order_by_id(text);
CREATE FUNCTION public.search_order_by_id(p_tracking_token text)
RETURNS TABLE (
  id uuid, template_name text, plan_name text, target_name text, status text,
  final_link text, zip_url text, created_at timestamptz, expires_at timestamptz,
  template_id uuid, ultra_benefit text, gift_token uuid, gift_code text,
  receipt_submitted_at timestamptz, receipt_deadline timestamptz
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT o.id, o.template_name, o.plan_name, o.target_name,
    CASE
      WHEN o.status = 'pending' AND o.receipt_submitted_at IS NULL
       AND o.created_at <= now() - interval '60 minutes' THEN 'expired'
      WHEN o.status = 'paid' AND o.expires_at IS NOT NULL AND o.expires_at <= now() THEN 'expired'
      ELSE o.status
    END,
    CASE WHEN o.status = 'paid' AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.final_link ELSE NULL END,
    CASE WHEN o.status = 'paid' AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.zip_url ELSE NULL END,
    o.created_at, o.expires_at, o.template_id,
    CASE WHEN o.status = 'paid' AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.dynamic_texts ->> 'ultra_benefit' ELSE NULL END,
    CASE WHEN o.status = 'paid' AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.gift_token ELSE NULL END,
    o.gift_code, o.receipt_submitted_at, o.created_at + interval '60 minutes'
  FROM public.orders o
  WHERE o.tracking_token::text = lower(trim(coalesce(p_tracking_token, '')))
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.search_order_by_id(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_order_by_id(text) TO anon, authenticated;

-- Keep the 60-minute deadline enforced even if the scheduler is unavailable.
-- The public RPCs above also calculate expiry in real time.
DO $schedule_expiry$
DECLARE
  v_job_id bigint;
BEGIN
  IF to_regclass('cron.job') IS NULL
     OR to_regprocedure('cron.schedule(text,text,text)') IS NULL
     OR to_regprocedure('cron.unschedule(bigint)') IS NULL THEN
    RAISE NOTICE 'pg_cron is unavailable; receipt expiry will still be enforced by RPCs';
    RETURN;
  END IF;

  FOR v_job_id IN EXECUTE
    'SELECT jobid FROM cron.job WHERE jobname = $1'
    USING 'lovecod-expire-unsubmitted-orders'
  LOOP
    EXECUTE 'SELECT cron.unschedule($1)' USING v_job_id;
  END LOOP;

  EXECUTE 'SELECT cron.schedule($1, $2, $3)'
    INTO v_job_id
    USING
      'lovecod-expire-unsubmitted-orders',
      '*/5 * * * *',
      'SELECT public.expire_unsubmitted_orders();';

  IF v_job_id IS NULL THEN
    RAISE EXCEPTION 'pg_cron did not return a job id for LoveCod receipt expiry';
  END IF;
END;
$schedule_expiry$;

COMMIT;
) NOT VALID;
    ALTER TABLE public.orders VALIDATE CONSTRAINT orders_gift_code_format;
  END IF;
END;
$gift_code_constraint$;


CREATE UNIQUE INDEX IF NOT EXISTS ux_orders_preview_token ON public.orders(preview_token);
CREATE INDEX IF NOT EXISTS idx_orders_receipt_deadline
  ON public.orders(created_at) WHERE status = 'pending' AND receipt_submitted_at IS NULL;

CREATE OR REPLACE FUNCTION public.ensure_order_delivery_tokens()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE v_code text;
BEGIN
  IF NEW.preview_token IS NULL THEN
    NEW.preview_token := gen_random_uuid();
  END IF;
  IF NEW.gift_code IS NULL OR btrim(NEW.gift_code) = '' THEN
    LOOP
      v_code := upper(substr(replace(gen_random_uuid()::text, '-', ''), 1, 12));
      EXIT WHEN NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.gift_code = v_code);
    END LOOP;
    NEW.gift_code := v_code;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_ensure_order_delivery_tokens ON public.orders;
CREATE TRIGGER trg_ensure_order_delivery_tokens
BEFORE INSERT ON public.orders
FOR EACH ROW EXECUTE FUNCTION public.ensure_order_delivery_tokens();

REVOKE ALL ON FUNCTION public.ensure_order_delivery_tokens() FROM PUBLIC, anon, authenticated;

-- Private tracking token is the only way to retrieve the buyer's private preview capability.
CREATE OR REPLACE FUNCTION public.get_order_delivery_bundle(p_tracking_token uuid)
RETURNS jsonb
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT jsonb_build_object(
    'gift_code', o.gift_code,
    'preview_token', o.preview_token,
    'status', CASE
      WHEN o.status = 'pending'
       AND o.receipt_submitted_at IS NULL
       AND o.created_at <= now() - interval '60 minutes' THEN 'expired'
      ELSE o.status
    END,
    'receipt_deadline', o.created_at + interval '60 minutes',
    'receipt_submitted_at', o.receipt_submitted_at,
    'template_name', o.template_name
  )
  FROM public.orders o
  WHERE o.tracking_token = p_tracking_token
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.get_order_delivery_bundle(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_order_delivery_bundle(uuid) TO anon, authenticated;

-- Customer marks the moment they hand off their receipt to WhatsApp.
-- The UI then opens WhatsApp so they can attach the actual receipt image.
CREATE OR REPLACE FUNCTION public.submit_order_receipt(p_tracking_token uuid)
RETURNS text
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE v_order public.orders%ROWTYPE;
BEGIN
  SELECT * INTO v_order
    FROM public.orders
   WHERE tracking_token = p_tracking_token
   FOR UPDATE;

  IF NOT FOUND THEN RAISE EXCEPTION 'Pedido no encontrado'; END IF;

  IF v_order.status = 'pending_review' THEN RETURN 'pending_review'; END IF;
  IF v_order.status = 'paid' THEN RETURN 'paid'; END IF;
  IF v_order.status <> 'pending' THEN
    RAISE EXCEPTION 'Este pedido ya no admite comprobantes';
  END IF;

  IF v_order.created_at <= now() - interval '60 minutes' THEN
    UPDATE public.orders SET status = 'expired' WHERE id = v_order.id;
    RETURN 'expired';
  END IF;

  UPDATE public.orders
     SET status = 'pending_review',
         receipt_submitted_at = now()
   WHERE id = v_order.id;

  RETURN 'pending_review';
END;
$$;
REVOKE ALL ON FUNCTION public.submit_order_receipt(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.submit_order_receipt(uuid) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.expire_unsubmitted_orders()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE v_count integer;
BEGIN
  UPDATE public.orders
     SET status = 'expired'
   WHERE status = 'pending'
     AND receipt_submitted_at IS NULL
     AND created_at <= now() - interval '60 minutes';
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION public.expire_unsubmitted_orders() FROM PUBLIC, anon, authenticated;

-- Admin queue includes receipt submissions, while preserving the narrow projection.
CREATE OR REPLACE FUNCTION public.admin_list_orders()
RETURNS TABLE (
  id uuid,
  created_at timestamptz,
  customer_name text,
  target_name text,
  plan_name text,
  status text,
  template_name text,
  template_id uuid,
  dynamic_texts jsonb,
  expires_at timestamptz,
  tracking_token uuid,
  zip_ready boolean
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NOT public.is_app_admin() THEN RAISE EXCEPTION 'No autorizado'; END IF;
  PERFORM public.expire_unsubmitted_orders();
  RETURN QUERY
  SELECT o.id, o.created_at, o.customer_name, o.target_name, o.plan_name,
    o.status, o.template_name, o.template_id,
    CASE WHEN o.dynamic_texts ? 'ultra_benefit'
      THEN jsonb_build_object('ultra_benefit', o.dynamic_texts -> 'ultra_benefit')
      ELSE '{}'::jsonb END,
    o.expires_at, o.tracking_token, o.zip_url IS NOT NULL
  FROM public.orders o
  ORDER BY o.created_at DESC
  LIMIT 500;
END;
$$;
REVOKE ALL ON FUNCTION public.admin_list_orders() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_orders() TO authenticated;

-- Permit admin approval for either a normal pending order or one with receipt submitted.
DO $approve_patch$
DECLARE v_def text;
BEGIN
  SELECT pg_get_functiondef('public.admin_approve_order(uuid,text,boolean)'::regprocedure)
    INTO v_def;
  IF position('pending_review' in v_def) = 0 THEN
    v_def := replace(
      v_def,
      'IF v_order.status <> ''pending'' THEN',
      'IF v_order.status NOT IN (''pending'', ''pending_review'') THEN'
    );
    IF position('pending_review' in v_def) = 0 THEN
      RAISE EXCEPTION 'Could not update admin_approve_order to accept receipt review';
    END IF;
    v_def := replace(
      v_def,
      'IF v_order.status NOT IN (''pending'', ''pending_review'') THEN',
      'IF v_order.status = ''pending'' AND v_order.receipt_submitted_at IS NULL AND v_order.created_at <= now() - interval ''60 minutes'' THEN UPDATE public.orders SET status = ''expired'' WHERE id = p_order_id; RAISE EXCEPTION ''El plazo para enviar el comprobante ha vencido''; END IF; IF v_order.status NOT IN (''pending'', ''pending_review'') THEN'
    );
    EXECUTE v_def;
  END IF;
END;
$approve_patch$;

CREATE OR REPLACE FUNCTION public.admin_reject_order(p_order_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NOT public.is_app_admin() THEN RAISE EXCEPTION 'No autorizado'; END IF;
  UPDATE public.orders
     SET status = 'rejected'
   WHERE id = p_order_id
     AND status IN ('pending', 'pending_review');
  IF NOT FOUND THEN RAISE EXCEPTION 'Solo se pueden rechazar pedidos pendientes o en revisión'; END IF;
  RETURN true;
END;
$$;
REVOKE ALL ON FUNCTION public.admin_reject_order(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_reject_order(uuid) TO authenticated;

-- Public short-code status lookup never returns personalization or private tokens.
CREATE OR REPLACE FUNCTION public.get_gift_delivery_status_by_code(p_gift_code text)
RETURNS TABLE(status text, template_slug text)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT
    CASE
      WHEN o.status = 'pending'
       AND o.receipt_submitted_at IS NULL
       AND o.created_at <= now() - interval '60 minutes' THEN 'expired'
      WHEN o.status = 'paid' AND o.expires_at IS NOT NULL AND o.expires_at <= now() THEN 'expired'
      ELSE o.status
    END,
    t.slug
  FROM public.orders o
  LEFT JOIN public.templates t ON t.id = o.template_id
  WHERE o.gift_code = upper(trim(coalesce(p_gift_code, '')))
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.get_gift_delivery_status_by_code(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_gift_delivery_status_by_code(text) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_gift_by_code(p_gift_code text)
RETURNS TABLE (
  target_name text, custom_date text, custom_message text, photo_urls text[],
  music_url text, music_start integer, music_duration integer, dynamic_texts jsonb
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT o.target_name, o.custom_date, o.custom_message, o.photo_urls,
    o.music_url, o.music_start, o.music_duration, o.dynamic_texts
  FROM public.orders o
  WHERE o.gift_code = upper(trim(coalesce(p_gift_code, '')))
    AND o.status = 'paid'
    AND (o.expires_at IS NULL OR o.expires_at > now())
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.get_gift_by_code(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_gift_by_code(text) TO anon, authenticated;

-- Preview token is private and separate from the QR/public gift code.
CREATE OR REPLACE FUNCTION public.get_gift_preview_by_token(p_preview_token uuid)
RETURNS TABLE (
  target_name text, custom_date text, custom_message text, photo_urls text[],
  music_url text, music_start integer, music_duration integer, dynamic_texts jsonb
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT o.target_name, o.custom_date, o.custom_message, o.photo_urls,
    o.music_url, o.music_start, o.music_duration, o.dynamic_texts
  FROM public.orders o
  WHERE o.preview_token = p_preview_token
    AND o.status IN ('pending', 'pending_review', 'paid')
    AND (o.status <> 'pending' OR o.created_at > now() - interval '60 minutes')
    AND (o.status <> 'paid' OR o.expires_at IS NULL OR o.expires_at > now())
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.get_gift_preview_by_token(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_gift_preview_by_token(uuid) TO anon, authenticated;

-- Extend the private tracking RPC with the short share code and receipt window.
DROP FUNCTION IF EXISTS public.search_order_by_id(text);
CREATE FUNCTION public.search_order_by_id(p_tracking_token text)
RETURNS TABLE (
  id uuid, template_name text, plan_name text, target_name text, status text,
  final_link text, zip_url text, created_at timestamptz, expires_at timestamptz,
  template_id uuid, ultra_benefit text, gift_token uuid, gift_code text,
  receipt_submitted_at timestamptz, receipt_deadline timestamptz
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT o.id, o.template_name, o.plan_name, o.target_name,
    CASE
      WHEN o.status = 'pending' AND o.receipt_submitted_at IS NULL
       AND o.created_at <= now() - interval '60 minutes' THEN 'expired'
      WHEN o.status = 'paid' AND o.expires_at IS NOT NULL AND o.expires_at <= now() THEN 'expired'
      ELSE o.status
    END,
    CASE WHEN o.status = 'paid' AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.final_link ELSE NULL END,
    CASE WHEN o.status = 'paid' AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.zip_url ELSE NULL END,
    o.created_at, o.expires_at, o.template_id,
    CASE WHEN o.status = 'paid' AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.dynamic_texts ->> 'ultra_benefit' ELSE NULL END,
    CASE WHEN o.status = 'paid' AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.gift_token ELSE NULL END,
    o.gift_code, o.receipt_submitted_at, o.created_at + interval '60 minutes'
  FROM public.orders o
  WHERE o.tracking_token::text = lower(trim(coalesce(p_tracking_token, '')))
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.search_order_by_id(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_order_by_id(text) TO anon, authenticated;

-- Keep the 60-minute deadline enforced even if the scheduler is unavailable.
-- The public RPCs above also calculate expiry in real time.
DO $schedule_expiry$
DECLARE v_schema text; v_job_id bigint;
BEGIN
  SELECT n.nspname INTO v_schema
    FROM pg_extension e JOIN pg_namespace n ON n.oid = e.extnamespace
   WHERE e.extname = 'pg_cron';
  IF v_schema IS NOT NULL THEN
    FOR v_job_id IN EXECUTE format('SELECT jobid FROM %I.job WHERE jobname = $1', v_schema)
      USING 'lovecod-expire-unsubmitted-orders'
    LOOP
      EXECUTE format('SELECT %I.unschedule($1)', v_schema) USING v_job_id;
    END LOOP;
    EXECUTE format('SELECT %I.schedule($1, $2, $3)', v_schema)
      USING 'lovecod-expire-unsubmitted-orders', '*/5 * * * *',
        'SELECT public.expire_unsubmitted_orders();';
  END IF;
EXCEPTION WHEN undefined_table OR invalid_schema_name OR undefined_function THEN
  RAISE NOTICE 'pg_cron unavailable; expiry remains enforced by public RPCs';
END;
$schedule_expiry$;

COMMIT;
