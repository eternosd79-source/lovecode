// Generic campaign QR: opens the free 24-hour gift experience without
// identifying a business or storing attribution data.
(function initQrOffer() {
    const params = new URLSearchParams(window.location.search);
    if ((params.get('promo') || '').trim().toLowerCase() !== 'regalo') return;

    const banner = document.getElementById('qrOfferBanner');
    const cta = document.getElementById('qrOfferCta');
    if (!banner) return;

    if (cta) {
        cta.addEventListener('click', () => {
            const freeFilter = document.querySelector('.filter-btn[data-cat="Gratis"]');
            if (freeFilter) freeFilter.click();
        });
    }

    banner.hidden = false;
})();
