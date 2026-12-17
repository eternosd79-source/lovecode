"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const catalog = fs.readFileSync(path.join(root, "js/catalog.js"), "utf8");
const personalizer = fs.readFileSync(path.join(root, "personalizar.js"), "utf8");
const admin = fs.readFileSync(path.join(root, "admin.html"), "utf8");

test("all 30 gift templates remain represented in the catalog", () => {
  const paths = [...catalog.matchAll(/path:\s*"([^"]+)"/g)].map(match => match[1]);
  assert.equal(paths.length, 30);
  assert.equal(new Set(paths).size, 30);
  assert.ok(!paths.some(path => path.includes('Boulevard_Pareja')), 'Boulevard Pareja must stay removed');
});

test("every catalog DOM selector uses the safe supported selector shape", () => {
  const selectors = [...catalog.matchAll(/selector:\s*"([^"]+)"/g)].map(match => match[1]);
  const allowed = /^(?:#[A-Za-z][A-Za-z0-9_-]*|\.[A-Za-z][A-Za-z0-9_-]*)(?:\s+[a-z][a-z0-9-]*)?(?:\s*,\s*(?:#[A-Za-z][A-Za-z0-9_-]*|\.[A-Za-z][A-Za-z0-9_-]*)(?:\s+[a-z][a-z0-9-]*)?)*$/;
  assert.ok(selectors.length > 0, "catalog should include explicit selectors");
  for (const selector of selectors) {
    assert.match(selector, allowed, `unsupported catalog selector: ${selector}`);
  }
});

test("the public gift personalizer applies stored selector metadata as text", () => {
  assert.match(personalizer, /__selector__\$\{key\}/);
  assert.match(personalizer, /document\.querySelectorAll\(selector\)/);
  assert.match(personalizer, /el\.textContent\s*=\s*val/);
  assert.match(personalizer, /\.\.\.new Set\(els\)/);
});


const deliveryMigration = fs.readFileSync(path.join(root, "supabase/migrations/20261216000000_gift_delivery_lifecycle.sql"), "utf8");
const core = fs.readFileSync(path.join(root, "js/cc-core.js"), "utf8");
const checkout = fs.readFileSync(path.join(root, "js/checkout.js"), "utf8");
const tracker = fs.readFileSync(path.join(root, "js/tracking.js"), "utf8");

test("gift delivery uses a short public code and a separate private preview capability", () => {
  assert.match(deliveryMigration, /gift_code text/);
  assert.match(deliveryMigration, /preview_token uuid/);
  assert.match(deliveryMigration, /get_gift_preview_by_token/);
  assert.match(deliveryMigration, /get_gift_by_code/);
  assert.match(core, /params\.gift/);
  assert.match(core, /params\.preview/);
  assert.match(checkout, /get_order_delivery_bundle/);
  assert.match(checkout, /loveCodOrderQR|loveCodDeliveryPanel/);
});

test("receipt submission deadline and manual review are enforced server-side", () => {
  assert.match(deliveryMigration, /interval '60 minutes'/);
  assert.match(deliveryMigration, /status = 'pending_review'/);
  assert.match(deliveryMigration, /submit_order_receipt/);
  assert.match(deliveryMigration, /admin_reject_order/);
  assert.match(tracker, /submit_order_receipt/);
  assert.match(tracker, /pending_review/);
});

test("recipient and dedication fallbacks never overwrite buyer-authored text", () => {
  assert.match(personalizer, /dataset\.lovecodCustomText = 'true'/);
  assert.match(personalizer, /el\.dataset\.lovecodCustomText !== 'true'/);
  assert.match(personalizer, /!hasCustomPhrases/);
});

test("checkout creates a per-order QR and lets the buyer copy the public link", () => {
  assert.match(checkout, /new QRCode/);
  assert.match(checkout, /gift_code/);
  assert.match(checkout, /navigator\.clipboard\.writeText\(shareUrl\)/);
});

test("admin can review, approve and reject submitted receipts", () => {
  assert.match(admin, /data-filter="pending_review"/);
  assert.match(admin, /admin_reject_order/);
  assert.match(admin, /window\.rejectOrder/);
  assert.match(admin, /pending_review/);
});

test("customer-authored book chapters and roulette messages are escaped before HTML insertion", () => {
  const book = fs.readFileSync(path.join(root, "libro/app.js"), "utf8");
  const roulette = fs.readFileSync(path.join(root, "ruleta/app.js"), "utf8");
  assert.match(book, /escapeGiftText\(pg\.text\)/);
  assert.match(roulette, /escapeGiftText\(c\.text\)/);
});

test("Ventana al Cielo keeps three independent photo slots without shifting empty positions", () => {
  const checkout = fs.readFileSync(path.join(root, "personalizar.html"), "utf8");
  const template = fs.readFileSync(path.join(root, "ventana/index.html"), "utf8");
  const delivery = fs.readFileSync(path.join(root, "supabase/functions/get-gift-content/index.ts"), "utf8");
  assert.match(checkout, /windowPhotoSlots = \[null, null, null\]/);
  assert.match(checkout, /uploadWindowPhotos/);
  assert.match(checkout, /windowPhotoRefs \|\| \[null, null, null\]/);
  for (const id of ["windowPhotoInput0", "windowPhotoInput1", "windowPhotoInput2"]) {
    assert.match(checkout, new RegExp(id));
  }
  assert.match(personalizer, /photos\[index\]/);
  assert.match(personalizer, /UPDATE_WINDOW_PHOTOS_PREVIEW/);
  assert.match(delivery, /gift\.photo_urls\.map\(resolvePrivateAsset\)/);
  for (const slot of ["photo-left", "photo-right", "photo-center"]) {
    assert.match(template, new RegExp(slot));
  }
});

test("private photo references are accepted by the secure order RPC without compacting empty slots", () => {
  const migration = fs.readFileSync(path.join(root, "supabase/migrations/20261217010000_allow_private_window_photo_refs.sql"), "utf8");
  assert.match(migration, /storage:\\/\\/gift_photos_private/);
  assert.match(migration, /v_photo_url IS NOT NULL/);
  assert.match(migration, /pg_get_functiondef/);
  assert.match(migration, /Could not safely locate/);
});
