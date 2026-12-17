import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const PRIVATE_BUCKET = "gift_photos_private";
const SIGNED_URL_TTL_SECONDS = 60 * 60;
const configuredOrigins = (Deno.env.get("ALLOWED_ORIGINS") || "")
  .split(",")
  .map((value) => value.trim())
  .filter(Boolean);
// Always retain the active production storefront origin, even when an older
// ALLOWED_ORIGINS secret was configured for a previous hosting provider.
const allowedOrigins = new Set([
  ...configuredOrigins,
  "https://lovecode-mu.vercel.app",
]);

const responseHeaders = (origin: string) => {
  const headers: Record<string, string> = {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store, max-age=0",
    "Pragma": "no-cache",
    "Vary": "Origin",
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
  };
  if (origin && allowedOrigins.has(origin)) {
    headers["Access-Control-Allow-Origin"] = origin;
  }
  return headers;
};

function json(
  body: Record<string, unknown>,
  status: number,
  origin: string,
  extraHeaders: Record<string, string> = {},
) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...responseHeaders(origin), ...extraHeaders },
  });
}

const UUID_PATTERN =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
const PRIVATE_ASSET_PATTERN =
  /^storage:\/\/gift_photos_private\/(gift_photo_[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.(?:jpg|jpeg|png|webp|gif))$/i;
const MAX_REQUEST_BYTES = 2048;
const RATE_LIMIT_REQUESTS = 30;
const RATE_LIMIT_WINDOW_SECONDS = 60;

async function createRateLimitKey(clientAddress: string, secret: string): Promise<string> {
  const key = await crypto.subtle.importKey(
    "raw",
    new TextEncoder().encode(secret),
    { name: "HMAC", hash: "SHA-256" },
    false,
    ["sign"],
  );
  const digest = await crypto.subtle.sign(
    "HMAC",
    key,
    new TextEncoder().encode(clientAddress),
  );
  return Array.from(new Uint8Array(digest), (byte) =>
    byte.toString(16).padStart(2, "0")
  ).join("");
}

class RequestTooLargeError extends Error {
  constructor() {
    super("Request too large");
    this.name = "RequestTooLargeError";
  }
}

async function parseJsonObject(req: Request): Promise<Record<string, unknown>> {
  const declaredLength = req.headers.get("content-length");
  if (declaredLength !== null) {
    const parsedLength = Number(declaredLength);
    if (!Number.isSafeInteger(parsedLength) || parsedLength < 0) {
      throw new Error("Invalid content length");
    }
    if (parsedLength > MAX_REQUEST_BYTES) {
      throw new RequestTooLargeError();
    }
  }

  const reader = req.body?.getReader();
  if (!reader) {
    throw new Error("Missing request body");
  }

  const chunks: Uint8Array[] = [];
  let totalBytes = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      totalBytes += value.byteLength;
      if (totalBytes > MAX_REQUEST_BYTES) {
        await reader.cancel();
        throw new RequestTooLargeError();
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }

  const bytes = new Uint8Array(totalBytes);
  let offset = 0;
  for (const chunk of chunks) {
    bytes.set(chunk, offset);
    offset += chunk.byteLength;
  }

  let parsed: unknown;
  try {
    parsed = JSON.parse(new TextDecoder().decode(bytes));
  } catch {
    throw new Error("Invalid JSON body");
  }

  if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new Error("JSON body must be an object");
  }
  return parsed as Record<string, unknown>;
}

