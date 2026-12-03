
// ============================================================
// BASE URL DYNAMICS (FIXES GITHUB PAGES TRAILING SLASH)
// ============================================================
function getBaseAppUrl() {
    // Intentar obtener la URL base de forma absoluta y limpia
    let url = window.location.href.split('?')[0].split('#')[0];
    
    // Si termina en un archivo (ej: index.html), lo eliminamos para quedarnos con el directorio
    if (url.match(/\/[^\/]+\.[^\/]+$/)) {
        url = url.substring(0, url.lastIndexOf('/'));
    }
    
    // Asegurar que termine en slash
    if (!url.endsWith('/')) {
        url += '/';
    }
    
    console.log("CC_Core: SITE_BASE_URL detectado como:", url);
    return url;
}
window.SITE_BASE_URL = getBaseAppUrl();

async function loadPublicPaidOrderCount() {
    const target = document.getElementById('statActivatedGifts');
    if (!target || !window.db) return;

    try {
        const { data, error } = await window.db.rpc('get_public_paid_order_count');
        if (error) throw error;
        const count = Number(data);
        if (!Number.isSafeInteger(count) || count < 0) throw new Error('Aggregate counter returned an invalid value');
        target.textContent = new Intl.NumberFormat('es-EC').format(count);
    } catch (error) {
        // A missing counter must not break the storefront or expose row data.
        target.textContent = '—';
        console.warn('[Storefront] Public aggregate counter unavailable:', error?.message || error);
    }
}

// ============================================================
// CORAZÓNCÓDIGO — CONFIG GLOBAL, SUPABASE & BIBLIOTECA DE MÚSICA
// Credenciales desde env-config.js (window.CC_ENV)
// ============================================================

// Esperar a que env-config.js esté listo (con timeout de seguridad)
let attempts = 0;
const waitForEnvConfig = setInterval(() => {
    if (window.CC_ENV && window.CC_ENV.SUPABASE_URL && window.CC_ENV.SUPABASE_KEY) {
        clearInterval(waitForEnvConfig);
        initSupabase();
    } else if (attempts++ > 50) {
        clearInterval(waitForEnvConfig);
        console.error("⚠️ ENV_CONFIG no cargó correctamente. Usando fallback.");
        initSupabase();
    }
}, 100);

function initSupabase() {
    // Evitar múltiples instancias (GoTrueClient warning)
    if (window.db) {
        console.log("✓ Supabase ya inicializado, reutilizando instancia.");
        loadPublicPaidOrderCount();
        return;
    }
    // Se usa la función centralizada
    const { url: supabaseUrl, key: supabaseKey } = window.getSupabaseConfig();
    
    try {
        const lib = (typeof supabase !== 'undefined' && supabase.createClient)
            ? supabase
            : (typeof supabasejs !== 'undefined' ? supabasejs : null);
        if (lib) {
            window.db = lib.createClient(supabaseUrl, supabaseKey);
            console.log("✓ Supabase conectado correctamente.");
            loadPublicPaidOrderCount();
        }
    } catch (e) {
        console.error("Error inicializando Supabase:", e);
    }
}

// ============================================================
// BIBLIOTECA DE MÚSICA (Optimizado: mp3 128kbps para carga rápida)
// Base de Supabase Storage para los MP3 nativos (Bucket público)
const S3_MUSIC_URL = `${window.CC_ENV.SUPABASE_URL}/storage/v1/object/public/music_library/`;

