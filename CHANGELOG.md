## Verificación de paridad de las Edge Functions — 7 de diciembre de 2026

- La lectura de Supabase confirmó que `get-gift-content`, `send-order-email` y `cleanup-orphaned-gift-photos` están ACTIVE en versión 2.
- Se comparó el contenido remoto de cada función con su archivo `index.ts` de `main`: los tres archivos coinciden byte por byte.
- `get-gift-content` remoto ya incluye `https://lovecode-mu.vercel.app` como fallback CORS. No se leyó `ALLOWED_ORIGINS`; el preflight real sigue pendiente para comprobar si ese valor sobrescribe el fallback.
- La organización Supabase continúa en Free. Una consulta read-only confirmó 0 secretos en Vault, `pg_net` no instalado y 0 jobs de los workers de correo/fotos. No se crearon secretos, extensiones ni schedulers.

## Protección de rama, reconciliación de seguridad y estado de main — 7 de diciembre de 2026

- PR #55 integrada mediante squash; último commit de `main`: `52880026f03afcda77ee7b06a936c7bd34947b24`.
- Quality Checks #1112 terminó correctamente con sus seis comprobaciones publicadas en éxito. La suite cuantificada #1106 sigue siendo la referencia explícita de 79/79 pruebas Node, 9/9 E2E Chromium, Deno 2 y PostgreSQL 17.
- Se añadió `PRODUCTION_GITHUB_GUARDRAILS.md` y se sincronizaron `PROJECT_PLAN.md`, `DEPLOYMENT.md` y `SECURITY.md`.
- La auditoría confirmó que `main` aún no tiene protección de rama ni rulesets activos. También confirmó que el metadato Website del repositorio todavía apunta a `https://lovecode-eta.vercel.app`; se documentó actualizarlo a `https://lovecode-mu.vercel.app/`.
- La verificación read-only posterior confirmó que `get-gift-content` está ACTIVE v2 y su archivo remoto coincide byte por byte con `main`; también coinciden `send-order-email` v2 y `cleanup-orphaned-gift-photos` v2. El preflight CORS sigue pendiente por posible override `ALLOWED_ORIGINS` (no se leyó su valor).
- Se confirmó en la documentación el comportamiento de destino de Supabase CLI v3: `db dump` y Storage usan pila local por defecto; verificar `Target:` y pasar `--remote` explícito para el proyecto remoto.
- No hubo escrituras en Supabase, lectura de secretos ni cambios al plan Free. La preparación para producción permanece en **58%**.

## Integración del host Vercel provisional en main — 7 de diciembre de 2026

- PR #53 integrada en `main`: `c2fef52698ca1c7beb19c677cfe5745d5cb59054`.
- Quality Checks #1106 pasó: **79/79 pruebas Node**, **9/9 E2E Chromium**, Deno 2 y PostgreSQL 17.
- El build de GitHub Pages y Cloudflare Workers terminó correctamente; Vercel reportó `Deployment has completed` sobre el commit de `main`.
- La URL provisional confirmada es `https://lovecode-mu.vercel.app/`; canonical, Open Graph, sitemap, `robots.txt`, QR general y `vercel.json` están en `main`.
- El preflight conectado todavía no se ha ejecutado contra ese host: no se pudo inspeccionar la respuesta HTTP desde este entorno, así que DNS/HTTPS, cabeceras y CORS real aún necesitan aceptación.
- La fuente de `get-gift-content` en `main` cambió el fallback CORS, pero la función remota sigue en la versión anterior. No se ha desplegado ni se ha modificado `ALLOWED_ORIGINS`; el redeploy queda pendiente del backup y la restauración verificable.
- Supabase conserva el plan Free, no se le hicieron escrituras, y el proyecto completo sigue en 100%. La preparación para producción se mantiene en **58%**.

## Host provisional Vercel confirmado y alineación de publicación — 7 de diciembre de 2026

