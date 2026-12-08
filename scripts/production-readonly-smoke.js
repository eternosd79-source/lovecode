"use strict";

// Read-only production smoke checks. This script never creates orders, changes
// database rows, uploads/deletes Storage objects, or invokes worker functions.

const REQUEST_TIMEOUT_MS = 10_000;
const PRIVATE_BUCKET = "gift_photos_private";
const PROTECTED_TABLES = ["orders", "Pedidos"];

function parseHttpsOrigin(value, variableName) {
  if (typeof value !== "string" || !value.trim()) {
    throw new Error(`Missing required environment variable: ${variableName}`);
  }

  let url;
  try {
    url = new URL(value);
  } catch {
    throw new Error(`${variableName} must be a valid HTTPS URL`);
  }

  if (
    url.protocol !== "https:" ||
    url.username ||
    url.password ||
    url.search ||
    url.hash ||
    !["", "/"].includes(url.pathname)
  ) {
    throw new Error(`${variableName} must contain only an HTTPS origin`);
  }

  return url.origin;
}

function isPrivilegedKey(value) {
  if (typeof value !== "string" || value.startsWith("sb_secret_")) return true;

  const parts = value.split(".");
  if (parts.length !== 3) return false;

  try {
    const payload = JSON.parse(Buffer.from(parts[1], "base64url").toString("utf8"));
    return payload?.role === "service_role";
  } catch {
    return false;
  }
}

function readConfig(env) {
  const siteOrigin = parseHttpsOrigin(env.PUBLIC_SITE_URL, "PUBLIC_SITE_URL");
  const supabaseOrigin = parseHttpsOrigin(env.SUPABASE_URL, "SUPABASE_URL");
  const publishableKey = env.SUPABASE_PUBLISHABLE_KEY || env.SUPABASE_ANON_KEY;

  if (!publishableKey || typeof publishableKey !== "string") {
    throw new Error("Set SUPABASE_PUBLISHABLE_KEY (or legacy SUPABASE_ANON_KEY)");
  }
  if (isPrivilegedKey(publishableKey)) {
    throw new Error("Use only a publishable/anon key; privileged server keys are forbidden");
  }

  return { siteOrigin, supabaseOrigin, publishableKey };
}

async function request(fetchImpl, url, options = {}) {
  try {
    return await fetchImpl(url, {
      ...options,
      cache: "no-store",
      signal: AbortSignal.timeout(REQUEST_TIMEOUT_MS),
    });
  } catch {
    throw new Error("request failed or timed out");
  }
}

