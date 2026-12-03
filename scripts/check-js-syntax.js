#!/usr/bin/env node
"use strict";

const fs = require("node:fs");
const path = require("node:path");
const { spawnSync } = require("node:child_process");

const root = path.resolve(__dirname, "..");
const excludedDirectories = new Set([
  ".git",
  ".next",
  "node_modules",
  "fa",
  "thumbs_gen",
]);
const excludedFiles = new Set([
  "three.min.js",
  "qrcode.min.js",
]);

function collectJavaScript(directory, result = []) {
  for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
    const absolutePath = path.join(directory, entry.name);
    const relativePath = path.relative(root, absolutePath);

    if (entry.isDirectory()) {
      if (!excludedDirectories.has(entry.name)) {
        collectJavaScript(absolutePath, result);
      }
      continue;
    }

    if (
      entry.isFile() &&
      entry.name.endsWith(".js") &&
      !excludedFiles.has(entry.name)
    ) {
      result.push(relativePath);
    }
  }
  return result;
}

const files = collectJavaScript(root).sort();
const failures = [];

for (const relativePath of files) {
  const absolutePath = path.join(root, relativePath);
  const check = spawnSync(process.execPath, ["--check", absolutePath], {
    encoding: "utf8",
  });

  if (check.status !== 0) {
    failures.push({ file: relativePath, output: check.stderr || check.stdout });
  }
}

if (failures.length > 0) {
  for (const failure of failures) {
    process.stderr.write(`\n[ERROR] ${failure.file}\n${failure.output}\n`);
  }
  process.stderr.write(`\nSyntax check failed: ${failures.length}/${files.length} files.\n`);
  process.exit(1);
}

process.stdout.write(`Syntax check passed: ${files.length} JavaScript files.\n`);
