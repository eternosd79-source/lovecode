-- Runtime security regression checks after applying migration 008.
BEGIN;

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

-- Test-only table grants let the fixture verify row-level filters rather than permission denial.
GRANT SELECT ON public.restaurants, public.restaurant_qr_codes TO anon;

-- Seed one active restaurant and its public QR token for tenant-isolation tests.
INSERT INTO public.restaurants (id, slug, business_name, status)
VALUES (
  '11111111-1111-4111-8111-111111111111',
  'casa-romantica',
  'Casa Romántica',
  'active'
);

INSERT INTO public.restaurant_qr_codes (
  id, restaurant_id, qr_token, table_label, campaign_label, active
) VALUES (
  '33333333-3333-4333-8333-333333333333',
  '11111111-1111-4111-8111-111111111111',
  '22222222-2222-4222-8222-222222222222',
  'Mesa 08',
  'Aniversarios',
  true
);

-- A second tenant proves that manager reads are isolated by signed restaurant_id.
INSERT INTO public.restaurants (id, slug, business_name, status)
VALUES (
  '99999999-9999-4999-8999-999999999999',
  'bistro-del-parque',
  'Bistró del Parque',
  'active'
);

INSERT INTO public.restaurant_qr_codes (
  id, restaurant_id, qr_token, table_label, campaign_label, active
) VALUES (
  '44444444-4444-4444-8444-444444444444',
  '99999999-9999-4999-8999-999999999999',
  '55555555-5555-4555-8555-555555555555',
  'Mesa 02',
  'Cumpleaños',
  true
);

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
END;
$test_private_bucket_config$;

SET LOCAL ROLE anon;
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
  IF (SELECT count(*) FROM public.restaurants) <> 0 THEN
    RAISE EXCEPTION 'anon can read restaurant records directly';
  END IF;
  IF (SELECT count(*) FROM storage.objects WHERE bucket_id = 'gift_photos_private') <> 0 THEN
    RAISE EXCEPTION 'anon can read private customer photos';
  END IF;
  IF (SELECT count(*) FROM public.restaurant_qr_codes) <> 0 THEN
    RAISE EXCEPTION 'anon can read restaurant QR records directly';
  END IF;
END;
$test_anon_reads$;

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

-- The public resolver returns only display-safe context for a valid QR.
DO $test_restaurant_public_context$
BEGIN
  IF (SELECT restaurant_name FROM public.get_restaurant_context(
      '22222222-2222-4222-8222-222222222222'
    )) <> 'Casa Romántica' THEN
    RAISE EXCEPTION 'public restaurant QR context was not resolved';
  END IF;
  IF (SELECT table_label FROM public.get_restaurant_context(
      '22222222-2222-4222-8222-222222222222'
    )) <> 'Mesa 08' THEN
    RAISE EXCEPTION 'restaurant table label was not returned';
  END IF;
END;
$test_restaurant_public_context$;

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

-- Unknown/forged plan labels are rejected by the server whitelist.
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

INSERT INTO test_orders(kind, payload)
SELECT 'restaurant', public.create_order_secure(
  'Cliente QR',
  'María',
  'Básico ($1.50, 2 semanas)',
  'arbol',
  'Árbol Flores Doradas',
  (SELECT id FROM public.templates WHERE slug = 'arbol'),
  NULL,
  'Celebramos en Casa Romántica',
  ARRAY[]::text[],
  NULL,
  0,
  30,
  '{"title":"Para María","message":"Celebramos en Casa Romántica","restaurant_qr_token":"22222222-2222-4222-8222-222222222222"}'::jsonb,
  NULL
);