function canonicalOrigin(html) {
  const links = html.match(/<link\\b[^>]*>/gi) || [];
  for (const link of links) {
    if (!/\\brel=["']canonical["']/i.test(link)) continue;
    const href = link.match(/\\bhref=["']([^"']+)["']/i);
    if (href) return new URL(href[1], "https://placeholder.invalid").origin;
  }
  throw new Error("canonical link not found");
}

async function runReadOnlySmoke({ env = process.env, fetchImpl = globalThis.fetch } = {}) {
  if (typeof fetchImpl !== "function") throw new Error("Node.js 20+ with global fetch is required");
  const config = readConfig(env);
  const results = [];

  async function check(name, operation) {
    try {
      const detail = await operation();
      results.push({ name, ok: true, detail: detail || "passed" });
    } catch (error) {
      results.push({
        name,
        ok: false,
        detail: error instanceof Error ? error.message : "check failed",
      });
    }
  }

  let siteResponse;
  let siteHtml = "";
  await check("Public site responds over HTTPS", async () => {
    siteResponse = await request(fetchImpl, `${config.siteOrigin}/`);
    if (siteResponse.status !== 200) throw new Error(`expected HTTP 200, received ${siteResponse.status}`);
    if (!String(siteResponse.headers.get("content-type") || "").toLowerCase().includes("text/html")) {
      throw new Error("response is not HTML");
    }
    if (new URL(siteResponse.url || config.siteOrigin).origin !== config.siteOrigin) {
      throw new Error("site redirects to a different origin than PUBLIC_SITE_URL");
    }
    siteHtml = await siteResponse.text();
    return "HTTP 200; final origin matches PUBLIC_SITE_URL";
  });

  await check("Canonical URL matches the public site origin", async () => {
    if (!siteHtml) throw new Error("homepage could not be inspected");
    const links = siteHtml.match(/<link\\b[^>]*>/gi) || [];
    let href = null;
    for (const link of links) {
      if (/\\brel=["']canonical["']/i.test(link)) {
        href = link.match(/\\bhref=["']([^"']+)["']/i)?.[1] || null;
        break;
      }
    }
    if (!href) throw new Error("canonical link not found");
    const actual = new URL(href, config.siteOrigin).origin;
    if (actual !== config.siteOrigin) throw new Error("canonical origin does not match PUBLIC_SITE_URL");
    return "canonical origin matches";
  });

  await check("Required browser security headers are present", async () => {
    if (!siteResponse) throw new Error("homepage could not be inspected");
    const hsts = siteResponse.headers.get("strict-transport-security") || "";
    const noSniff = siteResponse.headers.get("x-content-type-options") || "";
    const referrer = siteResponse.headers.get("referrer-policy") || "";
    const frame = siteResponse.headers.get("x-frame-options") || "";
    if (!/max-age=/i.test(hsts)) throw new Error("Strict-Transport-Security is missing");
    if (noSniff.toLowerCase() !== "nosniff") throw new Error("X-Content-Type-Options is missing");
    if (!referrer) throw new Error("Referrer-Policy is missing");
    if (!frame) throw new Error("X-Frame-Options is missing");
    return "HSTS, nosniff, Referrer-Policy and X-Frame-Options present";
  });

  await check("robots.txt and sitemap use the same canonical origin", async () => {
    const robots = await request(fetchImpl, `${config.siteOrigin}/robots.txt`);
    if (robots.status !== 200) throw new Error(`robots.txt returned HTTP ${robots.status}`);
    const robotsText = await robots.text();
    const sitemapLine = robotsText.match(/^\\s*Sitemap:\\s*(https:\\/\\/\\S+)\\s*$/im);
    if (!sitemapLine) throw new Error("robots.txt has no absolute HTTPS Sitemap directive");
    const sitemapUrl = new URL(sitemapLine[1]);
    if (sitemapUrl.origin !== config.siteOrigin) throw new Error("robots.txt sitemap points to a different origin");

    const sitemap = await request(fetchImpl, sitemapUrl.toString());
    if (sitemap.status !== 200) throw new Error(`sitemap.xml returned HTTP ${sitemap.status}`);
    const xml = await sitemap.text();
    const locations = [...xml.matchAll(/<loc>\\s*([^<]+)\\s*<\\/loc>/gi)].map(match => match[1].trim());
    if (!locations.length) throw new Error("sitemap has no URL entries");
    if (locations.some(location => new URL(location).origin !== config.siteOrigin)) {
      throw new Error("sitemap contains a URL on a different origin");
    }
    return `robots.txt and ${locations.length} sitemap URLs use the canonical origin`;
  });

  await check("Gift delivery Edge Function allows the configured site origin", async () => {
    const response = await request(fetchImpl, `${config.supabaseOrigin}/functions/v1/get-gift-content`, {
      method: "OPTIONS",
      headers: {
        Origin: config.siteOrigin,
        "Access-Control-Request-Method": "POST",
        "Access-Control-Request-Headers": "authorization,x-client-info,apikey,content-type",
      },
    });
    if (response.status !== 204) throw new Error(`CORS preflight returned HTTP ${response.status}`);
    if (response.headers.get("access-control-allow-origin") !== config.siteOrigin) {
      throw new Error("Edge Function does not allow PUBLIC_SITE_URL; verify ALLOWED_ORIGINS");
    }
    const methods = response.headers.get("access-control-allow-methods") || "";
    const headers = response.headers.get("access-control-allow-headers") || "";
    if (!/\\bPOST\\b/i.test(methods)) throw new Error("CORS does not allow POST");
    for (const required of ["authorization", "apikey", "content-type"]) {
      if (!headers.toLowerCase().includes(required)) throw new Error(`CORS does not allow ${required}`);
    }
    return "CORS preflight accepts the configured site origin";
  });

  for (const table of PROTECTED_TABLES) {
    await check(`Anonymous access to public.${table} is restricted`, async () => {
      const url = `${config.supabaseOrigin}/rest/v1/${encodeURIComponent(table)}?select=id&limit=1`;
      const response = await request(fetchImpl, url, {
        headers: {
          apikey: config.publishableKey,
          Authorization: `Bearer ${config.publishableKey}`,
        },
      });
      if ([401, 403, 404].includes(response.status)) return `HTTP ${response.status}; endpoint denied or not exposed`;
      if (response.status === 200) {
        const rows = await response.json().catch(() => null);
        if (Array.isArray(rows) && rows.length === 0) return "HTTP 200 with zero visible rows under RLS";
      }
      throw new Error(`unexpected HTTP ${response.status}; inspect table grants and RLS`);
    });
  }

  await check("Private photo bucket cannot be listed anonymously", async () => {
    const response = await request(
      fetchImpl,
      `${config.supabaseOrigin}/storage/v1/object/list/${PRIVATE_BUCKET}`,
      {
        method: "POST",
        headers: {
          apikey: config.publishableKey,
          Authorization: `Bearer ${config.publishableKey}`,
          "Content-Type": "application/json",
        },
        body: JSON.stringify({ prefix: "", limit: 1, offset: 0 }),
      },
    );
    if ([400, 401, 403, 404].includes(response.status)) {
      return `HTTP ${response.status}; private listing denied`;
    }
    throw new Error(`unexpected HTTP ${response.status}; verify private bucket policies`);
  });

  return {
    ok: results.every(result => result.ok),
    results,
  };
}

async function main() {
  try {
    const result = await runReadOnlySmoke();
    for (const item of result.results) {
      const prefix = item.ok ? "OK" : "FAIL";
      process.stdout.write(`[${prefix}] ${item.name}: ${item.detail}\\n`);
    }
    const failures = result.results.filter(item => !item.ok).length;
    process.stdout.write(`\\nRead-only production smoke: ${result.results.length - failures}/${result.results.length} checks passed.\\n`);
    if (!result.ok) process.exitCode = 1;
  } catch (error) {
    process.stderr.write(`Preflight not run: ${error.message}\\n`);
    process.exitCode = 2;
  }
}

if (require.main === module) {
  void main();
}

module.exports = { parseHttpsOrigin, isPrivilegedKey, readConfig, runReadOnlySmoke };
