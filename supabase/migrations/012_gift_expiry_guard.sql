-- ============================================================
-- CORAZONCODIGO — MIGRATION 012
-- Enforce gift-link expiration in the public gift resolver itself.
--
-- Apply after migrations 008–011.
-- A delayed scheduled expiry job must never keep an expired gift
-- share link readable.
-- ============================================================

BEGIN;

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

COMMIT;
