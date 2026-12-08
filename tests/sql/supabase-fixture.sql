-- Minimal Supabase-like PostgreSQL fixture for migration 008 regression tests.
CREATE EXTENSION IF NOT EXISTS pgcrypto;

DO $roles$
BEGIN
  CREATE ROLE anon NOLOGIN;
EXCEPTION WHEN duplicate_object THEN NULL;
END;
$roles$;

DO $roles$
BEGIN
  CREATE ROLE authenticated NOLOGIN;
EXCEPTION WHEN duplicate_object THEN NULL;
END;
$roles$;

DO $roles$
BEGIN
  CREATE ROLE service_role NOLOGIN BYPASSRLS;
EXCEPTION WHEN duplicate_object THEN NULL;
END;
$roles$;

CREATE SCHEMA IF NOT EXISTS auth;
CREATE SCHEMA IF NOT EXISTS storage;

CREATE OR REPLACE FUNCTION auth.jwt()
RETURNS jsonb
LANGUAGE sql
STABLE
AS $$
  SELECT COALESCE(
    NULLIF(current_setting('request.jwt.claims', true), '')::jsonb,
    '{}'::jsonb
  );
$$;

CREATE OR REPLACE FUNCTION auth.uid()
RETURNS uuid
LANGUAGE sql
STABLE
AS $authuid$
  SELECT NULLIF(auth.jwt() ->> 'sub', '')::uuid;
$authuid$;

CREATE OR REPLACE FUNCTION auth.role()
RETURNS text
LANGUAGE sql
STABLE
AS $authrole$
  SELECT COALESCE(auth.jwt() ->> 'role', NULLIF(current_setting('request.jwt.claim.role', true), ''));
$authrole$;

CREATE OR REPLACE FUNCTION public.uuid_generate_v4()
RETURNS uuid
LANGUAGE sql
VOLATILE
AS $uuidv4$
  SELECT gen_random_uuid();
$uuidv4$;

GRANT USAGE ON SCHEMA auth, storage TO anon, authenticated;
GRANT EXECUTE ON FUNCTION auth.jwt() TO anon, authenticated;
GRANT EXECUTE ON FUNCTION auth.uid() TO anon, authenticated;
GRANT TEMP ON DATABASE lovecode_test TO anon, authenticated, service_role;
GRANT USAGE ON SCHEMA public TO service_role;

CREATE TABLE public.templates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text UNIQUE NOT NULL,
  name text NOT NULL,
  created_at timestamptz DEFAULT now()
);

CREATE TABLE public.orders (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  customer_name text,
  target_name text,
  plan_name text,
  price numeric(10,2) DEFAULT 0,
  template_id uuid REFERENCES public.templates(id) ON DELETE SET NULL,
  template_name text,
  custom_date text,
  custom_message text,
  photo_urls text[],
  music_url text,
  music_start integer DEFAULT 0,
  music_duration integer DEFAULT 30,
  dynamic_texts jsonb DEFAULT '{}'::jsonb,
  status text DEFAULT 'pending',
  final_link text,
  zip_url text,
  music_slice jsonb,
  expires_at timestamptz,
  expired_notified boolean DEFAULT false,
  created_at timestamptz DEFAULT now()
);

-- Legacy case-sensitive table still present in the live project.
CREATE TABLE public."Pedidos" (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  created_at timestamptz DEFAULT now(),
  token text,
  tipo_plantilla text,
  mensaje text,
  url_foto text,
  musica_link text
);
GRANT SELECT, INSERT, UPDATE, DELETE ON TABLE public."Pedidos" TO anon, authenticated;

CREATE TABLE public.affiliates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid REFERENCES public.orders(id) ON DELETE SET NULL,
  ref_code text UNIQUE NOT NULL,
  customer_name text,
  total_referrals integer DEFAULT 0,
  total_earned numeric(10,2) DEFAULT 0,
  status text DEFAULT 'active',
  created_at timestamptz DEFAULT now()
);

CREATE TABLE public.referrals (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  affiliate_id uuid REFERENCES public.affiliates(id) ON DELETE CASCADE,
  order_id uuid REFERENCES public.orders(id) ON DELETE SET NULL,
  ref_code text NOT NULL,
  commission_usd numeric(10,2) DEFAULT 0,
  status text DEFAULT 'pending',
  created_at timestamptz DEFAULT now()
);

