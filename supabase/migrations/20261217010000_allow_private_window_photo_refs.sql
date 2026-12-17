-- Allow ordered private photo references for the three Ventana al Cielo frames.
-- This migration updates the existing secure order RPC in place; it does not
-- change tables, buckets, policies, or any existing order data.
BEGIN;

DO $migration$
DECLARE
  v_create text;
  v_old text := $old$IF length(v_photo_url) > 2048 OR v_photo_url !~* '^https://' THEN$old$;
  v_new text := $new$IF v_photo_url IS NOT NULL AND (
       (v_photo_url ~* '^https://' AND length(v_photo_url) > 2048)
       OR (
         v_photo_url !~* '^https://'
         AND v_photo_url !~* '^storage://gift_photos_private/gift_photo_[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.(jpg|jpeg|png|webp|gif)$'
       )
     ) THEN$new$;
BEGIN
  SELECT pg_get_functiondef(
    'public.create_order_secure(text,text,text,text,text,uuid,text,text,text[],text,integer,integer,jsonb,text)'::regprocedure
  ) INTO v_create;

  IF position($guard$v_photo_url !~* '^storage://gift_photos_private/gift_photo_$guard$ IN v_create) > 0 THEN
    RETURN;
  END IF;

  IF position(v_old IN v_create) = 0 THEN
    RAISE EXCEPTION 'Could not safely locate the existing photo URL validation in create_order_secure';
  END IF;

  v_create := replace(v_create, v_old, v_new);
  EXECUTE v_create;
END
$migration$;

COMMIT;
