-- ============================================================
-- CORAZONCODIGO — MIGRATION 009
-- Restaurant QR attribution and tenant-isolated partner dashboard.
--
-- Apply after migration 008. The QR token is a public attribution
-- identifier, not an authentication credential.
-- ============================================================

BEGIN;

CREATE TABLE IF NOT EXISTS public.restaurants (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE,
  business_name text NOT NULL,
  logo_url text,
  primary_color text NOT NULL DEFAULT '#C026D3',
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'active', 'paused')),
  contact_name text,
  contact_email text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT restaurants_slug_format CHECK (slug ~ '^[a-z0-9][a-z0-9-]{1,48}$'),
  CONSTRAINT restaurants_color_format CHECK (primary_color ~ '^#[0-9A-Fa-f]{6}$')
);

CREATE TABLE IF NOT EXISTS public.restaurant_qr_codes (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  restaurant_id uuid NOT NULL REFERENCES public.restaurants(id) ON DELETE CASCADE,
  qr_token uuid NOT NULL DEFAULT gen_random_uuid() UNIQUE,
  table_label text NOT NULL,
  campaign_label text,
  active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT restaurant_qr_table_label CHECK (length(trim(table_label)) BETWEEN 1 AND 60),
  CONSTRAINT restaurant_qr_campaign_label CHECK (
    campaign_label IS NULL OR length(campaign_label) <= 80
  )
);

ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS restaurant_id uuid
    REFERENCES public.restaurants(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS restaurant_qr_code_id uuid
    REFERENCES public.restaurant_qr_codes(id) ON DELETE SET NULL,
  ADD COLUMN IF NOT EXISTS restaurant_table_label text,
  ADD COLUMN IF NOT EXISTS restaurant_campaign text,
  ADD COLUMN IF NOT EXISTS source_channel text NOT NULL DEFAULT 'direct';

CREATE INDEX IF NOT EXISTS idx_restaurants_status
  ON public.restaurants(status);

CREATE INDEX IF NOT EXISTS idx_restaurant_qr_codes_restaurant
  ON public.restaurant_qr_codes(restaurant_id, active);

CREATE INDEX IF NOT EXISTS idx_orders_restaurant_created
  ON public.orders(restaurant_id, created_at DESC)
  WHERE restaurant_id IS NOT NULL;

ALTER TABLE public.restaurants ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.restaurant_qr_codes ENABLE ROW LEVEL SECURITY;

-- Authenticated administrators and tenant managers need table privileges;
-- RLS remains the authorization boundary. Anonymous users use the narrow RPC.
GRANT SELECT, INSERT, UPDATE, DELETE ON public.restaurants TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.restaurant_qr_codes TO authenticated;
GRANT SELECT ON public.orders TO authenticated;

CREATE OR REPLACE FUNCTION public.is_restaurant_manager(p_restaurant_id uuid)
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
  SELECT COALESCE(
    (auth.jwt() -> 'app_metadata' ->> 'role') = 'restaurant_manager'
    AND (auth.jwt() -> 'app_metadata' ->> 'restaurant_id') = p_restaurant_id::text,
    false
  );
$$;

REVOKE ALL ON FUNCTION public.is_restaurant_manager(uuid) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_restaurant_manager(uuid) TO authenticated;

DROP POLICY IF EXISTS restaurants_admin_manage ON public.restaurants;
CREATE POLICY restaurants_admin_manage
  ON public.restaurants FOR ALL TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

DROP POLICY IF EXISTS restaurants_manager_read ON public.restaurants;
CREATE POLICY restaurants_manager_read
  ON public.restaurants FOR SELECT TO authenticated
  USING (public.is_restaurant_manager(id));

DROP POLICY IF EXISTS restaurant_qr_admin_manage ON public.restaurant_qr_codes;
CREATE POLICY restaurant_qr_admin_manage
  ON public.restaurant_qr_codes FOR ALL TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

DROP POLICY IF EXISTS restaurant_qr_manager_read ON public.restaurant_qr_codes;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.restaurants, public.restaurant_qr_codes TO authenticated;
GRANT SELECT ON public.orders TO authenticated;

CREATE POLICY restaurant_qr_manager_read
  ON public.restaurant_qr_codes FOR SELECT TO authenticated
  USING (public.is_restaurant_manager(restaurant_id));

DROP POLICY IF EXISTS orders_restaurant_manager_read ON public.orders;
CREATE POLICY orders_restaurant_manager_read
  ON public.orders FOR SELECT TO authenticated
  USING (
    restaurant_id IS NOT NULL
    AND public.is_restaurant_manager(restaurant_id)
  );

-- Resolve the QR context using a narrow public RPC; no table-level public read.
CREATE OR REPLACE FUNCTION public.get_restaurant_context(p_qr_token text)
RETURNS TABLE (
  restaurant_name text,
  logo_url text,
  primary_color text,
  table_label text,
  campaign_label text
)
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
  SELECT
    r.business_name,
    r.logo_url,
    r.primary_color,
    q.table_label,
    q.campaign_label
  FROM public.restaurant_qr_codes AS q
  JOIN public.restaurants AS r ON r.id = q.restaurant_id
  WHERE q.qr_token::text = lower(trim(coalesce(p_qr_token, '')))
    AND q.active IS TRUE
    AND r.status = 'active'
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.get_restaurant_context(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_restaurant_context(text) TO anon, authenticated;

-- Attach verified QR attribution inside the database transaction.
-- Unknown/inactive QR codes fail the order creation instead of silently
-- being counted as a direct visit.
CREATE OR REPLACE FUNCTION public.attach_restaurant_qr_attribution()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_token text;
  v_qr public.restaurant_qr_codes%ROWTYPE;
BEGIN
  v_token := nullif(trim(coalesce(NEW.dynamic_texts ->> 'restaurant_qr_token', '')), '');

  IF v_token IS NULL THEN
    RETURN NEW;
  END IF;

  IF v_token !~* '^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' THEN
    RAISE EXCEPTION 'Código QR de restaurante inválido';
  END IF;

  SELECT q.*
    INTO v_qr
    FROM public.restaurant_qr_codes AS q
    JOIN public.restaurants AS r ON r.id = q.restaurant_id
   WHERE q.qr_token::text = lower(v_token)
     AND q.active IS TRUE
     AND r.status = 'active'
   LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Este código QR de restaurante no está activo';
  END IF;

  NEW.restaurant_id := v_qr.restaurant_id;
  NEW.restaurant_qr_code_id := v_qr.id;
  NEW.restaurant_table_label := v_qr.table_label;
  NEW.restaurant_campaign := v_qr.campaign_label;
  NEW.source_channel := 'restaurant_qr';

  -- The public gift page receives customer content, never attribution tokens.
  NEW.dynamic_texts := coalesce(NEW.dynamic_texts, '{}'::jsonb) - 'restaurant_qr_token';

  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS orders_attach_restaurant_qr ON public.orders;
CREATE TRIGGER orders_attach_restaurant_qr
  BEFORE INSERT ON public.orders
  FOR EACH ROW
  EXECUTE FUNCTION public.attach_restaurant_qr_attribution();

-- The attribution function is trigger-only; it must not be exposed as an RPC.
REVOKE ALL ON FUNCTION public.attach_restaurant_qr_attribution() FROM PUBLIC, anon, authenticated;

REVOKE ALL ON FUNCTION public.attach_restaurant_qr_attribution() FROM PUBLIC;

-- ADMIN SETUP (run as project owner after creating the restaurant manager user):
-- 1. Create the restaurant:
-- INSERT INTO public.restaurants (slug, business_name, status)
-- VALUES ('casa-romantica', 'Casa Romántica', 'active')
-- RETURNING id;
--
-- 2. Create one QR per table or campaign:
-- INSERT INTO public.restaurant_qr_codes (restaurant_id, table_label, campaign_label)
-- VALUES ('<RESTAURANT_UUID>', 'Mesa 01', 'Aniversarios')
-- RETURNING qr_token;
--
-- 3. Assign the manager account to that single restaurant:
-- UPDATE auth.users
-- SET raw_app_meta_data =
--   coalesce(raw_app_meta_data, '{}'::jsonb) ||
--   jsonb_build_object(
--     'role', 'restaurant_manager',
--     'restaurant_id', '<RESTAURANT_UUID>'
--   )
-- WHERE email = 'gerente@restaurante.example';
--
-- 4. The QR URL is https://lovecod.netlify.app/?qr=<QR_TOKEN>#catalogo
-- The manager signs out and signs in again to refresh their JWT.

COMMIT;
