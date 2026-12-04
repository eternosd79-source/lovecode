-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 008
-- Least-privilege RLS, secure order creation, private tracking,
-- and a separate shareable gift token.
--
-- Apply on a staging Supabase project first. This migration assumes
-- the base schema and migrations 002-007 have already been applied.
-- Never put the service_role key in the browser.
-- ============================================================

BEGIN;

-- The live project may not have applied the historical 007 migration.
-- Create the audit table here so this security migration is safe on the
-- currently deployed schema as well as on fresh installations.
CREATE TABLE IF NOT EXISTS public.audit_log (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  action text NOT NULL,
  table_name text NOT NULL,
  record_id uuid,
  old_values jsonb,
  new_values jsonb,
  user_id text,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 1) Separate private order tracking from the public gift-sharing URL.
ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS tracking_token uuid DEFAULT gen_random_uuid(),
  ADD COLUMN IF NOT EXISTS gift_token uuid DEFAULT gen_random_uuid();

UPDATE public.orders
SET tracking_token = gen_random_uuid()
WHERE tracking_token IS NULL;

UPDATE public.orders
SET gift_token = gen_random_uuid()
WHERE gift_token IS NULL;

ALTER TABLE public.orders
  ALTER COLUMN tracking_token SET DEFAULT gen_random_uuid(),
  ALTER COLUMN tracking_token SET NOT NULL,
  ALTER COLUMN gift_token SET DEFAULT gen_random_uuid(),
  ALTER COLUMN gift_token SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS ux_orders_tracking_token
  ON public.orders (tracking_token);

CREATE UNIQUE INDEX IF NOT EXISTS ux_orders_gift_token
  ON public.orders (gift_token);

-- 2) Trusted administrator role. app_metadata is server-managed;
-- user_metadata is intentionally never used for authorization.
CREATE OR REPLACE FUNCTION public.is_app_admin()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY INVOKER
SET search_path = pg_catalog, public
AS $$
  SELECT COALESCE(
    (auth.jwt() -> 'app_metadata' ->> 'role') = 'admin',
    false
  );
$$;

REVOKE ALL ON FUNCTION public.is_app_admin() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.is_app_admin() TO authenticated;

-- 3) Drop previous policies on the sensitive public tables.
-- RLS policies are permissive by default (OR-combined); old permissive
-- policies must be removed rather than merely adding a restrictive one.
DO $drop_policies$
DECLARE
  p record;
BEGIN
  FOR p IN
    SELECT schemaname, tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename = ANY (ARRAY[
        'orders',
        'affiliates',
        'referrals',
        'promo_codes',
        'free_tier_ips',
        'newsletter_subscribers',
        'order_events',
        'frontend_errors',
        'audit_log',
        'templates'
      ])
  LOOP
    EXECUTE format(
      'DROP POLICY IF EXISTS %I ON %I.%I',
      p.policyname, p.schemaname, p.tablename
    );
  END LOOP;
END;
$drop_policies$;

-- Retire the case-sensitive legacy table. Current storefront code uses
-- public.orders; no browser role should retain access to this old table.
-- The owner/service role keeps its existing access for controlled recovery.
DO $lock_legacy_pedidos$
BEGIN
  IF to_regclass('public."Pedidos"') IS NOT NULL THEN
    EXECUTE 'ALTER TABLE public."Pedidos" ENABLE ROW LEVEL SECURITY';
    EXECUTE 'REVOKE ALL ON TABLE public."Pedidos" FROM PUBLIC, anon, authenticated';
  END IF;
END;
$lock_legacy_pedidos$;

ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.affiliates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.referrals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.promo_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.free_tier_ips ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.newsletter_subscribers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.frontend_errors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.audit_log FROM PUBLIC, anon, authenticated;
GRANT SELECT ON TABLE public.audit_log TO authenticated;
ALTER TABLE public.templates ENABLE ROW LEVEL SECURITY;

-- Public catalog read; administration only for catalog writes.
CREATE POLICY templates_public_read
  ON public.templates FOR SELECT TO anon, authenticated
  USING (true);

CREATE POLICY templates_admin_manage
  ON public.templates FOR ALL TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

-- Keep the database catalog aligned with the public catalog shipped to clients.
INSERT INTO public.templates (slug, name)
VALUES
  ('arbol', 'Árbol Flores Doradas'),
  ('agencia', 'Agencia de Osos'),
  ('burbujas', 'Razones en Burbujas'),
  ('boulevard', 'Boulevard Pareja'),
  ('matrix', 'Lluvia Matrix'),
  ('latido', 'Corazón Latido Ruby'),
  ('osos', 'Osito Tirador'),
  ('unidos', 'Corazones Unidos'),
  ('libro', 'Libro 3D'),
  ('carta', 'Carta Digital'),
  ('arcade', 'Corazón Galáctico'),
  ('codeheart', 'Código de Amor'),
  ('cometa', 'Estrella Fugaz'),
  ('corazon', 'Corazón Partículas'),
  ('corazon3d', 'Corazón 3D Giratorio'),
  ('cristal', 'Cristal Mágico'),
  ('cupido', 'Flecha de Cupido'),
  ('espacio', 'Viaje Espacial'),
  ('estrellas', 'Cielo Estrellado'),
  ('flores', 'Ramo de Flores'),
  ('formando', 'Formando el Corazón'),
  ('galaxia', 'Galaxia Solar'),
  ('gatos', 'Gatos Románticos'),
  ('hacker', 'Hacker de Amor'),
  ('jardin', 'Jardín de Luces'),
  ('monitor', 'Monitor Cardíaco'),
  ('neon', 'Letrero Neón'),
  ('poema', 'Poema Escrito'),
  ('ruleta', 'Ruleta de Citas'),
  ('ventana', 'Ventana al Cielo'),
  ('vibrante', 'Corazón Fuego')
