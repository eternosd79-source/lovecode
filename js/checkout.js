// ============================================================
// CORAZÓNCÓDIGO — CHECKOUT WIZARD (4 pasos de personalización)
// ============================================================

const modal              = document.getElementById('checkoutModal');
const btnCloseWizard     = document.getElementById('btnCloseWizard');
const lblSelectedTemplate = document.getElementById('lblSelectedTemplate');
const btnNext            = document.getElementById('btnNext');
const btnPrev            = document.getElementById('btnPrev');
const btnPreviewCustom   = document.getElementById('btnPreviewCustom');
const steps              = document.querySelectorAll('.wizard-step');
const dots               = document.querySelectorAll('.step-dot');
const progressBar        = document.getElementById('progressBar');

const grpPhotos      = document.getElementById('grpPhotos');
const grpMusic       = document.getElementById('grpMusic');
const multimediaDesc = document.getElementById('multimediaDesc');

let currentStep = 1;
const totalSteps = 4;

function parsePlanPrice(planLabel) {
    if (typeof planLabel !== 'string') return 0;
    const match = planLabel.match(/\$([0-9]+(?:[.,][0-9]+)?)/);
    if (!match) return 0;
    return Number.parseFloat(match[1].replace(',', '.')) || 0;
}

function getPlanTier(planLabel) {
    const plan = (planLabel || '').toLowerCase();
    const price = parsePlanPrice(planLabel);
    if (price === 0 || /gratis|demo/.test(plan)) return 'free';
    if (price === 1.5 || /básico|basico/.test(plan)) return 'basic';
    if (price === 3 || /con fotos|personalizado|fotograf/.test(plan)) return 'personalized';
    if (price === 5 || /premium/.test(plan) && !/ultra/.test(plan)) return 'premium';
    if (price === 14.99 || /ultra/.test(plan)) return 'ultra';
    return 'unknown';
}

// -------------------------------------------------------
// Sistema de Confirmación estilizado (reemplaza alert)
// -------------------------------------------------------
const confirmModal   = document.getElementById('confirmModal');
const confirmTitle   = document.getElementById('confirmTitle');
const confirmMessage = document.getElementById('confirmMessage');
const btnConfirmOk   = document.getElementById('btnConfirmOk');
const btnConfirmCancel = document.getElementById('btnConfirmCancel');
let confirmCallback  = null;

function showConfirm(title, message, callback) {
    if (!confirmModal) { if (confirm(message)) callback(); return; }
    confirmTitle.innerText   = title;
    confirmMessage.innerText = message;
    confirmCallback = callback;
    confirmModal.classList.add('active');
}

if (btnConfirmOk) {
    btnConfirmOk.addEventListener('click', () => {
        confirmModal.classList.remove('active');
        if (confirmCallback) confirmCallback();
    });
}
if (btnConfirmCancel) {
    btnConfirmCancel.addEventListener('click', () => {
        confirmModal.classList.remove('active');
        confirmCallback = null;
    });
}

// -------------------------------------------------------
// Abrir Wizard
// -------------------------------------------------------
function openCheckoutWizard(templateName) {
    if (lblSelectedTemplate) lblSelectedTemplate.innerText = templateName;
    dataForm.template = templateName;

    // --- NUEVO: Cargar Cupón desde LocalStorage al abrir ---
    const pendingCoupon = localStorage.getItem('cc_pending_coupon');
    if (pendingCoupon) {
        // Pequeño delay para asegurar que los elementos del DOM estén listos
        setTimeout(() => {
            const inpPromo = document.getElementById('inpPromoCode');
            const btnApply = document.getElementById('btnApplyPromo');
            if (inpPromo && btnApply) {
                inpPromo.value = pendingCoupon;
                btnApply.click();
                // Limpiar para que no se use dos veces accidentalmente
                localStorage.removeItem('cc_pending_coupon');
            }
        }, 300);
    }

    // Dispatch analytics event
    document.dispatchEvent(new CustomEvent('corazoncodigo:checkout-opened', {
        detail: { templateId: activeTemplateInfo?.id, templateName }
    }));

    const container = document.getElementById('dynamicTextContainer');
    if (container && activeTemplateInfo) {
        container.innerHTML = "";
        const fields = activeTemplateInfo.editableTexts || [
            { id: "title",   label: "Título Principal",   default: activeTemplateInfo.name },
            { id: "message", label: "Mensaje / Dedicatoria", default: activeTemplateInfo.textRef || "", type: "textarea" }
        ];
        fields.forEach(field => {
            const group = document.createElement('div');
            group.className = 'form-group';
            group.style.marginBottom = "15px";
            const label = document.createElement('label');
            label.innerText = field.label + ":";
            group.appendChild(label);
            if (field.type === "textarea") {
                const ta = document.createElement('textarea');
                ta.id = `dyn_${field.id}`; ta.className = 'form-input'; ta.rows = 3; ta.value = field.default || "";
                group.appendChild(ta);
            } else {
                const inp = document.createElement('input');
                inp.id = `dyn_${field.id}`; inp.type = 'text'; inp.className = 'form-input'; inp.value = field.default || "";
                group.appendChild(inp);
            }
            container.appendChild(group);
        });
    }

    const optGratis = document.getElementById('optGratis');
    if (activeTemplateInfo && activeTemplateInfo.badge.includes('Gratis')) {
        if (optGratis) optGratis.style.display = 'block';
    } else {
        if (optGratis) optGratis.style.display = 'none';
        const basicRadio = document.querySelector('input[name="planType"][value*="Básico"]');
        if (basicRadio) basicRadio.checked = true;
    }

    // Listener dinámico: mostrar/ocultar panel Ultra Benefit
    document.querySelectorAll('input[name="planType"]').forEach(radio => {
        if (radio.dataset.checkoutBound === 'true') return;
        radio.addEventListener('change', () => {
            const grpUltra = document.getElementById('grpUltraBenefit');
            if (grpUltra) {
                grpUltra.style.display = getPlanTier(radio.value) === 'ultra' ? 'block' : 'none';
            }
        });
        radio.dataset.checkoutBound = 'true';
    });
    // Reset estado del panel al abrir
    const grpUltraInit = document.getElementById('grpUltraBenefit');
    if (grpUltraInit) grpUltraInit.style.display = 'none';

    resetWizard();
    if (modal) modal.classList.add('active');
    document.body.style.overflow = 'hidden';
}

function resetWizard()     { currentStep = 1; updateWizardUI(); }
function goToNextStep()    { if (currentStep < totalSteps) { currentStep++; updateWizardUI(); } }

