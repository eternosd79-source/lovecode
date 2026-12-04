-- ============================================================
-- CORAZÓNCÓDIGO — SUPABASE BOOTSTRAP SCHEMA v4.0
-- IMPORTANTE: ejecutar el archivo COMPLETO. Al final se aplican los endurecimientos 008 y 009.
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
SET search_path = pg_catalog, public, pg_temp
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
SET search_path = pg_catalog, public, pg_temp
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

-- ============================================================
-- CORAZONCODIGO — MIGRATION 010
-- Column/data minimization for restaurant managers and admin order RPCs.
--
-- Apply after migrations 008 and 009.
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

-- Remove direct SELECT/INSERT/UPDATE/DELETE, including the broad SELECT
-- grant introduced by the initial restaurant-partner migration.
REVOKE ALL ON TABLE public.orders FROM PUBLIC, anon, authenticated;
DROP POLICY IF EXISTS orders_restaurant_manager_read ON public.orders;

-- Global admin order list. The return shape intentionally omits message text,
-- photos, music, final public gift URLs and the public gift token.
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
  restaurant_id uuid,
  restaurant_table_label text,
  restaurant_campaign text,
  source_channel text,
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
    o.restaurant_id,
    o.restaurant_table_label,
    o.restaurant_campaign,
    o.source_channel,
    o.zip_url IS NOT NULL
  FROM public.orders AS o
  ORDER BY o.created_at DESC
  LIMIT 500;
END;
$$;

REVOKE ALL ON FUNCTION public.admin_list_orders() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.admin_list_orders() TO authenticated;

-- Restaurant managers receive only the operational columns required by their
-- read-only dashboard. They never receive tracking/gift tokens, messages,
-- photos, music URLs, final gift URLs, or other customers' rows.
CREATE OR REPLACE FUNCTION public.get_restaurant_orders(p_restaurant_id uuid)
RETURNS TABLE (
  id uuid,
  created_at timestamptz,
  plan_name text,
  status text,
  restaurant_table_label text,
  restaurant_campaign text
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = pg_catalog, public, pg_temp
AS $$
BEGIN
  IF NOT public.is_restaurant_manager(p_restaurant_id) THEN
    RAISE EXCEPTION 'No autorizado para este restaurante';
  END IF;

  RETURN QUERY
  SELECT
    o.id,
    o.created_at,
    o.plan_name,
    o.status,
    o.restaurant_table_label,
    o.restaurant_campaign
  FROM public.orders AS o
  WHERE o.restaurant_id = p_restaurant_id
  ORDER BY o.created_at DESC
  LIMIT 500;
END;
$$;

REVOKE ALL ON FUNCTION public.get_restaurant_orders(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.get_restaurant_orders(uuid) TO authenticated;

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
-- CORAZONCODIGO — MIGRATION 011
-- Private customer photo storage with short-lived signed delivery URLs.
--
-- Apply after migrations 008, 009 and 010.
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

