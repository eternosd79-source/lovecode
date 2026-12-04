"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const read = (relativePath) => fs.readFileSync(path.join(root, relativePath), "utf8");

const migration = read("supabase/migrations/008_security_hardening.sql");
const restaurantMigration = read("supabase/migrations/009_restaurant_partners.sql");
const orderAccessMigration = read("supabase/migrations/010_order_access_rpcs.sql");
const privatePhotoMigration = read("supabase/migrations/011_private_gift_photos.sql");
const giftExpiryMigration = read("supabase/migrations/012_gift_expiry_guard.sql");
const campaignMetricsMigration = read("supabase/migrations/013_campaign_analytics.sql");
const campaignEventFunction = read("supabase/functions/track-campaign-event/index.ts");
const campaignTracker = read("js/campaign-analytics.js");
const campaignPrivacy = read("privacidad.html");
const qualityWorkflow = read(".github/workflows/quality.yml");
const giftContentFunction = read("supabase/functions/get-gift-content/index.ts");
const supabaseFunctionConfig = read("supabase/config.toml");
const restaurantDashboard = read("js/restaurant-dashboard.js");
const restaurantAdmin = read("js/restaurant-admin.js");
const restaurantAdminHtml = read("restaurant-admin.html");
const restaurantDashboardHtml = read("restaurant-dashboard.html");
const headers = read("_headers");
const restaurantContext = read("js/restaurant-context.js");
const bootstrapSchema = read("supabase_schema.sql");
const checkout = read("js/checkout.js");
const preview = read("js/preview.js");
const catalog = read("js/catalog.js");
const botFlow = read("js/bot-flow.js");
const tracking = read("js/tracking.js");
const admin = read("admin.html");
const payment = read("pasarela.js");
const serviceWorker = read("sw.js");
const emailFunction = read("supabase/functions/send-order-email/index.ts");
const giftDeliveryCore = read("js/cc-core.js");
const personalizer = read("personalizar.js");
const legacyCustomizer = read("personalizar.html");
const mainInitializer = read("js/main-fixed.js");
const sqlFixture = read("tests/sql/supabase-fixture.sql");
const indexHtml = read("index.html");
const landingHtml = read("regalo-gratis.html");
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

