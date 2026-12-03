-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 008
-- Security hardening: least privilege, admin role checks,
-- capability-based order tracking, atomic order + promo creation.
--
-- Apply only after reviewing on a staging Supabase project.
-- Before enabling the admin panel, set app_metadata.role = "admin"
-- for each approved administrator from a trusted server/dashboard.
-- Never put the service_role key in the browser.
-- ============================================================

BEGIN;

-- 1) Add an unguessable bearer token for customer order tracking.
ALTER TABLE public.orders
  ADD COLUMN IF NOT EXISTS tracking_token uuid DEFAULT gen_random_uuid();

UPDATE public.orders
SET tracking_token = gen_random_uuid()
WHERE tracking_token IS NULL;

ALTER TABLE public.orders
  ALTER COLUMN tracking_token SET DEFAULT gen_random_uuid(),
  ALTER COLUMN tracking_token SET NOT NULL;

CREATE UNIQUE INDEX IF NOT EXISTS ux_orders_tracking_token
  ON public.orders (tracking_token);

-- 2) Central admin predicate. Only trusted app_metadata is accepted;
-- user_metadata is intentionally not used because users can edit it.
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

-- 3) Remove every pre-existing policy from the sensitive tables.
-- This prevents older permissive policies from continuing to grant access.
DO $$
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
$$;

ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.affiliates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.referrals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.promo_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.free_tier_ips ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.newsletter_subscribers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.frontend_errors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.audit_log ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.templates ENABLE ROW LEVEL SECURITY;

-- Catalog is public; management remains admin-only.
CREATE POLICY templates_public_read
  ON public.templates FOR SELECT TO anon, authenticated
  USING (true);

CREATE POLICY templates_admin_manage
  ON public.templates FOR ALL TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

-- No direct anonymous SELECT/INSERT/UPDATE/DELETE on orders.
-- Public order creation and tracking are handled only through RPCs below.
CREATE POLICY orders_admin_manage
  ON public.orders FOR ALL TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

-- Affiliates and referrals contain financial/account information.
-- Anonymous browser access is disabled until these features are migrated
-- to narrow, token-scoped RPCs in a follow-up phase.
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

