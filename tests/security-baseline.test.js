"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const vm = require("node:vm");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const read = (relativePath) => fs.readFileSync(path.join(root, relativePath), "utf8");

const migration = read("supabase/migrations/008_security_hardening.sql");
const orderAccessMigration = read("supabase/migrations/009_order_access_rpcs.sql");
const privatePhotoMigration = read("supabase/migrations/010_private_gift_photos.sql");
const giftRuntimeMigration = read("supabase/migrations/011_gift_delivery_rate_limits_and_expiry.sql");
const cronFixMigration = read("supabase/migrations/012_fix_gift_delivery_cron_schedule.sql");
const advisorCleanupMigration = read("supabase/migrations/013_advisor_warning_cleanup.sql");
const notificationOutboxMigration = read("supabase/migrations/014_order_notification_outbox.sql");
const photoRetentionMigration = read("supabase/migrations/015_private_photo_retention_worker.sql");
const emailWorkerFunction = read("supabase/functions/send-order-email/index.ts");
const photoCleanupFunction = read("supabase/functions/cleanup-orphaned-gift-photos/index.ts");
const qualityWorkflow = read(".github/workflows/quality.yml");
const denoConfig = JSON.parse(read("deno.json"));
const giftContentFunction = read("supabase/functions/get-gift-content/index.ts");
const supabaseFunctionConfig = read("supabase/config.toml");
const mainFixed = read("js/main-fixed.js");
const bootstrapSchema = read("supabase_schema.sql");
const checkout = read("js/checkout.js");
const catalog = read("js/catalog.js");
const botFlow = read("js/bot-flow.js");
const tracking = read("js/tracking.js");
const admin = read("admin.html");
const payment = read("pasarela.js");
const paymentHtml = read("pasarela.html");
const legacyPersonalizerHtml = read("personalizar.html");
const serviceWorker = read("sw.js");
const emailFunction = read("supabase/functions/send-order-email/index.ts");
const giftDeliveryCore = read("js/cc-core.js");
const personalizer = read("personalizar.js");
const sqlFixture = read("tests/sql/supabase-fixture.sql");
const indexHtml = read("index.html");
const qrOffer = read("js/qr-offer.js");
const stylesheet = read("style.css");
const logoMark = read("logo-mark.svg");
const manifest = read("manifest.json");
const packageConfig = read("package.json");
const publicAssetChecker = read("scripts/check-public-assets.js");
const gitignore = read(".gitignore");
const ui = read("js/ui.js");
const config = read("js/config.js");
const errorHandler = read("js/error-handler.js");
const affiliates = read("js/affiliates.js");
const core = read("js/cc-core.js");


test("gift delivery CORS is allowlisted and the email worker rejects browser requests", () => {
  assert.ok(giftContentFunction.includes('"https://lovecode-mu.vercel.app"'));
  assert.ok(giftContentFunction.includes('Deno.env.get("ALLOWED_ORIGINS")'));
  assert.doesNotMatch(giftContentFunction, /https:\/\/lovecod\.netlify\.app/);
  assert.match(emailFunction, /req\.headers\.has\("origin"\)/);
  assert.match(emailFunction, /x-edge-secret/);
  assert.doesNotMatch(emailFunction, /Access-Control-Allow-Origin/);
});

test("expired gifts are blocked before the scheduled expiry job runs", () => {
  assert.match(giftRuntimeMigration, /CREATE OR REPLACE FUNCTION public\.get_gift_by_token/);
  assert.match(giftRuntimeMigration, /AND \(o\.expires_at IS NULL OR o\.expires_at > now\(\)\)/);
  assert.match(giftRuntimeMigration, /THEN 'expired'/);
  assert.match(giftRuntimeMigration, /JOIN pg_namespace AS n ON n\.oid = e\.extnamespace/);
  assert.match(giftRuntimeMigration, /%I\.job/);
  assert.match(giftRuntimeMigration, /%I\.schedule/);
  assert.match(giftRuntimeMigration, /%I\.unschedule/);
  assert.match(giftRuntimeMigration, /DELETE FROM private\.api_rate_limits/);
  assert.match(giftRuntimeMigration, /RETURN v_total_deleted/);
  assert.match(giftContentFunction, /get_gift_by_token/);
  assert.ok(giftContentFunction.includes('import { createClient } from "npm:@supabase/supabase-js@2.120.0";'));
  assert.ok(emailFunction.includes('import { createClient } from "npm:@supabase/supabase-js@2.120.0";'));
  assert.match(giftContentFunction, /Deno\.serve/);
  assert.match(emailFunction, /Deno\.serve/);
  assert.doesNotMatch(giftContentFunction, /deno\.land\/std@/);
  assert.doesNotMatch(emailFunction, /deno\.land\/std@/);
});

test("public gift delivery uses a server-side fixed-window rate limit", () => {
  assert.match(giftRuntimeMigration, /CREATE TABLE IF NOT EXISTS public\.gift_delivery_rate_limits/);
  assert.match(giftRuntimeMigration, /ALTER TABLE public\.gift_delivery_rate_limits ENABLE ROW LEVEL SECURITY/);
  assert.match(giftRuntimeMigration, /GRANT EXECUTE ON FUNCTION public\.consume_gift_delivery_rate_limit[\s\S]*?TO service_role/);
  assert.match(giftRuntimeMigration, /REVOKE ALL ON FUNCTION public\.consume_gift_delivery_rate_limit[\s\S]*?FROM PUBLIC, anon, authenticated/);
  assert.match(giftContentFunction, /consume_gift_delivery_rate_limit/);
  assert.match(giftContentFunction, /RATE_LIMIT_REQUESTS = 30/);
  assert.match(giftContentFunction, /name: "HMAC"/);
  assert.match(giftContentFunction, /"Retry-After"/);
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.consume_public_rpc_rate_limit/);
  assert.match(migration, /private\.api_rate_limit_secret/);
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.consume_public_rpc_rate_limit/);
  assert.match(migration, /consume_public_rpc_rate_limit\('create-order', 5, 60\)/);
  assert.match(migration, /consume_public_rpc_rate_limit\('validate-promo-code', 20, 60\)/);
  assert.match(read("tests/sql/security-regression.sql"), /test_gift_delivery_rate_limit/);
  assert.match(read("tests/sql/security-regression.sql"), /test_order_creation_rate_limit/);
  assert.match(read("tests/sql/security-regression.sql"), /test_promo_validation_rate_limit/);
});

test("public asset checker ignores browser-internal URL schemes", () => {
  const assetChecker = read("scripts/check-public-assets.js");
  assert.ok(assetChecker.includes("[a-z][a-z0-9+.-]*:"));
});

test("public asset checker ignores optional resources inside HTML comments", () => {
  const assetChecker = read("scripts/check-public-assets.js");
  assert.ok(assetChecker.includes("const activeHtml = html.replace("));
  assert.ok(assetChecker.includes("attributePattern.lastIndex = 0"));
});