ON CONFLICT (slug) DO UPDATE
SET name = EXCLUDED.name;


-- No direct anonymous access to orders. Public flows use narrow RPCs.
CREATE POLICY orders_admin_manage
  ON public.orders FOR ALL TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

CREATE POLICY affiliates_admin_manage
  ON public.affiliates FOR ALL TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

CREATE POLICY referrals_admin_manage
  ON public.referrals FOR ALL TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

CREATE POLICY promo_codes_admin_manage
  ON public.promo_codes FOR ALL TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

CREATE POLICY free_tier_ips_admin_manage
  ON public.free_tier_ips FOR ALL TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

CREATE POLICY newsletter_public_subscribe
  ON public.newsletter_subscribers FOR INSERT TO anon, authenticated
  WITH CHECK (
    active IS TRUE
    AND length(email) BETWEEN 3 AND 254
    AND email ~* '^[A-Z0-9._%+\-]+@[A-Z0-9.\-]+\.[A-Z]{2,}$'
  );

CREATE POLICY newsletter_admin_read
  ON public.newsletter_subscribers FOR SELECT TO authenticated
  USING (public.is_app_admin());

CREATE POLICY order_events_admin_manage
  ON public.order_events FOR ALL TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

CREATE POLICY frontend_errors_admin_read
  ON public.frontend_errors FOR SELECT TO authenticated
  USING (public.is_app_admin());

CREATE POLICY audit_log_admin_read
  ON public.audit_log FOR SELECT TO authenticated
  USING (public.is_app_admin());

-- Capture inserts, updates and deletions using a server-owned trigger.
CREATE OR REPLACE FUNCTION public.log_order_changes()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  INSERT INTO public.audit_log (
    action, table_name, record_id, old_values, new_values, user_id
  ) VALUES (
    TG_OP,
    TG_TABLE_NAME,
    COALESCE(NEW.id, OLD.id),
    CASE WHEN TG_OP IN ('UPDATE', 'DELETE') THEN to_jsonb(OLD) ELSE NULL END,
    CASE WHEN TG_OP IN ('INSERT', 'UPDATE') THEN to_jsonb(NEW) ELSE NULL END,
    auth.uid()::text
  );
  RETURN COALESCE(NEW, OLD);
END;
$$;

REVOKE ALL ON FUNCTION public.log_order_changes() FROM PUBLIC;


DROP TRIGGER IF EXISTS orders_audit_trigger ON public.orders;
CREATE TRIGGER orders_audit_trigger
  AFTER INSERT OR UPDATE OR DELETE ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.log_order_changes();

