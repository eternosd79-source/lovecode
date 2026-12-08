-- ============================================================
-- CORAZÓNCÓDIGO — SUPABASE BOOTSTRAP SCHEMA v4.1
-- IMPORTANTE: ejecutar el archivo COMPLETO. Al final se aplican las migraciones de seguridad y mantenimiento 008–015.
-- NUEVAS TABLAS: templates, orders, affiliates, referrals, newsletter_subscribers
-- Required by legacy UUID defaults in the base schema.
CREATE EXTENSION IF NOT EXISTS "uuid-ossp";
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- Ejecutar en Supabase > SQL Editor
-- ============================================================

-- ============================================================
-- TABLA: templates (catálogo de experiencias base)
-- ============================================================
CREATE TABLE IF NOT EXISTS templates (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    slug        TEXT UNIQUE NOT NULL,
    name        TEXT NOT NULL,
    created_at  TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- ============================================================
-- TABLA: orders (Ventas y Personalización)
-- ============================================================
CREATE TABLE IF NOT EXISTS orders (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    customer_name   TEXT,
    target_name     TEXT,
    plan_name       TEXT,
    price           DECIMAL DEFAULT 0.00,
    template_id     UUID REFERENCES templates(id) ON DELETE SET NULL,
    template_name   TEXT,
    custom_date     TEXT,
    custom_message  TEXT,
    photo_urls      TEXT[],
    music_url       TEXT,
    music_start     INTEGER DEFAULT 0,
    music_duration  INTEGER DEFAULT 30,
    dynamic_texts   JSONB,
    status          TEXT DEFAULT 'pending', -- 'pending', 'paid', 'cancelled'
    final_link      TEXT,    -- Link de la experiencia ya personalizada
    zip_url         TEXT,    -- URL del zip para el plan $7 (código fuente)
    music_slice     JSONB,   -- { start: X, duration: Y } formato alternativo
    created_at      TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- Agregar columnas si ya existe la tabla (re-ejecutable sin errores)
ALTER TABLE orders ADD COLUMN IF NOT EXISTS final_link   TEXT;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS zip_url      TEXT;
ALTER TABLE orders ADD COLUMN IF NOT EXISTS music_slice  JSONB;

-- ============================================================
-- TABLA: affiliates (miembros de la Membresía Hub)
-- ============================================================
CREATE TABLE IF NOT EXISTS affiliates (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id        UUID REFERENCES orders(id) ON DELETE SET NULL,
    ref_code        TEXT UNIQUE NOT NULL,
    customer_name   TEXT,
    total_referrals INTEGER DEFAULT 0,
    total_earned    DECIMAL DEFAULT 0.00,
    status          TEXT DEFAULT 'active',  -- 'active', 'suspended'
    created_at      TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- ============================================================
-- TABLA: referrals (ventas generadas por afiliados)
-- ============================================================
CREATE TABLE IF NOT EXISTS referrals (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    affiliate_id    UUID REFERENCES affiliates(id) ON DELETE CASCADE,
    order_id        UUID REFERENCES orders(id) ON DELETE SET NULL,
    ref_code        TEXT NOT NULL,
    commission_usd  DECIMAL DEFAULT 0.00,
    status          TEXT DEFAULT 'pending',  -- 'pending', 'paid', 'cancelled'
    created_at      TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

-- ============================================================
-- TABLA: newsletter_subscribers (suscriptores del footer)
-- ============================================================
CREATE TABLE IF NOT EXISTS newsletter_subscribers (
    id              UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    email           TEXT UNIQUE NOT NULL,
    subscribed_at   TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
    active          BOOLEAN DEFAULT true
);

-- ============================================================
-- RLS — ROW LEVEL SECURITY
-- ============================================================

ALTER TABLE templates              ENABLE ROW LEVEL SECURITY;
ALTER TABLE orders                 ENABLE ROW LEVEL SECURITY;
ALTER TABLE affiliates             ENABLE ROW LEVEL SECURITY;
ALTER TABLE referrals              ENABLE ROW LEVEL SECURITY;
ALTER TABLE newsletter_subscribers ENABLE ROW LEVEL SECURITY;

-- templates: cualquiera puede leer (para cargar el catálogo), solo admin edita
DROP POLICY IF EXISTS "templates_select_public" ON templates;
CREATE POLICY "templates_select_public" ON templates FOR SELECT TO anon USING (true);

-- orders: cualquiera puede insertar (comprar), pero solo leen mediante RPC para evitar extracción masiva
DROP POLICY IF EXISTS "orders_insert_public" ON orders;
CREATE POLICY "orders_insert_public" ON orders FOR INSERT TO anon WITH CHECK (true);
DROP POLICY IF EXISTS "orders_select_admin" ON orders;
CREATE POLICY "orders_select_admin" ON orders FOR SELECT TO authenticated USING (true);

-- Función segura para obtener una orden por ID sin exponer toda la tabla
CREATE OR REPLACE FUNCTION get_order_by_id(p_id UUID)
RETURNS SETOF orders
LANGUAGE sql
SECURITY DEFINER
AS $$
    SELECT * FROM orders WHERE id = p_id;
$$;

-- Compatibilidad con frontends existentes que llaman get_order_safe
CREATE OR REPLACE FUNCTION get_order_safe(p_id TEXT)
RETURNS SETOF orders
LANGUAGE sql
SECURITY DEFINER
AS $$
    SELECT *
    FROM orders
    WHERE id::text = trim(p_id)
    LIMIT 1;
$$;

-- Función segura para obtener el contador de órdenes pagadas sin exponer datos
CREATE OR REPLACE FUNCTION get_total_paid_orders()
RETURNS INTEGER
LANGUAGE sql
SECURITY DEFINER
AS $$
    SELECT count(*)::integer FROM orders WHERE status = 'paid';
$$;

-- Función para buscar órdenes por el ID corto o largo ignorando mayúsculas y el '#' (usado por tracking.js)
CREATE OR REPLACE FUNCTION search_order_by_id(search_term TEXT)
RETURNS SETOF orders AS $$
BEGIN
    -- Limpiar el término de búsqueda quitando '#' y espacios, pasándolo a minúsculas
    search_term := lower(trim(both ' ' from replace(search_term, '#', '')));
    IF char_length(search_term) < 6 THEN
        RETURN;
    END IF;
    
    RETURN QUERY
    SELECT * FROM orders
    WHERE id::text ILIKE search_term || '%'
    LIMIT 1;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

GRANT EXECUTE ON FUNCTION search_order_by_id(TEXT) TO anon;
GRANT EXECUTE ON FUNCTION search_order_by_id(TEXT) TO authenticated;
GRANT EXECUTE ON FUNCTION get_order_safe(TEXT) TO anon;
GRANT EXECUTE ON FUNCTION get_order_safe(TEXT) TO authenticated;
-- affiliates: solo admin puede leer/modificar
DROP POLICY IF EXISTS "affiliates_select_admin" ON affiliates;
CREATE POLICY "affiliates_select_admin" ON affiliates FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "affiliates_insert_public" ON affiliates;
CREATE POLICY "affiliates_insert_public" ON affiliates FOR INSERT TO anon WITH CHECK (true);

DROP POLICY IF EXISTS "affiliates_update_admin" ON affiliates;
CREATE POLICY "affiliates_update_admin" ON affiliates FOR UPDATE TO authenticated USING (true);

-- referrals: solo admin puede leer/modificar
DROP POLICY IF EXISTS "referrals_select_admin" ON referrals;
CREATE POLICY "referrals_select_admin" ON referrals FOR SELECT TO authenticated USING (true);

DROP POLICY IF EXISTS "referrals_insert_public" ON referrals;
CREATE POLICY "referrals_insert_public" ON referrals FOR INSERT TO anon WITH CHECK (true);

DROP POLICY IF EXISTS "referrals_update_admin" ON referrals;
CREATE POLICY "referrals_update_admin" ON referrals FOR UPDATE TO authenticated USING (true);

-- ⚠️ Para que el anon pueda ver su propio dash de afiliado:
-- Se necesita la función renderAffiliateDashboard que hace query
-- desde el cliente. Por eso también habilitamos SELECT anon aquí:
DROP POLICY IF EXISTS "affiliates_select_by_order" ON affiliates;
CREATE POLICY "affiliates_select_by_order" ON affiliates FOR SELECT TO anon
USING (true);  -- En producción avanzada: filtrar por JWT o por token en header

DROP POLICY IF EXISTS "referrals_select_by_affiliate" ON referrals;
CREATE POLICY "referrals_select_by_affiliate" ON referrals FOR SELECT TO anon
USING (true);

-- newsletter: cualquiera puede suscribirse, solo admin lee
DROP POLICY IF EXISTS "newsletter_insert_public" ON newsletter_subscribers;
CREATE POLICY "newsletter_insert_public" ON newsletter_subscribers FOR INSERT TO anon WITH CHECK (true);

DROP POLICY IF EXISTS "newsletter_select_admin" ON newsletter_subscribers;
CREATE POLICY "newsletter_select_admin" ON newsletter_subscribers FOR SELECT TO authenticated USING (true);

-- ============================================================
-- ÍNDICES para performance
-- ============================================================
CREATE INDEX IF NOT EXISTS idx_affiliates_ref_code  ON affiliates(ref_code);
CREATE INDEX IF NOT EXISTS idx_affiliates_order_id  ON affiliates(order_id);
CREATE INDEX IF NOT EXISTS idx_referrals_affiliate  ON referrals(affiliate_id);
CREATE INDEX IF NOT EXISTS idx_referrals_ref_code   ON referrals(ref_code);
CREATE INDEX IF NOT EXISTS idx_orders_status         ON orders(status);
CREATE INDEX IF NOT EXISTS idx_orders_created_at     ON orders(created_at);

-- ============================================================
-- FUNCIÓN: get_paid_orders_count (para el stats counter)
-- ============================================================
CREATE OR REPLACE FUNCTION get_paid_orders_count()
RETURNS INTEGER AS $$
    SELECT COUNT(*)::INTEGER FROM orders WHERE status = 'paid';
$$ LANGUAGE sql SECURITY DEFINER;

-- ============================================================
-- VISTA: affiliate_summary (para el panel admin)
-- ============================================================
CREATE OR REPLACE VIEW affiliate_summary AS
SELECT
    a.id,
    a.ref_code,
    a.customer_name,
    a.total_referrals,
    a.total_earned,
    a.status,
    a.created_at,
    COUNT(r.id) AS confirmed_referrals,
    COALESCE(SUM(CASE WHEN r.status = 'pending' THEN r.commission_usd ELSE 0 END), 0) AS pending_payout,
    COALESCE(SUM(CASE WHEN r.status = 'paid'    THEN r.commission_usd ELSE 0 END), 0) AS paid_payout
FROM affiliates a
LEFT JOIN referrals r ON r.affiliate_id = a.id
GROUP BY a.id;

-- ============================================================
-- TABLA: free_tier_ips (Control de abusos del plan gratuito)
-- ============================================================
CREATE TABLE IF NOT EXISTS free_tier_ips (
    id          UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    ip_address  TEXT UNIQUE NOT NULL,
    created_at  TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

ALTER TABLE free_tier_ips ENABLE ROW LEVEL SECURITY;
-- Permitir inserción anónima para registrar la IP
DROP POLICY IF EXISTS "free_tier_ips_insert" ON free_tier_ips;
CREATE POLICY "free_tier_ips_insert" ON free_tier_ips FOR INSERT TO anon WITH CHECK (true);
-- Permitir lectura anónima para que puedan verificar si su IP ya existe
DROP POLICY IF EXISTS "free_tier_ips_select" ON free_tier_ips;
CREATE POLICY "free_tier_ips_select" ON free_tier_ips FOR SELECT TO anon USING (true);

-- ============================================================
-- TABLA: promo_codes (Códigos Promocionales Físicos/Digitales)
-- ============================================================
CREATE TABLE IF NOT EXISTS promo_codes (
    code        TEXT PRIMARY KEY,
    origin      TEXT NOT NULL DEFAULT 'admin', -- 'dennis', 'delifrozen', etc.
    template_id TEXT, -- ID de la plantilla para la que es válido (opcional o obligatorio según el admin)
    plan_name   TEXT, -- Plan asignado (Básico, Personalizado, Ultra)
    is_used     BOOLEAN DEFAULT false,
    used_by     UUID REFERENCES orders(id),
    created_at  TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

ALTER TABLE promo_codes ENABLE ROW LEVEL SECURITY;
-- Cualquiera puede leer códigos para verificar si existen y no han sido usados
DROP POLICY IF EXISTS "promo_codes_select" ON promo_codes;
CREATE POLICY "promo_codes_select" ON promo_codes FOR SELECT TO anon USING (true);
DROP POLICY IF EXISTS "promo_codes_select_auth" ON promo_codes;
CREATE POLICY "promo_codes_select_auth" ON promo_codes FOR SELECT TO authenticated USING (true);
-- Cualquiera puede usar un código (marcarlo como usado) al crear una orden
DROP POLICY IF EXISTS "promo_codes_update_anon" ON promo_codes;
CREATE POLICY "promo_codes_update_anon" ON promo_codes
FOR UPDATE TO anon
USING (is_used = false)
WITH CHECK (is_used = true);
-- Solo admin puede insertar
DROP POLICY IF EXISTS "promo_codes_insert" ON promo_codes;
CREATE POLICY "promo_codes_insert" ON promo_codes FOR INSERT TO authenticated WITH CHECK (true);
DROP POLICY IF EXISTS "promo_codes_update" ON promo_codes;
CREATE POLICY "promo_codes_update" ON promo_codes FOR UPDATE TO authenticated USING (true);


-- ============================================================
-- STORAGE: Bucket de Fotos para el "Asistente Mágico"
-- ============================================================
-- Insertar registro del bucket "user_uploads", configurado para ser "público" 
-- de manera que cualquiera pueda subir archivos (para los usuarios adultos que compran).
INSERT INTO storage.buckets (id, name, public) 
VALUES ('user_uploads', 'user_uploads', true)
ON CONFLICT (id) DO NOTHING;

-- Política para permitir que usuarios anónimos (visitantes web) suban archivos (Imágenes).
DROP POLICY IF EXISTS "Permitir subida publica a user_uploads" ON storage.objects;
CREATE POLICY "Permitir subida publica a user_uploads" ON storage.objects FOR INSERT 
TO public 
WITH CHECK (
    bucket_id = 'user_uploads'
    AND (
        lower(storage.extension(name)) IN ('jpg', 'jpeg', 'png', 'webp', 'gif')
    )
);

-- Política para que cualquiera pueda leer/ver esas imágenes (para cargarlas en el frontend).
DROP POLICY IF EXISTS "Permitir lectura publica a user_uploads" ON storage.objects;
CREATE POLICY "Permitir lectura publica a user_uploads" ON storage.objects FOR SELECT 
TO public 
USING ( bucket_id = 'user_uploads' );

-- ============================================================
-- TABLA: order_events (auditoría operativa de órdenes)
-- ============================================================
CREATE TABLE IF NOT EXISTS order_events (
    id            UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    order_id      UUID REFERENCES orders(id) ON DELETE CASCADE,
    event_type    TEXT NOT NULL,
    event_payload JSONB DEFAULT '{}'::jsonb,
    created_at    TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

ALTER TABLE order_events ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "order_events_insert_public" ON order_events;
CREATE POLICY "order_events_insert_public" ON order_events FOR INSERT TO anon WITH CHECK (true);
DROP POLICY IF EXISTS "order_events_select_admin" ON order_events;
CREATE POLICY "order_events_select_admin" ON order_events FOR SELECT TO authenticated USING (true);

CREATE INDEX IF NOT EXISTS idx_order_events_order_id ON order_events(order_id);
CREATE INDEX IF NOT EXISTS idx_order_events_created_at ON order_events(created_at DESC);

-- ============================================================
-- TABLA: frontend_errors (telemetría de errores cliente)
-- ============================================================
CREATE TABLE IF NOT EXISTS frontend_errors (
    id         UUID PRIMARY KEY DEFAULT uuid_generate_v4(),
    error_type TEXT NOT NULL,
    message    TEXT NOT NULL,
    context    JSONB DEFAULT '{}'::jsonb,
    page_url   TEXT,
    created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW()
);

ALTER TABLE frontend_errors ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "frontend_errors_insert_public" ON frontend_errors;
CREATE POLICY "frontend_errors_insert_public" ON frontend_errors FOR INSERT TO anon WITH CHECK (true);
DROP POLICY IF EXISTS "frontend_errors_select_admin" ON frontend_errors;
CREATE POLICY "frontend_errors_select_admin" ON frontend_errors FOR SELECT TO authenticated USING (true);

CREATE INDEX IF NOT EXISTS idx_frontend_errors_created_at ON frontend_errors(created_at DESC);

-- ============================================================
-- FUNCIÓN SEGURA: canje de código promo (atómica)
-- ============================================================
CREATE OR REPLACE FUNCTION redeem_promo_code(p_code TEXT, p_order_id UUID)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
    v_updated INTEGER;
BEGIN
    UPDATE promo_codes
    SET is_used = true, used_by = p_order_id
    WHERE code = upper(trim(p_code)) AND is_used = false;

    GET DIAGNOSTICS v_updated = ROW_COUNT;
    RETURN v_updated = 1;
END;
$$;

GRANT EXECUTE ON FUNCTION redeem_promo_code(TEXT, UUID) TO anon;
GRANT EXECUTE ON FUNCTION redeem_promo_code(TEXT, UUID) TO authenticated;

-- ============================================================
-- CICLO DE VIDA DE ÓRDENES AUTOMÁTICO (CRON JOBS & TRIGGERS)
-- ============================================================

-- 1. Agregar columna expires_at
ALTER TABLE orders ADD COLUMN IF NOT EXISTS expires_at TIMESTAMP WITH TIME ZONE;

-- 2. Función que calcula el expires_at dependiendo del plan cuando cambia a 'paid'
CREATE OR REPLACE FUNCTION set_expires_at_on_paid()
RETURNS TRIGGER AS $$
BEGIN
    -- Solo actuar si el estado cambia a 'paid' y expires_at está vacío
    IF NEW.status = 'paid' AND (OLD.status IS DISTINCT FROM 'paid' OR NEW.expires_at IS NULL) THEN
        IF NEW.expires_at IS NULL THEN
            IF NEW.plan_name ILIKE '%Gratis%' OR NEW.plan_name ILIKE '%Demo%' OR NEW.plan_name ILIKE '%$0%' THEN
                NEW.expires_at = NOW() + INTERVAL '24 hours';
            ELSIF NEW.plan_name ILIKE '%Básico%' OR NEW.plan_name ILIKE '%$1.50%' THEN
                NEW.expires_at = NOW() + INTERVAL '14 days';
            ELSIF NEW.plan_name ILIKE '%Ultra%' OR NEW.plan_name ILIKE '%$4.50%' THEN
                NEW.expires_at = NOW() + INTERVAL '6 months';
            ELSE
                NEW.expires_at = NOW() + INTERVAL '75 days'; -- Plan Personalizado
            END IF;
        END IF;
    END IF;
    RETURN NEW;
END;
$$ LANGUAGE plpgsql SECURITY DEFINER;

-- 3. Trigger para asociar la función a la tabla orders
DROP TRIGGER IF EXISTS trg_set_expires_at ON orders;
CREATE TRIGGER trg_set_expires_at
BEFORE UPDATE ON orders
FOR EACH ROW
EXECUTE FUNCTION set_expires_at_on_paid();

-- 4. Expirador Automático (Ejecutar diariamente a medianoche)
-- Requiere la extensión pg_cron instalada en Supabase (Extensions -> pg_cron)
CREATE EXTENSION IF NOT EXISTS pg_cron;

-- Eliminar job anterior si existe para evitar duplicados (manejando el error si no existe)
DO $$
BEGIN
  PERFORM cron.unschedule('expire_old_orders');
EXCEPTION WHEN OTHERS THEN
  -- Ignorar error si el trabajo no existía
END $$;

-- Crear trabajo programado para poner status = 'expired' si ya pasó expires_at
SELECT cron.schedule(
    'expire_old_orders',
    '0 0 * * *', -- Cada medianoche
    $$
        UPDATE orders 
        SET status = 'expired' 
        WHERE status = 'paid' 
          AND expires_at IS NOT NULL 
          AND expires_at < NOW();
    $$
);


-- ============================================================
-- AUDITORÍA DE CAMBIOS (requerida por el endurecimiento 008)
-- ============================================================
CREATE TABLE IF NOT EXISTS public.audit_log (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    action TEXT NOT NULL,
    table_name TEXT NOT NULL,
    record_id UUID,
    old_values JSONB,
    new_values JSONB,
    user_id TEXT,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE OR REPLACE FUNCTION public.log_order_changes()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
    INSERT INTO public.audit_log (
        action, table_name, record_id, old_values, new_values, user_id
    ) VALUES (
        TG_OP,
        'orders',
        COALESCE(NEW.id, OLD.id),
        CASE WHEN TG_OP IN ('UPDATE', 'DELETE') THEN to_jsonb(OLD) ELSE NULL END,
        CASE WHEN TG_OP IN ('INSERT', 'UPDATE') THEN to_jsonb(NEW) ELSE NULL END,
        auth.uid()::text
    );
    RETURN COALESCE(NEW, OLD);
END;
$$;

DROP TRIGGER IF EXISTS orders_audit_trigger ON public.orders;
CREATE TRIGGER orders_audit_trigger
    AFTER INSERT OR UPDATE OR DELETE ON public.orders
    FOR EACH ROW
    EXECUTE FUNCTION public.log_order_changes();


-- ============================================================
-- ENDURECIMIENTO OBLIGATORIO: mismas políticas y RPCs que migration 008
-- No detener la instalación antes de este bloque.
-- ============================================================

-- ============================================================
-- ============================================================
-- ============================================================
-- ============================================================
-- ============================================================
-- ============================================================
-- ============================================================

-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 008
-- Least-privilege RLS, secure order creation, private tracking,
-- and a separate shareable gift token.
--
-- Apply on a staging Supabase project first. Requires the core public
-- tables (orders, templates, promo_codes, affiliates, referrals, free_tier_ips,
-- newsletter_subscribers, order_events, frontend_errors), Supabase Auth and
-- Storage schemas, and the order-expiry columns used by the current app.
-- Do not infer compatibility from migration history alone; inspect the live
-- schema and follow SUPABASE_RECOVERY.md before deployment.
-- Never put the service_role key in the browser.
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
  key_hash text NOT NULL CHECK (key_hash ~ '^[0-9a-f]{64}$'),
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
  v_rate_allowed boolean;
BEGIN
  SELECT allowed INTO v_rate_allowed
    FROM public.consume_public_rpc_rate_limit('create-order', 5, 60);

  IF v_rate_allowed IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'RATE_LIMITED: demasiados pedidos; espera un minuto y vuelve a intentarlo';
  END IF;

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
          '^storage://gift_photos_private/gift_photo_[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.(jpg|jpeg|png|webp|gif)$'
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
  v_rate_allowed boolean;
BEGIN
  SELECT allowed INTO v_rate_allowed
    FROM public.consume_public_rpc_rate_limit('validate-promo-code', 20, 60);

  IF v_rate_allowed IS DISTINCT FROM true THEN
    RETURN jsonb_build_object(
      'valid', false,
      'message', 'Demasiados intentos de validación. Espera un minuto y vuelve a intentarlo'
    );
  END IF;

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
    -- Views must enforce the querying role's table privileges and RLS.
    EXECUTE 'ALTER VIEW public.affiliate_summary SET (security_invoker = true)';
    EXECUTE 'REVOKE ALL ON TABLE public.affiliate_summary FROM PUBLIC, anon, authenticated';
  END IF;
  IF to_regclass('public.orders_with_time_left') IS NOT NULL THEN
    EXECUTE 'ALTER VIEW public.orders_with_time_left SET (security_invoker = true)';
    EXECUTE 'REVOKE ALL ON TABLE public.orders_with_time_left FROM PUBLIC, anon, authenticated';
  END IF;
END;
$retire_legacy$;

-- 9) Data-integrity constraints and indexes that were missing from the
-- live migration history. NOT VALID avoids an eager scan at ADD time;
-- validation below confirms all existing records comply before COMMIT.
DO $integrity_constraints$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname = 'check_price_range'
  ) THEN
    ALTER TABLE public.orders
      ADD CONSTRAINT check_price_range
      CHECK (price >= 0 AND price <= 9999) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname = 'check_customer_name_length'
  ) THEN
    ALTER TABLE public.orders
      ADD CONSTRAINT check_customer_name_length
      CHECK (length(customer_name) > 0 AND length(customer_name) <= 200) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.orders'::regclass
      AND conname = 'check_target_name_length'
  ) THEN
    ALTER TABLE public.orders
      ADD CONSTRAINT check_target_name_length
      CHECK (length(target_name) > 0 AND length(target_name) <= 200) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.affiliates'::regclass
      AND conname = 'check_referrals_count'
  ) THEN
    ALTER TABLE public.affiliates
      ADD CONSTRAINT check_referrals_count CHECK (total_referrals >= 0) NOT VALID;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conrelid = 'public.affiliates'::regclass
      AND conname = 'check_earned_amount'
  ) THEN
    ALTER TABLE public.affiliates
      ADD CONSTRAINT check_earned_amount CHECK (total_earned >= 0) NOT VALID;
  END IF;
END;
$integrity_constraints$;

ALTER TABLE public.orders VALIDATE CONSTRAINT check_price_range;
ALTER TABLE public.orders VALIDATE CONSTRAINT check_customer_name_length;
ALTER TABLE public.orders VALIDATE CONSTRAINT check_target_name_length;
ALTER TABLE public.affiliates VALIDATE CONSTRAINT check_referrals_count;
ALTER TABLE public.affiliates VALIDATE CONSTRAINT check_earned_amount;

CREATE INDEX IF NOT EXISTS idx_orders_template_name
  ON public.orders (template_name);
CREATE INDEX IF NOT EXISTS idx_referrals_status
  ON public.referrals (status);

-- 10) Keep the legacy bucket readable for already-delivered gifts, but
-- disable all anonymous writes. All new customer photos use the private bucket.
UPDATE storage.buckets
SET file_size_limit = 5242880,
    allowed_mime_types = ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']
WHERE id = 'user_uploads';

DROP POLICY IF EXISTS "Permitir subida publica a user_uploads" ON storage.objects;
DROP POLICY IF EXISTS "Permitir subida controlada a user_uploads" ON storage.objects;
DROP POLICY IF EXISTS "Permitir subidas publicas" ON storage.objects;

-- 11) Fail migration if any unexpected anonymous SELECT/ALL policy remains.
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

