import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2";

const allowedOrigins = new Set(
  (Deno.env.get("ALLOWED_ORIGINS") ||
    "https://lovecod.netlify.app,https://corazoncodigo.me")
    .split(",")
    .map((value) => value.trim())
    .filter(Boolean),
);

function jsonResponse(
  body: Record<string, unknown>,
  status: number,
  origin: string,
) {
  const headers: Record<string, string> = {
    "Content-Type": "application/json; charset=utf-8",
    "Cache-Control": "no-store",
    "Vary": "Origin",
  };
  if (origin && allowedOrigins.has(origin)) {
    headers["Access-Control-Allow-Origin"] = origin;
  }
  return new Response(JSON.stringify(body), { status, headers });
}

function constantTimeEqual(left: string, right: string): boolean {
  if (!left || !right || left.length !== right.length) return false;
  let result = 0;
  for (let i = 0; i < left.length; i++) {
    result |= left.charCodeAt(i) ^ right.charCodeAt(i);
  }
  return result === 0;
}

function escapeHtml(value: unknown): string {
  return String(value ?? "").replace(/[&<>"']/g, (character) => {
    const entities: Record<string, string> = {
      "&": "&amp;",
      "<": "&lt;",
      ">": "&gt;",
      '"': "&quot;",
      "'": "&#39;",
    };
    return entities[character];
  });
}

serve(async (req) => {
  const origin = req.headers.get("origin") || "";

  if (origin && !allowedOrigins.has(origin)) {
    return jsonResponse({ error: "Origin not allowed" }, 403, "");
  }

  const corsHeaders: Record<string, string> = {
    "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type, x-edge-secret",
    "Access-Control-Allow-Methods": "POST, OPTIONS",
    "Vary": "Origin",
    "Cache-Control": "no-store",
  };
  if (origin && allowedOrigins.has(origin)) {
    corsHeaders["Access-Control-Allow-Origin"] = origin;
  }

  if (req.method === "OPTIONS") {
    return new Response("ok", { status: 204, headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Method not allowed" }, 405, origin);
  }

  // This function uses the Supabase service-role key. It must only be
  // invoked by a trusted server-side workflow, never directly from browser JS.
  const edgeSecret = Deno.env.get("EDGE_SHARED_SECRET") || "";
  const incomingSecret = req.headers.get("x-edge-secret") || "";
  if (!edgeSecret) {
    console.error("EDGE_SHARED_SECRET is not configured; refusing privileged request.");
    return jsonResponse({ error: "Server notification is not configured" }, 503, origin);
  }
  if (!constantTimeEqual(incomingSecret, edgeSecret)) {
    return jsonResponse({ error: "Unauthorized call" }, 401, origin);
  }

  const supabaseUrl = Deno.env.get("SUPABASE_URL") || "";
  const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") || "";
  const resendApiKey = Deno.env.get("RESEND_API_KEY") || "";
  const adminEmail = Deno.env.get("ADMIN_EMAIL") || "";

  if (!supabaseUrl || !serviceRoleKey || !resendApiKey || !adminEmail) {
    console.error("Required email notification environment variables are missing.");
    return jsonResponse({ error: "Server notification is not configured" }, 503, origin);
  }

  try {
    const payload = await req.json().catch(() => null);
    const orderId = typeof payload?.orderId === "string" ? payload.orderId.trim() : "";
    const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

    if (!uuidPattern.test(orderId)) {
      return jsonResponse({ error: "Invalid orderId" }, 400, origin);
    }

    const supabase = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false, autoRefreshToken: false },
    });

    const { data: order, error: orderError } = await supabase
      .from("orders")
      .select("id, customer_name, target_name, template_name, plan_name, status, created_at")
      .eq("id", orderId)
      .single();

    if (orderError || !order) {
      return jsonResponse({ error: "Order not found" }, 404, origin);
    }

    // Only notify on recent orders; old order IDs cannot be replayed to flood email.
    const createdAt = new Date(order.created_at).getTime();
    const ageMs = Date.now() - createdAt;
    if (!Number.isFinite(createdAt) || ageMs < 0 || ageMs > 30 * 60 * 1000) {
      return jsonResponse({ error: "Order is outside the notification window" }, 403, origin);
    }
    if (!["pending", "paid"].includes(order.status)) {
      return jsonResponse({ error: "Order status is not eligible for notification" }, 409, origin);
    }

    const htmlEmail = `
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

    const resend = await fetch("https://api.resend.com/emails", {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        "Authorization": `Bearer ${resendApiKey}`,
      },
      body: JSON.stringify({
        from: "CorazónCódigo <pedidos@corazoncodigo.me>",
        to: [adminEmail],
        subject: `Nuevo pedido: ${String(order.template_name || "Experiencia").slice(0, 100)}`,
        html: htmlEmail,
      }),
    });

    if (!resend.ok) {
      console.error("Resend rejected notification:", resend.status);
      return jsonResponse({ error: "Email provider rejected the notification" }, 502, origin);
    }

    return jsonResponse({ success: true }, 200, origin);
  } catch (error) {
    console.error("Email notification failed:", error);
    return jsonResponse({ error: "Unable to send notification" }, 500, origin);
  }
});
