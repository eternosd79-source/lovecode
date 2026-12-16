-- Grandfather orders created before the 60-minute receipt policy rollout.
-- Orders created after the rollout receive a concrete receipt_deadline; older pending
-- orders keep NULL and remain available for manual handling.
ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS receipt_deadline timestamptz;

ALTER TABLE public.orders
  ALTER COLUMN receipt_deadline SET DEFAULT (now() + interval '60 minutes');

-- Preserve the deadline for any new order created between the initial rollout and this fix.
UPDATE public.orders
   SET receipt_deadline = created_at + interval '60 minutes'
 WHERE receipt_deadline IS NULL
   AND created_at >= timestamptz '2026-12-16 05:53:56+00'
   AND receipt_submitted_at IS NULL
   AND expires_at IS NULL;

-- Restore the one pre-rollout pending order that the first cron execution expired.
UPDATE public.orders
   SET status = 'pending'
 WHERE status = 'expired'
   AND receipt_submitted_at IS NULL
   AND receipt_deadline IS NULL
   AND expires_at IS NULL
   AND created_at < timestamptz '2026-12-16 05:53:56+00';

DROP INDEX IF EXISTS public.idx_orders_receipt_deadline;
CREATE INDEX IF NOT EXISTS idx_orders_receipt_deadline
  ON public.orders(receipt_deadline)
  WHERE status = 'pending'
    AND receipt_submitted_at IS NULL
    AND receipt_deadline IS NOT NULL;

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
       AND o.receipt_deadline IS NOT NULL
       AND o.receipt_deadline <= now() THEN 'expired'
      ELSE o.status
    END,
    'receipt_deadline', o.receipt_deadline,
    'receipt_submitted_at', o.receipt_submitted_at,
    'template_name', o.template_name
  )
  FROM public.orders o
  WHERE o.tracking_token = p_tracking_token
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.get_order_delivery_bundle(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_order_delivery_bundle(uuid) TO anon, authenticated;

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

  IF v_order.receipt_deadline IS NOT NULL
     AND v_order.receipt_deadline <= now() THEN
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
     AND receipt_deadline IS NOT NULL
     AND receipt_deadline <= now();
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END;
$$;
REVOKE ALL ON FUNCTION public.expire_unsubmitted_orders() FROM PUBLIC, anon, authenticated;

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
       AND o.receipt_deadline IS NOT NULL
       AND o.receipt_deadline <= now() THEN 'expired'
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
    AND (o.status <> 'pending' OR o.receipt_deadline IS NULL OR o.receipt_deadline > now())
    AND (o.status <> 'paid' OR o.expires_at IS NULL OR o.expires_at > now())
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.get_gift_preview_by_token(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_gift_preview_by_token(uuid) TO service_role;

CREATE OR REPLACE FUNCTION public.search_order_by_id(p_tracking_token text)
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
       AND o.receipt_deadline IS NOT NULL AND o.receipt_deadline <= now() THEN 'expired'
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
    o.gift_code, o.receipt_submitted_at, o.receipt_deadline
  FROM public.orders o
  WHERE o.tracking_token::text = lower(trim(coalesce(p_tracking_token, '')))
  LIMIT 1;
$$;
REVOKE ALL ON FUNCTION public.search_order_by_id(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_order_by_id(text) TO anon, authenticated;
