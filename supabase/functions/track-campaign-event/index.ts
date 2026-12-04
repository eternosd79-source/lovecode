import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const MAX_REQUEST_BYTES = 2048;
const ALLOWED_EVENTS = new Set([
  "landing_view",
  "catalog_view",
  "catalog_cta_click",
  "gift_creation_started",
  "free_gift_created",
  "gift_opened",
  "paid_checkout_started",
  "paid_order_submitted",
]);

const allowedOrigins = new Set(
  (Deno.env.get("ALLOWED_ORIGINS") ||
    "https://lovecod.netlify.app,https://corazoncodigo.me")
    .split(",")
    .map((value) => value.trim())
    .filter(Boolean),
);

function headersFor(origin: string): Headers {
  const headers = new Headers({
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store, max-age=0",
    "Pragma": "no-cache",
    "Vary": "Origin",
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
  });
  if (origin && allowedOrigins.has(origin)) {
    headers.set("Access-Control-Allow-Origin", origin);
  }
  return headers;
}

function json(body: Record<string, unknown>, status: number, origin: string) {
  return new Response(JSON.stringify(body), { status, headers: headersFor(origin) });
}

async function readBody(request: Request): Promise<Record<string, unknown>> {
  const declaredLength = request.headers.get("content-length");
  if (declaredLength !== null) {
    const length = Number(declaredLength);
    if (!Number.isSafeInteger(length) || length < 0 || length > MAX_REQUEST_BYTES) {
      throw new Error("Invalid request size");
    }
  }

  const reader = request.body?.getReader();
  if (!reader) throw new Error("Missing request body");

  const chunks: Uint8Array[] = [];
  let total = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      total += value.byteLength;
      if (total > MAX_REQUEST_BYTES) {
        await reader.cancel();
        throw new Error("Request too large");
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }

  const bytes = new Uint8Array(total);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }

  const parsed: unknown = JSON.parse(new TextDecoder().decode(bytes));
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error("Request must be a JSON object");
  }
  return parsed as Record<string, unknown>;
}

function normalizeAttribution(value: unknown, fallback: string): string {
  if (value === undefined || value === null || value === "") return fallback;
  if (typeof value !== "string") throw new Error("Invalid attribution");
  const normalized = value.trim().toLowerCase();
  if (
    normalized.length < 1 || normalized.length > 80 ||
    !/^[a-z0-9._-]+$/.test(normalized)
  ) {
    throw new Error("Invalid attribution");
  }
  return normalized;
}

async function hmacSha256(secret: string, value: string): Promise<string> {
  const encoder = new TextEncoder();
  const key = await crypto.subtle.importKey(
    "raw",
    encoder.encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const signature = await crypto.subtle.sign("HMAC", key, encoder.encode(value));
  return Array.from(new Uint8Array(signature))
    .map((byte) => byte.toString(16).padStart(2, "0"))
    .join("");
}

serve(async (request) => {
  const origin = request.headers.get("origin") || "";

  if (origin && !allowedOrigins.has(origin)) {
    return json({ error: "Origin not allowed" }, 403, "");
  }
  if (request.method === "OPTIONS") {
    return new Response("ok", { status: 204, headers: headersFor(origin) });
  }
  if (request.method !== "POST") {
    return json({ error: "Method not allowed" }, 405, origin);
  }

  try {
    const body = await readBody(request);
    const eventName = String(body.event_name || "");
    if (!ALLOWED_EVENTS.has(eventName)) {
      return json({ error: "Event not allowed" }, 400, origin);
    }

    const source = normalizeAttribution(body.source, "direct");
    const medium = normalizeAttribution(body.medium, "none");
    const campaign = normalizeAttribution(body.campaign, "unattributed");
    const content = normalizeAttribution(body.content, "none");

    const forwardedFor = request.headers.get("x-forwarded-for")
      ?.split(",")
      .map((value) => value.trim())
      .filter(Boolean);
    // Prefer gateway-provided single-IP headers. When a proxy appends to
    // X-Forwarded-For, use the right-most address rather than the caller-
    // supplied left-most value.
    const ipAddress =
      request.headers.get("cf-connecting-ip")?.trim() ||
      request.headers.get("x-real-ip")?.trim() ||
      forwardedFor?.at(-1);
    const rateLimitSecret = Deno.env.get("CAMPAIGN_RATE_LIMIT_SECRET") || "";
    const supabaseUrl = Deno.env.get("SUPABASE_URL") || "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";

    // Fail closed for analytics when server-side rate limiting is not configured.
    // Customer checkout and gift delivery do not depend on this optional endpoint.
    if (!ipAddress || rateLimitSecret.length < 32 || !supabaseUrl || !serviceRoleKey) {
      return json({ error: "Campaign tracking is temporarily unavailable" }, 503, origin);
    }

    const now = new Date();
    const windowStart = new Date(Date.UTC(
      now.getUTCFullYear(),
      now.getUTCMonth(),
      now.getUTCDate(),
      now.getUTCHours(),
    )).toISOString();
    const ipHash = await hmacSha256(rateLimitSecret, windowStart + "|" + ipAddress.trim());

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });
    const { data, error } = await adminClient.rpc("record_campaign_event", {
      p_event_name: eventName,
      p_source: source,
      p_medium: medium,
      p_campaign: campaign,
      p_content: content,
      p_ip_hash: ipHash,
    });

    if (error) {
      // Do not log the IP, campaign payload or any browser-supplied values.
      console.error("Campaign event could not be recorded:", error.message);
      return json({ error: "Campaign tracking is temporarily unavailable" }, 503, origin);
    }
    if (data !== true) {
      return json({ error: "Campaign event rate limit reached" }, 429, origin);
    }
    return json({ ok: true }, 200, origin);
  } catch {
    return json({ error: "Invalid campaign event" }, 400, origin);
  }
});
