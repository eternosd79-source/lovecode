// ============================================================
// CORAZÓNCÓDIGO — ASISTENTE RÁPIDO (Bot Flow)
// Flujo simplificado de 3 pasos para adultos
// ============================================================

const botModal = document.getElementById('botModal');
const btnCloseBot = document.getElementById('btnCloseBot');
const btnBotComprar = document.getElementById('btnBotComprar');
const btnTriggerFile = document.getElementById('btnTriggerFile');
const botFotoFile = document.getElementById('botFotoFile');
const botFotoName = document.getElementById('botFotoName');
const botLoading = document.getElementById('botLoading');
const botLoadingText = document.getElementById('botLoadingText');
const btnSwitchAdvanced = document.getElementById('btnSwitchAdvanced');

let currentBotTemplate = null;

function parsePlanPrice(planLabel) {
    if (typeof planLabel !== 'string') return 0;
    const match = planLabel.match(/\$([0-9]+(?:[.,][0-9]+)?)/);
    if (!match) return 0;
    return Number.parseFloat(match[1].replace(',', '.')) || 0;
}

// Mostrar modal del flujo Asistente
function openBotWizard(templateName) {
    if (typeof activeTemplateInfo !== 'undefined' && activeTemplateInfo) {
        currentBotTemplate = activeTemplateInfo;
    } else if (typeof catalogData !== 'undefined') {
        currentBotTemplate = catalogData.find(x => x.name === templateName);
    }
    
    // Limpiar campos previos
    document.getElementById('botDestino').value = '';
    document.getElementById('botMensaje').value = '';
    botFotoFile.value = '';
    botFotoName.style.display = 'none';
    botFotoName.innerText = '';
    botLoading.style.display = 'none';
    
    // Configurar plan por defecto
    const selectPlan = document.getElementById('botPlanSelect');
    if (currentBotTemplate && currentBotTemplate.badge.includes('Gratis')) {
        selectPlan.value = "Demo Gratis ($0)";
    } else {
        selectPlan.value = "Básico ($1.50)";
    }
    
    // Setear variable de datos para integrarse con checkout (para compatibilidad de backend)
    if (typeof dataForm !== 'undefined') {
        dataForm.template = currentBotTemplate ? currentBotTemplate.name : templateName;
    }

    // Dispatch analytics event
    document.dispatchEvent(new CustomEvent('corazoncodigo:botflow-opened', {
        detail: { templateName }
    }));

    if (botModal) botModal.classList.add('active');
    document.body.style.overflow = 'hidden';
}

// Cerrar Bot Modal
if (btnCloseBot) {
    btnCloseBot.addEventListener('click', () => {
        if (botModal) botModal.classList.remove('active');
        document.body.style.overflow = 'auto';
    });
}

// Botón para ir al Modo Avanzado
if (btnSwitchAdvanced) {
    btnSwitchAdvanced.addEventListener('click', () => {
        if (botModal) botModal.classList.remove('active');
        if (typeof openCheckoutWizard === 'function' && currentBotTemplate) {
            openCheckoutWizard(currentBotTemplate.name);
        }
    });
}

// Interacción para subir archivo ocultando el feo input
if (btnTriggerFile && botFotoFile) {
    btnTriggerFile.addEventListener('click', (e) => {
        e.preventDefault();
        if (navigator.vibrate) navigator.vibrate(30);
        botFotoFile.click();
    });
    
    botFotoFile.addEventListener('change', (e) => {
        if (e.target.files && e.target.files[0]) {
            botFotoName.innerText = `🖼️ Foto cargada: ${e.target.files[0].name}`;
            botFotoName.style.display = 'block';
            btnTriggerFile.style.borderColor = '#10b981';
            btnTriggerFile.style.color = 'white';
            btnTriggerFile.style.background = '#10b981';
            btnTriggerFile.innerHTML = '<i class="fa-solid fa-check"></i> Foto lista';
        }
    });
}

