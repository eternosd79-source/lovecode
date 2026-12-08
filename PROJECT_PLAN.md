# CorazónCódigo — Plan de cierre técnico

**Revisión:** 7 de diciembre de 2026 (hora de Ecuador)  
**Rama principal:** `main`  
**Último `main` verificado:** `52880026f03afcda77ee7b06a936c7bd34947b24` (PR #55 integrada); el host provisional de Vercel, SEO y cabeceras están integrados.  
**Validación de `main`:** Quality Checks #1112 terminó en éxito y la tarea `test` completó los pasos de regresión JavaScript/seguridad, E2E Chromium, tipado Deno de las tres Edge Functions y regresión PostgreSQL 17. La suite cuantificada #1106 registró 79/79 pruebas Node y 9/9 E2E Chromium. El estado Vercel de `main` reportó éxito, pero eso no sustituye el preflight HTTP/HTTPS/CORS real.  
**Objetivo:** mantener separado el cierre de entregables de software, catálogo, UX, contenido, pruebas locales y documentación de la preparación operativa para producción. Supabase permanece en Free.

## Porcentajes de avance

| Área | Avance | Alcance que mide |
|---|---:|---|
| Desarrollo del código | **100%** | Funcionalidades y lógica implementadas; CI de main valida JavaScript, seguridad, E2E locales, Edge Functions y migraciones en PostgreSQL 17. |
| Proyecto completo | **100%** | Entregables de esta versión: catálogo de 31 experiencias, personalización y checkout, seguimiento y promoción QR general, interfaz responsive/PWA, textos neutrales de la portada y de seis experiencias de propuesta, controles de seguridad en código, documentación y pruebas automatizadas. Todos estos entregables están incluidos en `main`; la PR #45 fue integrada tras CI completo y revisión de las 46 páginas HTML. Las PR #46–#48 completaron la sincronización documental del estado, el inventario de backup y la clasificación de avisos. |
| Preparación para producción | **58%** | Fase separada; 15 de 26 puntos ponderados completados según el desglose de etapas que sigue. Restan backup restaurable, restauración probada, configuración de secretos y workers, E2E conectados, dominio, rollback y aceptación final. |

**Regla de medición:** el desarrollo del código y el proyecto completo se mantienen en 100% dentro de su alcance de software. La preparación para producción se calcula como puntos completados dividido por puntos totales de la tabla de etapas: (4+3+3+3+0+2+0)/(5+3+4+4+4+3+3) = 15/26 = 57,69%, redondeado a **58%**. No es un promedio simple de etapas. El 100% del proyecto no significa que los servicios conectados estén operando ni que el sitio esté listo para recibir clientes reales.

**Decisiones de alcance de esta versión:** los pagos permanecen sujetos a validación manual hasta disponer de un webhook firmado; el programa de afiliados permanece pausado. Son límites explícitos, no funcionalidades que deban activarse sin controles adicionales.

**Pendientes que pasan a producción:** dump y restauración de backup, configuración de `pg_net`/Vault/secretos, dry-run conectado de fotos, programación de los workers de correo y limpieza, E2E contra Supabase real, dominio personalizado, pruebas en dispositivos finales y rollback. No se ejecuta ninguno de esos cambios en esta fase.

## Desglose de pendientes para la fase de preparación para producción

| Etapa | Estado actual | Qué falta |
|---|---|---|
| 1. Auditoría y reconciliación (5 puntos) | **4/5**. Comparados ledger, columnas, RLS, grants, policies, funciones, índices, vistas, triggers, Storage, cron y workers. El plan Free no incluye snapshots diarios automáticos: falta generar dump lógico con Supabase CLI v3+, exportar por separado Auth (1 usuario/1 identidad), metadatos y bytes de Storage (40 objetos en tres buckets), y probar restauración PostgreSQL 17 local. | Backup recuperable, restauración sanitizada PostgreSQL 17 y comparación final antes de escrituras. |
| 2. Mantenimiento automático (3 puntos) | **3/3**. Migraciones 012/013, idempotencia y regresiones; el cron de rate limits está activo y tiene historial de ejecución. | Sin pendiente de código. |
| 3. Retención de fotos (4 puntos) | **3/4**. Migración 015 y worker activo; referencias comprobadas, política de 90 días, simulación predeterminada y dos barreras. | Dry-run conectado con configuración segura y revisión del resultado. El bucket privado está vacío. |
| 4. Edge Functions (4 puntos) | **3/4**. Las tres funciones están ACTIVE en versión 2 y los archivos desplegados coinciden exactamente con `main`, incluida la política CORS de `get-gift-content`. El punto restante corresponde a la operación: `pg_net` no está instalado, Vault registra 0 secretos y faltan los cron de correo y limpieza. | Tras backup/restauración probada, configurar `pg_net`, secretos de servidor en Vault/Edge Secrets y schedulers; validar CORS sin revelar `ALLOWED_ORIGINS`. No hace falta redesplegar código que ya coincide. |
| 5. Recorridos conectados (4 puntos) | **0/4**. CI local tiene 9 E2E Chromium y replay PostgreSQL 17. Se añadió `npm run test:connected:readonly` para verificar dominio, canonical, cabeceras, CORS, acceso anónimo y privacidad del bucket; sus tests usan mocks y todavía no se ejecutó contra el host provisional `https://lovecode-mu.vercel.app/` con Supabase real, por lo que no suma puntos conectados. | Ejecutar el preflight de solo lectura y después E2E controlados sobre la instancia conectada: pedido, cupón, aprobación, seguimiento, regalo, foto, ZIP, expiración y correo. |
| 6. Correo, pagos y afiliados (3 puntos) | **2/3**. Outbox transaccional, RPC de claim/retry, trabajador de correo y función Edge desplegados. Pagos manuales; afiliados pausados. | Configurar pg_net/Vault y probar entrega real; conservar pagos manuales hasta webhook firmado y definir el alcance de afiliados. |
| 7. Validación funcional final (3 puntos) | **0/3**. CI y los despliegues de `main` reportan éxito, pero siguen pendientes la aceptación conectada y la verificación real del host. La auditoría adicional detectó que `main` no está protegida y que el repositorio no tiene rulesets activos. | Ejecutar el preflight contra `https://lovecode-mu.vercel.app/`, comprobar DNS/HTTPS/cabeceras/CORS; activar reglas de protección para `main` (PR obligatoria, check `test`, bloqueo de force-push y borrado, y corregir el `homepage` del repositorio a `https://lovecode-mu.vercel.app/`); completar QR/PWA, accesibilidad, rendimiento, dispositivos y rollback. El dominio propio se actualizará después de comprarlo. |

## Evidencia de CI y publicación

Quality Checks #1106 sobre `main` (`c2fef52698ca1c7beb19c677cfe5745d5cb59054`) terminó correctamente:
- 70 archivos JavaScript, 12 bloques inline en 46 HTML, 143 recursos locales y 31 miniaturas.
- 79/79 pruebas Node y 9/9 E2E Chromium.
- Deno 2 para las tres Edge Functions y helpers.
- PostgreSQL 17 reproduce migraciones 004–015 y sus regresiones.
- Pruebas de outbox/reintentos, permisos, cron, retención, referencias privadas y doble activación.
- SEO/PWA, referencias Actions fijadas por SHA y runner SQL limitado a PostgreSQL local.

CI usa web local y PostgreSQL efímero. No equivale a crear pedidos reales, enviar correo real ni borrar objetos de Storage.

## Protección del repositorio GitHub

Auditoría de solo lectura del `main` vigente (`52880026f03afcda77ee7b06a936c7bd34947b24`):
- La API de GitHub devolvió `protected=false` para `main`, `protection.enabled=false` y comprobaciones requeridas desactivadas. También informó que el `homepage` del repositorio aún apunta a `https://lovecode-eta.vercel.app`, no al host provisional vigente.
- La consulta de rulesets del repositorio devolvió una lista vacía.
- Quality Checks #1112 terminó correctamente en `main`; el check `test` ejecutó regresiones, browser E2E, Deno y PostgreSQL. El estado Vercel reportó éxito.
- Esto no cambia el porcentaje: pertenece al control de aceptación de la etapa 7, que continúa en 0/3 hasta completar validaciones operativas.

**Acción pendiente del propietario:** crear y activar el ruleset descrito en [PRODUCTION_GITHUB_GUARDRAILS.md](PRODUCTION_GITHUB_GUARDRAILS.md). La conexión usada en esta auditoría solo permite leer esta configuración, no activarla. GitHub indica que los rulesets están disponibles en repositorios públicos con GitHub Free y que requieren permisos de administración o edición de reglas.

## Estado Supabase confirmado por lectura

Proyecto activo PostgreSQL 17.6.1.084, plan Free.
- El ledger registra 002–015 y `20260413215000_init_schema`. No reejecutar migraciones registradas.
- `orders` y `public."Pedidos"` tienen RLS; anon y authenticated no tienen SELECT directo. `tracking_token` y `gift_token` son distintos.
- `affiliate_summary` y `orders_with_time_left` usan `security_invoker=true`.
- Cron existente: `cleanup-gift-delivery-rate-limits` (17 * * * *), `expire_old_orders` (diario), `expire-lovecode-orders` (cada hora).
- Inventario Storage de solo lectura (7 dic 2026): `music_library` público (30 objetos, sin límite/MIME allowlist reportado); `user_uploads` público (10 objetos históricos, 5 MB, JPEG/PNG/WebP/GIF); `gift_photos_private` privado (0 objetos, 5 MB, JPEG/PNG/WebP/GIF). Total: 40 objetos. Preservar todos y guardar también la configuración de los tres buckets.
- Las tres Edge Functions están ACTIVE en versión 2; el contenido de cada archivo desplegado, incluidos los módulos compartidos de correo y limpieza, coincide byte por byte con `main`. No hay divergencia pendiente de `get-gift-content`.
- `order_notification_outbox` existe con RLS y sin SELECT directo para navegador; tiene 0 filas. Los 2 pedidos pendientes existentes no fueron retroencolados; nuevas inserciones elegibles sí activan el trigger.
- Vault está instalado pero no tiene secretos registrados. `pg_net` no está instalado. No existen los jobs `lovecode-order-email-outbox` ni `cleanup-orphaned-gift-photos`.
- Por ello, las funciones están desplegadas pero envío y limpieza programados aún no operan. El código exige secretos de servidor y activación explícita.


### Clasificación de avisos de seguridad Supabase (lectura de solo lectura, 8 dic 2026)

- Cero hallazgos críticos y cero incidencias de health check.
- Cinco RPC públicas SECURITY DEFINER tienen EXECUTE para anon por requerimiento de los flujos públicos: pedido seguro, consulta por token de regalo, contador agregado, seguimiento por token y validación de promoción. Tienen `search_path` fijado; antes de modificar grants hay que probar sus contratos, controles de abuso y límites de datos.
- Las cinco RPC administrativas no son ejecutables por anon, fijan `search_path` y comprueban `is_app_admin()`. Las funciones internas de workers no son ejecutables por anon/authenticated.
- La protección contra contraseñas filtradas está desactivada y no se habilita mediante upgrade; Supabase Free se conserva.
- Este es un inventario de avisos, no una certificación de seguridad. La revisión de comportamiento y E2E conectado permanece en preparación para producción.

## Trabajo restante para llevar la preparación para producción del 58% al 100%

**Revisión conectada del 7 de diciembre de 2026 (hora de Ecuador):** la organización Supabase sigue en `free`; el proyecto está `ACTIVE_HEALTHY` en PostgreSQL 17.6.1.084 y solo aparece la rama `main`. Se verificaron las tres Edge Functions ACTIVE v2 y su contenido coincide byte por byte con GitHub `main`. Storage conserva 30 objetos en `music_library`, 10 objetos históricos en `user_uploads` y 0 en `gift_photos_private`; la cola de correo tiene 0 filas. Vault está instalado con 0 secretos y `pg_net` no está instalado. Solo aparecen los tres cron existentes de límites de entrega y expiración; no existen los cron de correo ni limpieza.

El preflight HTTP/HTTPS/CORS de `https://lovecode-mu.vercel.app/` continúa pendiente y no se marca aprobado. GitHub confirmó que `main` sigue sin protección, sin checks obligatorios y sin rulesets; el campo `homepage` del repositorio todavía apunta a `https://lovecode-eta.vercel.app`.

1. Obtener y probar un backup restaurable; restaurar copia sanitizada en PostgreSQL 17 y completar diff de esquema/ledger.
2. Configurar pg_net y secretos Vault/Edge en contexto seguro; no ponerlos en frontend, logs o GitHub.
3. Ejecutar dry-run real de fotos, revisar conteos y referencias y solo después habilitar ambas banderas y programar el job semanal.
4. Programar el worker de correo cada cinco minutos y probar un pedido de prueba, reintentos y clave idempotente de Resend.
5. Ejecutar `npm run test:connected:readonly` contra el dominio definitivo y Supabase; luego realizar E2E conectados de pedidos, promociones, aprobación, seguimiento, regalo, fotos, ZIP y expiración.
6. Mantener pagos manuales sin webhook firmado; afiliados siguen pausados hasta decidir alcance y RPC autorizadas.
7. Ejecutar `npm run test:connected:readonly` contra `https://lovecode-mu.vercel.app/`, comprobar DNS/HTTPS y cabeceras en Vercel, y completar QR/PWA, accesibilidad, rendimiento, Android/iOS/escritorio y rollback. Cuando se compre el dominio propio, actualizar canonical, sitemap, robots, CORS y redirecciones.

## Reglas de operación

- Mantener Supabase Free; no crear proyectos ni ramas adicionales.
- No hacer push directo a `main`; mantener activa la protección de rama y exigir el check `test` en PR.
- No reejecutar migraciones 002–015.
- No habilitar pg_net, crear secretos, programar workers ni borrar Storage antes de backup, preflight y aprobación.
- No exponer service_role, sb_secret, Resend ni EDGE_SHARED_SECRET.
- No borrar ni privatizar `user_uploads` sin plan de compatibilidad.
- No usar datos reales de clientes en pruebas.
- No declarar producción lista por CI verde.

## Pruebas locales

Node.js 20+, Deno 2 y PostgreSQL 17 desechable:

```bash
npm test
npm run test:e2e
deno check supabase/functions/get-gift-content/index.ts
deno check supabase/functions/send-order-email/index.ts
deno check supabase/functions/cleanup-orphaned-gift-photos/index.ts
deno test tests/edge/maintenance.test.ts
bash scripts/test-sql-migration.sh
```

El runner SQL admite únicamente localhost, 127.0.0.1 o ::1; no apuntarlo a Supabase.

## Política de ejecución de la fase de producción

1. Exigir CI verde y revisar diff.
2. Obtener backup y probar restauración antes de operaciones remotas.
3. Ensayar en copia sanitizada PostgreSQL 17.
4. Configurar secretos de servidor y workers sin exponer valores.
5. Ejecutar E2E conectados con datos de prueba.
6. Verificar entrega de correo, fotos, tokens, cron, QR, dominio y rollback.
7. Activar el ruleset de protección de `main`, exigir PR y el check `test`, bloquear force-push y borrado; mantener el plan Free y monitorear errores, pedidos, almacenamiento y seguridad.
