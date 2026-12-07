# CorazónCódigo — Plan de cierre técnico

**Revisión:** 6 de diciembre de 2026 (hora de Ecuador)  
**Rama principal de referencia:** main  
**Commit de referencia:** 25b9b55cfb02d433138e98e55ff1527007a7eb53  
**Objetivo:** cerrar el proyecto en código, pruebas y documentación antes de la fase separada de preparación para producción. Mantener Supabase Free.

## Porcentajes de avance

| Área | Avance estimado | Qué significa |
|---|---:|---|
| Desarrollo del código | **100%** | CI #1045 (en ejecución de verificación tras la fusión) valida 70 archivos JS, 72 pruebas Node, 9 E2E Chromium, 143 recursos, SEO/PWA, pines Actions, Deno 2 y PostgreSQL 17. Las migraciones 012 y 013, sus regresiones y el instalador completo están integrados. |
| Proyecto completo | **83%** | Aumentó desde 74% por la auditoría estructural, la corrección idempotente de cron, la verificación de Edge Functions y la preparación/test de la migración 013 que elimina dos avisos no críticos del Advisor. Quedan retención de fotos, correo server-to-server, alcance de afiliados, E2E conectados y aceptación funcional real. |
| Preparación para producción | **37%** | Sin cambio: faltan backup/restauración/rollback, reconciliación final del ledger, secretos verificados, dominio personalizado y pruebas conectadas controladas. |

Los porcentajes son estimaciones ponderadas de gestión, no métricas automáticas de GitHub. El 100% del código no significa que el servicio esté desplegado, aceptado por usuarios ni listo para producción. Se mantiene la ponderación del 26% que sustentaba el 74% anterior: se suman 3 puntos por auditoría estructural, 3 por corrección cron y pruebas, 2 por paridad de Edge Functions y 1 por la remediación en código de los dos avisos del Advisor. Los cambios 012/013 no se han aplicado a Supabase remoto.

## Etapas y criterios de cierre

| Etapa | Estado actual | Criterio pendiente |
|---|---|---|
| 1. Auditoría y reconciliación (5 puntos) | Parcial, 4/5: comparados ledger, columnas, RLS, grants, políticas, funciones, índices, vistas, triggers, buckets, cron y Edge Functions; 013 prepara y prueba la corrección de índices/políticas. | Backup recuperable, restauración sanitizada PostgreSQL 17 y comparación completa contra migraciones. |
| 2. Mantenimiento automático (3 puntos) | Completada en código/CI, 3/3: migraciones 012 y 013 idempotentes, cada una repetida dos veces, con regresiones de cron, permisos, retención de contadores, índice legado y políticas. | Aplicación remota solo dentro del plan final aprobado. |
| 3. Retención de fotos (4 puntos) | Pendiente: bucket privado existente y vacío; 10 objetos históricos en el bucket público legado. | Política de retención, limpieza de huérfanos, compatibilidad y prueba segura del ciclo completo. |
| 4. Edge Functions (4 puntos) | Parcial, 2/4: ambas activas y con código desplegado idéntico al repositorio. | Verificar presencia/configuración de secretos sin revelar valores y conectar correo a un evento de servidor confiable. |
| 5. Recorridos conectados (4 puntos) | Pendiente: CI local bloquea llamadas externas deliberadamente. | E2E controlados para pedidos, cupones, administración, tokens, fotos, ZIP y expiración. |
| 6. Correo, pagos y afiliados (3 puntos) | Pendiente de cierre de alcance: pagos manuales y afiliados pausados. | Definir evento de notificación; decidir si afiliados se reactiva con RPC seguras o se retira. Webhook solo si se decide automatizar pagos. |
| 7. Validación funcional final (3 puntos) | Pendiente en integración real: calidad local y 9 E2E verdes. | Verificar QR/PWA, dominio, dispositivos y aceptación conectada; CI local no sustituye estas pruebas. |

## Evidencia de CI local

Quality checks #1045 sobre 25b9b55cfb02d433138e98e55ff1527007a7eb53 y GitHub Pages #113 terminaron correctamente:

- 70 archivos JavaScript y 12 scripts inline en 46 páginas HTML sin errores de sintaxis.
- 143 recursos locales comprobados, incluidas 31 miniaturas.
- 72 pruebas Node: 72 correctas y 0 fallidas.
- 9/9 E2E Chromium: catálogo, QR válido/inválido, filtros, vista previa, checkout, navegación móvil accesible, matriz 320–1440 px y dos escenarios del Service Worker.
- SEO/PWA: manifiesto relativo, sitemap de seis URL canónicas, directivas de rastreo y siete rutas internas noindex.
- Tres referencias externas de GitHub Actions fijadas por SHA completo y comprobación automatizada integrada en npm test.
- Deno 2 comprueba ambas Edge Functions.
- PostgreSQL 17 reproduce migraciones 004–013. Las migraciones 012 y 013 se ejecutan dos veces. Las regresiones comprueban un solo job cron, horario, comando, permisos, limpieza de contadores antiguos, eliminación del índice duplicado y una sola política SELECT de templates.
- El runner SQL solo admite localhost, 127.0.0.1 o ::1; rechaza destinos remotos, overrides host/hostaddr y perfiles libpq service.

