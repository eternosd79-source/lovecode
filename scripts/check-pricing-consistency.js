#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const root = path.resolve(__dirname, "..");
const read = (file) => fs.readFileSync(path.join(root, file), "utf8");
const checks = [
  ["index.html", /Premium \(Fotos \+ Música\)[\s\S]{0,160}\$5\.00 USD/],
  ["index.html", /Ultra Premium \(\$14\.99, 6 mes\., Fotos\/Música\/Código\)/],
  ["personalizar.html", /id="pr_premium"[\s\S]{0,500}\$5\.00/],
  ["personalizar.html", /id="pr_ultra"[\s\S]{0,500}\$14\.99/],
  ["personalizar.html", /premium:\s*\{[^\n]*price:5\.00[^\n]*music:true/],
  ["personalizar.html", /ultra:\s*\{[^\n]*price:14\.99[^\n]*music:true/],
  ["personalizar.html", /premium: 'Premium \(\$5, 6 mes\., Fotos\/Música\)'/],
  ["personalizar.html", /ultra: 'Ultra Premium \(\$14\.99, 6 mes\., Fotos\/Música\/Código\)'/],
  ["js/checkout.js", /price === 5[\s\S]{0,100}price === 14\.99/],
  ["js/tracking.js", /order\.plan_name\.includes\('\$14\.99'\)/],
  ["pasarela.html", /\[0, 1\.5, 3, 5, 4\.5, 14\.99\]\.includes\(serverPrice\)/],
  ["admin.html", /Premium — Fotos \+ Música[\s\S]{0,180}\$5\.00/],
  ["admin.html", /Ultra — Código Fuente[\s\S]{0,180}\$14\.99/],
  ["supabase/migrations/20261214035416_update_pricing_tiers.sql", /WHEN '5' THEN v_price := 5\.00;[\s\S]*WHEN '14\.99' THEN v_price := 14\.99;/],
  ["supabase/migrations/20261214035416_update_pricing_tiers.sql", /WHEN 5\.00 THEN v_expires_at := now\(\) \+ interval '180 days';[\s\S]*WHEN 14\.99 THEN/],
];

const errors = [];
for (const [file, pattern] of checks) {
  const content = read(file);
  if (!pattern.test(content)) errors.push(`${file}: missing or inconsistent pricing rule ${pattern}`);
}
const storefront = read("personalizar.html");
if (/\$4\.50/.test(storefront)) errors.push("personalizar.html: old $4.50 price remains visible");
if (errors.length) throw new Error("Pricing consistency checks failed:\n- " + errors.join("\n- "));
console.log("OK: storefront, checkout, tracking, admin and Supabase migration agree on $5 Premium and $14.99 Ultra.");
