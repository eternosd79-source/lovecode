// =====================================================
// COVER GIRL — Lógica principal
// Fase 1: Terminal → Fase 2: Portada de Revista
// =====================================================

// ---- CONFIG PERSONALIZABLE ----
// El nombre se sobreescribe desde personalizar.js vía data.target_name
let NOMBRE_ELLA = 'Mi Amor';

// ---- TEXTOS DE LA TERMINAL (Inspirados en la canción, en español) ----
// Cada objeto puede tener: text, clase, delay (ms de pausa ANTES de esta línea), pauseAfter
const TERMINAL_SCRIPT = [
    { text: '> Iniciando sistema de reconocimiento...', clase: 't-prompt', delay: 0 },
    { text: '> Cargando módulo: espejo_real.exe', clase: 't-info', delay: 300 },
    { text: '[OK] Módulo cargado correctamente.', clase: 't-success', delay: 200 },
    { text: '', clase: '', delay: 150 },

    { text: '> Escaneando perfil emocional...', clase: 't-prompt', delay: 200 },
    { text: '[ALERTA] Se detectaron niveles de inseguridad elevados.', clase: 't-warning', delay: 400 },
    { text: '  > Razón registrada: "No me veo bonita en el espejo."', clase: 't-warning', delay: 300 },
    { text: '  > Razón registrada: "Pienso que no soy suficiente."', clase: 't-warning', delay: 300 },
    { text: '  > Razón registrada: "Me comparo con otras personas."', clase: 't-warning', delay: 300 },
    { text: '', clase: '', delay: 200 },

    { text: '> Aplicando corrección de perspectiva...', clase: 't-prompt', delay: 300 },
    { text: '[PATCH v1] "Ojalá pudieras ver lo que yo veo en ti."', clase: 't-gold', delay: 400 },
    { text: '[PATCH v2] "Para mí, cada día eres más hermosa."', clase: 't-gold', delay: 350 },
    { text: '[PATCH v3] "Las revistas se equivocan. Tú no."', clase: 't-gold', delay: 350 },
    { text: '', clase: '', delay: 200 },

    { text: '> Ejecutando análisis profundo: interior.core...', clase: 't-prompt', delay: 300 },
    { text: '  [SCAN] Corazón........................ PURO DE ORO ✓', clase: 't-success', delay: 400 },
    { text: '  [SCAN] Sonrisa........................ ÚNICO ORIGINAL ✓', clase: 't-success', delay: 300 },
    { text: '  [SCAN] Manera de ser.................. IRREPETIBLE ✓', clase: 't-success', delay: 300 },
    { text: '  [SCAN] Belleza interior............... BRILLA HACIA AFUERA ✓', clase: 't-success', delay: 300 },
    { text: '', clase: '', delay: 200 },

    { text: '> Calculando índice de belleza real...', clase: 't-prompt', delay: 400 },
    { text: '  ████████████████████████████████ 100%', clase: 't-info', delay: 600 },
    { text: '', clase: '', delay: 100 },
    { text: '[RESULTADO] Eres tan bonita que duele admitirlo.', clase: 't-love', delay: 400 },
    { text: '[RESULTADO] Eres la única que mueve mi mundo.', clase: 't-love', delay: 400 },
    { text: '', clase: '', delay: 300 },

    { text: '> Generando portada de revista personalizada...', clase: 't-prompt', delay: 500 },
    { text: '  Compilando colores ............. ✓', clase: 't-dim', delay: 350 },
    { text: '  Ajustando tipografías .......... ✓', clase: 't-dim', delay: 300 },
    { text: '  Colocando titular principal .... ✓', clase: 't-dim', delay: 300 },
    { text: '', clase: '', delay: 200 },
    { text: '▶ LISTO. Bienvenida a tu portada, Cover Girl. ❤️', clase: 't-love', delay: 600, pauseAfter: 1400 },
];

// ---- UTILIDADES ----
function sleep(ms) {
    return new Promise(r => setTimeout(r, ms));
}

function appendLine(text, clase = '') {
    const body = document.getElementById('terminal-body');
    const cursor = document.getElementById('typing-cursor');
    const span = document.createElement('span');
    span.classList.add('terminal-line');
    if (clase) span.classList.add(clase);
    span.textContent = text;
    body.insertBefore(span, cursor);
    body.scrollTop = body.scrollHeight;
}

async function typeText(text, clase, speed = 22) {
    const body = document.getElementById('terminal-body');
    const cursor = document.getElementById('typing-cursor');
    const span = document.createElement('span');
    span.classList.add('terminal-line');
    if (clase) span.classList.add(clase);
    body.insertBefore(span, cursor);

    for (let i = 0; i < text.length; i++) {
        span.textContent += text[i];
        body.scrollTop = body.scrollHeight;
        // Pequeña variación de velocidad para naturalidad
        await sleep(speed + Math.random() * 18);
    }
}

