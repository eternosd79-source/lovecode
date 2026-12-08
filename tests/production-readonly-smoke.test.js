"use strict";

const test = require("node:test");
const assert = require("node:assert/strict");

const {
  parseHttpsOrigin,
  isPrivilegedKey,
  readConfig,
  runReadOnlySmoke,
} = require("../scripts/production-readonly-smoke.js");

const env = {
  PUBLIC_SITE_URL: "https://example.test",
  SUPABASE_URL: "https://sample-project.supabase.co",
  SUPABASE_PUBLISHABLE_KEY: "sb_publishable_test_key",
};

test("production smoke accepts HTTPS origins only and rejects embedded paths or credentials", () => {
  assert.equal(parseHttpsOrigin("https://example.test/", "PUBLIC_SITE_URL"), "https://example.test");
  for (const invalid of [
    "http://example.test",
    "https://user:password@example.test",
    "https://example.test/path",
    "https://example.test/?debug=1",
    "https://example.test/#section",
  ]) {
    assert.throws(() => parseHttpsOrigin(invalid, "PUBLIC_SITE_URL"));
  }
});

test("production smoke refuses privileged Supabase keys", () => {
  const payload = Buffer.from(JSON.stringify({ role: "service_role" })).toString("base64url");
  const serviceRoleJwt = "eyJhbGciOiJub25lIn0." + payload + ".signature";
  assert.equal(isPrivilegedKey("sb_secret_not-for-browser"), true);
  assert.equal(isPrivilegedKey(serviceRoleJwt), true);
  assert.equal(isPrivilegedKey("sb_publishable_test"), false);
  assert.throws(() => readConfig({ ...env, SUPABASE_PUBLISHABLE_KEY: "sb_secret_bad" }));
});

function createMockFetch() {
  const calls = [];
  const html = '<!doctype html><html><head><link rel="canonical" href="https://example.test"></head><body></body></html>';
  const xml = '<?xml version="1.0"?><urlset><url><loc>https://example.test/</loc><loc>https://example.test/terminos.html</loc></url></urlset>';

  const fetchImpl = async (input, options = {}) => {
    const url = new URL(input);
    const method = options.method || "GET";
    calls.push({ url: url.toString(), method, options });

    if (url.origin === env.PUBLIC_SITE_URL && url.pathname === "/" && method === "GET") {
      return new Response(html, {
        status: 200,
        headers: {
          "content-type": "text/html; charset=utf-8",
          "strict-transport-security": "max-age=31536000; includeSubDomains",
          "x-content-type-options": "nosniff",
          "referrer-policy": "strict-origin-when-cross-origin",
          "x-frame-options": "SAMEORIGIN",
        },
      });
    }
    if (url.origin === env.PUBLIC_SITE_URL && url.pathname === "/robots.txt") {
      return new Response("User-agent: *\nAllow: /\nSitemap: https://example.test/sitemap.xml\n", { status: 200 });
    }
    if (url.origin === env.PUBLIC_SITE_URL && url.pathname === "/sitemap.xml") {
      return new Response(xml, { status: 200 });
    }
    if (url.pathname === "/functions/v1/get-gift-content" && method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: {
          "access-control-allow-origin": "https://example.test",
          "access-control-allow-methods": "POST, OPTIONS",
          "access-control-allow-headers": "authorization, x-client-info, apikey, content-type",
        },
      });
    }
    if (url.pathname === "/rest/v1/orders") return new Response("denied", { status: 403 });
    if (url.pathname === "/rest/v1/Pedidos") return new Response("denied", { status: 401 });
    if (url.pathname === "/storage/v1/object/list/" + PRIVATE_BUCKET) {
      return new Response("denied", { status: 400 });
    }
    throw new Error("Unexpected request: " + method + " " + url.pathname);
  };

  return { fetchImpl, calls };
}

const PRIVATE_BUCKET = "gift_photos_private";

test("read-only connected smoke checks site, CORS, protected tables and private Storage", async () => {
  const { fetchImpl, calls } = createMockFetch();
  const result = await runReadOnlySmoke({ env, fetchImpl });

  assert.equal(result.ok, true);
  assert.equal(result.results.length, 8);
  assert.ok(result.results.every(item => item.ok));
  assert.ok(calls.every(call => ["GET", "OPTIONS", "POST"].includes(call.method)));
  assert.ok(calls.some(call => call.method === "OPTIONS"));
  assert.ok(calls.some(call => call.method === "POST" && call.url.includes("/object/list/")));
  assert.equal(calls.some(call => /functions\/v1\/(send-order-email|cleanup-orphaned-gift-photos)/.test(call.url)), false);
});

test("read-only connected smoke fails when Edge Function CORS rejects the site", async () => {
  const { fetchImpl } = createMockFetch();
  const wrappedFetch = async (input, options = {}) => {
    const url = new URL(input);
    if (url.pathname === "/functions/v1/get-gift-content" && options.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: { "access-control-allow-origin": "https://wrong-origin.test" },
      });
    }
    return fetchImpl(input, options);
  };

  const result = await runReadOnlySmoke({ env, fetchImpl: wrappedFetch });
  assert.equal(result.ok, false);
  assert.equal(result.results.find(item => item.name.includes("Edge Function allows")).ok, false);
});