const musicLibrary = [
    { name: "506",                          path: S3_MUSIC_URL + "506.mp3" },
    { name: "ADMV",                         path: S3_MUSIC_URL + "ADMV.mp3" },
    { name: "Acuérdate de mi",              path: S3_MUSIC_URL + "Acuerdate de mi.mp3" },
    { name: "Aprender a quererte",          path: S3_MUSIC_URL + "Aprender a quererte.mp3" },
    { name: "Así te pedí",                  path: S3_MUSIC_URL + "Asi te pedi.mp3" },
    { name: "Canción Bonita",               path: S3_MUSIC_URL + "Cancion Bonita.mp3" },
    { name: "Casa en el Aire",              path: S3_MUSIC_URL + "Casa en el Aire.mp3" },
    { name: "Chica Ideal",                  path: S3_MUSIC_URL + "Chica Ideal.mp3" },
    { name: "Confieso",                     path: S3_MUSIC_URL + "Confieso.mp3" },
    { name: "Cuando nadie ve",              path: S3_MUSIC_URL + "Cuando nadie ve.mp3" },
    { name: "Destino",                      path: S3_MUSIC_URL + "Destino.mp3" },
    { name: "Fantasía",                     path: S3_MUSIC_URL + "Fantasia.mp3" },
    { name: "Hoy es un buen día",           path: S3_MUSIC_URL + "Hoy es un buen dia.mp3" },
    { name: "Locuras mías",                 path: S3_MUSIC_URL + "Locuras mias.mp3" },
    { name: "Mar y Bosque",                 path: S3_MUSIC_URL + "Mar y Bosque.mp3" },
    { name: "Mon Amour",                    path: S3_MUSIC_URL + "Mon amour.mp3" },
    { name: "No se va",                     path: S3_MUSIC_URL + "No se va.mp3" },
    { name: "No te cambiaría",              path: S3_MUSIC_URL + "No te cambiaria.mp3" },
    { name: "Pero te conocí",               path: S3_MUSIC_URL + "Pero te conoci.mp3" },
    { name: "Persona Favorita",             path: S3_MUSIC_URL + "Persona Favorita.mp3" },
    { name: "Poeta",                        path: S3_MUSIC_URL + "Poeta.mp3" },
    { name: "Princesa",                     path: S3_MUSIC_URL + "Princesa.mp3" },
    { name: "Promesa",                      path: S3_MUSIC_URL + "Promesa.mp3" },
    { name: "Rizos",                        path: S3_MUSIC_URL + "Rizos.mp3" },
    { name: "Sirena",                       path: S3_MUSIC_URL + "Sirena.mp3" },
    { name: "Te Amo",                       path: S3_MUSIC_URL + "Te Amo.mp3" },
    { name: "Te voy amar",                  path: S3_MUSIC_URL + "Te voy amar.mp3" },
    { name: "The Reason",                   path: S3_MUSIC_URL + "The Reason.mp3" },
    { name: "The first time",               path: S3_MUSIC_URL + "The first time.mp3" },
    { name: "Vine a buscarte",              path: S3_MUSIC_URL + "Vine a buscarte.mp3" },
    { name: "Personalizada (Pegar link propio)", path: "custom" }
];

// ============================================================
// ESTADO GLOBAL DEL FORMULARIO
// ============================================================
let activePreviewModel = null;
let activeTemplateInfo = null;
let dataForm = {
    template: "",
    plan: "",
    destino: "",
    recipientName: "",
    targetName: "",
    date: "",
    message: "",
    photosUrl: "",
    musicUrl: "",
    musicStart: 0,
    musicDuration: 30
};

// ============================================================
// OBSERVABILIDAD BÁSICA (cliente)
// ============================================================
function throttleByKey(key, minMs) {
    const now = Date.now();
    const storageKey = `lc_throttle_${key}`;
    const last = Number.parseInt(sessionStorage.getItem(storageKey) || '0', 10);
    if (Number.isFinite(last) && now - last < minMs) return true;
    sessionStorage.setItem(storageKey, String(now));
    return false;
}

// Client-side database writes to operational telemetry are disabled.
// Re-enable only through an authenticated/rate-limited server-side endpoint.
async function logOrderEvent(_orderId, _eventType, _payload = {}) {
    return false;
}

async function logFrontendError(errorType, message, _context = {}) {
    if (errorType && message) {
        console.warn('[Observability]', String(errorType).slice(0, 80), String(message).slice(0, 500));
    }
    return false;
}

window.logOrderEvent = logOrderEvent;
window.logFrontendError = logFrontendError;