-- 4) Atomic, server-priced order creation. The browser can never choose
-- the resulting price/status. A promotional code is reserved and consumed
-- in the same transaction as the order.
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
SET search_path = public, pg_temp
AS $$
DECLARE
  v_price numeric(10,2);
  v_price_label text;
  v_status text := 'pending';
  v_promo public.promo_codes%ROWTYPE;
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
     OR p_template_slug !~ '^[a-z0-9_-]+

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

  IF coalesce(p_dynamic_texts, '{}'::jsonb) ? 'flImg' THEN
    IF length(coalesce(p_dynamic_texts ->> 'flImg', '')) > 2048
       OR coalesce(p_dynamic_texts ->> 'flImg', '') !~* '^https://'
    THEN
      RAISE EXCEPTION 'La fotografía debe usar una URL HTTPS válida';
    END IF;
  END IF;

  IF coalesce(cardinality(p_photo_urls), 0) > 10 THEN
    RAISE EXCEPTION 'Demasiadas fotografías';
  END IF;

  FOREACH v_photo_url IN ARRAY coalesce(p_photo_urls, ARRAY[]::text[])
  LOOP
    IF length(v_photo_url) > 2048 OR v_photo_url !~* '^https://'
    THEN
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

  -- A promotional code is checked again under row lock at the moment of
  -- purchase; client-side validation alone is never trusted.
  IF v_price = 0.00 THEN
    v_status := 'paid';
  END IF;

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
    created_at
  ) VALUES (
    trim(p_customer_name),
    trim(p_target_name),
    trim(p_plan_name),
    v_price,
    p_template_id,
    trim(p_template_name),
    nullif(trim(coalesce(p_custom_date, '')), ''),
    nullif(trim(coalesce(p_custom_message, '')), ''),
    coalesce(p_photo_urls, ARRAY[]::text[]),
    nullif(trim(coalesce(p_music_url, '')), ''),
    coalesce(p_music_start, 0),
    coalesce(p_music_duration, 30),
    coalesce(p_dynamic_texts, '{}'::jsonb),
    v_status,
    now()
  )
  RETURNING * INTO v_order;

  IF v_status = 'paid' THEN
    UPDATE public.promo_codes
       SET is_used = true,
           used_by = v_order.id
     WHERE code = v_promo.code;
  END IF;

  RETURN jsonb_build_object(
    'id', v_order.id,
    'tracking_token', v_order.tracking_token,
    'customer_name', v_order.customer_name,
    'target_name', v_order.target_name,
    'plan_name', v_order.plan_name,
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

-- 5) Narrow public promo validation. It returns only the submitted code's
-- eligibility, never a list of codes or the used_by order identifier.
CREATE OR REPLACE FUNCTION public.validate_promo_code(
  p_code text,
  p_template_slug text,
  p_plan_name text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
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
    RETURN jsonb_build_object(
      'valid', false,
      'message', 'Código válido para otra plantilla'
    );
  END IF;

  IF v_promo.plan_name IS NOT NULL THEN
    v_price_label := substring(coalesce(p_plan_name, '') from '\$([0-9]+(\.[0-9]{1,2})?)');
    IF (lower(v_promo.plan_name) = 'basico' AND v_price_label <> '1.50')
       OR (lower(v_promo.plan_name) = 'personalizado' AND v_price_label NOT IN ('3', '3.00'))
       OR (lower(v_promo.plan_name) = 'ultra' AND v_price_label <> '4.50')
       OR lower(v_promo.plan_name) NOT IN ('basico', 'personalizado', 'ultra') THEN
      RETURN jsonb_build_object(
        'valid', false,
        'message', 'El código no corresponde al plan seleccionado'
      );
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

-- 6) Replace broad order lookup RPCs with exact-token, column-limited lookup.
DROP FUNCTION IF EXISTS public.search_order_by_id(text);
DROP FUNCTION IF EXISTS public.get_order_safe(text);
DROP FUNCTION IF EXISTS public.get_order_by_id(uuid);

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
  ultra_benefit text
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public, pg_temp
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
    CASE WHEN o.status = 'paid' THEN o.dynamic_texts ->> 'ultra_benefit' ELSE NULL END
  FROM public.orders AS o
  WHERE o.tracking_token::text = lower(trim(coalesce(p_tracking_token, '')))
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.search_order_by_id(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_order_by_id(text) TO anon, authenticated;

-- Old ID-based status RPC exposed whole-order data through SECURITY DEFINER.
-- It is intentionally not callable by browser roles after this migration.
DO $hardening$
BEGIN
  IF to_regprocedure('public.get_order_status_info(uuid)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.get_order_status_info(uuid) FROM PUBLIC, anon, authenticated';
  END IF;
  IF to_regprocedure('public.insert_order_safe(text,text,text,numeric,uuid,text,text)') IS NOT NULL THEN
    EXECUTE 'DROP FUNCTION public.insert_order_safe(text,text,text,numeric,uuid,text,text)';
  END IF;
  IF to_regprocedure('public.redeem_promo_code(text,uuid)') IS NOT NULL THEN
    EXECUTE 'DROP FUNCTION public.redeem_promo_code(text,uuid)';
  END IF;
  IF to_regprocedure('public.expire_old_orders()') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.expire_old_orders() FROM PUBLIC, anon, authenticated';
  END IF;

  -- Legacy views may bypass table RLS; no browser module uses these views.
  IF to_regclass('public.affiliate_summary') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON TABLE public.affiliate_summary FROM PUBLIC, anon, authenticated';
  END IF;
  IF to_regclass('public.orders_with_time_left') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON TABLE public.orders_with_time_left FROM PUBLIC, anon, authenticated';
  END IF;
END;
$hardening$;

-- 7) Enforce upload size and MIME allow-list at Storage, not only in JS.
-- user_uploads remains public for compatibility with existing gift pages;
-- migrate to private objects + signed URLs before storing sensitive photos.
UPDATE storage.buckets
SET file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']
WHERE id = 'user_uploads';

DROP POLICY IF EXISTS "Permitir subida publica a user_uploads" ON storage.objects;
CREATE POLICY "Permitir subida controlada a user_uploads"
  ON storage.objects FOR INSERT TO anon, authenticated
  WITH CHECK (
    bucket_id = 'user_uploads'
    AND lower(storage.extension(name)) IN ('jpg', 'jpeg', 'png', 'webp', 'gif')
    AND name LIKE 'custom_photo_%'
  );

-- 8) Final policy sanity checks. These raise an error if an unexpected
-- anonymous table-read policy remains on the sensitive relations.
DO $$
DECLARE
  v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'orders', 'affiliates', 'referrals', 'promo_codes', 'free_tier_ips',
    'order_events', 'frontend_errors'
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
$$;

