-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 011
-- Runtime protection for public gift delivery and strict expiry.
-- Apply after migrations 008, 009 and 010.
-- ============================================================

BEGIN;

-- Private HMAC secret and counters for public checkout/promo RPCs.
CREATE SCHEMA IF NOT EXISTS private;
REVOKE ALL ON SCHEMA private FROM PUBLIC, anon, authenticated, service_role;

CREATE TABLE IF NOT EXISTS private.api_rate_limit_secret (
  singleton boolean PRIMARY KEY DEFAULT true CHECK (singleton IS TRUE),
  hmac_key bytea NOT NULL
);
ALTER TABLE private.api_rate_limit_secret ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.api_rate_limit_secret
  FROM PUBLIC, anon, authenticated, service_role;

INSERT INTO private.api_rate_limit_secret (singleton, hmac_key)
VALUES (
  true,
  decode(
    replace(gen_random_uuid()::text, '-', '') ||
    replace(gen_random_uuid()::text, '-', ''),
    'hex'
  )
)
ON CONFLICT (singleton) DO NOTHING;

CREATE TABLE IF NOT EXISTS private.api_rate_limits (
  scope text NOT NULL CHECK (scope IN ('create-order', 'validate-promo-code')),
  key_hash text NOT NULL CHECK (key_hash ~ '^[0-9a-f]{64} of the client address; never persist raw IP addresses.
-- One row per key keeps the table compact (fixed-window counter).
CREATE TABLE IF NOT EXISTS public.gift_delivery_rate_limits (
  key_hash text PRIMARY KEY
    CHECK (key_hash ~ '^[0-9a-f]{64}$'),
  window_started_at timestamptz NOT NULL,
  request_count integer NOT NULL CHECK (request_count > 0),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

ALTER TABLE public.gift_delivery_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.gift_delivery_rate_limits
  FROM PUBLIC, anon, authenticated, service_role;

CREATE INDEX IF NOT EXISTS idx_gift_delivery_rate_limits_updated_at
  ON public.gift_delivery_rate_limits (updated_at);

-- The function is intentionally callable only by the server-side service role.
-- The edge function supplies a keyed HMAC, not a raw IP address.
CREATE OR REPLACE FUNCTION public.consume_gift_delivery_rate_limit(
  p_key_hash text,
  p_limit integer DEFAULT 30,
  p_window_seconds integer DEFAULT 60
)
RETURNS TABLE (
  allowed boolean,
  remaining integer,
  reset_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_now timestamptz := clock_timestamp();
  v_window_start timestamptz;
  v_count integer;
BEGIN
  IF p_key_hash IS NULL OR p_key_hash !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'Invalid rate-limit key';
  END IF;

  IF p_limit IS NULL OR p_limit < 1 OR p_limit > 120 THEN
    RAISE EXCEPTION 'Invalid rate-limit quota';
  END IF;

  IF p_window_seconds IS NULL OR p_window_seconds < 1 OR p_window_seconds > 3600 THEN
    RAISE EXCEPTION 'Invalid rate-limit window';
  END IF;

  v_window_start := to_timestamp(
    floor(extract(epoch FROM v_now) / p_window_seconds) * p_window_seconds
  );

  INSERT INTO public.gift_delivery_rate_limits AS current_limit (
    key_hash,
    window_started_at,
    request_count,
    updated_at
  )
  VALUES (p_key_hash, v_window_start, 1, v_now)
  ON CONFLICT (key_hash) DO UPDATE
    SET window_started_at = CASE
          WHEN current_limit.window_started_at
               <= v_now - make_interval(secs => p_window_seconds)
          THEN EXCLUDED.window_started_at
          ELSE current_limit.window_started_at
        END,
        request_count = CASE
          WHEN current_limit.window_started_at
               <= v_now - make_interval(secs => p_window_seconds)
          THEN 1
          ELSE current_limit.request_count + 1
        END,
        updated_at = EXCLUDED.updated_at
  RETURNING request_count, window_started_at
  INTO v_count, v_window_start;

  RETURN QUERY
  SELECT
    v_count <= p_limit,
    GREATEST(p_limit - v_count, 0),
    v_window_start + make_interval(secs => p_window_seconds);
END;
$$;

REVOKE ALL ON FUNCTION public.consume_gift_delivery_rate_limit(text, integer, integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_gift_delivery_rate_limit(text, integer, integer)
  TO service_role;

-- A maintenance routine allows a scheduled job to remove inactive keys.
CREATE OR REPLACE FUNCTION public.cleanup_gift_delivery_rate_limits()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_deleted integer := 0;
  v_total_deleted integer := 0;
BEGIN
  DELETE FROM public.gift_delivery_rate_limits
   WHERE updated_at < clock_timestamp() - interval '24 hours';
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  v_total_deleted := v_deleted;

  DELETE FROM private.api_rate_limits
   WHERE updated_at < clock_timestamp() - interval '24 hours';
  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  v_total_deleted := v_total_deleted + v_deleted;

  RETURN v_total_deleted;
END;
$$;

REVOKE ALL ON FUNCTION public.cleanup_gift_delivery_rate_limits()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_gift_delivery_rate_limits()
  TO service_role;

-- Do not rely solely on the hourly expiry cron: expired paid orders are
-- treated as expired immediately by both tracking and gift-sharing RPCs.
CREATE OR REPLACE FUNCTION public.search_order_by_id(p_tracking_token text)
RETURNS TABLE (
  id uuid,
  template_name text,
  plan_name text,
  target_name text,
  status text,
  final_link text,
  zip_url text,
  created_at timestamptz,
  expires_at timestamptz,
  template_id uuid,
  ultra_benefit text,
  gift_token uuid
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT
    o.id,
    o.template_name,
    o.plan_name,
    o.target_name,
    CASE
      WHEN o.status = 'paid'
       AND o.expires_at IS NOT NULL
       AND o.expires_at <= now()
      THEN 'expired'
      ELSE o.status
    END,
    CASE
      WHEN o.status = 'paid'
       AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.final_link
      ELSE NULL
    END,
    CASE
      WHEN o.status = 'paid'
       AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.zip_url
      ELSE NULL
    END,
    o.created_at,
    o.expires_at,
    o.template_id,
    CASE
      WHEN o.status = 'paid'
       AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.dynamic_texts ->> 'ultra_benefit'
      ELSE NULL
    END,
    CASE
      WHEN o.status = 'paid'
       AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.gift_token
      ELSE NULL
    END
  FROM public.orders AS o
  WHERE o.tracking_token::text = lower(trim(coalesce(p_tracking_token, '')))
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.search_order_by_id(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_order_by_id(text) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_gift_by_token(p_gift_token text)
RETURNS TABLE (
  target_name text,
  custom_date text,
  custom_message text,
  photo_urls text[],
  music_url text,
  music_start integer,
  music_duration integer,
  dynamic_texts jsonb
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT
    o.target_name,
    o.custom_date,
    o.custom_message,
    o.photo_urls,
    o.music_url,
    o.music_start,
    o.music_duration,
    o.dynamic_texts
  FROM public.orders AS o
  WHERE o.gift_token::text = lower(trim(coalesce(p_gift_token, '')))
    AND o.status = 'paid'
    AND (o.expires_at IS NULL OR o.expires_at > now())
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.get_gift_by_token(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_gift_by_token(text) TO anon, authenticated;


-- Discover the extension's actual schema. Supabase projects may install
-- pg_cron into pg_catalog rather than a schema literally named "cron".
DO $rate_limit_cleanup_schedule$
DECLARE
  v_cron_schema text;
  v_job_id bigint;
BEGIN
  SELECT n.nspname
    INTO v_cron_schema
    FROM pg_extension AS e
    JOIN pg_namespace AS n ON n.oid = e.extnamespace
   WHERE e.extname = 'pg_cron';

  IF v_cron_schema IS NOT NULL THEN
    FOR v_job_id IN EXECUTE format(
      'SELECT jobid FROM %I.job WHERE jobname = $1',
      v_cron_schema
    ) USING 'cleanup-gift-delivery-rate-limits'
    LOOP
      EXECUTE format('SELECT %I.unschedule($1)', v_cron_schema)
        USING v_job_id;
    END LOOP;

    EXECUTE format(
      'SELECT %I.schedule($1, $2, $3)',
      v_cron_schema
    )
    USING
      'cleanup-gift-delivery-rate-limits',
      '17 * * * *',
      'SELECT public.cleanup_gift_delivery_rate_limits();';
  END IF;
EXCEPTION
  WHEN undefined_table OR invalid_schema_name OR undefined_function THEN
    RAISE NOTICE 'pg_cron schema not accessible; schedule gift-delivery rate-limit cleanup manually';
END;
$rate_limit_cleanup_schedule$;

COMMIT;
),
  window_started_at timestamptz NOT NULL,
  request_count integer NOT NULL CHECK (request_count > 0),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (scope, key_hash)
);
ALTER TABLE private.api_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE private.api_rate_limits
  FROM PUBLIC, anon, authenticated, service_role;
CREATE INDEX IF NOT EXISTS idx_api_rate_limits_updated_at
  ON private.api_rate_limits (updated_at);

CREATE OR REPLACE FUNCTION public.consume_public_rpc_rate_limit(
  p_scope text,
  p_limit integer,
  p_window_seconds integer
)
RETURNS TABLE (
  allowed boolean,
  remaining integer,
  reset_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, private, pg_temp
AS $consume_public_rpc_rate_limit$
DECLARE
  v_headers jsonb;
  v_client_address text;
  v_forwarded_for text;
  v_crypto_schema text;
  v_hmac_key bytea;
  v_hmac bytea;
  v_key_hash text;
  v_now timestamptz := clock_timestamp();
  v_window_start timestamptz;
  v_count integer;
BEGIN
  IF p_scope NOT IN ('create-order', 'validate-promo-code') THEN
    RAISE EXCEPTION 'Invalid public RPC rate-limit scope';
  END IF;

  IF p_limit IS NULL OR p_limit < 1 OR p_limit > 120
     OR p_window_seconds IS NULL OR p_window_seconds < 1 OR p_window_seconds > 3600 THEN
    RAISE EXCEPTION 'Invalid public RPC rate-limit quota';
  END IF;

  v_headers := coalesce(
    nullif(current_setting('request.headers', true), '')::jsonb,
    '{}'::jsonb
  );

  -- Prefer Cloudflare's gateway-authenticated address. Fall back to the
  -- right-most X-Forwarded-For value appended by the trusted proxy.
  v_client_address := nullif(trim(v_headers ->> 'cf-connecting-ip'), '');
  IF v_client_address IS NULL THEN
    v_forwarded_for := v_headers ->> 'x-forwarded-for';
    IF v_forwarded_for IS NOT NULL THEN
      v_client_address := nullif(
        trim(split_part(
          v_forwarded_for,
          ',',
          array_length(string_to_array(v_forwarded_for, ','), 1)
        )),
        ''
      );
    END IF;
  END IF;

  IF v_client_address IS NULL THEN
    v_client_address := nullif(current_setting('request.jwt.claim.sub', true), '');
  END IF;

  IF v_client_address IS NULL THEN
    RAISE EXCEPTION 'Trusted client address unavailable for rate limiting';
  END IF;

  v_client_address := left(trim(v_client_address), 128);

  SELECT n.nspname
    INTO v_crypto_schema
    FROM pg_extension AS e
    JOIN pg_namespace AS n ON n.oid = e.extnamespace
   WHERE e.extname = 'pgcrypto';

  IF v_crypto_schema IS NULL THEN
    RAISE EXCEPTION 'pgcrypto extension is required for public RPC rate limiting';
  END IF;

  SELECT hmac_key
    INTO v_hmac_key
    FROM private.api_rate_limit_secret
   WHERE singleton IS TRUE;

  IF v_hmac_key IS NULL THEN
    RAISE EXCEPTION 'Public RPC rate-limit secret is not initialized';
  END IF;

  EXECUTE format(
    'SELECT %I.hmac(convert_to($1, ''UTF8''), $2, ''sha256'')',
    v_crypto_schema
  )
  INTO v_hmac
  USING p_scope || '|' || v_client_address, v_hmac_key;

  v_key_hash := encode(v_hmac, 'hex');
  v_window_start := to_timestamp(
    floor(extract(epoch FROM v_now) / p_window_seconds) * p_window_seconds
  );

  INSERT INTO private.api_rate_limits AS current_limit (
    scope, key_hash, window_started_at, request_count, updated_at
  )
  VALUES (p_scope, v_key_hash, v_window_start, 1, v_now)
  ON CONFLICT (scope, key_hash) DO UPDATE
    SET window_started_at = CASE
          WHEN current_limit.window_started_at
               <= v_now - make_interval(secs => p_window_seconds)
          THEN EXCLUDED.window_started_at
          ELSE current_limit.window_started_at
        END,
        request_count = CASE
          WHEN current_limit.window_started_at
               <= v_now - make_interval(secs => p_window_seconds)
          THEN 1
          ELSE current_limit.request_count + 1
        END,
        updated_at = EXCLUDED.updated_at
  RETURNING request_count, window_started_at
  INTO v_count, v_window_start;

  RETURN QUERY
  SELECT
    v_count <= p_limit,
    GREATEST(p_limit - v_count, 0),
    v_window_start + make_interval(secs => p_window_seconds);
END;
$consume_public_rpc_rate_limit$;

REVOKE ALL ON FUNCTION public.consume_public_rpc_rate_limit(text, integer, integer)
  FROM PUBLIC, anon, authenticated, service_role;

-- Store only an HMAC of the client address; never persist raw IP addresses.
 of the client address; never persist raw IP addresses.
-- One row per key keeps the table compact (fixed-window counter).
CREATE TABLE IF NOT EXISTS public.gift_delivery_rate_limits (
  key_hash text PRIMARY KEY
    CHECK (key_hash ~ '^[0-9a-f]{64}$'),
  window_started_at timestamptz NOT NULL,
  request_count integer NOT NULL CHECK (request_count > 0),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp()
);

ALTER TABLE public.gift_delivery_rate_limits ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.gift_delivery_rate_limits
  FROM PUBLIC, anon, authenticated, service_role;

CREATE INDEX IF NOT EXISTS idx_gift_delivery_rate_limits_updated_at
  ON public.gift_delivery_rate_limits (updated_at);

-- The function is intentionally callable only by the server-side service role.
-- The edge function supplies a keyed HMAC, not a raw IP address.
CREATE OR REPLACE FUNCTION public.consume_gift_delivery_rate_limit(
  p_key_hash text,
  p_limit integer DEFAULT 30,
  p_window_seconds integer DEFAULT 60
)
RETURNS TABLE (
  allowed boolean,
  remaining integer,
  reset_at timestamptz
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_now timestamptz := clock_timestamp();
  v_window_start timestamptz;
  v_count integer;
BEGIN
  IF p_key_hash IS NULL OR p_key_hash !~ '^[0-9a-f]{64}$' THEN
    RAISE EXCEPTION 'Invalid rate-limit key';
  END IF;

  IF p_limit IS NULL OR p_limit < 1 OR p_limit > 120 THEN
    RAISE EXCEPTION 'Invalid rate-limit quota';
  END IF;

  IF p_window_seconds IS NULL OR p_window_seconds < 1 OR p_window_seconds > 3600 THEN
    RAISE EXCEPTION 'Invalid rate-limit window';
  END IF;

  v_window_start := to_timestamp(
    floor(extract(epoch FROM v_now) / p_window_seconds) * p_window_seconds
  );

  INSERT INTO public.gift_delivery_rate_limits AS current_limit (
    key_hash,
    window_started_at,
    request_count,
    updated_at
  )
  VALUES (p_key_hash, v_window_start, 1, v_now)
  ON CONFLICT (key_hash) DO UPDATE
    SET window_started_at = CASE
          WHEN current_limit.window_started_at
               <= v_now - make_interval(secs => p_window_seconds)
          THEN EXCLUDED.window_started_at
          ELSE current_limit.window_started_at
        END,
        request_count = CASE
          WHEN current_limit.window_started_at
               <= v_now - make_interval(secs => p_window_seconds)
          THEN 1
          ELSE current_limit.request_count + 1
        END,
        updated_at = EXCLUDED.updated_at
  RETURNING request_count, window_started_at
  INTO v_count, v_window_start;

  RETURN QUERY
  SELECT
    v_count <= p_limit,
    GREATEST(p_limit - v_count, 0),
    v_window_start + make_interval(secs => p_window_seconds);
END;
$$;

REVOKE ALL ON FUNCTION public.consume_gift_delivery_rate_limit(text, integer, integer)
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.consume_gift_delivery_rate_limit(text, integer, integer)
  TO service_role;

-- A maintenance routine allows a scheduled job to remove inactive keys.
CREATE OR REPLACE FUNCTION public.cleanup_gift_delivery_rate_limits()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_deleted integer;
BEGIN
  DELETE FROM public.gift_delivery_rate_limits
   WHERE updated_at < clock_timestamp() - interval '24 hours';

  GET DIAGNOSTICS v_deleted = ROW_COUNT;
  RETURN v_deleted;
END;
$$;

REVOKE ALL ON FUNCTION public.cleanup_gift_delivery_rate_limits()
  FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.cleanup_gift_delivery_rate_limits()
  TO service_role;

-- Do not rely solely on the hourly expiry cron: expired paid orders are
-- treated as expired immediately by both tracking and gift-sharing RPCs.
CREATE OR REPLACE FUNCTION public.search_order_by_id(p_tracking_token text)
RETURNS TABLE (
  id uuid,
  template_name text,
  plan_name text,
  target_name text,
  status text,
  final_link text,
  zip_url text,
  created_at timestamptz,
  expires_at timestamptz,
  template_id uuid,
  ultra_benefit text,
  gift_token uuid
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT
    o.id,
    o.template_name,
    o.plan_name,
    o.target_name,
    CASE
      WHEN o.status = 'paid'
       AND o.expires_at IS NOT NULL
       AND o.expires_at <= now()
      THEN 'expired'
      ELSE o.status
    END,
    CASE
      WHEN o.status = 'paid'
       AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.final_link
      ELSE NULL
    END,
    CASE
      WHEN o.status = 'paid'
       AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.zip_url
      ELSE NULL
    END,
    o.created_at,
    o.expires_at,
    o.template_id,
    CASE
      WHEN o.status = 'paid'
       AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.dynamic_texts ->> 'ultra_benefit'
      ELSE NULL
    END,
    CASE
      WHEN o.status = 'paid'
       AND (o.expires_at IS NULL OR o.expires_at > now())
      THEN o.gift_token
      ELSE NULL
    END
  FROM public.orders AS o
  WHERE o.tracking_token::text = lower(trim(coalesce(p_tracking_token, '')))
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.search_order_by_id(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_order_by_id(text) TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_gift_by_token(p_gift_token text)
RETURNS TABLE (
  target_name text,
  custom_date text,
  custom_message text,
  photo_urls text[],
  music_url text,
  music_start integer,
  music_duration integer,
  dynamic_texts jsonb
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT
    o.target_name,
    o.custom_date,
    o.custom_message,
    o.photo_urls,
    o.music_url,
    o.music_start,
    o.music_duration,
    o.dynamic_texts
  FROM public.orders AS o
  WHERE o.gift_token::text = lower(trim(coalesce(p_gift_token, '')))
    AND o.status = 'paid'
    AND (o.expires_at IS NULL OR o.expires_at > now())
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.get_gift_by_token(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_gift_by_token(text) TO anon, authenticated;


-- Discover the extension's actual schema. Supabase projects may install
-- pg_cron into pg_catalog rather than a schema literally named "cron".
DO $rate_limit_cleanup_schedule$
DECLARE
  v_cron_schema text;
  v_job_id bigint;
BEGIN
  SELECT n.nspname
    INTO v_cron_schema
    FROM pg_extension AS e
    JOIN pg_namespace AS n ON n.oid = e.extnamespace
   WHERE e.extname = 'pg_cron';

  IF v_cron_schema IS NOT NULL THEN
    FOR v_job_id IN EXECUTE format(
      'SELECT jobid FROM %I.job WHERE jobname = $1',
      v_cron_schema
    ) USING 'cleanup-gift-delivery-rate-limits'
    LOOP
      EXECUTE format('SELECT %I.unschedule($1)', v_cron_schema)
        USING v_job_id;
    END LOOP;

    EXECUTE format(
      'SELECT %I.schedule($1, $2, $3)',
      v_cron_schema
    )
    USING
      'cleanup-gift-delivery-rate-limits',
      '17 * * * *',
      'SELECT public.cleanup_gift_delivery_rate_limits();';
  END IF;
EXCEPTION
  WHEN undefined_table OR invalid_schema_name OR undefined_function THEN
    RAISE NOTICE 'pg_cron schema not accessible; schedule gift-delivery rate-limit cleanup manually';
END;
$rate_limit_cleanup_schedule$;

COMMIT;