- El propietario confirmó `https://lovecode-mu.vercel.app/` como dirección pública provisional hasta comprar un dominio propio.
- Se alinearon canonical y Open Graph de la portada, canonical de las cinco páginas públicas de información, las seis URL de `sitemap.xml`, `robots.txt` y el QR general `?promo=regalo`.
- Se actualizó `scripts/check-seo-pwa.js` y su prueba de seguridad para exigir el nuevo host. La suite debe validar que canonical, sitemap y robots sigan sincronizados.
- Se actualizó el fallback CORS de `get-gift-content` en el código de `main`; la función desplegada en Supabase todavía conserva el código anterior. Su despliegue y cualquier cambio de `ALLOWED_ORIGINS` siguen bloqueados hasta completar el backup y una restauración verificable.
- Se creó `vercel.json` para que Vercel entregue los encabezados de seguridad globales y las reglas `noindex`/no-store de páginas internas, que antes solo estaban en `_headers` para Netlify. Una prueba de regresión valida las reglas Vercel.
- Netlify se conserva para Deploy Previews; no se usa como dominio público. La ficha de homepage de GitHub puede seguir mostrando un subdominio Vercel anterior y queda como metadato por actualizar.
- La URL Vercel, DNS/HTTPS y headers reales aún deben comprobarse con `npm run test:connected:readonly`. El preflight usa solo clave publishable/anon y no modifica datos.
- El dominio propio no se ha comprado todavía. Cuando exista, se actualizarán canonical, Open Graph, sitemap, `robots.txt`, CORS, QR y redirecciones de forma coordinada.
- Supabase permanece en el plan Free; no se modificaron datos, secretos ni funciones remotas.

## Preflight conectado de solo lectura — 7 de diciembre de 2026

- PR #51 integrada en `main`: `e75ad2f7baa03df75ed446aed34f09223ddf4d94`.
- Se añade `npm run test:connected:readonly` para comprobar respuesta HTTPS, canonical, cabeceras de seguridad, `robots.txt`/sitemap, CORS de `get-gift-content`, rechazo de acceso anónimo a `orders`/`Pedidos` y privacidad de `gift_photos_private`.
- El preflight utiliza exclusivamente una clave publishable/anon, rechaza `sb_secret_` y JWT de `service_role`, no crea pedidos ni modifica datos. El listado del bucket se consulta mediante una operación POST de lectura.
- Se incorporan tests unitarios con respuestas simuladas; Quality Checks #1099 pasó en la PR, incluyendo seguridad, E2E Chromium, Deno 2 y PostgreSQL 17.
- El preflight no se ha ejecutado aún contra el dominio real; hace falta definir el origen final y ejecutar la comprobación desde un entorno con red y una clave pública. Por eso la preparación para producción permanece en **58%** y la etapa de recorridos conectados sigue en **0/4**.
- El Deploy Preview de PR #52 confirma que Netlify generó una vista previa y procesó las 8 reglas de cabeceras; `No redirect rules processed` es neutral porque no hay reglas versionadas. Supabase Preview se omitió porque branching no está disponible en el plan Free; no se ha habilitado ningún plan de pago.
- Se detectó una discrepancia de dominios: el código usa `corazoncodigo.me` para canonical/sitemap/CORS predeterminado, la URL compartida del sitio es `lovecod.netlify.app` y los metadatos de GitHub declaran `lovecode-eta.vercel.app`. No se cambió ninguna referencia; la aceptación final exige definir el host oficial y alinear DNS, canonical, sitemap, HTTPS y `ALLOWED_ORIGINS`.
- No se ejecutaron escrituras en Supabase, no se leyeron secretos y no se alteró el plan Free.

## Recalibración del preflight de producción y verificación de documentación — 7 de diciembre de 2026

