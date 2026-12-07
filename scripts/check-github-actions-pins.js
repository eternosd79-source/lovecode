"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const workflowsDirectory = path.join(root, ".github", "workflows");

function collectWorkflowFiles(directory, files = []) {
  for (const entry of fs.readdirSync(directory, { withFileTypes: true })) {
    const fullPath = path.join(directory, entry.name);
    if (entry.isDirectory()) {
      collectWorkflowFiles(fullPath, files);
    } else if (entry.isFile() && /\.(?:yaml|yml)$/i.test(entry.name)) {
      files.push(fullPath);
    }
  }
  return files;
}

const workflowFiles = collectWorkflowFiles(workflowsDirectory).sort();
assert.ok(workflowFiles.length > 0, "At least one GitHub Actions workflow must exist");

const failures = [];
let actionCount = 0;

for (const workflowFile of workflowFiles) {
  const relativePath = path.relative(root, workflowFile);
  const lines = fs.readFileSync(workflowFile, "utf8").split(/\r?\n/);

  lines.forEach((line, index) => {
    const match = line.match(/^\s*uses:\s*([^\s#]+)/);
    if (!match) return;

    actionCount += 1;
    const reference = match[1];

    if (reference.startsWith("./")) return;

    const githubAction = reference.match(
      /^[A-Za-z0-9_.-]+\/[A-Za-z0-9_.-]+(?:\/[A-Za-z0-9_.-]+)*@([0-9a-f]{40})$/i
    );

    if (!githubAction) {
      failures.push(
        relativePath + ":" + (index + 1) +
        " uses a mutable or unsupported action reference: " + reference
      );
    }
  });
}

if (failures.length > 0) {
  for (const failure of failures) {
    process.stderr.write("[ERROR] " + failure + "\n");
  }
  process.stderr.write(
    "\nGitHub Actions pin check failed: " + failures.length +
    " unpinned reference(s) found across " + actionCount + " action(s).\n"
  );
  process.exit(1);
}

assert.ok(actionCount > 0, "The workflow suite must reference at least one action");
process.stdout.write(
  "GitHub Actions pin check passed: " + actionCount +
  " action reference(s) use immutable 40-character commit SHAs across " +
  workflowFiles.length + " workflow file(s).\n"
);
