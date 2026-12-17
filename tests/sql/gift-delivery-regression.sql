BEGIN;

DO $gift_delivery_regression$
DECLARE
  v_order_id uuid;
  v_tracking_token uuid := gen_random_uuid();
  v_preview_token uuid;
  v_gift_code text;
  v_bundle jsonb;
  v_status text;
  v_visible_count integer;
  v_expired_tracking uuid := gen_random_uuid();
  v_expired_code text;
  v_legacy_tracking uuid := gen_random_uuid();
  v_legacy_code text;
BEGIN
  INSERT INTO public.orders (
    customer_name, target_name, plan_name, price, template_id, template_name,
    dynamic_texts, status, created_at, tracking_token, gift_token
  )
  VALUES (
    'Buyer Test', 'Recipient Test', 'Básico ($1.50, 2 semanas)', 1.50,
    (SELECT id FROM public.templates WHERE slug = 'arbol' LIMIT 1),
    'Árbol Flores Doradas', '{"title":"Texto personalizado"}'::jsonb,
    'pending', now(), v_tracking_token, gen_random_uuid()
  )
  RETURNING id, gift_code, preview_token
  INTO v_order_id, v_gift_code, v_preview_token;

  IF v_gift_code IS NULL OR length(v_gift_code) <> 12 OR v_gift_code !~ '^[A-Z0-9]{12}$' THEN
    RAISE EXCEPTION 'A 12-character public gift code was not generated';
  END IF;
  IF v_preview_token IS NULL THEN
    RAISE EXCEPTION 'A private preview token was not generated';
  END IF;

  SELECT public.get_order_delivery_bundle(v_tracking_token) INTO v_bundle;
  IF v_bundle ->> 'gift_code' <> v_gift_code
     OR v_bundle ->> 'preview_token' <> v_preview_token::text THEN
    RAISE EXCEPTION 'Private delivery bundle did not return the correct capabilities';
  END IF;
  IF v_bundle ->> 'receipt_deadline' IS NULL THEN
    RAISE EXCEPTION 'New orders must receive a 60-minute receipt deadline';
  END IF;

  SELECT status INTO v_status
    FROM public.get_gift_delivery_status_by_code(v_gift_code);
  IF v_status <> 'pending' THEN
    RAISE EXCEPTION 'Expected pending public status, got %', v_status;
  END IF;

  SELECT count(*) INTO v_visible_count FROM public.get_gift_by_code(v_gift_code);
  IF v_visible_count <> 0 THEN
    RAISE EXCEPTION 'Pending public code exposed gift content';
  END IF;

  SELECT count(*) INTO v_visible_count FROM public.get_gift_preview_by_token(v_preview_token);
  IF v_visible_count <> 1 THEN
    RAISE EXCEPTION 'Buyer private preview should work before approval';
  END IF;

  IF public.submit_order_receipt(v_tracking_token) <> 'pending_review' THEN
    RAISE EXCEPTION 'Receipt submission did not move the order to pending_review';
  END IF;

  SELECT status INTO v_status
    FROM public.get_gift_delivery_status_by_code(v_gift_code);
  IF v_status <> 'pending_review' THEN
    RAISE EXCEPTION 'Expected pending_review public status, got %', v_status;
  END IF;

  SELECT count(*) INTO v_visible_count FROM public.get_gift_by_code(v_gift_code);
  IF v_visible_count <> 0 THEN
    RAISE EXCEPTION 'Unapproved gift became public after receipt submission';
  END IF;

  -- A submitted receipt remains in review beyond the original 60-minute window.
  UPDATE public.orders SET created_at = now() - interval '61 minutes' WHERE id = v_order_id;
  PERFORM public.expire_unsubmitted_orders();
  SELECT status INTO v_status FROM public.orders WHERE id = v_order_id;
  IF v_status <> 'pending_review' THEN
    RAISE EXCEPTION 'A receipt under manual review expired unexpectedly';
  END IF;

  -- Simulate the administrator approving the order: the same public code unlocks.
  UPDATE public.orders
     SET status = 'paid', expires_at = now() + interval '14 days'
   WHERE id = v_order_id;
  SELECT status INTO v_status FROM public.get_gift_delivery_status_by_code(v_gift_code);
  IF v_status <> 'paid' THEN
    RAISE EXCEPTION 'Approved gift did not become active';
  END IF;
  SELECT count(*) INTO v_visible_count FROM public.get_gift_by_code(v_gift_code);
  IF v_visible_count <> 1 THEN
    RAISE EXCEPTION 'Approved gift content was not returned for the same public code';
  END IF;

  INSERT INTO public.orders (
    customer_name, target_name, plan_name, price, template_id, template_name,
    dynamic_texts, status, created_at, receipt_deadline, tracking_token, gift_token
  )
  VALUES (
    'Expired Buyer', 'Expired Recipient', 'Básico ($1.50, 2 semanas)', 1.50,
    (SELECT id FROM public.templates WHERE slug = 'arbol' LIMIT 1),
    'Árbol Flores Doradas', '{}'::jsonb,
    'pending', now() - interval '61 minutes', now() - interval '1 minute',
    v_expired_tracking, gen_random_uuid()
  )
  RETURNING gift_code INTO v_expired_code;

  IF public.submit_order_receipt(v_expired_tracking) <> 'expired' THEN
    RAISE EXCEPTION 'Order older than 60 minutes was not expired';
  END IF;

  SELECT status INTO v_status
    FROM public.get_gift_delivery_status_by_code(v_expired_code);
  IF v_status <> 'expired' THEN
    RAISE EXCEPTION 'Expired order public status was not blocked';
  END IF;

  -- Legacy orders created before rollout have no deadline and remain pending
  -- until the owner manually reviews them; the new rule must not expire them.
  INSERT INTO public.orders (
    customer_name, target_name, plan_name, price, template_id, template_name,
    dynamic_texts, status, created_at, receipt_deadline, tracking_token, gift_token
  )
  VALUES (
    'Legacy Buyer', 'Legacy Recipient', 'Básico ($1.50, 2 semanas)', 1.50,
    (SELECT id FROM public.templates WHERE slug = 'arbol' LIMIT 1),
    'Árbol Flores Doradas', '{}'::jsonb,
    'pending', now() - interval '3 hours', NULL, v_legacy_tracking, gen_random_uuid()
  )
  RETURNING gift_code INTO v_legacy_code;

  PERFORM public.expire_unsubmitted_orders();
  SELECT status INTO v_status FROM public.orders WHERE tracking_token = v_legacy_tracking;
  IF v_status <> 'pending' THEN
    RAISE EXCEPTION 'A pre-rollout pending order was expired unexpectedly';
  END IF;
  IF public.submit_order_receipt(v_legacy_tracking) <> 'pending_review' THEN
    RAISE EXCEPTION 'A pre-rollout pending order must remain available for manual receipt review';
  END IF;
  SELECT status INTO v_status FROM public.get_gift_delivery_status_by_code(v_legacy_code);
  IF v_status <> 'pending_review' THEN
    RAISE EXCEPTION 'Legacy order did not enter pending_review after receipt submission';
  END IF;

  IF has_function_privilege('anon', 'public.get_gift_by_code(text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.get_gift_by_code(text)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.get_gift_by_code(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Public gift content lookup must be callable only by service_role';
  END IF;
  IF has_function_privilege('anon', 'public.get_gift_delivery_status_by_code(text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.get_gift_delivery_status_by_code(text)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.get_gift_delivery_status_by_code(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Gift status lookup must be callable only by service_role';
  END IF;
  IF has_function_privilege('anon', 'public.get_gift_preview_by_token(uuid)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.get_gift_preview_by_token(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.get_gift_preview_by_token(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Private preview lookup must be callable only by service_role';
  END IF;
  IF has_function_privilege('anon', 'public.get_gift_by_token(text)', 'EXECUTE')
     OR has_function_privilege('authenticated', 'public.get_gift_by_token(text)', 'EXECUTE')
     OR NOT has_function_privilege('service_role', 'public.get_gift_by_token(text)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Legacy gift token lookup must be callable only by service_role';
  END IF;
  IF NOT has_function_privilege('anon', 'public.get_order_delivery_bundle(uuid)', 'EXECUTE')
     OR NOT has_function_privilege('anon', 'public.submit_order_receipt(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'Buyer tracking and receipt submission RPCs must remain available to anon';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM pg_indexes
    WHERE schemaname = 'public' AND indexname = 'idx_orders_template_id'
  ) THEN
    RAISE EXCEPTION 'Orders template foreign-key index is missing';
  END IF;
  IF to_regclass('cron.job') IS NOT NULL THEN
    SELECT count(*) INTO v_visible_count
      FROM cron.job
     WHERE jobname = 'lovecod-expire-unsubmitted-orders'
       AND schedule = '*/5 * * * *'
       AND command = 'SELECT public.expire_unsubmitted_orders();';
    IF v_visible_count <> 1 THEN
      RAISE EXCEPTION 'Gift receipt expiry cron job is not installed exactly once';
    END IF;
  END IF;

  IF to_regprocedure('public.admin_reject_order(uuid)') IS NULL THEN
    RAISE EXCEPTION 'Admin rejection RPC is missing';
  END IF;
  IF position('pending_review' in pg_get_functiondef('public.admin_approve_order(uuid,text,boolean)'::regprocedure)) = 0
     OR position('receipt_submitted_at' in pg_get_functiondef('public.admin_approve_order(uuid,text,boolean)'::regprocedure)) = 0 THEN
    RAISE EXCEPTION 'Admin approval RPC must accept pending_review and enforce the receipt deadline';
  END IF;
END;
$gift_delivery_regression$;

DO $boulevard_regression$
BEGIN
  IF EXISTS (SELECT 1 FROM public.templates WHERE slug = 'boulevard') THEN
    RAISE EXCEPTION 'Boulevard must not remain in the fresh public template catalogue';
  END IF;
END;
$boulevard_regression$;

ROLLBACK;