-- ============================================================
-- CORAZONCODIGO — MIGRATION 009
-- Least-privilege order access and administrator-only order RPCs.
--
-- Apply after migration 008.
-- The authenticated role must not query public.orders directly.
-- ============================================================

BEGIN;

-- The homepage may display an aggregate count, but never receives order rows.
CREATE OR REPLACE FUNCTION public.get_public_paid_order_count()
RETURNS bigint
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
  SELECT count(*)::bigint
  FROM public.orders
  WHERE status = 'paid';
$$;

REVOKE ALL ON FUNCTION public.get_public_paid_order_count() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.get_public_paid_order_count() TO anon, authenticated;

-- Remove all direct browser-role access to order records.
REVOKE ALL ON TABLE public.orders FROM PUBLIC, anon, authenticated;

-- Global administrator order list. The return shape intentionally omits message text,
-- photos, music, final public gift URLs and the public gift token.
DROP FUNCTION IF EXISTS public.admin_list_orders();
CREATE FUNCTION public.admin_list_orders()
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
  IF NOT public.is_app_admin() THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;

  RETURN QUERY
  SELECT
    o.id,
    o.created_at,
    o.customer_name,
    o.target_name,
    o.plan_name,
    o.status,
    o.template_name,
    o.template_id,
    CASE WHEN o.dynamic_texts ? 'ultra_benefit'
      THEN jsonb_build_object('ultra_benefit', o.dynamic_texts -> 'ultra_benefit')
      ELSE '{}'::jsonb
    END,
    o.expires_at,
    o.tracking_token,
    o.zip_url IS NOT NULL
  FROM public.orders AS o
  ORDER BY o.created_at DESC
  LIMIT 500;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_orders() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_orders() TO authenticated;


