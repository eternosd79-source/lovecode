"use strict";

const assert = require("node:assert/strict");
const { spawnSync } = require("node:child_process");
const path = require("node:path");
const test = require("node:test");

const guardPath = path.join(__dirname, "..", "scripts", "assert-local-database-url.js");

function runGuard(databaseUrl, options = {}) {
  const env = { ...process.env };
  if (options.omitUrl) {
    delete env.DATABASE_URL;
  } else {
    env.DATABASE_URL = databaseUrl;
  }

  return spawnSync(process.execPath, [guardPath], {
    encoding: "utf8",
    env,
  });
}

test("allows PostgreSQL URLs that explicitly target localhost or IPv4 loopback", () => {
  for (const url of [
    "postgresql://postgres:postgres@localhost:5432/lovecode_test",
    "postgres://postgres@127.0.0.1:5432/lovecode_test",
  ]) {
    const result = runGuard(url);
    assert.equal(result.status, 0, result.stderr);
    assert.match(result.stdout, /verified as loopback/);
  }
});

test("allows IPv6 loopback", () => {
  const result = runGuard("postgresql://postgres@[::1]:5432/lovecode_test");
  assert.equal(result.status, 0, result.stderr);
});

test("rejects a remote hostname, including a hosted database endpoint", () => {
  for (const host of [
    "db.example.com",
    "project-ref.supabase.co",
    "aws-0-us-east-1.pooler.supabase.com",
  ]) {
    const result = runGuard(`postgresql://postgres:secret@${host}:5432/postgres`);
    assert.notEqual(result.status, 0);
    assert.match(result.stderr, /Remote database targets are blocked/);
  }
});

test("rejects a remote host override even when the URL hostname is localhost", () => {
  const result = runGuard(
    "postgresql://postgres@localhost:5432/lovecode_test?host=db.example.com"
  );
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Remote database targets are blocked/);
});

test("rejects a remote hostaddr override", () => {
  const result = runGuard(
    "postgresql://postgres@localhost:5432/lovecode_test?hostaddr=203.0.113.10"
  );
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /Remote database targets are blocked/);
});

test("rejects libpq service profiles and non-PostgreSQL URLs", () => {
  const service = runGuard("postgresql://postgres@localhost/lovecode_test?service=production");
  assert.notEqual(service.status, 0);
  assert.match(service.stderr, /service profiles are not accepted/);

  const wrongProtocol = runGuard("mysql://root@localhost/lovecode_test");
  assert.notEqual(wrongProtocol.status, 0);
  assert.match(wrongProtocol.stderr, /only PostgreSQL URLs are accepted/);
});

test("rejects a missing DATABASE_URL", () => {
  const result = runGuard(undefined, { omitUrl: true });
  assert.notEqual(result.status, 0);
  assert.match(result.stderr, /DATABASE_URL is required/);
});
