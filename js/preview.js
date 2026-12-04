// ============================================================
// CORAZÓNCÓDIGO — MODALES DE PREVIEW Y QR
// ============================================================

const previewModal    = document.getElementById('previewModal');
const btnClosePreview = document.getElementById('btnClosePreview');
const previewIframe   = document.getElementById('previewIframe');
const prevTitle       = document.getElementById('prevTitle');
const prevOriginalText = document.getElementById('prevOriginalText');
const btnPreviewToBuy = document.getElementById('btnPreviewToBuy');

// QR Modal
const qrModal       = document.getElementById('qrModal');
const btnCloseQR    = document.getElementById('btnCloseQR');
const qrContainer   = document.getElementById('qrContainer');
const qrModalTitle  = document.getElementById('qrModalTitle');

// Name Prompt Modal (Custom)
const namePromptModal = document.getElementById('namePromptModal');
const btnCloseNamePrompt = document.getElementById('btnCloseNamePrompt');
const inpNamePrompt = document.getElementById('inpNamePrompt');
const btnSubmitNamePrompt = document.getElementById('btnSubmitNamePrompt');

let pendingQRAction = null; // Guardar id/name si se pausó para pedir nombre

// -------------------------------------------------------
// Asignar listeners a las tarjetas del catálogo
// -------------------------------------------------------
function attachCatalogListeners() {
    // Vista Previa
    document.querySelectorAll('.btn-preview').forEach(btn => {
        btn.addEventListener('click', (e) => {
            const originalHTML = btn.innerHTML;
            btn.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i> Cargando...';
            btn.disabled = true;

            let sid  = e.target.closest('button').getAttribute('data-id');
            let data = catalogData.find(x => x.id === sid);
            activePreviewModel = data;

            if (prevTitle)       prevTitle.innerText = "Vista Previa: " + data.name;
            if (prevOriginalText) prevOriginalText.innerText = data.textRef || '';
            
            if (previewIframe) {
                previewIframe.onload = () => {
                    btn.innerHTML = originalHTML;
                    btn.disabled = false;
                };
                // Limpiar ../ y ./ para asegurar que la ruta sea relativa a la raíz
                const cleanPath = data.path.replace(/^(\.\.\/|\.\/)+/, "");
                previewIframe.src = window.SITE_BASE_URL + cleanPath;
            }

            if (btnPreviewToBuy) {
                if (data.badge.includes('Gratis')) {
                    btnPreviewToBuy.innerHTML = `<i class="fa-solid fa-gift"></i> Crear mi regalo GRATIS 💖`;
                    btnPreviewToBuy.style.background = "#10b981";
                } else {
                    btnPreviewToBuy.innerHTML = `¡Me Encanta, Lo Quiero! ❤`;
                    btnPreviewToBuy.style.background = "";
                }
            }
            if (previewModal) previewModal.classList.add('active');
            document.body.style.overflow = 'hidden';
        });
    });

    // Crear un regalo gratis real: se personaliza y se guarda en el servidor.
    document.querySelectorAll('.btn-create-free').forEach(btn => {
        btn.addEventListener('click', (event) => {
            const templateId = event.currentTarget.getAttribute('data-id');
            const template = catalogData.find(item => item.id === templateId);
            if (!template || !String(template.badge || '').includes('Gratis')) {
                if (typeof showToast === 'function') {
                    showToast('Experiencia no disponible', 'Actualiza el catálogo e inténtalo nuevamente.');
                }
                return;
            }
            activeTemplateInfo = template;
            if (typeof openCheckoutWizard === 'function') {
                openCheckoutWizard(template.name);
            }
        });
    });

    // Comprar: todos los productos usan el checkout seguro del servidor.
    document.querySelectorAll('.btn-comprar').forEach(btn => {
        btn.addEventListener('click', (event) => {
            const button = event.currentTarget;
            const templateId = button.dataset.id || '';
            const template = catalogData.find(item => item.id === templateId);
            if (!template || String(template.badge || '').includes('Gratis')) {
                if (typeof showToast === 'function') {
                    showToast('Experiencia no disponible', 'Actualiza el catálogo e inténtalo nuevamente.');
                }
                return;
            }
            if (typeof openCheckoutWizard !== 'function') {
                if (typeof showToast === 'function') {
                    showToast('Checkout no disponible', 'Recarga la página e inténtalo nuevamente.');
                }
                return;
            }

            activeTemplateInfo = template;
            openCheckoutWizard(template.name);
        });
    });

    // QR Directo para Gratis
    document.querySelectorAll('.btn-qr-direct').forEach(btn => {
        btn.addEventListener('click', (e) => {
            let sId   = e.currentTarget.getAttribute('data-id');
            let sName = e.currentTarget.getAttribute('data-name');
            // Abrir modal elegante pidiendo nombre, en lugar de alert()
            pendingQRAction = { id: sId, name: sName };
            if (inpNamePrompt) inpNamePrompt.value = '';
            if (namePromptModal) namePromptModal.classList.add('active');
            document.body.style.overflow = 'hidden';
        });
    });
}

