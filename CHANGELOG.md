# Historial de cambios — CorazónCódigo

## Cierre de código — 6 de diciembre de 2026

### Integración y revisión
- Los PR #4–#13 están integrados en `main`. PR #5 restauró los recursos visuales de Boulevard Pareja; PR #7 añadió el control de miniaturas; PR #9 agregó la prueba del QR; PR #11 incorporó E2E de navegador y PR #13 amplió la cobertura móvil.
- La documentación quedó alineada en PR #6, #8, #10 y #12.
- `main` apunta a `4ff4ea399fa4d8f624b63547394ee241cbfcfac9`.
- Quality checks #940 pasó: 65 archivos JavaScript, 10 bloques inline en 46 HTML, 141 recursos locales, 31 miniaturas, 59/59 pruebas Node, 6/6 E2E, ambas Edge Functions verificadas con Deno 2 y replay SQL 004–011 en PostgreSQL 17.
- GitHub Pages #96 terminó correctamente; el dominio personalizado y los recorridos conectados a servicios reales siguen pendientes.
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
