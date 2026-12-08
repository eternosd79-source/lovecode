import { createClient } from "npm:@supabase/supabase-js@2.120.0";
import {
  escapeHtml,
  isEligibleOrderStatus,
  makeOrderNotificationIdempotencyKey,
} from "../_shared/email-notifications.ts";

const RESEND_ENDPOINT = "https://api.resend.com/emails";
const BATCH_LIMIT = 10;
const MAX_BODY_BYTES = 1024;

function jsonResponse(body: Record<string, unknown>, status: number): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: {
      "Content-Type": "application/json; charset=utf-8",
      "Cache-Control": "no-store, max-age=0",
      "Pragma": "no-cache",
      "Vary": "Origin",
    },
  });
}

function constantTimeEqual(left: string, right: string): boolean {
  if (!left || !right || left.length !== right.length) return false;
  let mismatch = 0;
  for (let index = 0; index < left.length; index++) {
    mismatch |= left.charCodeAt(index) ^ right.charCodeAt(index);
  }
  return mismatch === 0;
}

async function readSmallJson(req: Request): Promise<Record<string, unknown> | null> {
  const declared = req.headers.get("content-length");
  if (declared !== null) {
    const length = Number(declared);
    if (!Number.isSafeInteger(length) || length < 0 || length > MAX_BODY_BYTES) return null;
  }

  const reader = req.body?.getReader();
  if (!reader) return null;
  const chunks: Uint8Array[] = [];
  let bytes = 0;
  try {
    while (true) {
      const { done, value } = await reader.read();
      if (done) break;
      bytes += value.byteLength;
      if (bytes > MAX_BODY_BYTES) {
        await reader.cancel();
        return null;
      }
      chunks.push(value);
    }
  } finally {
    reader.releaseLock();
  }

  const body = new Uint8Array(bytes);
  let offset = 0;
  for (const chunk of chunks) {
    body.set(chunk, offset);
    offset += chunk.byteLength;
  }

  try {
    const parsed: unknown = JSON.parse(new TextDecoder().decode(body));
    if (parsed === null || typeof parsed !== "object" || Array.isArray(parsed)) return null;
    return parsed as Record<string, unknown>;
  } catch {
    return null;
  }
}

