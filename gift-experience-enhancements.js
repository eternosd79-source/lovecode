/* LoveCod shared progressive enhancements for the 31 existing gift experiences. */
(() => {
  'use strict';
  if (window.__lovecodGiftEnhancementsLoaded) return;
  window.__lovecodGiftEnhancementsLoaded = true;

  const makeImagesEfficient = () => {
    const images = Array.from(document.images || []);
    images.forEach((img, index) => {
      if (!img.hasAttribute('decoding')) img.decoding = 'async';
      if (index > 0 && !img.hasAttribute('loading')) img.loading = 'lazy';
    });
  };

  const makeInlineActionsKeyboardAccessible = (root = document) => {
    root.querySelectorAll('[onclick]').forEach((element) => {
      if (element.matches('a, button, input, select, textarea, summary, [tabindex]')) return;
      element.setAttribute('tabindex', '0');
      element.setAttribute('role', 'button');
      if (!element.hasAttribute('aria-label')) {
        const label = (element.innerText || element.textContent || '').trim().replace(/\s+/g, ' ');
        if (label) element.setAttribute('aria-label', label.slice(0, 120));
      }
      if (element.dataset.lovecodKeyboardReady === 'true') return;
      element.dataset.lovecodKeyboardReady = 'true';
      element.addEventListener('keydown', (event) => {
        if (event.target !== element || (event.key !== 'Enter' && event.key !== ' ')) return;
        event.preventDefault();
        element.click();
      });
    });
  };

  const prepareMedia = () => {
    document.querySelectorAll('audio, video').forEach((media) => {
      if (!media.hasAttribute('preload')) media.preload = 'metadata';
    });
  };

  const enhance = () => {
    makeImagesEfficient();
    makeInlineActionsKeyboardAccessible();
    prepareMedia();
  };

  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', enhance, { once: true });
  } else {
    enhance();
  }

  if ('MutationObserver' in window && document.documentElement) {
    const observer = new MutationObserver((records) => {
      for (const record of records) {
        for (const node of record.addedNodes) {
          if (node.nodeType !== 1) continue;
          if (node.matches?.('img')) {
            if (!node.hasAttribute('decoding')) node.decoding = 'async';
            if (!node.hasAttribute('loading')) node.loading = 'lazy';
          }
          if (node.querySelectorAll) {
            makeInlineActionsKeyboardAccessible(node);
            node.querySelectorAll('img:not([decoding])').forEach((img) => { img.decoding = 'async'; });
            node.querySelectorAll('img:not([loading])').forEach((img) => { img.loading = 'lazy'; });
          }
        }
      }
    });
    observer.observe(document.documentElement, { childList: true, subtree: true });
  }
})();
