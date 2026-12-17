/**
 * CorazónCódigo Core SDK v1.0
 * Centraliza la lógica de personalización, multimedia y telemetría.
 * Diseñado para ser ligero, robusto y escalable.
 */

window.CC_Core = (function() {
    'use strict';

    const VERSION = '1.0.0';
    
    // Credenciales desde env-config.js
    // Configuración base de Supabase (usamos las credenciales centralizadas)
    const getSupabaseConfig = window.getSupabaseConfig || (window.parent && window.parent.getSupabaseConfig) || (() => ({url: '', key: ''}));
    const SB_CONFIG = getSupabaseConfig();

    let db = null;
    let audioInstance = null;
    let config = {
        loaderId: 'cc-loader',
        startOverlayId: 'cc-start-overlay'
    };

    // --- Inicialización ---
    function init() {
        console.log(`%c❤ CC_Core v${VERSION} Initialized`, 'color:#ff2d75; font-weight:bold;');
        _initSupabase();
        _injectStyles();
    }

    function _initSupabase() {
        // Intentar varias formas de encontrar el cliente de Supabase
        const lib = window.supabase || window.supabasejs;
        if (lib && SB_CONFIG.url && SB_CONFIG.key) {
            db = lib.createClient(SB_CONFIG.url, SB_CONFIG.key);
            console.log("CC_Core: Supabase initialized from env-config");
        } else if (window.db) {
            db = window.db;
            console.log("CC_Core: Using global window.db");
        } else {
            console.warn("CC_Core: Supabase library not found yet");
        }
    }

    function _injectStyles() {
        if (document.getElementById('cc-core-styles')) return;
        const css = `
            .cc-loader { position:fixed; inset:0; background:#050005; z-index:999999; display:flex; flex-direction:column; justify-content:center; align-items:center; transition: opacity 0.8s ease; }
            .cc-loader-spinner { width:40px; height:40px; border:3px solid rgba(255,255,255,0.1); border-top:3px solid #ff2d75; border-radius:50%; animation: cc-spin 1s linear infinite; }
            .cc-start-overlay { position:fixed; inset:0; background:rgba(5,0,5,0.9); z-index:999998; display:none; justify-content:center; align-items:center; flex-direction:column; cursor:pointer; backdrop-filter: blur(8px); }
            .cc-start-btn { background: linear-gradient(45deg, #ff2d75, #ff4b8b); color:white; border:none; padding:18px 35px; font-size:1.1rem; border-radius:30px; font-weight:bold; box-shadow: 0 10px 30px rgba(255,45,117,0.4); animation: cc-pulse 2s infinite; }
            @keyframes cc-spin { to { transform: rotate(360deg); } }
            @keyframes cc-pulse { 0%, 100% { transform: scale(1); } 50% { transform: scale(1.05); } }
        `;
        const style = document.createElement('style');
        style.id = 'cc-core-styles';
        style.innerHTML = css;
        document.head.appendChild(style);
    }

    // --- Utilidades de URL ---
    function getParams() {
        const urlParams = new URLSearchParams(window.location.search);
        const params = {};
        for (const [key, value] of urlParams) {
            params[key] = value;
        }
        return params;
    }

    // --- Gestión de Datos ---
    async function loadData() {
        const params = getParams();
        const giftToken = String(params.giftToken || '').trim().toLowerCase();
        const giftCode = String(params.gift || '').trim().toUpperCase();
        const previewToken = String(params.preview || '').trim().toLowerCase();
        const paraName = params.para;

        // Public short codes only reveal approved gifts. A separate private
        // preview token is issued to the buyer through the private order tracker.
        if (giftToken || giftCode || previewToken) {
            const uuidPattern = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
            const validAccess = (giftToken && uuidPattern.test(giftToken)) ||
                (previewToken && uuidPattern.test(previewToken)) ||
                (giftCode && /^[A-Z0-9]{12}$/.test(giftCode));
            if (!validAccess || !db) {
                console.warn('CC_Core: Invalid or unavailable gift access token.');
                return { giftUnavailable: true, deliveryStatus: 'unavailable' };
            }

            try {
                const body = previewToken ? { preview_token: previewToken } :
                    giftCode ? { gift_code: giftCode } : { gift_token: giftToken };
                const { data, error } = await db.functions.invoke('get-gift-content', { body });
                if (error) throw error;
                if (data && typeof data === 'object' && !data.error) {
                    return { ...data, giftPreview: Boolean(previewToken) };
                }
                return { giftUnavailable: true, deliveryStatus: 'unavailable' };
            } catch (error) {
                console.error('CC_Core: Unable to load shared gift:', error);
                return { giftUnavailable: true, deliveryStatus: 'unavailable' };
            }
        }

        // Legacy orderId and ?para=name lookups are intentionally disabled:
        // they are not authorization credentials and could expose order data.
        // URL parameters remain supported for safe static previews.
        const previewParams = { ...params };
        delete previewParams.orderId;
        delete previewParams.id;
        delete previewParams.giftToken;
        delete previewParams.gift;
        delete previewParams.preview;
        if (paraName) previewParams.para = paraName;
        return previewParams;
    }

    // --- Multimedia ---
    function setupAudio(url, start = 0, duration = 30) {
        if (!url) return null;
        if (audioInstance) {
            audioInstance.pause();
            audioInstance.removeAttribute('src');
            audioInstance.load();
        }

        const requestedStart = Math.max(0, Number.parseFloat(start) || 0);
        const requestedDuration = Math.max(1, Math.min(600, Number.parseFloat(duration) || 30));
        audioInstance = new Audio();
        audioInstance.preload = 'auto';
        audioInstance.loop = false;
        audioInstance.src = url;

        let segmentStart = requestedStart;
        let segmentEnd = requestedStart + requestedDuration;
        let stopped = false;

        const syncSegment = () => {
            if (!Number.isFinite(audioInstance.duration) || audioInstance.duration <= 0) return;
            segmentStart = Math.min(requestedStart, Math.max(0, audioInstance.duration - 0.05));
            segmentEnd = Math.min(audioInstance.duration, segmentStart + requestedDuration);
            if (audioInstance.currentTime < segmentStart || audioInstance.currentTime > segmentEnd) {
                audioInstance.currentTime = segmentStart;
            }
        };

        audioInstance.addEventListener('loadedmetadata', syncSegment);
        audioInstance.addEventListener('timeupdate', () => {
            if (stopped || audioInstance.paused || !Number.isFinite(audioInstance.duration)) return;
            if (audioInstance.currentTime >= segmentEnd - 0.08) {
                audioInstance.currentTime = segmentStart;
            }
        });

        const playWithConstraint = async () => {
            stopped = false;
            syncSegment();
            try {
                if (audioInstance.currentTime < segmentStart || audioInstance.currentTime >= segmentEnd - 0.08) {
                    audioInstance.currentTime = segmentStart;
                }
                await audioInstance.play();
            } catch (error) {
                console.warn('CC_Core: Audio playback requires a user interaction or a reachable audio URL.', error);
            }
        };

        const stop = () => {
            stopped = true;
            audioInstance.pause();
        };

        return {
            instance: audioInstance,
            play: playWithConstraint,
            pause: () => audioInstance.pause(),
            stop,
            getSegment: () => ({
                start: segmentStart,
                duration: Math.max(0, segmentEnd - segmentStart),
                end: segmentEnd
            })
        };
    }

    // --- UI Helpers ---
    function hideLoader() {
        const loader = document.getElementById(config.loaderId);
        if (loader) {
            loader.style.opacity = '0';
            setTimeout(() => loader.style.display = 'none', 800);
        }
    }

    function showStartOverlay(onStart) {
        const overlay = document.getElementById(config.startOverlayId);
        if (overlay) {
            overlay.style.display = 'flex';
            overlay.onclick = () => {
                overlay.style.opacity = '0';
                setTimeout(() => overlay.style.display = 'none', 600);
                if (onStart) onStart();
            };
        }
    }

    // --- API Pública ---
    return {
        init,
        getParams,
        loadData,
        setupAudio,
        hideLoader,
        showStartOverlay,
        db: () => db
    };

})();

// Auto-init
CC_Core.init();
