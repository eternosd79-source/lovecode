#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${DATABASE_URL:-}" ]]; then
  echo "DATABASE_URL is required for the migration regression test." >&2
  exit 1
fi

# Fail closed: the fixture and migrations must never run against a remote database.
node scripts/assert-local-database-url.js

psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/supabase-fixture.sql
# Exercise the historical migration path that previously collided in Supabase Preview.
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/004_admin_rls_orders.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/005_admin_delete_insert_orders.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/006_search_order_function.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/007_rls_improvements_and_security.sql

psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/008_security_hardening.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/009_order_access_rpcs.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/010_private_gift_photos.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/011_gift_delivery_rate_limits_and_expiry.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/security-regression.sql
# The correction is intentionally applied twice: the named cron job must
# remain singular and keep the expected schedule after a repeated migration.
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/012_fix_gift_delivery_cron_schedule.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/012_fix_gift_delivery_cron_schedule.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/cron-regression.sql

# Remove duplicate referral indexing and overlapping template SELECT policies.
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/013_advisor_warning_cleanup.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/013_advisor_warning_cleanup.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/advisor-regression.sql

# Transactional order notification outbox: retries, access control and idempotent dispatch.
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/014_order_notification_outbox.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/014_order_notification_outbox.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/notification-outbox-regression.sql

# Private photo retention: opt-in worker and reference-safe 90-day policy.
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/015_private_photo_retention_worker.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/015_private_photo_retention_worker.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/photo-cleanup-regression.sql
# Gift delivery: short public codes, private preview, 60-minute receipt window and manual review.
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261216000000_gift_delivery_lifecycle.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261216000000_gift_delivery_lifecycle.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/gift-delivery-regression.sql

# Retire the removed Boulevard template without breaking historical order references.
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -c "INSERT INTO public.templates (slug, name) VALUES ('boulevard', 'Boulevard Pareja') ON CONFLICT (slug) DO NOTHING;"
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261217000000_remove_boulevard_template.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/20261217000000_remove_boulevard_template.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -c "DO \$\$ BEGIN IF EXISTS (SELECT 1 FROM public.templates WHERE slug = 'boulevard') THEN RAISE EXCEPTION 'Boulevard template should be removed when no historical orders reference it'; END IF; END \$\$;"


echo "Supabase-like PostgreSQL 17 security, notification and photo retention checks passed."
