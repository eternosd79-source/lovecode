// ============================================================
// CORAZÓNCÓDIGO — SERVICE WORKER (sw.js)
// Estrategia de caching: Network-First para dinámico, Cache-First para estático
// ============================================================

const CACHE_NAME = 'cc-v4.1.5';
const STATIC_ASSETS = [
    './index.html',
    './manifest.json',
    './favicon.svg',
    './style.css?v=10',
    './logo-mark.svg'
];

// ─────────────────────────────────────────────────────
// 1. INSTALL: Cachear assets estáticos
// ─────────────────────────────────────────────────────
self.addEventListener('install', event => {
    event.waitUntil(
        caches.open(CACHE_NAME)
            .then(cache => {
                console.log('[SW] Caching static assets');
                return cache.addAll(STATIC_ASSETS).catch(err => {
                    console.log('[SW] Cache.addAll error:', err);
                    // Continuar incluso si falla alguno
                });
            })
            .then(() => self.skipWaiting())
    );
});

// ─────────────────────────────────────────────────────
// 2. ACTIVATE: Limpiar cachés viejas
// ─────────────────────────────────────────────────────
self.addEventListener('activate', event => {
    event.waitUntil(
        caches.keys()
            .then(cacheNames => {
                return Promise.all(
                    cacheNames.map(cacheName => {
                        if (cacheName !== CACHE_NAME) {
                            console.log('[SW] Deleting old cache:', cacheName);
                            return caches.delete(cacheName);
                        }
                    })
                );
            })
            .then(() => self.clients.claim())
    );
});

// ─────────────────────────────────────────────────────
// 3. FETCH: Network-First para dinámico, Cache-First para estático
// ─────────────────────────────────────────────────────
self.addEventListener('fetch', event => {
    const { request } = event;
    const url = new URL(request.url);

    // Ignorar requests no-HTTPS (para desarrollo local)
    if (!url.protocol.startsWith('http')) {
        return;
    }

    // A. Never cache API responses: they may contain private order data.
    if (url.hostname.endsWith('.supabase.co') ||
        url.hostname === 'supabase.co' ||
        url.hostname === 'ppls.me' ||
        url.hostname === 'wa.me') {
        return event.respondWith(fetch(request));
    }

    // ─────────────────────────────────────────────────────
    // B. CACHE-FIRST para assets estáticos (CSS, JS, imágenes)
    // ─────────────────────────────────────────────────────
    if (url.origin === self.location.origin && request.method === 'GET' && 
        (url.pathname.endsWith('.css') || 
         url.pathname.endsWith('.js') || 
         url.pathname.endsWith('.svg') ||
         url.pathname.endsWith('.png') ||
         url.pathname.endsWith('.jpg') ||
         url.pathname.endsWith('.woff2'))) {
        
        return event.respondWith(
            caches.match(request)
                .then(response => {
                    if (response) {
                        return response;
                    }
                    
                    return fetch(request)
                        .then(response => {
                            if (!response.ok && response.type !== 'opaque') {
                                throw new Error('Fetch failed');
                            }
                            
                            // Solo cachear respuestas OK explícitas y no parciales (206)
                            if (response.ok && response.status !== 206) {
                                const responseClone = response.clone();
                                const cache = caches.open(CACHE_NAME);
                                cache.then(c => c.put(request, responseClone));
                            }
                            
                            return response;
                        })
                        .catch((err) => {
                            // Si falla y es una navegación, mostramos offline
                            if (request.mode === 'navigate' || request.destination === 'document') {
                                return new Response(
                                    '<h1>Offline</h1><p>No hay conexión. Intenta de nuevo cuando tengas internet.</p>',
                                    { status: 503, statusText: 'Service Unavailable', headers: { 'Content-Type': 'text/html; charset=utf-8' } }
                                );
                            }
                            // Si no, devolvemos el error real para que el navegador lo maneje
                            throw err;
                        });
                })
        );
    }

    // C. Dynamic documents and all other requests are network-only.
    // This prevents order IDs, payment states and private URLs from entering Cache Storage.
    return event.respondWith(
        fetch(request).catch(async () => {
            if (request.mode === 'navigate' || request.destination === 'document') {
                // Only the public storefront shell is eligible for offline fallback.
                // Personalized gifts, admin screens, and order/tracking documents
                // remain network-only and are never substituted with cached HTML.
                const scopePath = new URL(self.registration.scope).pathname.replace(/\/?$/, '/');
                if (
                    url.origin === self.location.origin &&
                    (url.pathname === scopePath || url.pathname === `${scopePath}index.html`)
                ) {
                    const appShellUrl = new URL('./index.html', self.registration.scope).href;
                    const appShell = await caches.match(appShellUrl);
                    if (appShell) return appShell;
                }

                return new Response(
                    '<h1>Sin conexión</h1><p>Reconéctate para consultar tus pedidos.</p>',
                    { status: 503, statusText: 'Service Unavailable', headers: { 'Content-Type': 'text/html; charset=utf-8', 'Cache-Control': 'no-store' } }
                );
            }
            return new Response('', { status: 503, statusText: 'Service Unavailable', headers: { 'Cache-Control': 'no-store' } });
        })
    );
});
