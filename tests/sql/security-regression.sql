-- Runtime security regression checks after applying migration 008.
BEGIN;

-- Simulate a trusted proxy address for all anonymous RPC regression tests.
SELECT set_config(
  'request.headers',
  '{"cf-connecting-ip":"198.51.100.40"}',
  true
);


INSERT INTO public.templates (slug, name)
VALUES ('arbol', 'Árbol Flores Doradas')
ON CONFLICT (slug) DO NOTHING;

CREATE TEMP TABLE test_orders (
  kind text,
  payload jsonb
);
GRANT SELECT, INSERT ON test_orders TO anon, authenticated;

CREATE TEMP TABLE test_gift_payload (
  kind text,
  target_name text,
  custom_message text
);
GRANT SELECT, INSERT ON test_gift_payload TO anon, authenticated;

-- A known private object lets the anonymous-role regression prove it is unreadable.
INSERT INTO storage.objects (bucket_id, name)
VALUES (
  'gift_photos_private',
  'gift_photo_aaaaaaaa-aaaa-4aa8-8aaa-aaaaaaaaaaaa.jpg'
);

DO $test_private_bucket_config$
BEGIN
  IF (SELECT public FROM storage.buckets WHERE id = 'gift_photos_private') IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'new customer photo bucket must be private';
  END IF;
  IF (SELECT file_size_limit FROM storage.buckets WHERE id = 'gift_photos_private') <> 5242880 THEN
    RAISE EXCEPTION 'private photo bucket must enforce a 5 MB limit';
  END IF;
  IF NOT (SELECT allowed_mime_types @> ARRAY['image/jpeg','image/png','image/webp','image/gif']
          FROM storage.buckets WHERE id = 'gift_photos_private') THEN
    RAISE EXCEPTION 'private photo bucket MIME allow-list is incomplete';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND cmd IN ('SELECT', 'ALL')
      AND (qual IS NULL OR qual ILIKE '%gift_photos_private%')
  ) THEN
    RAISE EXCEPTION 'private photos must not have anonymous object read policies';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND cmd IN ('INSERT', 'ALL')
      AND ('anon' = ANY(roles) OR 'public' = ANY(roles))
      AND coalesce(with_check, '') ILIKE '%user_uploads%'
  ) THEN
    RAISE EXCEPTION 'legacy public bucket must not accept anonymous uploads';
  END IF;
END;
$test_private_bucket_config$;

DO $test_integrity_constraints$
DECLARE
  v_name text;
BEGIN
  FOREACH v_name IN ARRAY ARRAY[
    'check_price_range',
    'check_customer_name_length',
    'check_target_name_length'
  ] LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_constraint
      WHERE conrelid = 'public.orders'::regclass
        AND conname = v_name
        AND convalidated
    ) THEN
      RAISE EXCEPTION 'validated order integrity constraint missing: %', v_name;
    END IF;
  END LOOP;

  FOREACH v_name IN ARRAY ARRAY[
    'check_referrals_count',
    'check_earned_amount'
  ] LOOP
    IF NOT EXISTS (
      SELECT 1 FROM pg_constraint
      WHERE conrelid = 'public.affiliates'::regclass
        AND conname = v_name
        AND convalidated
    ) THEN
      RAISE EXCEPTION 'validated affiliate integrity constraint missing: %', v_name;
    END IF;
  END LOOP;

  IF to_regclass('public.idx_orders_template_name') IS NULL
     OR to_regclass('public.idx_referrals_status') IS NULL THEN
    RAISE EXCEPTION 'expected supporting order/referral index is missing';
  END IF;
END;
$test_integrity_constraints$;

SET LOCAL ROLE anon;
SELECT set_config(
  'request.headers',
  '{"cf-connecting-ip":"198.51.100.40"}',
  true
);
SELECT set_config('request.jwt.claims', '{"role":"anon"}', true);

-- Anonymous users may query one aggregate count, never order records.
DO $test_public_count$
BEGIN
  IF public.get_public_paid_order_count() < 0 THEN
    RAISE EXCEPTION 'public paid-order aggregate cannot be negative';
  END IF;
END;
$test_public_count$;

-- Anonymous roles cannot access the orders table at all; they must use scoped RPCs.
DO $test_anon_reads$
BEGIN
  BEGIN
    PERFORM 1 FROM public.orders;
    RAISE EXCEPTION 'anon direct read of orders unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  IF (SELECT count(*) FROM public.affiliates) <> 0 THEN
    RAISE EXCEPTION 'anon can read affiliates directly';
  END IF;
  IF (SELECT count(*) FROM public.referrals) <> 0 THEN
    RAISE EXCEPTION 'anon can read referrals directly';
  END IF;
  IF (SELECT count(*) FROM public.promo_codes) <> 0 THEN
    RAISE EXCEPTION 'anon can read promo codes directly';
  END IF;
  IF (SELECT count(*) FROM public.free_tier_ips) <> 0 THEN
    RAISE EXCEPTION 'anon can read visitor IP records directly';
  END IF;
  IF (SELECT count(*) FROM storage.objects WHERE bucket_id = 'gift_photos_private') <> 0 THEN
    RAISE EXCEPTION 'anon can read private customer photos';
  END IF;
END;
$test_anon_reads$;

-- The legacy table must be inaccessible to browser roles even if it existed
-- before the hardened schema was installed.
DO $test_legacy_pedidos$
DECLARE
  v_rls_enabled boolean;
