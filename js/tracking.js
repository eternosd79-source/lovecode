// ============================================================
// CORAZÓNCÓDIGO — TRACKING DE PEDIDOS (Mis Pedidos)
// El cliente ingresa su ID de orden para ver el estado
// y recibir el link de su regalo o el botón de descarga ZIP.
// ============================================================

const btnTrackOrder    = document.getElementById('btnTrackOrder');
const inpOrderId       = document.getElementById('inpOrderId');
const orderStatusResult = document.getElementById('orderStatusResult');
const CONFIG = window.getConfig ? window.getConfig() : { whatsappNumber: '593990480389' };

function escapeHtml(value) {
    return String(value ?? '')
        .replace(/&/g, '&amp;')
        .replace(/</g, '&lt;')
        .replace(/>/g, '&gt;')
        .replace(/"/g, '&quot;')
        .replace(/'/g, '&#39;');
}

function sanitizeUrl(value) {
    if (typeof value !== 'string') return '';
    const trimmed = value.trim();
    if (/^https:\/\//i.test(trimmed)) return trimmed;
    return '';
}

function openQRModal(linkStr) {
    let qrOverlay = document.getElementById('qrOverlay');
    if (!qrOverlay) {
        qrOverlay = document.createElement('div');
        qrOverlay.id = 'qrOverlay';
        qrOverlay.style.cssText = 'position:fixed; top:0; left:0; width:100%; height:100%; background:rgba(0,0,0,0.8); z-index:99999; display:flex; justify-content:center; align-items:center; opacity:0; pointer-events:none; transition: opacity 0.3s ease;';
        qrOverlay.innerHTML = `
            <div style="background:var(--bg-card); padding:40px; border-radius:15px; border:1px solid rgba(255,255,255,0.1); text-align:center; position:relative; max-width:400px; width:90%;">
                <button onclick="document.getElementById('qrOverlay').style.opacity='0'; setTimeout(()=>document.getElementById('qrOverlay').style.pointerEvents='none',300)" style="position:absolute; top:10px; right:15px; background:transparent; border:none; color:white; font-size:1.2rem; cursor:pointer;"><i class="fa-solid fa-xmark"></i></button>
                <h3 class="neon-cyan" style="margin-top:0;">Código QR</h3>
                <p style="font-size:0.9rem; color:var(--color-dim); margin-bottom:20px;">Escanea este código con tu celular para ver el regalo.</p>
                <div id="trackingQRBox" style="background:white; padding:20px; border-radius:12px; display:inline-block; margin-bottom: 20px;"></div>
                <button class="btn-primary" onclick="downloadPaidQR()" style="width: 100%;"><i class="fa-solid fa-download"></i> Descargar QR</button>
            </div>
        `;
        document.body.appendChild(qrOverlay);

        window.downloadPaidQR = function() {
            const container = document.getElementById('trackingQRBox');
            if (!container) return;
            const canvas = container.querySelector('canvas');
            let rawCanvas = canvas;
            if (!rawCanvas) {
                const img = container.querySelector('img');
                if (!img) return;
                rawCanvas = document.createElement('canvas');
                rawCanvas.width = img.width || 200;
                rawCanvas.height = img.height || 200;
                rawCanvas.getContext('2d').drawImage(img, 0, 0);
            }
            if (typeof generateAndDownloadBeautifulQR === 'function') {
                const orderTitle = document.querySelector('.card-title')?.innerText || 'Regalo Experiencia';
                generateAndDownloadBeautifulQR(rawCanvas, orderTitle, '', true);
            } else {
                const link = document.createElement('a');
                link.href = rawCanvas.toDataURL('image/png');
                link.download = 'LoveCode-QR.png';
                document.body.appendChild(link);
                link.click();
                document.body.removeChild(link);
            }
        };
    }
    document.getElementById('trackingQRBox').innerHTML = '';
    new QRCode(document.getElementById('trackingQRBox'), { text: linkStr, width: 200, height: 200, colorDark: "#000000", colorLight: "#ffffff" });
    qrOverlay.style.pointerEvents = 'auto';
    qrOverlay.style.opacity = '1';
}

if (btnTrackOrder) {
    btnTrackOrder.addEventListener('click', async () => {
        const trackingToken = (inpOrderId?.value || '').trim().toLowerCase();
        const validToken = /^[0-9a-f]{8}-[0-9a-f]{4}-[1-8][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

        if (!validToken.test(trackingToken)) {
            alert('Ingresa el código privado completo que recibiste al crear tu pedido.');
            return;
        }
        if (!window.db) {
            alert('No hay conexión con el servicio de pedidos. Inténtalo nuevamente.');
            return;
        }

        btnTrackOrder.disabled = true;
        const originalButtonText = btnTrackOrder.innerHTML;
        btnTrackOrder.textContent = 'Consultando…';

        try {
            const { data, error } = await window.db.rpc('search_order_by_id', {
                p_tracking_token: trackingToken
            });
            if (error) throw error;

            const order = Array.isArray(data) ? data[0] : null;
            if (order && orderStatusResult) {
                orderStatusResult.style.display = 'block';
                orderStatusResult.scrollIntoView({ behavior: 'smooth' });
                renderOrderStatus(order, trackingToken);
            } else if (orderStatusResult) {
                orderStatusResult.style.display = 'block';
                orderStatusResult.innerHTML = `
                    <div class="status-card error">
                        <i class="fa-solid fa-circle-exclamation"></i>
                        <h4>No encontramos ese pedido</h4>
                        <p>Revisa el código privado o contacta a soporte por WhatsApp.</p>
                        <a href="https://wa.me/${CONFIG.whatsappNumber}?text=${encodeURIComponent('Hola CorazónCódigo. Necesito ayuda para ubicar mi pedido.')}"
                           target="_blank" rel="noopener noreferrer" class="btn-whatsapp"
                           style="display:inline-flex;margin-top:15px;text-decoration:none;">
                           <i class="fa-brands fa-whatsapp"></i> Contactar Soporte
                        </a>
                    </div>`;
            }
        } catch (error) {
            console.error('[Tracking] No se pudo consultar el pedido:', error);
            if (orderStatusResult) {
                orderStatusResult.style.display = 'block';
                orderStatusResult.textContent = 'No fue posible consultar el pedido. Inténtalo más tarde.';
            }
        } finally {
            btnTrackOrder.disabled = false;
            btnTrackOrder.innerHTML = originalButtonText;
        }
    });
}

// ──────────────────────────────────────────────────────────────
// BANNER: Tiempo restante del plan (visible al usuario)
// ──────────────────────────────────────────────────────────────
function buildExpirationBanner(order) {
    if (order.status === 'expired') {
        const waRenewal = `https://wa.me/${CONFIG.whatsappNumber}?text=${encodeURIComponent(
            `Hola CorazónCódigo! Mi plan expiró (ID: ${order.id.substring(0,8).toUpperCase()}). ¿Cómo puedo renovarlo?`
        )}`;
        return `
            <div style="background:rgba(239,68,68,0.1);border:1px solid rgba(239,68,68,0.3);border-radius:10px;padding:14px 16px;margin-bottom:16px;">
                <p style="color:#ef4444;font-weight:700;margin:0 0 8px;"><i class="fa-solid fa-hourglass-end"></i> Tu plan ha expirado</p>
                <p style="color:var(--color-dim);font-size:0.82rem;margin:0 0 12px;">El período de acceso de tu regalo ya venció. Contáctanos para renovarlo.</p>
                <a href="${waRenewal}" target="_blank" class="btn-whatsapp" style="display:inline-flex;text-decoration:none;padding:8px 16px;font-size:0.85rem;">
                    <i class="fa-brands fa-whatsapp"></i> Renovar mi Plan
                </a>
            </div>`;
    }

    if (!order.expires_at || order.status !== 'paid') return '';

    const now    = new Date();
    const exp    = new Date(order.expires_at);
    const diffMs = exp - now;
    const diffH  = Math.floor(diffMs / 3_600_000);
    const diffD  = Math.floor(diffH / 24);

    const planHours = (function(p) {
        if (!p) return 336;
        const pLower = p.toLowerCase();
        if (pLower.includes('$0') || /demo|gratis/i.test(pLower)) return 24;
        if (pLower.includes('$4.50') || /ultra|premium/i.test(pLower)) return 4320;
        if (pLower.includes('$3') || /fotograf|personalizado/i.test(pLower)) return 1800;
        if (pLower.includes('$2.50') || /hub|suscripc/i.test(pLower)) return 1800;
        if (pLower.includes('$1.50') || /b.?sico/i.test(pLower)) return 336;
        return 336;
    })(order.plan_name);

    const pct       = Math.max(0, Math.min(100, Math.round((diffH / planHours) * 100)));
    const barColor  = pct > 30 ? '#10b981' : pct > 10 ? '#f59e0b' : '#ef4444';
    const bannerBg  = pct > 30 ? 'rgba(16,185,129,0.07)' : pct > 10 ? 'rgba(245,158,11,0.07)' : 'rgba(239,68,68,0.08)';
    const bannerBdr = pct > 30 ? 'rgba(16,185,129,0.2)'  : pct > 10 ? 'rgba(245,158,11,0.25)' : 'rgba(239,68,68,0.3)';

    const timeLabel = diffMs <= 0  ? '⌛ Vencido (procesando...)' :
                      diffH < 1    ? '¡Menos de 1 hora restante!' :
                      diffH < 24   ? `${diffH} hora${diffH !== 1 ? 's' : ''} restantes` :
                                     `${diffD} día${diffD !== 1 ? 's' : ''} restantes`;

    const expDate = exp.toLocaleDateString('es-EC', { day:'numeric', month:'long', year:'numeric' });
    const expTime = exp.toLocaleTimeString('es-EC', { hour:'2-digit', minute:'2-digit' });

    return `
        <div style="background:${bannerBg};border:1px solid ${bannerBdr};border-radius:10px;padding:14px 16px;margin-bottom:16px;">
            <div style="display:flex;justify-content:space-between;align-items:center;margin-bottom:8px;flex-wrap:wrap;gap:6px;">
                <span style="color:${barColor};font-weight:700;font-size:0.9rem;">
                    <i class="fa-solid fa-clock"></i> ${timeLabel}
                </span>
                <span style="font-size:0.75rem;color:var(--color-dim);">Expira: ${expDate} a las ${expTime}</span>
            </div>
            <div style="height:6px;background:rgba(255,255,255,0.08);border-radius:6px;overflow:hidden;">
                <div style="height:100%;width:${pct}%;background:${barColor};border-radius:6px;transition:width 1s;"></div>
            </div>
            <p style="font-size:0.75rem;color:var(--color-dim);margin:6px 0 0;text-align:right;">${pct}% del plan activo</p>
        </div>`;
}

// ──────────────────────────────────────────────────────────────
// RENDER PRINCIPAL: Estado de la orden
// ──────────────────────────────────────────────────────────────
function renderOrderStatus(order, trackingToken = '') {
    const displayId = order.id.substring(0, 8).toUpperCase();
    const safeTemplateName = escapeHtml(order.template_name || order.template_id || 'N/A');
    const safePlanName = escapeHtml(order.plan_name || '');
    const safeTargetName = escapeHtml(order.target_name || 'N/A');

    let fullLink = '';
    const giftToken = String(order.gift_token || '').trim().toLowerCase();

    // Always build a share URL with the separate gift capability. Never put
    // the private tracking token or the order UUID into the public gift URL.
    if ((order.gift_code || giftToken) && typeof catalogData !== 'undefined') {
        const tpl = catalogData.find(c => c.name === order.template_name);
        if (tpl && tpl.path) {
            const baseUrl = window.SITE_BASE_URL ||
                window.location.origin + window.location.pathname.replace('index.html', '');
            const giftUrl = new URL(tpl.path.replace(/^\.\//, ''), baseUrl);
            if (order.gift_code) giftUrl.searchParams.set('gift', order.gift_code);
            else giftUrl.searchParams.set('giftToken', giftToken);
            const friendlyName = String(order.target_name || '').trim();
            if (friendlyName) giftUrl.searchParams.set('para', friendlyName);
            fullLink = giftUrl.href;
        }
    }
    const safeFullLink = sanitizeUrl(fullLink) || '';

    const waComprobante = `https://wa.me/${CONFIG.whatsappNumber}?text=${encodeURIComponent(
        `Hola LoveCod. Te envío el comprobante de pago de mi pedido #${displayId}. Código privado de seguimiento: ${trackingToken}. ¡Gracias!`
    )}`;

    const isPaid    = order.status === 'paid';
    const isDemo    = order.plan_name && order.plan_name.includes('$0');
    const isHub     = order.plan_name && order.plan_name.includes('$2.50');
    const isExpired = order.status === 'expired';

    let statusHTML = ``;

    if (order.status === 'pending') {
        const deadline = order.receipt_deadline
        ? new Date(order.receipt_deadline).toLocaleString('es-EC')
        : 'Sin vencimiento automático (pedido anterior)';
        statusHTML = `
            <div class="status-card pending">
                <div class="status-header"><span>Orden: <strong>#${displayId}</strong></span><span class="badge-status">⏳ Pendiente de pago</span></div>
                <div class="status-body">
                    <p><strong>Plantilla:</strong> ${safeTemplateName}</p><p><strong>Plan:</strong> ${safePlanName}</p><p><strong>Para:</strong> ${safeTargetName}</p>
                    <p class="status-msg">Tu pedido se mantiene reservado hasta ${escapeHtml(deadline)}. Al continuar, pasará a revisión. Adjunta el comprobante en WhatsApp antes de que venza el plazo.</p>
                    <button type="button" id="btnSubmitReceipt" class="btn-whatsapp" style="display:flex;width:100%;justify-content:center;margin-top:10px;border:0;cursor:pointer;"><i class="fa-brands fa-whatsapp"></i> Enviar comprobante por WhatsApp</button>
                </div>
            </div>`;
    } else if (order.status === 'pending_review') {
        statusHTML = `
            <div class="status-card pending">
                <div class="status-header"><span>Orden: <strong>#${displayId}</strong></span><span class="badge-status">🔎 En revisión</span></div>
                <div class="status-body"><p><strong>Plantilla:</strong> ${safeTemplateName}</p><p><strong>Plan:</strong> ${safePlanName}</p>
                <p class="status-msg">Tu aviso de comprobante quedó registrado. Adjunta la imagen del comprobante en WhatsApp si aún no lo hiciste. El pedido no vencerá mientras revisamos el pago.</p>
                <a href="${waComprobante}" target="_blank" rel="noopener noreferrer" class="btn-whatsapp" style="display:flex;width:100%;justify-content:center;text-decoration:none;margin-top:10px;">Continuar en WhatsApp</a></div>
            </div>`;
    } else if (order.status === 'rejected') {
        statusHTML = `<div class="status-card error"><div class="status-header"><span>Orden: <strong>#${displayId}</strong></span><span class="badge-status">🚫 No aprobado</span></div><div class="status-body"><p>El pedido no fue aprobado. Comunícate con soporte si necesitas revisar el comprobante.</p></div></div>`;
    } else if (isExpired) {
        statusHTML = `
            <div class="status-card error">
                <div class="status-header">
                    <span>Orden: <strong>#${displayId}</strong></span>
                    <span class="badge-status" style="background:#ef4444;">⌛ Expirada</span>
                </div>
                <div class="status-body">
                    <p>Tu orden ha expirado. Por favor comunícate por soporte.</p>
                </div>
            </div>`;
    } else {
        // Tarjeta VIP para pedidos pagados y activos
        const isUltra  = Boolean(order.plan_name && (order.plan_name.includes('$14.99') || order.plan_name.includes('$4.50') || /ultra/i.test(order.plan_name)));
        const benefit  = order.ultra_benefit || 'zip';

        let ultraBlock = '';
        if (isUltra && benefit === 'hosting') {
            ultraBlock = `
                <div style="margin-bottom:14px;padding:12px;background:rgba(6,182,212,0.08);border:1px solid rgba(6,182,212,0.3);border-radius:10px;text-align:center;">
                    <i class="fa-solid fa-infinity" style="color:var(--accent-cyan);font-size:1.5rem;"></i>
                    <p style="margin:6px 0 0;color:var(--accent-cyan);font-weight:700;">Hosting Extendido Activo</p>
                    <p style="margin:2px 0;font-size:0.8rem;color:var(--color-dim);">Tu regalo estar\u00e1 en l\u00ednea durante 9 meses 💜</p>
                </div>
                ${safeFullLink ? `
                    <div class="final-link-box" style="margin-bottom:14px;border-color:var(--accent-cyan);">
                        <input type="text" readonly value="${escapeHtml(safeFullLink)}" id="finalLink" style="font-size:0.8rem;">
                        <button type="button" id="btnCopyGiftLink" title="Copiar enlace"><i class="fa-solid fa-copy"></i></button>
                    </div>
                    <div class="card-actions" style="display:flex;gap:10px;margin-bottom:12px;">
                        <a class="btn-primary" href="${escapeHtml(safeFullLink)}" target="_blank" rel="noopener noreferrer" style="flex:1;justify-content:center;">
                            <i class="fa-solid fa-eye"></i> Abrir Regalo
                        </a>
                        <button type="button" class="btn-secondary" data-qr-url="${escapeHtml(safeFullLink)}" style="width:50px;padding:0;justify-content:center;flex-shrink:0;" title="Ver Código QR">
                            <i class="fa-solid fa-qrcode"></i>
                        </button>
                    </div>
                ` : '<p class="status-msg">No pudimos generar el enlace del regalo. Contacta a soporte antes de entregarlo.</p>'}
            `;
        } else if (isUltra) {
            const zipUrl = sanitizeUrl(order.zip_url);
            ultraBlock = zipUrl
                ? `<a class="btn-primary" href="${escapeHtml(zipUrl)}" target="_blank" rel="noopener noreferrer" style="width:100%; justify-content:center; margin-bottom:14px;">
                    <i class="fa-solid fa-file-zipper"></i> Descargar Código Fuente (.zip)
                </a>`
                : '<p class="status-msg">El archivo todavía no está disponible. Contacta a soporte.</p>';
        } else if (safeFullLink) {
            ultraBlock = `
                <div class="final-link-box" style="margin-bottom: 14px; border-color:var(--accent-cyan);">
                    <input type="text" readonly value="${escapeHtml(safeFullLink)}" id="finalLink" style="font-size:0.8rem;">
                    <button type="button" id="btnCopyGiftLink" title="Copiar"><i class="fa-solid fa-copy"></i></button>
                </div>
                <div class="card-actions" style="display:flex; gap:10px; margin-bottom: 12px;">
                    <a class="btn-primary" href="${escapeHtml(safeFullLink)}" target="_blank" rel="noopener noreferrer" style="flex:1; justify-content:center;">
                        <i class="fa-solid fa-eye"></i> Abrir Regalo
                    </a>
                    <button type="button" class="btn-secondary" data-qr-url="${escapeHtml(safeFullLink)}" style="width:50px; padding:0; justify-content:center; flex-shrink:0;" title="Ver Código QR">
                        <i class="fa-solid fa-qrcode"></i>
                    </button>
                </div>`;
        } else {
            ultraBlock = '<p class="status-msg">No pudimos generar el enlace compartible. Contacta a soporte para revisar tu pedido.</p>';
        }

        statusHTML = `
            <div class="product-card" style="margin: 0 auto; max-width: 400px; text-align: left; animation: floatUp 0.6s ease-out backwards;">
                <div class="card-image" id="tracking-card-img" style="position:relative; height: 180px; overflow: hidden; border-radius: 12px 12px 0 0;">
                    <span class="badge" style="background:#10b981; color:#fff; font-weight:bold; position:absolute; top:10px; left:10px; z-index:10;"><i class="fa-solid fa-check"></i> Activo</span>
                </div>
                <div class="card-content" style="padding: 20px;">
                    <h3 class="card-title" style="margin:0 0 6px; font-size:1.2rem;">${escapeHtml(order.template_name || 'Regalo Experiencia')}</h3>
                    <p style="font-size:0.82rem;color:var(--color-dim);margin-bottom:14px;">Orden: #${displayId} \u00b7 ${escapeHtml((order.plan_name || '').split('(')[0].trim())}</p>

                    ${buildExpirationBanner(order)}

                    ${ultraBlock}
                </div>
            </div>`;
    }

    orderStatusResult.innerHTML = statusHTML;
    const submitReceiptButton = orderStatusResult.querySelector('#btnSubmitReceipt');
    if (submitReceiptButton) submitReceiptButton.addEventListener('click', async () => {
        if (!trackingToken || !window.db) {
            alert('No pudimos validar el pedido. Vuelve a consultar con tu código privado.');
            return;
        }
        submitReceiptButton.disabled = true;
        submitReceiptButton.textContent = 'Registrando pedido…';
        // Abrimos una pestaña durante el gesto del usuario para evitar bloqueadores de ventanas emergentes.
        const waWindow = window.open('about:blank', '_blank');
        if (waWindow) waWindow.opener = null;
        try {
            const { data, error } = await window.db.rpc('submit_order_receipt', { p_tracking_token: trackingToken });
            if (error) throw error;
            if (data === 'expired') {
                if (waWindow) waWindow.close();
                alert('El plazo de 60 minutos terminó. Este pedido ha vencido.');
                renderOrderStatus({ ...order, status: 'expired' }, trackingToken);
                return;
            }
            if (data === 'pending_review') {
                renderOrderStatus({ ...order, status: 'pending_review', receipt_submitted_at: new Date().toISOString() }, trackingToken);
                if (waWindow) waWindow.location.href = waComprobante;
                else window.location.assign(waComprobante);
                return;
            }
            if (data === 'paid') {
                if (waWindow) waWindow.close();
                renderOrderStatus({ ...order, status: 'paid' }, trackingToken);
                return;
            }
            if (waWindow) waWindow.close();
            throw new Error('Estado de pedido inesperado');
        } catch (error) {
            if (waWindow) waWindow.close();
            console.error('[Tracking] No se pudo registrar el envío del comprobante:', error);
            alert('No se pudo registrar el envío. Inténtalo nuevamente.');
            submitReceiptButton.disabled = false;
            submitReceiptButton.textContent = 'Enviar comprobante por WhatsApp';
        }
    });

    const qrButton = orderStatusResult.querySelector('[data-qr-url]');
    if (qrButton) qrButton.addEventListener('click', () => openQRModal(qrButton.dataset.qrUrl));

    const copyGiftButton = orderStatusResult.querySelector('#btnCopyGiftLink');
    if (copyGiftButton) copyGiftButton.addEventListener('click', async () => {
        const linkInput = orderStatusResult.querySelector('#finalLink');
        if (!linkInput) return;
        try {
            await navigator.clipboard.writeText(linkInput.value);
            if (typeof showToast === 'function') showToast('Enlace copiado', 'Comparte este enlace con la persona especial.');
            else alert('Enlace del regalo copiado.');
        } catch {
            linkInput.focus();
            linkInput.select();
            document.execCommand('copy');
        }
    });

    // Pintar canvas thumbnail
    if (isPaid && order.template_id) {
        setTimeout(() => {
            const container = document.getElementById('tracking-card-img');
            if (container && typeof generateThumb === 'function') {
                const cv = generateThumb(order.template_id);
                if (cv) {
                    cv.style.cssText = 'width:100%;height:100%;object-fit:cover;position:absolute;top:0;left:0;';
                    container.appendChild(cv);
                }
            }
        }, 100);
    }

    // Affiliate dashboard is paused until private token-scoped RPCs are available.
}

function copyLink() {
    const copyText = document.getElementById("finalLink");
    const text = copyText ? copyText.value : '';
    if (navigator.clipboard && navigator.clipboard.writeText) {
        navigator.clipboard.writeText(text)
            .then(() => alert('Link copiado al portapapeles'))
            .catch(() => { copyText.select(); document.execCommand('copy'); alert('Link copiado al portapapeles'); });
    } else {
        copyText.select();
        document.execCommand('copy');
        alert('Link copiado al portapapeles');
    }
}
