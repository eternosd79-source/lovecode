"use strict";

const { test, expect } = require("@playwright/test");
const fs = require("node:fs");
const path = require("node:path");
const vm = require("node:vm");

test.beforeEach(async ({ page }) => {
  // The browser E2E suite covers the client-side storefront only.
  // External APIs/CDNs are intentionally blocked so no real Supabase
  // request, order, payment, or storage mutation can occur.
  await page.route("https://**/*", route => route.abort());
});

test("all 30 catalog gift pages load the shared enhancement assets", async ({ page }) => {
  const catalogSource = fs.readFileSync(path.resolve(__dirname, "../../js/catalog.js"), "utf8");
  const giftPaths = [...catalogSource.matchAll(/path:\s*"([^"]+)"/g)]
    .map(match => match[1]);

  expect(giftPaths).toHaveLength(30);
  for (const giftPath of giftPaths) {
    const response = await page.goto("/" + giftPath);
    expect(response, giftPath + " should return a response").not.toBeNull();
    expect(response.status(), giftPath + " should load successfully").toBe(200);
    await expect(page.locator('link[href="../gift-experience-enhancements.css"]')).toHaveCount(1);
    await expect(page.locator('script[src="../gift-experience-enhancements.js"]')).toHaveCount(1);
    await expect.poll(() => page.evaluate(() => window.__lovecodGiftEnhancementsLoaded === true)).toBe(true);
  }
});

test("each of the 30 gifts renders its own saved editable text fields on a fresh device", async ({ context }) => {
  const catalogSource = fs.readFileSync(path.resolve(__dirname, "../../js/catalog.js"), "utf8");
  const catalog = vm.runInNewContext(`${catalogSource}\ncatalogData`, {});
  expect(catalog).toHaveLength(30);

  for (const template of catalog) {
    const page = await context.newPage();
    await page.route('https://**/*', route => route.abort());
    const dynamicTexts = {};
    for (const field of template.editableTexts || []) {
      dynamicTexts[field.id] = field.id === "cards-text"
        ? Array.from({ length: 6 }, (_, i) => `PRUEBA ${template.id} ${field.id} ${i + 1}`).join("\n")
        : `PRUEBA ${template.id} ${field.id}`;
      if (field.selector) dynamicTexts[`__selector__${field.id}`] = field.selector;
    }

    await page.addInitScript(fixture => {
      window.__giftFixture = fixture;
      window.db = {
        functions: {
          invoke: async () => ({ data: window.__giftFixture, error: null }),
        },
      };
    }, {
      target_name: "Alison",
      custom_message: "Dedicatoria de prueba",
      custom_date: "2026-12-15",
      photo_urls: [],
      dynamic_texts: dynamicTexts,
    });

    try {
      const response = await page.goto(`/${template.path}?giftToken=11111111-1111-4111-8111-111111111111`);
      expect(response, `${template.id} should return a response`).not.toBeNull();
      expect(response.status(), `${template.id} should load successfully`).toBe(200);
      await expect.poll(() => page.evaluate(() => Boolean(window.ccData))).toBe(true);
      await expect(page.locator('body')).toContainText('Alison');

      for (const field of template.editableTexts || []) {
        const selector = field.selector || `#${field.id}, .${field.id}`;
        const target = page.locator(selector).first();
        if (await target.count()) {
          await expect(
            target,
            `${template.id} should expose the editable field "${field.id}"`
          ).toHaveText(`PRUEBA ${template.id} ${field.id}`);
          continue;
        }

        const stateValue = await page.evaluate(({ giftId, fieldId }) => {
          if (giftId === "libro" && fieldId.startsWith("chapter-")) {
            return window.__lovecodBookChapters?.[Number(fieldId.split("-")[1]) - 1];
          }
          if (giftId === "espacio" && fieldId === "space-phrases") return window.__lovecodSpacePhrases?.[0];
          if (giftId === "flores" && fieldId === "flower-phrases") return window.__lovecodFlowerPhrases?.[0];
          if (giftId === "galaxia" && fieldId === "orbit-messages") return window.__lovecodOrbitMessages?.[0];
          if (giftId === "jardin" && fieldId === "garden-phrases") return window.__lovecodGardenPhrases?.[0];
          if (giftId === "ruleta" && fieldId === "cards-text") return window.__lovecodRouletteCards?.[0];
          return null;
        }, { giftId: template.id, fieldId: field.id });
        const expected = field.id === "cards-text"
          ? `PRUEBA ${template.id} ${field.id} 1`
          : `PRUEBA ${template.id} ${field.id}`;
        expect(stateValue, `${template.id} should apply custom field "${field.id}"`).toBe(expected);
      }
    } finally {
      await page.close();
    }
  }
});