-- A second QR creates a real order in the other restaurant tenant.
INSERT INTO test_orders(kind, payload)
SELECT 'other_restaurant', public.create_order_secure(
  'Cliente QR B',
  'Pedro',
  'Básico ($1.50, 2 semanas)',
  'arbol',
  'Árbol Flores Doradas',
  (SELECT id FROM public.templates WHERE slug = 'arbol'),
  NULL,
  'Celebración en Bistró del Parque',
  ARRAY[]::text[],
  NULL,
  0,
  30,
  '{"title":"Para Pedro","message":"Celebración en Bistró del Parque","restaurant_qr_token":"55555555-5555-4555-8555-555555555555"}'::jsonb,
  NULL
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

-- A restaurant manager can call only its own limited order projection.
SELECT set_config(
  'request.jwt.claims',
  '{"role":"authenticated","app_metadata":{"role":"restaurant_manager","restaurant_id":"11111111-1111-4111-8111-111111111111"}}',
  true
);
DO $test_restaurant_manager$
DECLARE
  v_order record;
  v_order_json jsonb;
BEGIN
  IF NOT public.is_restaurant_manager('11111111-1111-4111-8111-111111111111') THEN
    RAISE EXCEPTION 'restaurant manager claim was not recognized';
  END IF;
  IF public.is_restaurant_manager('99999999-9999-4999-8999-999999999999') THEN
    RAISE EXCEPTION 'restaurant manager can impersonate another tenant';
  END IF;
  IF (SELECT count(*) FROM public.get_restaurant_orders(
      '11111111-1111-4111-8111-111111111111'
    )) <> 1 THEN
    RAISE EXCEPTION 'restaurant manager does not receive exactly its own order';
  END IF;
  IF (SELECT count(*) FROM public.restaurants) <> 1 THEN
    RAISE EXCEPTION 'restaurant manager cannot read its restaurant profile';
  END IF;
  IF (SELECT count(*) FROM public.restaurant_qr_codes) <> 1 THEN
    RAISE EXCEPTION 'restaurant manager cannot read its own QR codes';
  END IF;

  SELECT * INTO v_order
    FROM public.get_restaurant_orders('11111111-1111-4111-8111-111111111111')
   LIMIT 1;
  v_order_json := to_jsonb(v_order);

  IF v_order.restaurant_table_label <> 'Mesa 08'
     OR v_order.restaurant_campaign <> 'Aniversarios' THEN
    RAISE EXCEPTION 'restaurant order attribution was not stored correctly';
  END IF;
  IF v_order_json ? 'tracking_token'
     OR v_order_json ? 'gift_token'
     OR v_order_json ? 'custom_message'
     OR v_order_json ? 'dynamic_texts'
     OR v_order_json ? 'final_link'
     OR v_order_json ? 'zip_url'
     OR v_order_json ? 'photo_urls'
     OR v_order_json ? 'music_url'
     OR v_order_json ? 'price' THEN
    RAISE EXCEPTION 'manager projection contains private order fields: %', v_order_json;
  END IF;

  BEGIN
    PERFORM * FROM public.get_restaurant_orders('99999999-9999-4999-8999-999999999999');
    RAISE EXCEPTION 'manager RPC exposed another restaurant';
  EXCEPTION WHEN raise_exception THEN
    IF SQLERRM <> 'No autorizado para este restaurante' THEN RAISE; END IF;
  END;

  -- The shared authenticated role has no direct SELECT/UPDATE/DELETE on orders.
  BEGIN
    PERFORM 1 FROM public.orders;
    RAISE EXCEPTION 'manager direct order access unexpectedly succeeded';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  BEGIN
    UPDATE public.orders SET status = 'paid'
    WHERE restaurant_id = '11111111-1111-4111-8111-111111111111';
    RAISE EXCEPTION 'manager unexpectedly approved an order directly';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  -- Managers may read their own business profile but cannot edit it or create QR codes.
  UPDATE public.restaurants
     SET business_name = 'Nombre manipulado'
   WHERE id = '11111111-1111-4111-8111-111111111111';
  IF FOUND THEN
    RAISE EXCEPTION 'restaurant manager unexpectedly updated restaurant profile';
  END IF;

  BEGIN
    INSERT INTO public.orders (
      customer_name, target_name, plan_name, price, template_name, status
    ) VALUES (
      'Manager fraud', 'Cliente', 'Básico ($1.50, 2 semanas)', 1.50, 'Árbol Flores Doradas', 'paid'
    );
    RAISE EXCEPTION 'restaurant manager unexpectedly inserted an order directly';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    INSERT INTO public.restaurant_qr_codes (restaurant_id, table_label)
    VALUES ('11111111-1111-4111-8111-111111111111', 'QR no autorizado');
    RAISE EXCEPTION 'restaurant manager unexpectedly created a QR code';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  IF EXISTS (
    SELECT 1 FROM public.restaurants
    WHERE id = '99999999-9999-4999-8999-999999999999'
  ) THEN
    RAISE EXCEPTION 'restaurant manager can read another tenant profile';
  END IF;
END;
$test_restaurant_manager$;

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

-- An administrator pauses the restaurant; the same printed QR must stop working.
UPDATE public.restaurants
SET status = 'paused'
WHERE id = '11111111-1111-4111-8111-111111111111';

DO $test_paused_restaurant$
BEGIN
  IF (SELECT count(*) FROM public.get_restaurant_context(
    '22222222-2222-4222-8222-222222222222'
  )) <> 0 THEN
    RAISE EXCEPTION 'paused restaurant QR still resolves public context';
  END IF;

  BEGIN
    PERFORM public.create_order_secure(
      'Cliente QR Pausado',
      'Ana',
      'Básico ($1.50, 2 semanas)',
      'arbol',
      'Árbol Flores Doradas',
      (SELECT id FROM public.templates WHERE slug = 'arbol'),
      NULL,
      'Pedido con QR pausado',
      ARRAY[]::text[],
      NULL,
      0,
      30,
      '{"title":"Para Ana","message":"Pedido pausado","restaurant_qr_token":"22222222-2222-4222-8222-222222222222"}'::jsonb,
      NULL
    );
    RAISE EXCEPTION 'paused restaurant QR unexpectedly created an order';
  EXCEPTION WHEN OTHERS THEN
    IF SQLERRM <> 'Este código QR de restaurante no está activo' THEN
      RAISE;
    END IF;
  END;
END;
$test_paused_restaurant$;

-- The test harness changes the expiry as the database owner, then verifies
-- the public resolver under the anonymous role exactly as a recipient would.
RESET ROLE;

DO $set_expired_gift_for_test$
DECLARE
  free_order_id uuid;
BEGIN
  SELECT (payload ->> 'id')::uuid
    INTO free_order_id
  FROM test_orders
  WHERE kind = 'free';

  UPDATE public.orders
     SET expires_at = now() - interval '1 hour'
   WHERE id = free_order_id;
END;
$set_expired_gift_for_test$;

SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{"role":"anon"}', true);

DO $test_gift_expiration_guard$
DECLARE
  free_gift_token text;
BEGIN
  SELECT payload ->> 'gift_token'
    INTO free_gift_token
  FROM test_orders
  WHERE kind = 'free';

  IF (SELECT count(*) FROM public.get_gift_by_token(free_gift_token)) <> 0 THEN
    RAISE EXCEPTION 'expired gift token remained readable before scheduled expiry job';
  END IF;
END;
$test_gift_expiration_guard$;

-- Only the Edge Function service role can write campaign counters.
RESET ROLE;
SET LOCAL ROLE service_role;

DO $test_campaign_rate_limit$
DECLARE
  allowed boolean;
  attempt integer;
BEGIN
  FOR attempt IN 1..600 LOOP
    allowed := public.record_campaign_event(
      'landing_view', 'restaurante', 'qr', 'regalo_bienvenida', 'caja',
      repeat('a', 64)
    );
    IF allowed IS DISTINCT FROM true THEN
      RAISE EXCEPTION 'campaign rate limiter rejected an event before the 600-event limit';
    END IF;
  END LOOP;

  allowed := public.record_campaign_event(
    'landing_view', 'restaurante', 'qr', 'regalo_bienvenida', 'caja',
    repeat('a', 64)
  );
  IF allowed IS DISTINCT FROM false THEN
    RAISE EXCEPTION 'campaign rate limiter did not reject the 601st event';
  END IF;
END;
$test_campaign_rate_limit$;

RESET ROLE;

DO $test_campaign_aggregate$
BEGIN
  IF (
    SELECT event_count
    FROM public.campaign_daily_metrics
    WHERE source = 'restaurante'
      AND medium = 'qr'
      AND campaign = 'regalo_bienvenida'
      AND content = 'caja'
      AND event_name = 'landing_view'
      AND metric_date = (now() AT TIME ZONE 'UTC')::date
  ) <> 600 THEN
    RAISE EXCEPTION 'campaign aggregate should contain exactly 600 accepted events';
  END IF;

  IF (SELECT count(*) FROM public.campaign_event_rate_limits WHERE ip_hash = repeat('a', 64)) <> 1 THEN
    RAISE EXCEPTION 'campaign rate-limit hash was not stored in one hourly bucket';
  END IF;

  UPDATE public.campaign_event_rate_limits
     SET window_start = date_trunc('hour', now()) - interval '25 hours'
   WHERE ip_hash = repeat('a', 64);

  IF public.cleanup_campaign_rate_limit_hashes() <> 1 THEN
    RAISE EXCEPTION 'scheduled campaign rate-limit cleanup did not remove the expired hash';
  END IF;
END;
$test_campaign_aggregate$;

-- Admin RPC returns aggregate counters; non-admin/anon cannot read the tables.
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claims', '{"role":"authenticated","app_metadata":{"role":"admin"}}', true);

DO $test_campaign_admin_dashboard$
BEGIN
  IF (SELECT count(*) FROM public.admin_get_campaign_metrics(1)) = 0 THEN
    RAISE EXCEPTION 'admin campaign metrics RPC returned no aggregate rows';
  END IF;
END;
$test_campaign_admin_dashboard$;

RESET ROLE;
SET LOCAL ROLE anon;
SELECT set_config('request.jwt.claims', '{"role":"anon"}', true);

DO $test_campaign_anon_denied$
BEGIN
  BEGIN
    PERFORM 1 FROM public.campaign_daily_metrics;
    RAISE EXCEPTION 'anonymous user unexpectedly read campaign metrics directly';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM public.record_campaign_event(
      'landing_view', 'restaurante', 'qr', 'regalo_bienvenida', 'caja', repeat('b', 64)
    );
    RAISE EXCEPTION 'anonymous user unexpectedly called the internal campaign writer';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM * FROM public.admin_get_campaign_metrics(1);
    RAISE EXCEPTION 'anonymous user unexpectedly called the admin campaign metrics RPC';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM public.cleanup_campaign_rate_limit_hashes();
    RAISE EXCEPTION 'anonymous user unexpectedly called the campaign hash cleanup routine';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;

  BEGIN
    PERFORM 1 FROM public.campaign_event_rate_limits;
    RAISE EXCEPTION 'anonymous user unexpectedly read campaign rate-limit hashes';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
END;
$test_campaign_anon_denied$;

RESET ROLE;
ROLLBACK;