-- Legacy index present in the actual project before migration 013.
CREATE INDEX IF NOT EXISTS idx_referrals_affiliate
  ON public.referrals (affiliate_id);

CREATE TABLE public.newsletter_subscribers (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  email text UNIQUE NOT NULL,
  subscribed_at timestamptz DEFAULT now(),
  active boolean DEFAULT true
);

CREATE TABLE public.free_tier_ips (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  ip_address text UNIQUE NOT NULL,
  created_at timestamptz DEFAULT now()
);

CREATE TABLE public.promo_codes (
  code text PRIMARY KEY,
  origin text NOT NULL DEFAULT 'admin',
  template_id text,
  plan_name text,
  is_used boolean DEFAULT false,
  used_by uuid REFERENCES public.orders(id),
  created_at timestamptz DEFAULT now()
);

CREATE TABLE public.order_events (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id uuid REFERENCES public.orders(id) ON DELETE CASCADE,
  event_type text NOT NULL,
  event_payload jsonb DEFAULT '{}'::jsonb,
  created_at timestamptz DEFAULT now()
);

CREATE TABLE public.frontend_errors (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  error_type text NOT NULL,
  message text NOT NULL,
  context jsonb DEFAULT '{}'::jsonb,
  page_url text,
  created_at timestamptz DEFAULT now()
);

CREATE VIEW public.affiliate_summary AS
SELECT a.id, a.ref_code, a.customer_name, a.total_referrals,
       a.total_earned, a.status, a.created_at
FROM public.affiliates AS a;

CREATE VIEW public.orders_with_time_left AS
SELECT * FROM public.orders;
GRANT SELECT ON public.affiliate_summary, public.orders_with_time_left TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.get_total_paid_orders()
RETURNS integer
LANGUAGE sql SECURITY DEFINER
AS $$ SELECT count(*)::integer FROM public.orders WHERE status = 'paid' $$;

CREATE OR REPLACE FUNCTION public.get_paid_orders_count()
RETURNS integer
LANGUAGE sql SECURITY DEFINER
AS $$ SELECT count(*)::integer FROM public.orders WHERE status = 'paid' $$;

CREATE OR REPLACE FUNCTION public.get_plan_duration_hours(plan_text text)
RETURNS integer LANGUAGE sql IMMUTABLE
AS $$ SELECT CASE WHEN plan_text LIKE '%4.50%' THEN 4320 ELSE 336 END $$;

CREATE OR REPLACE FUNCTION public.set_expires_at_on_paid()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
AS $$ BEGIN RETURN NEW; END $$;

CREATE OR REPLACE FUNCTION public.set_expires_at_on_payment()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
AS $$ BEGIN RETURN NEW; END $$;

CREATE OR REPLACE FUNCTION public.set_expires_at_on_insert()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
AS $$ BEGIN RETURN NEW; END $$;

CREATE OR REPLACE FUNCTION public.expire_old_orders()
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
AS $$ BEGIN
  UPDATE public.orders SET status = 'expired'
  WHERE status = 'paid' AND expires_at < now();
END $$;

-- Simulate the expiry triggers installed by the historical bootstrap and migration 002.
DROP TRIGGER IF EXISTS trg_set_expires_at_paid ON public.orders;
CREATE TRIGGER trg_set_expires_at_paid
BEFORE UPDATE ON public.orders
FOR EACH ROW EXECUTE FUNCTION public.set_expires_at_on_paid();

DROP TRIGGER IF EXISTS trg_set_expires_at_payment ON public.orders;
CREATE TRIGGER trg_set_expires_at_payment
BEFORE UPDATE ON public.orders
FOR EACH ROW EXECUTE FUNCTION public.set_expires_at_on_payment();

DROP TRIGGER IF EXISTS trg_set_expires_at_insert ON public.orders;
CREATE TRIGGER trg_set_expires_at_insert
BEFORE INSERT ON public.orders
FOR EACH ROW EXECUTE FUNCTION public.set_expires_at_on_insert();


CREATE OR REPLACE FUNCTION public.log_order_changes()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER
AS $$ BEGIN
  INSERT INTO public.audit_log(action, table_name, record_id)
  VALUES (TG_OP, TG_TABLE_NAME, COALESCE(NEW.id, OLD.id));
  RETURN COALESCE(NEW, OLD);
END $$;

CREATE SCHEMA IF NOT EXISTS storage;

