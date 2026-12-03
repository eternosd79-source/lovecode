"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const read = (relativePath) =>
  fs.readFileSync(path.join(root, relativePath), "utf8");

const migration = read("supabase/migrations/008_security_hardening.sql");
const checkout = read("js/checkout.js");
const tracking = read("js/tracking.js");
const admin = read("admin.html");
const payment = read("pasarela.js");
const serviceWorker = read("sw.js");
const emailFunction = read("supabase/functions/send-order-email/index.ts");

test("orders require an admin role for direct table access", () => {
  assert.match(migration, /CREATE POLICY orders_admin_manage[\s\S]*?ON public\.orders FOR ALL TO authenticated[\s\S]*?is_app_admin\(\)/i);
  assert.doesNotMatch(migration, /ON public\.orders FOR SELECT TO anon/i);
  assert.doesNotMatch(migration, /orders_select_by_session[\s\S]*?USING\s*\(\s*TRUE\s*\)/i);
});

test("sensitive tables are not anonymously readable", () => {
  for (const table of [
    "orders",
    "affiliates",
    "referrals",
    "promo_codes",
    "free_tier_ips",
    "order_events",
  ]) {
    assert.match(migration, new RegExp(`CREATE POLICY [\\s\\S]*?ON public\\.${table}\\s+FOR ALL TO authenticated[\\s\\S]*?is_app_admin\\(\\)`, "i"), table);
  }
});
  
test("telemetry and audit logs are admin-only", () => {
  assert.match(migration, /CREATE POLICY frontend_errors_admin_read[\\s\\S]*?ON public\\.frontend_errors FOR SELECT TO authenticated[\\s\\S]*?is_app_admin\\(\\)/i);
  assert.match(migration, /CREATE POLICY audit_log_admin_read[\\s\\S]*?ON public\\.audit_log FOR SELECT TO authenticated[\\s\\S]*?is_app_admin\\(\\)/i);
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

test("checkout delegates order creation and coupon consumption to server RPCs", () => {
  assert.match(checkout, /\.rpc\(['"]create_order_secure['"]/);
  assert.match(checkout, /\.rpc\(['"]validate_promo_code['"]/);
  assert.doesNotMatch(checkout, /\.from\(['"]orders['"]\)\s*\.insert\(/);
  assert.doesNotMatch(checkout, /\.from\(['"]orders['"]\)\s*\.update\(/);
  assert.doesNotMatch(checkout, /lastTrackingToken/);
});

test("admin UI checks trusted app_metadata role before showing admin content", () => {
  assert.match(admin, /app_metadata\?\.role\s*!==\s*['"]admin['"]/);
  assert.match(admin, /app_metadata\?\.role\s*===\s*['"]admin['"]/);
});

test("legacy payment page cannot mark an order as paid from the browser", () => {
  assert.doesNotMatch(payment, /from\(['"]orders['"]\)[\s\S]{0,180}\.update\(\s*\{\s*status:\s*['"]paid['"]/i);
  assert.match(payment, /must verify the bank\/PayPhone receipt/i);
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
  assert.match(emailFunction, /EDGE_SHARED_SECRET/);
  assert.match(emailFunction, /if \(!edgeSecret\)/);
  assert.match(emailFunction, /constantTimeEqual\(incomingSecret, edgeSecret\)/);
  assert.match(emailFunction, /function escapeHtml/);
  assert.doesNotMatch(emailFunction, /EDGE_SHARED_SECRET.*\|\|\s*['"]['"]/);
});