test("homepage promotes the B2C QR gift campaign without selling restaurant software", () => {
  const giftLanding = read("regalo-gratis.html");
  const printableQrPoster = read("cartel-qr-restaurante.html");
  const initializer = read("js/main-fixed.js");

  assert.ok(indexHtml.includes("regalo-gratis.html"));
  assert.ok(indexHtml.includes("Gratis (24h)"));
  assert.ok(!indexHtml.includes("PROPUESTA B2B: REGALOS DIGITALES EN RESTAURANTES"));
  assert.ok(giftLanding.includes("Ver regalos gratuitos"));
  assert.ok(giftLanding.includes("utm_campaign"));
  assert.ok(printableQrPoster.includes("utm_source=restaurante"));
  assert.ok(printableQrPoster.includes("new QRCode"));
  assert.ok(initializer.includes("pageParams.get('categoria')"));
  assert.ok(initializer.includes("button.dataset.cat"));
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

test("bootstrap schema embeds migrations 008–013 without drift", () => {
  const markers = [
    "-- CORAZONCODIGO / LOVECODE — MIGRATION 008",
    "-- CORAZONCODIGO — MIGRATION 009",
    "-- CORAZONCODIGO — MIGRATION 010",
    "-- CORAZONCODIGO — MIGRATION 011",
    "-- CORAZONCODIGO — MIGRATION 012",
    "-- CORAZONCODIGO — MIGRATION 013"
  ];
  const indexes = markers.map(marker => bootstrapSchema.lastIndexOf(marker));
  const headers = indexes.map(index => bootstrapSchema.lastIndexOf("-- ============================================================", index));
  assert.ok(indexes.every((index, position) => index >= 0 && (position === 0 || index > indexes[position - 1])),
    "bootstrap schema contains migrations 008–013");
  const sections = [migration, restaurantMigration, orderAccessMigration, privatePhotoMigration, giftExpiryMigration, campaignMetricsMigration];
  for (let position = 0; position < sections.length; position += 1) {
    const endIndex = position + 1 < headers.length ? headers[position + 1] : bootstrapSchema.length;
    assert.equal(bootstrapSchema.slice(headers[position], endIndex).trim(), sections[position].trim());
  }
});
test("free catalog experiences create personalized orders instead of static template links", () => {
  assert.match(catalog, /class="btn-create-free"/);
  assert.doesNotMatch(catalog, /class="btn-copiar-link"/);
  assert.doesNotMatch(catalog, /class="btn-qr-direct"/);
  assert.ok(preview.includes("document.querySelectorAll('.btn-create-free')"));
  assert.ok(preview.includes("activeTemplateInfo = activePreviewModel"));
  assert.ok(checkout.includes("freeRadio.checked = true"));
  assert.ok(checkout.includes("grpTextosBase.style.display = 'block'"));
  assert.ok(checkout.includes("recipientName.length < 2"));
  assert.ok(checkout.includes("p_target_name: dataForm.targetName"));
  assert.ok(indexHtml.includes('id="inpRecipientName"'));
});

test("free gift success delivers a separate public gift token and a share QR", () => {
  assert.ok(checkout.includes("order?.gift_token"));
  assert.ok(checkout.includes("giftUrl.searchParams.set('giftToken', giftToken)"));
  assert.ok(checkout.includes("btnWhatsAppFreeGift"));
  assert.ok(checkout.includes("btnDownloadFreeGiftQr"));
  assert.ok(checkout.includes("setupFreeGiftShare(order)"));
  assert.ok(indexHtml.includes('id="freeGiftSharePanel"'));
  assert.ok(indexHtml.includes('id="freeGiftQr"'));
  assert.ok(checkout.includes("tracking_token"));
  assert.ok(checkout.includes("gift_token"));
});

test("gift token resolver denies links after their stored expiry timestamp", () => {
  assert.match(giftExpiryMigration, /o\.status = 'paid'/);
  assert.match(giftExpiryMigration, /o\.expires_at IS NULL OR o\.expires_at > now\(\)/);
  assert.match(giftExpiryMigration, /SECURITY DEFINER/);
  assert.ok(giftExpiryMigration.includes("GRANT EXECUTE ON FUNCTION public.get_gift_by_token(text) TO anon, authenticated"));
  const migrationScript = read("scripts/test-sql-migration.sh");
  const sqlRegression = read("tests/sql/security-regression.sql");
  assert.ok(migrationScript.includes("supabase/migrations/012_gift_expiry_guard.sql"));
  assert.ok(sqlRegression.includes("test_gift_expiration_guard"));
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
  assert.equal(catalogEntries.length, 32);
  for (const [, slug, name] of catalogEntries) {
    assert.ok(migration.includes("('" + slug + "', '" + name + "')"), slug);
  }
  assert.ok(migration.includes("INTO v_template"));
  assert.ok(migration.includes("FROM public.templates AS t"));
  assert.ok(migration.includes("p_template_id <> v_template.id"));
  assert.ok(migration.includes("lower(trim(p_template_name)) <> lower(v_template.name)"));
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
  assert.equal(catalogIds.length, 32, "expected 32 catalog templates");
  assert.deepEqual(seededSlugs, catalogIds, "server template slugs must follow the same order and values as the storefront catalog");
});

test("obsolete Hub membership is not offered or routed as a checkout plan", () => {
  assert.doesNotMatch(indexHtml, /Membresía Hub|\$2\.50/);
  assert.doesNotMatch(checkout, /Membresía Hub|\$2\.50|\bhub\b/i);
  assert.doesNotMatch(admin, /\$2\.50|\bhub\b/i);
  assert.match(checkout, /selectedTier === 'unknown'/);
});

test("legacy customizer redirects to the server-secure checkout", () => {
  assert.ok(legacyCustomizer.includes("window.location.replace(target.href)"));
  assert.match(legacyCustomizer, /searchParams\.set\(['"]checkout['"]/);
  assert.doesNotMatch(legacyCustomizer, /\.from\(['"]orders['"]\)\s*\.insert\(/);
  assert.ok(mainInitializer.includes("requestedCheckoutId"));
});

test("catalog purchase buttons use the secure checkout wizard", () => {
  assert.match(catalog, /class="btn-comprar" data-id=/);
  assert.match(preview, /event\.currentTarget/);
  assert.match(preview, /openCheckoutWizard\(template\.name\)/);
  assert.doesNotMatch(catalog, /href="personalizar\.html\?t=/);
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
  assert.ok(serviceWorker.includes("cc-v4.2.0"));
  assert.ok(serviceWorker.includes("/style.css?v=8"));
  assert.ok(serviceWorker.includes("/logo-mark.svg"));
  assert.doesNotMatch(serviceWorker, /\/index\.html|\/manifest\.json|\/style\.css\?v=3/);
  assert.match(indexHtml, /style\.css\?v=8/);
  assert.match(indexHtml, /fonts\.gstatic\.com/);
  assert.match(indexHtml, /PayPhone\.jpeg["'][^>]*loading="lazy"/);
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

test("privileged email function requires a server-only secret", () => {
  assert.ok(emailFunction.includes("EDGE_SHARED_SECRET"));
  assert.ok(emailFunction.includes("if (!edgeSecret)"));
  assert.match(emailFunction, /constantTimeEqual\(incomingSecret, edgeSecret\)/);
  assert.match(emailFunction, /function escapeHtml/);
  assert.ok(emailFunction.includes("Server notification is not configured"));
  assert.match(emailFunction, /jsonResponse\(\{ error: "Server notification is not configured" \}, 503, origin\)/);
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

test("restaurant QR banner renders restaurant, table and campaign labels as text", () => {
  assert.match(indexHtml, /id="restaurantContextCampaign"/);
  assert.match(restaurantContext, /campaignNode\.textContent = context\.campaign_label/);
  assert.match(restaurantContext, /nameNode\.textContent = 'Una experiencia de ' \+ context\.restaurant_name/);
});

test("restaurant QR token is carried by both customer order entry points", () => {
  assert.match(checkout, /restaurant_qr_token\s*=\s*restaurantQrToken/);
  assert.match(botFlow, /restaurant_qr_token\s*=\s*restaurantQrToken/);
  assert.match(restaurantContext, /rpc\('get_restaurant_context'/);
  assert.match(restaurantContext, /waitForSupabaseClient/);
});

test("restaurant manager dashboard is read-only, noindex and tenant-scoped", () => {
  assert.match(restaurantDashboardHtml, /name="robots" content="noindex, nofollow"/);
  assert.match(restaurantDashboardHtml, /restaurant-dashboard\.js/);
  assert.match(headers, /\/restaurant-dashboard\.html[\s\S]*?Cache-Control: no-store[\s\S]*?X-Robots-Tag: noindex, nofollow/);
  assert.match(restaurantDashboard, /app_metadata\?\.role/);
  assert.match(restaurantDashboard, /role !== 'restaurant_manager'/);
  assert.match(restaurantDashboard, /rpc\('get_restaurant_orders'/);
  assert.match(restaurantDashboard, /\.eq\('id', restaurantId\)/);
  assert.doesNotMatch(restaurantDashboard, /\.from\(['"]orders['"]\)/);
  assert.doesNotMatch(restaurantDashboard, /service_role|sb_secret/i);
});

test("global admin can manage restaurants and QR without browser service-role secrets", () => {
  assert.match(admin, /restaurant-admin\.html/);
  assert.match(restaurantAdminHtml, /name="robots" content="noindex, nofollow"/);
  assert.match(restaurantAdminHtml, /restaurant-admin\.js/);
  assert.match(headers, /\/restaurant-admin\.html[\s\S]*?Cache-Control: no-store[\s\S]*?X-Robots-Tag: noindex, nofollow/);
  assert.match(restaurantAdmin, /app_metadata\?\.role\s*!==\s*'admin'/);
  assert.match(restaurantAdmin, /from\('restaurants'\)\.insert/);
  assert.match(restaurantAdmin, /from\('restaurant_qr_codes'\)\.insert/);
  assert.match(restaurantAdmin, /from\('restaurant_qr_codes'\)[\s\S]*?\.update\(\{ active:/);
  assert.match(restaurantAdmin, /makeManagerSql/);
  assert.doesNotMatch(restaurantAdmin, /service_role|sb_secret|auth\.admin/);
});

test("global admin can pause and reactivate a restaurant", () => {
  assert.match(restaurantAdmin, /restaurant\.status === 'active' \? 'paused' : 'active'/);
  assert.match(restaurantAdmin, /\.update\(\{ status: nextStatus \}\)/);
  assert.match(restaurantMigration, /r\.status = 'active'/);
});

test("restaurant managers can download QR images from their own dashboard", () => {
  assert.match(restaurantDashboard, /toDataURL\('image\/png'\)/);
  assert.match(restaurantDashboard, /link\.download = 'corazoncodigo-qr-/);
  assert.match(restaurantDashboard, /navigator\.clipboard\.writeText/);
});

test("restaurant managers never receive direct order table access", () => {
  assert.match(restaurantMigration, /app_metadata[^\n]*restaurant_id/);
  assert.ok(restaurantMigration.includes("public.is_restaurant_manager(restaurant_id)"));
  assert.ok(restaurantMigration.includes("public.is_restaurant_manager(id)"));
  assert.ok(restaurantMigration.includes("GRANT SELECT, INSERT, UPDATE, DELETE ON public.restaurants TO authenticated"));
  assert.doesNotMatch(restaurantMigration, /GRANT SELECT ON public\.orders TO authenticated/);
  assert.ok(restaurantMigration.includes("REVOKE ALL ON FUNCTION public.attach_restaurant_qr_attribution() FROM PUBLIC, anon, authenticated"));
});

test("homepage displays only an aggregate paid-order count", () => {
  assert.match(ui, /rpc\(['"]get_public_paid_order_count['"]/);
  assert.doesNotMatch(ui, /rpc\(['"]get_total_paid_orders['"]/);
  assert.doesNotMatch(ui, /animateCounter\(statsEl, 247/);
  assert.ok(orderAccessMigration.includes("CREATE OR REPLACE FUNCTION public.get_public_paid_order_count"));
  assert.ok(orderAccessMigration.includes("GRANT EXECUTE ON FUNCTION public.get_public_paid_order_count() TO anon, authenticated"));
});

test("SECURITY DEFINER functions pin pg_catalog before public in the search path", () => {
  for (const [name, sql] of [
    ["migration 008", migration],
    ["migration 009", restaurantMigration],
    ["migration 010", orderAccessMigration]
  ]) {
    assert.doesNotMatch(sql, /SET search_path = public, pg_temp/, name);
    assert.match(sql, /SET search_path = pg_catalog, public, pg_temp|SET search_path = pg_catalog, public/, name);
  }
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

test("restaurant order projection omits customer identity and gift/private fields", () => {
  const fnStart = orderAccessMigration.indexOf("CREATE OR REPLACE FUNCTION public.get_restaurant_orders");
  const fnEnd = orderAccessMigration.indexOf("REVOKE ALL ON FUNCTION public.get_restaurant_orders", fnStart);
  const projection = orderAccessMigration.slice(fnStart, fnEnd);
  assert.doesNotMatch(projection, /customer_name|tracking_token|gift_token|final_link|zip_url|custom_message|photo_urls|music_url/);
  assert.match(restaurantDashboard, /'Pedido #' \+ String\(order\.id/);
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

test("admin can fulfill prepaid Ultra ZIP orders without exposing download URLs", () => {
  assert.match(orderAccessMigration, /CREATE OR REPLACE FUNCTION public\.admin_set_order_zip/);
  assert.match(orderAccessMigration, /zip_ready boolean/);
  assert.match(restaurantAdminHtml, /noindex, nofollow/);
  assert.match(admin, /attachOrderZip/);
  assert.ok(sqlFixture.includes("PROMOULTRA1"));
  assert.ok(sqlFixture.includes("PROMOULTRA1"));
  assert.ok(sqlFixture.includes("'ultra', false"));
});


test("order access is role-checked and returns minimized projections", () => {
  assert.match(orderAccessMigration, /REVOKE ALL ON TABLE public\.orders FROM PUBLIC, anon, authenticated/);
  assert.match(orderAccessMigration, /CREATE OR REPLACE FUNCTION public\.admin_list_orders/);
  assert.match(orderAccessMigration, /IF NOT public\.is_app_admin\(\) THEN/);
  assert.match(orderAccessMigration, /CREATE OR REPLACE FUNCTION public\.get_restaurant_orders/);
  const managerProjection = orderAccessMigration.slice(
    orderAccessMigration.indexOf("CREATE OR REPLACE FUNCTION public.get_restaurant_orders"),
    orderAccessMigration.indexOf("CREATE OR REPLACE FUNCTION public.admin_approve_order")
  );
  assert.doesNotMatch(managerProjection, /price numeric|o\.price/);
  assert.match(restaurantDashboard, /partnerPendingOrders/);
  assert.doesNotMatch(restaurantDashboard, /partnerTotalSales|partnerTotalOrders.*price/);
  assert.match(orderAccessMigration, /IF NOT public\.is_restaurant_manager\(p_restaurant_id\) THEN/);
  assert.match(orderAccessMigration, /REVOKE ALL ON FUNCTION public\.admin_approve_order/);
  assert.match(orderAccessMigration, /REVOKE ALL ON FUNCTION public\.admin_revoke_order/);
  assert.match(orderAccessMigration, /REVOKE ALL ON FUNCTION public\.admin_delete_order/);
  assert.doesNotMatch(orderAccessMigration, /SELECT o\.\*/);
  assert.match(admin, /rpc\('admin_list_orders'/);
  assert.match(admin, /rpc\('admin_approve_order'/);
  assert.match(admin, /rpc\('admin_revoke_order'/);
  assert.match(admin, /rpc\('admin_delete_order'/);
  assert.doesNotMatch(admin, /\.from\(['"]orders['"]\)/);
  assert.match(restaurantDashboard, /rpc\('get_restaurant_orders'/);
});

test("restaurant QR attribution is validated and tenant-isolated", () => {
  assert.ok(restaurantMigration.includes("CREATE TABLE IF NOT EXISTS public.restaurants"));
  assert.ok(restaurantMigration.includes("CREATE TABLE IF NOT EXISTS public.restaurant_qr_codes"));
  assert.ok(restaurantMigration.includes("CREATE POLICY restaurants_manager_read"));
  assert.ok(restaurantMigration.includes("CREATE POLICY orders_restaurant_manager_read"));
  assert.ok(restaurantMigration.includes("CREATE OR REPLACE FUNCTION public.get_restaurant_context"));
  assert.ok(restaurantMigration.includes("CREATE TRIGGER orders_attach_restaurant_qr"));
  assert.ok(restaurantMigration.includes("- 'restaurant_qr_token'"));
  assert.ok(restaurantMigration.includes("REVOKE ALL ON FUNCTION public.attach_restaurant_qr_attribution() FROM PUBLIC, anon, authenticated"));
  assert.ok(restaurantDashboard.includes(".eq('id', restaurantId)"));
  assert.ok(restaurantDashboard.includes(".eq('restaurant_id', restaurantId)"));
  assert.ok(restaurantContext.includes("p_qr_token: qrToken"));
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

test("quality workflow cancels obsolete runs when newer branch commits arrive", () => {
  assert.ok(qualityWorkflow.includes("cancel-in-progress: true"));
});

test("quality workflow type-checks both public gift and campaign Edge Functions", () => {
  assert.ok(qualityWorkflow.includes("deno check supabase/functions/get-gift-content/index.ts"));
  assert.ok(qualityWorkflow.includes("deno check supabase/functions/track-campaign-event/index.ts"));
});

test("campaign event ingestion is server-rate-limited and privacy-minimized", () => {
  assert.match(campaignMetricsMigration, /CREATE TABLE IF NOT EXISTS public\.campaign_daily_metrics/);
  assert.match(campaignMetricsMigration, /CREATE TABLE IF NOT EXISTS public\.campaign_event_rate_limits/);
  assert.match(campaignMetricsMigration, /v_count > 600/);
  assert.match(campaignMetricsMigration, /cleanup_campaign_rate_limit_hashes/);
  assert.match(campaignMetricsMigration, /p_days IS NULL OR p_days NOT BETWEEN 1 AND 90/);
  assert.ok(campaignMetricsMigration.includes("GRANT EXECUTE ON FUNCTION public.cleanup_campaign_rate_limit_hashes() TO service_role"));
  assert.match(campaignMetricsMigration, /interval '24 hours'/);
  assert.match(campaignMetricsMigration, /REVOKE ALL ON TABLE public\.campaign_daily_metrics FROM PUBLIC, anon, authenticated/);
  assert.match(campaignMetricsMigration, /TO service_role/);
  assert.match(campaignMetricsMigration, /CREATE OR REPLACE FUNCTION public\.admin_get_campaign_metrics/);
  assert.match(campaignMetricsMigration, /IF NOT public\.is_app_admin\(\) THEN/);
  assert.doesNotMatch(campaignMetricsMigration, /email text|customer_name text|gift_token text|order_id uuid/);
  assert.match(campaignEventFunction, /CAMPAIGN_RATE_LIMIT_SECRET/);
  assert.match(campaignEventFunction, /HMAC/);
  assert.match(campaignEventFunction, /x-forwarded-for/);
  assert.ok(campaignEventFunction.includes("forwardedFor?.at(-1)"));
  assert.match(campaignEventFunction, /MAX_REQUEST_BYTES = 2048/);
  assert.match(campaignEventFunction, /ALLOWED_EVENTS/);
  assert.match(campaignEventFunction, /p_ip_hash: ipHash/);
  assert.doesNotMatch(campaignEventFunction, /console\.log\([^\n]*ipAddress/);
});

test("campaign attribution persists only temporary UTM labels and counts funnel events", () => {
  assert.match(campaignTracker, /sessionStorage/);
  assert.match(campaignTracker, /utm_source/);
  assert.ok(campaignTracker.includes("attribution.medium"));
  assert.match(campaignTracker, /keepalive: true/);
  assert.doesNotMatch(campaignTracker, /document\.cookie/);
  assert.match(landingHtml, /track\("landing_view"/);
  assert.match(indexHtml, /campaign-analytics\.js/);
  assert.match(checkout, /gift_creation_started/);
  assert.match(checkout, /free_gift_created/);
  assert.match(checkout, /paid_order_submitted/);
  assert.match(checkout, /utm_source/);
  assert.match(personalizer, /campaign-analytics\.js/);
  assert.match(personalizer, /env-config\.js/);
  assert.match(personalizer, /supabase-js@2/);
  assert.match(personalizer, /gift_opened/);
  assert.match(campaignPrivacy, /24 horas/);
});

test("campaign dashboard reads aggregated metrics through an admin-only RPC", () => {
  assert.match(admin, /admin_get_campaign_metrics/);
  assert.match(admin, /campaignMetricsRows/);
  assert.match(admin, /campaignMetricClicks/);
  assert.match(admin, /campaignMetricCheckout/);
  assert.match(admin, /campaignMetricCreated/);
  assert.ok(admin.includes("<th>Clics CTA</th>"));
  assert.ok(admin.includes("<th>Checkout iniciado</th>"));
  assert.ok(admin.includes("<th>Medio</th>"));
  assert.ok(admin.includes("<th>Ubicación QR</th>"));
  assert.match(admin, /No se muestran nombres, pedidos individuales, enlaces de regalo/);
  assert.match(supabaseFunctionConfig, /\[functions\.track-campaign-event\][\s\S]*?verify_jwt = false/);
  assert.match(campaignMetricsMigration, /REVOKE ALL ON FUNCTION public\.admin_get_campaign_metrics\(integer\) FROM PUBLIC, anon/);
  assert.match(campaignMetricsMigration, /GRANT EXECUTE ON FUNCTION public\.admin_get_campaign_metrics\(integer\) TO authenticated/);
});

test("admin promo error messages are escaped before entering HTML", () => {
  assert.match(admin, /No se pudo guardar en BD: \$\{escapeAdminHtml\(error\.message\)\}/);
  assert.match(admin, /function escapeAdminHtml\(value\)/);
});