-- 4) Server-priced atomic order creation and optional coupon consumption.
-- The browser cannot set price, payment status, or either token.
CREATE OR REPLACE FUNCTION public.create_order_secure(
  p_customer_name text,
  p_target_name text,
  p_plan_name text,
  p_template_slug text,
  p_template_name text,
  p_template_id uuid DEFAULT NULL,
  p_custom_date text DEFAULT NULL,
  p_custom_message text DEFAULT NULL,
  p_photo_urls text[] DEFAULT ARRAY[]::text[],
  p_music_url text DEFAULT NULL,
  p_music_start integer DEFAULT 0,
  p_music_duration integer DEFAULT 30,
  p_dynamic_texts jsonb DEFAULT '{}'::jsonb,
  p_promo_code text DEFAULT NULL
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_price numeric(10,2);
  v_price_label text;
  v_status text := 'pending';
  v_expires_at timestamptz;
  v_promo public.promo_codes%ROWTYPE;
  v_template public.templates%ROWTYPE;
  v_order public.orders%ROWTYPE;
  v_photo_url text;
BEGIN
  IF length(trim(coalesce(p_customer_name, ''))) NOT BETWEEN 2 AND 120
     OR length(trim(coalesce(p_target_name, ''))) NOT BETWEEN 2 AND 120 THEN
    RAISE EXCEPTION 'Nombre inválido';
  END IF;

  IF length(trim(coalesce(p_plan_name, ''))) NOT BETWEEN 2 AND 100 THEN
    RAISE EXCEPTION 'Plan inválido';
  END IF;

  IF length(trim(coalesce(p_template_name, ''))) NOT BETWEEN 1 AND 120
     OR length(trim(coalesce(p_template_slug, ''))) NOT BETWEEN 1 AND 80
     OR p_template_slug !~ '^[a-z0-9_-]+$' THEN
    RAISE EXCEPTION 'Plantilla inválida';
  END IF;

  SELECT *
    INTO v_template
    FROM public.templates AS t
    WHERE lower(t.slug) = lower(p_template_slug)
    LIMIT 1;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'La plantilla seleccionada no existe en el catálogo';
  END IF;

  IF p_template_id IS NOT NULL AND p_template_id <> v_template.id THEN
    RAISE EXCEPTION 'La plantilla seleccionada no coincide con el catálogo';
  END IF;

  IF lower(trim(p_template_name)) <> lower(v_template.name) THEN
    RAISE EXCEPTION 'El nombre de plantilla no coincide con el catálogo';
  END IF;

  -- Exact labels currently emitted by the main and quick checkout UIs.
  IF p_plan_name NOT IN (
    'Gratis ($0, Solo demo 24h)',
    'Gratis ($0, Solo demo 24h) (Pre-Pagado)',
    'Básico ($1.50, 2 semanas)',
    'Básico ($1.50, 2 semanas) (Pre-Pagado)',
    'Con Fotos ($3, 2.5 mes., Fotos)',
    'Con Fotos ($3, 2.5 mes., Fotos) (Pre-Pagado)',
    'Ultra Premium ($4.50, 6 mes., Fotos/Música/Código)',
    'Ultra Premium ($4.50, 6 mes., Fotos/Música/Código) (Pre-Pagado)'
  ) THEN
    RAISE EXCEPTION 'El plan seleccionado no está habilitado';
  END IF;

  v_price_label := substring(coalesce(p_plan_name, '') from '\$([0-9]+(\.[0-9]{1,2})?)');

  CASE v_price_label
    WHEN '0' THEN v_price := 0.00;
    WHEN '1.50' THEN v_price := 1.50;
    WHEN '3' THEN v_price := 3.00;
    WHEN '3.00' THEN v_price := 3.00;
    WHEN '4.50' THEN v_price := 4.50;
    ELSE
      RAISE EXCEPTION 'El plan no está habilitado para compra';
  END CASE;

  IF length(coalesce(p_custom_date, '')) > 100
     OR length(coalesce(p_custom_message, '')) > 5000 THEN
    RAISE EXCEPTION 'Datos personalizados demasiado largos';
  END IF;

  IF jsonb_typeof(coalesce(p_dynamic_texts, '{}'::jsonb)) <> 'object'
     OR octet_length(coalesce(p_dynamic_texts, '{}'::jsonb)::text) > 20000 THEN
    RAISE EXCEPTION 'Datos de personalización inválidos';
  END IF;

  IF v_price = 4.50
     AND coalesce(p_dynamic_texts ->> 'ultra_benefit', 'zip') NOT IN ('zip', 'hosting') THEN
    RAISE EXCEPTION 'La opción del plan Ultra no es válida';
  END IF;

  IF coalesce(p_dynamic_texts, '{}'::jsonb) ? 'flImg' THEN
    IF length(coalesce(p_dynamic_texts ->> 'flImg', '')) > 2048
       OR coalesce(p_dynamic_texts ->> 'flImg', '') !~* '^https://'
    THEN
      RAISE EXCEPTION 'La fotografía debe usar una URL HTTPS válida';
    END IF;
  END IF;

  IF coalesce(p_dynamic_texts, '{}'::jsonb) ? 'flImgStorage' THEN
    IF length(coalesce(p_dynamic_texts ->> 'flImgStorage', '')) > 512
       OR coalesce(p_dynamic_texts ->> 'flImgStorage', '') !~*
         '^storage://gift_photos_private/gift_photo_[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.(jpg|jpeg|png|webp|gif)
    RAISE EXCEPTION 'Demasiadas fotografías';
  END IF;

  FOREACH v_photo_url IN ARRAY coalesce(p_photo_urls, ARRAY[]::text[])
  LOOP
    IF length(v_photo_url) > 2048 OR v_photo_url !~* '^https://' THEN
      RAISE EXCEPTION 'URL de fotografía no permitida';
    END IF;
  END LOOP;

  IF p_music_url IS NOT NULL
     AND (length(p_music_url) > 2048 OR p_music_url !~* '^https://') THEN
    RAISE EXCEPTION 'URL de música no permitida';
  END IF;

  IF coalesce(p_music_start, 0) < 0
     OR coalesce(p_music_duration, 30) NOT BETWEEN 1 AND 600 THEN
    RAISE EXCEPTION 'Parámetros de música inválidos';
  END IF;

  -- Free demo orders activate automatically; paid plans stay pending
  -- until a verified administrator approves the receipt.
  IF v_price = 0.00 THEN
    v_status := 'paid';
  END IF;

  -- Validate and lock coupons again at the point of purchase.
  IF nullif(trim(coalesce(p_promo_code, '')), '') IS NOT NULL THEN
    SELECT *
      INTO v_promo
      FROM public.promo_codes
      WHERE upper(code) = upper(trim(p_promo_code))
      FOR UPDATE;

    IF NOT FOUND OR v_promo.is_used IS DISTINCT FROM false THEN
      RAISE EXCEPTION 'Código promocional inválido o ya utilizado';
    END IF;

    IF v_promo.template_id IS NOT NULL
       AND lower(v_promo.template_id) <> lower(p_template_slug) THEN
      RAISE EXCEPTION 'El código no corresponde a esta plantilla';
    END IF;

    IF v_promo.plan_name IS NOT NULL THEN
      IF (lower(v_promo.plan_name) = 'basico' AND v_price <> 1.50)
         OR (lower(v_promo.plan_name) = 'personalizado' AND v_price <> 3.00)
         OR (lower(v_promo.plan_name) = 'ultra' AND v_price <> 4.50)
         OR lower(v_promo.plan_name) NOT IN ('basico', 'personalizado', 'ultra') THEN
        RAISE EXCEPTION 'El código no corresponde al plan seleccionado';
      END IF;
    END IF;

    v_status := 'paid';
  END IF;

  -- Assign the expiration timestamp inside the same transaction so free
  -- demos and pre-paid coupons do not depend on a later UPDATE trigger.
  IF v_status = 'paid' THEN
    CASE v_price
      WHEN 0.00 THEN v_expires_at := now() + interval '24 hours';
      WHEN 1.50 THEN v_expires_at := now() + interval '14 days';
      WHEN 3.00 THEN v_expires_at := now() + interval '75 days';
      WHEN 4.50 THEN
        IF coalesce(p_dynamic_texts ->> 'ultra_benefit', 'zip') = 'hosting' THEN
          v_expires_at := now() + interval '273 days';
        ELSE
          v_expires_at := now() + interval '180 days';
        END IF;
      ELSE RAISE EXCEPTION 'No hay duración configurada para este plan';
    END CASE;
  END IF;

  INSERT INTO public.orders (
    customer_name,
    target_name,
    plan_name,
    price,
    template_id,
    template_name,
    custom_date,
    custom_message,
    photo_urls,
    music_url,
    music_start,
    music_duration,
    dynamic_texts,
    status,
    created_at,
    expires_at
  ) VALUES (
    trim(p_customer_name),
    trim(p_target_name),
    trim(p_plan_name),
    v_price,
    v_template.id,
    v_template.name,
    nullif(trim(coalesce(p_custom_date, '')), ''),
    nullif(trim(coalesce(p_custom_message, '')), ''),
    coalesce(p_photo_urls, ARRAY[]::text[]),
    nullif(trim(coalesce(p_music_url, '')), ''),
    coalesce(p_music_start, 0),
    coalesce(p_music_duration, 30),
    coalesce(p_dynamic_texts, '{}'::jsonb),
    v_status,
    now(),
    v_expires_at
  )
  RETURNING * INTO v_order;

  IF p_promo_code IS NOT NULL AND nullif(trim(p_promo_code), '') IS NOT NULL THEN
    UPDATE public.promo_codes
       SET is_used = true,
           used_by = v_order.id
     WHERE code = v_promo.code;
  END IF;

  RETURN jsonb_build_object(
    'id', v_order.id,
    'tracking_token', v_order.tracking_token,
    'gift_token', v_order.gift_token,
    'customer_name', v_order.customer_name,
    'target_name', v_order.target_name,
    'plan_name', v_order.plan_name,
    'price', v_order.price,
    'expires_at', v_order.expires_at,
    'status', v_order.status,
    'template_id', v_order.template_id,
    'template_name', v_order.template_name
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_order_secure(
  text, text, text, text, text, uuid, text, text, text[], text,
  integer, integer, jsonb, text
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_order_secure(
  text, text, text, text, text, uuid, text, text, text[], text,
  integer, integer, jsonb, text
) TO anon, authenticated;

-- 5) Limited coupon validation. No listing, used_by ID, or other coupons exposed.
CREATE OR REPLACE FUNCTION public.validate_promo_code(
  p_code text,
  p_template_slug text,
  p_plan_name text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_promo public.promo_codes%ROWTYPE;
  v_price_label text;
BEGIN
  IF length(trim(coalesce(p_code, ''))) NOT BETWEEN 4 AND 40 THEN
    RETURN jsonb_build_object('valid', false, 'message', 'Código inválido o ya utilizado');
  END IF;

  SELECT *
    INTO v_promo
    FROM public.promo_codes
    WHERE upper(code) = upper(trim(p_code));

  IF NOT FOUND OR v_promo.is_used IS DISTINCT FROM false THEN
    RETURN jsonb_build_object('valid', false, 'message', 'Código inválido o ya utilizado');
  END IF;

  IF v_promo.template_id IS NOT NULL
     AND lower(v_promo.template_id) <> lower(coalesce(p_template_slug, '')) THEN
    RETURN jsonb_build_object('valid', false, 'message', 'Código válido para otra plantilla');
  END IF;

  IF v_promo.plan_name IS NOT NULL THEN
    v_price_label := substring(coalesce(p_plan_name, '') from '\$([0-9]+(\.[0-9]{1,2})?)');
    IF (lower(v_promo.plan_name) = 'basico' AND v_price_label <> '1.50')
       OR (lower(v_promo.plan_name) = 'personalizado' AND v_price_label NOT IN ('3', '3.00'))
       OR (lower(v_promo.plan_name) = 'ultra' AND v_price_label <> '4.50')
       OR lower(v_promo.plan_name) NOT IN ('basico', 'personalizado', 'ultra') THEN
      RETURN jsonb_build_object('valid', false, 'message', 'El código no corresponde al plan seleccionado');
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'valid', true,
    'code', v_promo.code,
    'template_id', v_promo.template_id,
    'plan_name', v_promo.plan_name,
    'message', 'Código válido'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.validate_promo_code(text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.validate_promo_code(text, text, text) TO anon, authenticated;

-- 6) Private order lookup. It accepts only the unguessable tracking token
-- and does not return the tracking token itself.
DROP FUNCTION IF EXISTS public.search_order_by_id(text);
DROP FUNCTION IF EXISTS public.get_order_safe(text);
DROP FUNCTION IF EXISTS public.get_order_by_id(uuid);
DROP FUNCTION IF EXISTS public.get_order_by_target_name(text);
DROP FUNCTION IF EXISTS public.get_order_status_info(uuid);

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
    o.status,
    CASE WHEN o.status = 'paid' THEN o.final_link ELSE NULL END,
    CASE WHEN o.status = 'paid' THEN o.zip_url ELSE NULL END,
    o.created_at,
    o.expires_at,
    o.template_id,
    CASE WHEN o.status = 'paid' THEN o.dynamic_texts ->> 'ultra_benefit' ELSE NULL END,
    CASE WHEN o.status = 'paid' THEN o.gift_token ELSE NULL END
  FROM public.orders AS o
  WHERE o.tracking_token::text = lower(trim(coalesce(p_tracking_token, '')))
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.search_order_by_id(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_order_by_id(text) TO anon, authenticated;

-- 7) Public gift-view RPC. The gift token is a separate shareable capability;
-- it returns gift content only, and only after the order is paid/active.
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
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.get_gift_by_token(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_gift_by_token(text) TO anon, authenticated;

-- 8) Secure the legacy expiry trigger chain and retire obsolete public RPCs.
-- Migrations 002 and the historical bootstrap schema installed several expiry
-- helpers. Their update trigger must not overwrite a server-selected expiry.

CREATE OR REPLACE FUNCTION public.get_plan_duration_hours(plan_text text)
RETURNS integer
LANGUAGE plpgsql
IMMUTABLE
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF plan_text ILIKE '%$0%' OR plan_text ILIKE '%Gratis%' OR plan_text ILIKE '%Demo%' THEN
    RETURN 24;
  ELSIF plan_text ILIKE '%$4.50%' OR plan_text ILIKE '%Ultra%' OR plan_text ILIKE '%Premium%' THEN
    RETURN 4320;
  ELSIF plan_text ILIKE '%$3%' OR plan_text ILIKE '%Personalizado%' OR plan_text ILIKE '%Fotograf%' THEN
    RETURN 1800;
  ELSIF plan_text ILIKE '%$1.50%' OR plan_text ILIKE '%Básico%' OR plan_text ILIKE '%Basico%' THEN
    RETURN 336;
  ELSE
    RETURN 336;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_expires_at_on_payment()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NEW.status = 'paid'
     AND OLD.status IS DISTINCT FROM 'paid'
     AND NEW.expires_at IS NULL THEN
    NEW.expires_at := now() + (public.get_plan_duration_hours(NEW.plan_name) * interval '1 hour');
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_expires_at_on_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NEW.status = 'paid' AND NEW.expires_at IS NULL THEN
    NEW.expires_at := now() + (public.get_plan_duration_hours(NEW.plan_name) * interval '1 hour');
  END IF;
  RETURN NEW;
END;
$$;

-- Historical bootstrap also installed this trigger as SECURITY DEFINER.
-- No elevated access is needed to set NEW.expires_at, so use INVOKER.
CREATE OR REPLACE FUNCTION public.set_expires_at_on_paid()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NEW.status = 'paid' AND NEW.expires_at IS NULL THEN
    NEW.expires_at := now() + (public.get_plan_duration_hours(NEW.plan_name) * interval '1 hour');
  END IF;
  RETURN NEW;
END;
$$;

-- The expiry job remains callable by its owner/pg_cron role, with a pinned path.
CREATE OR REPLACE FUNCTION public.expire_old_orders()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  expired_count integer;
BEGIN
  UPDATE public.orders
     SET status = 'expired'
   WHERE status = 'paid'
     AND expires_at IS NOT NULL
     AND expires_at < now();

  GET DIAGNOSTICS expired_count = ROW_COUNT;
  IF expired_count > 0 THEN
    RAISE NOTICE 'CorazónCódigo: % orden(es) expiradas procesadas', expired_count;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.expire_old_orders() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.log_order_changes() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_plan_duration_hours(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_expires_at_on_payment() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_expires_at_on_insert() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_expires_at_on_paid() FROM PUBLIC, anon, authenticated;

-- Full-row status lookup and legacy counters have been replaced by narrow,
-- capability-scoped tracking/gift RPCs and the public aggregate count.
DROP FUNCTION IF EXISTS public.get_order_status_info(uuid);
DROP FUNCTION IF EXISTS public.get_total_paid_orders();
DROP FUNCTION IF EXISTS public.get_paid_orders_count();

DO $retire_legacy$
BEGIN
  IF to_regprocedure('public.insert_order_safe(text,text,text,numeric,uuid,text,text)') IS NOT NULL THEN
    EXECUTE 'DROP FUNCTION public.insert_order_safe(text,text,text,numeric,uuid,text,text)';
  END IF;
  IF to_regprocedure('public.redeem_promo_code(text,uuid)') IS NOT NULL THEN
    EXECUTE 'DROP FUNCTION public.redeem_promo_code(text,uuid)';
  END IF;
  IF to_regprocedure('public.get_order_by_target_name(text)') IS NOT NULL THEN
    EXECUTE 'DROP FUNCTION public.get_order_by_target_name(text)';
  END IF;

  IF to_regclass('public.affiliate_summary') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON TABLE public.affiliate_summary FROM PUBLIC, anon, authenticated';
  END IF;
  IF to_regclass('public.orders_with_time_left') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON TABLE public.orders_with_time_left FROM PUBLIC, anon, authenticated';
  END IF;
END;
$retire_legacy$;

-- 9) Enforce upload size and MIME allow-list in Storage.
-- The bucket remains public temporarily so existing gifts keep working;
-- move customer photos to a private bucket and signed URLs before launch.
UPDATE storage.buckets
SET file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']
WHERE id = 'user_uploads';

DROP POLICY IF EXISTS "Permitir subida publica a user_uploads" ON storage.objects;
DROP POLICY IF EXISTS "Permitir subida controlada a user_uploads" ON storage.objects;

CREATE POLICY "Permitir subida controlada a user_uploads"
  ON storage.objects FOR INSERT TO anon, authenticated
  WITH CHECK (
    bucket_id = 'user_uploads'
    AND lower(storage.extension(name)) IN ('jpg', 'jpeg', 'png', 'webp', 'gif')
    AND name LIKE 'custom_photo_%'
  );

-- 10) Fail migration if any unexpected anonymous SELECT/ALL policy remains.
DO $policy_check$
DECLARE
  v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'orders',
    'affiliates',
    'referrals',
    'promo_codes',
    'free_tier_ips',
    'newsletter_subscribers',
    'order_events',
    'frontend_errors',
    'audit_log'
  ]
  LOOP
    IF EXISTS (
      SELECT 1
      FROM pg_policies
      WHERE schemaname = 'public'
        AND tablename = v_table
        AND cmd IN ('SELECT', 'ALL')
        AND ('anon' = ANY(roles) OR 'public' = ANY(roles))
    ) THEN
      RAISE EXCEPTION 'Anonymous read policy still exists on %', v_table;
    END IF;
  END LOOP;
END;
$policy_check$;

COMMIT;

-- ADMIN SETUP (run as project owner after creating the auth user):
-- UPDATE auth.users
-- SET raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)
--   || '{"role":"admin"}'::jsonb
-- WHERE email = 'admin@example.com';
-- Then ask that administrator to sign out and sign in again to refresh the JWT.

    THEN
      RAISE EXCEPTION 'Referencia de fotografía privada inválida';
    END IF;
  END IF;

  IF coalesce(cardinality(p_photo_urls), 0) > 10 THEN
    RAISE EXCEPTION 'Demasiadas fotografías';
  END IF;

  FOREACH v_photo_url IN ARRAY coalesce(p_photo_urls, ARRAY[]::text[])
  LOOP
    IF length(v_photo_url) > 2048 OR v_photo_url !~* '^https://' THEN
      RAISE EXCEPTION 'URL de fotografía no permitida';
    END IF;
  END LOOP;

  IF p_music_url IS NOT NULL
     AND (length(p_music_url) > 2048 OR p_music_url !~* '^https://') THEN
    RAISE EXCEPTION 'URL de música no permitida';
  END IF;

  IF coalesce(p_music_start, 0) < 0
     OR coalesce(p_music_duration, 30) NOT BETWEEN 1 AND 600 THEN
    RAISE EXCEPTION 'Parámetros de música inválidos';
  END IF;

  -- Free demo orders activate automatically; paid plans stay pending
  -- until a verified administrator approves the receipt.
  IF v_price = 0.00 THEN
    v_status := 'paid';
  END IF;

  -- Validate and lock coupons again at the point of purchase.
  IF nullif(trim(coalesce(p_promo_code, '')), '') IS NOT NULL THEN
    SELECT *
      INTO v_promo
      FROM public.promo_codes
      WHERE upper(code) = upper(trim(p_promo_code))
      FOR UPDATE;

    IF NOT FOUND OR v_promo.is_used IS DISTINCT FROM false THEN
      RAISE EXCEPTION 'Código promocional inválido o ya utilizado';
    END IF;

    IF v_promo.template_id IS NOT NULL
       AND lower(v_promo.template_id) <> lower(p_template_slug) THEN
      RAISE EXCEPTION 'El código no corresponde a esta plantilla';
    END IF;

    IF v_promo.plan_name IS NOT NULL THEN
      IF (lower(v_promo.plan_name) = 'basico' AND v_price <> 1.50)
         OR (lower(v_promo.plan_name) = 'personalizado' AND v_price <> 3.00)
         OR (lower(v_promo.plan_name) = 'ultra' AND v_price <> 4.50)
         OR lower(v_promo.plan_name) NOT IN ('basico', 'personalizado', 'ultra') THEN
        RAISE EXCEPTION 'El código no corresponde al plan seleccionado';
      END IF;
    END IF;

    v_status := 'paid';
  END IF;

  -- Assign the expiration timestamp inside the same transaction so free
  -- demos and pre-paid coupons do not depend on a later UPDATE trigger.
  IF v_status = 'paid' THEN
    CASE v_price
      WHEN 0.00 THEN v_expires_at := now() + interval '24 hours';
      WHEN 1.50 THEN v_expires_at := now() + interval '14 days';
      WHEN 3.00 THEN v_expires_at := now() + interval '75 days';
      WHEN 4.50 THEN
        IF coalesce(p_dynamic_texts ->> 'ultra_benefit', 'zip') = 'hosting' THEN
          v_expires_at := now() + interval '273 days';
        ELSE
          v_expires_at := now() + interval '180 days';
        END IF;
      ELSE RAISE EXCEPTION 'No hay duración configurada para este plan';
    END CASE;
  END IF;

  INSERT INTO public.orders (
    customer_name,
    target_name,
    plan_name,
    price,
    template_id,
    template_name,
    custom_date,
    custom_message,
    photo_urls,
    music_url,
    music_start,
    music_duration,
    dynamic_texts,
    status,
    created_at,
    expires_at
  ) VALUES (
    trim(p_customer_name),
    trim(p_target_name),
    trim(p_plan_name),
    v_price,
    v_template.id,
    v_template.name,
    nullif(trim(coalesce(p_custom_date, '')), ''),
    nullif(trim(coalesce(p_custom_message, '')), ''),
    coalesce(p_photo_urls, ARRAY[]::text[]),
    nullif(trim(coalesce(p_music_url, '')), ''),
    coalesce(p_music_start, 0),
    coalesce(p_music_duration, 30),
    coalesce(p_dynamic_texts, '{}'::jsonb),
    v_status,
    now(),
    v_expires_at
  )
  RETURNING * INTO v_order;

  IF p_promo_code IS NOT NULL AND nullif(trim(p_promo_code), '') IS NOT NULL THEN
    UPDATE public.promo_codes
       SET is_used = true,
           used_by = v_order.id
     WHERE code = v_promo.code;
  END IF;

  RETURN jsonb_build_object(
    'id', v_order.id,
    'tracking_token', v_order.tracking_token,
    'gift_token', v_order.gift_token,
    'customer_name', v_order.customer_name,
    'target_name', v_order.target_name,
    'plan_name', v_order.plan_name,
    'price', v_order.price,
    'expires_at', v_order.expires_at,
    'status', v_order.status,
    'template_id', v_order.template_id,
    'template_name', v_order.template_name
  );
