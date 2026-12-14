-- LoveCod pricing tiers: Premium (photos + music) and Ultra (source code).
-- This migration updates the server-side allowlist, price mapping, expiry rules,
-- coupon validation, and admin approval logic to match the storefront plans.

DO $migration$
DECLARE v_create text; v_approve text; v_old text;
BEGIN
  SELECT pg_get_functiondef('public.create_order_secure(text,text,text,text,text,uuid,text,text,text[],text,integer,integer,jsonb,text)'::regprocedure) INTO v_create;
  IF position('Premium ($5, 6 mes., Fotos/Música)' in v_create) = 0
     OR position('WHEN ''5'' THEN v_price := 5.00;' in v_create) = 0
     OR position('WHEN ''14.99'' THEN v_price := 14.99;' in v_create) = 0
     OR position('lower(v_promo.plan_name) = ''premium'' AND v_price <> 5.00' in v_create) = 0 THEN
    v_old := v_create;
  v_create := replace(v_create, $old$'Ultra Premium ($4.50, 6 mes., Fotos/Música/Código)'$old$, $new$'Ultra Premium ($14.99, 6 mes., Fotos/Música/Código)'$new$);
  v_create := replace(v_create, $old$'Ultra Premium ($4.50, 6 mes., Fotos/Música/Código) (Pre-Pagado)'$old$, $new$'Ultra Premium ($14.99, 6 mes., Fotos/Música/Código) (Pre-Pagado)'$new$);
  v_create := replace(v_create, $old$'Con Fotos ($3, 2.5 mes., Fotos) (Pre-Pagado)'$old$, $new$'Con Fotos ($3, 2.5 mes., Fotos) (Pre-Pagado)',
    'Premium ($5, 6 mes., Fotos/Música)',
    'Premium ($5, 6 mes., Fotos/Música) (Pre-Pagado)'$new$);
  v_create := replace(v_create, $old$WHEN '4.50' THEN v_price := 4.50;$old$, $new$WHEN '5' THEN v_price := 5.00;
    WHEN '14.99' THEN v_price := 14.99;$new$);
  v_create := replace(v_create, 'IF v_price = 4.50', 'IF v_price = 14.99');
  v_create := replace(v_create, $old$OR (lower(v_promo.plan_name) = 'ultra' AND v_price <> 4.50)$old$, $new$OR (lower(v_promo.plan_name) = 'premium' AND v_price <> 5.00)
         OR (lower(v_promo.plan_name) = 'ultra' AND v_price <> 14.99)$new$);
  v_create := replace(v_create, $old$NOT IN ('basico', 'personalizado', 'ultra')$old$, $new$NOT IN ('basico', 'personalizado', 'premium', 'ultra')$new$);
  v_create := replace(v_create, $old$WHEN 4.50 THEN
        IF coalesce(p_dynamic_texts ->> 'ultra_benefit', 'zip') = 'hosting' THEN$old$, $new$WHEN 5.00 THEN v_expires_at := now() + interval '180 days';
      WHEN 14.99 THEN
        IF coalesce(p_dynamic_texts ->> 'ultra_benefit', 'zip') = 'hosting' THEN$new$);
  IF v_create = v_old OR position('WHEN 14.99 THEN' in v_create) = 0 OR position('Premium ($5, 6 mes., Fotos/Música)' in v_create) = 0 THEN
    RAISE EXCEPTION 'create_order_secure pricing update was incomplete';
  END IF;
    EXECUTE v_create;
  END IF;

  SELECT pg_get_functiondef('public.admin_approve_order(uuid,text,boolean)'::regprocedure) INTO v_approve;
  IF position('v_order.price IN (4.50, 14.99)' in v_approve) = 0
     OR position('WHEN 5.00 THEN' in v_approve) = 0
     OR position('WHEN 14.99 THEN' in v_approve) = 0 THEN
    v_old := v_approve;
  v_approve := replace(v_approve, 'v_order.price <> 4.50', 'v_order.price NOT IN (4.50, 14.99)');
  v_approve := replace(v_approve, 'v_order.price = 4.50', 'v_order.price IN (4.50, 14.99)');
  v_approve := replace(v_approve, 'WHEN v_order.price = 4.50 AND NOT p_hosting_nine_months THEN p_zip_url', 'WHEN v_order.price IN (4.50, 14.99) AND NOT p_hosting_nine_months THEN p_zip_url');
  v_approve := replace(v_approve, $old$WHEN 4.50 THEN
      IF p_hosting_nine_months THEN$old$, $new$WHEN 5.00 THEN v_expires_at := now() + interval '180 days';
    WHEN 4.50 THEN
      IF p_hosting_nine_months THEN
        v_expires_at := now() + interval '273 days';
      ELSE
        v_expires_at := now() + interval '180 days';
      END IF;
    WHEN 14.99 THEN
      IF p_hosting_nine_months THEN$new$);
  IF v_approve = v_old
     OR position('v_order.price IN (4.50, 14.99)' in v_approve) = 0
     OR position('WHEN 5.00 THEN' in v_approve) = 0
     OR position('WHEN 14.99 THEN' in v_approve) = 0 THEN
    RAISE EXCEPTION 'admin_approve_order pricing update was incomplete';
  END IF;
    EXECUTE v_approve;
  END IF;
END $migration$;
