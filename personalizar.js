/**
 * CorazónCódigo - Personalizador Universal v2.0 (Powered by CC_Core)
 * Este script actúa como puente entre el SDK central y las experiencias.
 */

(async function() {
    'use strict';

    // 1. Carga de dependencias de entrega en las 30 experiencias.
    // Las páginas de regalo son estáticas y no incluyen por sí solas env-config ni supabase-js.
    function loadDependency(src) {
        return new Promise(resolve => {
            const script = document.createElement('script');
            script.src = src;
            script.onload = () => resolve(true);
            script.onerror = () => {
                console.warn('[LoveCod] No se pudo cargar la dependencia:', src);
                resolve(false);
            };
            document.head.appendChild(script);
        });
    }

    async function ensureCore() {
        if (!window.getSupabaseConfig) {
            await loadDependency('../js/env-config.js?v=2');
        }
        if (!window.supabase?.createClient && !window.db) {
            await loadDependency('https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2');
        }
        if (window.CC_Core) return window.CC_Core;

        await loadDependency('../js/cc-core.js?v=5');
        if (!window.CC_Core) {
            console.error('CC_Core could not be loaded. Falling back to the static experience.');
            return null;
        }
        return window.CC_Core;
    }

    const Core = await ensureCore();

    function safeHttpsUrl(value) {
        if (typeof value !== 'string' || !value.trim()) return '';
        try {
            const parsed = new URL(value.trim(), window.location.href);
            return parsed.protocol === 'https:' ? parsed.href : '';
        } catch {
            return '';
        }
    }

    function safeNumber(value, fallback, min, max) {
        const parsed = Number.parseFloat(value);
        if (!Number.isFinite(parsed)) return fallback;
        return Math.max(min, Math.min(max, parsed));
    }

    // 2. Lógica de Personalización
    async function applyPersonalization() {
        if (!Core) return;

        // Cargar datos
        const data = await Core.loadData();
        window.ccData = data;
        window.loveCodeData = data; // Doble compatibilidad
        window.dispatchEvent(new CustomEvent('lovecod:personalization-ready', { detail: data }));

        if (data?.giftUnavailable) {
            Core.hideLoader();
            const states = {
                pending: ['Tu regalo está en preparación', 'El pedido fue creado y todavía está pendiente de aprobación. Vuelve a abrir este enlace cuando se confirme el pago.'],
                pending_review: ['Estamos revisando el comprobante', 'El comprobante fue enviado y el pedido está en revisión. El regalo se activará aquí mismo cuando se apruebe.'],
                expired: ['Este enlace ha vencido', 'El plazo para enviar el comprobante terminó o el tiempo de disponibilidad del regalo concluyó.'],
                rejected: ['El pedido no fue aprobado', 'Este regalo no se encuentra activo. La persona que realizó el pedido puede comunicarse con soporte.'],
                cancelled: ['Este pedido fue cancelado', 'El enlace ya no está disponible.'],
                unavailable: ['Este regalo no está disponible', 'El enlace puede estar incompleto o el pedido todavía no ha sido activado.']
            };
            const [title, copy] = states[data.deliveryStatus] || states.unavailable;
            const notice = document.createElement('main');
            notice.setAttribute('role', 'alert');
            notice.style.cssText = 'min-height:100vh;display:flex;align-items:center;justify-content:center;padding:32px;background:#09060c;color:#fff;text-align:center;font-family:Inter,sans-serif;';
            const message = document.createElement('div');
            message.style.cssText = 'max-width:480px;padding:32px;border:1px solid rgba(255,255,255,.16);border-radius:18px;background:rgba(255,255,255,.05);';
            const heading = document.createElement('h1');
            heading.textContent = title;
            const detail = document.createElement('p');
            detail.textContent = copy;
            detail.style.cssText = 'line-height:1.6;color:rgba(255,255,255,.75);';
            message.append(heading, detail);
            notice.appendChild(message);
            document.body.appendChild(notice);
            return;
        }

        if (data?.giftPreview) {
            const banner = document.createElement('div');
            banner.setAttribute('role', 'status');
            banner.textContent = 'VISTA PREVIA PRIVADA · Este enlace es solo para ti. No lo compartas como entrega final.';
            banner.style.cssText = 'position:fixed;top:0;left:0;right:0;z-index:999997;padding:9px 14px;background:#312044;color:#f3e8ff;text-align:center;font:600 12px/1.4 Inter,sans-serif;letter-spacing:.3px;';
            document.body.appendChild(banner);
        }

        // --- Mapeo de Datos a UI ---
        _applyTexts(data);

        // Asegurar que el nombre del destinatario sea visible en las 30 experiencias,
        // incluso cuando la plantilla tenga un título personalizado propio.
        const recipientName = String(data?.target_name || data?.para || '').trim();
        if (
            recipientName &&
            !['N/A', 'NA', '—', '-'].includes(recipientName.toUpperCase()) &&
            !document.body.innerText.includes(recipientName)
        ) {
            const recipientBadge = document.createElement('div');
            recipientBadge.id = 'loveCodRecipientBadge';
            recipientBadge.textContent = 'Para ' + recipientName;
            recipientBadge.setAttribute('aria-label', 'Regalo preparado para ' + recipientName);
            recipientBadge.style.cssText = 'position:fixed;top:calc(env(safe-area-inset-top, 0px) + 12px);right:12px;z-index:999996;max-width:min(72vw,260px);overflow:hidden;text-overflow:ellipsis;white-space:nowrap;padding:8px 12px;border:1px solid rgba(255,255,255,.22);border-radius:999px;background:rgba(16,18,28,.62);backdrop-filter:blur(12px);-webkit-backdrop-filter:blur(12px);color:rgba(255,255,255,.92);font:600 11px/1.2 Inter,system-ui,sans-serif;letter-spacing:.04em;box-shadow:0 6px 24px rgba(0,0,0,.18);pointer-events:none;';
            document.body.appendChild(recipientBadge);
        }

        _applyMultimedia(data);
        _applyPhotos(data);
        _applyFloatingImage(data);

        // --- Finalizar Carga ---
        Core.hideLoader();
        Core.showStartOverlay(() => {
            if (window.ccAudio) window.ccAudio.play();
            // Disparar evento de inicio para la plantilla
            document.dispatchEvent(new CustomEvent('cc:started', { detail: data }));
        });
    }

    function _applyTexts(data) {
        const para = data.target_name || data.para;
        const mensaje = data.custom_message || data.mensaje;
        const fecha = data.custom_date || data.fecha;

        // 1. Aplicar todos los campos de dynamic_texts (Prioridad Máxima - Mapeo Universal)
        if (data.dynamic_texts) {
            Object.keys(data.dynamic_texts).forEach(key => {
                if (key.startsWith('__selector__')) return;
                const rawValue = data.dynamic_texts[key];
                if (rawValue === null || rawValue === undefined || rawValue === '') return;
                if (!/^[a-zA-Z0-9_-]{1,80}$/.test(key)) return;
                const val = String(rawValue);

                // Insertar contenido del cliente como texto, nunca como HTML.
                // Los saltos de línea se conservan mediante white-space: pre-line.
                const els = [];
                const byId = document.getElementById(key);
                if (byId) els.push(byId);
                els.push(...Array.from(document.getElementsByClassName(key)));

                // The catalog stores a selector for fields whose DOM id/class
                // differs from the editor field id (for example
                // "caja-pregunta-h2" -> "#caja-pregunta h2"). Apply only the
                // narrow selector forms used by the trusted catalog; never
                // allow broad selectors such as body, *, or arbitrary lists.
                const selectorKey = `__selector__${key}`;
                const selector = data.dynamic_texts[selectorKey];
                if (
                    typeof selector === 'string' &&
                    selector.length <= 160 &&
                    /^(?:#[A-Za-z][A-Za-z0-9_-]*|\.[A-Za-z][A-Za-z0-9_-]*)(?:\s+[a-z][a-z0-9-]*)?(?:\s*,\s*(?:#[A-Za-z][A-Za-z0-9_-]*|\.[A-Za-z][A-Za-z0-9_-]*)(?:\s+[a-z][a-z0-9-]*)?)*$/.test(selector)
                ) {
                    try {
                        els.push(...Array.from(document.querySelectorAll(selector)));
                    } catch {
                        // Ignore invalid catalog selector metadata safely.
                    }
                }

                [...new Set(els)].forEach(el => {
                    el.textContent = val;
                    el.style.whiteSpace = 'pre-line';
                    el.dataset.lovecodCustomText = 'true';
                });
            });
        }

        // 2. Aplicar el nombre solo en espacios que no hayan recibido texto personalizado.
        if (para) {
            const ids = ['loveText', 'cl1', 'phraseTop', 'mainTitle', 'targetName', 'msgLove'];
            ids.forEach(id => {
                const el = document.getElementById(id);
                if (el && el.dataset.lovecodCustomText !== 'true') el.innerText = para;
            });
            document.querySelectorAll('.personalizar-nombre, .target-name').forEach(el => {
                if (el.dataset.lovecodCustomText !== 'true') el.innerText = para;
            });
            document.querySelectorAll('.title').forEach(el => {
                if (el.dataset.lovecodCustomText !== 'true' && el.innerText.length < 50) el.innerText = para;
            });
        }

        if (mensaje && (!data.dynamic_texts || !data.dynamic_texts.message)) {
            const frases = mensaje.split('\n').filter(f => f.trim() !== "");
            const hasCustomPhrases = Boolean(data.dynamic_texts?.phraseTop || data.dynamic_texts?.phraseBot);
            if (typeof window.pairs !== 'undefined' && frases.length > 0 && !hasCustomPhrases) {
                window.pairs = frases.map(f => ({ top: f, bot: "" }));
            }
            const msgEls = ['heartCaption', 'final-verse', 'intro-sub', 'phraseBot', 'heart-caption'];
            msgEls.forEach(id => {
                const el = document.getElementById(id);
                if (el && el.dataset.lovecodCustomText !== 'true') {
                    el.innerText = mensaje;
                    el.dataset.lovecodCustomText = 'true';
                }
            });
            document.querySelectorAll('.personalizar-mensaje, .message, .poem-container p, .dedicatoria').forEach(el => {
                if (el.dataset.lovecodCustomText !== 'true') {
                    el.innerText = mensaje;
                    el.dataset.lovecodCustomText = 'true';
                }
            });
        }

        if (fecha) {
            if (typeof window.updateChronometerDate === 'function') {
                window.updateChronometerDate(fecha);
            }
            document.querySelectorAll('.fecha-aniversario, .date-display').forEach(el => {
                if (el.dataset.lovecodCustomText !== 'true') {
                    el.innerText = fecha;
                    el.dataset.lovecodCustomText = 'true';
                }
            });
        }

        // Parámetros dinámicos txt_ desde URL (prioridad máxima para pruebas rápidas)
        const params = Core.getParams();
        Object.keys(params).forEach(key => {
            if (!key.startsWith('txt_')) return;

            const targetId = key.slice(4);
            if (!/^[a-zA-Z0-9_-]{1,80}$/.test(targetId)) return;

            // URL parameter names are untrusted: avoid selector parsing.
            const byId = document.getElementById(targetId);
            if (byId) {
                byId.textContent = params[key];
                return;
            }

            const classMatches = document.getElementsByClassName(targetId);
            Array.from(classMatches).forEach(el => {
                el.textContent = params[key];
            });
        });
    }

    function _applyMultimedia(data) {
        const musicUrl = data.music_url || data.musica;
        if (!musicUrl) return;

        let resolvedUrl = safeHttpsUrl(String(musicUrl));
        if (!resolvedUrl && !/^[a-z0-9 _.-]+$/i.test(String(musicUrl))) return;

        if (!resolvedUrl) {
            const base = window.CC_ENV?.SUPABASE_URL;
            if (!base) return;
            const fileName = String(musicUrl).replace(/^(\.\.\/|\.\/)+/, '');
            resolvedUrl = safeHttpsUrl(`${base}/storage/v1/object/public/music_library/${fileName.split('/').map(encodeURIComponent).join('/')}`);
        }
        if (!resolvedUrl) return;

        const start = safeNumber(data.music_start ?? data.mStart, 0, 0, 3600);
        const duration = safeNumber(data.music_duration ?? data.mDur, 30, 1, 600);
        window.ccAudio = Core.setupAudio(resolvedUrl, start, duration);
    }

    function _applyPhotos(data) {
        const photos = Array.isArray(data.photo_urls) ? data.photo_urls :
            (Array.isArray(data.fotos) ? data.fotos : []);
        if (photos.length === 0) return;

        // Mantener la posición de cada fotografía de Ventana al Cielo.
        if (window.location.pathname.split('/').includes('ventana')) {
            const slots = [
                document.querySelector('.photo-left .photo-img'),
                document.querySelector('.photo-right .photo-img'),
                document.querySelector('.photo-center .photo-img')
            ];
            slots.forEach((element, index) => {
                const url = safeHttpsUrl(photos[index]);
                if (element && url) {
                    element.style.backgroundImage = 'url("' + url + '")';
                    element.style.backgroundSize = 'cover';
                    element.style.backgroundPosition = 'center';
                }
            });
            return;
        }

        const safePhotos = photos.map(safeHttpsUrl).filter(Boolean);
        if (safePhotos.length === 0) return;

        const imgSelectors = ['.user-photo', '.couple-photo', '.dynamic-img', '.photo-slot', 'img[src*="thumb.png"]', 'img[src*="foto.jpg"]'];
        const imgElements = document.querySelectorAll(imgSelectors.join(', '));

        imgElements.forEach((img, idx) => {
            const url = safePhotos[idx % safePhotos.length];
            img.src = url;
            img.referrerPolicy = 'no-referrer';
        });

        const bgSelectors = ['.user-photo-bg', '.photo-bg', '.dynamic-bg', '.photo-img'];
        document.querySelectorAll(bgSelectors.join(', ')).forEach((el, idx) => {
            const url = safePhotos[idx % safePhotos.length];
            el.style.backgroundImage = `url("${url}")`;
            el.style.backgroundSize = 'cover';
        });
    }

    function _applyFloatingImage(data) {
        // If the template has its own photo frames, keep the uploaded photo in
        // those designed slots instead of adding a second floating duplicate.
        if (
            Array.isArray(data.photo_urls) &&
            data.photo_urls.length > 0 &&
            document.querySelector('.photo-img, .couple-photo')
        ) return;

        const params = Core.getParams();
        const rawUrl = params.flImg || (data.dynamic_texts && data.dynamic_texts.flImg);
        const flImgUrl = safeHttpsUrl(rawUrl);
        if (!flImgUrl) return;

        const x = safeNumber(params.flX ?? data.dynamic_texts?.flX, 50, 0, 100);
        const y = safeNumber(params.flY ?? data.dynamic_texts?.flY, 50, 0, 100);
        const size = safeNumber(params.flS ?? data.dynamic_texts?.flS, 40, 10, 100);
        const delay = safeNumber(params.flT ?? data.dynamic_texts?.flT, 0, 0, 60);

        const flImgNode = document.createElement('img');
        flImgNode.src = flImgUrl;
        flImgNode.referrerPolicy = 'no-referrer';
        flImgNode.className = 'cc-floating-image';
        flImgNode.style.position = 'fixed';
        flImgNode.style.zIndex = '999999';
        flImgNode.style.objectFit = 'contain';
        flImgNode.style.borderRadius = '15px';
        flImgNode.style.boxShadow = '0 10px 40px rgba(0,0,0,0.8)';
        flImgNode.style.border = '2px solid rgba(255,255,255,0.2)';
        flImgNode.style.left = `${x}%`;
        flImgNode.style.top = `${y}%`;
        flImgNode.style.width = `${size}vmin`;
        flImgNode.style.height = `${size}vmin`;
        flImgNode.style.transform = 'translate(-50%, -50%)';
        flImgNode.style.opacity = '0';
        flImgNode.style.transition = 'opacity 1s ease';

        document.body.appendChild(flImgNode);
        setTimeout(() => flImgNode.style.opacity = '1', delay * 1000);

        document.querySelectorAll('.poem-container, .dynamic-text, .dedicatoria').forEach(el => el.style.opacity = '0');
    }

    // --- Ejecución ---
    if (document.readyState === 'loading') {
        document.addEventListener('DOMContentLoaded', applyPersonalization);
    } else {
        applyPersonalization();
    }

    // --- Soporte para Editor en Vivo (postMessage) ---
    window.addEventListener("message", (e) => {
        if (e.origin !== window.location.origin || e.source !== window.parent) return;
        if (e.data && (e.data.type === 'UPDATE_PHOTO_PREVIEW' || e.data.type === 'UPDATE_WINDOW_PHOTOS_PREVIEW')) {
            const payload = e.data.payload || {};
            if (e.data.type === 'UPDATE_WINDOW_PHOTOS_PREVIEW' && Array.isArray(e.data.photos)) {
                if (!window.location.pathname.split('/').includes('ventana')) return;
                const slots = [
                    document.querySelector('.photo-left .photo-img'),
                    document.querySelector('.photo-right .photo-img'),
                    document.querySelector('.photo-center .photo-img')
                ];
                slots.forEach((element, index) => {
                    if (!element) return;
                    const raw = e.data.photos[index];
                    const valid = typeof raw === 'string' && (raw.startsWith('blob:') || Boolean(safeHttpsUrl(raw)));
                    if (valid) {
                        element.style.backgroundImage = 'url("' + raw.replace(/["\\\\]/g, '') + '")';
                        element.style.backgroundSize = 'cover';
                        element.style.backgroundPosition = 'center';
                    } else {
                        const fallback = element.dataset.defaultBackground;
                        element.style.backgroundImage = fallback ? 'url("' + fallback + '")' : '';
                    }
                });
                return;
            }
            const flImgNode = document.querySelector('.cc-floating-image');
            if (!flImgNode) return;

            if (payload.flX !== undefined) flImgNode.style.left = `${safeNumber(payload.flX, 50, 0, 100)}%`;
            if (payload.flY !== undefined) flImgNode.style.top = `${safeNumber(payload.flY, 50, 0, 100)}%`;
            if (payload.flS !== undefined) {
                const size = safeNumber(payload.flS, 40, 10, 100);
                flImgNode.style.width = `${size}vmin`;
                flImgNode.style.height = `${size}vmin`;
            }

            if (payload.flT !== undefined) {
                flImgNode.style.opacity = '1';
                document.dispatchEvent(new CustomEvent('cc:previewScrub', {
                    detail: safeNumber(payload.flT, 0, 0, 60)
                }));
            }
        }
    });

})();

// CI validates the asynchronous personalization-ready event.