COMMIT;

-- ADMIN SETUP (run as project owner after creating the auth user):
-- UPDATE auth.users
-- SET raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)
--   || '{"role":"admin"}'::jsonb
-- WHERE email = 'admin@example.com';
-- Then ask that administrator to sign out and sign in again to refresh the JWT.
 THEN
    RAISE EXCEPTION 'Plantilla inválida';
  END IF;

  -- Whitelist the current checkout plan labels. The browser cannot inject
  -- arbitrary markup or a fabricated plan label into admin/email views.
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

  -- Price is determined on the server from the approved plan label.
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

  IF coalesce(p_dynamic_texts, '{}'::jsonb) ? 'flImg' THEN
    IF length(coalesce(p_dynamic_texts ->> 'flImg', '')) > 2048
       OR coalesce(p_dynamic_texts ->> 'flImg', '') !~* '^https://'
    THEN
      RAISE EXCEPTION 'La fotografía debe usar una URL HTTPS válida';
    END IF;
  END IF;

  IF coalesce(cardinality(p_photo_urls), 0) > 10 THEN
    RAISE EXCEPTION 'Demasiadas fotografías';
  END IF;

  FOREACH v_photo_url IN ARRAY coalesce(p_photo_urls, ARRAY[]::text[])
  LOOP
    IF length(v_photo_url) > 2048 OR v_photo_url !~* '^https://'
    THEN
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

  -- A promotional code is checked again under row lock at the moment of
  -- purchase; client-side validation alone is never trusted.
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
    created_at
  ) VALUES (
    trim(p_customer_name),
    trim(p_target_name),
    trim(p_plan_name),
    v_price,
    p_template_id,
    trim(p_template_name),
    nullif(trim(coalesce(p_custom_date, '')), ''),
    nullif(trim(coalesce(p_custom_message, '')), ''),
    coalesce(p_photo_urls, ARRAY[]::text[]),
    nullif(trim(coalesce(p_music_url, '')), ''),
    coalesce(p_music_start, 0),
    coalesce(p_music_duration, 30),
    coalesce(p_dynamic_texts, '{}'::jsonb),
    v_status,
    now()
  )
  RETURNING * INTO v_order;

  IF v_status = 'paid' THEN
    UPDATE public.promo_codes
       SET is_used = true,
           used_by = v_order.id
     WHERE code = v_promo.code;
  END IF;

  RETURN jsonb_build_object(
    'id', v_order.id,
    'tracking_token', v_order.tracking_token,
    'customer_name', v_order.customer_name,
    'target_name', v_order.target_name,
    'plan_name', v_order.plan_name,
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

-- 5) Narrow public promo validation. It returns only the submitted code's
-- eligibility, never a list of codes or the used_by order identifier.
CREATE OR REPLACE FUNCTION public.validate_promo_code(
  p_code text,
  p_template_slug text,
  p_plan_name text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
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
    RETURN jsonb_build_object(
      'valid', false,
      'message', 'Código válido para otra plantilla'
    );
  END IF;

  IF v_promo.plan_name IS NOT NULL THEN
    v_price_label := substring(coalesce(p_plan_name, '') from '\$([0-9]+(\.[0-9]{1,2})?)');
    IF (lower(v_promo.plan_name) = 'basico' AND v_price_label <> '1.50')
       OR (lower(v_promo.plan_name) = 'personalizado' AND v_price_label NOT IN ('3', '3.00'))
       OR (lower(v_promo.plan_name) = 'ultra' AND v_price_label <> '4.50')
       OR lower(v_promo.plan_name) NOT IN ('basico', 'personalizado', 'ultra') THEN
      RETURN jsonb_build_object(
        'valid', false,
        'message', 'El código no corresponde al plan seleccionado'
      );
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

-- 6) Replace broad order lookup RPCs with exact-token, column-limited lookup.
DROP FUNCTION IF EXISTS public.search_order_by_id(text);
DROP FUNCTION IF EXISTS public.get_order_safe(text);
DROP FUNCTION IF EXISTS public.get_order_by_id(uuid);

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
  ultra_benefit text
)
LANGUAGE sql
SECURITY DEFINER
SET search_path = public, pg_temp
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
    CASE WHEN o.status = 'paid' THEN o.dynamic_texts ->> 'ultra_benefit' ELSE NULL END
  FROM public.orders AS o
  WHERE o.tracking_token::text = lower(trim(coalesce(p_tracking_token, '')))
  LIMIT 1;