CREATE TABLE storage.buckets (
  id text PRIMARY KEY,
  name text NOT NULL,
  public boolean DEFAULT false,
  file_size_limit bigint,
  allowed_mime_types text[]
);

CREATE TABLE storage.objects (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  bucket_id text NOT NULL,
  name text NOT NULL
);

CREATE OR REPLACE FUNCTION storage.extension(object_name text)
RETURNS text
LANGUAGE sql
IMMUTABLE
AS $$
  SELECT lower(
    split_part(
      object_name,
      '.',
      array_length(string_to_array(object_name, '.'), 1)
    )
  );
$$;

INSERT INTO storage.buckets (id, name, public)
VALUES ('user_uploads', 'user_uploads', true)
ON CONFLICT (id) DO NOTHING;

ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.affiliates ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.referrals ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.newsletter_subscribers ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.free_tier_ips ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.promo_codes ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.order_events ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.frontend_errors ENABLE ROW LEVEL SECURITY;
ALTER TABLE storage.objects ENABLE ROW LEVEL SECURITY;

CREATE POLICY templates_select_public
  ON public.templates FOR SELECT TO anon USING (true);
CREATE POLICY orders_select_public
  ON public.orders FOR SELECT TO anon USING (true);
CREATE POLICY orders_insert_public
  ON public.orders FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY affiliates_select_by_order
  ON public.affiliates FOR SELECT TO anon USING (true);
CREATE POLICY affiliates_insert_public
  ON public.affiliates FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY referrals_select_by_affiliate
  ON public.referrals FOR SELECT TO anon USING (true);
CREATE POLICY referrals_insert_public
  ON public.referrals FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY promo_codes_select
  ON public.promo_codes FOR SELECT TO anon USING (true);
CREATE POLICY promo_codes_update_anon
  ON public.promo_codes FOR UPDATE TO anon USING (is_used = false) WITH CHECK (is_used = true);
CREATE POLICY free_tier_ips_select
  ON public.free_tier_ips FOR SELECT TO anon USING (true);
CREATE POLICY free_tier_ips_insert
  ON public.free_tier_ips FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY order_events_insert_public
  ON public.order_events FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY frontend_errors_insert_public
  ON public.frontend_errors FOR INSERT TO anon WITH CHECK (true);
CREATE POLICY "Permitir subida publica a user_uploads"
  ON storage.objects FOR INSERT TO anon WITH CHECK (bucket_id = 'user_uploads');
CREATE POLICY "Permitir subidas publicas"
  ON storage.objects FOR INSERT TO anon WITH CHECK (bucket_id = 'user_uploads');
CREATE POLICY "Permitir lectura publica a user_uploads"
  ON storage.objects FOR SELECT TO anon USING (bucket_id = 'user_uploads');

INSERT INTO public.templates (slug, name)
VALUES ('arbol', 'Árbol Flores Doradas')
ON CONFLICT (slug) DO NOTHING;

INSERT INTO public.promo_codes (code, origin, template_id, plan_name, is_used)
VALUES ('PROMO1234', 'ci-test', 'arbol', 'basico', false)
ON CONFLICT (code) DO NOTHING;

INSERT INTO public.promo_codes (code, origin, template_id, plan_name, is_used)
VALUES ('PROMOULTRA1', 'ci-test', 'arbol', 'ultra', false)
ON CONFLICT (code) DO NOTHING;

GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON storage.objects TO anon, authenticated;

-- Legacy SECURITY DEFINER RPCs that migration 008 must retire.
CREATE OR REPLACE FUNCTION public.get_order_by_id(p_id uuid)
RETURNS SETOF public.orders
LANGUAGE sql SECURITY DEFINER
AS $$ SELECT * FROM public.orders WHERE id = p_id $$;

CREATE OR REPLACE FUNCTION public.get_order_safe(p_id text)
RETURNS SETOF public.orders
LANGUAGE sql SECURITY DEFINER
AS $$ SELECT * FROM public.orders WHERE id::text = p_id LIMIT 1 $$;

CREATE OR REPLACE FUNCTION public.get_order_by_target_name(p_name text)
RETURNS SETOF public.orders
LANGUAGE sql SECURITY DEFINER
AS $$ SELECT * FROM public.orders WHERE target_name = p_name LIMIT 1 $$;

CREATE OR REPLACE FUNCTION public.search_order_by_id(p_id text)
RETURNS SETOF public.orders
LANGUAGE sql SECURITY DEFINER
AS $$ SELECT * FROM public.orders WHERE id::text ILIKE p_id || '%' LIMIT 1 $$;

