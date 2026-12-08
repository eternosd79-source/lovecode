# Auditoría conectada de preparación para producción — CorazónCódigo

**Fecha:** 7 de diciembre de 2026 (hora de Ecuador)  
**Repositorio:** `eternosd79-source/lovecode`  
**Rama revisada:** `main`  
**Commit revisado:** `52880026f03afcda77ee7b06a936c7bd34947b24`  
**Estado de preparación para producción:** **58% (15/26 puntos ponderados)**

## Resumen ejecutivo

El desarrollo del código y el alcance completo del proyecto continúan en 100%. La preparación para producción permanece en 58% porque todavía faltan tareas operativas que no se pueden sustituir por pruebas locales o por un estado de deployment verde.

La organización Supabase está confirmada en el plan **Free**. El proyecto está `ACTIVE_HEALTHY` y ejecuta PostgreSQL 17.6.1.084. No se crearon proyectos ni ramas adicionales. No se hicieron escrituras en la base de datos, cambios de secretos, despliegues de Edge Functions, movimientos ni eliminaciones de archivos.

## Evidencia de GitHub y CI

- El commit de `main` indicado arriba integra PR #55.
- Quality Checks #1112 terminó con éxito. Su tarea `test` ejecutó regresiones JavaScript/seguridad, E2E Chromium, tipado Deno de las tres funciones Edge y regresiones PostgreSQL 17.
- La ejecución cuantificada #1106 registró 79/79 pruebas Node y 9/9 E2E Chromium.
- El estado de Vercel publicado para el commit revisado reportó éxito. Este estado no sustituye una verificación HTTP real del host público.
- La API de GitHub confirmó que `main` sigue sin protección: `protected=false`, protección deshabilitada, ningún check requerido y lista de rulesets vacía.
- El metadato público `homepage` del repositorio todavía es `https://lovecode-eta.vercel.app`; debe cambiarse a `https://lovecode-mu.vercel.app/`.

### Protección obligatoria de `main`

Activar un ruleset en GitHub dirigido a `main` con:
1. Pull request obligatoria.
2. Check `test` obligatorio.
3. Bloqueo de force-push.
4. Protección contra borrado.
5. Sin bypass general; no exigir aprobación de otra persona mientras solo exista una persona mantenedora autorizada.

Después, probar una PR y confirmar que el check pendiente/fallido impide integrar cambios. El procedimiento está en [PRODUCTION_GITHUB_GUARDRAILS.md](PRODUCTION_GITHUB_GUARDRAILS.md). Esta conexión de auditoría permitió leer la protección, pero no activarla.

## Estado conectado de Supabase

### Funciones Edge y workers

Las tres funciones se encuentran ACTIVE en versión 2:
- `get-gift-content`
- `send-order-email`
- `cleanup-orphaned-gift-photos`

Se comparó el contenido desplegado con los archivos de `main`, incluyendo los dos módulos compartidos de correo y limpieza. Todos los archivos comparados coinciden byte por byte. Por tanto, ya no existe la divergencia de versión CORS que describían documentos anteriores; no hace falta redesplegar la función para sincronizar su código.

Sigue pendiente la operación programada:
- `pg_net` no está instalado.
- Vault está instalado y el conteo de secretos es 0. No se leyeron valores de secretos.
- No existen los jobs `lovecode-order-email-outbox` ni `cleanup-orphaned-gift-photos`.
- El outbox de correo tiene 0 filas.
- Los tres cron existentes son limpieza de límites de entrega y expiración de pedidos; no corresponden a los workers de correo y fotos.

No configurar workers, secretos ni schedulers antes del backup y la prueba de restauración. Nunca colocar secretos de servidor en JavaScript, GitHub, logs o mensajes.

### Base de datos, migraciones y Storage

- El ledger registra migraciones 002–015 y `20260413215000_init_schema`. No reejecutarlas ni ejecutar `db push` a ciegas.
- Las tablas de pedidos relevantes tienen RLS; anon y authenticated no tienen SELECT directo sobre los pedidos. Seguimiento y enlace público del regalo usan tokens separados.
- Buckets e inventario agregado:
  - `music_library`: público, 30 objetos.
  - `user_uploads`: público, 10 objetos históricos.
  - `gift_photos_private`: privado, 0 objetos.
- Se preservan los 40 objetos existentes. No se movió ni borró ninguno.
- El plan Free se mantiene; no crear proyectos ni ramas de base de datos adicionales.

### Avisos de seguridad del Advisor