test("a buyer private preview loads personalized text and shows a private-preview notice", async ({ page }) => {
  await page.addInitScript(() => {
    window.db = {
      functions: {
        invoke: async () => ({
          data: {
            target_name: "Alison",
            custom_message: "Dedicatoria privada",
            photo_urls: [],
            dynamic_texts: { title: "Vista privada de prueba" }
          },
          error: null
        })
      }
    };
  });
  await page.goto("/arbol/index.html?preview=11111111-1111-4111-8111-111111111111");
  await expect(page.getByText(/VISTA PREVIA PRIVADA/)).toBeVisible();
  await expect.poll(() => page.evaluate(() => Boolean(window.ccData && window.ccData.giftPreview))).toBe(true);
});

test("a public short gift code shows pending status without exposing the gift", async ({ page }) => {
  await page.addInitScript(() => {
    window.db = {
      functions: {
        invoke: async () => ({
          data: { giftUnavailable: true, deliveryStatus: "pending" },
          error: null
        })
      }
    };
  });
  await page.goto("/arbol/index.html?gift=ABCDEF123456");
  await expect(page.getByRole("heading", { name: "Tu regalo está en preparación" })).toBeVisible();
  await expect(page.getByText(/pendiente de aprobación/)).toBeVisible();
});

test("a reveal action gets a small heart effect and respects reduced motion", async ({ page }) => {
  await page.goto("/burbujas/index.html");
  await page.locator("#startBtn").click();
  await expect(page.locator(".lc-heart-burst span")).toHaveCount(7);

  await page.emulateMedia({ reducedMotion: "reduce" });
  await page.goto("/burbujas/index.html");
  await page.locator("#startBtn").click();
  await expect(page.locator(".lc-heart-burst")).toHaveCount(0);
});

test("admin panel remains locked until a valid administrator session is established", async ({ page }) => {
  await page.goto("/admin.html");

  await expect(page.locator("#loginOverlay")).toBeVisible();
  await expect(page.locator("#adminContent")).toBeHidden();
  await expect(page.locator("#adminEmail")).toHaveAttribute("type", "email");
  await expect(page.locator("#adminPass")).toHaveAttribute("type", "password");
  await expect(page.locator("#btnLogin")).toBeVisible();
});

test("Premium and Ultra prices and inclusions stay aligned in personalization", async ({ page }) => {
  await page.goto("/personalizar.html?t=arbol");

  const premium = page.locator("#pr_premium");
  const ultra = page.locator("#pr_ultra");
  await expect(premium).toContainText("$5.00");
  await expect(premium).toContainText("música");
  await expect(ultra).toContainText("$14.99");
  await expect(ultra).toContainText("Código fuente ZIP");

  await premium.click();
  await expect(page.locator("#secFoto")).toBeVisible();
  await expect(page.locator("#secMusica")).toBeVisible();
  await expect(page.locator("#barPrice")).toContainText("$5.00");

  await ultra.click();
  await expect(page.locator("#secFoto")).toBeVisible();
  await expect(page.locator("#secMusica")).toBeVisible();
  await expect(page.locator("#barPrice")).toContainText("$14.99");
});

test("storefront renders the complete catalog without local runtime or asset errors", async ({ page }) => {
  const runtimeErrors = [];
  const failedLocalResponses = [];

  page.on("pageerror", error => runtimeErrors.push(error.message));
  page.on("response", response => {
    if (
      response.url().startsWith("http://127.0.0.1:4173/") &&
      response.status() >= 400
    ) {
      failedLocalResponses.push({
        status: response.status(),
        url: response.url(),
      });
    }
  });

  await page.goto("/");
  await expect(page.locator(".product-card")).toHaveCount(30);

  const firstThumbnail = page.locator(".product-card img.card-thumb").first();
  await firstThumbnail.scrollIntoViewIfNeeded();
  await expect.poll(
    () => firstThumbnail.evaluate(img => img.complete && img.naturalWidth > 0)
  ).toBe(true);

  expect(runtimeErrors).toEqual([]);
  expect(failedLocalResponses).toEqual([]);
});

test("the generic QR campaign reveals the free offer and applies the free catalog filter", async ({ page }) => {
  await page.goto("/?promo=regalo");

  await expect(page.locator("#qrOfferBanner")).toBeVisible();
  await expect(page.locator("#qrOfferCta")).toBeVisible();
  await page.locator("#qrOfferCta").click();

  await expect(page.locator('.filter-btn[data-cat="Gratis"]')).toHaveClass(/active/);
  const cards = page.locator(".product-card");
  await expect.poll(() => cards.count()).toBeGreaterThan(0);

  const badges = await cards.locator(".preview-badge").allTextContents();
  expect(badges.length).toBeGreaterThan(0);
  expect(badges.every(badge => badge.includes("Gratis"))).toBe(true);
});