function updateWizardUI() {
    steps.forEach((step, idx) => {
        const isActive = idx === currentStep - 1;
        step.classList.toggle('active', isActive);
        if (isActive) {
            step.style.animation = 'wizard-slide-in 0.4s ease forwards';
        }
    });
    dots.forEach((dot, idx) => {
        dot.classList.toggle('active', idx <= currentStep - 1);
    });
    if (progressBar) progressBar.style.width = (currentStep * 25) + "%";
    if (btnPrev && btnNext) {
        btnPrev.style.visibility = currentStep === 1 ? "hidden" : "visible";
        btnNext.style.display    = currentStep === totalSteps ? "none" : "block";
    }
}

// Cerrar Wizard
if (btnCloseWizard) {
    btnCloseWizard.addEventListener('click', () => {
        if (modal) modal.classList.remove('active');
        document.body.style.overflow = 'auto';
    });
}

// -------------------------------------------------------
// Previa Personalizada (desde Wizard Paso 2)
// -------------------------------------------------------
if (btnPreviewCustom) {
    btnPreviewCustom.addEventListener('click', () => {
        if (!activeTemplateInfo) return;
        const dateVal = document.getElementById('inpDate') ? document.getElementById('inpDate').value : "";
        // Limpiar ../ y ./ para asegurar que la ruta sea relativa a la raíz
        let finalPath = activeTemplateInfo.path.replace(/^(\.\.\/|\.\/)+/, "");
        let params = new URLSearchParams();

        if (activeTemplateInfo.editableTexts) {
            activeTemplateInfo.editableTexts.forEach(field => {
                const el = document.getElementById(`dyn_${field.id}`);
                if (el) {
                    const val = el.value.trim();
                    if (val) params.append(`txt_${field.id}`, val);
                }
                if (field.selector) {
                    params.append(`selector_${field.id}`, field.selector);
                }
            });
        }
        if (dateVal) params.append('fecha', dateVal);

        // -- NUEVO: Procesar Imagen Flotante --
        const chkFloat = document.getElementById('chkUseFloatImg');
        if (chkFloat && chkFloat.checked) {
            const url = document.getElementById('flImgUrl').value.trim();
            if (url) {
                params.append('flImg', url);
                params.append('flS', document.getElementById('flImgS').value);
                params.append('flX', document.getElementById('flImgX').value);
                params.append('flY', document.getElementById('flImgY').value);
                params.append('flT', document.getElementById('flImgT') ? document.getElementById('flImgT').value : '0');
            }
        }

        // Capturar el valor más reciente del selector de música (Para que funcione estando aún en el Paso 3)
        const selMusic = document.getElementById('selMusic');
        let liveMusicUrl = dataForm.musicUrl;
        if (selMusic && selMusic.value) {
            liveMusicUrl = (selMusic.value === 'custom') 
                            ? (document.getElementById('inpMusic') ? document.getElementById('inpMusic').value : "") 
                            : selMusic.value;
        }

        if (liveMusicUrl) {
            let mFinal = liveMusicUrl;
            // No agregamos ../ si es una ruta local de música, personalizar.js ya lo resuelve contra Supabase
            params.append('musica', mFinal);
            if (dataForm.musicStart)    params.append('mStart', dataForm.musicStart);
            if (dataForm.musicDuration) params.append('mDur', dataForm.musicDuration);
        }

        const queryString = params.toString();
        if (queryString) finalPath += (finalPath.includes('?') ? '&' : '?') + queryString;

        if (prevTitle)       prevTitle.innerText = "Vista Previa Personalizada: " + activeTemplateInfo.name;
        if (prevOriginalText) prevOriginalText.innerText = "Mostrando tus cambios aplicados...";
        if (previewIframe)   previewIframe.src = finalPath;
        if (btnPreviewToBuy) btnPreviewToBuy.style.display = "none";
        if (previewModal)    previewModal.classList.add('active');
    });
}

