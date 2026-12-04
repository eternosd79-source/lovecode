// ============================================================
// CORAZÓNCÓDIGO — AFFILIATES.JS
// Estado temporal: módulo pausado por endurecimiento RLS.
//
// El sistema original consultaba y modificaba directamente las tablas
// affiliates/referrals desde el navegador. La migración 008 restringe
// esas tablas a administradores hasta publicar RPCs específicas.
// Estas funciones globales se conservan para evitar errores de referencia,
// pero no consultan, insertan ni alteran datos.
// ============================================================

(function captureReferralIntent() {
    const params = new URLSearchParams(window.location.search);
    const rawCode = params.get('ref') || '';
    if (/^[A-Z0-9-]{4,32}$/i.test(rawCode)) {
        // Solo se conserva durante la pestaña actual; no acredita una comisión.
        window.__pendingReferralCode = rawCode.toUpperCase();
    }
})();

function getActiveRef() {
    return window.__pendingReferralCode || null;
}

async function trackReferral() {
    console.info('[Affiliates] Pausado: el registro de comisiones se reactivará mediante RPC segura.');
    return { ok: false, reason: 'temporarily_disabled' };
}
window.trackReferral = trackReferral;

async function createOrGetAffiliate() {
    console.info('[Affiliates] Pausado: el alta de afiliados requiere validación server-side.');
    return null;
}
window.createOrGetAffiliate = createOrGetAffiliate;

async function renderAffiliateDashboard() {
    return `
        <section class="affiliate-dashboard" role="status" aria-live="polite">
            <h4><i class="fa-solid fa-users" aria-hidden="true"></i> Programa de afiliados</h4>
            <p>El panel de afiliados está en actualización para proteger los datos y validar las comisiones desde el servidor.</p>
            <p>Contacta a soporte para conocer cuándo estará disponible.</p>
        </section>
    `;
}
window.renderAffiliateDashboard = renderAffiliateDashboard;

function copyAffiliateLink() {
    console.info('[Affiliates] Copia de enlaces desactivada mientras se implementa el sistema seguro.');
}
window.copyAffiliateLink = copyAffiliateLink;