-- Admin-only approval. Price is never accepted from the browser. The server
-- assigns expiration using the stored order price and a validated benefit.
CREATE OR REPLACE FUNCTION public.admin_approve_order(
  p_order_id uuid,
  p_zip_url text DEFAULT NULL,
  p_hosting_nine_months boolean DEFAULT false
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
DECLARE
  v_order public.orders%ROWTYPE;
  v_expires_at timestamptz;
  v_zip_url text;
BEGIN
  IF NOT public.is_app_admin() THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;

  SELECT *
    INTO v_order
    FROM public.orders
   WHERE id = p_order_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pedido no encontrado';
  END IF;

  IF v_order.status <> 'pending' THEN
    RAISE EXCEPTION 'Solo se pueden aprobar pedidos pendientes';
  END IF;

  IF p_hosting_nine_months AND v_order.price <> 4.50 THEN
    RAISE EXCEPTION 'El hosting extendido solo está disponible para el plan Ultra';
  END IF;

  IF v_order.price = 4.50 THEN
    IF (p_hosting_nine_months IS TRUE
        AND coalesce(v_order.dynamic_texts ->> 'ultra_benefit', 'zip') <> 'hosting')
       OR (p_hosting_nine_months IS FALSE
        AND coalesce(v_order.dynamic_texts ->> 'ultra_benefit', 'zip') <> 'zip') THEN
      RAISE EXCEPTION 'La opción Ultra seleccionada no coincide con el tipo de activación';
    END IF;

    IF p_hosting_nine_months IS FALSE
       AND nullif(trim(coalesce(p_zip_url, '')), '') IS NULL THEN
      RAISE EXCEPTION 'Se requiere un enlace ZIP HTTPS para activar el beneficio de código fuente';
    END IF;

    IF p_hosting_nine_months IS TRUE AND p_zip_url IS NOT NULL THEN
      RAISE EXCEPTION 'El plan con hosting extendido no necesita un enlace ZIP';
    END IF;
  ELSIF p_zip_url IS NOT NULL THEN
    RAISE EXCEPTION 'El enlace ZIP solo se configura para el plan Ultra';
  END IF;

  IF p_zip_url IS NOT NULL
     AND (length(p_zip_url) > 2048 OR p_zip_url !~* '^https://') THEN
    RAISE EXCEPTION 'El enlace ZIP debe ser una URL HTTPS válida';
  END IF;

  CASE v_order.price
    WHEN 0.00 THEN v_expires_at := now() + interval '24 hours';
    WHEN 1.50 THEN v_expires_at := now() + interval '14 days';
    WHEN 3.00 THEN v_expires_at := now() + interval '75 days';
    WHEN 4.50 THEN
      IF p_hosting_nine_months THEN
        v_expires_at := now() + interval '273 days';
      ELSE
        v_expires_at := now() + interval '180 days';
      END IF;
    ELSE
      RAISE EXCEPTION 'Precio de pedido no reconocido';
  END CASE;

  v_zip_url := CASE
    WHEN v_order.price = 4.50 AND NOT p_hosting_nine_months THEN p_zip_url
    ELSE NULL
  END;

  UPDATE public.orders
     SET status = 'paid',
         expires_at = v_expires_at,
         zip_url = v_zip_url
   WHERE id = p_order_id;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_approve_order(uuid, text, boolean) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_approve_order(uuid, text, boolean) TO authenticated;

-- A prepaid Ultra ZIP coupon may activate the order before the ZIP is built.
-- This admin-only RPC completes delivery without exposing the URL in list responses.
CREATE OR REPLACE FUNCTION public.admin_set_order_zip(
  p_order_id uuid,
  p_zip_url text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $admin_set_order_zip$
DECLARE
  v_order public.orders%ROWTYPE;
BEGIN
  IF NOT public.is_app_admin() THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;

  IF p_zip_url IS NULL
     OR length(trim(p_zip_url)) > 2048
     OR trim(p_zip_url) !~* '^https://' THEN
    RAISE EXCEPTION 'El enlace ZIP debe ser una URL HTTPS válida';
  END IF;

  SELECT *
    INTO v_order
    FROM public.orders
   WHERE id = p_order_id
   FOR UPDATE;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pedido no encontrado';
  END IF;

  IF v_order.status <> 'paid'
     OR v_order.price <> 4.50
     OR coalesce(v_order.dynamic_texts ->> 'ultra_benefit', 'zip') <> 'zip' THEN
    RAISE EXCEPTION 'Solo se puede adjuntar un ZIP a un pedido Ultra activo con beneficio de código fuente';
  END IF;

  UPDATE public.orders
     SET zip_url = trim(p_zip_url)
   WHERE id = p_order_id;

  RETURN true;
END;
$admin_set_order_zip$;

REVOKE ALL ON FUNCTION public.admin_set_order_zip(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_order_zip(uuid, text) TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_revoke_order(p_order_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NOT public.is_app_admin() THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;

  UPDATE public.orders
     SET status = 'pending',
         expires_at = NULL
   WHERE id = p_order_id
     AND status = 'paid';

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pedido activo no encontrado';
  END IF;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_revoke_order(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_revoke_order(uuid) TO authenticated;

-- Release a redeemed coupon and delete its order atomically.
CREATE OR REPLACE FUNCTION public.admin_delete_order(p_order_id uuid)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NOT public.is_app_admin() THEN
    RAISE EXCEPTION 'No autorizado';
  END IF;

  UPDATE public.promo_codes
     SET is_used = false,
         used_by = NULL
   WHERE used_by = p_order_id;

  DELETE FROM public.orders
   WHERE id = p_order_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Pedido no encontrado';
  END IF;

  RETURN true;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_delete_order(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_delete_order(uuid) TO authenticated;

COMMIT;

-- ============================================================
-- CORAZONCODIGO — MIGRATION 010
-- Private customer photo storage with short-lived signed delivery URLs.
--
-- Apply after migrations 008 and 009.
-- Existing public user_uploads objects are retained for backward compatibility.
-- New uploads use gift_photos_private and can never be read anonymously.
-- ============================================================

BEGIN;

INSERT INTO storage.buckets (
  id,
  name,
  public,
  file_size_limit,
  allowed_mime_types
)
VALUES (
  'gift_photos_private',
  'gift_photos_private',
  false,
  5242880,
  ARRAY['image/jpeg', 'image/png', 'image/webp', 'image/gif']
)
ON CONFLICT (id) DO UPDATE
SET name = EXCLUDED.name,
    public = false,
    file_size_limit = EXCLUDED.file_size_limit,
    allowed_mime_types = EXCLUDED.allowed_mime_types;

DROP POLICY IF EXISTS gift_photos_private_insert ON storage.objects;
DROP POLICY IF EXISTS gift_photos_private_select ON storage.objects;
DROP POLICY IF EXISTS gift_photos_private_read ON storage.objects;

-- Anonymous visitors may upload only one randomly named image object.
-- No SELECT policy is created: only the trusted Edge Function signs read URLs.
CREATE POLICY gift_photos_private_insert
  ON storage.objects FOR INSERT TO anon, authenticated
  WITH CHECK (
    bucket_id = 'gift_photos_private'
    AND name ~* '^gift_photo_[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.(jpg|jpeg|png|webp|gif)$'
  );

COMMIT;

-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 011
-- Runtime protection for public gift delivery and strict expiry.
-- Apply after migrations 008, 009 and 010.
-- ============================================================

BEGIN;

-- Store only an HMAC of the client address; never persist raw IP addresses.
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
SET search_path = pg_catalog, public, private, pg_temp
AS $cleanup$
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
$cleanup$;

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

-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 012
-- Correct the cleanup job registration for Supabase Cron.
--
-- Migration 011 reads pg_extension.extnamespace. On Supabase this can be
-- pg_catalog while Cron's job table and scheduling functions live in cron.
-- Keep this as a forward-only migration; never rewrite the historical 011.
-- ============================================================

BEGIN;

DO $gift_delivery_cron$
DECLARE
  v_job_id bigint;
BEGIN
  -- Supabase documents cron.job and cron.schedule in the cron schema.
  -- Skip only when Cron is genuinely unavailable (e.g. a plain local DB).
  IF to_regclass('cron.job') IS NULL
     OR to_regprocedure('cron.schedule(text,text,text)') IS NULL
     OR to_regprocedure('cron.unschedule(bigint)') IS NULL THEN
    RAISE NOTICE
      'pg_cron is unavailable; cleanup-gift-delivery-rate-limits was not scheduled';
    RETURN;
  END IF;

  -- Remove every previous registration with this stable name. This also
  -- repairs any stale schedule left by a partial or earlier deployment.
  FOR v_job_id IN EXECUTE
    'SELECT jobid FROM cron.job WHERE jobname = $1'
    USING 'cleanup-gift-delivery-rate-limits'
  LOOP
    EXECUTE 'SELECT cron.unschedule($1)' USING v_job_id;
  END LOOP;

  -- Run once per hour. The function removes only counters older than 24h.
  EXECUTE 'SELECT cron.schedule($1, $2, $3)'
    INTO v_job_id
    USING
      'cleanup-gift-delivery-rate-limits',
      '17 * * * *',
      'SELECT public.cleanup_gift_delivery_rate_limits();';

  IF v_job_id IS NULL THEN
    RAISE EXCEPTION
      'pg_cron did not return a job id for gift-delivery rate-limit cleanup';
  END IF;
END;
$gift_delivery_cron$;

COMMIT;

-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 013
-- Remove redundant referral indexing and overlapping template SELECT policies.
-- Keep catalogue reads public and admin mutations restricted to app admins.
-- ============================================================

BEGIN;

CREATE INDEX IF NOT EXISTS idx_referrals_affiliate_id
  ON public.referrals (affiliate_id);

DROP INDEX IF EXISTS public.idx_referrals_affiliate;

ALTER TABLE public.templates ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS templates_select_public ON public.templates;
DROP POLICY IF EXISTS templates_public_read ON public.templates;
DROP POLICY IF EXISTS templates_admin_manage ON public.templates;
DROP POLICY IF EXISTS templates_admin_insert ON public.templates;
DROP POLICY IF EXISTS templates_admin_update ON public.templates;
DROP POLICY IF EXISTS templates_admin_delete ON public.templates;

CREATE POLICY templates_public_read
  ON public.templates FOR SELECT TO anon, authenticated
  USING (true);

CREATE POLICY templates_admin_insert
  ON public.templates FOR INSERT TO authenticated
  WITH CHECK (public.is_app_admin());

CREATE POLICY templates_admin_update
  ON public.templates FOR UPDATE TO authenticated
  USING (public.is_app_admin())
  WITH CHECK (public.is_app_admin());

CREATE POLICY templates_admin_delete
  ON public.templates FOR DELETE TO authenticated
  USING (public.is_app_admin());

COMMIT;

-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 014
-- Transactional and idempotent server-side order notification outbox.
-- ============================================================

BEGIN;

CREATE TABLE IF NOT EXISTS public.order_notification_outbox (
  order_id uuid NOT NULL REFERENCES public.orders(id) ON DELETE CASCADE,
  event_type text NOT NULL DEFAULT 'order_created'
    CHECK (event_type = 'order_created'),
  status text NOT NULL DEFAULT 'pending'
    CHECK (status IN ('pending', 'processing', 'sent', 'failed', 'skipped')),
  attempt_count integer NOT NULL DEFAULT 0 CHECK (attempt_count BETWEEN 0 AND 5),
  next_attempt_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  locked_at timestamptz,
  sent_at timestamptz,
  provider_id text,
  last_error text,
  created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  updated_at timestamptz NOT NULL DEFAULT clock_timestamp(),
  PRIMARY KEY (order_id, event_type)
);

ALTER TABLE public.order_notification_outbox ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE public.order_notification_outbox
  FROM PUBLIC, anon, authenticated, service_role;

CREATE INDEX IF NOT EXISTS idx_order_notification_outbox_ready
  ON public.order_notification_outbox (next_attempt_at, created_at)
  WHERE status IN ('pending', 'failed', 'processing');

CREATE OR REPLACE FUNCTION public.enqueue_order_created_notification()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $enqueue$
BEGIN
  IF NEW.status IN ('pending', 'paid') THEN
    INSERT INTO public.order_notification_outbox (order_id, event_type)
    VALUES (NEW.id, 'order_created')
    ON CONFLICT (order_id, event_type) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$enqueue$;

REVOKE ALL ON FUNCTION public.enqueue_order_created_notification()
  FROM PUBLIC, anon, authenticated, service_role;

DROP TRIGGER IF EXISTS trg_enqueue_order_created_notification ON public.orders;
CREATE TRIGGER trg_enqueue_order_created_notification
AFTER INSERT ON public.orders
FOR EACH ROW
EXECUTE FUNCTION public.enqueue_order_created_notification();

CREATE OR REPLACE FUNCTION public.claim_order_notifications(p_limit integer DEFAULT 10)
RETURNS TABLE (order_id uuid, event_type text, attempt_count integer)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $claim$
BEGIN
  IF p_limit IS NULL OR p_limit NOT BETWEEN 1 AND 20 THEN
    RAISE EXCEPTION 'p_limit must be between 1 and 20';
  END IF;

  RETURN QUERY
  WITH candidates AS (
    SELECT o.order_id, o.event_type
      FROM public.order_notification_outbox AS o
     WHERE o.attempt_count < 5
       AND (
         (o.status IN ('pending', 'failed') AND o.next_attempt_at <= clock_timestamp())
         OR (o.status = 'processing' AND o.locked_at < clock_timestamp() - interval '10 minutes')
       )
     ORDER BY o.created_at
     LIMIT p_limit
     FOR UPDATE SKIP LOCKED
  )
  UPDATE public.order_notification_outbox AS o
     SET status = 'processing',
         attempt_count = o.attempt_count + 1,
         locked_at = clock_timestamp(),
         updated_at = clock_timestamp(),
         last_error = NULL
    FROM candidates AS c
   WHERE o.order_id = c.order_id
     AND o.event_type = c.event_type
  RETURNING o.order_id, o.event_type, o.attempt_count;
END;
$claim$;

CREATE OR REPLACE FUNCTION public.mark_order_notification_sent(
  p_order_id uuid, p_event_type text, p_provider_id text DEFAULT NULL
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $sent$
BEGIN
  UPDATE public.order_notification_outbox
     SET status = 'sent',
         sent_at = clock_timestamp(),
         provider_id = left(nullif(trim(coalesce(p_provider_id, '')), ''), 255),
         locked_at = NULL,
         last_error = NULL,
         updated_at = clock_timestamp()
   WHERE order_id = p_order_id AND event_type = p_event_type AND status = 'processing';
  RETURN FOUND;
END;
$sent$;

CREATE OR REPLACE FUNCTION public.mark_order_notification_failed(
  p_order_id uuid, p_event_type text, p_error text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $failed$
DECLARE
  v_attempt integer;
  v_delay interval;
BEGIN
  SELECT attempt_count INTO v_attempt
    FROM public.order_notification_outbox
   WHERE order_id = p_order_id AND event_type = p_event_type AND status = 'processing'
   FOR UPDATE;
  IF NOT FOUND THEN RETURN false; END IF;

  v_delay := CASE v_attempt
    WHEN 1 THEN interval '1 minute'
    WHEN 2 THEN interval '5 minutes'
    WHEN 3 THEN interval '15 minutes'
    WHEN 4 THEN interval '1 hour'
    ELSE interval '3650 days'
  END;

  UPDATE public.order_notification_outbox
     SET status = 'failed',
         next_attempt_at = clock_timestamp() + v_delay,
         locked_at = NULL,
         last_error = left(coalesce(nullif(trim(p_error), ''), 'Notification failed'), 500),
         updated_at = clock_timestamp()
   WHERE order_id = p_order_id AND event_type = p_event_type AND status = 'processing';
  RETURN FOUND;
END;
$failed$;

CREATE OR REPLACE FUNCTION public.mark_order_notification_skipped(
  p_order_id uuid, p_event_type text, p_reason text
)
RETURNS boolean
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $skipped$
BEGIN
  UPDATE public.order_notification_outbox
     SET status = 'skipped',
         locked_at = NULL,
         last_error = left(coalesce(nullif(trim(p_reason), ''), 'Notification skipped'), 500),
         updated_at = clock_timestamp()
   WHERE order_id = p_order_id AND event_type = p_event_type AND status = 'processing';
  RETURN FOUND;
END;
$skipped$;

REVOKE ALL ON FUNCTION public.claim_order_notifications(integer) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.mark_order_notification_sent(uuid, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.mark_order_notification_failed(uuid, text, text) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.mark_order_notification_skipped(uuid, text, text) FROM PUBLIC, anon, authenticated;

GRANT EXECUTE ON FUNCTION public.claim_order_notifications(integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.mark_order_notification_sent(uuid, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.mark_order_notification_failed(uuid, text, text) TO service_role;
GRANT EXECUTE ON FUNCTION public.mark_order_notification_skipped(uuid, text, text) TO service_role;

-- The worker is deliberately not scheduled or configured by this migration.
-- It starts only after pg_net, Vault secrets and the server-side key are ready.
CREATE OR REPLACE FUNCTION public.dispatch_order_email_worker()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $dispatch$
DECLARE
  v_url text;
  v_api_key text;
  v_edge_secret text;
  v_request_id bigint;
BEGIN
  IF to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL
     OR to_regclass('vault.decrypted_secrets') IS NULL THEN
    RAISE NOTICE 'Order email worker is not configured; enable pg_net and configure Vault';
    RETURN NULL;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM public.order_notification_outbox
     WHERE attempt_count < 5
       AND (
         (status IN ('pending', 'failed') AND next_attempt_at <= clock_timestamp())
         OR (status = 'processing' AND locked_at < clock_timestamp() - interval '10 minutes')
       )
  ) THEN RETURN NULL; END IF;

  SELECT
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_url'),
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_api_key'),
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_edge_secret')
    INTO v_url, v_api_key, v_edge_secret
    FROM vault.decrypted_secrets
   WHERE name IN (
     'order_email_worker_url',
     'order_email_worker_api_key',
     'order_email_worker_edge_secret'
   );

  IF coalesce(v_url, '') !~ '^https://[a-z0-9-]+\.supabase\.co/functions/v1/send-order-email$'
     OR coalesce(v_api_key, '') = ''
     OR coalesce(v_edge_secret, '') = '' THEN
    RAISE NOTICE 'Order email worker Vault secrets are missing or invalid';
    RETURN NULL;
  END IF;

  EXECUTE
    'SELECT net.http_post(url := $1, body := $2, headers := $3, timeout_milliseconds := $4)'
    INTO v_request_id
    USING
      v_url,
      jsonb_build_object('action', 'process_pending'),
      jsonb_build_object(
        'Content-Type', 'application/json',
        'apikey', v_api_key,
        'x-edge-secret', v_edge_secret
      ),
      5000;
  RETURN v_request_id;
END;
$dispatch$;

CREATE OR REPLACE FUNCTION public.schedule_order_email_worker()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $schedule$
DECLARE
  v_url text;
  v_api_key text;
  v_edge_secret text;
  v_job_id bigint;
  v_old_job_id bigint;
BEGIN
  IF to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL
     OR to_regclass('vault.decrypted_secrets') IS NULL
     OR to_regclass('cron.job') IS NULL
     OR to_regprocedure('cron.schedule(text,text,text)') IS NULL
     OR to_regprocedure('cron.unschedule(bigint)') IS NULL THEN
    RAISE EXCEPTION 'Enable pg_net and ensure Vault and pg_cron are available before scheduling email';
  END IF;

  SELECT
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_url'),
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_api_key'),
    max(decrypted_secret) FILTER (WHERE name = 'order_email_worker_edge_secret')
    INTO v_url, v_api_key, v_edge_secret
    FROM vault.decrypted_secrets
   WHERE name IN (
     'order_email_worker_url',
     'order_email_worker_api_key',
     'order_email_worker_edge_secret'
   );

  IF coalesce(v_url, '') !~ '^https://[a-z0-9-]+\.supabase\.co/functions/v1/send-order-email$'
     OR coalesce(v_api_key, '') = ''
     OR coalesce(v_edge_secret, '') = '' THEN
    RAISE EXCEPTION 'Create order email worker URL, API key and edge secret in Vault first';
  END IF;

  FOR v_old_job_id IN
    SELECT jobid FROM cron.job WHERE jobname = 'lovecode-order-email-outbox'
  LOOP
    PERFORM cron.unschedule(v_old_job_id);
  END LOOP;

  SELECT cron.schedule(
    'lovecode-order-email-outbox',
    '*/5 * * * *',
    'SELECT public.dispatch_order_email_worker();'
  ) INTO v_job_id;
  RETURN v_job_id;
END;
$schedule$;

REVOKE ALL ON FUNCTION public.dispatch_order_email_worker() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.schedule_order_email_worker() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.dispatch_order_email_worker() TO postgres;
GRANT EXECUTE ON FUNCTION public.schedule_order_email_worker() TO postgres;

COMMIT;

-- ============================================================
-- CORAZONCODIGO / LOVECODE — MIGRATION 015
-- Safe retention worker for unreferenced private gift photos.
-- Uses the Storage API from Edge Function; never deletes storage.objects rows.
-- ============================================================

BEGIN;

CREATE OR REPLACE FUNCTION public.dispatch_gift_photo_cleanup_worker()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $dispatch$
DECLARE
  v_url text;
  v_api_key text;
  v_edge_secret text;
  v_enabled text;
  v_request_id bigint;
BEGIN
  IF to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL
     OR to_regclass('vault.decrypted_secrets') IS NULL THEN
    RAISE NOTICE 'Photo cleanup worker is not configured; enable pg_net and configure Vault';
    RETURN NULL;
  END IF;

  SELECT
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_url'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_api_key'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_edge_secret'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_enabled')
    INTO v_url, v_api_key, v_edge_secret, v_enabled
    FROM vault.decrypted_secrets
   WHERE name IN (
     'gift_photo_cleanup_url',
     'gift_photo_cleanup_api_key',
     'gift_photo_cleanup_edge_secret',
     'gift_photo_cleanup_enabled'
   );

  IF coalesce(v_enabled, '') <> 'true' THEN
    RETURN NULL;
  END IF;

  IF coalesce(v_url, '') !~ '^https://[a-z0-9-]+\.supabase\.co/functions/v1/cleanup-orphaned-gift-photos$'
     OR coalesce(v_api_key, '') = ''
     OR coalesce(v_edge_secret, '') = '' THEN
    RAISE NOTICE 'Photo cleanup Vault secrets are missing or invalid';
    RETURN NULL;
  END IF;

  EXECUTE
    'SELECT net.http_post(url := $1, body := $2, headers := $3, timeout_milliseconds := $4)'
    INTO v_request_id
    USING
      v_url,
      jsonb_build_object('dry_run', false),
      jsonb_build_object(
        'Content-Type', 'application/json',
        'apikey', v_api_key,
        'x-edge-secret', v_edge_secret
      ),
      10000;
  RETURN v_request_id;
END;
$dispatch$;

CREATE OR REPLACE FUNCTION public.schedule_gift_photo_cleanup_worker()
RETURNS bigint
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $schedule$
DECLARE
  v_url text;
  v_api_key text;
  v_edge_secret text;
  v_enabled text;
  v_job_id bigint;
  v_old_job_id bigint;
BEGIN
  IF to_regprocedure('net.http_post(text,jsonb,jsonb,jsonb,integer)') IS NULL
     OR to_regclass('vault.decrypted_secrets') IS NULL
     OR to_regclass('cron.job') IS NULL
     OR to_regprocedure('cron.schedule(text,text,text)') IS NULL
     OR to_regprocedure('cron.unschedule(bigint)') IS NULL THEN
    RAISE EXCEPTION 'Enable pg_net and ensure Vault and pg_cron are available before scheduling photo cleanup';
  END IF;

  SELECT
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_url'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_api_key'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_edge_secret'),
    max(decrypted_secret) FILTER (WHERE name = 'gift_photo_cleanup_enabled')
    INTO v_url, v_api_key, v_edge_secret, v_enabled
    FROM vault.decrypted_secrets
   WHERE name IN (
     'gift_photo_cleanup_url',
     'gift_photo_cleanup_api_key',
     'gift_photo_cleanup_edge_secret',
     'gift_photo_cleanup_enabled'
   );

  IF coalesce(v_enabled, '') <> 'true' THEN
    RAISE EXCEPTION 'Set gift_photo_cleanup_enabled=true in Vault only after validating a dry run';
  END IF;

  IF coalesce(v_url, '') !~ '^https://[a-z0-9-]+\.supabase\.co/functions/v1/cleanup-orphaned-gift-photos$'
     OR coalesce(v_api_key, '') = ''
     OR coalesce(v_edge_secret, '') = '' THEN
    RAISE EXCEPTION 'Create the photo cleanup URL, API key, edge secret and enabled flag in Vault first';
  END IF;

  FOR v_old_job_id IN
    SELECT jobid FROM cron.job WHERE jobname = 'cleanup-orphaned-gift-photos'
  LOOP
    PERFORM cron.unschedule(v_old_job_id);
  END LOOP;

  SELECT cron.schedule(
    'cleanup-orphaned-gift-photos',
    '37 4 * * 0',
    'SELECT public.dispatch_gift_photo_cleanup_worker();'
  ) INTO v_job_id;
  RETURN v_job_id;
END;
$schedule$;

REVOKE ALL ON FUNCTION public.dispatch_gift_photo_cleanup_worker() FROM PUBLIC, anon, authenticated, service_role;
REVOKE ALL ON FUNCTION public.schedule_gift_photo_cleanup_worker() FROM PUBLIC, anon, authenticated, service_role;
GRANT EXECUTE ON FUNCTION public.dispatch_gift_photo_cleanup_worker() TO postgres;
GRANT EXECUTE ON FUNCTION public.schedule_gift_photo_cleanup_worker() TO postgres;

COMMIT;