test("an unrelated campaign parameter does not reveal the free offer", async ({ page }) => {
  await page.goto("/?promo=otra-campana");
  await expect(page.locator("#qrOfferBanner")).toBeHidden();
  await expect(page.locator(".product-card")).toHaveCount(30);
});

test("catalog filters render only matching experiences and can return to all", async ({ page }) => {
  await page.goto("/");
  await page.locator('.filter-btn[data-cat="Cinemático"]').click();

  const cards = page.locator(".product-card");
  await expect.poll(() => cards.count()).toBeGreaterThan(0);
  const titles = await cards.locator("h3").allTextContents();
  const badges = await cards.locator(".preview-badge").allTextContents();

  expect(titles).toContain("Viaje Espacial");
  expect(badges.every(badge => badge.includes("Cinemático"))).toBe(true);

  await page.locator('.filter-btn[data-cat="all"]').click();
  await expect(cards).toHaveCount(30);
});

test("a premium preview opens the checkout wizard and supports safe navigation and close", async ({ page }) => {
  await page.goto("/");

  const treeCard = page.locator(".product-card").filter({
    hasText: "Árbol Flores Doradas",
  });
  await treeCard.locator(".btn-preview").click();

  await expect(page.locator("#previewModal")).toHaveClass(/active/);
  await expect(page.locator("#prevTitle")).toContainText("Árbol Flores Doradas");
  await expect(page.locator("#previewIframe")).toHaveAttribute("src", /arbol\/index\.html$/);

  await page.locator("#btnPreviewToBuy").click();

  await expect(page.locator("#checkoutModal")).toHaveClass(/active/);
  await expect(page.locator("#step1")).toHaveClass(/active/);
  await expect(page.locator("#lblSelectedTemplate")).toHaveText("Árbol Flores Doradas");
  await expect(page.locator('input[name="planType"]:checked')).toHaveValue(/Básico/);

  await page.locator("#btnNext").click();
  await expect(page.locator("#step2")).toHaveClass(/active/);
  await expect(page.locator("#progressBar")).toHaveAttribute("style", /width:\s*50%/);

  await page.locator("#btnNext").click();
  await expect(page.locator("#step3")).toHaveClass(/active/);

  await page.locator("#btnNext").click();
  await expect(page.locator("#step4")).toHaveClass(/active/);

  await page.locator("#btnPrev").click();
  await expect(page.locator("#step3")).toHaveClass(/active/);

  await page.locator("#btnCloseWizard").click();
  await expect(page.locator("#checkoutModal")).not.toHaveClass(/active/);
});

