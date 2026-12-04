/**
 * CorazónCódigo - Personalizador Universal v2.0 (Powered by CC_Core)
 * Este script actúa como puente entre el SDK central y las experiencias.
 */

(async function() {
    'use strict';

    // 1. Carga dinámica del SDK si no está presente
    async function ensureCore() {
        if (window.CC_Core) return window.CC_Core;
        
        return new Promise((resolve) => {
            const script = document.createElement('script');
            script.src = '../js/cc-core.js?v=3';
            script.onload = () => resolve(window.CC_Core);
            script.onerror = () => {
                console.error("CC_Core could not be loaded. Falling back to legacy mode.");
                resolve(null);
            };
            document.head.appendChild(script);
        });
    }

    function loadRequiredScript(src, isReady) {
        if (isReady()) return Promise.resolve(true);
        return new Promise((resolve) => {
            const script = document.createElement('script');
            script.src = src;
            script.onload = () => resolve(Boolean(isReady()));
            script.onerror = () => {
                console.warn('No se pudo cargar un recurso requerido:', src);
                resolve(false);
            };
            document.head.appendChild(script);
        });
    }

    async function ensureSupabaseEnvironment() {
        // Shared gift links are opened directly, outside the storefront page.
        // Load the same public configuration and SDK before initializing CC_Core.
        await loadRequiredScript('../js/env-config.js?v=1', () =>
            typeof window.getSupabaseConfig === 'function');
        await loadRequiredScript('https://cdn.jsdelivr.net/npm/@supabase/supabase-js@2', () =>
            Boolean(window.supabase && typeof window.supabase.createClient === 'function'));
    }

    await ensureSupabaseEnvironment();
    const Core = await ensureCore();

    async function ensureCampaignAnalytics() {
        if (window.CampaignAnalytics) return true;
        return new Promise((resolve) => {
            const script = document.createElement('script');
            script.src = '../js/campaign-analytics.js?v=1';
            script.onload = () => resolve(Boolean(window.CampaignAnalytics));
            script.onerror = () => resolve(false);
            document.head.appendChild(script);
        });
    }

    await ensureCampaignAnalytics();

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
        const giftToken = Core.getParams()?.giftToken;
        if (giftToken && data && !data.giftUnavailable) {
            window.CampaignAnalytics?.track('gift_opened', { once: true });
        }
        window.ccData = data;
        window.loveCodeData = data; // Doble compatibilidad

        if (data?.giftUnavailable) {
            Core.hideLoader();
            const notice = document.createElement('main');
            notice.setAttribute('role', 'alert');
            notice.style.cssText = 'min-height:100vh;display:flex;align-items:center;justify-content:center;padding:32px;background:#09060c;color:#fff;text-align:center;font-family:Inter,sans-serif;';
            const message = document.createElement('div');
            message.style.cssText = 'max-width:480px;padding:32px;border:1px solid rgba(255,255,255,.16);border-radius:18px;background:rgba(255,255,255,.05);';
            const heading = document.createElement('h1');
            heading.textContent = 'Este regalo no está disponible';
            const detail = document.createElement('p');
            detail.textContent = 'El enlace puede estar incompleto o el pedido todavía no ha sido activado. Pide a quien te lo compartió que revise el enlace.';
            detail.style.cssText = 'line-height:1.6;color:rgba(255,255,255,.75);';
            message.append(heading, detail);
            notice.appendChild(message);
            document.body.appendChild(notice);
            return;
        }

        // --- Mapeo de Datos a UI ---
        _applyTexts(data);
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
                els.forEach(el => {
                    el.textContent = val;
                    el.style.whiteSpace = 'pre-line';
                });
            });
        }

        // 2. Aplicar campos estándar (Fallback si no están en dynamic_texts)
        if (para && (!data.dynamic_texts || !data.dynamic_texts.para)) {
            const ids = ['loveText', 'cl1', 'phraseTop', 'mainTitle', 'targetName', 'msgLove'];
            ids.forEach(id => { const el = document.getElementById(id); if (el) el.innerText = para; });
            document.querySelectorAll('.personalizar-nombre, .target-name').forEach(el => {
                el.innerText = para;
            });
            // Solo sobreescribir .title si no se aplicó por dynamic_texts
            if (!data.dynamic_texts || !data.dynamic_texts.title) {
                document.querySelectorAll('.title').forEach(el => {
                    if (el.innerText.length < 50) el.innerText = para;
                });
            }
        }

        if (mensaje && (!data.dynamic_texts || !data.dynamic_texts.message)) {
            const frases = mensaje.split('\n').filter(f => f.trim() !== "");
            if (typeof window.pairs !== 'undefined' && frases.length > 0) {
                window.pairs = frases.map(f => ({ top: f, bot: "" }));
            }
            const msgEls = ['heartCaption', 'final-verse', 'intro-sub', 'phraseBot', 'heart-caption'];
            msgEls.forEach(id => { const el = document.getElementById(id); if (el) el.innerText = mensaje; });
            document.querySelectorAll('.personalizar-mensaje, .message, .poem-container p, .dedicatoria').forEach(el => {
                el.innerText = mensaje;
            });
        }

        if (fecha) {
            if (typeof window.updateChronometerDate === 'function') {
                window.updateChronometerDate(fecha);
            }
            document.querySelectorAll('.fecha-aniversario, .date-display').forEach(el => {
                el.innerText = fecha;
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

        const safePhotos = photos.map(safeHttpsUrl).filter(Boolean);
        if (safePhotos.length === 0) return;

        const imgSelectors = ['.user-photo', '.couple-photo', '.dynamic-img', '.photo-slot', 'img[src*="thumb.png"]', 'img[src*="foto.jpg"]'];
        const imgElements = document.querySelectorAll(imgSelectors.join(', '));

        imgElements.forEach((img, idx) => {
            const url = safePhotos[idx % safePhotos.length];
            img.src = url;
            img.referrerPolicy = 'no-referrer';
        });

        const bgSelectors = ['.user-photo-bg', '.photo-bg', '.dynamic-bg'];
        document.querySelectorAll(bgSelectors.join(', ')).forEach((el, idx) => {
            const url = safePhotos[idx % safePhotos.length];
            el.style.backgroundImage = `url("${url}")`;
            el.style.backgroundSize = 'cover';
        });
    }

    function _applyFloatingImage(data) {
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
        if (e.data && e.data.type === 'UPDATE_PHOTO_PREVIEW' && e.data.payload) {
            const payload = e.data.payload;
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