BEGIN
  SELECT c.relrowsecurity INTO v_rls_enabled
  FROM pg_class c
  WHERE c.oid = 'public."Pedidos"'::regclass;

  IF v_rls_enabled IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'legacy Pedidos table must have RLS enabled';
  END IF;

  IF has_table_privilege('anon', 'public."Pedidos"', 'SELECT')
     OR has_table_privilege('anon', 'public."Pedidos"', 'INSERT')
     OR has_table_privilege('anon', 'public."Pedidos"', 'UPDATE')
     OR has_table_privilege('anon', 'public."Pedidos"', 'DELETE')
     OR has_table_privilege('authenticated', 'public."Pedidos"', 'SELECT')
     OR has_table_privilege('authenticated', 'public."Pedidos"', 'INSERT')
     OR has_table_privilege('authenticated', 'public."Pedidos"', 'UPDATE')
     OR has_table_privilege('authenticated', 'public."Pedidos"', 'DELETE') THEN
    RAISE EXCEPTION 'browser roles retain privileges on legacy Pedidos table';
  END IF;

  BEGIN
    PERFORM 1 FROM public."Pedidos";
    RAISE EXCEPTION 'anon can read legacy Pedidos table';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$test_legacy_pedidos$;

-- Legacy views must use caller permissions, not the privileged view owner.
DO $test_legacy_views$
DECLARE
  v_view text;
BEGIN
  FOREACH v_view IN ARRAY ARRAY['affiliate_summary', 'orders_with_time_left']
  LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM pg_class c
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public'
        AND c.relname = v_view
        AND c.relkind = 'v'
        AND coalesce(c.reloptions, ARRAY[]::text[]) @> ARRAY['security_invoker=true']
    ) THEN
      RAISE EXCEPTION 'legacy view % does not enforce security_invoker', v_view;
    END IF;

    IF has_table_privilege('anon', format('public.%I', v_view), 'SELECT')
       OR has_table_privilege('authenticated', format('public.%I', v_view), 'SELECT') THEN
      RAISE EXCEPTION 'browser roles retain direct access to legacy view %', v_view;
    END IF;
  END LOOP;
END;
$test_legacy_views$;

-- The migration must not leave overlapping authenticated UPDATE policies.
DO $test_no_duplicate_order_update_policies$
DECLARE
  v_policy_count integer;
BEGIN
  SELECT count(*) INTO v_policy_count
  FROM pg_policies
  WHERE schemaname = 'public'
    AND tablename = 'orders'
    AND cmd IN ('UPDATE', 'ALL')
    AND 'authenticated' = ANY(roles);

  IF v_policy_count > 1 THEN
    RAISE EXCEPTION 'orders has % overlapping authenticated UPDATE policies', v_policy_count;
  END IF;
END;
$test_no_duplicate_order_update_policies$;

-- Every SECURITY DEFINER function exposed in public must pin search_path.
DO $test_security_definer_search_paths$
DECLARE
  v_function record;
BEGIN
  FOR v_function IN
    SELECT
      n.nspname,
      p.proname,
      pg_get_function_identity_arguments(p.oid) AS identity_arguments,
      p.proconfig
    FROM pg_proc AS p
    JOIN pg_namespace AS n ON n.oid = p.pronamespace
    WHERE n.nspname = 'public'
      AND p.prosecdef IS TRUE
  LOOP
    IF NOT EXISTS (
      SELECT 1
      FROM unnest(coalesce(v_function.proconfig, ARRAY[]::text[])) AS cfg(setting)
      WHERE cfg.setting LIKE 'search_path=%'
    ) THEN
      RAISE EXCEPTION
        'SECURITY DEFINER function %.%(%) has no fixed search_path',
        v_function.nspname,
        v_function.proname,
        v_function.identity_arguments;
    END IF;
  END LOOP;
END;
$test_security_definer_search_paths$;

DO $test_private_photo_upload$
BEGIN
  -- Valid randomly named image uploads are permitted, but not readable.
  INSERT INTO storage.objects (bucket_id, name)
  VALUES ('gift_photos_private', 'gift_photo_bbbbbbbb-bbbb-4bbb-8bbb-bbbbbbbbbbbb.webp');

  BEGIN
    INSERT INTO storage.objects (bucket_id, name)
    VALUES ('gift_photos_private', 'private-photo.jpg');
    RAISE EXCEPTION 'arbitrary private photo path unexpectedly accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  IF (SELECT count(*) FROM storage.objects WHERE bucket_id = 'gift_photos_private') <> 0 THEN
    RAISE EXCEPTION 'anonymous upload role can read private photo objects';
  END IF;
END;
$test_private_photo_upload$;

-- Anonymous direct table insertion is denied; order creation must use the RPC.
DO $test_direct_insert$
BEGIN
  BEGIN
    INSERT INTO public.orders (
      customer_name, target_name, plan_name, price, template_name, status
    ) VALUES (
      'Attack', 'Victim', 'Ultra Premium ($4.50)', 0.01, 'arbol', 'paid'
    );
    RAISE EXCEPTION 'anon direct order insert unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$test_direct_insert$;

-- Unknown slugs and mismatched template IDs must be rejected server-side.
SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.214')::text,
  true
);

DO $test_template_validation$
DECLARE
  valid_template_id uuid;