test("mobile navigation opens, closes after selecting catalog and avoids horizontal page overflow", async ({ page }) => {
  await page.setViewportSize({ width: 390, height: 844 });
  const runtimeErrors = [];
  page.on("pageerror", error => runtimeErrors.push(error.message));

  await page.goto("/");
  const hamburger = page.locator("#hamburgerBtn");
  const mobileMenu = page.locator("#mobileMenu");

  await expect(hamburger).toBeVisible();
  await expect(hamburger).toHaveAttribute("aria-controls", "mobileMenu");
  await expect(hamburger).toHaveAttribute("aria-expanded", "false");
  await expect(page.locator(".nav-links")).toBeHidden();
  await expect(mobileMenu).not.toHaveClass(/active/);

  await hamburger.click();
  await expect(hamburger).toHaveClass(/active/);
  await expect(hamburger).toHaveAttribute("aria-expanded", "true");
  await expect(hamburger).toHaveAttribute("aria-label", "Cerrar menú");
  await expect(mobileMenu).toHaveClass(/active/);
  await expect(page.getByRole("navigation", { name: "Navegación móvil" })).toBeVisible();
  await expect(page.locator("#mobileMenu a[href=\"#catalogo\"]").first()).toBeVisible();

  await page.keyboard.press("Escape");
  await expect(mobileMenu).not.toHaveClass(/active/);
  await expect(hamburger).toHaveAttribute("aria-expanded", "false");
  await expect(hamburger).toHaveAttribute("aria-label", "Abrir menú");
  await expect(hamburger).toBeFocused();

  await hamburger.click();
  await page.locator("#mobileMenu a[href=\"#catalogo\"]").first().click();
  await expect(mobileMenu).not.toHaveClass(/active/);
  await expect(hamburger).not.toHaveClass(/active/);
  await expect(hamburger).toHaveAttribute("aria-expanded", "false");
  await expect(page).toHaveURL(/#catalogo$/);

  const dimensions = await page.evaluate(() => ({
    viewportWidth: document.documentElement.clientWidth,
    documentWidth: document.documentElement.scrollWidth,
  }));
  expect(dimensions.documentWidth).toBeLessThanOrEqual(dimensions.viewportWidth + 1);
  expect(runtimeErrors).toEqual([]);
});


test("responsive layouts avoid horizontal overflow from mobile to wide desktop", async ({ page }) => {
  await page.goto("/");

  for (const width of [320, 360, 390, 430, 768, 1024, 1440]) {
    await page.setViewportSize({ width, height: 900 });
    const dimensions = await page.evaluate(() => {
      const viewportWidth = document.documentElement.clientWidth;
      const overflowingElements = Array.from(document.querySelectorAll("body *"))
        .map(element => {
          const rect = element.getBoundingClientRect();
          const rawClass = typeof element.className === "string" ? element.className : "";
          return {
            selector: `${element.tagName.toLowerCase()}${element.id ? `#${element.id}` : ""}${rawClass ? `.${rawClass.trim().split(/\s+/).join(".")}` : ""}`,
            left: Math.round(rect.left),
            right: Math.round(rect.right),
            width: Math.round(rect.width),
          };
        })
        .filter(element => element.right > viewportWidth + 1 || element.left < -1)
        .slice(0, 12);

      return {
        viewportWidth,
        documentWidth: document.documentElement.scrollWidth,
        overflowingElements,
      };
    });

    expect(
      dimensions.documentWidth,
      `Unexpected horizontal overflow at viewport width ${width}px. Elements: ${JSON.stringify(dimensions.overflowingElements)}`
    ).toBeLessThanOrEqual(dimensions.viewportWidth + 1);
  }
});




async function openServiceWorkerControlledPage(browser) {
  const context = await browser.newContext({
    baseURL: "http://127.0.0.1:4173",
    serviceWorkers: "allow",
  });
  await context.route("https://**/*", route => route.abort());

  const page = await context.newPage();
  await page.goto("/");
  await page.waitForFunction(
    () => Boolean(navigator.serviceWorker && navigator.serviceWorker.controller),
    null,
    { timeout: 15_000 }
  );

  return { context, page };
}

async function getServiceWorkerCacheUrls(page) {
  return page.evaluate(async () => {
    const cacheNames = await caches.keys();
    const entries = await Promise.all(cacheNames.map(async name => {
      const cache = await caches.open(name);
      return (await cache.keys()).map(request => request.url);
    }));
    return entries.flat();
  });
}

test("real browser Service Worker never caches admin documents and fails closed offline", async ({ browser }) => {
  const { context, page } = await openServiceWorkerControlledPage(browser);

  try {
    const onlineResponse = await page.goto("/admin.html?token=private-browser-sentinel");
    expect(onlineResponse).not.toBeNull();
    expect(onlineResponse.status()).toBe(200);

    const cachedBeforeOffline = await getServiceWorkerCacheUrls(page);
    expect(
      cachedBeforeOffline.some(url => new URL(url).pathname.endsWith("/admin.html"))
    ).toBe(false);
    expect(cachedBeforeOffline.some(url => url.includes("private-browser-sentinel"))).toBe(false);

    await context.setOffline(true);
    const offlineResponse = await page.reload();

    expect(offlineResponse).not.toBeNull();
    expect(offlineResponse.status()).toBe(503);
    expect(offlineResponse.headers()["cache-control"]).toBe("no-store");
    await expect(page.locator("body")).toContainText("Reconéctate para consultar tus pedidos");

    const cachedAfterOffline = await getServiceWorkerCacheUrls(page);
    expect(
      cachedAfterOffline.some(url => new URL(url).pathname.endsWith("/admin.html"))
    ).toBe(false);
    expect(cachedAfterOffline.some(url => url.includes("private-browser-sentinel"))).toBe(false);
  } finally {
    await context.close();
  }
});

test("real browser Service Worker serves the cached public storefront shell offline", async ({ browser }) => {
  const { context, page } = await openServiceWorkerControlledPage(browser);

  try {
    const cachedBeforeOffline = await getServiceWorkerCacheUrls(page);
    expect(
      cachedBeforeOffline.some(url => new URL(url).pathname.endsWith("/index.html"))
    ).toBe(true);

    await context.setOffline(true);
    const offlineResponse = await page.reload();

    expect(offlineResponse).not.toBeNull();
    expect(offlineResponse.status()).toBe(200);
    await expect(page.locator("body")).toContainText("CorazónCódigo");
  } finally {
    await context.close();
  }
});