La CI usa una interfaz local y PostgreSQL efímero. Bloquea solicitudes HTTPS externas: no crea pedidos, no sube fotos y no prueba la instancia Supabase real.

## Estado Supabase confirmado por lectura

Proyecto activo, PostgreSQL 17.6.1.084, plan Free. En esta revisión no se ejecutó ninguna escritura SQL, migración, cambio de Storage, despliegue Edge ni cambio de secretos.

- El ledger visible registra migraciones 002–011 y 20260413215000_init_schema; las migraciones correctivas 012 y 013 aún no aparecen en el historial.
- public.orders y public."Pedidos" tienen RLS activada; los roles de navegador no tienen SELECT directo. Los tokens de seguimiento y regalo son distintos.
- Las vistas heredadas affiliate_summary y orders_with_time_left tienen security_invoker=true.
- Las RPC administrativas usan is_app_admin() y search_path fijado. Las RPC públicas de creación, validación, rastreo y lectura por token requieren sus validaciones internas.
- El bucket gift_photos_private existe como privado, máximo 5 MB y MIME limitado; actualmente no tiene objetos. El bucket user_uploads sigue público y contiene 10 objetos históricos; no se borró ni cambió.
- get-gift-content y send-order-email están activas y su código desplegado coincide byte por byte con el repositorio. La primera valida el token y firma URLs por una hora. La segunda exige EDGE_SHARED_SECRET; checkout aún no activa su evento. No se leyeron valores de secretos.
- cron.job muestra dos tareas de expiración y cleanup-gift-delivery-rate-limits a las 17 de cada hora. No se encontraron filas de ejecución para el job de limpieza en cron.job_run_details. El job ya existe, pero la migración 012 no figura en el ledger. No se presume quién lo creó ni se modifica.
- Advisor no mostró hallazgos críticos. Las advertencias por índice duplicado en referrals.affiliate_id y SELECT superpuesto en templates tienen remediación en 013 y regresiones locales; siguen pendientes de aplicación remota. Se mantienen avisos informativos sobre RPC públicas SECURITY DEFINER intencionales y protección de contraseñas filtradas no incluida en el plan Free.

## Trabajo restante para el 100%

1. Diseñar y probar retención y limpieza de fotos huérfanas sin tocar los 10 objetos públicos históricos.
2. Completar el evento server-to-server de notificación: Vault existe, pero pg_net no está instalado; habilitarlo y configurar endpoint/EDGE_SHARED_SECRET/Resend solo con respaldo y en la fase final.
3. Resolver formalmente el alcance de afiliados; mantenerlo deshabilitado mientras no existan RPC seguras y reglas de comisión aprobadas.
4. Ejecutar E2E conectados de pedidos, promociones, aprobación, seguimiento, regalo, foto privada, ZIP y expiración con datos de prueba.
5. Restaurar un backup sanitizado en PostgreSQL 17, reconciliar el ledger y preparar rollback.
6. Completar validación del dominio personalizado, QR, PWA, dispositivos, rendimiento, accesibilidad y aceptación funcional.
7. En la fase de producción, aplicar únicamente el conjunto remoto aprobado, verificar secretos/despliegues y hacer pruebas controladas.

## Reglas de operación

- Mantener Supabase Free; no crear proyectos ni ramas Supabase adicionales.
- No ejecutar DDL/DML, migraciones, cambios de Storage, despliegues Edge ni cambios de secretos remotos hasta la fase final aprobada.
- Nunca publicar claves service_role, sb_secret, Resend o secretos Edge en el navegador.
- No borrar ni privatizar user_uploads sin plan probado de compatibilidad.
- No usar datos reales de clientes en pruebas.
- No declarar producción lista por tener CI verde.

## Pruebas locales

Requisitos: Node.js 20+, Deno 2 y PostgreSQL 17 local y desechable.

    npm test
    npm run test:e2e
    deno check supabase/functions/get-gift-content/index.ts
    deno check supabase/functions/send-order-email/index.ts
    bash scripts/test-sql-migration.sh

El runner SQL valida el destino antes de ejecutar psql; no apuntarlo al proyecto Supabase real.

## Política de publicación

1. Exigir CI verde y revisar el diff.
2. Crear y verificar un backup recuperable antes de cualquier cambio remoto.
3. Restaurar copia sanitizada y completar el preflight.
4. Aplicar solo migraciones aprobadas; nunca db push a ciegas.
5. Verificar grants, RLS, políticas, funciones, vistas, Storage, cron y tokens.
6. Verificar secretos/Edge, pedidos/pagos, E2E, QR, dominio y rollback.
7. Mantener el plan Free y vigilar errores, pedidos, almacenamiento y seguridad.
