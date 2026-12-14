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

  const addRomanticRevealEffect = () => {
    if (window.matchMedia?.('(prefers-reduced-motion: reduce)').matches) return;
    const positiveAction = /^(?:descubrir|abrir|ver los mensajes|sí(?:$|[,.!\s])|si(?:$|[,.!\s])|acepto|quiero|revelar|comenzar|empezar|sorpresa)/i;
    document.addEventListener('click', (event) => {
      const target = event.target?.closest?.('button, a, [role="button"], [onclick]');
      if (!target || target.disabled || target.getAttribute('aria-disabled') === 'true') return;
      const label = (target.innerText || target.getAttribute('aria-label') || target.title || '')
        .trim().replace(/\s+/g, ' ');
      if (!positiveAction.test(label)) return;

      const rect = target.getBoundingClientRect();
      const burst = document.createElement('div');
      burst.className = 'lc-heart-burst';
      burst.setAttribute('aria-hidden', 'true');
      burst.style.left = Math.round(rect.left + rect.width / 2) + 'px';
      burst.style.top = Math.round(rect.top + rect.height / 2) + 'px';

      const symbols = ['💗', '✨', '💕', '🌸', '💖', '💞', '💘'];
      const offsets = [
        [-38, -42], [-18, -64], [8, -52], [34, -38],
        [-48, -8], [45, -10], [0, -76]
      ];
      symbols.forEach((symbol, index) => {
        const particle = document.createElement('span');
        particle.textContent = symbol;
        particle.style.setProperty('--lc-dx', offsets[index][0] + 'px');
        particle.style.setProperty('--lc-dy', offsets[index][1] + 'px');
        particle.style.setProperty('--lc-delay', (index * 24) + 'ms');
        burst.appendChild(particle);
      });
      document.body.appendChild(burst);
      window.setTimeout(() => burst.remove(), 1250);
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
    addRomanticRevealEffect();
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