- El desglose ponderado del plan contiene 15 puntos completados de 26 (4/5 + 3/3 + 3/4 + 3/4 + 0/4 + 2/3 + 0/3): 57,69%, redondeado a **58%**. El 37% previo no coincidía con esa suma; se conserva como cifra histórica, no como medición vigente.
- Código 100% y proyecto 100% en su alcance de software, contenido y pruebas locales. La fase de producción permanece en 58%; este ajuste corrige la aritmética y la documentación, no sustituye un backup o una prueba operativa.
- PR #50 actualiza README, PROJECT_PLAN, SUPABASE_RECOVERY y DEPLOYMENT; mantiene los snapshots históricos de esta bitácora en vez de reescribirlos.
- Quality Checks #1091 y Pages #126 pasaron en el main auditado `8a9d3a8`; Quality Checks #1094 pasó en la PR documental #50.
- La lectura de Supabase confirmó que pg_net no está instalado, Vault tiene 0 secretos, el outbox tiene 0 filas y siguen solo los tres cron jobs de mantenimiento ya existentes. Los buckets conservan sus 40 objetos (30 en music_library y 10 en user_uploads; gift_photos_private vacío). No se ejecutaron escrituras ni se leyeron secretos.
- La verificación real del dominio DNS/hosting sigue pendiente. El repositorio usa `corazoncodigo.me` en canonical/sitemap y como origen CORS predeterminado; confirmar el host de publicación y alinearlo antes de la aceptación final.
- Supabase permanece en el plan Free. Backup/restore descargable y restauración local PostgreSQL 17 siguen siendo bloqueadores previos a configurar workers o hacer cambios remotos.

## Validación final del cierre y documentación — 7 de diciembre de 2026

- PR #48 integrada en `main`: `e65a5713d9834c44e35d646f08284b67a0c1bc12`.
- Quality Checks #1089, Pages #125, Cloudflare Workers Build `1cb1df24-57d1-42da-9c92-fece1038317d` y Supabase Preview terminaron correctamente sobre ese commit.
- La suite de main pasó JavaScript/seguridad, E2E Chromium, Deno 2, PostgreSQL 17 y las regresiones de migraciones.
- Proyecto completo 100% en el alcance definido; preparación para producción se mantiene en 37%, porque falta crear/exportar el backup real y probar restauración local.
- Se mantiene Supabase Free; no se han cambiado grants, secretos, workers ni datos remotos.
## Clasificación de avisos de seguridad Supabase — 8 de diciembre de 2026

- El Security Advisor no devuelve hallazgos críticos y los chequeos de salud no devuelven incidencias.
- Hay 5 RPC SECURITY DEFINER con EXECUTE para anon: `create_order_secure`, `get_gift_by_token`, `get_public_paid_order_count`, `search_order_by_id` y `validate_promo_code`. Son endpoints públicos que usa el flujo sin iniciar sesión; todas fijan `search_path`. No revocar permisos a ciegas: antes de cualquier cambio hay que verificar el uso de cada endpoint, sus pruebas de abuso y el alcance de los datos que devuelve.
- Las 5 RPC administrativas `admin_approve_order`, `admin_delete_order`, `admin_list_orders`, `admin_revoke_order` y `admin_set_order_zip` no permiten EXECUTE a anon, fijan `search_path` y comprueban `is_app_admin()`. Se mantiene sin cambios.
- Las funciones internas de workers no conceden EXECUTE a anon ni authenticated. `consume_public_rpc_rate_limit` utiliza SQL dinámico, pero no es ejecutable por esos roles.
- Leaked Password Protection sigue desactivada; no se cambia a un plan de pago. Se registra como limitación del plan Free.
- No se cambiaron grants, funciones, Auth ni configuración remota.
## Alcance de respaldo Auth y metadatos de Storage — 7 de diciembre de 2026

- Lectura de solo lectura: 1 usuario Auth, 1 identidad y 0 sesiones; `storage.objects` contiene 40 objetos en tres buckets.
- El runbook ahora separa exportaciones fuera del repositorio: PostgreSQL/roles/migraciones, usuarios e identidades Auth, bytes de Storage, configuración de buckets y metadatos de objetos.
- El dump CLI omite esquemas gestionados `auth` y `storage`; las exportaciones manuales son custodias, no restauraciones probadas. No insertar directamente filas en esquemas gestionados.
- No se han descargado ni exportado datos sensibles. No hubo escrituras ni cambios remotos; el plan Free se conserva.
## Preflight de producción — inventario completo de Storage — 7 de diciembre de 2026