CREATE OR REPLACE FUNCTION public.get_order_status_info(p_id uuid)
RETURNS jsonb
LANGUAGE sql SECURITY DEFINER
AS $$ SELECT to_jsonb(o) FROM public.orders o WHERE o.id = p_id $$;

CREATE OR REPLACE FUNCTION public.insert_order_safe(
  text, text, text, numeric, uuid, text, text
)
RETURNS jsonb
LANGUAGE sql SECURITY DEFINER
AS $$ SELECT '{}'::jsonb $$;

CREATE OR REPLACE FUNCTION public.redeem_promo_code(p_code text, p_order_id uuid)
RETURNS boolean
LANGUAGE sql SECURITY DEFINER
AS $$ SELECT false $$;

CREATE OR REPLACE FUNCTION public.expire_old_orders()
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER
AS $$ BEGIN
  UPDATE public.orders SET status = 'expired'
  WHERE status = 'paid' AND expires_at < now();
END $$;


-- Minimal pg_cron contract for local PostgreSQL regression tests.
-- A real local Supabase database keeps its installed cron objects; plain CI
-- PostgreSQL gets a harmless in-database scheduler double.
CREATE SCHEMA IF NOT EXISTS cron;

DO $cron_fixture$
BEGIN
  IF to_regclass('cron.job') IS NULL THEN
    CREATE TABLE cron.job (
      jobid bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
      jobname text NOT NULL UNIQUE,
      schedule text NOT NULL,
      command text NOT NULL,
      active boolean NOT NULL DEFAULT true
    );
  END IF;

  IF to_regprocedure('cron.schedule(text,text,text)') IS NULL THEN
    EXECUTE $definition$
      CREATE FUNCTION cron.schedule(
        p_job_name text,
        p_schedule text,
        p_command text
      )
      RETURNS bigint
      LANGUAGE plpgsql
      AS $function$
      DECLARE
        v_job_id bigint;
      BEGIN
        INSERT INTO cron.job (jobname, schedule, command, active)
        VALUES (p_job_name, p_schedule, p_command, true)
        ON CONFLICT (jobname) DO UPDATE
          SET schedule = EXCLUDED.schedule,
              command = EXCLUDED.command,
              active = true
        RETURNING jobid INTO v_job_id;

        RETURN v_job_id;
      END;
      $function$;
    $definition$;
  END IF;

  IF to_regprocedure('cron.unschedule(bigint)') IS NULL THEN
    EXECUTE $definition$
      CREATE FUNCTION cron.unschedule(p_job_id bigint)
      RETURNS boolean
      LANGUAGE plpgsql
      AS $function$
      DECLARE
        v_deleted integer;
      BEGIN
        DELETE FROM cron.job WHERE jobid = p_job_id;
        GET DIAGNOSTICS v_deleted = ROW_COUNT;
        RETURN v_deleted > 0;
      END;
      $function$;
    $definition$;
  END IF;
END;
$cron_fixture$;


-- Local-only Vault and pg_net doubles for maintenance-worker regressions.
-- These mocks record requests inside PostgreSQL; they never make network calls.
CREATE SCHEMA IF NOT EXISTS vault;
CREATE TABLE IF NOT EXISTS vault.decrypted_secrets (
  name text PRIMARY KEY,
  decrypted_secret text NOT NULL
);

CREATE SCHEMA IF NOT EXISTS net;
CREATE TABLE IF NOT EXISTS net.request_log (
  id bigint GENERATED BY DEFAULT AS IDENTITY PRIMARY KEY,
  url text NOT NULL,
  body jsonb NOT NULL,
  headers jsonb NOT NULL,
  timeout_milliseconds integer NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE OR REPLACE FUNCTION net.http_post(
  url text,
  body jsonb DEFAULT '{}'::jsonb,
  params jsonb DEFAULT '{}'::jsonb,
  headers jsonb DEFAULT '{}'::jsonb,
  timeout_milliseconds integer DEFAULT 2000
)
RETURNS bigint
LANGUAGE plpgsql
AS $net_http_post$
DECLARE
  v_id bigint;
BEGIN
  INSERT INTO net.request_log(url, body, headers, timeout_milliseconds)
  VALUES (url, body, headers, timeout_milliseconds)
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$net_http_post$;
