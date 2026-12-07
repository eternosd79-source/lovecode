# Historial de cambios — CorazónCódigo

## Cierre de código — 6 de diciembre de 2026

### Integración y revisión
- Los PR #4–#22 están integrados en `main`. PR #5 restauró recursos de Boulevard Pareja; PR #7 validó miniaturas; PR #9 probó el QR; PR #11 incorporó Playwright; PR #13 y #15 reforzaron móvil y accesibilidad; PR #17 añadió pruebas unitarias del Service Worker; PR #20 añadió dos E2E reales offline en Chromium; PR #21 fijó acciones GitHub por SHA; PR #22 añadió SEO/PWA.
- El commit de código validado es `6d34d5ead5623632dadc9d5b7d73c27e5bb5d5d0`.
- Quality checks #991 pasó en `main`: 67 archivos JavaScript, 12 bloques inline en 46 HTML, 143 recursos locales, 31 miniaturas, 63/63 pruebas Node, 9/9 E2E, ambas Edge Functions verificadas con Deno 2 y replay SQL 004–011 en PostgreSQL 17.
- PR #17 añadió cuatro pruebas unitarias aisladas del Service Worker; PR #20 añadió dos E2E en Chromium que verifican administración privada 503/no-store sin conexión y app shell público offline.
- La suite de nueve E2E cubre catálogo, QR, filtros, checkout, navegación móvil accesible, matriz 320–1440 px y comportamiento real del Service Worker offline.
- GitHub Pages #104 terminó correctamente y el build de Cloudflare Workers pasó; la verificación DNS/TLS del dominio personalizado y los recorridos conectados a servicios reales siguen pendientes.
- La instancia Supabase real no fue modificada y no se desplegaron Edge Functions.

### Seguridad y pedidos
- Se corrigen migraciones históricas 004/005/006/007 para evitar colisiones de políticas y cambios incompatibles de firma de funciones.
- La migración 008 aplica HMAC rate limiting server-side a creación de pedidos y validación de cupones.
- La migración 011 agrega un límite de solicitudes a la entrega pública de regalos y protege la expiración de los enlaces aunque el cron se retrase.
- Los contadores de rate limit no almacenan IP en texto claro y no se exponen a roles del navegador.
- Los tokens de seguimiento y regalo permanecen separados.

### Fotos y entrega
- Las nuevas fotos se guardan en el bucket privado gift_photos_private.
- La función get-gift-content valida el token del regalo y genera URLs firmadas de corta duración.
- Los enlaces ZIP Ultra se entregan mediante RPC administrativa y no se exponen en respuestas públicas.

### PWA y calidad
- El Service Worker precarga solo el app shell público y soporta instalación en un dominio raíz o una subruta.
- Los documentos dinámicos y privados no se guardan en Cache Storage.
- El escáner valida recursos locales de todas las páginas HTML y omite referencias comentadas.
- La CI utiliza PostgreSQL 17 y comprueba ambas funciones Edge con Deno 2.

## Integración inicial — 4 de diciembre de 2026

- La creación de pedidos valida planes, precios y promociones desde el servidor.
- El seguimiento privado usa un token distinto del enlace público para compartir un regalo.
- Las tablas sensibles se protegen con RLS y las operaciones administrativas usan RPCs con comprobación de rol.
- El QR general usa ?promo=regalo, ofrece una experiencia gratuita de 24 horas y no guarda atribución personal.
- El programa de afiliados permanece pausado hasta contar con RPCs seguras.
- La confirmación de pagos continúa siendo manual; no se ha activado un webhook firmado.

## Estado y alcance

CorazónCódigo incluye catálogo, personalización, checkout, gestión administrativa, seguimiento privado, regalos compartibles, fotos privadas para nuevos pedidos y una promoción general mediante QR. El plan Supabase debe permanecer Free.

La etapa final sigue siendo reconciliar y aplicar las migraciones en la instancia real con backup y rollback, desplegar las funciones, probar el flujo E2E y verificar producción. No declarar el proyecto listo para producción antes de completar esa etapa.
