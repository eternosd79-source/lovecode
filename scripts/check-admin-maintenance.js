#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const root = path.resolve(__dirname, "..");
const admin = fs.readFileSync(path.join(root, "admin.html"), "utf8");

const required = [
  "Centro de mantenimiento",
  "diagBrowser",
  "diagSupabase",
  "diagSession",
  "diagOrders",
  "diagCatalog",
  "function runAdminDiagnostics()",
  "client.rpc('admin_list_orders')",
  "function updateStats()",
  "statRevenue",
  "statExpiring",
  "statPendingAmount",
  "data-filter=\"cancelled\"",
  "data-filter=\"expiring\"",
  "currentFilter === 'expiring'",
  "function parseOrderPrice(planName)",
  "function exportOrdersCSV()",
  "function csvSafeCell(value)"
];
const missing = required.filter((value) => !admin.includes(value));
if (missing.length) {
  throw new Error("Admin maintenance panel is incomplete: " + missing.join(", "));
}

const diagnosticsStart = admin.indexOf("async function runAdminDiagnostics()");
const diagnosticsEnd = admin.indexOf("function initAdminSupabase()", diagnosticsStart);
const diagnostics = admin.slice(diagnosticsStart, diagnosticsEnd);
if (!diagnostics.includes("client.auth.getSession()") ||
    !diagnostics.includes("client.rpc('admin_list_orders')")) {
  throw new Error("Diagnostics must verify the admin session and protected order-list RPC.");
}
if (/\.(?:insert|update|upsert|delete)\s*\(/.test(diagnostics)) {
  throw new Error("Maintenance diagnostics must remain read-only.");
}

const safeStart = admin.indexOf("function csvSafeCell(value)");
const exportStart = admin.indexOf("function exportOrdersCSV()", safeStart);
const exportEnd = admin.indexOf("function renderTable()", exportStart);
const safeCode = admin.slice(safeStart, exportStart);
const exportCode = admin.slice(exportStart, exportEnd);
for (const forbidden of ["tracking_token", "gift_token", "final_link", "zip_url"]) {
  if (exportCode.includes(forbidden)) {
    throw new Error("CSV export must not include private access fields: " + forbidden);
  }
}
if (!exportCode.includes("csvSafeCell") || !safeCode.includes("text.replace") ||
    !safeCode.includes("[=+@-]")) {
  throw new Error("CSV export must escape spreadsheet formula input and CSV quotes.");
}

console.log("OK: admin maintenance diagnostics are read-only and CSV export excludes private gift tokens.");
