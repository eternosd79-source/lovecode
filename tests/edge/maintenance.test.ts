import {
  escapeHtml,
  isEligibleOrderStatus,
  makeOrderNotificationIdempotencyKey,
} from "../../supabase/functions/_shared/email-notifications.ts";
import {
  collectPrivatePhotoReferences,
  isOldUnreferencedPhoto,
} from "../../supabase/functions/_shared/photo-retention.ts";

Deno.test("order notification HTML escapes untrusted text", () => {
  if (escapeHtml("<script>&'") !== "&lt;script&gt;&amp;&#39;") {
    throw new Error("HTML escaping did not encode untrusted text");
  }
});

Deno.test("only pending and paid orders can be notified", () => {
  if (!isEligibleOrderStatus("pending") || !isEligibleOrderStatus("paid")) {
    throw new Error("Expected pending and paid orders to be eligible");
  }
  if (isEligibleOrderStatus("expired") || isEligibleOrderStatus("cancelled")) {
    throw new Error("Expired and cancelled orders must not be notified");
  }
});

Deno.test("notification idempotency key is stable and validates UUID", () => {
  const id = "123e4567-e89b-42d3-a456-426614174000";
  if (makeOrderNotificationIdempotencyKey(id) !== `order-created/${id}`) {
    throw new Error("Notification idempotency key is not stable");
  }
  let rejected = false;
  try {
    makeOrderNotificationIdempotencyKey("not-a-uuid");
  } catch {
    rejected = true;
  }
  if (!rejected) throw new Error("Invalid order ID was accepted");
});

Deno.test("private photo references are collected and deduplicated", () => {
  const path = "gift_photo_123e4567-e89b-42d3-a456-426614174000.png";
  const refs = collectPrivatePhotoReferences([{
    photo_urls: [`storage://gift_photos_private/${path}`],
    dynamic_texts: { flImgStorage: `storage://gift_photos_private/${path}` },
    url_foto: `https://project.supabase.co/storage/v1/object/sign/gift_photos_private/${path}?token=test`,
  }]);
  if (refs.size !== 1 || !refs.has(path)) {
    throw new Error("Private photo references were not deduplicated");
  }
});

Deno.test("legacy public and external photo URLs are not private references", () => {
  const refs = collectPrivatePhotoReferences([{
    photo_urls: ["https://project.supabase.co/storage/v1/object/public/user_uploads/old.jpg"],
    dynamic_texts: { flImg: "https://images.example.com/photo.jpg" },
    url_foto: "https://project.supabase.co/storage/v1/object/public/user_uploads/old.jpg",
  }]);
  if (refs.size !== 0) throw new Error("Public legacy photo URL was classified as private");
});

Deno.test("90-day retention never deletes references, recent objects or invalid dates", () => {
  const now = Date.parse("2026-12-07T19:00:00-05:00");
  const oldDate = "2026-08-01T00:00:00Z";
  const recentDate = "2026-12-01T00:00:00Z";
  if (isOldUnreferencedPhoto(oldDate, true, now, 90)) throw new Error("Referenced photo was marked for deletion");
  if (isOldUnreferencedPhoto(recentDate, false, now, 90)) throw new Error("Recent photo was marked for deletion");
  if (!isOldUnreferencedPhoto(oldDate, false, now, 90)) throw new Error("Old unreferenced private photo was not selected");
  if (isOldUnreferencedPhoto("invalid", false, now, 90)) throw new Error("Invalid timestamp was selected");
});
