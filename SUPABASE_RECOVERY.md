# Recuperación segura de Supabase — CorazónCódigo

**Revisión:** 6 de diciembre de 2026 (hora de Ecuador)  
**Estado:** auditoría de solo lectura; no aplicar cambios remotos todavía.  
**Objetivo:** reconciliar el historial de migraciones con el esquema real sin perder pedidos ni romper enlaces de regalos, manteniendo Supabase Free.

## Estado actual confirmado

La auditoría de solo lectura del 6 de diciembre de 2026 confirma:

- Proyecto activo, PostgreSQL 17.6 y organización en plan Free. No se creó una rama ni un proyecto de staging.
- El ledger lista 002–011 y también 20260413215000. La migración base con versión temporal aparece después de las numeradas; la presencia de las versiones no demuestra que el orden histórico y todos sus efectos estén reconciliados. No ejecutar `supabase db push` ni repetir migraciones a ciegas.
- `public.orders` tiene RLS y los campos `tracking_token` y `gift_token`; los roles `anon` y `authenticated` no tienen acceso directo a esa tabla. La tabla heredada `public.Pedidos` también tiene RLS y no concede acceso directo a esos roles.
- Las vistas `affiliate_summary` y `orders_with_time_left` usan `security_invoker=true` y no son legibles directamente por `anon` ni `authenticated`.
- Las RPC administrativas `admin_*` verifican `is_app_admin()` (claim `app_metadata.role = admin`), fijan `search_path` y no son ejecutables por `anon`. Las RPC públicas de pedidos, cupón, rastreo, regalo y contador son entradas intencionales; deben seguir limitadas por validación, tokens y rate limiting.
- `gift_photos_private` ya existe como bucket privado, limitado a 5 MB y MIME permitido. No se encontraron objetos ni referencias activas a fotos privadas en la auditoría. `user_uploads` permanece público para compatibilidad histórica y no debe vaciarse ni cambiarse sin plan específico.
- `get-gift-content` y `send-order-email` están activas (version 1); el contenido desplegado de ambas coincide exactamente con los archivos del repositorio. La lectura no revela ni valida sus secretos ni el comportamiento E2E.
- Hay dos jobs de cron activos para expiración de pedidos (uno diario y otro horario). No se encontró `cleanup-gift-delivery-rate-limits`. La causa está identificada: la migración 011 toma `pg_extension.extnamespace` como esquema de la API de cron (en esta instancia devuelve `pg_catalog`), pero los objetos reales son `cron.job`, `cron.schedule()` y `cron.unschedule()`. El bloque intenta consultar `pg_catalog.job`, captura `undefined_table` y continúa sin crear el job. Supabase documenta que los jobs residen en `cron.job` ([Cron](https://supabase.com/docs/guides/cron), [Install](https://supabase.com/docs/guides/cron/install)). La corrección debe ser una migración nueva, idempotente y probada localmente; no se debe reescribir la 011 ni aplicarla a la instancia remota en esta fase.
- El chequeo de Supabase no devolvió hallazgos críticos. Los avisos incluyen índices duplicados en referrals, dos políticas SELECT permisivas en templates y protección contra contraseñas filtradas desactivada (no incluida en el plan Free). Los avisos sobre RPC SECURITY DEFINER públicas deben interpretarse según su autorización interna; las RPC administrativas comprobadas incluyen la validación de rol.
- Algunas tablas auxiliares conservan grants a roles de navegador, pero RLS no presenta políticas públicas de lectura/escritura para ellas; revisar el principio de mínimo privilegio en el plan final.

La CI reproduce las migraciones 004–011 en un PostgreSQL 17 efímero. Eso no reemplaza reconciliar el ledger real ni ejecutar E2E conectados. Durante esta auditoría no se ejecutó ninguna escritura remota.

## Riesgos que siguen pendientes en la instancia real

La auditoría actual no devolvió hallazgos críticos. Los pendientes verificables son la reconciliación completa ledger/esquema, confirmar secretos de Edge y los flujos conectados, añadir el job de limpieza de rate limits, definir retención de fotos y revisar grants auxiliares redundantes. El bucket histórico `user_uploads` sigue público por compatibilidad, por lo que su migración requiere un plan propio.

La protección de contraseñas filtradas de Supabase Auth aparece desactivada y no está incluida en el plan Free. No se debe ampliar el plan solo por este aviso; mantener contraseñas largas y MFA para las cuentas administrativas.

## Archivos de migración en la rama de cierre

| Orden de prueba | Archivo | Propósito |
|---|---|---|
| 004 | 004_admin_rls_orders.sql | Hace reproducible la política histórica de lectura/actualización |
| 005 | 005_admin_delete_insert_orders.sql | Hace reproducibles políticas históricas de inserción/eliminación |
| 006 | 006_search_order_function.sql | Retira la firma antigua antes de cambiar parámetros |
| 007 | 007_rls_improvements_and_security.sql | Corrige políticas, constraints y funciones heredadas |
| 008 | 008_security_hardening.sql | Tokens, RLS, vistas seguras, retirada de RPC antiguas, validaciones y rate limit de pedidos/cupones |
| 009 | 009_order_access_rpcs.sql | Revoca acceso directo a pedidos y crea RPCs administrativas con comprobación de rol |
| 010 | 010_private_gift_photos.sql | Bucket privado para nuevas fotografías |
| 011 | 011_gift_delivery_rate_limits_and_expiry.sql | Rate limit de entrega pública, limpieza y bloqueo inmediato de regalos vencidos |

El script scripts/test-sql-migration.sh prepara una base de prueba compatible, ejecuta 004–011 y corre tests/sql/security-regression.sql. No se conecta al proyecto Supabase real.

## Advertencia sobre el historial

La migración base 20260413215000_init_schema.sql tiene una versión temporal que se ordena después de las migraciones con prefijos 002–011 en el repositorio. El ledger remoto lista actualmente esas versiones, pero el orden y los efectos deben compararse con el esquema antes de cualquier aplicación adicional.

Por eso:

1. No ejecutar supabase db push contra producción mientras no se haya reconciliado el historial.
2. No renombrar ni reordenar migraciones ya publicadas para corregir el orden: podría provocar ejecuciones duplicadas o divergencia con schema_migrations.
3. No insertar versiones ficticias en supabase_migrations.schema_migrations.
4. No asumir que el replay CI 004–011 certifica la cadena completa desde una base vacía: el CI usa un fixture Supabase-like. El orden y la línea base real deben resolverse en la fase final.

## Procedimiento previo — sin coste de Supabase

1. Mantener el plan Free y no crear ramas/proyectos Supabase adicionales.
2. Obtener un backup recuperable antes de cualquier cambio remoto. No incluir datos reales de clientes en pruebas compartidas.
3. Restaurar una copia sanitizada en PostgreSQL 17 local.
4. Comparar tablas, columnas, índices, vistas, funciones, triggers, grants, RLS, buckets y políticas con las migraciones.
5. Ensayar la secuencia necesaria en el clon local, documentar diferencias y validar los casos de regresión.
6. Preparar el plan de rollback y una lista de consultas de verificación antes de solicitar cualquier cambio de producción.

## Validación obligatoria en PostgreSQL 17 local

- Crear pedido gratuito y pedido pendiente con precios calculados en servidor.
- Validar cupón válido, inválido, usado y dos intentos simultáneos del mismo cupón.
- Comprobar que anon no puede leer/modificar directamente pedidos ni tablas sensibles.
- Comprobar que usuario autenticado sin rol no puede usar RPCs administrativas y que el administrador sí.
- Comprobar el token privado de seguimiento y el token de regalo compartible por separado.
- Comprobar que regalos vencidos dejan de entregar contenido aunque el cron no haya corrido.
- Probar upload a gift_photos_private, límites de MIME/tamaño, URL firmada válida y lectura anónima denegada.
- Confirmar compatibilidad de los regalos antiguos que aún dependen de user_uploads.
- Verificar que el rate limit aplica a creación de pedidos, validación de cupones y entrega pública.

## Lo que no se debe hacer

- No ejecutar 004–007 a ciegas en la instancia real.
- No ejecutar supabase db push hasta reconciliar el ledger y el esquema.
- No borrar ni hacer privado retroactivamente el bucket user_uploads sin plan de compatibilidad; hay regalos antiguos con URLs existentes.
- No ejecutar supabase_schema.sql y también la cadena de migraciones de forma consecutiva sin comparar su estado.
- No aplicar SQL desde el editor de producción sin backup, plan de rollback y revisión.
- No desplegar funciones sin configurar secretos de servidor y orígenes CORS autorizados.

## Estado de código y publicación

- GitHub: PR #4–#18 y #20–#22 integrados en `main`; commit actual `6d34d5ead5623632dadc9d5b7d73c27e5bb5d5d0`.
- PR #11 añadió la suite inicial de E2E locales, PR #13 amplió navegación móvil y PR #15 añadió accesibilidad de teclado, cierre por Escape, retorno del foco y matriz responsiva de 320 a 1440 px.
- Quality checks #991 pasó en `main`: 67 archivos JavaScript, 12 bloques inline en 46 HTML, 143 recursos locales, 31 miniaturas, 63/63 pruebas Node, 9/9 E2E, SEO/PWA, Deno 2 y PostgreSQL 17. Las cuatro pruebas Node y dos E2E de Chromium del Service Worker comprueban el límite privado/público.
- CI #991 valida manifiesto con rutas relativas, sitemap de seis URL canónicas, directivas de rastreo y `noindex` en siete workflows internos.
- GitHub Pages #104 publicó correctamente
- Supabase real: la auditoría de solo lectura confirmó 004–011 en el ledger, el bucket `gift_photos_private` y ambas Edge Functions activas. No se validaron secretos ni E2E conectados; no se ejecutaron cambios remotos.
- Producción: no declararla lista hasta reconciliar la instancia real, completar pruebas integradas y verificar el dominio.

## Etapa final de Supabase — solo tras autorización

1. Revisar el plan de migración reconciliado.
2. Verificar backup y rollback.
3. Aplicar solo correcciones mínimas que el preflight demuestre necesarias; no repetir 008–011 mientras figuren en el ledger. Mantener el proyecto existente en plan Free.
4. Verificar RLS, grants, vistas, funciones, Storage, cron y tokens.
5. Configurar secretos Edge y desplegar get-gift-content y send-order-email solo cuando el flujo server-side esté listo.
6. Probar pedidos, cupones, administración, seguimiento, fotos, ZIP, expiración y enlaces antiguos desde el dominio publicado.
7. Vigilar errores y pedidos y conservar el plan de rollback.

No realizar ninguno de esos pasos remotos sin autorización expresa.
