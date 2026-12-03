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