Deno.serve(async (req) => {
  // The caller is a database worker, not a browser or public checkout page.
  if (req.headers.has("origin")) {
    return jsonResponse({ error: "Server-to-server requests only" }, 403);
  }
  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405);
  }

  const expectedSecret = Deno.env.get("EDGE_SHARED_SECRET") || "";
  const suppliedSecret = req.headers.get("x-edge-secret") || "";
  if (!expectedSecret) {
    console.error("Order notification worker is not configured.");
    return jsonResponse({ error: "Order notification is not configured" }, 503);
  }
  if (!constantTimeEqual(suppliedSecret, expectedSecret)) {
    return jsonResponse({ error: "Unauthorized worker request" }, 401);
  }

  const payload = await readSmallJson(req);
  if (!payload || payload.action !== "process_pending") {
    return jsonResponse({ error: "Unsupported worker action" }, 400);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") || "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
  const resendApiKey = Deno.env.get("RESEND_API_KEY") || "";
  const adminEmail = Deno.env.get("ADMIN_EMAIL") || "";
  const sender = Deno.env.get("ORDER_EMAIL_FROM") ||
    "CorazónCódigo <pedidos@corazoncodigo.me>";

  if (!supabaseUrl || !serviceRoleKey || !resendApiKey ||
      !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(adminEmail)) {
    console.error("Order notification worker is missing server mail configuration.");
    return jsonResponse({ error: "Order notification is not configured" }, 503);
  }

  const supabase = createClient(supabaseUrl, serviceRoleKey, {
    auth: { persistSession: false, autoRefreshToken: false },
  });

  const { data: claimed, error: claimError } = await supabase.rpc(
    "claim_order_notifications",
    { p_limit: BATCH_LIMIT },
  );
  if (claimError || !Array.isArray(claimed)) {
    console.error("Order notification batch could not be claimed.");
    return jsonResponse({ error: "Notification queue is unavailable" }, 503);
  }

  const result = { claimed: claimed.length, sent: 0, failed: 0, skipped: 0 };

  async function markFailed(orderId: string, eventType: string, message: string) {
    const { error } = await supabase.rpc("mark_order_notification_failed", {
      p_order_id: orderId,
      p_event_type: eventType,
      p_error: message.slice(0, 400),
    });
    if (error) console.error("Could not update failed notification state.");
  }

  for (const item of claimed) {
    const orderId = typeof item?.order_id === "string" ? item.order_id : "";
    const eventType = typeof item?.event_type === "string" ? item.event_type : "";
    if (!orderId || eventType !== "order_created") {
      result.skipped += 1;
      continue;
    }

    try {
      const { data: order, error: orderError } = await supabase
        .from("orders")
        .select("id, customer_name, target_name, template_name, plan_name, status")
        .eq("id", orderId)
        .maybeSingle();

      if (orderError || !order || !isEligibleOrderStatus(order.status)) {
        const { error } = await supabase.rpc("mark_order_notification_skipped", {
          p_order_id: orderId,
          p_event_type: eventType,
          p_reason: "Order missing or no longer eligible",
        });
        if (error) console.error("Could not mark notification as skipped.");
        result.skipped += 1;
        continue;
      }

      const html = `
        <div style="font-family:sans-serif;max-width:600px;margin:0 auto;color:#333">
          <h2 style="color:#c026d3">¡Nuevo pedido en CorazónCódigo!</h2>
          <p><strong>Referencia:</strong> ${escapeHtml(order.id)}</p>
          <p><strong>Cliente:</strong> ${escapeHtml(order.customer_name || "No especificado")}</p>
          <p><strong>Regalo para:</strong> ${escapeHtml(order.target_name || "No especificado")}</p>
          <p><strong>Plantilla:</strong> ${escapeHtml(order.template_name || "No especificada")}</p>
          <p><strong>Plan:</strong> ${escapeHtml(order.plan_name || "No especificado")}</p>
          <p><strong>Estado:</strong> ${escapeHtml(order.status)}</p>
          <hr style="border:1px solid #eee;margin:20px 0">
          <p>Revisa el pedido desde el panel administrativo.</p>
        </div>
      `;

      const response = await fetch(RESEND_ENDPOINT, {
        method: "POST",
        headers: {
          "Content-Type": "application/json",
          "Authorization": `Bearer ${resendApiKey}`,
          // A stable key prevents a retry after a timeout from sending a duplicate.
          "Idempotency-Key": makeOrderNotificationIdempotencyKey(orderId),
        },
        body: JSON.stringify({
          from: sender,
          to: [adminEmail],
          subject: `Nuevo pedido: ${String(order.template_name || "Experiencia").slice(0, 100)}`,
          html,
        }),
        signal: AbortSignal.timeout(12_000),
      });

      if (!response.ok) {
        await markFailed(orderId, eventType, `Resend HTTP ${response.status}`);
        result.failed += 1;
        continue;
      }

      const providerResponse = await response.json().catch(() => ({}));
      const providerId = typeof providerResponse?.id === "string"
        ? providerResponse.id
        : null;
      const { data: markedSent, error: markError } = await supabase.rpc(
        "mark_order_notification_sent",
        {
          p_order_id: orderId,
          p_event_type: eventType,
          p_provider_id: providerId,
        },
      );

      if (markError || markedSent !== true) {
        // A later retry reuses the same Resend Idempotency-Key.
        console.error("Resend accepted a message but outbox state was not updated.");
        result.failed += 1;
        continue;
      }
      result.sent += 1;
    } catch (_error) {
      await markFailed(orderId, eventType, "Notification provider or worker error");
      result.failed += 1;
    }
  }

  return jsonResponse(result, 200);
});
