"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const catalog = fs.readFileSync(path.join(root, "js/catalog.js"), "utf8");
const personalizer = fs.readFileSync(path.join(root, "personalizar.js"), "utf8");

test("all 31 gift templates remain represented in the catalog", () => {
  const paths = [...catalog.matchAll(/path:\s*"([^"]+)"/g)].map(match => match[1]);
  assert.equal(paths.length, 31);
  assert.equal(new Set(paths).size, 31);
});

test("every catalog DOM selector uses the safe supported selector shape", () => {
  const selectors = [...catalog.matchAll(/selector:\s*"([^"]+)"/g)].map(match => match[1]);
  const allowed = /^(?:#[A-Za-z][A-Za-z0-9_-]*|\.[A-Za-z][A-Za-z0-9_-]*)(?:\s+[a-z][a-z0-9-]*)?$/;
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