BEGIN
  SELECT id INTO valid_template_id FROM public.templates WHERE slug = 'arbol';

  BEGIN
    PERFORM public.create_order_secure(
      'Cliente CI', 'Nadie', 'Básico ($1.50, 2 semanas)',
      'plantilla_inventada', 'Árbol Flores Doradas', valid_template_id,
      NULL, 'Mensaje', ARRAY[]::text[], NULL, 0, 30, '{}'::jsonb, NULL
    );
    RAISE EXCEPTION 'unknown template slug unexpectedly accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM <> 'La plantilla seleccionada no existe en el catálogo' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.create_order_secure(
      'Cliente CI', 'Nadie', 'Básico ($1.50, 2 semanas)',
      'plantilla_inventada', 'Plantilla inventada', NULL,
      NULL, 'Mensaje', ARRAY[]::text[], NULL, 0, 30, '{}'::jsonb, NULL
    );
    RAISE EXCEPTION 'unknown template slug with null id unexpectedly accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM <> 'La plantilla seleccionada no existe en el catálogo' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.create_order_secure(
      'Cliente CI', 'Nadie', 'Básico ($1.50, 2 semanas)',
      'matrix', 'Lluvia Matrix', valid_template_id,
      NULL, 'Mensaje', ARRAY[]::text[], NULL, 0, 30, '{}'::jsonb, NULL
    );
    RAISE EXCEPTION 'mismatched template ID unexpectedly accepted';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM <> 'La plantilla seleccionada no coincide con el catálogo' THEN RAISE; END IF;
  END;
END;
$test_template_validation$;

SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.213')::text,
  true
);

-- The public function can create a demo, but it cannot choose an arbitrary price.
INSERT INTO test_orders(kind, payload)
SELECT 'free', public.create_order_secure(
  'Cliente CI',
  'Ana',
  'Gratis ($0, Solo demo 24h)',
  'arbol',
  'Árbol Flores Doradas',
  (SELECT id FROM public.templates WHERE slug = 'arbol'),
  NULL,
  'Feliz aniversario',
  ARRAY[]::text[],
  NULL,
  0,
  30,
  '{"title":"Para Ana","message":"Feliz aniversario","flImgStorage":"storage://gift_photos_private/gift_photo_aaaaaaaa-aaaa-4aa8-8aaa-aaaaaaaaaaaa.jpg"}'::jsonb,
  NULL
);

-- Private photo references must point to the expected bucket and safe object name.
SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.212')::text,
  true
);

DO $test_private_photo_reference$
BEGIN
  BEGIN
    PERFORM public.create_order_secure(
      'Cliente CI',
      'Ana',
      'Básico ($1.50, 2 semanas)',
      'arbol',
      'Árbol Flores Doradas',
      (SELECT id FROM public.templates WHERE slug = 'arbol'),
      NULL,
      'Mensaje',
      ARRAY[]::text[],
      NULL,
      0,
      30,
      '{"flImgStorage":"https://example.com/public-photo.jpg"}'::jsonb,
      NULL
    );
    RAISE EXCEPTION 'external private photo reference unexpectedly accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Referencia de fotografía privada inválida' THEN RAISE; END IF;
  END;
END;
$test_private_photo_reference$;

-- Unknown/forged plan labels are rejected by the server whitelist.
SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.211')::text,
  true
);

DO $test_invalid_plan$
BEGIN
  BEGIN
    PERFORM public.create_order_secure(
      'Intento fraudulento',
      'Cliente',
      'Ultra Premium ($0, 6 meses)',
      'arbol',
      'Árbol Flores Doradas',
      (SELECT id FROM public.templates WHERE slug = 'arbol'),
      NULL,
      NULL,
      ARRAY[]::text[],
      NULL,
      0,
      30,
      '{}'::jsonb,
      NULL
    );
    RAISE EXCEPTION 'forged plan label was unexpectedly accepted';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'El plan seleccionado no está habilitado' THEN RAISE; END IF;
  END;
END;
$test_invalid_plan$;

SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.210')::text,
  true
);

-- A standard paid plan remains pending until admin approval.
INSERT INTO test_orders(kind, payload)
SELECT 'pending', public.create_order_secure(
  'Cliente CI',
  'Luis',
  'Básico ($1.50, 2 semanas)',
  'arbol',
  'Árbol Flores Doradas',
  (SELECT id FROM public.templates WHERE slug = 'arbol'),
  NULL,
  'Te quiero',
  ARRAY[]::text[],
  NULL,
  0,
  30,
  '{"title":"Para Luis","message":"Te quiero"}'::jsonb,
  NULL
);

-- A valid promotion activates the paid plan atomically.
DO $test_coupon_validation$
DECLARE
  result jsonb;
BEGIN
  result := public.validate_promo_code(
    'PROMO1234',
    'arbol',
    'Ultra Premium ($4.50, 6 mes., Fotos/Música/Código)'
  );
  IF result ->> 'valid' <> 'false' THEN
    RAISE EXCEPTION 'promo for a different plan was unexpectedly accepted: %', result;
  END IF;

  result := public.validate_promo_code(
    'PROMO1234',
    'arbol',
    'Básico ($1.50, 2 semanas)'
  );
  IF result ->> 'valid' <> 'true' THEN
    RAISE EXCEPTION 'valid promo was rejected: %', result;
  END IF;
END;
$test_coupon_validation$;

-- A general campaign QR may open the catalog; SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.209')::text,
  true
);

order creation stores no external attribution.
INSERT INTO test_orders(kind, payload)
SELECT 'campaign_qr', public.create_order_secure(
  'Cliente QR',
  'María',
  'Básico ($1.50, 2 semanas)',
  'arbol',
  'Árbol Flores Doradas',
  (SELECT id FROM public.templates WHERE slug = 'arbol'),
  NULL,
  'Un detalle especial',
  ARRAY[]::text[],
  NULL,
  0,
  30,
  '{"title":"Para María","message":"Un detalle especial"}'::jsonb,
  NULL
);

SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.208')::text,
  true
);

INSERT INTO test_orders(kind, payload)
SELECT 'campaign_qr_repeat', public.create_order_secure(
  'Cliente QR 2',
  'Pedro',
  'Básico ($1.50, 2 semanas)',
  'arbol',
  'Árbol Flores Doradas',
  (SELECT id FROM public.templates WHERE slug = 'arbol'),
  NULL,
  'Una sorpresa especial',
  ARRAY[]::text[],
  NULL,
  0,
  30,
  '{"title":"Para Pedro","message":"Una sorpresa especial"}'::jsonb,
  NULL
);

SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.207')::text,
  true
);

INSERT INTO test_orders(kind, payload)
SELECT 'ultra', public.create_order_secure(
  'Cliente Ultra',
  'Carla',
  'Ultra Premium ($4.50, 6 mes., Fotos/Música/Código)',
  'arbol',
  'Árbol Flores Doradas',
  (SELECT id FROM public.templates WHERE slug = 'arbol'),
  NULL,
  'Hosting extendido',
  ARRAY[]::text[],
  NULL,
  0,
  30,
  '{"title":"Para Carla","message":"Hosting extendido","ultra_benefit":"hosting"}'::jsonb,
  NULL
);

SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.206')::text,
  true
);

INSERT INTO test_orders(kind, payload)
SELECT 'ultra_zip', public.create_order_secure(
  'Cliente Ultra ZIP',
  'Diego',
  'Ultra Premium ($4.50, 6 mes., Fotos/Música/Código)',
  'arbol',
  'Árbol Flores Doradas',
  (SELECT id FROM public.templates WHERE slug = 'arbol'),
  NULL,
  'Código fuente',
  ARRAY[]::text[],
  NULL,
  0,
  30,
  '{"title":"Para Diego","message":"Código fuente","ultra_benefit":"zip"}'::jsonb,
  NULL
);

SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.205')::text,
  true
);

INSERT INTO test_orders(kind, payload)
SELECT 'ultra_coupon', public.create_order_secure(
  'Cliente Ultra Cupón',
  'Valeria',
  'Ultra Premium ($4.50, 6 mes., Fotos/Música/Código) (Pre-Pagado)',
  'arbol',
  'Árbol Flores Doradas',
  (SELECT id FROM public.templates WHERE slug = 'arbol'),
  NULL,
  'Cupón Ultra',
  ARRAY[]::text[],
  NULL,
  0,
  30,
  '{"title":"Para Valeria","message":"Cupón Ultra","ultra_benefit":"zip"}'::jsonb,
  'PROMOULTRA1'
);

SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.204')::text,
  true
);

INSERT INTO test_orders(kind, payload)
SELECT 'promo', public.create_order_secure(
  'Cliente CI',
  'Sofia',
  'Básico ($1.50, 2 semanas) (Pre-Pagado)',
  'arbol',
  'Árbol Flores Doradas',
  (SELECT id FROM public.templates WHERE slug = 'arbol'),
  NULL,
  'Un regalo especial',
  ARRAY[]::text[],
  NULL,
  0,
  30,
  '{"title":"Para Sofia","message":"Un regalo especial"}'::jsonb,
  'PROMO1234'
);

-- Tracking token and gift token are both created, but they are not interchangeable.
DO $test_token_separation$
DECLARE
  free_tracking text;
  free_gift text;
  pending_gift text;
BEGIN
  SELECT payload ->> 'tracking_token', payload ->> 'gift_token'
    INTO free_tracking, free_gift
  FROM test_orders
  WHERE kind = 'free';

  IF free_tracking IS NULL OR free_gift IS NULL OR free_tracking = free_gift THEN
    RAISE EXCEPTION 'tracking and gift tokens must be distinct';
  END IF;

  IF (SELECT count(*) FROM public.search_order_by_id(free_tracking)) <> 1 THEN
    RAISE EXCEPTION 'private tracking token failed to find its order';
  END IF;

  IF (SELECT count(*) FROM public.search_order_by_id(free_gift)) <> 0 THEN
    RAISE EXCEPTION 'gift token incorrectly works as tracking token';
  END IF;

  SELECT payload ->> 'gift_token'
    INTO pending_gift
  FROM test_orders
  WHERE kind = 'pending';

  IF (SELECT count(*) FROM public.get_gift_by_token(pending_gift)) <> 0 THEN
    RAISE EXCEPTION 'pending order gift must not be shareable';
  END IF;

  IF (SELECT count(*) FROM public.get_gift_by_token(free_gift)) <> 1 THEN
    RAISE EXCEPTION 'paid demo gift token should return one gift';
  END IF;
  IF (SELECT dynamic_texts ->> 'flImgStorage'
      FROM public.get_gift_by_token(free_gift))
     <> 'storage://gift_photos_private/gift_photo_aaaaaaaa-aaaa-4aa8-8aaa-aaaaaaaaaaaa.jpg' THEN
    RAISE EXCEPTION 'gift projection did not preserve the private object reference for Edge signing';
  END IF;
END;
$test_token_separation$;

-- The tracking RPC returns a gift token only for paid orders.
DO $test_tracking_projection$
BEGIN
  IF (SELECT gift_token IS NULL FROM public.search_order_by_id(
      (SELECT payload ->> 'tracking_token' FROM test_orders WHERE kind = 'pending')
    )) IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'pending order must not expose its public gift token';
  END IF;