// -------------------------------------------------------
// Listener Siguiente (con validaciones por paso)
// -------------------------------------------------------
if (btnNext) {
    btnNext.addEventListener('click', () => {
        if (currentStep === 1) {
            let selectedRadio = document.querySelector('input[name="planType"]:checked');
            if (!selectedRadio) { alert("Por favor selecciona un plan para continuar."); return; }
            dataForm.plan = selectedRadio.value;

            // Capturar beneficio Ultra si aplica
            const ultraBenefitRadio = document.querySelector('input[name="ultraBenefit"]:checked');
            dataForm.ultraBenefit = ultraBenefitRadio ? ultraBenefitRadio.value : 'zip';

            const grpDate = document.getElementById('grpDate');
            if (grpDate) grpDate.style.display = (activeTemplateInfo && activeTemplateInfo.hasDate) ? "block" : "none";

            const grpTextosBase = document.getElementById('grpTextosBase');
            const grpFloatToggle = document.getElementById('grpFloatImageToggle');
            const msgGratis     = document.getElementById('msgGratisRestriccion');
            
            const selectedTier = getPlanTier(dataForm.plan);
            if (selectedTier === 'unknown') {
                alert('El plan seleccionado no está disponible. Actualiza la página e inténtalo de nuevo.');
                return;
            }
            if (selectedTier === 'free') {
                if (grpTextosBase) grpTextosBase.style.display = 'none';
                if (grpFloatToggle) grpFloatToggle.style.display = 'none';
                if (msgGratis)     msgGratis.style.display = 'block';
            } else if (selectedTier === 'basic') {
                if (grpTextosBase) grpTextosBase.style.display = 'block';
                if (grpFloatToggle) grpFloatToggle.style.display = 'none';
                if (msgGratis)     msgGratis.style.display = 'none';
            } else {
                if (grpTextosBase) grpTextosBase.style.display = 'block';
                if (grpFloatToggle) grpFloatToggle.style.display = 'block';
                if (msgGratis)     msgGratis.style.display = 'none';
            }

            if (selectedTier === 'basic' || selectedTier === 'free') {
                if (grpMusic)       grpMusic.style.display  = "none";
                if (multimediaDesc) multimediaDesc.innerText = "Este plan no incluye modificaciones de música.";
            } else if (selectedTier === 'personalized') {
                if (grpMusic)       grpMusic.style.display  = "none";
                if (multimediaDesc) multimediaDesc.innerText = "Este plan no incluye opciones de música. Solo puedes editar el texto y foto en el paso anterior.";
            } else {
                if (grpMusic)       grpMusic.style.display  = "block";
                if (multimediaDesc) multimediaDesc.innerText = "Elige una canción de nuestra lista para que suene de fondo.";
            }
            goToNextStep();

        } else if (currentStep === 2) {
            const finalTarget = document.getElementById('inpDestino') ? document.getElementById('inpDestino').value : "";
            const msg   = document.getElementById('inpMessage') ? document.getElementById('inpMessage').value : "";
            const dateVal = document.getElementById('inpDate')   ? document.getElementById('inpDate').value   : "";

            // Guardar datos Base
            dataForm.destino = finalTarget;
            dataForm.date    = dateVal;
            dataForm.message = msg;
            
            // Guardar Formato de Imagen Flotante
            const chkFloat = document.getElementById('chkUseFloatImg');
            if (chkFloat && chkFloat.checked) {
                dataForm.flImg = document.getElementById('flImgUrl').value.trim();
                dataForm.flImgStorageRef = dataForm.flImgStorageRef || null;
                dataForm.flS   = document.getElementById('flImgS').value;
                dataForm.flX   = document.getElementById('flImgX').value;
                dataForm.flY   = document.getElementById('flImgY').value;
                dataForm.flT   = document.getElementById('flImgT') ? document.getElementById('flImgT').value : '0';
            } else {
                dataForm.flImg = null;
                dataForm.flImgStorageRef = null;
                if (dataForm.flImgPreviewUrl) {
                    URL.revokeObjectURL(dataForm.flImgPreviewUrl);
                    dataForm.flImgPreviewUrl = null;
                }
                const photoUrlInput = document.getElementById('flImgUrl');
                if (photoUrlInput) {
                    photoUrlInput.value = '';
                    if (typeof window.updatePhotoPreview === 'function') {
                        window.updatePhotoPreview();
                    }
                }
            }
            
            goToNextStep();

        } else if (currentStep === 3) {
            // Se omiten fotos aquí, ahora solo Música
            const selMusic = document.getElementById('selMusic');
            let mUrl = "";
            if (selMusic && selMusic.value === 'custom') {
                mUrl = document.getElementById('inpMusic') ? document.getElementById('inpMusic').value : "";
            } else if (selMusic && selMusic.value !== "") {
                mUrl = selMusic.value;
            }
            dataForm.musicUrl      = mUrl;
            if (document.getElementById('musicStart')) {
                dataForm.musicStart = document.getElementById('musicStart').value;
            } else {
                dataForm.musicStart = dataForm.musicStart || 0;
            }

            if (document.getElementById('musicDuration')) {
                dataForm.musicDuration = document.getElementById('musicDuration').value;
            } else {
                dataForm.musicDuration = dataForm.musicDuration || 30;
            }

            if (document.getElementById('sumTemplate')) document.getElementById('sumTemplate').innerText = dataForm.template;
            if (document.getElementById('sumPlan'))     document.getElementById('sumPlan').innerText     = dataForm.plan;
            goToNextStep();
        }
    });
}

if (btnPrev) {
    btnPrev.addEventListener('click', () => {
        if (currentStep > 1) { currentStep--; updateWizardUI(); }
    });
}

// -------------------------------------------------------
// Listener Promo Codes
// -------------------------------------------------------
const btnApplyPromo = document.getElementById('btnApplyPromo');
const inpPromoCode = document.getElementById('inpPromoCode');
const promoCodeMsg = document.getElementById('promoCodeMsg');

if (btnApplyPromo && inpPromoCode) {
    btnApplyPromo.addEventListener('click', async () => {
        const code = inpPromoCode.value.trim().toUpperCase();
        if (!code) return;
        if (!db) {
            promoCodeMsg.style.display = 'block';
            promoCodeMsg.style.color = '#ff5e7e';
            promoCodeMsg.innerText = 'Error de conexión. Intenta de nuevo.';
            return;
        }

        btnApplyPromo.innerHTML = '<i class="fa-solid fa-spinner fa-spin"></i>';
        btnApplyPromo.disabled = true;

        try {
            const { data, error } = await db.rpc('validate_promo_code', {
                p_code: code,
                p_template_slug: activeTemplateInfo?.id || '',
                p_plan_name: dataForm.plan || ''
            });

            if (error) throw error;
            if (!data?.valid) {
                promoCodeMsg.style.display = 'block';
                promoCodeMsg.style.color = '#ff5e7e';
                promoCodeMsg.textContent = data?.message || 'Código inválido o ya utilizado.';
                return;
            }

            // La validación es orientativa; el servidor vuelve a comprobar y
            // consume el código atómicamente al crear el pedido.
            promoCodeMsg.style.display = 'block';
            promoCodeMsg.style.color = '#10b981';
            promoCodeMsg.textContent = 'Código reconocido. Se confirmará al crear el pedido.';
            dataForm.usedPromo = data.code;
            dataForm.plan = dataForm.plan + ' (Pre-Pagado)';

            const sumPlan = document.getElementById('sumPlan');
            if (sumPlan) {
                sumPlan.textContent = dataForm.plan;
                const paidBadge = document.createElement('span');
                paidBadge.className = 'badge';
                paidBadge.style.background = '#10b981';
                paidBadge.textContent = 'PENDIENTE DE CONFIRMACIÓN';
                sumPlan.append(' ', paidBadge);
            }

            const payEcuador = document.getElementById('payEcuador');
            const paymentTabs = document.querySelector('.payment-tabs');
            if (payEcuador) payEcuador.style.display = 'none';
            if (paymentTabs) paymentTabs.style.display = 'none';
            inpPromoCode.disabled = true;
        } catch (e) {
            console.error('[Checkout] No se pudo validar el cupón:', e);
            promoCodeMsg.style.display = 'block';
            promoCodeMsg.style.color = '#ff5e7e';
            promoCodeMsg.textContent = 'No se pudo validar el código. Inténtalo de nuevo.';
        }

        btnApplyPromo.innerHTML = '<i class="fa-solid fa-check"></i> Canjear';
        btnApplyPromo.disabled = false;
    });
}

// -------------------------------------------------------
// Listener Comprar / Confirmar Pedido
// -------------------------------------------------------
const btnTabEcuador = document.getElementById('btnTabEcuador');
const btnTabMundo   = document.getElementById('btnTabMundo');
const payEcuador    = document.getElementById('payEcuador');
const payMundo      = document.getElementById('payMundo');

