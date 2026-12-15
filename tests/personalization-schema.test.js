"use strict";

const { test } = require("node:test");
const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const catalog = fs.readFileSync(path.join(root, "js/catalog.js"), "utf8");
const personalizer = fs.readFileSync(path.join(root, "personalizar.js"), "utf8");

test("all 31 gift templates remain represented in the catalog", () => {
  const templates = [...catalog.matchAll(/\{\s*id:\s*"([^"]+)"[\s\S]*?path:\s*"([^"]+)"/g)];
  assert.equal(templates.length, 31);
  assert.equal(new Set(templates.map(match => match[1])).size, 31);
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