END;
$test_tracking_projection$;

RESET ROLE;

-- Legacy full-row lookup and duplicate counters are removed; trigger helpers
-- are private. Scheduled expiry remains an owner-only SECURITY DEFINER routine.
DO $test_legacy_privileges$
DECLARE
  v_expiry_config text[];
  v_trigger_config text[];
  v_trigger_definer boolean;
  v_expiry_definer boolean;
BEGIN
  IF to_regprocedure('public.get_order_status_info(uuid)') IS NOT NULL
     OR to_regprocedure('public.get_total_paid_orders()') IS NOT NULL
     OR to_regprocedure('public.get_paid_orders_count()') IS NOT NULL THEN
    RAISE EXCEPTION 'legacy order-status/counter functions were not removed';
  END IF;
  IF has_function_privilege('anon', 'public.expire_old_orders()', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.expire_old_orders()', 'EXECUTE') THEN
    RAISE EXCEPTION 'scheduled expiry function is callable by browser roles';
  END IF;
  IF has_function_privilege('anon', 'public.log_order_changes()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.set_expires_at_on_paid()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.set_expires_at_on_payment()', 'EXECUTE')
     OR has_function_privilege('anon', 'public.set_expires_at_on_insert()', 'EXECUTE') THEN
    RAISE EXCEPTION 'anon can execute trigger-only functions';
  END IF;

  SELECT proconfig, prosecdef INTO v_expiry_config, v_expiry_definer
    FROM pg_proc
   WHERE oid = 'public.expire_old_orders()'::regprocedure;
  IF NOT v_expiry_definer OR NOT ('search_path=pg_catalog, public, pg_temp' = ANY(v_expiry_config)) THEN
    RAISE EXCEPTION 'expire_old_orders does not have a pinned definer search path';
  END IF;

  SELECT proconfig, prosecdef INTO v_trigger_config, v_trigger_definer
    FROM pg_proc
   WHERE oid = 'public.set_expires_at_on_paid()'::regprocedure;
  IF v_trigger_definer OR NOT ('search_path=pg_catalog, public, pg_temp' = ANY(v_trigger_config)) THEN
    RAISE EXCEPTION 'set_expires_at_on_paid is not a safe invoker trigger';
  END IF;

  IF has_table_privilege('anon', 'public.affiliate_summary', 'SELECT')
     OR has_table_privilege('anon', 'public.orders_with_time_left', 'SELECT') THEN
    RAISE EXCEPTION 'anon can select from a legacy sensitive view';
  END IF;
END;
$test_legacy_privileges$;

-- The SECURITY DEFINER trigger records all three orders even though anon cannot read audit_log.
DO $test_audit_trigger$
BEGIN
  IF (SELECT count(*) FROM public.audit_log WHERE table_name = 'orders' AND action = 'INSERT') < 5 THEN
    RAISE EXCEPTION 'order audit trigger did not record all created orders';
  END IF;
END;
$test_audit_trigger$;

-- Public promo validation cannot expose a listing or the order linked to a code.
SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.203')::text,
  true
);

DO $test_coupon_consumption$
BEGIN
  IF (SELECT is_used FROM public.promo_codes WHERE code = 'PROMO1234') IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'promo was not consumed atomically';
  END IF;
  IF (SELECT payload ->> 'status' FROM test_orders WHERE kind = 'promo') <> 'paid' THEN
    RAISE EXCEPTION 'promo order was not activated';
  END IF;
  IF (SELECT payload ->> 'status' FROM test_orders WHERE kind = 'pending') <> 'pending' THEN
    RAISE EXCEPTION 'normal paid order must remain pending';
  END IF;
  IF (SELECT expires_at FROM public.orders WHERE id = (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'free')) IS NULL THEN
    RAISE EXCEPTION 'free demo must receive expires_at on creation';
  END IF;
  IF (SELECT expires_at FROM public.orders WHERE id = (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'promo')) IS NULL THEN
    RAISE EXCEPTION 'pre-paid coupon order must receive expires_at on creation';
  END IF;
  IF (SELECT expires_at FROM public.orders WHERE id = (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'free'))
       NOT BETWEEN now() + interval '23 hours' AND now() + interval '25 hours' THEN
    RAISE EXCEPTION 'free demo expiry must be 24 hours';
  END IF;
  IF (SELECT expires_at FROM public.orders WHERE id = (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'promo'))
       NOT BETWEEN now() + interval '13 days' AND now() + interval '15 days' THEN
    RAISE EXCEPTION 'pre-paid basic expiry must be 14 days';
  END IF;
  IF (SELECT expires_at FROM public.orders WHERE id = (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'pending')) IS NOT NULL THEN
    RAISE EXCEPTION 'unapproved paid order must not start its expiry clock';
  END IF;
  IF public.get_public_paid_order_count() <> 3 THEN
    RAISE EXCEPTION 'public aggregate should count activated gifts without reading order rows';
  END IF;

  -- A consumed coupon cannot be reused in a second order.
  BEGIN
    PERFORM public.create_order_secure(
      'Cliente duplicado', 'Sofia',
      'Básico ($1.50, 2 semanas) (Pre-Pagado)',
      'arbol', 'Árbol Flores Doradas',
      (SELECT id FROM public.templates WHERE slug = 'arbol'),
      NULL, 'Segundo canje', ARRAY[]::text[], NULL, 0, 30,
      '{}'::jsonb, 'PROMO1234'
    );
    RAISE EXCEPTION 'consumed promo was unexpectedly reused';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Código promocional inválido o ya utilizado' THEN RAISE; END IF;
  END;