// -------------------------------------------------------
// Lógica Botones del Name Prompt Modal
// -------------------------------------------------------
if (btnCloseNamePrompt) {
    btnCloseNamePrompt.addEventListener('click', () => {
        if (namePromptModal) namePromptModal.classList.remove('active');
        document.body.style.overflow = 'auto';
        pendingQRAction = null;
    });
}

if (btnSubmitNamePrompt) {
    btnSubmitNamePrompt.addEventListener('click', () => {
        if (namePromptModal) namePromptModal.classList.remove('active');
        if (pendingQRAction) {
            const targetName = inpNamePrompt.value.trim();
            generateQR(pendingQRAction.id, pendingQRAction.name, targetName);
            pendingQRAction = null;
        }
    });
}

// -------------------------------------------------------
// Cerrar Preview
// -------------------------------------------------------
if (btnClosePreview) {
    btnClosePreview.addEventListener('click', () => {
        if (previewModal) previewModal.classList.remove('active');
        document.body.style.overflow = 'auto';
        if (previewIframe)   previewIframe.src = "";
        if (btnPreviewToBuy) btnPreviewToBuy.style.display = "block";
    });
}

// -------------------------------------------------------
// Botón "Me Encanta, Lo Quiero" desde el Modal Preview
// -------------------------------------------------------
if (btnPreviewToBuy) {
    btnPreviewToBuy.addEventListener('click', () => {
        const isFree = activePreviewModel && activePreviewModel.badge.includes('Gratis');

        if (isFree) {
            if (previewModal) previewModal.classList.remove('active');
            if (previewIframe) previewIframe.src = "";
            document.body.style.overflow = 'auto';
            activeTemplateInfo = activePreviewModel;
            if (typeof openCheckoutWizard === 'function') {
                openCheckoutWizard(activePreviewModel.name);
            }
        } else {
            if (previewModal) previewModal.classList.remove('active');
            if (previewIframe) previewIframe.src = "";
            document.body.style.overflow = 'auto';
            if (activePreviewModel && typeof openCheckoutWizard === 'function') {
                activeTemplateInfo = activePreviewModel;
                openCheckoutWizard(activePreviewModel.name);
            }
        }
    });
}

// -------------------------------------------------------
// Modal QR para códigos gratuitos/generados
// -------------------------------------------------------
function generateQR(id, name, targetName) {
    let fullLink = window.SITE_BASE_URL + id + "/index.html";
    if (targetName) fullLink += "?para=" + encodeURIComponent(targetName);

    qrModalTitle.innerText = "QR: " + name + (targetName ? " (" + targetName + ")" : "");
    qrContainer.innerHTML = "";
    new QRCode(qrContainer, {
        text: fullLink, width: 200, height: 200,
        colorDark: "#000000", colorLight: "#ffffff",
        correctLevel: QRCode.CorrectLevel.H
    });
    qrModal.classList.add('active');
    document.body.style.overflow = 'hidden';
}

if (btnCloseQR) {
    btnCloseQR.addEventListener('click', () => {
        qrModal.classList.remove('active');
        document.body.style.overflow = 'auto';
    });
}

// -------------------------------------------------------
// Descargar el código QR generado
// -------------------------------------------------------
function downloadQRCode() {
    if (!qrContainer) return;
    const canvas = qrContainer.querySelector('canvas');
    let rawCanvas = canvas;
    if (!rawCanvas) {
        const img = qrContainer.querySelector('img');
        if (!img) return;
        rawCanvas = document.createElement('canvas');
        rawCanvas.width = img.width || 200;
        rawCanvas.height = img.height || 200;
        rawCanvas.getContext('2d').drawImage(img, 0, 0);
    }
    
    if (typeof generateAndDownloadBeautifulQR === 'function') {
        const title = pendingQRAction ? pendingQRAction.name : (activePreviewModel ? activePreviewModel.name : 'Gratis');
        generateAndDownloadBeautifulQR(rawCanvas, title, document.getElementById('inpNamePrompt')?.value || '', false);
    } else {
        const link = document.createElement('a');
        link.href = rawCanvas.toDataURL('image/png');
        link.download = 'LoveCode-QR.png';
        document.body.appendChild(link);
        link.click();
        document.body.removeChild(link);
    }
}
window.downloadQRCode = downloadQRCode;