if (btnTabEcuador) {
    btnTabEcuador.addEventListener('click', () => {
        btnTabEcuador.classList.add('active');
        if (btnTabMundo) btnTabMundo.classList.remove('active');
        if (payEcuador) payEcuador.style.display = 'block';
        if (payMundo)   payMundo.style.display   = 'none';
    });
}
if (btnTabMundo) {
    btnTabMundo.addEventListener('click', () => {
        btnTabMundo.classList.add('active');
        if (btnTabEcuador) btnTabEcuador.classList.remove('active');
        if (payMundo)   payMundo.style.display   = 'block';
        if (payEcuador) payEcuador.style.display = 'none';
    });
}

// -------------------------------------------------------
// Helper: duración de plan en horas (usado localmente para display)
// -------------------------------------------------------
function getPlanHours(planName) {
    if (!planName) return 336;
    const p = planName.toLowerCase();
    if (p.includes('$0') || /demo|gratis/i.test(p)) return 24;
    if (p.includes('$5') || p.includes('$14.99') || /ultra|premium/i.test(p)) return 4320;
    if (p.includes('$3') || /con fotos|fotograf|personalizado/i.test(p)) return 1800;
    if (p.includes('$1.50') || /b.?sico/i.test(p))  return 336;
    return 336;
}

