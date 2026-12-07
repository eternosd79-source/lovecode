"use strict";

const assert = require("node:assert/strict");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");
const test = require("node:test");

const workerSource = fs.readFileSync(path.join(__dirname, "..", "sw.js"), "utf8");
const APP_ORIGIN = "https://app.example.test";

function request(url, mode = "cors", destination = "") {
  return {
    url: new URL(url, APP_ORIGIN).href,
    method: "GET",
    mode,
    destination,
  };
}

function createWorker(fetchImpl) {
  const listeners = new Map();
  const cacheStores = new Map();

  const normalizeRequest = value => typeof value === "string" ? value : value.url;

  const createCache = () => ({
    async addAll(paths) {
      for (const assetPath of paths) {
        const url = new URL(assetPath, self.registration.scope).href;
        cacheStores.get(CACHE_NAME).set(url, new Response(
          new URL(url).pathname.endsWith("/index.html") ? "PUBLIC APP SHELL" : "PUBLIC ASSET"
        ));
      }
    },
    async match(value) {
      return cacheStores.get(CACHE_NAME).get(normalizeRequest(value)) || null;
    },
    async put(value, response) {
      cacheStores.get(CACHE_NAME).set(normalizeRequest(value), response.clone());
    },
    async keys() {
      return [...cacheStores.get(CACHE_NAME).keys()].map(url => ({ url }));
    },
  });

  const CACHE_NAME = "cc-v4.1.5";
  const cache = createCache();
  const caches = {
    async open(name) {
      if (!cacheStores.has(name)) cacheStores.set(name, new Map());
      return cache;
    },
    async keys() {
      return [...cacheStores.keys()];
    },
    async delete(name) {
      return cacheStores.delete(name);
    },
    async match(value) {
      const key = normalizeRequest(value);
      for (const store of cacheStores.values()) {
        if (store.has(key)) return store.get(key);
      }
      return null;
    },
  };

  const self = {
    location: new URL(APP_ORIGIN),
    registration: { scope: `${APP_ORIGIN}/` },
    clients: { claim: async () => undefined },
    skipWaiting: async () => undefined,
    addEventListener(type, handler) {
      listeners.set(type, handler);
    },
  };

  vm.runInNewContext(workerSource, {
    self,
    caches,
    URL,
    Response,
    fetch: fetchImpl,
    console: { log() {}, warn() {}, error() {} },
  }, { filename: "sw.js" });

  return {
    cacheNames: () => caches.keys(),
    cachedUrls: async () => {
      const urls = [];
      for (const name of await caches.keys()) {
        const store = cacheStores.get(name);
        urls.push(...store.keys());
      }
      return urls;
    },
    async install() {
      let pending = Promise.resolve();
      listeners.get("install")({ waitUntil(value) { pending = Promise.resolve(value); } });
      await pending;
    },
    async activate() {
      let pending = Promise.resolve();
      listeners.get("activate")({ waitUntil(value) { pending = Promise.resolve(value); } });
      await pending;
    },
    async fetch(requestValue) {
      let responsePromise;
      listeners.get("fetch")({
        request: requestValue,
        respondWith(value) { responsePromise = Promise.resolve(value); },
      });
      assert.ok(responsePromise, "fetch handler must call respondWith");
      return responsePromise;
    },
  };
}

test("installs the public storefront shell in CacheStorage", async () => {
  const worker = createWorker(async () => new Response("network"));
  await worker.install();

  const cacheNames = await worker.cacheNames();
  assert.deepEqual(cacheNames, ["cc-v4.1.5"]);

  const cachedUrls = await worker.cachedUrls();
  assert.ok(
    cachedUrls.some(url => new URL(url).pathname === "/index.html"),
    "public index.html should be precached"
  );
  assert.ok(
    cachedUrls.every(url => new URL(url).origin === APP_ORIGIN),
    "precache must contain only same-origin public assets"
  );
});

test("never caches private admin documents and returns no-store 503 while offline", async () => {
  let online = true;
  const worker = createWorker(async () => {
    if (!online) throw new TypeError("offline");
    return new Response("PRIVATE ADMIN DOCUMENT", { status: 200 });
  });
  await worker.install();

  const adminRequest = request(
    "/admin.html?token=private-cache-sentinel",
    "navigate",
    "document"
  );
  const onlineResponse = await worker.fetch(adminRequest);
  assert.equal(onlineResponse.status, 200);

  const cachedBeforeOffline = await worker.cachedUrls();
  assert.equal(
    cachedBeforeOffline.some(url => new URL(url).pathname === "/admin.html"),
    false,
    "admin HTML must never be stored in CacheStorage"
  );
  assert.equal(
    cachedBeforeOffline.some(url => url.includes("private-cache-sentinel")),
    false,
    "private URL tokens must never enter CacheStorage"
  );

  online = false;
  const offlineResponse = await worker.fetch(adminRequest);
  assert.equal(offlineResponse.status, 503);
  assert.equal(offlineResponse.headers.get("Cache-Control"), "no-store");
  assert.match(await offlineResponse.text(), /Reconéctate para consultar tus pedidos/);
});

test("serves the cached public app shell for offline root navigation", async () => {
  const worker = createWorker(async () => {
    throw new TypeError("offline");
  });
  await worker.install();

  const response = await worker.fetch(request("/", "navigate", "document"));
  assert.equal(response.status, 200);
  assert.equal(await response.text(), "PUBLIC APP SHELL");
});

test("does not cache Supabase API responses", async () => {
  const worker = createWorker(async () => new Response("PRIVATE ORDER DATA", { status: 200 }));
  await worker.install();

  const apiResponse = await worker.fetch({
    url: "https://project.supabase.co/rest/v1/orders?token=private-api-sentinel",
    method: "GET",
    mode: "cors",
    destination: "",
  });
  assert.equal(apiResponse.status, 200);

  const cachedUrls = await worker.cachedUrls();
  assert.equal(
    cachedUrls.some(url => url.includes("supabase.co")),
    false,
    "Supabase API responses must remain network-only"
  );
  assert.equal(
    cachedUrls.some(url => url.includes("private-api-sentinel")),
    false,
    "private API query strings must not be cached"
  );
});
