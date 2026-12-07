"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const canonicalOrigin = "https://corazoncodigo.me";

function read(relativePath) {
  return fs.readFileSync(path.join(root, relativePath), "utf8");
}

function readRobotsMeta(html, file) {
  const match = html.match(/<meta\s+name=["']robots["']\s+content=["']([^"']+)["']/i);
  assert.ok(match, file + " must declare a robots policy");
  return match[1].toLowerCase();
}

function readCanonical(html, file) {
  const match = html.match(/<link\s+rel=["']canonical["']\s+href=["']([^"']+)["']/i);
  assert.ok(match, file + " must declare a canonical URL");
  return match[1];
}

const manifest = JSON.parse(read("manifest.json"));
assert.equal(manifest.start_url, "./", "PWA start_url must be relative to its deployment directory");
assert.equal(manifest.scope, "./", "PWA scope must support root and subpath deployments");

for (const icon of manifest.icons || []) {
  assert.ok(icon.src.startsWith("./"), "PWA icon must use a relative path: " + icon.src);
  assert.ok(fs.existsSync(path.join(root, icon.src.slice(2))), "PWA icon does not exist: " + icon.src);
}

for (const shortcut of manifest.shortcuts || []) {
  assert.ok(shortcut.url.startsWith("./"), "PWA shortcut must use a relative path: " + shortcut.url);
  const shortcutUrl = new URL(shortcut.url, "https://example.test/project/manifest.json");
  assert.ok(shortcutUrl.pathname.startsWith("/project/"), "Shortcut escaped the app scope: " + shortcut.url);
}

const publicPages = new Map([
  ["/", "index.html"],
  ["/como-funciona.html", "como-funciona.html"],
  ["/preguntas-frecuentes.html", "preguntas-frecuentes.html"],
  ["/privacidad.html", "privacidad.html"],
  ["/terminos.html", "terminos.html"],
  ["/cookies.html", "cookies.html"],
]);

const robots = read("robots.txt");
assert.match(robots, /^User-agent:\s*\*$/m, "robots.txt must define the general crawler policy");
assert.match(robots, /^Allow:\s*\/$/m, "robots.txt must allow public pages");
assert.match(robots, /^Disallow:\s*\/\*\?\*$/m, "robots.txt must avoid indexing parameterized campaign and tracking URLs");
assert.ok(
  robots.split(/\r?\n/).some(line => line.trim() === "Sitemap: " + canonicalOrigin + "/sitemap.xml"),
  "robots.txt must point to the canonical sitemap"
);

const sitemap = read("sitemap.xml");
assert.match(sitemap, /^<\?xml version="1\.0" encoding="UTF-8"\?>/);
assert.match(sitemap, /<urlset\s+xmlns=["']http:\/\/www\.sitemaps\.org\/schemas\/sitemap\/0\.9["']>/);
const locations = [...sitemap.matchAll(/<loc>([^<]+)<\/loc>/g)].map(match => match[1]);
const expectedUrls = [...publicPages.keys()].map(route => route === "/" ? canonicalOrigin : canonicalOrigin + route);
assert.deepEqual([...locations].sort(), [...expectedUrls].sort(), "sitemap must contain only the approved public canonical URLs");
assert.equal(new Set(locations).size, locations.length, "sitemap URLs must be unique");

for (const [route, file] of publicPages) {
  const html = read(file);
  const expectedCanonical = route === "/" ? canonicalOrigin : canonicalOrigin + route;
  assert.equal(readCanonical(html, file), expectedCanonical, file + " canonical must match sitemap");
  const robotsMeta = readRobotsMeta(html, file);
  assert.match(robotsMeta, /index/);
  assert.match(robotsMeta, /follow/);
}

const noindexPages = [
  "admin.html",
  "personalizar.html",
  "pasarela.html",
  "pasarela-debug.html",
  "test-pasarela.html",
  "test-bancos-simple.html",
  "index_prev.html",
];

for (const file of noindexPages) {
  const policy = readRobotsMeta(read(file), file);
  assert.match(policy, /noindex/, file + " must not be indexed");
  assert.match(policy, /nofollow/, file + " must not expose crawled workflow links");
}

const headers = read("_headers");
const headerBlocks = headers.split(/\\r?\\n\\s*\\r?\\n/);
for (const file of noindexPages) {
  const headerBlock = headerBlocks.find(block => {
    const firstLine = block.split(/\\r?\\n/, 1)[0];
    return firstLine.trim() === "/" + file;
  });
  assert.ok(headerBlock, "_headers must define a response block for " + file);
  assert.match(
    headerBlock,
    /^[ \\t]+X-Robots-Tag: noindex, nofollow$/mi,
    "_headers must send noindex for " + file
  );
}

console.log("SEO/PWA check passed: relative manifest scope, six canonical sitemap pages, crawler directives and seven noindex workflows.");
