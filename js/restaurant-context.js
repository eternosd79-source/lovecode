// Restaurant QR context for the public storefront.
// The QR token is attribution metadata only. The database validates it again
// inside the order transaction before assigning any restaurant ownership.
(async function initRestaurantContext() {
    const params = new URLSearchParams(window.location.search);
    const qrToken = (params.get('qr') || '').trim();
    if (!qrToken) return;

    const banner = document.getElementById('restaurantContextBanner');
    const nameNode = document.getElementById('restaurantContextName');
    const tableNode = document.getElementById('restaurantContextTable');
    if (!banner || !nameNode || !tableNode) return;

    const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
    const showMessage = (message, isError = false) => {
        nameNode.textContent = isError ? 'Código QR no disponible' : message;
        tableNode.textContent = isError
            ? 'Solicita un nuevo código QR al restaurante.'
            : '';
        banner.style.borderColor = isError ? 'rgba(248,113,113,.5)' : 'rgba(233,30,140,.3)';
        banner.style.background = isError ? 'rgba(127,29,29,.16)' : 'rgba(233,30,140,.09)';
        banner.setAttribute('role', isError ? 'alert' : 'status');
        banner.hidden = false;
    };

    if (!uuidPattern.test(qrToken)) {
        showMessage('', true);
        return;
    }

    if (!window.db) {
        showMessage('', true);
        console.warn('[Restaurant QR] Supabase client is unavailable.');
        return;
    }

    try {
        const { data, error } = await window.db.rpc('get_restaurant_context', {
            p_qr_token: qrToken
        });
        if (error) throw error;

        const context = Array.isArray(data) ? data[0] : null;
        if (!context?.restaurant_name) {
            showMessage('', true);
            return;
        }

        nameNode.textContent = `Una experiencia de ${context.restaurant_name}`;
        tableNode.textContent = context.table_label
            ? ` · ${context.table_label}`
            : '';
        if (/^#[0-9a-f]{6}$/i.test(context.primary_color || '')) {
            banner.style.borderColor = context.primary_color;
        }
        banner.hidden = false;
    } catch (error) {
        console.warn('[Restaurant QR] Context lookup failed:', error?.message || error);
        showMessage('', true);
    }
})();