END;
$test_coupon_consumption$;

-- Prepaid Ultra coupon activation requires a separate ZIP fulfillment step.
DO $test_prepaid_ultra_expiry$
DECLARE
  v_expiry timestamptz;
BEGIN
  SELECT expires_at INTO v_expiry
    FROM public.orders
   WHERE id = (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'ultra_coupon');
  IF v_expiry < now() + interval '178 days'
     OR v_expiry > now() + interval '182 days' THEN
    RAISE EXCEPTION 'prepaid Ultra ZIP order should begin with its six-month expiry';
  END IF;
END;
$test_prepaid_ultra_expiry$;

-- Authenticated non-admin users cannot query orders or call admin RPCs.
SET LOCAL ROLE authenticated;
SELECT set_config(
  'request.headers',
  '{"cf-connecting-ip":"198.51.100.40"}',
  true
);
SELECT set_config('request.jwt.claims', '{"role":"authenticated","app_metadata":{}}', true);
DO $test_non_admin$
BEGIN
  IF public.is_app_admin() THEN
    RAISE EXCEPTION 'non-admin authenticated user was treated as admin';
  END IF;
  BEGIN
    PERFORM 1 FROM public.orders;
    RAISE EXCEPTION 'non-admin direct order access unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  BEGIN
    PERFORM * FROM public.admin_list_orders();
    RAISE EXCEPTION 'non-admin was allowed to call admin_list_orders';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'No autorizado' THEN RAISE; END IF;
  END;
END;
$test_non_admin$;

-- A trusted app_metadata role grants administration access only through RPCs.
SELECT set_config('request.jwt.claims', '{"role":"authenticated","app_metadata":{"role":"admin"}}', true);
DO $test_admin$
BEGIN
  IF NOT public.is_app_admin() THEN
    RAISE EXCEPTION 'admin claim was not recognized';
  END IF;
  BEGIN
    PERFORM 1 FROM public.orders;
    RAISE EXCEPTION 'global admin direct order access unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  IF (SELECT count(*) FROM public.admin_list_orders()) <> 8 THEN
    RAISE EXCEPTION 'admin RPC cannot read all orders';
  END IF;
  IF (SELECT count(*) FROM public.audit_log WHERE table_name = 'orders' AND action = 'INSERT') <> 8 THEN
    RAISE EXCEPTION 'order insert audit entries missing or not visible to admin';
  END IF;
END;
$test_admin$;

-- An administrator approves a pending order; server code sets its status and expiry.
SELECT public.admin_approve_order(
  (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'pending'),
  NULL,
  false
);

DO $test_update_audit$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.audit_log
    WHERE table_name = 'orders' AND action = 'UPDATE'
      AND record_id = (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'pending')
      AND old_values ->> 'status' = 'pending'
      AND new_values ->> 'status' = 'paid'
  ) THEN
    RAISE EXCEPTION 'order update audit entry missing or incomplete';
  END IF;
  IF (SELECT expires_at FROM public.admin_list_orders() WHERE id =
      (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'pending')) IS NULL THEN
    RAISE EXCEPTION 'admin approval did not assign expiration';
  END IF;
  IF (SELECT expires_at FROM public.admin_list_orders() WHERE id =
      (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'pending'))
      NOT BETWEEN now() + interval '13 days' AND now() + interval '15 days' THEN
    RAISE EXCEPTION 'basic admin approval must assign 14 days without trigger override';
  END IF;
END;
$test_update_audit$;

-- Ultra approval cannot switch the customer's selected benefit.
DO $test_ultra_benefit_mismatch$
BEGIN
  BEGIN
    PERFORM public.admin_approve_order(
      (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'ultra'),
      'https://downloads.example.test/should-not-exist.zip',
      false
    );
    RAISE EXCEPTION 'hosting selection was approved as ZIP';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'La opción Ultra seleccionada no coincide con el tipo de activación' THEN RAISE; END IF;
  END;

  BEGIN
    PERFORM public.admin_approve_order(
      (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'ultra_zip'),
      NULL,
      true
    );
    RAISE EXCEPTION 'ZIP selection was approved as hosting';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'La opción Ultra seleccionada no coincide con el tipo de activación' THEN RAISE; END IF;
  END;
END;
$test_ultra_benefit_mismatch$;

-- An Ultra ZIP order cannot activate without an actual HTTPS download URL.
DO $test_ultra_zip_required$
BEGIN
  BEGIN
    PERFORM public.admin_approve_order(
      (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'ultra_zip'),
      NULL,
      false
    );
    RAISE EXCEPTION 'Ultra ZIP was approved without a download URL';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'Se requiere un enlace ZIP HTTPS para activar el beneficio de código fuente' THEN RAISE; END IF;
  END;
END;
$test_ultra_zip_required$;

SELECT public.admin_approve_order(
  (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'ultra_zip'),
  'https://downloads.example.test/corazoncodigo.zip',
  false
);

-- The global admin can revoke an order without direct table writes.
-- The legacy expiry triggers must not overwrite the administrator's 273-day hosting expiry.
SELECT public.admin_approve_order(
  (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'ultra'),
  NULL,
  true
);

DO $test_nine_month_expiry$
DECLARE
  v_expiry timestamptz;
BEGIN
  SELECT expires_at INTO v_expiry
    FROM public.admin_list_orders()
   WHERE id = (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'ultra');
  IF v_expiry < now() + interval '270 days'
     OR v_expiry > now() + interval '276 days' THEN
    RAISE EXCEPTION 'nine-month hosting expiry was overwritten by a legacy trigger: %', v_expiry;
  END IF;
