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
