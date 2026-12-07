# Recuperación segura de Supabase — CorazónCódigo

**Revisión:** 6 de diciembre de 2026 (hora de Ecuador)  
**Estado:** auditoría de solo lectura; no aplicar cambios remotos todavía.  
**Objetivo:** reconciliar el historial de migraciones con el esquema real sin perder pedidos ni romper enlaces de regalos, manteniendo Supabase Free.

## Estado actual confirmado

La inspección previa de solo lectura del proyecto activo encontró:

- Proyecto activo, PostgreSQL 17.6, con extensiones pgcrypto y pg_cron.
- El historial de migraciones registra 002, 003 y 20260413215000; no registra 004–011.
- El esquema contiene tablas y efectos de SQL histórico que no coinciden por completo con ese ledger. Parte de las políticas y funciones parece haberse ejecutado manualmente o de forma parcial.
- public.orders todavía no tenía los tokens separados tracking_token y gift_token al realizar la auditoría.
- La tabla heredada public."Pedidos" existe, no tiene RLS y conserva permisos históricos de los roles de navegador.
- Se observaron vistas heredadas con datos de pedidos/afiliados, políticas permisivas, funciones SECURITY DEFINER ejecutables por roles públicos y funciones con search_path mutable.
- El bucket histórico user_uploads es público y conserva políticas heredadas. Las nuevas fotos deben ir al bucket privado; las fotos históricas no se deben borrar ni invalidar sin plan de compatibilidad.
- pg_cron está instalado en pg_catalog; la migración 011 localiza dinámicamente el esquema de la extensión en vez de asumir que se llama cron.
- El proyecto conectado no tiene Edge Functions desplegadas. Las funciones están en el repositorio y pasan Deno CI, pero todavía no están publicadas en Supabase.
- No hay staging separado disponible. Crear proyectos o ramas adicionales puede implicar cargos y está fuera del alcance: se mantiene el plan Free.

La CI de la rama de cierre reproduce las migraciones 004–011 sobre PostgreSQL 17 efímero y pasa las regresiones. Eso no es lo mismo que ejecutar el historial completo de Supabase CLI ni valida todavía la instancia real.

## Riesgos que siguen pendientes en la instancia real

Los hallazgos críticos de la auditoría anterior siguen pendientes hasta aplicar un plan remoto validado: RLS/privilegios heredados, vistas que pueden exponer datos, funciones SECURITY DEFINER públicas, search_path mutable, almacenamiento histórico público y funciones Edge no desplegadas.

La protección de contraseñas filtradas de Supabase Auth no está incluida en el plan Free. No se debe ampliar el plan solo por este aviso; mantener contraseñas largas y MFA para las cuentas administrativas.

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

La migración base 20260413215000_init_schema.sql tiene una versión con formato temporal que se ordena después de las migraciones con prefijos 002–011 en el repositorio. El proyecto real ya tiene parte de ese historial registrado, pero el esquema y el ledger no coinciden por completo.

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

- GitHub: PR #4–#22 integrados en `main`; commit de código validado `6d34d5ead5623632dadc9d5b7d73c27e5bb5d5d0`.
- PR #11 añadió la suite inicial de E2E; PR #13 y #15 reforzaron el menú móvil y la matriz responsiva; PR #17 añadió cuatro pruebas unitarias del Service Worker; PR #20 añadió dos E2E de Chromium para privacidad offline; PR #21 fijó las acciones de GitHub por SHA; PR #22 añadió SEO/PWA y su validador automático.
- Quality checks #991 pasó en `main`: 67 archivos JavaScript, 12 bloques inline en 46 HTML, 143 recursos locales, 31 miniaturas, 63/63 pruebas Node, 9/9 E2E, Deno 2 y migraciones 004–011 con PostgreSQL 17. El validador SEO/PWA confirma seis URL canónicas públicas, siete páginas `noindex`, sitemap, robots y manifiesto relativo.
- GitHub Pages #104 publicó correctamente en `https://eternosd79-source.github.io/lovecode/`; el build de Cloudflare Workers también pasó. Siguen pendientes la verificación DNS/TLS del dominio personalizado y las pruebas conectadas a servicios reales.
- Supabase real: no modificada durante esta auditoría; no se aplicaron migraciones 008–011, no se creó el bucket privado y no se desplegaron Edge Functions.
- Producción: no declararla lista hasta reconciliar la instancia real, completar pruebas integradas y verificar el dominio.

## Etapa final de Supabase — solo tras autorización

1. Revisar el plan de migración reconciliado.
2. Verificar backup y rollback.
3. Aplicar únicamente el conjunto de cambios aprobado en la instancia existente, sin cambiar el plan Free.
4. Verificar RLS, grants, vistas, funciones, Storage, cron y tokens.
5. Configurar secretos Edge y desplegar get-gift-content y send-order-email solo cuando el flujo server-side esté listo.
6. Probar pedidos, cupones, administración, seguimiento, fotos, ZIP, expiración y enlaces antiguos desde el dominio publicado.
7. Vigilar errores y pedidos y conservar el plan de rollback.

No realizar ninguno de esos pasos remotos sin autorización expresa.
