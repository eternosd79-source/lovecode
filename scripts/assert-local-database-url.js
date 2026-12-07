"use strict";

const allowedHosts = new Set(["localhost", "127.0.0.1", "::1"]);

function refuse(reason) {
  process.stderr.write(`Refusing to run SQL migrations: ${reason}\n`);
  process.exit(1);
}

const rawUrl = process.env.DATABASE_URL;
if (!rawUrl) {
  refuse("DATABASE_URL is required.");
}

let databaseUrl;
try {
  databaseUrl = new URL(rawUrl);
} catch {
  refuse("DATABASE_URL must be a valid PostgreSQL connection URL.");
}

if (databaseUrl.protocol !== "postgres:" && databaseUrl.protocol !== "postgresql:") {
  refuse("only PostgreSQL URLs are accepted.");
}

if (databaseUrl.searchParams.has("service")) {
  refuse("libpq service profiles are not accepted because they can redirect the connection.");
}

const hostCandidates = [
  databaseUrl.hostname,
  ...databaseUrl.searchParams.getAll("host"),
  ...databaseUrl.searchParams.getAll("hostaddr"),
].filter(Boolean);

if (hostCandidates.length === 0) {
  refuse("the connection URL must identify a loopback host.");
}

for (const candidate of hostCandidates) {
  const hostname = candidate.trim().toLowerCase().replace(/^\\[|\\]$/g, "");
  if (!allowedHosts.has(hostname)) {
    refuse("only localhost, 127.0.0.1 or ::1 are allowed. Remote database targets are blocked.");
  }
}

process.stdout.write("Database target verified as loopback; local migration tests may proceed.\n");