test("PWA caches only the public app shell for offline startup", () => {
  const serviceWorker = read("sw.js");
  assert.ok(serviceWorker.includes("cc-v4.1.7"));
  const assetsStart = serviceWorker.indexOf("const STATIC_ASSETS = [");
  const assetsEnd = serviceWorker.indexOf("];", assetsStart);
  assert.ok(assetsStart >= 0 && assetsEnd > assetsStart);
  const staticAssets = serviceWorker.slice(assetsStart, assetsEnd);
  for (const asset of [
    "./index.html",
    "./manifest.json",
    "./favicon.svg",
    "./style.css?v=11",
    "./logo-mark.svg",
  ]) {
    assert.ok(staticAssets.includes(asset), `missing offline app-shell asset: ${asset}`);
  }
  assert.ok(serviceWorker.includes("const scopePath = new URL(self.registration.scope)"));
  assert.ok(serviceWorker.includes("url.pathname === scopePath"));
  assert.ok(serviceWorker.includes("${scopePath}index.html"));
  assert.ok(serviceWorker.includes("Personalized gifts, admin screens, and order/tracking documents"));
  assert.doesNotMatch(staticAssets, /personalizar|admin|tracking|pedido/i);
  const assetChecker = read("scripts/check-public-assets.js");
  assert.ok(assetChecker.includes("checkServiceWorker"));
  assert.ok(assetChecker.includes("checkHtmlLocalAssets"));
  assert.ok(assetChecker.includes("attributePattern.lastIndex = 0"));
  assert.ok(assetChecker.includes("Missing local HTML asset"));
  assert.ok(assetChecker.includes("html.replace(/<!--"));
});

test("migration CI matches the production PostgreSQL major version", () => {
  assert.match(qualityWorkflow, /image: postgres:17/);
  assert.equal(denoConfig.nodeModulesDir, "auto");
  assert.match(qualityWorkflow, /deno check supabase\/functions\/send-order-email\/index\.ts/);
  const migrationRunner = read("scripts/test-sql-migration.sh");
  const legacyMigrationNames = [
    "004_admin_rls_orders.sql",
    "005_admin_delete_insert_orders.sql",
    "006_search_order_function.sql",
    "007_rls_improvements_and_security.sql",
    "008_security_hardening.sql",
    "009_order_access_rpcs.sql",
    "010_private_gift_photos.sql",
    "011_gift_delivery_rate_limits_and_expiry.sql",
    "012_fix_gift_delivery_cron_schedule.sql",
    "013_advisor_warning_cleanup.sql",
  ];
  const legacyMigrationPositions = legacyMigrationNames.map((name) => migrationRunner.indexOf(name));
  assert.ok(legacyMigrationPositions.every((position) => position >= 0));
  assert.deepEqual(legacyMigrationPositions, [...legacyMigrationPositions].sort((a, b) => a - b));
});

test("all template pages include the shared personalization bridge", () => {
  const directories = fs.readdirSync(root, { withFileTypes: true }).filter(entry => entry.isDirectory());
  const templatePages = directories
    .map(entry => path.join(root, entry.name, "index.html"))
    .filter(file => fs.existsSync(file));
  assert.ok(templatePages.length >= 30, "expected at least 30 shipped gift templates");
  for (const file of templatePages) {
    const html = fs.readFileSync(file, "utf8");
    assert.match(html, /personalizar\.js/, path.relative(root, file));
  }
});

test("generated build traces and local Supabase state are ignored and untracked", () => {
  assert.match(gitignore, /^\.next\/$/m);
  assert.match(gitignore, /^supabase\/\.temp\/$/m);
  assert.doesNotMatch(bootstrapSchema, /\.next\/trace/);
  assert.doesNotMatch(bootstrapSchema, /supabase\/\.temp/);
});

