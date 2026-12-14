#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const catalogPath = path.join(root, "js", "catalog.js");
const catalogSource = fs.readFileSync(catalogPath, "utf8");
const entries = [...catalogSource.matchAll(/\{\s*id:\s*"([^"]+)"[\s\S]*?path:\s*"([^"]+)"/g)]
  .map((match) => ({ id: match[1], page: match[2] }));

if (entries.length !== 31) {
  throw new Error(\`Expected 31 catalog experiences, found \${entries.length}.\`);
}

const cssPath = path.join(root, "gift-experience-enhancements.css");
const jsPath = path.join(root, "gift-experience-enhancements.js");
if (!fs.existsSync(cssPath) || !fs.existsSync(jsPath)) {
  throw new Error("Shared gift enhancement assets are missing.");
}

const css = fs.readFileSync(cssPath, "utf8");
const js = fs.readFileSync(jsPath, "utf8");
if (!/prefers-reduced-motion\s*:\s*reduce/.test(css) || !/lc-heart-burst/.test(css)) {
  throw new Error("Shared styles must include the reduced-motion-aware romantic reveal effect.");
}
if (!/focus-visible/.test(css) || !/keydown/.test(js) ||
    !/loading\s*=\s*'lazy'/.test(js) || !/addRomanticRevealEffect/.test(js)) {
  throw new Error("Keyboard, media, or romantic reveal enhancements are incomplete.");
}

const errors = [];
for (const entry of entries) {
  const htmlPath = path.resolve(root, entry.page);
  if (!htmlPath.startsWith(root + path.sep) || !fs.existsSync(htmlPath)) {
    errors.push(\`\${entry.id}: missing catalog page \${entry.page}\`);
    continue;
  }
  const html = fs.readFileSync(htmlPath, "utf8");
  const cssRef = "../gift-experience-enhancements.css";
  const jsRef = "../gift-experience-enhancements.js";
  if (!html.includes(cssRef)) errors.push(\`\${entry.id}: shared stylesheet not linked\`);
  if (!html.includes(jsRef)) errors.push(\`\${entry.id}: shared enhancement script not linked\`);
  if ((html.match(/gift-experience-enhancements\.css/g) || []).length !== 1) {
    errors.push(\`\${entry.id}: stylesheet must be included exactly once\`);
  }
  if ((html.match(/gift-experience-enhancements\.js/g) || []).length !== 1) {
    errors.push(\`\${entry.id}: script must be included exactly once\`);
  }
}

if (errors.length) {
  throw new Error("Gift enhancement checks failed:\n- " + errors.join("\n- "));
}

console.log(\`OK: accessibility, media, and romantic reveal enhancements are connected to all \${entries.length} catalog gifts.\`);