- La organización Supabase sigue en plan Free; el proyecto está ACTIVE_HEALTHY en PostgreSQL 17.6.1.084.
- Recuento de solo lectura: `music_library` público con 30 objetos; `user_uploads` público con 10 objetos; `gift_photos_private` privado con 0 objetos. Total 40 objetos inventariados.
- Se corrige el runbook: hay que exportar los tres buckets y guardar por separado la configuración de cada bucket, ya que el dump lógico de PostgreSQL no sustituye al backup de los bytes ni a la configuración de Storage.
- No se descargó, movió ni borró ningún objeto. No se cambió la base, Vault, extensiones, Edge Functions ni cron; no se leyeron valores secretos.
- El respaldo restaurable sigue pendiente y la preparación para producción permanece en 37%.
## Integración del cierre de proyecto en main — 7 de diciembre de 2026

- PR #45 se integró mediante squash en `main`: `0afdbf4bc9a7b924f3805283d17fdfe9cc1828b6`.
- Quality Checks #1078, GitHub Pages #122, Cloudflare Workers Build `31082fba-4150-4f17-accf-4d6c720a590c` y Supabase Preview finalizaron correctamente para el commit integrado.
- El estado de cierre del proyecto se mantiene en 100% para el alcance de software, contenido y pruebas locales; la preparación para producción permanece en 37%.
- No se realizaron escrituras ni cambios operativos en Supabase; se conserva el plan Free.

## Cierre de alcance del proyecto y lenguaje inclusivo — 7 de diciembre de 2026

- Se separa formalmente el cierre de los entregables de software de la preparación operativa para producción; el 89% anterior mezclaba ambos alcances y no representaba el avance del producto de forma útil.
- El proyecto se considera completo al 100% en alcance de implementación y pruebas locales. La preparación para producción permanece en 37% y conserva sus pendientes de backup/restore, secretos, workers, E2E conectados, dominio y rollback.
- La portada y seis experiencias de propuesta usan lenguaje neutral para poder regalar a hombres y mujeres; también se elimina la promesa inexacta de reproducción automática de audio al abrir un enlace. Se revisaron las 46 páginas HTML: no se encontraron referencias a restaurantes o cafeterías en la versión actual.
- Se mantiene Supabase en el plan Free y no se ejecutan escrituras, cambios de configuración ni operaciones de Storage en esta etapa.
- Los pagos continúan con aprobación manual y el módulo de afiliados permanece pausado como decisión explícita de alcance.

# Historial de cambios — CorazónCódigo

## Revisión de respaldo Free y Supabase Advisor — 7 de diciembre de 2026

- Se verificó en la documentación actual de Supabase que el plan Free no incluye backups diarios automáticos ni PITR. El procedimiento pendiente es exportación lógica por CLI v3+ y copia separada de objetos Storage.
- Se documentó `supabase db dump --remote=<cadena_de_conexión>` para roles, esquema y datos, siguiendo la guía oficial de backup actualizada el 23 de noviembre de 2026. `--db-url` se reserva para la ruta de conexiones self-hosted.
- Se añadió el respaldo separado de los buckets `user_uploads` y `gift_photos_private`, sin alterar los 10 objetos heredados; las copias se guardan fuera del repositorio para prevenir commits accidentales.
- El linter reporta 15 avisos SECURITY DEFINER y uno de contraseñas filtradas. La consulta SQL read-only validó search_path y permisos de las cinco RPC administrativas y cinco endpoints públicos intencionales; no se modificaron grants.
- No se generó ni restauró un backup real todavía; el proyecto se mantiene en 89% hasta completar esa evidencia en un equipo/entorno local seguro.

## Estado actual — 7 de diciembre de 2026