END;
$test_nine_month_expiry$;

DO $test_ultra_zip_activation$
DECLARE
  v_status text;
  v_expiry timestamptz;
  v_id uuid := (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'ultra_zip');
BEGIN
  SELECT status, expires_at INTO v_status, v_expiry
    FROM public.admin_list_orders()
   WHERE id = v_id;
  IF v_status <> 'paid' THEN
    RAISE EXCEPTION 'valid ZIP order was not activated';
  END IF;
  IF v_expiry < now() + interval '178 days'
     OR v_expiry > now() + interval '182 days' THEN
    RAISE EXCEPTION 'ZIP order must receive a six-month expiry';
  END IF;
END;
$test_ultra_zip_activation$;

SELECT public.admin_revoke_order(
  (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'pending')
);

DO $test_revoke_order$
BEGIN
  IF (SELECT status FROM public.admin_list_orders() WHERE id =
      (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'pending')) <> 'pending' THEN
    RAISE EXCEPTION 'admin revoke did not return order to pending';
  END IF;
  IF (SELECT expires_at FROM public.admin_list_orders() WHERE id =
      (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'pending')) IS NOT NULL THEN
    RAISE EXCEPTION 'admin revoke did not clear expiration';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.audit_log
    WHERE table_name = 'orders' AND action = 'UPDATE'
      AND record_id = (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'pending')
      AND old_values ->> 'status' = 'paid'
      AND new_values ->> 'status' = 'pending'
  ) THEN
    RAISE EXCEPTION 'admin revoke audit entry missing';
  END IF;
END;
$test_revoke_order$;

-- Deleting an order and releasing its coupon are one server-side transaction.
SELECT public.admin_delete_order(
  (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'pending')
);

DO $test_delete_audit$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM public.audit_log
    WHERE table_name = 'orders' AND action = 'DELETE'
      AND record_id = (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'pending')
      AND old_values IS NOT NULL
  ) THEN
    RAISE EXCEPTION 'order delete audit entry missing';
  END IF;
END;
$test_delete_audit$;

-- Deleting the prepaid test order releases its coupon atomically.
SELECT public.admin_delete_order(
  (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'promo')
);
DO $test_promo_release$
BEGIN
  IF (SELECT is_used FROM public.promo_codes WHERE code = 'PROMO1234') IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'deleting order did not release its promo code';
  END IF;
END;
$test_promo_release$;

SELECT public.admin_set_order_zip(
  (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'ultra_coupon'),
  'https://downloads.example.test/prepaid-ultra.zip'
);

DO $test_prepaid_ultra_zip$
DECLARE
  v_ready boolean;
BEGIN
  SELECT zip_ready INTO v_ready
    FROM public.admin_list_orders()
   WHERE id = (SELECT (payload ->> 'id')::uuid FROM test_orders WHERE kind = 'ultra_coupon');
  IF v_ready IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'admin could not attach ZIP to a prepaid Ultra order';
  END IF;
END;
$test_prepaid_ultra_zip$;

RESET ROLE;

-- Expiry must be enforced by read RPCs even if the scheduled job has not run.
DO $test_expired_gift_access$
DECLARE
  v_tracking_token uuid;
  v_gift_token uuid;
  v_status text;
  v_final_link text;
  v_zip_url text;
  v_returned_gift_token uuid;
BEGIN
  INSERT INTO public.orders (
    customer_name, target_name, plan_name, status, expires_at, final_link, zip_url
  )
  VALUES (
    'Expiry Regression', 'Expired Gift', 'Básico ($1.50)', 'paid',
    now() - interval '1 minute',
    'https://example.invalid/expired-gift',
    'https://example.invalid/expired.zip'
  )
  RETURNING tracking_token, gift_token
  INTO v_tracking_token, v_gift_token;

  IF (SELECT count(*) FROM public.get_gift_by_token(v_gift_token::text)) <> 0 THEN
    RAISE EXCEPTION 'expired gift token returned gift content';
  END IF;

  SELECT status, final_link, zip_url, gift_token
    INTO v_status, v_final_link, v_zip_url, v_returned_gift_token
    FROM public.search_order_by_id(v_tracking_token::text);

  IF v_status <> 'expired'
     OR v_final_link IS NOT NULL
     OR v_zip_url IS NOT NULL
     OR v_returned_gift_token IS NOT NULL THEN
    RAISE EXCEPTION 'expired order tracking still returned active gift capabilities';
  END IF;
END;
$test_expired_gift_access$;

-- Existing paid gifts without an expiry date retain their legacy active behavior.
DO $test_legacy_no_expiry_gift$
DECLARE
  v_gift_token uuid;
BEGIN
  INSERT INTO public.orders (
    customer_name, target_name, plan_name, status, expires_at, custom_message
  )
  VALUES (
    'Legacy Regression', 'Legacy Gift', 'Básico ($1.50)', 'paid', NULL, 'Legacy gift'
  )
  RETURNING gift_token INTO v_gift_token;

  IF (SELECT count(*) FROM public.get_gift_by_token(v_gift_token::text)) <> 1 THEN
    RAISE EXCEPTION 'paid legacy gift with no expiry date was incorrectly blocked';
  END IF;
END;
$test_legacy_no_expiry_gift$;

