#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const os = require("node:os");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..");
const ignoredDirectories = new Set([".git", ".next", "node_modules", "fa", "thumbs_gen"]);
const supportedTypes = new Set([
  "text/javascript",
  "application/javascript",
  "text/ecmascript",
  "application/ecmascript",
  "module"
]);

function collectHtml(directory, result = []) {
  for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
    const absolute = path.join(directory, entry.name);
    if (entry.isDirectory()) {
      if (!ignoredDirectories.has(entry.name)) collectHtml(absolute, result);
    } else if (entry.isFile() && entry.name.toLowerCase().endsWith(".html")) {
      result.push(absolute);
    }
  }
  return result;
}

function getInlineScripts(html) {
  const scripts = [];
  const expression = /<script\b([^>]*)>([\s\S]*?)<\/script\s*>/gi;
  let match;
  while ((match = expression.exec(html)) !== null) {
    const attributes = match[1] || "";
    const body = match[2] || "";
    if (!body.trim()) continue;
    if (/\bsrc\s*=/.test(attributes)) continue;

    const typeMatch = attributes.match(/\btype\s*=\s*["']([^"']+)["']/i);
    const type = typeMatch ? typeMatch[1].trim().toLowerCase() : "text/javascript";
    if (!supportedTypes.has(type)) continue;

    scripts.push({ source: body, module: type === "module" });
  }
  return scripts;
}

const htmlFiles = collectHtml(root).sort();
const tempDirectory = fs.mkdtempSync(path.join(os.tmpdir(), "lovecode-inline-js-"));
let checked = 0;
const failures = [];

try {
  for (const htmlFile of htmlFiles) {
    const html = fs.readFileSync(htmlFile, "utf8");
    const scripts = getInlineScripts(html);

    scripts.forEach((script, index) => {
      checked += 1;
      const extension = script.module ? ".mjs" : ".js";
      const tempFile = path.join(tempDirectory, `inline-${checked}${extension}`);
      fs.writeFileSync(tempFile, script.source, "utf8");

      const args = ["--check", tempFile];
      const result = spawnSync(process.execPath, args, { encoding: "utf8" });
      if (result.status !== 0) {
        failures.push({
          file: path.relative(root, htmlFile),
          block: index + 1,
          output: result.stderr || result.stdout || "Unknown syntax error"
        });
      }
    });
  }
} finally {
  fs.rmSync(tempDirectory, { recursive: true, force: true });
}

if (failures.length) {
  for (const failure of failures) {
    process.stderr.write(`\n[ERROR] ${failure.file} (inline script ${failure.block})\n${failure.output}\n`);
  }
  process.stderr.write(`\nInline JavaScript syntax check failed: ${failures.length} invalid blocks out of ${checked}.\n`);
  process.exit(1);
}

process.stdout.write(`Inline JavaScript syntax check passed: ${checked} blocks across ${htmlFiles.length} HTML files.\n`);
