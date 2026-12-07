#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const excludedDirectories = new Set([
  ".git",
  ".next",
  "node_modules",
  "fa",
  "thumbs_gen",
]);
const manifestPath = path.join(root, "manifest.json");
const serviceWorkerPath = path.join(root, "sw.js");

function readText(filePath) {
  if (!fs.existsSync(filePath)) {
    throw new Error(`Required file is missing: ${path.relative(root, filePath)}`);
  }
  return fs.readFileSync(filePath, "utf8");
}

function resolveLocalAsset(rawValue, source) {
  if (typeof rawValue !== "string" || !rawValue.trim()) {
    throw new Error(`Empty asset path declared in ${source}`);
  }

  const value = rawValue.trim();
  if (/^(?:https?:)?\/\//i.test(value) || /^[a-z][a-z0-9+.-]*:/i.test(value)) {
    return null; // External/data URLs are not local files.
  }

  const pathname = value.split(/[?#]/, 1)[0];
  let decoded;
  try {
    decoded = decodeURIComponent(pathname);
  } catch {
    throw new Error(`Invalid URL encoding in ${source}: ${value}`);
  }

  const relativePath = decoded.replace(/^\/+/, "");
  const absolutePath = path.resolve(root, relativePath);
  if (!absolutePath.startsWith(root + path.sep)) {
    throw new Error(`Asset escapes the repository root in ${source}: ${value}`);
  }
  if (!fs.existsSync(absolutePath) || !fs.statSync(absolutePath).isFile()) {
    throw new Error(`Missing local asset in ${source}: ${value}`);
  }
  return relativePath;
}

function collectHtmlFiles(directory, result = []) {
  for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
    const absolutePath = path.join(directory, entry.name);
    if (entry.isDirectory()) {
      if (!excludedDirectories.has(entry.name)) {
        collectHtmlFiles(absolutePath, result);
      }
      continue;
    }
    if (entry.isFile() && entry.name.toLowerCase().endsWith(".html")) {
      result.push(absolutePath);
    }
  }
  return result;
}

function resolveHtmlAsset(rawValue, htmlFile) {
  const value = rawValue.trim();
  if (
    !value ||
    value.startsWith("#") ||
    /^(?:[a-z][a-z0-9+.-]*:|\/\/)/i.test(value)
  ) {
    return null;
  }

  const pathname = value.split(/[?#]/, 1)[0];
  if (!pathname) return null;

  let decoded;
  try {
    decoded = decodeURIComponent(pathname);
  } catch {
    throw new Error(
      "Invalid URL encoding in " + path.relative(root, htmlFile) + ": " + value
    );
  }

  const baseDirectory = decoded.startsWith("/")
    ? root
    : path.dirname(htmlFile);
  let absolutePath = path.resolve(baseDirectory, decoded.replace(/^\/+/, ""));

  if (!absolutePath.startsWith(root + path.sep) && absolutePath !== root) {
    throw new Error(
      "Local HTML asset escapes repository root in " +
        path.relative(root, htmlFile) + ": " + value
    );
  }

  if (fs.existsSync(absolutePath) && fs.statSync(absolutePath).isDirectory()) {
    absolutePath = path.join(absolutePath, "index.html");
  } else if (
    !path.extname(absolutePath) &&
    !fs.existsSync(absolutePath) &&
    fs.existsSync(path.join(absolutePath, "index.html"))
  ) {
    absolutePath = path.join(absolutePath, "index.html");
  }

  if (!fs.existsSync(absolutePath) || !fs.statSync(absolutePath).isFile()) {
    throw new Error(
      "Missing local HTML asset in " + path.relative(root, htmlFile) + ": " + value
    );
  }

  return path.relative(root, absolutePath);
}

function checkHtmlLocalAssets() {
  const htmlFiles = collectHtmlFiles(root).sort();
  const checked = new Set();
  const attributePattern = /\b(?:src|href|poster)\s*=\s*(["'])(.*?)\1/gi;

  for (const htmlFile of htmlFiles) {
    const html = fs.readFileSync(htmlFile, "utf8");
    // Ignore commented-out examples and optional resources.
    const activeHtml = html.replace(/<!--[\s\S]*?-->/g, "");
    attributePattern.lastIndex = 0;
    let match;
    while ((match = attributePattern.exec(activeHtml)) !== null) {
      const resolved = resolveHtmlAsset(match[2], htmlFile);
      if (resolved) checked.add(resolved);
    }
  }

  return { htmlFiles: htmlFiles.length, assets: [...checked] };
}

function checkManifest() {
  const manifest = JSON.parse(readText(manifestPath));
  const icons = Array.isArray(manifest.icons) ? manifest.icons : [];
  if (icons.length === 0) {
    throw new Error("manifest.json must declare at least one application icon");
  }

  const results = [];
  for (const icon of icons) {
    const local = resolveLocalAsset(icon.src, "manifest.json");
    if (local) results.push(local);
  }
  return results;
}

function checkCatalogThumbnails() {
  const source = readText(path.join(root, "js", "catalog.js"));
  const templatePaths = [
    ...source.matchAll(/\bpath\s*:\s*(["'])([^"']+index\.html)\1/g),
  ].map(match => match[2]);
  const uniqueTemplatePaths = [...new Set(templatePaths)];

  if (uniqueTemplatePaths.length === 0) {
    throw new Error("js/catalog.js must declare at least one template path");
  }

  const results = [];
  for (const templatePath of uniqueTemplatePaths) {
    const thumbnailPath = templatePath.replace(/index\.html$/, "thumb.png");
    const local = resolveLocalAsset(thumbnailPath, "js/catalog.js catalog thumbnails");
    if (local) results.push(local);
  }

  return { templates: uniqueTemplatePaths.length, assets: results };
}

function checkServiceWorker() {
  const source = readText(serviceWorkerPath);
  const match = source.match(/const\s+STATIC_ASSETS\s*=\s*\[([\s\S]*?)\]\s*;/);
  if (!match) throw new Error("sw.js must declare a STATIC_ASSETS array");

  const entries = [...match[1].matchAll(/["']([^"']+)["']/g)].map(item => item[1]);
  if (entries.length === 0) throw new Error("sw.js STATIC_ASSETS must not be empty");

  const results = [];
  for (const asset of entries) {
    const local = resolveLocalAsset(asset, "sw.js STATIC_ASSETS");
    if (local) results.push(local);
  }
  return results;
}

try {
  const pwaAssets = [...new Set([...checkManifest(), ...checkServiceWorker()])];
  const htmlResult = checkHtmlLocalAssets();
  const catalogResult = checkCatalogThumbnails();
  const checked = new Set([
    ...pwaAssets,
    ...htmlResult.assets,
    ...catalogResult.assets,
  ]);

  process.stdout.write(
    "Public asset check passed: " + checked.size +
      " local assets, " + htmlResult.htmlFiles + " HTML pages and " +
      catalogResult.templates + " catalog thumbnails checked.\n"
  );
} catch (error) {
  process.stderr.write("Public asset check failed: " + error.message + "\n");
  process.exit(1);
}
