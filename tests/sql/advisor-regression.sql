DO $advisor_regression$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*) INTO v_count
    FROM pg_indexes
   WHERE schemaname = 'public'
     AND tablename = 'referrals'
     AND indexname IN ('idx_referrals_affiliate', 'idx_referrals_affiliate_id');

  IF v_count <> 1
     OR to_regclass('public.idx_referrals_affiliate_id') IS NULL
     OR to_regclass('public.idx_referrals_affiliate') IS NOT NULL THEN
    RAISE EXCEPTION 'expected one canonical referral affiliate index, got %', v_count;
  END IF;

  SELECT count(*) INTO v_count
    FROM pg_policies
   WHERE schemaname = 'public'
     AND tablename = 'templates'
     AND cmd IN ('SELECT', 'ALL')
     AND roles @> ARRAY['authenticated']::name[];

  IF v_count <> 1 THEN
    RAISE EXCEPTION 'expected exactly one authenticated SELECT policy for templates, got %', v_count;
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
     WHERE schemaname = 'public'
       AND tablename = 'templates'
       AND policyname = 'templates_public_read'
       AND cmd = 'SELECT'
       AND roles @> ARRAY['anon']::name[]
       AND roles @> ARRAY['authenticated']::name[]
       AND qual = 'true'
  ) THEN
    RAISE EXCEPTION 'public template catalogue read policy was not preserved';
  END IF;

  IF EXISTS (
    SELECT 1 FROM pg_policies
     WHERE schemaname = 'public'
       AND tablename = 'templates'
       AND policyname = 'templates_admin_manage'
  ) THEN
    RAISE EXCEPTION 'legacy templates admin policy was not retired';
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
     WHERE schemaname = 'public'
       AND tablename = 'templates'
       AND policyname = 'templates_admin_insert'
       AND cmd = 'INSERT'
       AND position('is_app_admin' in coalesce(with_check, '')) > 0
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
     WHERE schemaname = 'public'
       AND tablename = 'templates'
       AND policyname = 'templates_admin_update'
       AND cmd = 'UPDATE'
       AND position('is_app_admin' in coalesce(qual, '')) > 0
       AND position('is_app_admin' in coalesce(with_check, '')) > 0
  ) OR NOT EXISTS (
    SELECT 1 FROM pg_policies
     WHERE schemaname = 'public'
       AND tablename = 'templates'
       AND policyname = 'templates_admin_delete'
       AND cmd = 'DELETE'
       AND position('is_app_admin' in coalesce(qual, '')) > 0
  ) THEN
    RAISE EXCEPTION 'admin-only template mutation policies are incomplete';
  END IF;
END;
$advisor_regression$;
