/**
 * CorazónCódigo — Inicializador Principal
 * Reemplaza main.js (bloqueado por el sistema)
 * Orquesta todos los módulos en el orden correcto.
 */

document.addEventListener('DOMContentLoaded', () => {

    // 1. Renderizar catálogo. Las campañas QR pueden abrirlo filtrado por categoría.
    const pageParams = new URLSearchParams(window.location.search);
    const normalizeCategory = value => String(value || '')
        .trim()
        .normalize('NFD')
        .replace(/[\u0300-\u036f]/g, '')
        .toLowerCase();
    const requestedCategory = normalizeCategory(pageParams.get('categoria') || pageParams.get('category'));
    const categoryAlias = requestedCategory === 'free' ? 'gratis' : requestedCategory;
    const initialFilterButton = Array.from(document.querySelectorAll('.filter-btn'))
        .find(button => normalizeCategory(button.dataset.filter || button.dataset.cat || 'all') === categoryAlias);
    const initialFilter = initialFilterButton
        ? (initialFilterButton.dataset.filter || initialFilterButton.dataset.cat || 'all')
        : 'all';

    if (typeof renderCatalog === 'function') {
        renderCatalog(initialFilter);
        document.querySelectorAll('.filter-btn').forEach(button => {
            const isActive = button === initialFilterButton
                || (!initialFilterButton && normalizeCategory(button.dataset.filter || button.dataset.cat || 'all') === 'all');
            button.classList.toggle('active', isActive);
            button.setAttribute('aria-pressed', String(isActive));
        });
        // Inyectar thumbnails canvas (lazy)
        setTimeout(() => {
            if (typeof injectThumbnails === 'function') injectThumbnails();
        }, 200);
    }

    if (window.CampaignAnalytics) {
        window.CampaignAnalytics.track('catalog_view', { once: true });
    }

    // 2. Inicializar el sistema de UI (modales, toasts, scroll, etc.)
    if (typeof initUI === 'function') initUI();

    // 3. Filtros de catálogo
    document.querySelectorAll('.filter-btn').forEach(btn => {
        btn.addEventListener('click', () => {
            document.querySelectorAll('.filter-btn').forEach(button => {
                const isActive = button === btn;
                button.classList.toggle('active', isActive);
                button.setAttribute('aria-pressed', String(isActive));
            });
            const filter = btn.dataset.filter || btn.dataset.cat || 'all';
            if (typeof renderCatalog === 'function') {
                renderCatalog(filter);
                setTimeout(() => {
                    if (typeof injectThumbnails === 'function') injectThumbnails();
                }, 200);
            }
        });
    });

    // 4. Navbar scroll effect
    const navbar = document.querySelector('.navbar');
    if (navbar) {
        const handleScroll = () => {
            navbar.classList.toggle('scrolled', window.scrollY > 50);
        };
        window.addEventListener('scroll', handleScroll, { passive: true });
    }

    // 5. Scroll to top button
    const scrollTopBtn = document.getElementById('scrollTop');
    if (scrollTopBtn) {
        window.addEventListener('scroll', () => {
            scrollTopBtn.classList.toggle('visible', window.scrollY > 400);
        }, { passive: true });
    }

    // 6. Hamburger mobile menu
    const hamburger = document.getElementById('hamburgerBtn');
    const mobileMenu = document.getElementById('mobileMenu');
    if (hamburger && mobileMenu) {
        hamburger.addEventListener('click', () => {
            mobileMenu.classList.toggle('open');
            hamburger.classList.toggle('open');
        });
        // Cerrar al hacer clic en enlace
        mobileMenu.querySelectorAll('.mobile-nav-link').forEach(link => {
            link.addEventListener('click', () => {
                mobileMenu.classList.remove('open');
                hamburger.classList.remove('open');
            });
        });
    }

    // 7. Reveal on scroll (animaciones de entrada)
    const revealObserver = new IntersectionObserver((entries) => {
        entries.forEach(entry => {
            if (entry.isIntersecting) {
                entry.target.classList.add('revealed');
                revealObserver.unobserve(entry.target);
            }
        });
    }, { threshold: 0.1 });
    document.querySelectorAll('.reveal').forEach(el => revealObserver.observe(el));

    // 8. Contador animado de estadísticas
    const statRegalos = document.getElementById('statRegalos');
    if (statRegalos) {
        const target = 1240;
        let count = 0;
        const step = Math.ceil(target / 60);
        const interval = setInterval(() => {
            count = Math.min(count + step, target);
            statRegalos.childNodes[0].textContent = count.toLocaleString();
            if (count >= target) clearInterval(interval);
        }, 30);
    }

    // 9. Inicializar tracking si se navega a #mis-pedidos
    const maybInitTracking = () => {
        if (window.location.hash === '#mis-pedidos' && typeof initTracking === 'function') {
            initTracking();
        }
    };
    maybInitTracking();
    window.addEventListener('hashchange', maybInitTracking);

    // 10. Splash screen: ocultar después de que los scripts carguen
    const splash = document.getElementById('splashScreen');
    if (splash) {
        setTimeout(() => {
            splash.style.opacity = '0';
            splash.style.transition = 'opacity 0.5s ease';
            setTimeout(() => splash.style.display = 'none', 500);
        }, 800);
    }
    // 11. Compatibilidad de enlaces antiguos: abrir el producto en el checkout seguro.
    const requestedCheckoutId = pageParams.get('checkout');
    if (requestedCheckoutId) {
        const checkoutTemplate = Array.isArray(catalogData)
            ? catalogData.find(item => item.id === requestedCheckoutId)
            : null;
        if (checkoutTemplate && typeof openCheckoutWizard === 'function') {
            activeTemplateInfo = checkoutTemplate;
            window.setTimeout(() => openCheckoutWizard(checkoutTemplate.name), splash ? 1350 : 0);
        } else if (typeof window.showToast === 'function') {
            window.showToast('Regalo no disponible', 'Selecciona una experiencia del catálogo para continuar.');
        }
    }

    // 12. Exit Intent (Retener abandono en Desktop)
    let exitIntentShown = false;
    document.addEventListener('mouseleave', (e) => {
        if (e.clientY < 0 && !exitIntentShown) {
            exitIntentShown = true;
            if (typeof window.openBotWizard === 'function') {
                if (window.showToast) {
                    window.showToast("🎁 ¡Espera un segundo!", "Tenemos plantillas desde $1.50 o usa la prueba gratis de 24h.");
                }
            }
        }
    });

});
