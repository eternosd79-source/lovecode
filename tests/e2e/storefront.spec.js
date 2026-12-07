"use strict";

const { test, expect } = require("@playwright/test");

test.beforeEach(async ({ page }) => {
  // The browser E2E suite covers the client-side storefront only.
  // External APIs/CDNs are intentionally blocked so no real Supabase
  // request, order, payment, or storage mutation can occur.
  await page.route("https://**/*", route => route.abort());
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
  await expect(page.locator(".product-card")).toHaveCount(31);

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
  await expect(page.locator(".product-card")).toHaveCount(31);
});

test("catalog filters render only matching experiences and can return to all", async ({ page }) => {
  await page.goto("/");
  await page.locator('.filter-btn[data-cat="Cinemático"]').click();

  const cards = page.locator(".product-card");
  await expect.poll(() => cards.count()).toBeGreaterThan(0);
  const titles = await cards.locator("h3").allTextContents();
  const badges = await cards.locator(".preview-badge").allTextContents();

  expect(titles).toContain("Boulevard Pareja");
  expect(badges.every(badge => badge.includes("Cinemático"))).toBe(true);

  await page.locator('.filter-btn[data-cat="all"]').click();
  await expect(cards).toHaveCount(31);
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


test("service worker caches only public assets and never serves private admin pages offline", async ({ page, context }) => {
  await page.goto("/");

  await expect.poll(
    () => page.evaluate(async () => {
      const registration = await navigator.serviceWorker.getRegistration();
      return Boolean(registration?.active && navigator.serviceWorker.controller);
    }),
    { timeout: 15000 }
  ).toBe(true);

  const adminStatus = await page.evaluate(async () => {
    const response = await fetch("./admin.html?token=private-cache-sentinel", {
      cache: "no-store",
    });
    return response.status;
  });
  expect(adminStatus).toBe(200);

  const cachedUrls = await page.evaluate(async () => {
    const urls = [];
    for (const cacheName of await caches.keys()) {
      const cache = await caches.open(cacheName);
      const requests = await cache.keys();
      urls.push(...requests.map(request => request.url));
    }
    return urls;
  });

  expect(cachedUrls.some(url => new URL(url).pathname.endsWith("/index.html"))).toBe(true);
  expect(cachedUrls.some(url => new URL(url).pathname.endsWith("/admin.html"))).toBe(false);
  expect(cachedUrls.some(url => url.includes("private-cache-sentinel"))).toBe(false);
  expect(cachedUrls.every(url => !new URL(url).searchParams.has("token"))).toBe(true);

  await context.setOffline(true);
  try {
    const publicShellResponse = await page.goto("/");
    expect(publicShellResponse?.status()).toBe(200);
    await expect(page).toHaveTitle(/CorazónCódigo/);

    const privatePageResponse = await page.goto("/admin.html?token=private-cache-sentinel");
    expect(privatePageResponse?.status()).toBe(503);
    await expect(page.locator("body")).toContainText("Reconéctate para consultar tus pedidos.");
  } finally {
    await context.setOffline(false);
  }
});
