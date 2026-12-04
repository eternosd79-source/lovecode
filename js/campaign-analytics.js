/* Privacy-minimized campaign attribution for CorazónCódigo. */
(function initCampaignAnalytics() {
  "use strict";

  if (window.CampaignAnalytics) return;

  const STORAGE_KEY = "cc_campaign_attribution_v1";
  const UTM_KEYS = {
    source: "utm_source",
    medium: "utm_medium",
    campaign: "utm_campaign",
    content: "utm_content"
  };
  const ALLOWED_EVENTS = new Set([
    "landing_view",
    "catalog_view",
    "catalog_cta_click",
    "gift_creation_started",
    "free_gift_created",
    "gift_opened",
    "paid_checkout_started",
    "paid_order_submitted"
  ]);

  function safeStorage(action, value) {
    try {
      if (action === "get") return sessionStorage.getItem(STORAGE_KEY);
      if (action === "set") sessionStorage.setItem(STORAGE_KEY, value);
      return null;
    } catch {
      return null;
    }
  }

  function normalize(value, fallback) {
    const result = String(value || fallback).trim().toLowerCase();
    return /^[a-z0-9._-]{1,80}$/.test(result) ? result : fallback;
  }

  function getAttribution() {
    const params = new URLSearchParams(window.location.search);
    const hasUtm = Object.values(UTM_KEYS).some((key) => params.has(key));
    let saved = {};
    const raw = safeStorage("get");
    if (raw) {
      try { saved = JSON.parse(raw) || {}; } catch { saved = {}; }
    }

    if (hasUtm) {
      const fresh = {
        source: normalize(params.get(UTM_KEYS.source), "direct"),
        medium: normalize(params.get(UTM_KEYS.medium), "none"),
        campaign: normalize(params.get(UTM_KEYS.campaign), "unattributed"),
        content: normalize(params.get(UTM_KEYS.content), "none")
      };
      safeStorage("set", JSON.stringify(fresh));
      return fresh;
    }

    return {
      source: normalize(saved.source, "direct"),
      medium: normalize(saved.medium, "none"),
      campaign: normalize(saved.campaign, "unattributed"),
      content: normalize(saved.content, "none")
    };
  }

  function track(eventName, options) {
    const event = String(eventName || "");
    if (!ALLOWED_EVENTS.has(event)) return Promise.resolve(false);

    const settings = options && typeof options === "object" ? options : {};
    const attribution = getAttribution();
    if (settings.once) {
      const onceKey = "cc_campaign_once_v1:" + event + ":" + window.location.pathname +
        ":" + attribution.source + ":" + attribution.medium + ":" +
        attribution.campaign + ":" + attribution.content;
      try {
        if (sessionStorage.getItem(onceKey) === "1") return Promise.resolve(false);
        sessionStorage.setItem(onceKey, "1");
      } catch {
        // Tracking is still allowed when browser storage is unavailable.
      }
    }

    const config = typeof window.getSupabaseConfig === "function"
      ? window.getSupabaseConfig()
      : null;
    if (!config?.url || !config?.key) return Promise.resolve(false);

    const payload = { event_name: event, ...attribution };
    return fetch(config.url.replace(/\/+$/, "") + "/functions/v1/track-campaign-event", {
      method: "POST",
      mode: "cors",
      credentials: "omit",
      keepalive: true,
      headers: {
        "Content-Type": "application/json",
        "apikey": config.key,
        "Authorization": "Bearer " + config.key
      },
      body: JSON.stringify(payload)
    }).then((response) => response.ok).catch(() => false);
  }

  window.CampaignAnalytics = Object.freeze({
    track,
    getAttribution
  });
})();