// -------------------------------------------------------
// Generar Pedido → Supabase + WhatsApp
// -------------------------------------------------------
const btnFinishOrder = document.getElementById('btnFinishOrder');
if (btnFinishOrder) {
    btnFinishOrder.addEventListener('click', async () => {
        if (btnFinishOrder.dataset.processing === 'true') return;
        btnFinishOrder.dataset.processing = 'true';

        if (!activeTemplateInfo) {
            alert("Error: No se detectó la plantilla seleccionada. Por favor cierra y vuelve a intentar.");
            btnFinishOrder.dataset.processing = 'false';
            return;
        }

        try {
        // Do not emulate a successful order when Supabase is unavailable.
        // An offline pseudo-ID cannot be tracked, paid or recovered safely.
        if (!window.db) {
            throw new Error('No hay conexión segura con el servicio de pedidos. Inténtalo nuevamente.');
        }

        const dynamicTexts = {};
        if (activeTemplateInfo.editableTexts) {
            activeTemplateInfo.editableTexts.forEach(field => {
                const el = document.getElementById(`dyn_${field.id}`);
                if (el) dynamicTexts[field.id] = el.value.trim();
                if (field.selector) dynamicTexts[`__selector__${field.id}`] = field.selector;
            });
        }
        if (dataForm.flImgStorageRef) {
            // Store an opaque private-bucket path, never a public object URL.
            dynamicTexts.flImgStorage = dataForm.flImgStorageRef;
            dynamicTexts.flS = dataForm.flS;
            dynamicTexts.flX = dataForm.flX;
            dynamicTexts.flY = dataForm.flY;
        } else if (dataForm.flImg) {
            // Customer-supplied external HTTPS URLs remain supported.
            dynamicTexts.flImg = dataForm.flImg;
            dynamicTexts.flS = dataForm.flS;
            dynamicTexts.flX = dataForm.flX;
            dynamicTexts.flY = dataForm.flY;
        }

        const templateQuery = await window.db.from('templates')
            .select('id')
            .eq('slug', activeTemplateInfo.id)
            .maybeSingle();
        if (templateQuery.error) throw templateQuery.error;

        const photosInput = document.getElementById('inpPhotos')?.value || '';
        const photoArray = photosInput
            .split(/[\n, ]+/)
            .map(value => value.trim())
            .filter(value => /^https:\/\//i.test(value))
            .slice(0, 10);

        const promoInput = document.getElementById('inpPromoCode');
        const promoCode = dataForm.usedPromo || (promoInput?.value.trim() || null);

        const { data: createdOrder, error: createError } = await window.db.rpc('create_order_secure', {
            p_customer_name: dataForm.destino || 'Cliente Web',
            p_target_name: dataForm.destino || 'N/A',
            p_plan_name: dataForm.plan || '',
            p_template_slug: activeTemplateInfo.id,
            p_template_name: activeTemplateInfo.name,
            p_template_id: templateQuery.data?.id || null,
            p_custom_date: dataForm.date || null,
            p_custom_message: dataForm.message || null,
            p_photo_urls: photoArray,
            p_music_url: dataForm.musicUrl || null,
            p_music_start: Number.parseInt(dataForm.musicStart, 10) || 0,
            p_music_duration: Number.parseInt(dataForm.musicDuration, 10) || 30,
            p_dynamic_texts: { ...dynamicTexts, ultra_benefit: dataForm.ultraBenefit || 'zip' },
            p_promo_code: promoCode
        });

        if (createError) throw createError;
        if (!createdOrder?.id || !createdOrder?.tracking_token) {
            throw new Error('El servidor no devolvió un pedido válido.');
        }

        if (typeof window.logOrderEvent === 'function') {
            // Logging público deshabilitado temporalmente hasta publicar una RPC
            // con campos permitidos y rate limiting.
            window.logOrderEvent(createdOrder.id, 'order_created', {
                plan: dataForm.plan,
                template: activeTemplateInfo?.id || ''
            });
        }

        const { data: deliveryBundle, error: deliveryBundleError } = await window.db.rpc('get_order_delivery_bundle', {
            p_tracking_token: createdOrder.tracking_token
        });
        if (!deliveryBundleError && deliveryBundle) {
            createdOrder.delivery = deliveryBundle;
        } else {
            console.warn('[Checkout] El pedido se creó, pero no se pudo recuperar el paquete de entrega:', deliveryBundleError);
        }
        processFinalOrder(createdOrder);
        } catch (error) {
            console.error('[Checkout] No se pudo crear el pedido:', error);
            if (typeof window.logFrontendError === 'function') {
                window.logFrontendError('checkout_insert_error', error?.message || 'Error creating order');
            }
            alert(error?.message || 'No se pudo crear el pedido. Inténtalo nuevamente.');
        } finally {
            btnFinishOrder.dataset.processing = 'false';
        }
    });
}

function processFinalOrder(order, isOffline = false) {
    // Fix: manejar correctamente UUIDs (online) vs tempIds como "LC-XXXXXX" (offline)
    // Keep the private tracking capability out of the customer-facing UI.
    const internalOrderReference = String(order.id || '').substring(0, 8).toUpperCase();
    const successModal = document.getElementById('successModal');
    const displayOrderId = document.getElementById('displayOrderId');
    const btnGoToWA    = document.getElementById('btnGoToWA');

    if (displayOrderId) displayOrderId.textContent = internalOrderReference;

    const copyTrackingButton = document.getElementById('btnCopyTrackingToken');
    if (copyTrackingButton) {
        copyTrackingButton.onclick = async () => {
            try {
                await navigator.clipboard.writeText(internalOrderReference);
                if (typeof showToast === 'function') showToast('Referencia copiada', 'Comparte el enlace del regalo, no esta referencia.');
            } catch {
                const range = document.createRange();
                range.selectNodeContents(displayOrderId);
                const selection = window.getSelection();
                selection.removeAllRanges();
                selection.addRange(range);
            }
        };
    }

    // Mostrar el enlace público corto, la vista previa privada y el QR único.
    const delivery = order.delivery || {};
    let customerGiftUrl = '';
    localStorage.removeItem('lastGiftUrl');
    localStorage.removeItem('lastGiftOrderReference');
    localStorage.removeItem('lastGiftRecipientName');
    if (delivery.gift_code && activeTemplateInfo?.path && successModal) {
        const makeExperienceUrl = (parameter, value) => {
            const url = new URL(activeTemplateInfo.path.replace(/^\/+/, ''), window.location.origin + '/');
            url.searchParams.set(parameter, value);
            if (dataForm.destino) url.searchParams.set('para', dataForm.destino);
            return url.href;
        };
        const shareUrl = makeExperienceUrl('gift', delivery.gift_code);
        customerGiftUrl = shareUrl;
        localStorage.setItem('lastGiftUrl', shareUrl);
        localStorage.setItem('lastGiftOrderReference', internalOrderReference);
        localStorage.setItem('lastGiftRecipientName', String(order.target_name || order.customer_name || dataForm.destino || '').trim());
        const previewUrl = delivery.preview_token ? makeExperienceUrl('preview', delivery.preview_token) : '';
        const panel = document.createElement('section');
        panel.id = 'loveCodDeliveryPanel';
        panel.style.cssText = 'margin:16px 0;padding:16px;border:1px solid rgba(192,132,252,.35);border-radius:14px;background:rgba(139,92,246,.07);text-align:center;';
        const heading = document.createElement('h4');
        heading.textContent = 'Tu enlace de regalo está listo';
        heading.style.cssText = 'margin:0 0 8px;color:#e9d5ff;';
        const note = document.createElement('p');
        note.textContent = order.status === 'paid'
            ? 'Tu experiencia ya está activa. Comparte este enlace o descarga su QR.'
            : 'Puedes revisar tu creación en privado. El enlace compartible mostrará el estado del pedido hasta que se apruebe.';
        note.style.cssText = 'font-size:.85rem;line-height:1.5;color:rgba(255,255,255,.75);';
        const link = document.createElement('a');
        link.href = shareUrl;
        link.target = '_blank';
        link.rel = 'noopener noreferrer';
        link.textContent = shareUrl;
        link.style.cssText = 'display:block;overflow-wrap:anywhere;color:#c4b5fd;font-size:.82rem;margin:10px 0;';
        const qrBox = document.createElement('div');
        qrBox.style.cssText = 'display:inline-block;padding:12px;background:#fff;border-radius:12px;margin:8px auto;';
        const actions = document.createElement('div');
        actions.style.cssText = 'display:flex;flex-wrap:wrap;justify-content:center;gap:8px;margin-top:10px;';
        const download = document.createElement('button');
        download.type = 'button';
        download.textContent = 'Descargar QR PNG';
        download.className = 'btn-secondary';
        download.addEventListener('click', () => {
            const canvas = qrBox.querySelector('canvas');
            if (!canvas) return;
            const anchor = document.createElement('a');
            anchor.href = canvas.toDataURL('image/png');
            anchor.download = 'LoveCod-QR-' + delivery.gift_code + '.png';
            anchor.click();
        });
        actions.appendChild(download);
        const copyLink = document.createElement('button');
        copyLink.type = 'button';
        copyLink.textContent = 'Copiar enlace';
        copyLink.className = 'btn-secondary';
        copyLink.addEventListener('click', async () => {
            try {
                await navigator.clipboard.writeText(shareUrl);
                copyLink.textContent = 'Enlace copiado';
            } catch {
                copyLink.textContent = 'Mantén pulsado el enlace para copiar';
            }
        });
        actions.appendChild(copyLink);
        if (previewUrl) {
            const preview = document.createElement('a');
            preview.href = previewUrl;
            preview.target = '_blank';
            preview.rel = 'noopener noreferrer';
            preview.textContent = 'Vista previa privada';
            preview.className = 'btn-secondary';
            preview.style.cssText = 'display:inline-flex;align-items:center;padding:10px 14px;text-decoration:none;';
            actions.appendChild(preview);
        }
        panel.append(heading, note, link, qrBox, actions);
        const previous = document.getElementById('loveCodDeliveryPanel');
        if (previous) previous.remove();
        const successText = successModal.querySelector('p');
        if (successText) successText.insertAdjacentElement('afterend', panel);
        else successModal.appendChild(panel);
        if (typeof QRCode === 'function') {
            new QRCode(qrBox, { text: shareUrl, width: 196, height: 196, colorDark: '#17121f', colorLight: '#ffffff' });
        } else {
            qrBox.textContent = 'El generador QR no está disponible. Copia el enlace para compartirlo.';
        }
    }

    // Guardar ID globalmente para PayPhone y otros módulos
    window._currentOrderId = order.id;

    // Share the short gift URL and order reference only; never send private tokens to the customer.
    const waMsg  = [
        CONFIG.paymentMsg(internalOrderReference, order.customer_name || "Cliente", dataForm.plan),
        "",
        customerGiftUrl ? `Enlace de mi regalo: ${customerGiftUrl}` : 'El enlace del regalo se habilitará cuando el pedido esté registrado correctamente.',
        '',
        'ID corto del pedido: ' + internalOrderReference
    ].join("\n");
    const waLink = `https://wa.me/${CONFIG.whatsappNumber}?text=${encodeURIComponent(waMsg)}`;

    if (btnGoToWA) {
        btnGoToWA.onclick = () => {
            window.open(waLink, '_blank');
            if (successModal) successModal.classList.remove('active');
        };
    }

    localStorage.setItem('lastOrderReference', internalOrderReference);
    localStorage.removeItem('lastOrderId');
    
    if (successModal) {
        const successButtonsContainer = document.getElementById('successButtonsContainer');
        if (successButtonsContainer && !document.getElementById('btnBackToCatalog')) {
            const homeButton = document.createElement('button');
            homeButton.id = 'btnBackToCatalog';
            homeButton.type = 'button';
            homeButton.className = 'btn-secondary';
            homeButton.innerHTML = '<i class="fa-solid fa-house"></i> Volver al catálogo';
            homeButton.addEventListener('click', () => window.location.assign('./index.html'));
            successButtonsContainer.appendChild(homeButton);
        }
        if (order.status === 'paid') {
            const smTitle = successModal.querySelector('h3');
            const smText = successModal.querySelector('p');
            const isFreeDemo = getPlanTier(dataForm.plan) === 'free';
            const isPromoActivation = Boolean(dataForm.usedPromo);

            if (smTitle) {
                smTitle.textContent = isFreeDemo
                    ? '¡Tu demo está activa!'
                    : '¡Tu pedido está activado!';
            }
            if (smText) {
                smText.textContent = isFreeDemo
                    ? 'Tu experiencia de prueba está lista. Usa el enlace corto para abrir y compartir tu regalo.'
                    : isPromoActivation
                        ? 'Tu código promocional se aplicó y tu pedido está activado. Ya puedes abrir y compartir tu regalo.'
                        : 'Tu pedido está activado. Ya puedes abrir y compartir tu regalo.';
            }
            if (btnGoToWA) {
                btnGoToWA.innerHTML = '<i class="fa-solid fa-gift"></i> Abrir mi regalo';
                btnGoToWA.onclick = () => {
                    successModal.classList.remove('active');
                    if (customerGiftUrl) window.location.href = customerGiftUrl;
                    else window.open(waLink, '_blank');
                };
            }
        }
        successModal.classList.add('active');
    }
    const checkoutModal = document.getElementById('checkoutModal');
    if (checkoutModal) checkoutModal.classList.remove('active');
    document.body.style.overflow = 'hidden';

    // --- Extraer precio ---
    const price = parsePlanPrice(dataForm.plan);

    // --- Dispatch analytics event ---
    document.dispatchEvent(new CustomEvent('corazoncodigo:order-completed', {
        detail: { orderId: order.id, price, plan: dataForm.plan }
    }));

    // Affiliate attribution is intentionally paused until its public
    // read/write path is replaced by token-scoped server RPCs.

    // Email notification is disabled until it is invoked by a trusted server-side event.

    // Affiliate account creation will be re-enabled after server-side RPC migration.

    // --- Toast de confirmación ---
    if (typeof showToast === 'function') {
        showToast(
            '¡Pedido registrado! 💜',
            'Usa el enlace corto de tu regalo y envíanos el comprobante por WhatsApp.'
        );
    }
}

// -------------------------------------------------------
// Editor Visual Drag & Drop de Foto Flotante
// -------------------------------------------------------
document.addEventListener('DOMContentLoaded', () => {
    const chkFloat    = document.getElementById('chkUseFloatImg');
    const floatControls = document.getElementById('floatImgControls');

    if (chkFloat && floatControls) {
        chkFloat.addEventListener('change', (e) => {
            const container = document.getElementById('dynamicTextContainer');
            if (e.target.checked) {
                floatControls.style.display = 'block';
                initPhotoDragEditor();
                if (container) {
                    container.style.opacity = '0.3';
                    container.style.pointerEvents = 'none';
                }
            } else {
                floatControls.style.display = 'none';
                if (container) {
                    container.style.opacity = '1';
                    container.style.pointerEvents = 'auto';
                }
            }
        });
    }
});

// -------------------------------------------------------
// Actualizar preview de foto al pegar URL
// -------------------------------------------------------
function updatePhotoPreview() {
    const urlInput = document.getElementById('flImgUrl');
    if (!urlInput) return;
    const url = urlInput.value.trim();
    const img = document.getElementById('dragPhotoImg');
    const placeholder = document.getElementById('dragPhotoPlaceholder');
    if (!img || !placeholder) return;

    const isLocalBlobPreview = url.startsWith(`blob:${window.location.origin}/`);
    if (url && (url.startsWith('http') || url.startsWith('data:') || isLocalBlobPreview)) {
        img.src = url;
        img.style.display = 'block';
        placeholder.style.display = 'none';
        img.onerror = () => {
            img.style.display = 'none';
            placeholder.style.display = 'flex';
        };
    } else {
        img.style.display = 'none';
        placeholder.style.display = 'flex';
    }

    // Actualizar iframe en vivo — mostrar SOLO la plantilla limpia (sin la foto encima)
    // La foto pequeña arrastrable representa la posición, no se inyecta al iframe aquí
    const iframe = document.getElementById('livePreviewIframe');
    if (iframe && activeTemplateInfo && activeTemplateInfo.path && !iframe.src.includes(activeTemplateInfo.path)) {
        const params = new URLSearchParams();
        params.append('editorLivePreview', 'true');
        // Inyectar textos personalizados para que la plantilla se vea con el contenido real
        if (activeTemplateInfo.editableTexts) {
            activeTemplateInfo.editableTexts.forEach(field => {
                const el = document.getElementById(`dyn_${field.id}`);
                if (el && el.value.trim()) params.append(`txt_${field.id}`, el.value.trim());
            });
        }
        iframe.src = activeTemplateInfo.path + '?' + params.toString();
    }

    // Actualizar el fondo del canvas según la plantilla activa
    if (activeTemplateInfo) {
        const canvas = document.getElementById('photoPositionCanvas');
        if (canvas) canvas.style.backgroundColor = activeTemplateInfo.color || '#0a0a20';
        const label = document.getElementById('canvasTemplateName');
        if (label) label.innerText = '📱 ' + (activeTemplateInfo.name || 'Previsualización');
    }
}
window.updatePhotoPreview = updatePhotoPreview;

// -------------------------------------------------------
// Resize del elemento arrastrable según slider
// -------------------------------------------------------
function resizeDraggablePhoto(value) {
    const el = document.getElementById('draggablePhoto');   // ID corregido
    const canvas = document.getElementById('photoPositionCanvas');
    const label = document.getElementById('flImgSLabel');
    if (!el || !canvas) return;

    const canvasW = canvas.offsetWidth;
    const canvasH = canvas.offsetHeight;
    const sizeValue = parseInt(value);
    // Convertir el % de tamaño a píxeles relativos al canvas
    const sizePx = Math.round((sizeValue / 100) * Math.min(canvasW, canvasH));
    el.style.width  = sizePx + 'px';
    el.style.height = sizePx + 'px';
    if (label) label.innerText = value + '%';

    // Actualizar el valor oculto
    const inp = document.getElementById('flImgS');
    if (inp) inp.value = value;
}
window.resizeDraggablePhoto = resizeDraggablePhoto;

// -------------------------------------------------------
// Scrub (Adelantar) el tiempo en vivo en el Iframe
// -------------------------------------------------------
function scrubLivePreview(value) {
    const label = document.getElementById('flImgTLabel');
    if (label) label.innerText = value == 0 ? 'Inicio' : value + 's';
    
    // Obtener el Iframe en vivo y enviarle la señal con el tiempo en segundos
    const iframe = document.getElementById('livePreviewIframe');
    if (iframe && iframe.contentWindow) {
        iframe.contentWindow.postMessage({ type: 'CORAZON_SCRUB_TIME', timeSeconds: parseInt(value) }, '*');
    }
}
window.scrubLivePreview = scrubLivePreview;

// -------------------------------------------------------
// Inicializar el editor drag-and-drop del canvas
// -------------------------------------------------------
function initPhotoDragEditor() {
    const canvas   = document.getElementById('photoPositionCanvas');
    const dragEl   = document.getElementById('draggablePhoto');   // ID correcto del HTML
    const inpX     = document.getElementById('flImgX');
    const inpY     = document.getElementById('flImgY');
    const posDisp  = document.getElementById('flPosDisplay');

    if (!canvas || !dragEl) return;
    if (dragEl._dragInitialized) return; // Evitar doble init
    dragEl._dragInitialized = true;

    // Colorear el canvas según la plantilla activa
    if (activeTemplateInfo) {
        canvas.style.backgroundColor = '#000'; // El iframe ya tiene el color o fondo de la plantilla
        const label = document.getElementById('canvasTemplateName');
        if (label) label.innerText = '📱 ' + (activeTemplateInfo.name || 'Vista Previa');

        // Renderizar el Iframe en vivo con los Textos Base si los hay
        const iframe = document.getElementById('livePreviewIframe');
        if (iframe && activeTemplateInfo.path) {
            let finalPath = activeTemplateInfo.path;
            let params = new URLSearchParams();
            if (activeTemplateInfo.editableTexts) {
                activeTemplateInfo.editableTexts.forEach(field => {
                    const el = document.getElementById(`dyn_${field.id}`);
                    if (el && el.value.trim()) params.append(`txt_${field.id}`, el.value.trim());
                });
            }
            const dateVal = document.getElementById('inpDate') ? document.getElementById('inpDate').value : '';
            if (dateVal) params.append('fecha', dateVal);
            
            // Indicar a personalizar.js que es un entorno de editor en vivo (para auto-start visual)
            params.append('editorLivePreview', 'true');
            
            const qs = params.toString();
            iframe.src = qs ? finalPath + '?' + qs : finalPath;
        }
    }

    let isDraggingPhoto = false;
    let offsetX = 0, offsetY = 0;

    function getPercent() {
        const rect   = canvas.getBoundingClientRect();
        const elRect = dragEl.getBoundingClientRect();
        const xPct = Math.round(((elRect.left + elRect.width  / 2 - rect.left) / rect.width)  * 100);
        const yPct = Math.round(((elRect.top  + elRect.height / 2 - rect.top)  / rect.height) * 100);
        return { x: Math.max(0, Math.min(100, xPct)), y: Math.max(0, Math.min(100, yPct)) };
    }

    function updateCoords() {
        const { x, y } = getPercent();
        if (inpX) inpX.value = x;
        if (inpY) inpY.value = y;
        if (posDisp) {
            const quadrant = x < 33 ? 'Izquierda' : x > 66 ? 'Derecha' : 'Centro';
            const vQuadrant = y < 33 ? 'Arriba' : y > 66 ? 'Abajo' : 'Medio';
            posDisp.innerText = `${quadrant}-${vQuadrant} (${x}%, ${y}%)`;
        }
    }

    function onMouseDown(e) {
        e.preventDefault();
        isDraggingPhoto = true;
        const rect = dragEl.getBoundingClientRect();
        const clientX = e.touches ? e.touches[0].clientX : e.clientX;
        const clientY = e.touches ? e.touches[0].clientY : e.clientY;
        offsetX = clientX - rect.left - rect.width  / 2;
        offsetY = clientY - rect.top  - rect.height / 2;
        dragEl.style.cursor   = 'grabbing';
        dragEl.style.boxShadow = '0 8px 40px rgba(6,182,212,0.6)';
        dragEl.style.borderColor = 'rgba(6,182,212,0.9)';
    }

    function onMouseMove(e) {
        if (!isDraggingPhoto) return;
        const canvasRect = canvas.getBoundingClientRect();
        const clientX = e.touches ? e.touches[0].clientX : e.clientX;
        const clientY = e.touches ? e.touches[0].clientY : e.clientY;
        const halfW = dragEl.offsetWidth  / 2;
        const halfH = dragEl.offsetHeight / 2;

        let newX = clientX - canvasRect.left - offsetX - halfW;
        let newY = clientY - canvasRect.top  - offsetY - halfH;

        // Contener dentro del canvas
        newX = Math.max(-halfW, Math.min(canvasRect.width  - halfW, newX));
        newY = Math.max(-halfH, Math.min(canvasRect.height - halfH, newY));

        dragEl.style.left      = (newX + halfW) + 'px';
        dragEl.style.top       = (newY + halfH) + 'px';
        dragEl.style.transform = 'translate(-50%, -50%)';
        updateCoords();
    }

    function onMouseUp() {
        if (!isDraggingPhoto) return;
        isDraggingPhoto = false;
        dragEl.style.cursor    = 'grab';
        dragEl.style.boxShadow = '0 4px 20px rgba(0,0,0,0.5)';
        dragEl.style.borderColor = 'rgba(255,255,255,0.5)';
    }

    // Click en el canvas para reposicionar directamente
    canvas.addEventListener('click', (e) => {
        if (isDraggingPhoto) return;
        const rect = canvas.getBoundingClientRect();
        const x = e.clientX - rect.left;
        const y = e.clientY - rect.top;
        dragEl.style.left  = x + 'px';
        dragEl.style.top   = y + 'px';
        dragEl.style.transform = 'translate(-50%, -50%)';
        updateCoords();
    });

    dragEl.addEventListener('mousedown',  onMouseDown);
    dragEl.addEventListener('touchstart', onMouseDown, { passive: false });
    window.addEventListener('mousemove',  onMouseMove);
    window.addEventListener('touchmove',  onMouseMove, { passive: false });
    window.addEventListener('mouseup',    onMouseUp);
    window.addEventListener('touchend',   onMouseUp);

    // Trigger inicial para actualizar valores
    updateCoords();
}
window.initPhotoDragEditor = initPhotoDragEditor;

// -------------------------------------------------------
// Lógica de Subida de Archivos (Drag & Drop desde PC / Click)
// -------------------------------------------------------
document.addEventListener('DOMContentLoaded', () => {
    const fileInput = document.getElementById('inpLocalPhoto');
    const dragEl = document.getElementById('draggablePhoto');
    const dragDropOverlay = document.getElementById('dragDropOverlay');
    const canvas = document.getElementById('photoPositionCanvas');
    const dragPhotoIcon = document.getElementById('dragPhotoIcon');
    const dragPhotoText = document.getElementById('dragPhotoText');

    if (!fileInput || !dragEl || !canvas) return;

    // Doble clic en la caja flotante para seleccionar archivo en cualquier momento
    dragEl.addEventListener('dblclick', (e) => {
        e.stopPropagation();
        fileInput.click();
    });

    // Si la caja no tiene imagen, incluso un clic sencillo permite abrir el input
    dragEl.addEventListener('click', (e) => {
        const placeholderVisible = document.getElementById('dragPhotoPlaceholder').style.display !== 'none';
        if (placeholderVisible) {
            fileInput.click();
        }
    });

    // Eventos visuales de drag over THE ENTIRE CANVAS
    canvas.addEventListener('dragover', (e) => {
        e.preventDefault();
        if (e.dataTransfer.types.includes('Files')) {
            dragDropOverlay.style.display = 'flex';
            canvas.style.borderColor = 'var(--accent-fuchsia)';
        }
    });

    canvas.addEventListener('dragleave', (e) => {
        e.preventDefault();
        dragDropOverlay.style.display = 'none';
        canvas.style.borderColor = 'rgba(6,182,212,0.5)';
    });

    canvas.addEventListener('drop', (e) => {
        e.preventDefault();
        dragDropOverlay.style.display = 'none';
        canvas.style.borderColor = 'rgba(6,182,212,0.5)';

        if (e.dataTransfer.files && e.dataTransfer.files.length > 0) {
            handleFileUpload(e.dataTransfer.files[0]);
        }
    });

    fileInput.addEventListener('change', (e) => {
        if (e.target.files && e.target.files.length > 0) {
            handleFileUpload(e.target.files[0]);
        }
    });

    const floatingUrlInput = document.getElementById('flImgUrl');
    if (floatingUrlInput) {
        floatingUrlInput.addEventListener('input', () => {
            // Typing/pasting a different URL replaces any previously uploaded private photo.
            dataForm.flImgStorageRef = null;
            if (dataForm.flImgPreviewUrl) {
                URL.revokeObjectURL(dataForm.flImgPreviewUrl);
                dataForm.flImgPreviewUrl = null;
            }
        });
    }

    async function handleFileUpload(file) {
        const allowedImageTypes = {
            'image/jpeg': 'jpg',
            'image/png': 'png',
            'image/webp': 'webp',
            'image/gif': 'gif'
        };
        if (!Object.prototype.hasOwnProperty.call(allowedImageTypes, file.type)) {
            alert('Formato no permitido. Usa JPG, PNG, WEBP o GIF.');
            return;
        }

        // Límite de experiencia de usuario; Storage aplica el mismo límite.

        if (file.size > 5 * 1024 * 1024) {
            alert('La imagen es demasiado pesada. El límite es de 5MB por favor.');
            return;
        }

        // Guardar estado original
        const originalIcon = dragPhotoIcon.className;
        const originalText = dragPhotoText.innerHTML;

        dragPhotoIcon.className = "fa-solid fa-spinner fa-spin";
        dragPhotoText.innerHTML = "Subiendo...<br><span style='font-size:0.55rem;'>Por favor espera</span>";
        
        try {
            if (!window.db) throw new Error("Base de datos Supabase no iniciada.");

            const ext = allowedImageTypes[file.type];
            const uploadId = window.crypto?.randomUUID
                ? window.crypto.randomUUID()
                : (() => {
                    if (!window.crypto?.getRandomValues) throw new Error('Este navegador no permite subir fotos de forma segura.');
                    const bytes = window.crypto.getRandomValues(new Uint8Array(16));
                    bytes[6] = (bytes[6] & 0x0f) | 0x40;
                    bytes[8] = (bytes[8] & 0x3f) | 0x80;
                    const hex = Array.from(bytes, byte => byte.toString(16).padStart(2, '0')).join('');
                    return `${hex.slice(0, 8)}-${hex.slice(8, 12)}-${hex.slice(12, 16)}-${hex.slice(16, 20)}-${hex.slice(20)}`;
                })();
            const fileName = `gift_photo_${uploadId}.${ext}`;

            // New customer uploads go to a private bucket. Only the gift-token
            // delivery function may issue short-lived read URLs.
            const { data, error } = await window.db.storage
                .from('gift_photos_private')
                .upload(fileName, file, { cacheControl: '3600', upsert: false, contentType: file.type });

            if (error) throw error;

            dataForm.flImgStorageRef = `storage://gift_photos_private/${data.path || fileName}`;
            if (dataForm.flImgPreviewUrl) URL.revokeObjectURL(dataForm.flImgPreviewUrl);
            dataForm.flImgPreviewUrl = URL.createObjectURL(file);

            // Keep a local-only preview. This blob URL is never persisted to the order.
            const urlInput = document.getElementById('flImgUrl');
            if (urlInput) {
                urlInput.value = dataForm.flImgPreviewUrl;
                if (typeof window.updatePhotoPreview === 'function') {
                    window.updatePhotoPreview();
                }
            }

            // Éxito
            dragPhotoIcon.className = "fa-solid fa-check";
            dragPhotoText.innerHTML = "Lista<br><span style='font-size:0.55rem;opacity:0.8;'>Doble clic para cambiar</span>";

            // Se devolverá a ocultar placeholder cuando `updatePhotoPreview` ejecute,
            // si la imagen se procesa bien. 
            setTimeout(() => {
                dragPhotoIcon.className = originalIcon;
            }, 3000);

        } catch (err) {
            console.error(err);
            alert("Error al subir la imagen a Supabase (Revisa si el bucket existe): " + err.message);
            dragPhotoIcon.className = "fa-solid fa-triangle-exclamation";
            dragPhotoText.innerHTML = "Fallo subida<br><span style='font-size:0.55rem;'>Reintenta</span>";
            setTimeout(() => {
                dragPhotoIcon.className = originalIcon;
                dragPhotoText.innerHTML = originalText;
            }, 3000);
        }
    }
});