// SUBIDA REAL A SUPABASE STORAGE Y CREACIÓN DE ORDEN
if (btnBotComprar) {
    btnBotComprar.addEventListener('click', async () => {
        if (navigator.vibrate) navigator.vibrate([30, 50, 30]);
        if (!currentBotTemplate) {
            if (window.showToast) window.showToast("Error", "No se detectó la plantilla elegida."); else alert("No se detectó la plantilla elegida.");
            return;
        }

        const destino = document.getElementById('botDestino').value.trim();
        const mensaje = document.getElementById('botMensaje').value.trim();
        const planSeleccionado = document.getElementById('botPlanSelect').value;
        const file = botFotoFile.files[0];
        
        if (!destino || !mensaje) {
            if (window.showToast) window.showToast("Datos incompletos", "Por favor, ingresa el destinatario y una dedicatoria."); else alert("Por favor, ingresa el destinatario y una dedicatoria.");
            return;
        }

        if (file) {
            const validTypes = ['image/jpeg', 'image/png', 'image/webp', 'image/gif'];
            if (!validTypes.includes(file.type)) {
                if (window.showToast) window.showToast("Archivo no válido", "Solo se permiten imágenes (JPG, PNG, WEBP, GIF)."); else alert("Solo se permiten imágenes.");
                return;
            }
            if (file.size > 5 * 1024 * 1024) {
                if (window.showToast) window.showToast("Imagen muy pesada", "El tamaño máximo de la foto es de 5MB."); else alert("El tamaño máximo es 5MB.");
                return;
            }
        }

        // Mostrar Loading
        btnBotComprar.disabled = true;
        btnBotComprar.style.opacity = '0.5';
        botLoading.style.display = 'block';
        botLoadingText.innerText = file ? 'Subiendo imagen a los servidores...' : 'Procesando tu pedido mágico...';

        let imagenPrivadaRef = null;

        // Subir foto al Bucket de Supabase
        if (file && window.db) {
            try {
                const allowedImageTypes = {
                    'image/jpeg': 'jpg',
                    'image/png': 'png',
                    'image/webp': 'webp',
                    'image/gif': 'gif'
                };
                const ext = allowedImageTypes[file.type];
                if (!ext || file.size > 5 * 1024 * 1024) {
                    throw new Error('La imagen debe ser JPG, PNG, WEBP o GIF y no superar 5 MB.');
                }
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
                const { data, error } = await window.db.storage.from('gift_photos_private').upload(fileName, file, {
                    cacheControl: '3600',
                    upsert: false,
                    contentType: file.type
                });
                
                if (error) {
                    throw new Error(error.message);
                }

                // Keep only an opaque path. The delivery function signs it after validating the gift token.
                imagenPrivadaRef = `storage://gift_photos_private/${data.path || fileName}`;
                botLoadingText.innerText = 'Foto privada lista. Creando tu regalo...';
                
            } catch (err) {
                console.error("Error al subir imagen:", err);
                btnBotComprar.disabled = false;
                btnBotComprar.style.opacity = '1';
                botLoading.style.display = 'none';
                if (window.showToast) window.showToast("No se pudo subir la foto", err.message || "Intenta con otra imagen.");
                else alert(err.message || "No se pudo subir la foto. Inténtalo nuevamente.");
                return;
            }
        }

        try {
        // Normalize the simplified wizard labels to the server-approved plan catalog.
        const planMap = {
            'Demo Gratis ($0)': 'Gratis ($0, Solo demo 24h)',
            'Básico ($1.50)': 'Básico ($1.50, 2 semanas)',
            'Con Fotos ($3.00)': 'Con Fotos ($3, 2.5 mes., Fotos)',
            'Premium ($5.00)': 'Premium ($5, 6 mes., Fotos/Música)',
            'Ultra Premium ($14.99)': 'Ultra Premium ($14.99, 6 mes., Fotos/Música/Código)'
        };
        const securePlanName = planMap[planSeleccionado];
        if (!securePlanName) {
            throw new Error('El plan seleccionado no está disponible. Actualiza la página e inténtalo de nuevo.');
        }

        if (!window.db) {
            throw new Error('No hay conexión segura con el servicio de pedidos. Inténtalo nuevamente.');
        }

        dataForm.destino = destino;
        dataForm.message = mensaje;
        dataForm.plan = securePlanName;
        dataForm.template = currentBotTemplate.name;
        dataForm.flImgStorageRef = imagenPrivadaRef;
        dataForm.flImg = null;
        if (imagenPrivadaRef) {
            dataForm.flS = "50";
            dataForm.flX = "50";
            dataForm.flY = "50";
            dataForm.flT = "5";
        }

        botLoadingText.innerText = 'Creando tu pedido de forma segura...';
        if (botModal) botModal.classList.remove('active');

        const { data: templateResult, error: templateError } = await window.db
            .from('templates')
            .select('id')
            .eq('slug', currentBotTemplate.id)
            .maybeSingle();
        if (templateError) throw templateError;

        const dynamicTexts = {
            message: mensaje,
            title: 'Para ' + destino,
            ultra_benefit: 'zip'
        };
        if (imagenPrivadaRef) {
            dynamicTexts.flImgStorage = imagenPrivadaRef;
            dynamicTexts.flS = "50";
            dynamicTexts.flX = "50";
            dynamicTexts.flY = "50";
            dynamicTexts.flT = "5";
        }

        const { data: createdOrder, error: createError } = await window.db.rpc('create_order_secure', {
            p_customer_name: destino,
            p_target_name: destino,
            p_plan_name: securePlanName,
            p_template_slug: currentBotTemplate.id,
            p_template_name: currentBotTemplate.name,
            p_template_id: templateResult?.id || null,
            p_custom_date: null,
            p_custom_message: mensaje,
            p_photo_urls: [],
            p_music_url: null,
            p_music_start: 0,
            p_music_duration: 30,
            p_dynamic_texts: dynamicTexts,
            p_promo_code: null
        });

        if (createError) throw createError;
        if (!createdOrder?.id || !createdOrder?.tracking_token) {
            throw new Error('El servidor no devolvió un pedido válido.');
        }

        if (typeof processFinalOrder === 'function') {
            processFinalOrder(createdOrder);
        } else {
            throw new Error('No se pudo abrir la confirmación del pedido. Contacta a soporte.');
        }
        } catch (finalError) {
            console.error("Error final", finalError);
            if (window.showToast) window.showToast("Error", "No pudimos registrar tu orden: " + finalError.message); else alert("No pudimos registrar tu orden: " + finalError.message);
        } finally {
            // Restore Modal UI
            btnBotComprar.disabled = false;
            btnBotComprar.style.opacity = '1';
            botLoading.style.display = 'none';
        }
    });
}