END;
$$;

REVOKE ALL ON FUNCTION public.create_order_secure(
  text, text, text, text, text, uuid, text, text, text[], text,
  integer, integer, jsonb, text
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.create_order_secure(
  text, text, text, text, text, uuid, text, text, text[], text,
  integer, integer, jsonb, text
) TO anon, authenticated;

-- 5) Limited coupon validation. No listing, used_by ID, or other coupons exposed.
CREATE OR REPLACE FUNCTION public.validate_promo_code(
  p_code text,
  p_template_slug text,
  p_plan_name text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_promo public.promo_codes%ROWTYPE;
  v_price_label text;
BEGIN
  IF length(trim(coalesce(p_code, ''))) NOT BETWEEN 4 AND 40 THEN
    RETURN jsonb_build_object('valid', false, 'message', 'Código inválido o ya utilizado');
  END IF;

  SELECT *
    INTO v_promo
    FROM public.promo_codes
    WHERE upper(code) = upper(trim(p_code));

  IF NOT FOUND OR v_promo.is_used IS DISTINCT FROM false THEN
    RETURN jsonb_build_object('valid', false, 'message', 'Código inválido o ya utilizado');
  END IF;

  IF v_promo.template_id IS NOT NULL
     AND lower(v_promo.template_id) <> lower(coalesce(p_template_slug, '')) THEN
    RETURN jsonb_build_object('valid', false, 'message', 'Código válido para otra plantilla');
  END IF;

  IF v_promo.plan_name IS NOT NULL THEN
    v_price_label := substring(coalesce(p_plan_name, '') from '\$([0-9]+(\.[0-9]{1,2})?)');
    IF (lower(v_promo.plan_name) = 'basico' AND v_price_label <> '1.50')
       OR (lower(v_promo.plan_name) = 'personalizado' AND v_price_label NOT IN ('3', '3.00'))
       OR (lower(v_promo.plan_name) = 'ultra' AND v_price_label <> '4.50')
       OR lower(v_promo.plan_name) NOT IN ('basico', 'personalizado', 'ultra') THEN
      RETURN jsonb_build_object('valid', false, 'message', 'El código no corresponde al plan seleccionado');
    END IF;
  END IF;

  RETURN jsonb_build_object(
    'valid', true,
    'code', v_promo.code,
    'template_id', v_promo.template_id,
    'plan_name', v_promo.plan_name,
    'message', 'Código válido'
  );
END;
$$;

REVOKE ALL ON FUNCTION public.validate_promo_code(text, text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.validate_promo_code(text, text, text) TO anon, authenticated;

-- 6) Private order lookup. It accepts only the unguessable tracking token
-- and does not return the tracking token itself.
DROP FUNCTION IF EXISTS public.search_order_by_id(text);
DROP FUNCTION IF EXISTS public.get_order_safe(text);
DROP FUNCTION IF EXISTS public.get_order_by_id(uuid);
DROP FUNCTION IF EXISTS public.get_order_by_target_name(text);
DROP FUNCTION IF EXISTS public.get_order_status_info(uuid);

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
    o.status,
    CASE WHEN o.status = 'paid' THEN o.final_link ELSE NULL END,
    CASE WHEN o.status = 'paid' THEN o.zip_url ELSE NULL END,
    o.created_at,
    o.expires_at,
    o.template_id,
    CASE WHEN o.status = 'paid' THEN o.dynamic_texts ->> 'ultra_benefit' ELSE NULL END,
    CASE WHEN o.status = 'paid' THEN o.gift_token ELSE NULL END
  FROM public.orders AS o
  WHERE o.tracking_token::text = lower(trim(coalesce(p_tracking_token, '')))
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.search_order_by_id(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_order_by_id(text) TO anon, authenticated;

-- 7) Public gift-view RPC. The gift token is a separate shareable capability;
-- it returns gift content only, and only after the order is paid/active.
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
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.get_gift_by_token(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_gift_by_token(text) TO anon, authenticated;

-- 8) Secure the legacy expiry trigger chain and retire obsolete public RPCs.
-- Migrations 002 and the historical bootstrap schema installed several expiry
-- helpers. Their update trigger must not overwrite a server-selected expiry.

CREATE OR REPLACE FUNCTION public.get_plan_duration_hours(plan_text text)
RETURNS integer
LANGUAGE plpgsql
IMMUTABLE
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF plan_text ILIKE '%$0%' OR plan_text ILIKE '%Gratis%' OR plan_text ILIKE '%Demo%' THEN
    RETURN 24;
  ELSIF plan_text ILIKE '%$4.50%' OR plan_text ILIKE '%Ultra%' OR plan_text ILIKE '%Premium%' THEN
    RETURN 4320;
  ELSIF plan_text ILIKE '%$3%' OR plan_text ILIKE '%Personalizado%' OR plan_text ILIKE '%Fotograf%' THEN
    RETURN 1800;
  ELSIF plan_text ILIKE '%$1.50%' OR plan_text ILIKE '%Básico%' OR plan_text ILIKE '%Basico%' THEN
    RETURN 336;
  ELSE
    RETURN 336;
  END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_expires_at_on_payment()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NEW.status = 'paid'
     AND OLD.status IS DISTINCT FROM 'paid'
     AND NEW.expires_at IS NULL THEN
    NEW.expires_at := now() + (public.get_plan_duration_hours(NEW.plan_name) * interval '1 hour');
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.set_expires_at_on_insert()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NEW.status = 'paid' AND NEW.expires_at IS NULL THEN
    NEW.expires_at := now() + (public.get_plan_duration_hours(NEW.plan_name) * interval '1 hour');
  END IF;
  RETURN NEW;
END;
$$;

-- Historical bootstrap also installed this trigger as SECURITY DEFINER.
-- No elevated access is needed to set NEW.expires_at, so use INVOKER.
CREATE OR REPLACE FUNCTION public.set_expires_at_on_paid()
RETURNS trigger
LANGUAGE plpgsql
SECURITY INVOKER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NEW.status = 'paid' AND NEW.expires_at IS NULL THEN
    NEW.expires_at := now() + (public.get_plan_duration_hours(NEW.plan_name) * interval '1 hour');
  END IF;
  RETURN NEW;
END;
$$;

-- The expiry job remains callable by its owner/pg_cron role, with a pinned path.
CREATE OR REPLACE FUNCTION public.expire_old_orders()
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  expired_count integer;
BEGIN
  UPDATE public.orders
     SET status = 'expired'
   WHERE status = 'paid'
     AND expires_at IS NOT NULL
     AND expires_at < now();

  GET DIAGNOSTICS expired_count = ROW_COUNT;
  IF expired_count > 0 THEN
    RAISE NOTICE 'CorazónCódigo: % orden(es) expiradas procesadas', expired_count;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.expire_old_orders() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.log_order_changes() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.get_plan_duration_hours(text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_expires_at_on_payment() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_expires_at_on_insert() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.set_expires_at_on_paid() FROM PUBLIC, anon, authenticated;

-- Full-row status lookup and legacy counters have been replaced by narrow,
-- capability-scoped tracking/gift RPCs and the public aggregate count.
DROP FUNCTION IF EXISTS public.get_order_status_info(uuid);
DROP FUNCTION IF EXISTS public.get_total_paid_orders();
DROP FUNCTION IF EXISTS public.get_paid_orders_count();

DO $retire_legacy$
BEGIN
  IF to_regprocedure('public.insert_order_safe(text,text,text,numeric,uuid,text,text)') IS NOT NULL THEN
    EXECUTE 'DROP FUNCTION public.insert_order_safe(text,text,text,numeric,uuid,text,text)';
  END IF;
  IF to_regprocedure('public.redeem_promo_code(text,uuid)') IS NOT NULL THEN
    EXECUTE 'DROP FUNCTION public.redeem_promo_code(text,uuid)';
  END IF;
  IF to_regprocedure('public.get_order_by_target_name(text)') IS NOT NULL THEN
    EXECUTE 'DROP FUNCTION public.get_order_by_target_name(text)';
  END IF;

  IF to_regclass('public.affiliate_summary') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON TABLE public.affiliate_summary FROM PUBLIC, anon, authenticated';
  END IF;
  IF to_regclass('public.orders_with_time_left') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON TABLE public.orders_with_time_left FROM PUBLIC, anon, authenticated';
  END IF;
END;
$retire_legacy$;

-- 9) Enforce upload size and MIME allow-list in Storage.
-- The bucket remains public temporarily so existing gifts keep working;
-- move customer photos to a private bucket and signed URLs before launch.
UPDATE storage.buckets
SET file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']
WHERE id = 'user_uploads';

DROP POLICY IF EXISTS "Permitir subida publica a user_uploads" ON storage.objects;
DROP POLICY IF EXISTS "Permitir subida controlada a user_uploads" ON storage.objects;

CREATE POLICY "Permitir subida controlada a user_uploads"
  ON storage.objects FOR INSERT TO anon, authenticated
  WITH CHECK (
    bucket_id = 'user_uploads'
    AND lower(storage.extension(name)) IN ('jpg', 'jpeg', 'png', 'webp', 'gif')
    AND name LIKE 'custom_photo_%'
  );

-- 10) Fail migration if any unexpected anonymous SELECT/ALL policy remains.
DO $policy_check$
DECLARE
  v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'orders',
    'affiliates',
    'referrals',
    'promo_codes',
    'free_tier_ips',
    'newsletter_subscribers',
    'order_events',
    'frontend_errors',
    'audit_log'
  ]
  LOOP
    IF EXISTS (
      SELECT 1
      FROM pg_policies
      WHERE schemaname = 'public'
        AND tablename = v_table
        AND cmd IN ('SELECT', 'ALL')
        AND ('anon' = ANY(roles) OR 'public' = ANY(roles))
    ) THEN
      RAISE EXCEPTION 'Anonymous read policy still exists on %', v_table;
    END IF;
  END LOOP;
END;
$policy_check$;

COMMIT;

-- ADMIN SETUP (run as project owner after creating the auth user):
-- UPDATE auth.users
-- SET raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)
--   || '{"role":"admin"}'::jsonb
-- WHERE email = 'admin@example.com';
-- Then ask that administrator to sign out and sign in again to refresh the JWT.