test("homepage uses only the public aggregate counter", () => {
  assert.match(indexHtml, /id="statActivatedGifts"/);
  assert.match(config, /rpc\(['"]get_public_paid_order_count['"]\)/);
  assert.doesNotMatch(config, /from\(['"]orders['"]\)/);
  assert.ok(orderAccessMigration.includes("CREATE OR REPLACE FUNCTION public.get_public_paid_order_count"));
});

test("personalizer uses a single clean statement terminator after URL text processing", () => {
  assert.doesNotMatch(personalizer, /\}\);;/);
});

test("new customer gift photos are private and signed only after gift-token validation", () => {
  assert.match(privatePhotoMigration, /gift_photos_private[\s\S]*?public,[\s\S]*?false/);
  assert.match(privatePhotoMigration, /file_size_limit[\s\S]*?5242880/);
  assert.match(privatePhotoMigration, /CREATE POLICY gift_photos_private_insert/);
  assert.doesNotMatch(privatePhotoMigration, /CREATE POLICY gift_photos_private_(?:select|read)/i);
  assert.match(checkout, /from\('gift_photos_private'\)/);
  assert.match(checkout, /dynamicTexts\.flImgStorage = dataForm\.flImgStorageRef/);
  assert.doesNotMatch(checkout, /from\('user_uploads'\)[\s\S]{0,250}\.upload\(/);
  assert.match(giftDeliveryCore, /functions\.invoke\('get-gift-content'/);
  assert.match(giftContentFunction, /get_gift_by_token/);
  assert.match(giftContentFunction, /createSignedUrl/);
  assert.match(giftContentFunction, /PRIVATE_BUCKET = "gift_photos_private"/);
  assert.match(giftContentFunction, /PRIVATE_ASSET_PATTERN/);
  assert.match(giftContentFunction, /SUPABASE_SERVICE_ROLE_KEY/);
  assert.match(supabaseFunctionConfig, /\[functions\.get-gift-content\][\s\S]*?verify_jwt = false/);
});

test("PWA and Service Worker assets are checked automatically in CI", () => {
  const config = JSON.parse(packageConfig);
  assert.match(config.scripts.test, /check:public-assets/);
  assert.match(config.scripts["check:public-assets"], /check-public-assets\.js/);
  assert.match(publicAssetChecker, /STATIC_ASSETS/);
  assert.match(publicAssetChecker, /manifest\.icons/);
});

test("PWA manifest contains no references to missing screenshots", () => {
  assert.doesNotMatch(manifest, /"screenshots"\s*:/);
});

test("cron cleanup correction uses Supabase's cron schema and is replay-safe", () => {
  const migrationRunner = read("scripts/test-sql-migration.sh");
  const sqlFixture = read("tests/sql/supabase-fixture.sql");
  const cronRegression = read("tests/sql/cron-regression.sql");

  assert.match(cronFixMigration, /to_regclass\('cron\.job'\)/);
  assert.match(cronFixMigration, /to_regprocedure\('cron\.schedule\(text,text,text\)'\)/);
  assert.match(cronFixMigration, /to_regprocedure\('cron\.unschedule\(bigint\)'\)/);
  assert.match(cronFixMigration, /cleanup-gift-delivery-rate-limits/);
  assert.match(cronFixMigration, /17 \* \* \* \*/);
  assert.ok(
    cronFixMigration.indexOf("EXECUTE 'SELECT cron.unschedule") < cronFixMigration.indexOf("EXECUTE 'SELECT cron.schedule"),
    "existing job registrations are removed before scheduling one replacement"
  );
  assert.match(sqlFixture, /CREATE SCHEMA IF NOT EXISTS cron/);
  assert.match(migrationRunner, /012_fix_gift_delivery_cron_schedule\.sql[\s\S]*?012_fix_gift_delivery_cron_schedule\.sql/);
  assert.match(cronRegression, /expected exactly one cleanup cron job/);
  assert.match(cronRegression, /v_deleted <> 2/);
});

test("Supabase Advisor cleanup removes duplicate referral index and overlapping template SELECT policies", () => {
  const runner = read("scripts/test-sql-migration.sh");
  const regression = read("tests/sql/advisor-regression.sql");
  assert.match(sqlFixture, /CREATE INDEX IF NOT EXISTS idx_referrals_affiliate[\s\S]*?ON public\.referrals \(affiliate_id\)/);
  assert.match(advisorCleanupMigration, /DROP INDEX IF EXISTS public\.idx_referrals_affiliate/);
  assert.match(advisorCleanupMigration, /CREATE INDEX IF NOT EXISTS idx_referrals_affiliate_id/);
  assert.match(advisorCleanupMigration, /DROP POLICY IF EXISTS templates_admin_manage/);
  assert.match(advisorCleanupMigration, /templates_admin_insert/);
  assert.match(advisorCleanupMigration, /templates_admin_update/);
  assert.match(advisorCleanupMigration, /templates_admin_delete/);
  assert.match(regression, /exactly one authenticated SELECT policy/);
  assert.match(runner, /013_advisor_warning_cleanup\.sql[\s\S]*?013_advisor_warning_cleanup\.sql/);
});

test("order email outbox queues transactionally and retries with bounded idempotency", () => {
  const runner = read("scripts/test-sql-migration.sh");
  const regression = read("tests/sql/notification-outbox-regression.sql");
  assert.match(notificationOutboxMigration, /CREATE TABLE IF NOT EXISTS public\.order_notification_outbox/);
  assert.match(notificationOutboxMigration, /AFTER INSERT ON public\.orders/);
  assert.match(notificationOutboxMigration, /FOR UPDATE SKIP LOCKED/);
  assert.match(notificationOutboxMigration, /attempt_count < 5/);
  assert.match(notificationOutboxMigration, /GRANT EXECUTE ON FUNCTION public\.claim_order_notifications\(integer\) TO service_role/);
  assert.match(emailWorkerFunction, /x-edge-secret/);
  assert.match(emailWorkerFunction, /Idempotency-Key/);
  assert.match(emailWorkerFunction, /claim_order_notifications/);
  assert.match(emailWorkerFunction, /mark_order_notification_failed/);
  assert.match(supabaseFunctionConfig, /\[functions\.send-order-email\][\s\S]*?verify_jwt = false/);
  assert.match(regression, /pending orders must be queued exactly once/);
  assert.match(regression, /email outbox scheduler must be unique/);
  assert.match(runner, /014_order_notification_outbox\.sql[\s\S]*?014_order_notification_outbox\.sql/);
});

test("private photo retention is dry-run by default and targets only old unreferenced private objects", () => {
  const helper = read("supabase/functions/_shared/photo-retention.ts");
  const regression = read("tests/sql/photo-cleanup-regression.sql");
  const runner = read("scripts/test-sql-migration.sh");
  assert.match(photoRetentionMigration, /gift_photo_cleanup_url/);
  assert.match(photoRetentionMigration, /gift_photo_cleanup_api_key/);
  assert.match(photoRetentionMigration, /gift_photo_cleanup_enabled/);
  assert.match(photoCleanupFunction, /const RETENTION_DAYS = 90/);
  assert.match(photoCleanupFunction, /dry_run/);
  assert.match(photoCleanupFunction, /PHOTO_CLEANUP_ENABLED/);
  assert.match(photoCleanupFunction, /async function readSmallJson/);
  assert.equal(
    photoRetentionMigration.split("IF coalesce(v_enabled, '') <> 'true'").length - 1,
    2,
    "dispatch and scheduling both require the explicit Vault enable flag"
  );
  assert.match(photoCleanupFunction, /storage\.from\(PRIVATE_BUCKET\)\.remove/);
  assert.doesNotMatch(photoCleanupFunction, /user_uploads/);
  assert.match(helper, /collectPrivatePhotoReferences/);
  assert.match(helper, /isOldUnreferencedPhoto/);
  assert.match(regression, /photo cleanup scheduler must be unique and run weekly/);
  assert.match(runner, /015_private_photo_retention_worker\.sql[\s\S]*?015_private_photo_retention_worker\.sql/);
});

test("bootstrap schema embeds migrations 008–015 without drift", () => {
  const marker8 = "-- CORAZONCODIGO / LOVECODE — MIGRATION 008";
  const marker9 = "-- CORAZONCODIGO — MIGRATION 009";
  const marker10 = "-- CORAZONCODIGO — MIGRATION 010";
  const marker11 = "-- CORAZONCODIGO / LOVECODE — MIGRATION 011";
  const marker12 = "-- CORAZONCODIGO / LOVECODE — MIGRATION 012";
  const marker13 = "-- CORAZONCODIGO / LOVECODE — MIGRATION 013";
  const marker14 = "-- CORAZONCODIGO / LOVECODE — MIGRATION 014";
  const marker15 = "-- CORAZONCODIGO / LOVECODE — MIGRATION 015";
  const i8 = bootstrapSchema.lastIndexOf(marker8);
  const i9 = bootstrapSchema.lastIndexOf(marker9);
  const i10 = bootstrapSchema.lastIndexOf(marker10);
  const i11 = bootstrapSchema.lastIndexOf(marker11);
  const i12 = bootstrapSchema.lastIndexOf(marker12);
  const i13 = bootstrapSchema.lastIndexOf(marker13);
  const i14 = bootstrapSchema.lastIndexOf(marker14);
  const i15 = bootstrapSchema.lastIndexOf(marker15);
  const h8 = bootstrapSchema.lastIndexOf("-- ============================================================", i8);
  const h9 = bootstrapSchema.lastIndexOf("-- ============================================================", i9);
  const h10 = bootstrapSchema.lastIndexOf("-- ============================================================", i10);
  const h11 = bootstrapSchema.lastIndexOf("-- ============================================================", i11);
  const h12 = bootstrapSchema.lastIndexOf("-- ============================================================", i12);
  const h13 = bootstrapSchema.lastIndexOf("-- ============================================================", i13);
  const h14 = bootstrapSchema.lastIndexOf("-- ============================================================", i14);
  const h15 = bootstrapSchema.lastIndexOf("-- ============================================================", i15);
  assert.ok(i8 >= 0 && i9 > i8 && i10 > i9 && i11 > i10 && i12 > i11 && i13 > i12 && i14 > i13 && i15 > i14, "bootstrap schema contains migrations 008–015");
  assert.equal(bootstrapSchema.slice(h8, h9).trim(), migration.trim());
  assert.equal(bootstrapSchema.slice(h9, h10).trim(), orderAccessMigration.trim());
  assert.equal(bootstrapSchema.slice(h10, h11).trim(), privatePhotoMigration.trim());
  assert.equal(bootstrapSchema.slice(h11, h12).trim(), giftRuntimeMigration.trim());
  assert.equal(bootstrapSchema.slice(h12, h13).trim(), cronFixMigration.trim());
  assert.equal(bootstrapSchema.slice(h13, h14).trim(), advisorCleanupMigration.trim());
  assert.equal(bootstrapSchema.slice(h14, h15).trim(), notificationOutboxMigration.trim());
  assert.equal(bootstrapSchema.slice(h15).trim(), photoRetentionMigration.trim());
  assert.match(giftRuntimeMigration, /JOIN pg_namespace AS n ON n\.oid = e\.extnamespace/);
  assert.match(giftRuntimeMigration, /%I\.job/);
  assert.match(giftRuntimeMigration, /%I\.schedule/);
  assert.match(giftRuntimeMigration, /%I\.unschedule/);
});

test("orders require an admin role for direct table access", () => {
  assert.match(migration, /CREATE POLICY orders_admin_manage[\s\S]*?ON public\.orders FOR ALL TO authenticated[\s\S]*?is_app_admin\(\)/i);
  assert.doesNotMatch(migration, /ON public\.orders FOR SELECT TO anon/i);
  assert.doesNotMatch(migration, /orders_select_by_session[\s\S]*?USING\s*\(\s*TRUE\s*\)/i);
});

test("order audit records insert, update and delete operations", () => {
  assert.match(migration, /CREATE POLICY audit_log_admin_read[\s\S]*?public\.is_app_admin\(\)/);
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.log_order_changes/);
  assert.match(migration, /AFTER INSERT OR UPDATE OR DELETE ON public\.orders/);
  assert.ok(migration.includes("REVOKE ALL ON FUNCTION public.log_order_changes() FROM PUBLIC"));
  assert.match(migration, /old_values, new_values/);
  assert.match(migration, /auth\.uid\(\)::text/);
});

test("sensitive tables are admin-only", () => {
  for (const policy of [
    "CREATE POLICY affiliates_admin_manage",
    "CREATE POLICY referrals_admin_manage",
    "CREATE POLICY promo_codes_admin_manage",
    "CREATE POLICY free_tier_ips_admin_manage",
    "CREATE POLICY order_events_admin_manage"
  ]) {
    assert.ok(migration.includes(policy), policy);
  }
  assert.ok(migration.includes("CREATE POLICY frontend_errors_admin_read"));
  assert.ok(migration.includes("CREATE POLICY audit_log_admin_read"));
  assert.ok(migration.includes("ON public.frontend_errors FOR SELECT TO authenticated"));
  assert.ok(migration.includes("ON public.audit_log FOR SELECT TO authenticated"));
});

test("legacy privileged routines are removed or locked to trusted trigger/cron roles", () => {
  for (const fn of [
    "get_order_status_info(uuid)",
    "get_total_paid_orders()",
    "get_paid_orders_count()"
  ]) {
    assert.ok(migration.includes("DROP FUNCTION IF EXISTS public." + fn), fn);
  }
  for (const fn of [
    "expire_old_orders()",
    "log_order_changes()",
    "get_plan_duration_hours(text)",
    "set_expires_at_on_paid()",
    "set_expires_at_on_payment()",
    "set_expires_at_on_insert()"
  ]) {
    assert.ok(migration.includes("REVOKE ALL ON FUNCTION public." + fn + " FROM PUBLIC, anon, authenticated"), fn);
  }
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.expire_old_orders\(\)[\s\S]*?SECURITY DEFINER[\s\S]*?SET search_path = pg_catalog, public, pg_temp/);
  assert.match(migration, /CREATE OR REPLACE FUNCTION public\.set_expires_at_on_paid\(\)[\s\S]*?SECURITY INVOKER[\s\S]*?SET search_path = pg_catalog, public, pg_temp/);
  assert.ok(migration.includes("AND NEW.expires_at IS NULL"));
  assert.ok(migration.includes("REVOKE ALL ON TABLE public.affiliate_summary FROM PUBLIC, anon, authenticated"));
  assert.ok(migration.includes("REVOKE ALL ON TABLE public.orders_with_time_left FROM PUBLIC, anon, authenticated"));
});

test("PostgreSQL fixture uses valid dollar-quoted functions", () => {
  assert.ok(sqlFixture.includes("AS $"));
  assert.doesNotMatch(sqlFixture, /^AS \$(?:\s|SELECT|BEGIN)/m);
});

test("order audit trigger is defined with valid SQL function delimiters", () => {
  assert.ok(migration.includes("CREATE OR REPLACE FUNCTION public.log_order_changes()"));
  assert.ok(migration.includes("AS $$\nBEGIN"));
  assert.ok(migration.includes("CREATE TRIGGER orders_audit_trigger"));
});

test("database migration seeds the complete public template catalog", () => {
  const catalogSource = read("js/catalog.js");
  const catalogEntries = [...catalogSource.matchAll(/\{\s*id:\s*"([^"]+)"\s*,\s*name:\s*"([^"]+)"/g)];
  assert.equal(catalogEntries.length, 30);
  for (const [, slug, name] of catalogEntries) {
    assert.ok(migration.includes("('" + slug + "', '" + name + "')"), slug);
  }
  assert.ok(migration.includes("INTO v_template"));
  assert.ok(migration.includes("FROM public.templates AS t"));
  assert.ok(migration.includes("p_template_id <> v_template.id"));
  assert.ok(migration.includes("lower(trim(p_template_name)) <> lower(v_template.name)"));
});

test("security migration validates integrity constraints and adds supporting indexes", () => {
  assert.match(migration, /ADD CONSTRAINT check_price_range[\s\S]*?CHECK \(price >= 0 AND price <= 9999\) NOT VALID/);
  assert.match(migration, /ADD CONSTRAINT check_customer_name_length[\s\S]*?NOT VALID/);
  assert.match(migration, /ADD CONSTRAINT check_target_name_length[\s\S]*?NOT VALID/);
  assert.match(migration, /ADD CONSTRAINT check_referrals_count[\s\S]*?NOT VALID/);
  assert.match(migration, /ADD CONSTRAINT check_earned_amount[\s\S]*?NOT VALID/);
  for (const name of [
    "check_price_range",
    "check_customer_name_length",
    "check_target_name_length",
    "check_referrals_count",
    "check_earned_amount"
  ]) assert.match(migration, new RegExp("VALIDATE CONSTRAINT " + name));
  assert.match(migration, /CREATE INDEX IF NOT EXISTS idx_orders_template_name/);
  assert.match(migration, /CREATE INDEX IF NOT EXISTS idx_referrals_status/);
  assert.match(read("tests/sql/security-regression.sql"), /test_integrity_constraints/);
});

test("security migration creates its audit table and locks the legacy Pedidos table", () => {
  assert.match(migration, /CREATE TABLE IF NOT EXISTS public\.audit_log/);
  assert.match(migration, /ALTER TABLE public\."Pedidos" ENABLE ROW LEVEL SECURITY/);
  assert.match(migration, /REVOKE ALL ON TABLE public\."Pedidos" FROM PUBLIC, anon, authenticated/);
  assert.match(sqlFixture, /CREATE TABLE public\."Pedidos"/);
  assert.match(read("tests/sql/security-regression.sql"), /test_legacy_pedidos/);
});

test("legacy views use security invoker and remain unavailable to browser roles", () => {
  assert.ok(migration.includes("ALTER VIEW public.affiliate_summary SET (security_invoker = true)"));
  assert.ok(migration.includes("ALTER VIEW public.orders_with_time_left SET (security_invoker = true)"));
  assert.match(read("tests/sql/security-regression.sql"), /test_legacy_views/);
});

test("orders do not retain overlapping authenticated update policies", () => {
  assert.match(migration, /CREATE POLICY orders_admin_manage[\s\S]*?ON public\.orders FOR ALL TO authenticated/);
  assert.match(read("tests/sql/security-regression.sql"), /test_no_duplicate_order_update_policies/);
});

test("PostgreSQL checks fixed search_path for public SECURITY DEFINER functions", () => {
  assert.match(read("tests/sql/security-regression.sql"), /test_security_definer_search_paths/);
  assert.match(read("tests/sql/security-regression.sql"), /p\.prosecdef IS TRUE/);
  assert.match(read("tests/sql/security-regression.sql"), /setting LIKE 'search_path=%'/);
});

test("legacy personalizer and payment page use only secure order flows", () => {
  assert.match(legacyPersonalizerHtml, /rpc\(['"]create_order_secure['"]/);
  assert.doesNotMatch(legacyPersonalizerHtml, /\.from\(['"]orders['"]\)\s*\.insert\(/);
  assert.doesNotMatch(legacyPersonalizerHtml, /LC-\$\{Math\.random/);
  assert.match(legacyPersonalizerHtml, /pendingTrackingToken/);
  assert.match(legacyPersonalizerHtml, /\.storage\s*\.from\(['"]gift_photos_private['"]\)/);
  assert.match(legacyPersonalizerHtml, /storage:\/\/gift_photos_private\//);
  assert.doesNotMatch(legacyPersonalizerHtml, /storage\.from\(['"]user_uploads['"]\)/);
  assert.match(legacyPersonalizerHtml, /if \(plan\.foto && \(fotoStorageRef \|\| fotoUrl\)\)/);
  assert.match(legacyPersonalizerHtml, /currentPlan === 'ultra' \? \{ \.\.\.dynTxts, ultra_benefit: 'zip' \} : dynTxts/);
  assert.doesNotMatch(legacyPersonalizerHtml, /localStorage\.setItem\(['"]lastOrderId['"]/);
  assert.doesNotMatch(paymentHtml, /\.from\(['"]orders['"]\)/);
  assert.doesNotMatch(paymentHtml, /\.from\(['"]promo_codes['"]\)|redeem_promo_code/);
  assert.match(paymentHtml, /códigos promocionales se validan y consumen antes de crear el pedido/i);
  assert.doesNotMatch(paymentHtml, /Código privado de seguimiento/);
  assert.match(legacyPersonalizerHtml, /createdOrder\.price/);
  assert.match(migration, /'price', v_order\.price/);
  assert.match(payment, /urlParams\.get\(['"]orderReference['"]\)/);
  assert.match(paymentHtml, /id="lblOrderTotal"/);
});

test("public order lookup requires the private tracking token", () => {
  assert.match(migration, /tracking_token uuid DEFAULT gen_random_uuid\(\)/i);
  assert.match(migration, /WHERE o\.tracking_token::text = lower\(trim\(coalesce\(p_tracking_token/i);
  assert.match(migration, /CASE WHEN o\.status = 'paid' THEN o\.final_link ELSE NULL END/i);
  assert.match(migration, /DROP FUNCTION IF EXISTS public\.get_order_safe\(text\)/i);
  assert.match(tracking, /p_tracking_token:\s*trackingToken/);
  assert.doesNotMatch(tracking, /\.from\(['"]orders['"]\)/);
  assert.doesNotMatch(tracking, /get_order_safe/);
});

test("public gift sharing uses a separate, limited gift token", () => {
  assert.match(migration, /gift_token uuid DEFAULT gen_random_uuid\(\)/i);
  assert.ok(migration.includes("CREATE OR REPLACE FUNCTION public.get_gift_by_token"));
  assert.match(migration, /o\.gift_token::text = lower\(trim\(coalesce\(p_gift_token/i);
  assert.match(migration, /AND o\.status = 'paid'/);
  assert.ok(migration.includes("gift_token', v_order.gift_token"));
  assert.match(core, /functions\.invoke\(['"]get-gift-content['"]/);
  assert.match(giftContentFunction, /rpc\(['"]get_gift_by_token['"]/);
  assert.doesNotMatch(core, /get_order_safe|get_order_by_target_name/);
  assert.match(tracking, /giftUrl\.searchParams\.set\(['"]giftToken['"]/);
  assert.doesNotMatch(tracking, /orderId=/);
});

test("security migration has one transaction boundary", () => {
  assert.equal((migration.match(/\bBEGIN;/g) || []).length, 1);
  assert.equal((migration.match(/\bCOMMIT;/g) || []).length, 1);
});

test("server template seed matches the public catalog exactly", () => {
  const catalogIds = [...catalog.matchAll(/^        id: "([^"]+)",?\s*$/gm)].map(match => match[1]);
  const seededSlugs = [...migration.matchAll(/^  \('([^']+)',\s*'/gm)].map(match => match[1]);
  assert.equal(catalogIds.length, 30, "expected 30 catalog templates");
  assert.deepEqual(seededSlugs, catalogIds, "server template slugs must follow the same order and values as the storefront catalog");
});

test("obsolete Hub membership is not offered or routed as a checkout plan", () => {
  assert.doesNotMatch(indexHtml, /Membresía Hub|\$2\.50/);
  assert.doesNotMatch(checkout, /Membresía Hub|\$2\.50|\bhub\b/i);
  assert.doesNotMatch(admin, /\$2\.50|\bhub\b/i);
  assert.match(checkout, /selectedTier === 'unknown'/);
});

test("all customer order entry points use secure server creation", () => {
  assert.match(checkout, /\.rpc\(['"]create_order_secure['"]/);
  assert.match(botFlow, /\.rpc\(['"]create_order_secure['"]/);
  assert.doesNotMatch(checkout, /\.from\(['"]orders['"]\)\s*\.insert\(/);
  assert.doesNotMatch(checkout, /\.from\(['"]orders['"]\)\s*\.update\(/);
  assert.doesNotMatch(botFlow, /\.from\(['"]orders['"]\)\s*\.insert\(/);
  assert.doesNotMatch(botFlow, /\.from\(['"]orders['"]\)\s*\.update\(/);
});

test("coupon validation is performed by a server RPC", () => {
  assert.match(checkout, /\.rpc\(['"]validate_promo_code['"]/);
  assert.doesNotMatch(checkout, /\.from\(['"]promo_codes['"]\)/);
});

test("admin UI checks trusted app_metadata role before showing admin content", () => {
  assert.match(admin, /app_metadata\?\.role\s*!==\s*['"]admin['"]/);
  assert.match(admin, /app_metadata\?\.role\s*===\s*['"]admin['"]/);
});

test("checkout does not persist full internal order UUIDs in local storage", () => {
  assert.match(checkout, /localStorage\.setItem\('lastOrderReference', internalOrderReference\)/);
  assert.doesNotMatch(checkout, /localStorage\.setItem\(['"]lastOrderId['"]/);
  assert.match(payment, /localStorage\.getItem\('lastOrderReference'\)/);
  assert.doesNotMatch(payment, /localStorage\.getItem\(['"]lastOrderId['"]/);
});

test("legacy payment page cannot mark an order as paid from the browser", () => {
  assert.doesNotMatch(payment, /\.from\(['"]orders['"]\)[\s\S]{0,180}\.update\(\s*\{\s*status:\s*['"]paid['"]/i);
  assert.ok(payment.includes("Payment is NOT marked as paid from the browser"));
  assert.ok(payment.includes("verify the bank/PayPhone receipt"));
});

test("storefront uses compact SVG logo for critical branding", () => {
  assert.ok(logoMark.includes("<svg"));
  assert.match(logoMark, /viewBox="0 0 64 64"/);
  assert.match(indexHtml, /src="logo-mark\.svg" alt="CorazónCódigo"/);
  assert.match(indexHtml, /rel="icon" href="logo-mark\.svg"/);
  assert.doesNotMatch(indexHtml, /src="logo\.png" alt="CorazónCódigo"/);
});

test("service worker cache version and precache list match current critical assets", () => {
  assert.ok(serviceWorker.includes("cc-v4.1.7"));
  const assetsStart = serviceWorker.indexOf("const STATIC_ASSETS = [");
  const assetsEnd = serviceWorker.indexOf("];", assetsStart);
  assert.ok(assetsStart >= 0 && assetsEnd > assetsStart);
  const staticAssets = serviceWorker.slice(assetsStart, assetsEnd);
  for (const asset of [
    "./index.html",
    "./manifest.json",
    "./favicon.svg",
    "./style.css?v=11",
    "./logo-mark.svg",
  ]) {
    assert.ok(staticAssets.includes(asset));
  }
  assert.doesNotMatch(staticAssets, /personalizar|admin|tracking|pedido/i);
  assert.ok(indexHtml.includes("style.css?v=11"));
  assert.ok(indexHtml.includes("fonts.gstatic.com"));
  assert.ok(indexHtml.includes("PayPhone.jpeg") && indexHtml.includes('loading="lazy"'));
});

test("service worker does not store Supabase API responses", () => {
  const apiStart = serviceWorker.indexOf("Never cache API responses");
  const staticStart = serviceWorker.indexOf("CACHE-FIRST", apiStart);
  assert.ok(apiStart >= 0 && staticStart > apiStart);
  const apiBlock = serviceWorker.slice(apiStart, staticStart);
  assert.match(apiBlock, /respondWith\(fetch\(request\)\)/);
  assert.doesNotMatch(apiBlock, /caches\./);
  assert.match(serviceWorker, /url\.origin === self\.location\.origin/);
});

test("privileged email worker requires a server-only secret and stable provider idempotency", () => {
  assert.ok(emailFunction.includes("EDGE_SHARED_SECRET"));
  assert.match(emailFunction, /if \(!expectedSecret\)/);
  assert.match(emailFunction, /constantTimeEqual\(suppliedSecret, expectedSecret\)/);
  assert.ok(emailFunction.includes("escapeHtml"));
  assert.ok(emailFunction.includes("makeOrderNotificationIdempotencyKey"));
  assert.match(emailFunction, /Idempotency-Key/);
  assert.match(emailFunction, /claim_order_notifications/);
  assert.match(emailFunction, /mark_order_notification_sent/);
  assert.match(emailFunction, /mark_order_notification_failed/);
  assert.match(emailFunction, /Server-to-server requests only/);
});

test("browser no longer writes telemetry directly to protected tables", () => {
  assert.doesNotMatch(config, /from\(['"]order_events['"]\)/);
  assert.doesNotMatch(config, /from\(['"]frontend_errors['"]\)/);
  assert.doesNotMatch(errorHandler, /from\(['"]frontend_errors['"]\)/);
});

test("affiliate module no longer accesses protected tables from browser code", () => {
  assert.doesNotMatch(affiliates, /\.from\(['"]affiliates['"]\)/);
  assert.doesNotMatch(affiliates, /\.from\(['"]referrals['"]\)/);
  assert.match(affiliates, /temporarily_disabled/);
  assert.match(affiliates, /window\.renderAffiliateDashboard/);
});

test("bootstrap SQL embeds current migrations without copy drift", () => {
  const i8 = bootstrapSchema.lastIndexOf("CORAZONCODIGO / LOVECODE — MIGRATION 008");
  const h8 = bootstrapSchema.lastIndexOf("-- ============================================================", i8);
  const i9 = bootstrapSchema.lastIndexOf("CORAZONCODIGO — MIGRATION 009");
  const h9 = bootstrapSchema.lastIndexOf("-- ============================================================", i9);
  const i10 = bootstrapSchema.lastIndexOf("CORAZONCODIGO — MIGRATION 010");
  const h10 = bootstrapSchema.lastIndexOf("-- ============================================================", i10);
  const i11 = bootstrapSchema.lastIndexOf("CORAZONCODIGO / LOVECODE — MIGRATION 011");
  const h11 = bootstrapSchema.lastIndexOf("-- ============================================================", i11);
  const i12 = bootstrapSchema.lastIndexOf("CORAZONCODIGO / LOVECODE — MIGRATION 012");
  const h12 = bootstrapSchema.lastIndexOf("-- ============================================================", i12);
  const i13 = bootstrapSchema.lastIndexOf("CORAZONCODIGO / LOVECODE — MIGRATION 013");
  const h13 = bootstrapSchema.lastIndexOf("-- ============================================================", i13);
  const i14 = bootstrapSchema.lastIndexOf("CORAZONCODIGO / LOVECODE — MIGRATION 014");
  const h14 = bootstrapSchema.lastIndexOf("-- ============================================================", i14);
  const i15 = bootstrapSchema.lastIndexOf("CORAZONCODIGO / LOVECODE — MIGRATION 015");
  const h15 = bootstrapSchema.lastIndexOf("-- ============================================================", i15);

  assert.ok(h8 >= 0 && h9 > h8 && h10 > h9 && h11 > h10 &&
    h12 > h11 && h13 > h12 && h14 > h13 && h15 > h14 &&
    i15 > i14, "bootstrap includes migrations 008–015 in order");
  assert.equal(bootstrapSchema.slice(h8, h9).trim(), migration.trim());
  assert.equal(bootstrapSchema.slice(h9, h10).trim(), orderAccessMigration.trim());
  assert.equal(bootstrapSchema.slice(h10, h11).trim(), privatePhotoMigration.trim());
  assert.equal(bootstrapSchema.slice(h11, h12).trim(), giftRuntimeMigration.trim());
  assert.equal(bootstrapSchema.slice(h12, h13).trim(), cronFixMigration.trim());
  assert.equal(bootstrapSchema.slice(h13, h14).trim(), advisorCleanupMigration.trim());
  assert.equal(bootstrapSchema.slice(h14, h15).trim(), notificationOutboxMigration.trim());
  assert.equal(bootstrapSchema.slice(h15).trim(), photoRetentionMigration.trim());
});

test("homepage displays only an aggregate paid-order count", () => {
  assert.match(ui, /rpc\(['"]get_public_paid_order_count['"]/);
  assert.doesNotMatch(ui, /rpc\(['"]get_total_paid_orders['"]/);
  assert.doesNotMatch(ui, /animateCounter\(statsEl, 247/);
  assert.ok(orderAccessMigration.includes("CREATE OR REPLACE FUNCTION public.get_public_paid_order_count"));
  assert.ok(orderAccessMigration.includes("GRANT EXECUTE ON FUNCTION public.get_public_paid_order_count() TO anon, authenticated"));
});

test("generic campaign QR opens the free-gift offer without attribution", () => {
  assert.match(indexHtml, /id="qrOfferBanner"/);
  assert.match(indexHtml, /js\/qr-offer\.js/);
  assert.match(qrOffer, /params\.get\('promo'\)/);
  assert.match(qrOffer, /'regalo'/);
  assert.match(qrOffer, /data-cat="Gratis"/);
  assert.match(qrOffer, /banner\.hidden = false/);
  assert.doesNotMatch(checkout, /params\.get\('qr'\)/);
  assert.doesNotMatch(botFlow, /params\.get\('qr'\)/);

  const runOffer = (search) => {
    const banner = { hidden: true };
    let clickHandler;
    let freeFilterClicks = 0;
    const cta = {
      addEventListener(eventName, handler) {
        if (eventName === "click") clickHandler = handler;
      },
    };
    const context = {
      URLSearchParams,
      window: { location: { search } },
      document: {
        getElementById(id) {
          if (id === "qrOfferBanner") return banner;
          if (id === "qrOfferCta") return cta;
          return null;
        },
        querySelector(selector) {
          assert.equal(selector, '.filter-btn[data-cat="Gratis"]');
          return { click() { freeFilterClicks += 1; } };
        },
      },
    };

    vm.runInNewContext(qrOffer, context);
    return {
      banner,
      clickHandler,
      getFreeFilterClicks: () => freeFilterClicks,
    };
  };

  const validOffer = runOffer("?promo=%20REGALO%20");
  assert.equal(validOffer.banner.hidden, false, "valid promo reveals the offer");
  assert.equal(typeof validOffer.clickHandler, "function", "CTA receives a click handler");
  assert.equal(validOffer.getFreeFilterClicks(), 0, "filter stays unchanged before CTA click");
  validOffer.clickHandler();
  assert.equal(validOffer.getFreeFilterClicks(), 1, "CTA activates the free catalog filter");

  const invalidOffer = runOffer("?promo=otro");
  assert.equal(invalidOffer.banner.hidden, true, "unrelated promo does not reveal the offer");
  assert.equal(invalidOffer.clickHandler, undefined, "unrelated promo does not bind the CTA");
});

test("SECURITY DEFINER functions pin pg_catalog before public in the search path", () => {
  for (const [name, sql] of [
    ["migration 008", migration],
    ["migration 009", orderAccessMigration]
  ]) {
    assert.doesNotMatch(sql, /SET search_path = public, pg_temp/, name);
    assert.match(sql, /SET search_path = pg_catalog, public, pg_temp|SET search_path = pg_catalog, public/, name);
  }
});

test("both customer photo upload flows use only private bucket UUID paths", () => {
  for (const [name, source] of [["checkout", checkout], ["quick builder", botFlow]]) {
    assert.match(source, /from\(['"]gift_photos_private['"]\)/, name);
    assert.match(source, /gift_photo_\$\{uploadId\}/, name);
    assert.match(source, /bytes\[6\].*0x40/, name);
    assert.match(source, /bytes\[8\].*0x80/, name);
    assert.doesNotMatch(source, /getPublicUrl|from\(['"]user_uploads['"]\)/, name);
  }
  assert.match(checkout, /dynamicTexts\.flImgStorage\s*=\s*dataForm\.flImgStorageRef/);
  assert.match(botFlow, /dynamicTexts\.flImgStorage\s*=\s*imagenPrivadaRef/);
});

test("private photo storage is non-public, bounded and unreadable anonymously", () => {
  assert.match(privatePhotoMigration, /'gift_photos_private',[\s\S]*?false,[\s\S]*?5242880/);
  assert.match(privatePhotoMigration, /ARRAY\['image\/jpeg', 'image\/png', 'image\/webp', 'image\/gif'\]/);
  assert.match(privatePhotoMigration, /CREATE POLICY gift_photos_private_insert/);
  assert.doesNotMatch(privatePhotoMigration, /CREATE POLICY gift_photos_private_select/);
  assert.doesNotMatch(privatePhotoMigration, /FOR SELECT TO anon|FOR ALL TO anon/);
  assert.match(migration, /DROP POLICY IF EXISTS "Permitir subidas publicas" ON storage\.objects/);
  assert.doesNotMatch(migration, /CREATE POLICY "Permitir subida controlada a user_uploads"/);
  assert.match(read("tests/sql/security-regression.sql"), /legacy public bucket must not accept anonymous uploads/);
});

test("aggregate paid-order RPC uses valid dollar-quoted SQL", () => {
  const aggregateStart = orderAccessMigration.indexOf("CREATE OR REPLACE FUNCTION public.get_public_paid_order_count");
  const aggregateEnd = orderAccessMigration.indexOf("REVOKE ALL ON FUNCTION public.get_public_paid_order_count", aggregateStart);
  const aggregateFunction = orderAccessMigration.slice(aggregateStart, aggregateEnd);
  assert.ok(aggregateFunction.includes("AS $"));
  assert.ok(aggregateFunction.includes("$;"));
  assert.match(aggregateFunction, /^AS \$\$/m);
  assert.match(aggregateFunction, /^\$\$/m);
});

test("Ultra approval requires the benefit selected by the customer and a ZIP link when applicable", () => {
  const approval = orderAccessMigration.slice(
    orderAccessMigration.indexOf("CREATE OR REPLACE FUNCTION public.admin_approve_order"),
    orderAccessMigration.indexOf("CREATE OR REPLACE FUNCTION public.admin_revoke_order")
  );
  assert.ok(approval.includes("v_order.dynamic_texts ->> 'ultra_benefit'"));
  assert.ok(approval.includes("Se requiere un enlace ZIP HTTPS"));
  assert.ok(approval.includes("p_zip_url !~* '^https://'"));
});

test("Ultra hosting tracker exposes the private-token-derived gift link for manual delivery", () => {
  const start = tracking.indexOf("if (isUltra && benefit === 'hosting')");
  const end = tracking.indexOf("} else if (isUltra)", start);
  assert.ok(start >= 0 && end > start, "Ultra hosting delivery branch exists");
  const hostingBranch = tracking.slice(start, end);
  assert.match(hostingBranch, /safeFullLink/);
  assert.match(hostingBranch, /id="finalLink"/);
  assert.match(hostingBranch, /id="btnCopyGiftLink"/);
  assert.match(hostingBranch, /data-qr-url/);
});

test("manual admin approval requires confirmation that payment is credited", () => {
  assert.match(admin, /dinero se acreditó en tu cuenta bancaria o PayPhone/);
  assert.match(admin, /comprobante enviado por WhatsApp no demuestra por sí solo el pago/);
  assert.match(admin, /app_metadata\?\.role\s*!==\s*['"]admin['"]/);
});

test("admin can fulfill prepaid Ultra ZIP orders without exposing download URLs", () => {
  assert.match(orderAccessMigration, /CREATE OR REPLACE FUNCTION public\.admin_set_order_zip/);
  assert.match(orderAccessMigration, /zip_ready boolean/);
  assert.match(admin, /attachOrderZip/);
  assert.ok(sqlFixture.includes("PROMOULTRA1"));
  assert.ok(sqlFixture.includes("PROMOULTRA1"));
  assert.ok(sqlFixture.includes("'ultra', false"));
});


test("order access is role-checked and returns minimized projections", () => {
  assert.match(orderAccessMigration, /REVOKE ALL ON TABLE public\.orders FROM PUBLIC, anon, authenticated/);
  assert.match(orderAccessMigration, /CREATE FUNCTION public\.admin_list_orders/);
  assert.match(orderAccessMigration, /IF NOT public\.is_app_admin\(\) THEN/);
  assert.match(orderAccessMigration, /REVOKE ALL ON FUNCTION public\.admin_approve_order/);
  assert.match(orderAccessMigration, /REVOKE ALL ON FUNCTION public\.admin_revoke_order/);
  assert.match(orderAccessMigration, /REVOKE ALL ON FUNCTION public\.admin_delete_order/);
  assert.doesNotMatch(orderAccessMigration, /SELECT o\.\*/);
  assert.match(admin, /rpc\('admin_list_orders'/);
  assert.match(admin, /rpc\('admin_approve_order'/);
  assert.match(admin, /rpc\('admin_revoke_order'/);
  assert.match(admin, /rpc\('admin_delete_order'/);
  assert.doesNotMatch(admin, /\.from\(['"]orders['"]\)/);
});
test("personalizer validates dynamic text URL keys before DOM lookup", () => {
  assert.ok(personalizer.includes("const targetId = key.slice(4)"));
  assert.ok(personalizer.includes("if (!/^[a-zA-Z0-9_-]{1,80}$/.test(targetId)) return;"));
  assert.ok(personalizer.includes("getElementsByClassName(targetId)"));
  assert.ok(personalizer.includes("byId.textContent = params[key]"));
  assert.ok(personalizer.includes("el.textContent = params[key]"));
});
test("personalizer restricts external media to HTTPS", () => {
  assert.match(personalizer, /parsed\.protocol === 'https:'/);
  assert.match(personalizer, /e\.origin !== window\.location\.origin/);
});

test("gift delivery bounds streamed request bodies and rejects non-object JSON", () => {
  assert.match(giftContentFunction, /const MAX_REQUEST_BYTES = 2048/);
  assert.match(giftContentFunction, /req\.body\?\.getReader\(\)/);
  assert.match(giftContentFunction, /totalBytes > MAX_REQUEST_BYTES/);
  assert.match(giftContentFunction, /parsed === null \|\| typeof parsed !== "object" \|\| Array\.isArray\(parsed\)/);
  assert.match(giftContentFunction, /error instanceof RequestTooLargeError/);
});

test("admin promo error messages are escaped before entering HTML", () => {
  assert.match(admin, /No se pudo guardar en BD: \$\{escapeAdminHtml\(error\.message\)\}/);
  assert.match(admin, /function escapeAdminHtml\(value\)/);
});

test("every catalog experience has a local preview thumbnail", () => {
  const templatePaths = [
    ...catalog.matchAll(/\bpath\s*:\s*(["'])([^"']+index\.html)\1/g),
  ].map(match => match[2]);
  const uniqueTemplatePaths = [...new Set(templatePaths)];

  assert.ok(uniqueTemplatePaths.length >= 30, "expected at least 30 catalog templates");
  for (const templatePath of uniqueTemplatePaths) {
    const thumbnailPath = templatePath.replace(/index\.html$/, "thumb.png");
    assert.ok(
      fs.existsSync(path.join(root, thumbnailPath)),
      "missing catalog thumbnail: " + thumbnailPath
    );
  }
  assert.match(publicAssetChecker, /checkCatalogThumbnails/);
});


test("Vercel deployment preserves global security and private-page headers", () => {
  const config = JSON.parse(read("vercel.json"));
  const globalRule = config.headers.find(rule => rule.source === "/(.*)");
  assert.ok(globalRule, "global response security headers must be configured for Vercel");
  const headers = new Map(globalRule.headers.map(header => [header.key.toLowerCase(), header.value]));
  assert.match(headers.get("strict-transport-security") || "", /max-age=31536000/);
  assert.equal(headers.get("x-content-type-options"), "nosniff");
  assert.equal(headers.get("referrer-policy"), "strict-origin-when-cross-origin");
  assert.equal(headers.get("x-frame-options"), "SAMEORIGIN");
  assert.equal(headers.get("permissions-policy"), "camera=(), microphone=(), geolocation=()");

  for (const page of [
    "admin.html", "personalizar.html", "pasarela.html", "pasarela-debug.html",
    "test-pasarela.html", "test-bancos-simple.html", "index_prev.html",
  ]) {
    const rule = config.headers.find(item => item.source === "/" + page);
    assert.ok(rule, page + " must have a Vercel noindex rule");
    assert.ok(rule.headers.some(item => item.key.toLowerCase() === "x-robots-tag" && item.value === "noindex, nofollow"));
  }

  const admin = config.headers.find(item => item.source === "/admin.html");
  assert.ok(admin.headers.some(item => item.key.toLowerCase() === "cache-control" && item.value === "no-store"));
});