$$;

REVOKE ALL ON FUNCTION public.search_order_by_id(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.search_order_by_id(text) TO anon, authenticated;

-- Old ID-based status RPC exposed whole-order data through SECURITY DEFINER.
-- It is intentionally not callable by browser roles after this migration.
DO $hardening$
BEGIN
  IF to_regprocedure('public.get_order_status_info(uuid)') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.get_order_status_info(uuid) FROM PUBLIC, anon, authenticated';
  END IF;
  IF to_regprocedure('public.insert_order_safe(text,text,text,numeric,uuid,text,text)') IS NOT NULL THEN
    EXECUTE 'DROP FUNCTION public.insert_order_safe(text,text,text,numeric,uuid,text,text)';
  END IF;
  IF to_regprocedure('public.redeem_promo_code(text,uuid)') IS NOT NULL THEN
    EXECUTE 'DROP FUNCTION public.redeem_promo_code(text,uuid)';
  END IF;
  IF to_regprocedure('public.expire_old_orders()') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON FUNCTION public.expire_old_orders() FROM PUBLIC, anon, authenticated';
  END IF;

  -- Legacy views may bypass table RLS; no browser module uses these views.
  IF to_regclass('public.affiliate_summary') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON TABLE public.affiliate_summary FROM PUBLIC, anon, authenticated';
  END IF;
  IF to_regclass('public.orders_with_time_left') IS NOT NULL THEN
    EXECUTE 'REVOKE ALL ON TABLE public.orders_with_time_left FROM PUBLIC, anon, authenticated';
  END IF;
END;
$hardening$;

-- 7) Enforce upload size and MIME allow-list at Storage, not only in JS.
-- user_uploads remains public for compatibility with existing gift pages;
-- migrate to private objects + signed URLs before storing sensitive photos.
UPDATE storage.buckets
SET file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']
WHERE id = 'user_uploads';

DROP POLICY IF EXISTS "Permitir subida publica a user_uploads" ON storage.objects;
CREATE POLICY "Permitir subida controlada a user_uploads"
  ON storage.objects FOR INSERT TO anon, authenticated
  WITH CHECK (
    bucket_id = 'user_uploads'
    AND lower(storage.extension(name)) IN ('jpg', 'jpeg', 'png', 'webp', 'gif')
    AND name LIKE 'custom_photo_%'
  );

-- 8) Final policy sanity checks. These raise an error if an unexpected
-- anonymous table-read policy remains on the sensitive relations.
DO $$
DECLARE
  v_table text;
BEGIN
  FOREACH v_table IN ARRAY ARRAY[
    'orders', 'affiliates', 'referrals', 'promo_codes', 'free_tier_ips',
    'order_events', 'frontend_errors'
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
$$;

COMMIT;

-- ADMIN SETUP (run as project owner after creating the auth user):
-- UPDATE auth.users
-- SET raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)
--   || '{"role":"admin"}'::jsonb
-- WHERE email = 'admin@example.com';
-- Then ask that administrator to sign out and sign in again to refresh the JWT.
