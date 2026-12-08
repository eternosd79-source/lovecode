export function escapeHtml(value: unknown): string {
  const entities: Record<string, string> = {
    "&": "&amp;",
    "<": "&lt;",
    ">": "&gt;",
    "\"": "&quot;",
    "'": "&#39;",
  };
  return String(value ?? "").replace(/[&<>"']/g, (character) => entities[character]);
}

export function isEligibleOrderStatus(status: unknown): boolean {
  return status === "pending" || status === "paid";
}

export function makeOrderNotificationIdempotencyKey(orderId: string): string {
  const uuidPattern =
    /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
  if (!uuidPattern.test(orderId)) {
    throw new Error("Invalid order ID for notification idempotency");
  }
  return `order-created/${orderId.toLowerCase()}`;
}