Deno.serve(async (req) => {
  const origin = req.headers.get("origin") || "";

  if (origin && !allowedOrigins.has(origin)) {
    return json({ error: "Origin not allowed" }, 403, "");
  }

  if (req.method === "OPTIONS") {
    return new Response("ok", { status: 204, headers: responseHeaders(origin) });
  }

  if (req.method !== "POST") {
    return json({ error: "Method not allowed" }, 405, origin);
  }

  let body: Record<string, unknown>;
  try {
    body = await parseJsonObject(req);
  } catch (error) {
    if (error instanceof RequestTooLargeError) {
      return json({ error: "Request too large" }, 413, origin);
    }
    return json({ error: "Invalid JSON body" }, 400, origin);
  }

  const giftToken = typeof body.gift_token === "string" ? body.gift_token.trim().toLowerCase() : "";
  const giftCode = typeof body.gift_code === "string" ? body.gift_code.trim().toUpperCase() : "";
  const previewToken = typeof body.preview_token === "string" ? body.preview_token.trim().toLowerCase() : "";
  const hasLegacyToken = UUID_PATTERN.test(giftToken);
  const hasPreviewToken = UUID_PATTERN.test(previewToken);
  const hasGiftCode = /^[A-Z0-9]{12}$/.test(giftCode);
  if ([hasLegacyToken, hasPreviewToken, hasGiftCode].filter(Boolean).length !== 1) {
    return json({ error: "Invalid gift access token" }, 400, origin);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") || "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
  if (!supabaseUrl || !serviceRoleKey) {
    console.error("Gift delivery function is missing server credentials.");
    return json({ error: "Gift delivery is not configured" }, 503, origin);
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  try {
    // Hash the network address with a server-only secret; raw addresses are
    // never written to the database. Prefer the trusted proxy header.
    const forwardedFor = req.headers.get("x-forwarded-for");
    const forwardedAddress = req.headers.get("cf-connecting-ip") ||
      forwardedFor?.split(",").map((value) => value.trim()).filter(Boolean).at(-1) ||
      "";
    const clientAddress = forwardedAddress.trim().slice(0, 128);
    if (!clientAddress) {
      console.error("Gift delivery request did not include a trusted client address.");
      return json({ error: "Gift delivery is temporarily unavailable" }, 503, origin);
    }
    const rateLimitSecret = Deno.env.get("GIFT_RATE_LIMIT_SECRET") || serviceRoleKey;
    const rateLimitKey = await createRateLimitKey(clientAddress, rateLimitSecret);
    const { data: rateLimitData, error: rateLimitError } = await supabase.rpc(
      "consume_gift_delivery_rate_limit",
      {
        p_key_hash: rateLimitKey,
        p_limit: RATE_LIMIT_REQUESTS,
        p_window_seconds: RATE_LIMIT_WINDOW_SECONDS,
      },
    );

    if (rateLimitError) {
      console.error("Gift delivery rate limit could not be checked:", rateLimitError);
      return json({ error: "Gift delivery is temporarily unavailable" }, 503, origin);
    }

    const rateLimit = Array.isArray(rateLimitData) ? rateLimitData[0] : null;
    if (!rateLimit || typeof rateLimit.allowed !== "boolean") {
      console.error("Gift delivery rate limit returned an invalid response.");
      return json({ error: "Gift delivery is temporarily unavailable" }, 503, origin);
    }

    if (!rateLimit.allowed) {
      const resetAt = Date.parse(String(rateLimit.reset_at || ""));
      const retryAfter = Number.isFinite(resetAt)
        ? Math.max(1, Math.ceil((resetAt - Date.now()) / 1000))
        : RATE_LIMIT_WINDOW_SECONDS;
      return json(
        { error: "Too many requests. Please try again shortly." },
        429,
        origin,
        {
          "Retry-After": String(retryAfter),
          "X-RateLimit-Limit": String(RATE_LIMIT_REQUESTS),
          "X-RateLimit-Remaining": "0",
        },
      );
    }

    let data: unknown;
    let error: { message?: string } | null = null;
    if (hasGiftCode) {
      const statusResult = await supabase.rpc("get_gift_delivery_status_by_code", { p_gift_code: giftCode });
      if (statusResult.error) throw statusResult.error;
      const delivery = Array.isArray(statusResult.data) ? statusResult.data[0] : null;
      if (!delivery) return json({ error: "Gift not found" }, 404, origin);
      if (delivery.status !== "paid") {
        return json({ giftUnavailable: true, deliveryStatus: delivery.status, template_slug: delivery.template_slug || null }, 200, origin);
      }
      const result = await supabase.rpc("get_gift_by_code", { p_gift_code: giftCode });
      data = result.data; error = result.error;
    } else if (hasPreviewToken) {
      const result = await supabase.rpc("get_gift_preview_by_token", { p_preview_token: previewToken });
      data = result.data; error = result.error;
    } else {
      const result = await supabase.rpc("get_gift_by_token", { p_gift_token: giftToken });
      data = result.data; error = result.error;
    }
    if (error) throw error;
    const gift = Array.isArray(data) ? data[0] : null;
    if (!gift) return json({ error: "Gift not found or not active" }, 404, origin);

    async function resolvePrivateAsset(value: unknown): Promise<unknown> {
      if (typeof value !== "string" || !value.startsWith("storage://")) {
        return value;
      }

      const match = value.match(PRIVATE_ASSET_PATTERN);
      if (!match) {
        throw new Error("Invalid private asset reference");
      }

      const { data: signed, error: signError } = await supabase.storage
        .from(PRIVATE_BUCKET)
        .createSignedUrl(match[1], SIGNED_URL_TTL_SECONDS);

      if (signError || !signed?.signedUrl) {
        throw new Error("Unable to sign private gift photo");
      }
      return signed.signedUrl;
    }

    const photos = Array.isArray(gift.photo_urls)
      ? await Promise.all(gift.photo_urls.map(resolvePrivateAsset))
      : [];

    const dynamicTexts = gift.dynamic_texts && typeof gift.dynamic_texts === "object"
      ? { ...gift.dynamic_texts }
      : {};

    if (typeof dynamicTexts.flImgStorage === "string") {
      dynamicTexts.flImg = await resolvePrivateAsset(dynamicTexts.flImgStorage);
      delete dynamicTexts.flImgStorage;
    } else if (typeof dynamicTexts.flImg === "string" &&
        dynamicTexts.flImg.startsWith("storage://")) {
      // Defensive compatibility for an early private-path representation.
      dynamicTexts.flImg = await resolvePrivateAsset(dynamicTexts.flImg);
    }

    return json({
      ...gift,
      photo_urls: photos,
      dynamic_texts: dynamicTexts,
    }, 200, origin);
  } catch (error) {
    console.error("Gift content could not be resolved:", error);
    return json({ error: "Gift content is temporarily unavailable" }, 503, origin);
  }
});
