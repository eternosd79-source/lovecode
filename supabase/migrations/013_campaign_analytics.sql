-- ============================================================
-- CORAZONCODIGO — MIGRATION 013
-- Privacy-minimized campaign attribution and anonymous metrics.
-- Raw IP addresses, customer identities and gift tokens are never
-- written to campaign tables. IPs are HMACed in the Edge Function
-- and used only for a rolling hourly rate-limit bucket.
-- ============================================================

BEGIN;

CREATE TABLE IF NOT EXISTS public.campaign_daily_metrics (
  metric_date date NOT NULL,
  source text NOT NULL,
  medium text NOT NULL,
  campaign text NOT NULL,
  content text NOT NULL,
  event_name text NOT NULL CHECK (event_name IN (
    'landing_view',
    'catalog_view',
    'catalog_cta_click',
    'gift_creation_started',
    'free_gift_created',
    'gift_opened',
    'paid_checkout_started',
    'paid_order_submitted'
  )),
  event_count bigint NOT NULL DEFAULT 0 CHECK (event_count >= 0),
  updated_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (metric_date, source, medium, campaign, content, event_name)
);

CREATE TABLE IF NOT EXISTS public.campaign_event_rate_limits (
  ip_hash text NOT NULL CHECK (ip_hash ~ '^[0-9a-f]{64}$'),
  window_start timestamptz NOT NULL,
  request_count integer NOT NULL DEFAULT 0 CHECK (request_count >= 0),
  PRIMARY KEY (ip_hash, window_start)
);

CREATE INDEX IF NOT EXISTS campaign_event_rate_limits_window_idx
  ON public.campaign_event_rate_limits (window_start);

ALTER TABLE public.campaign_daily_metrics ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.campaign_event_rate_limits ENABLE ROW LEVEL SECURITY;

REVOKE ALL ON TABLE public.campaign_daily_metrics FROM PUBLIC, anon, authenticated;
REVOKE ALL ON TABLE public.campaign_event_rate_limits FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.record_campaign_event(
  p_event_name text,
  p_source text,
  p_medium text,
  p_campaign text,
  p_content text,
  p_ip_hash text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_source text := lower(trim(coalesce(p_source, 'direct')));
  v_medium text := lower(trim(coalesce(p_medium, 'none')));
  v_campaign text := lower(trim(coalesce(p_campaign, 'unattributed')));
  v_content text := lower(trim(coalesce(p_content, 'none')));
  v_window_start timestamptz := date_trunc('hour', now());
  v_count integer;
BEGIN
  IF p_event_name IS NULL OR p_event_name NOT IN (
    'landing_view', 'catalog_view', 'catalog_cta_click',
    'gift_creation_started', 'free_gift_created', 'gift_opened',
    'paid_checkout_started', 'paid_order_submitted'
  ) THEN
    RAISE EXCEPTION 'Campaign event is not allowed';
  END IF;

  IF p_ip_hash !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'Invalid campaign rate-limit key';
  END IF;

  IF length(v_source) NOT BETWEEN 1 AND 80
     OR length(v_medium) NOT BETWEEN 1 AND 80
     OR length(v_campaign) NOT BETWEEN 1 AND 80
     OR length(v_content) NOT BETWEEN 1 AND 80
     OR v_source !~ '^[a-z0-9._-]+$'
     OR v_medium !~ '^[a-z0-9._-]+$'
     OR v_campaign !~ '^[a-z0-9._-]+$'
     OR v_content !~ '^[a-z0-9._-]+$' THEN
    RAISE EXCEPTION 'Invalid campaign attribution values';
  END IF;

  -- Keep only the most recent 24 hours of keyed rate-limit records.
  DELETE FROM public.campaign_event_rate_limits
   WHERE window_start < v_window_start - interval '24 hours';

  INSERT INTO public.campaign_event_rate_limits (ip_hash, window_start, request_count)
  VALUES (p_ip_hash, v_window_start, 1)
  ON CONFLICT (ip_hash, window_start)
  DO UPDATE SET request_count = public.campaign_event_rate_limits.request_count + 1
  RETURNING request_count INTO v_count;

  IF v_count > 600 THEN
    RETURN false;
  END IF;

  INSERT INTO public.campaign_daily_metrics (
    metric_date, source, medium, campaign, content, event_name, event_count, updated_at
  )
  VALUES (
    (now() AT TIME ZONE 'UTC')::date,
    v_source, v_medium, v_campaign, v_content, p_event_name, 1, now()
  )
  ON CONFLICT (metric_date, source, medium, campaign, content, event_name)
  DO UPDATE SET
    event_count = public.campaign_daily_metrics.event_count + 1,
    updated_at = now();

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.record_campaign_event(text, text, text, text, text, text)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.record_campaign_event(text, text, text, text, text, text)
  TO service_role;

-- Scheduled cleanup is required in addition to opportunistic cleanup on writes.
CREATE OR REPLACE FUNCTION public.cleanup_campaign_rate_limit_hashes()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_deleted bigint;
BEGIN
  DELETE FROM public.campaign_event_rate_limits
   WHERE window_start < date_trunc('hour', now()) - interval '24 hours';
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  RETURN v_deleted;
END;
$$;

REVOKE ALL ON FUNCTION public.cleanup_campaign_rate_limit_hashes() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_campaign_rate_limit_hashes() TO service_role;

CREATE OR REPLACE FUNCTION public.admin_get_campaign_metrics(p_days integer DEFAULT 30)
RETURNS TABLE (
  metric_date date,
  source text,
  medium text,
  campaign text,
  content text,
  event_name text,
  event_count bigint
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NOT public.is_app_admin() THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;

  IF p_days IS NULL OR p_days NOT BETWEEN 1 AND 90 THEN
    RAISE EXCEPTION 'Rango de fechas no válido';
  END IF;

  RETURN QUERY
  SELECT
    m.metric_date, m.source, m.medium, m.campaign, m.content,
    m.event_name, m.event_count
  FROM public.campaign_daily_metrics AS m
  WHERE m.metric_date >= (now() AT TIME ZONE 'UTC')::date - (p_days - 1)
  ORDER BY m.metric_date DESC, m.event_count DESC, m.campaign;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_get_campaign_metrics(integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_get_campaign_metrics(integer) TO authenticated;

COMMIT;
