"use strict";

const fs = require("node:fs");
const http = require("node:http");
const path = require("node:path");

const root = path.resolve(__dirname, "..");
const host = "127.0.0.1";
const port = Number.parseInt(process.env.PORT || "4173", 10);

const contentTypes = {
  ".avif": "image/avif",
  ".css": "text/css; charset=utf-8",
  ".gif": "image/gif",
  ".html": "text/html; charset=utf-8",
  ".ico": "image/x-icon",
  ".jpeg": "image/jpeg",
  ".jpg": "image/jpeg",
  ".js": "text/javascript; charset=utf-8",
  ".json": "application/json; charset=utf-8",
  ".m4a": "audio/mp4",
  ".mp3": "audio/mpeg",
  ".mp4": "video/mp4",
  ".ogg": "audio/ogg",
  ".png": "image/png",
  ".svg": "image/svg+xml",
  ".ttf": "font/ttf",
  ".txt": "text/plain; charset=utf-8",
  ".webmanifest": "application/manifest+json",
  ".webp": "image/webp",
  ".woff": "font/woff",
  ".woff2": "font/woff2",
};

function sendError(response, statusCode, message) {
  response.writeHead(statusCode, {
    "Cache-Control": "no-store",
    "Content-Type": "text/plain; charset=utf-8",
    "X-Content-Type-Options": "nosniff",
  });
  response.end(message);
}

const server = http.createServer((request, response) => {
  if (request.method !== "GET" && request.method !== "HEAD") {
    response.setHeader("Allow", "GET, HEAD");
    sendError(response, 405, "Method not allowed");
    return;
  }

  let pathname;
  try {
    pathname = decodeURIComponent(new URL(request.url, `http://${host}:${port}`).pathname);
  } catch {
    sendError(response, 400, "Invalid request path");
    return;
  }

  if (pathname.includes("\0")) {
    sendError(response, 400, "Invalid request path");
    return;
  }

  const relativePath = pathname.replace(/^\/+/, "") || "index.html";
  let target = path.resolve(root, relativePath);
  if (target !== root && !target.startsWith(root + path.sep)) {
    sendError(response, 403, "Forbidden");
    return;
  }

  try {
    let stats = fs.statSync(target);
    if (stats.isDirectory()) {
      target = path.join(target, "index.html");
      stats = fs.statSync(target);
    }
    if (!stats.isFile()) {
      sendError(response, 404, "Not found");
      return;
    }

    response.writeHead(200, {
      "Cache-Control": "no-store",
      "Content-Length": stats.size,
      "Content-Type": contentTypes[path.extname(target).toLowerCase()] || "application/octet-stream",
      "X-Content-Type-Options": "nosniff",
    });
    if (request.method === "HEAD") {
      response.end();
      return;
    }
    fs.createReadStream(target)
      .on("error", () => {
        if (!response.headersSent) sendError(response, 500, "Unable to read file");
        else response.destroy();
      })
      .pipe(response);
  } catch (error) {
    if (error && error.code === "ENOENT") {
      sendError(response, 404, "Not found");
      return;
    }
    sendError(response, 500, "Unable to serve file");
  }
});

server.listen(port, host, () => {
  process.stdout.write(`E2E static server listening on http://${host}:${port}\n`);
});

for (const signal of ["SIGINT", "SIGTERM"]) {
  process.on(signal, () => {
    server.close(() => process.exit(0));
  });
}
