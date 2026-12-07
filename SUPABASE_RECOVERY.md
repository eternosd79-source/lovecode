# Recuperación segura de Supabase — CorazónCódigo

**Revisión:** 6 de diciembre de 2026 (hora de Ecuador)  
**Estado:** auditoría de solo lectura; no aplicar cambios remotos todavía.  
**Objetivo:** reconciliar el historial de migraciones con el esquema real sin perder pedidos ni romper enlaces de regalos, manteniendo Supabase Free.

## Estado actual confirmado

La inspección previa de solo lectura del proyecto activo encontró:

- Proyecto activo, PostgreSQL 17.6, con extensiones pgcrypto, pg_cron y Vault; pg_net no está instalada.
- El ledger actual registra 002–011 y 20260413215000; las migraciones 012 y 013 aún no aparecen.
- El orden del ledger no coincide con el orden lexical de las migraciones locales: 20260413215000_init_schema aparece después de 002–011. Además, el job cron de limpieza existe aunque 012 no figure; reconciliar el efecto con el historial antes de nuevas escrituras.
- public.orders tiene tracking_token y gift_token separados; anon y authenticated no tienen SELECT directo.
- La tabla heredada public."Pedidos" tiene RLS activa y no concede SELECT directo a anon ni authenticated.
- Las vistas heredadas affiliate_summary y orders_with_time_left usan security_invoker=true. Las RPC administrativas usan search_path fijado y is_app_admin(); las RPC públicas SECURITY DEFINER son deliberadas y deben conservar su validación interna.
- El bucket gift_photos_private existe privado y vacío. user_uploads sigue público y contiene 10 objetos históricos; no se deben borrar ni invalidar sin plan de compatibilidad.
- pg_cron está instalado en pg_catalog, pero sus jobs se almacenan en cron.job. El job de limpieza ya existe en cron.job; 012 corrige el registro reproducible para futuras instalaciones.
- get-gift-content y send-order-email están activas; el contenido desplegado coincide byte por byte con el repositorio.
- No hay staging separado disponible. Crear proyectos o ramas adicionales puede implicar cargos y está fuera del alcance: se mantiene el plan Free.

La CI de la rama de cierre reproduce las migraciones 004–013 sobre PostgreSQL 17 efímero y pasa las regresiones. Eso no es lo mismo que ejecutar el historial completo de Supabase CLI ni valida todavía la instancia real.

## Riesgos que siguen pendientes en la instancia real

No se encontraron hallazgos críticos en la consulta actual del Advisor. Las dos advertencias por índice duplicado y políticas SELECT superpuestas tienen remediación en migration 013 y regresión local; la instancia seguirá mostrando esas advertencias hasta que se aplique de forma controlada. Se mantienen avisos informativos sobre RPC públicas SECURITY DEFINER intencionales y protección de contraseñas filtradas no incluida en Free.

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
| 012 | 012_fix_gift_delivery_cron_schedule.sql | Registra el job de limpieza en el esquema cron de forma idempotente |
| 013 | 013_advisor_warning_cleanup.sql | Elimina índice de afiliados redundante y SELECT permisivo superpuesto en templates |

El script scripts/test-sql-migration.sh prepara una base de prueba compatible, ejecuta 004–013 y corre las regresiones de seguridad, cron y Advisor. El fixture reproduce el índice legacy de referrals antes de ejecutar 013. No se conecta al proyecto Supabase real.

## Advertencia sobre el historial

La migración base 20260413215000_init_schema.sql tiene una versión con formato temporal que se ordena después de las migraciones con prefijos 002–011 en el repositorio. El ledger actual registra 002–011 y la migración temporal 20260413215000; 012 todavía no está registrada. El orden de esa migración temporal respecto de las numeradas requiere reconciliación antes de cambios.

Por eso:

1. No ejecutar supabase db push contra producción mientras no se haya reconciliado el historial.
2. No renombrar ni reordenar migraciones ya publicadas para corregir el orden: podría provocar ejecuciones duplicadas o divergencia con schema_migrations.
3. No insertar versiones ficticias en supabase_migrations.schema_migrations.
4. No asumir que el replay CI 004–012 certifica la cadena completa desde una base vacía: el CI usa un fixture Supabase-like. El orden y la línea base real deben resolverse en la fase final.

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

- GitHub: PR #4–#18, #20–#24, #29 y #32–#36 integrados en main; commit actual 25b9b55cfb02d433138e98e55ff1527007a7eb53.
- PR #11 añadió la suite inicial de E2E locales, PR #13 amplió navegación móvil y PR #15 añadió accesibilidad de teclado, cierre por Escape, retorno del foco y matriz responsiva de 320 a 1440 px.
- Quality checks #1045 pasó en main: 70 archivos JavaScript, 12 bloques inline, 143 recursos, 31 miniaturas, 72/72 Node, 9/9 E2E, SEO/PWA, pines Actions, Deno 2 y PostgreSQL 17.
- CI #1045 valida manifiesto con rutas relativas, sitemap de seis URL canónicas, directivas de rastreo y `noindex` en siete workflows internos.
- El guard del replay SQL valida que `DATABASE_URL` apunte a `localhost`, `127.0.0.1` o `::1` antes de llamar a `psql`; bloquea endpoints remotos, parámetros `host`/`hostaddr` y perfiles `service`. Siete pruebas Node comprueban el guard.
- GitHub Pages #113 publicó correctamente
- Supabase real: no recibió escrituras durante esta auditoría. Su ledger ya registra 008–011; el bucket privado y ambas Edge Functions existen y están activos. La migración 012/013 aún no figuran en el ledger.
- Producción: no declararla lista hasta reconciliar la instancia real, completar pruebas integradas y verificar el dominio.