// ---- ANIMACIÓN DE PROGRESO ----
async function animateProgress(targetEl, totalMs = 600) {
    const steps = 32;
    const stepMs = totalMs / steps;
    const bar = '████████████████████████████████';
    for (let i = 0; i <= steps; i++) {
        const filled = Math.round((i / steps) * bar.length);
        const pct = Math.round((i / steps) * 100);
        targetEl.textContent = `  ${bar.substring(0, filled)}${'░'.repeat(bar.length - filled)} ${pct}%`;
        await sleep(stepMs);
    }
}

// ---- RUNNER PRINCIPAL ----
async function runTerminal() {
    const body = document.getElementById('terminal-body');
    const cursor = document.getElementById('typing-cursor');

    for (const step of TERMINAL_SCRIPT) {
        if (step.delay) await sleep(step.delay);

        if (step.text === '') {
            // Línea vacía
            const br = document.createElement('span');
            br.classList.add('terminal-line');
            br.innerHTML = '&nbsp;';
            body.insertBefore(br, cursor);
            continue;
        }

        // Línea de progreso especial
        if (step.text.includes('████') && step.text.includes('%')) {
            const span = document.createElement('span');
            span.classList.add('terminal-line');
            if (step.clase) span.classList.add(step.clase);
            span.textContent = '  ' + '░'.repeat(32) + ' 0%';
            body.insertBefore(span, cursor);
            await animateProgress(span, 700);
        } else {
            // Líneas normales con efecto de tipeo
            const speed = step.clase === 't-love' || step.clase === 't-gold' ? 28 : 18;
            await typeText(step.text, step.clase, speed);
        }

        if (step.pauseAfter) await sleep(step.pauseAfter);
    }

    // Lanzar transición a la revista
    await revealMagazine();
}

// ---- TRANSICIÓN A LA REVISTA ----
async function revealMagazine() {
    const terminal = document.getElementById('terminal-screen');
    const magazine = document.getElementById('magazine-screen');

    // Fade out de la terminal
    terminal.style.transition = 'opacity 1s ease, transform 1s ease';
    terminal.style.opacity = '0';
    terminal.style.transform = 'scale(0.97)';

    await sleep(900);
    terminal.classList.add('hidden');

    // Revelar portada de revista con animación espectacular
    magazine.classList.remove('hidden');
    magazine.style.opacity = '0';
    await sleep(50); // permite al browser pintar antes de animar
    magazine.style.transition = 'opacity 0.1s';
    magazine.style.opacity = '1';
    magazine.classList.add('reveal-active');
}

// ---- ACTUALIZAR NOMBRE EN REVISTA ----
function updateMagazineName(nombre) {
    document.querySelectorAll('.target-name').forEach(el => {
        el.textContent = nombre;
    });
    // Actualizar también en el texto de la terminal (si aún no se ejecutó)
    NOMBRE_ELLA = nombre;
}

// ---- PANTALLA INTRO → TERMINAL ----
function startExperience() {
    const intro = document.getElementById('introScreen');
    const terminal = document.getElementById('terminal-screen');

    intro.style.transition = 'opacity 0.6s ease';
    intro.style.opacity = '0';

    setTimeout(() => {
        intro.classList.add('hidden');
        terminal.classList.remove('hidden');
        runTerminal();
    }, 600);
}

// ---- EVENTO: Escuchar datos de personalización (compatibilidad con CC_Core) ----
document.addEventListener('cc:started', (e) => {
    const data = e.detail;
    if (data && (data.target_name || data.para)) {
        updateMagazineName(data.target_name || data.para);
    }
});

// ---- FOTO PERSONALIZADA: usar URL firmada entregada por la plataforma ----
document.addEventListener('cc:started', (event) => {
    const data = event.detail || {};
    const dynamicTexts = data.dynamic_texts && typeof data.dynamic_texts === 'object'
        ? data.dynamic_texts
        : {};
    const photoUrls = Array.isArray(data.photo_urls) ? data.photo_urls : [];
    const candidate = photoUrls.find(value => typeof value === 'string' && value.trim())
        || dynamicTexts.flImg;
    const photo = document.querySelector('.user-photo');
    if (!photo || typeof candidate !== 'string') return;

    try {
        const imageUrl = new URL(candidate, window.location.href);
        if (imageUrl.protocol !== 'https:' || imageUrl.username || imageUrl.password) return;
        photo.src = imageUrl.href;
        photo.referrerPolicy = 'no-referrer';
    } catch {
        // Keep the neutral preview image when the supplied URL is not valid.
    }
});

// ---- INIT ----
document.addEventListener('DOMContentLoaded', () => {
    document.getElementById('startBtn').addEventListener('click', startExperience);
});