- main está en `a526ee8e0e4d42a0ef0c6cb26e022962850e1815`; PR #32–#42 fusionadas.
- Quality Checks #1065 y Pages #119 pasaron: 74/74 Node, 9/9 E2E Chromium, Deno 2 y PostgreSQL 17 con migraciones 004–015.
- El ledger remoto registra 002–015 y la migración base `20260413215000_init_schema`.
- `get-gift-content` v1, `send-order-email` v2 y `cleanup-orphaned-gift-photos` v2 están activas y coinciden con main.
- Vault no tiene secretos registrados y pg_net no está instalado. No existen schedulers para correo o limpieza privada; los workers están desplegados pero aún no operativos.
- El proyecto está al **89%**; código 100%; preparación para producción 37%. Quedan backup/restore, secrets/workers, E2E conectados y aceptación final.
- Supabase Free se mantiene. `gift_photos_private` tiene 0 objetos y los 10 objetos de `user_uploads` no se modificaron.

## Cierre de código — 6 de diciembre de 2026

### Integración y revisión
- Los PR #4–#18, #20–#24, #29 y #32–#36 están integrados en main. PR #32 añade la migración 012 de cron, PR #33 sincroniza el bootstrap, PR #34 actualiza la auditoría viva, PR #35 incorpora la remediación Advisor 013 y PR #36 reproduce el índice legado en el fixture.
- El commit de código validado es `25b9b55cfb02d433138e98e55ff1527007a7eb53`.
- Quality checks #1045 pasó sobre `25b9b55cfb02d433138e98e55ff1527007a7eb53`: 70 archivos JavaScript, 12 bloques inline, 143 recursos (31 miniaturas), 72 pruebas Node, 9/9 E2E, SEO/PWA, verificador de Actions, Deno 2 y PostgreSQL 17.
- PR #17 añadió cuatro pruebas unitarias aisladas del Service Worker: precache público, fallback del shell raíz offline, administración privada con 503/no-store sin conexión y exclusión de URLs/tokens/respuestas Supabase de CacheStorage.
- La suite de nueve escenarios incluye menú móvil con estado ARIA, cierre por `Escape`, retorno del foco y ausencia de overflow entre 320 y 1440 px.
- GitHub Pages #113 terminó correctamente; el dominio personalizado y los recorridos conectados a servicios reales siguen pendientes.
- Durante esta revisión no se escribieron cambios en Supabase; las Edge Functions ya estaban activas y su contenido desplegado coincide con el repositorio.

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

Las migraciones 012–015 ya constan en el ledger remoto y las tres Edge Functions están activas. El cierre final requiere backup/restore, pg_net/Vault secrets, schedulers, E2E conectados y aceptación del dominio; no redesplegar sin diff aprobado. No declarar producción lista antes de completar esas comprobaciones.


### Seguridad del ejecutor SQL y mantenimiento de Actions
- PR #24 añade `scripts/assert-local-database-url.js`; `scripts/test-sql-migration.sh` lo ejecuta antes del primer `psql`.
- El guard solo admite PostgreSQL local (`localhost`, `127.0.0.1`, `::1`) y bloquea hosts remotos, overrides `host`/`hostaddr`, endpoints Supabase y perfiles libpq `service`. Siete pruebas Node cubren el guardado.
- PR #29 fija las tres referencias externas de Actions con SHA de 40 caracteres y ejecuta `check:workflow-pins` en el test general. CI verificó 3 referencias inmutables en el workflow.
- Dependabot propone actualizaciones semanales de Actions los lunes a las 04:00 y npm a las 04:15, hora de Ecuador. Las propuestas requieren revisión; no hay auto-merge.
- `main` en `032ef64e8b6cd231ae96553628b4b33909735802`: CI #1037 y Pages #110 pasaron (70 JS, 71 Node, 9 E2E, 143 recursos, SEO/PWA, Deno 2 y PostgreSQL 17).