## Etapa final de Supabase — solo tras autorización

1. Revisar el plan de migración reconciliado.
2. Verificar backup y rollback.
3. Aplicar únicamente el conjunto de cambios aprobado en la instancia existente, sin cambiar el plan Free.
4. Verificar RLS, grants, vistas, funciones, Storage, cron y tokens.
5. Verificar presencia/configuración de secretos Edge de forma segura. Ambas funciones ya están activas; desplegar solo si existe un diff aprobado y el evento server-side de correo está listo.
6. Probar pedidos, cupones, administración, seguimiento, fotos, ZIP, expiración y enlaces antiguos desde el dominio publicado.
7. Vigilar errores y pedidos y conservar el plan de rollback.

No realizar ninguno de esos pasos remotos sin autorización expresa.


## Guardas locales y mantenimiento CI
- El replay SQL solo acepta PostgreSQL en `localhost`, `127.0.0.1` o `::1`; bloquea destinos remotos antes de ejecutar `psql` y está cubierto por siete pruebas Node.
- Las tres referencias externas de Actions están fijadas por SHA completo; `check:workflow-pins` valida ese requisito.
- Dependabot propone PRs semanales de Actions y npm, que requieren revisión.
- CI #1045 y Pages #113 pasaron sobre `25b9b55cfb02d433138e98e55ff1527007a7eb53`; Supabase real sigue sin cambios.


## Migración 012 de cron

- La migración `012_fix_gift_delivery_cron_schedule.sql` repara el registro de `cleanup-gift-delivery-rate-limits` cuando la detección de namespace de Cron apunta al esquema equivocado.
- Borra registros duplicados con el nombre estable y deja exactamente un cron horario `17 * * * *`.
- La regresión local aplica la migración dos veces y comprueba unicidad, schedule, command, permisos y limpieza de counters antiguos, preservando counters recientes.
- La cadena 004–012 pasa en PostgreSQL 17 local. El guard `assert-local-database-url.js` impide apuntar el runner a Supabase o cualquier host remoto.
- Migraciones 012 y 013 aún NO aplicadas a la instancia Supabase activa; reservar su despliegue para la fase final con backup y rollback verificados.


## Conciliación más reciente — solo lectura
- RLS está habilitada en orders y Pedidos; los roles de navegador no tienen SELECT directo.
- gift_photos_private: privado, 0 objetos, máximo 5 MB, MIME JPEG/PNG/WebP/GIF. user_uploads: público, 10 objetos. No se movieron ni eliminaron objetos.
- Ambas Edge Functions están activas y byte-equivalentes al repositorio. Los secretos no se leyeron ni modificaron.
- cron.job muestra cleanup-gift-delivery-rate-limits (17 * * * *), expire-lovecode-orders (cada hora) y expire_old_orders (diaria). No hay filas devueltas para el job de limpieza en cron.job_run_details.
- El ledger registra 002–011 más 20260413215000; 012 aún no aparece. No se aplicó ninguna migración remota durante esta revisión.


## Migración 013 — remediación de avisos Advisor
- Crea/conserva idx_referrals_affiliate_id y elimina idx_referrals_affiliate, el índice repetido sobre referrals.affiliate_id.
- Sustituye templates_admin_manage FOR ALL (que solapaba SELECT con lectura pública) por templates_admin_insert, templates_admin_update y templates_admin_delete, todos con is_app_admin().
- Conserva una sola política SELECT pública para anon y authenticated.
- El fixture ahora crea el índice legado idx_referrals_affiliate antes del replay; la regresión confirma su eliminación real.
- La migración se ejecuta dos veces en PostgreSQL 17 local y queda una sola copia del índice y una única política SELECT para authenticated.
- La migración 013 está en main, pero aún no está registrada/aplicada en Supabase remoto.

## Estado del correo server-to-server
- Vault está instalado y disponible para secretos cifrados. pg_net no está instalado en el proyecto.
- pg_net no está instalado en el proyecto. Supabase documenta pg_net para HTTP asíncrono desde Postgres/trigger y Database Webhooks; requiere habilitar la extensión y configurar secretos de Vault antes de conectar send-order-email.
- La función send-order-email ya está desplegada, exige x-edge-secret y no debe invocarse desde JavaScript del navegador. No se consultaron valores de EDGE_SHARED_SECRET, RESEND_API_KEY ni ADMIN_EMAIL.
- No se habilitó pg_net ni se configuraron secretos durante esta fase.
