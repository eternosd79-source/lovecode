#!/usr/bin/env bash
set -euo pipefail

if [[ -z "${DATABASE_URL:-}" ]]; then
  echo "DATABASE_URL is required for the migration regression test." >&2
  exit 1
fi

psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/supabase-fixture.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/008_security_hardening.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/009_restaurant_partners.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/010_order_access_rpcs.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/011_private_gift_photos.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/012_gift_expiry_guard.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f supabase/migrations/013_campaign_analytics.sql
psql "$DATABASE_URL" -v ON_ERROR_STOP=1 -f tests/sql/security-regression.sql

echo "Supabase-like PostgreSQL security migration checks passed."