La consulta de avisos reportó hallazgos de nivel warning, no una certificación de vulnerabilidad explotable por sí sola:
- Cinco funciones `SECURITY DEFINER` ejecutables por `anon` forman parte de los flujos públicos previstos: creación validada de pedido, consulta del regalo por token impredecible, contador agregado, seguimiento por token y validación de promoción. Las funciones fijan `search_path`; creación de pedidos y validación de promociones tienen rate limit.
- Diez avisos de `SECURITY DEFINER` accesibles para `authenticated` incluyen las RPC administrativas. Las cinco RPC administrativas verifican `is_app_admin()` dentro de la función y fijan `search_path`; que el rol pueda invocarlas no omite esa autorización.
- La protección de contraseñas filtradas aparece desactivada. Mantener el plan Free; revisar la configuración Auth disponible y reforzar contraseña/MFA/sesiones según las opciones del plan.

No se cambiaron grants ni funciones como reacción automática a los avisos. Cualquier ajuste debe conservar el modelo de acceso y pasar pruebas de regresión.

## Host público y preflight

El host provisional elegido para esta etapa es `https://lovecode-mu.vercel.app/`. El código de SEO, sitemap, `robots.txt` y el fallback CORS están alineados con ese origen.

El preflight conectado de solo lectura `npm run test:connected:readonly` todavía no cuenta como aprobado. En esta sesión no fue posible completar una solicitud HTTP verificable al host desde el entorno de auditoría. Esto **no demuestra que el sitio esté caído**; significa que la disponibilidad, HTTPS, cabeceras, canonical, sitemap, CORS y controles anónimos aún deben comprobarse desde un entorno con acceso de red operativo.

Vercel reportó estado de deployment exitoso, pero todavía falta verificar en el panel la configuración efectiva del proyecto, rama de producción, raíz de publicación y dominios asignados. No comprar ni configurar el dominio propio en esta fase; se cambiará en una sola entrega coordinada más adelante.

## Porcentaje y trabajo pendiente

El porcentaje se conserva en **15/26 = 57,69%, redondeado a 58%**:

| Etapa | Puntos | Estado actual | Trabajo para cerrar |
|---|---:|---:|---|
| Auditoría y reconciliación | 4/5 | Parcialmente completada | Exportar PostgreSQL, Auth, metadatos y bytes de Storage; verificar hashes y restaurar una copia sanitizada en PostgreSQL 17 local |
| Mantenimiento automático | 3/3 | Completada | Ningún cambio adicional de código; seguir monitorizando |
| Retención de fotos | 3/4 | Parcialmente completada | Dry-run conectado y revisión de resultados antes de activar banderas y cron |
| Edge Functions | 3/4 | Código sincronizado | Tras backup, preparar `pg_net`, secretos Vault/Edge y schedulers; validar envío y limpieza |
| Recorridos conectados | 0/4 | Pendiente | Preflight conectado y E2E controlados para pedido, cupón, aprobación, seguimiento, regalo, foto, ZIP, expiración y correo |
| Correo, pagos y afiliados | 2/3 | Parcialmente completada | Probar outbox/worker e idempotencia; pagos siguen manuales hasta webhook firmado; afiliados siguen pausados |
| Validación final | 0/3 | Pendiente | Preflight HTTP/HTTPS/CORS; reglas de protección de `main`; corregir `homepage`; pruebas QR/PWA, accesibilidad, rendimiento, dispositivos y rollback |

## Orden seguro de ejecución

1. Crear backup fuera de Supabase con CLI v3, exportación separada de Auth y Storage, inventario de buckets y hashes.
2. Restaurar y verificar la copia sanitizada en PostgreSQL 17 local. No restaurar sobre el proyecto activo.
3. Ejecutar el preflight conectado de solo lectura contra `https://lovecode-mu.vercel.app` y Supabase real.
4. Activar la protección de `main` y corregir el metadato `homepage` del repositorio.
5. Preparar `pg_net`, Vault/Edge Secrets y workers después de revisar el backup; ejecutar primero dry-run de fotos.
6. Ejecutar E2E conectados con datos de prueba y verificar correo, QR, PWA, pagos manuales y caducidad.
7. Documentar rollback, aceptación del host y monitoreo. Recién entonces cerrar el 100% de preparación.

**Reglas:** no modificar el plan de Supabase, no reejecutar migraciones 002–015, no publicar secretos, no borrar Storage y no declarar producción lista solo por CI verde.