-- Only the server role may consume rate-limit counters; raw addresses are not stored.
DO $test_gift_delivery_rate_limit_privileges$
BEGIN
  IF has_function_privilege('anon',
       'public.consume_gift_delivery_rate_limit(text,integer,integer)', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'public.consume_gift_delivery_rate_limit(text,integer,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'browser roles can call the gift-delivery rate limiter';
  END IF;

  IF has_table_privilege('anon', 'public.gift_delivery_rate_limits', 'SELECT')
     OR has_table_privilege('authenticated', 'public.gift_delivery_rate_limits', 'SELECT')
     OR has_table_privilege('service_role', 'public.gift_delivery_rate_limits', 'SELECT') THEN
    RAISE EXCEPTION 'browser or service roles can read rate-limit storage directly';
  END IF;
END;
$test_gift_delivery_rate_limit_privileges$;

SET LOCAL ROLE service_role;
SELECT set_config(
  'request.headers',
  '{"cf-connecting-ip":"198.51.100.40"}',
  true
);
DO $test_gift_delivery_rate_limit$
DECLARE
  v_allowed boolean;
  v_remaining integer;
BEGIN
  SELECT allowed, remaining INTO v_allowed, v_remaining
    FROM public.consume_gift_delivery_rate_limit(repeat('a', 64), 2, 60);
  IF v_allowed IS DISTINCT FROM true OR v_remaining <> 1 THEN
    RAISE EXCEPTION 'first request should be allowed with one request remaining';
  END IF;

  SELECT allowed, remaining INTO v_allowed, v_remaining
    FROM public.consume_gift_delivery_rate_limit(repeat('a', 64), 2, 60);
  IF v_allowed IS DISTINCT FROM true OR v_remaining <> 0 THEN
    RAISE EXCEPTION 'second request should be allowed with zero requests remaining';
  END IF;

  SELECT allowed, remaining INTO v_allowed, v_remaining
    FROM public.consume_gift_delivery_rate_limit(repeat('a', 64), 2, 60);
  IF v_allowed IS DISTINCT FROM false OR v_remaining <> 0 THEN
    RAISE EXCEPTION 'third request should be rate limited';
  END IF;
END;
$test_gift_delivery_rate_limit$;
RESET ROLE;


-- Trusted proxy metadata is initialized at the top of this transaction.

DO $test_public_rpc_rate_limit_permissions$
BEGIN
  IF has_function_privilege('anon',
       'public.consume_public_rpc_rate_limit(text,integer,integer)', 'EXECUTE')
     OR has_function_privilege('authenticated',
       'public.consume_public_rpc_rate_limit(text,integer,integer)', 'EXECUTE')
     OR has_function_privilege('service_role',
       'public.consume_public_rpc_rate_limit(text,integer,integer)', 'EXECUTE') THEN
    RAISE EXCEPTION 'browser or service roles can directly execute the public RPC rate limiter';
  END IF;

  IF has_schema_privilege('anon', 'private', 'USAGE')
     OR has_schema_privilege('authenticated', 'private', 'USAGE')
     OR has_table_privilege('anon', 'private.api_rate_limits', 'SELECT')
     OR has_table_privilege('authenticated', 'private.api_rate_limits', 'SELECT')
     OR has_table_privilege('service_role', 'private.api_rate_limits', 'SELECT') THEN
    RAISE EXCEPTION 'private API rate-limit storage is exposed';
  END IF;
END;
$test_public_rpc_rate_limit_permissions$;

SET LOCAL ROLE anon;
SELECT set_config(
  'request.headers',
  '{"cf-connecting-ip":"198.51.100.40"}',
  true
);
DO $test_order_creation_rate_limit$
DECLARE
  v_result jsonb;
  i integer;
SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.202')::text,
  true
);

BEGIN
  FOR i IN 1..5 LOOP
    v_result := public.create_order_secure(
      'Rate Limit Customer',
      'Rate Limit Recipient',
      'Básico ($1.50, 2 semanas)',
      'arbol',
      'Árbol Flores Doradas'
    );
    IF v_result ->> 'id' IS NULL THEN
      RAISE EXCEPTION 'order request % was unexpectedly rejected', i;
    END IF;
  END LOOP;

  SELECT set_config(
  'request.headers',
  json_build_object('cf-connecting-ip', '198.51.100.201')::text,
  true
);

BEGIN
    PERFORM public.create_order_secure(
      'Rate Limit Customer',
      'Rate Limit Recipient',
      'Básico ($1.50, 2 semanas)',
      'arbol',
      'Árbol Flores Doradas'
    );
    RAISE EXCEPTION 'sixth order request should have been rate limited';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM NOT LIKE 'RATE_LIMITED:%' THEN
      RAISE;
    END IF;
  END;
END;
$test_order_creation_rate_limit$;

DO $test_promo_validation_rate_limit$
DECLARE
  v_result jsonb;
  i integer;
BEGIN
  FOR i IN 1..20 LOOP
    v_result := public.validate_promo_code(
      'NOT-A-REAL-CODE',
      'arbol',
      'Básico ($1.50, 2 semanas)'
    );
    IF v_result ->> 'message' LIKE 'Demasiados intentos%' THEN
      RAISE EXCEPTION 'promo validation was rate limited before the quota';
    END IF;
  END LOOP;

  v_result := public.validate_promo_code(
    'NOT-A-REAL-CODE',
    'arbol',
    'Básico ($1.50, 2 semanas)'
  );
  IF v_result ->> 'message' NOT LIKE 'Demasiados intentos%' THEN
    RAISE EXCEPTION 'promo validation was not rate limited after the quota';
  END IF;
END;
$test_promo_validation_rate_limit$;
RESET ROLE;

ROLLBACK;