### Cron de limpieza de rate limits
- PR #32 añade `supabase/migrations/012_fix_gift_delivery_cron_schedule.sql` como migración forward-only; no reescribe la 011 histórica.
- La migración elimina registros cron previos con el mismo nombre y registra una única tarea `cleanup-gift-delivery-rate-limits` con horario `17 * * * *`.
- El runner aplica la migración dos veces y ejecuta `tests/sql/cron-regression.sql`; se comprueban unicidad, horario, permisos de `service_role` y eliminación de contadores con más de 24 horas, conservando los recientes.
- La suite usa PostgreSQL 17 local y un fixture cron; la migración 012 no se ha aplicado a Supabase real.
- CI #1037 y Pages #110 terminaron correctamente sobre `032ef64e8b6cd231ae96553628b4b33909735802`.


### Conciliación Supabase de solo lectura — 6 de diciembre de 2026
- El ledger de la instancia activa registra 002–011 y 20260413215000; las migraciones correctivas 012 y 013 aún no están registradas.
- Los buckets gift_photos_private (privado, 0 objetos) y user_uploads (público, 10 objetos históricos) ya existen. Los objetos históricos no se modificaron.
- get-gift-content y send-order-email están activas; ambas fuentes desplegadas coinciden exactamente con el repositorio. El correo no se invoca desde checkout.
- El job cleanup-gift-delivery-rate-limits aparece en cron.job con frecuencia 17 * * * *; no se observó historial de ejecuciones para esa tarea y no se escribió en remoto.
- El avance estimado del proyecto se actualiza del 74% al 83% por la auditoría estructural, la corrección cron en código, la paridad de las Edge Functions y la remediación Advisor de la migración 013. La preparación para producción continúa en 37%.


### Cierre adicional — migración 013 y prueba de estado legado
- La migración 013 elimina el índice redundante de referrals.affiliate_id y sustituye el solapamiento SELECT de templates por una sola política de lectura pública y políticas de escritura solo para administrador.
- El fixture SQL reproduce el índice legado observado antes de ejecutar 013; la regresión comprueba que la migración lo elimina y deja un único índice canónico.
- La suite ejecuta 012 y 013 dos veces en PostgreSQL 17; CI #1045 valida 72/72 pruebas Node, 9/9 E2E y replay/regresiones SQL.
- PR #34 actualizó la auditoría viva; PR #35 añadió la migración 013; PR #36 reforzó el fixture legacy. Todas están fusionadas.
- La instancia Supabase no se modificó; el ledger aún no registra 012/013 y el plan Free se mantiene.


## Auditoría operativa posterior a PR #38/#39 — 7 de diciembre de 2026

- PR #38 implementa migración 014, outbox transaccional de correo, trabajador server-to-server, migración 015 y retención de fotos privadas de 90 días.
- PR #39 refuerza el borrado: Vault debe tener `gift_photo_cleanup_enabled=true` y el entorno Edge debe tener `PHOTO_CLEANUP_ENABLED=true`; el worker tiene límite de cuerpo de 1 KB.
- Ambas PR están integradas en main. CI #1055 pasó con 74/74 Node, 9/9 E2E, Deno 2 y PostgreSQL 17. Pages #116 pasó.
- El ledger remoto ya registra migraciones 002–015 más `20260413215000_init_schema`.
- Las tres Edge Functions están activas y coinciden byte por byte con main: `get-gift-content` v1, `send-order-email` v2 y `cleanup-orphaned-gift-photos` v2.
- `order_notification_outbox` existe con 0 filas; dos pedidos pendientes existentes no fueron retroencolados. Las nuevas inserciones elegibles activan el trigger.
- Vault está instalado y sin secretos registrados; pg_net no está instalado. No existen los cron jobs de correo ni limpieza de fotos. Los workers están desplegados, pero todavía no operativos.
- `gift_photos_private` sigue vacío; `user_uploads` conserva sus 10 objetos públicos históricos.
- Proyecto estimado: **89%**; código 100%; preparación para producción 37%; Supabase Free se mantiene.
