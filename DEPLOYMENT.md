# Despliegue — CorazónCódigo

**Estado actual — 7 de diciembre de 2026 (hora de Ecuador):** PR #53–#55 están integradas en `main`; el último commit verificado es `52880026f03afcda77ee7b06a936c7bd34947b24`. Quality Checks #1112 terminó en éxito y sus seis comprobaciones publicadas finalizaron correctamente; la suite cuantificada en #1106 registró 79/79 pruebas Node y 9/9 E2E Chromium, Deno 2 y PostgreSQL 17. Cloudflare Workers y Vercel también reportaron éxito; esto no equivale a un preflight HTTP/HTTPS/CORS real. La URL pública provisional es `https://lovecode-mu.vercel.app/`. Desarrollo del código 100%; proyecto completo 100% en alcance de software y pruebas locales; preparación para producción **58% (15/26 puntos ponderados)**. Siguen pendientes backup/restore real, configuración de pg_net/Vault y workers, preflight CORS conectado, E2E, protección de `main`, rollback y aceptación final. Las tres Edge Functions ya están en versión 2 y sus fuentes remotas coinciden con `main`. El dominio propio se comprará más adelante. Supabase Free se mantiene.

Quality Checks #1106 valida el código y las regresiones locales. El canonical, `og:url`, sitemap, `robots.txt` y origen CORS predeterminado ahora usan `https://lovecode-mu.vercel.app`. Se añadió `vercel.json` porque Vercel no consume el archivo `_headers` de Netlify: la configuración Vercel reproduce las cabeceras globales y las reglas `noindex` de páginas privadas; CI las comprueba. La conexión efectiva de la URL, HTTPS, DNS y cabeceras debe confirmarse con `npm run test:connected:readonly`. Netlify continúa generando vistas previas de PR; no se considera el host público. Cuando se compre el dominio propio, se deben actualizar canonical, sitemap, `robots.txt`, `og:url`, el origen CORS y las redirecciones en un solo cambio coordinado. No cambiar secretos remotos sin backup.

GitHub Actions usa `checkout` v7.0.1 y `setup-node` v7.1.0 fijadas por SHA completo (runtime Node 24); Node 22 permanece para las pruebas del proyecto.

El script `scripts/test-sql-migration.sh` bloquea destinos remotos antes de ejecutar `psql`: solo permite PostgreSQL en `localhost`, `127.0.0.1` o `::1`, y rechaza hosts/hostaddr remotos y perfiles `service`. Siete pruebas cubren el guardado. Usa una base desechable PostgreSQL 17 local.

Las tres referencias de Actions del workflow están fijadas por SHA completo y `npm run check:workflow-pins` detecta tags mutables. Dependabot abre PRs semanales para Actions y npm, lunes 04:00 y 04:15, hora de Ecuador; requieren revisión.

Migraciones 012–015 se comprueban en PostgreSQL 17 local; 014/015 también están en el ledger remoto. Quality Checks #1106 pasó las regresiones de outbox, reintentos, scheduler, retención de 90 días y doble activación de fotos.

## Protección de la rama principal

La auditoría de GitHub, confirmada de nuevo tras PR #55 en el commit `52880026f03afcda77ee7b06a936c7bd34947b24`, encontró `main` sin protección: no había branch protection activa, checks obligatorios ni rulesets del repositorio. Antes de abrir producción, el propietario debe activar un ruleset para `main`. Procedimiento y controles recomendados: [PRODUCTION_GITHUB_GUARDRAILS.md](PRODUCTION_GITHUB_GUARDRAILS.md).

La propiedad `homepage` del repositorio GitHub todavía apunta a `https://lovecode-eta.vercel.app`; corrígela en **About → Website** a `https://lovecode-mu.vercel.app/`. Cuando se compre el dominio definitivo, cambia también este metadato.

Como mínimo, exige pull request antes de integrar, el check de CI `test`, bloqueo de force-push y protección contra borrado. Si solo existe una persona mantenedora, no exijas una aprobación de otra persona hasta que haya un segundo revisor autorizado; la PR y los checks pueden ser obligatorios sin ese bloqueo adicional. Después, valida el ruleset con una PR de prueba.

## 1. Plataforma y publicación estática

El sitio está construido con HTML, CSS y JavaScript vanilla. La URL pública provisional elegida es `https://lovecode-mu.vercel.app/` y el repositorio incluye `vercel.json` en la raíz para configurar las cabeceras que Vercel debe entregar. La configuración de proyecto (rama de producción, raíz y resultado del último deployment) debe confirmarse en el panel de Vercel; no fue accesible desde esta auditoría.

- Mantener como raíz de publicación la raíz del repositorio, donde se encuentran `index.html`, los recursos, el sitemap y `vercel.json`.
- `vercel.json` aplica HSTS, `nosniff`, `Referrer-Policy`, `X-Frame-Options` y `Permissions-Policy`, además de `noindex` para los documentos internos.
- El archivo `_headers` se conserva para las vistas previas Netlify; Vercel usa `vercel.json`.
- Mantener HTTPS activo y comprobar la redirección HTTP a HTTPS en el host.
- Netlify genera Deploy Previews de PR, pero no es la URL pública seleccionada.

El `package.json` se utiliza para pruebas; no compila el sitio.

### Respaldo obligatorio en el plan Free

El plan Free no incluye respaldos diarios automáticos ni PITR. Antes de cualquier operación remota, realiza la exportación lógica y la copia separada de Storage descritas en [SUPABASE_RECOVERY.md](SUPABASE_RECOVERY.md). Usa CLI v3 o posterior con `supabase db dump --remote=...`; no uses el alias heredado `--db-url`, retirado en CLI v4. El dump SQL no contiene los bytes ni la configuración de los buckets de Storage: respalda `music_library` (30 objetos), `user_uploads` (10 archivos heredados) y `gift_photos_private` (vacío); exporta también la configuración de los tres buckets. La prueba de restauración debe hacerse en un entorno local PostgreSQL 17 desechable, nunca sobre el proyecto activo.

## 2. Base de datos Supabase

### Si ya existe una instancia con pedidos

1. Haz un backup completo.
2. Como el proyecto debe seguir en Supabase Free, no crees ramas ni proyectos Supabase adicionales. Restaura un backup sanitizado en un entorno local de PostgreSQL 17 para ensayar el esquema y las migraciones.
3. Sigue primero el [procedimiento de recuperación de Supabase](SUPABASE_RECOVERY.md). El ledger actual registra 002–015 y 20260413215000. No reejecutes 002–015 ni uses db push a ciegas; realiza backup, diff y rollback antes de cualquier escritura.
4. En el clon PostgreSQL 17, compara estructura, policies y funciones con el historial completo. Las migraciones 008–015 ya constan en el ledger remoto; no reejecutarlas.
5. Las 014/015 también constan en el ledger. El outbox existe, pero tiene 0 filas; no hay schedulers de correo/fotos. pg_net no está instalado y Vault no tiene secretos. Configura esos componentes solo después del backup y preflight; no reejecutes migraciones.
6. Crea un usuario administrador y asigna `app_metadata.role = admin` desde un contexto confiable. El procedimiento SQL exacto está en `SECURITY.md`.
7. Inicia sesión de nuevo y comprueba que el usuario administrador accede al panel y un usuario autenticado normal no.

### Si es una instalación nueva

Ejecuta supabase_schema.sql completo solo para una instalación nueva y vacía; ahora incluye la cadena 008–015. Alternativamente, instala las migraciones en orden. No ejecutes el bootstrap sobre una instancia existente ni mezcles ambas rutas. No ejecutes ambas rutas sin verificar la base de datos.

Las migraciones 008–015 incorporan tokens privados/compartibles, RLS, permisos de pedidos mediante RPCs administrativas, restricciones de integridad y almacenamiento privado de fotos. La migración 008 crea tokens nuevos para pedidos históricos. Prepara una comunicación verificada para clientes que aún conservan el identificador antiguo y no conocen su nuevo código privado. No regeneres ni envíes tokens por un canal no autenticado.

## 3. Variables y secretos

El navegador solo debe recibir datos públicos: URL de Supabase, clave publishable, enlace de pago público y número público de WhatsApp.

Nunca expongas estas variables en Vercel/Netlify como código descargable ni en archivos JavaScript:
- `SUPABASE_SERVICE_ROLE_KEY`
- `sb_secret_...`
- `RESEND_API_KEY`
- `EDGE_SHARED_SECRET`

Los secretos de la función `send-order-email` se configuran en Supabase Edge Function Secrets. La función requiere `EDGE_SHARED_SECRET` y no debe invocarse directamente desde el navegador. Migration 014 y send-order-email v2 implementan outbox y trabajador server-to-server. Falta instalar pg_net, configurar Vault/Edge secrets, programar el job cada cinco minutos y probar un pedido. El navegador no invoca esa función.

La configuración `window.__ENV` solo se utiliza si existe un paso de inyección en el despliegue. Las variables de Vercel/Netlify no se convierten automáticamente en variables JavaScript del navegador en un sitio estático. El código desplegado de `get-gift-content` (versión 2) ya coincide byte por byte con `main` y usa `https://lovecode-mu.vercel.app` como fallback CORS; si existe `ALLOWED_ORIGINS`, esta variable sustituye el fallback. No se leyó su valor: valida su efecto mediante preflight CORS desde el host publicado. No redepliegues una función que ya coincide con `main` salvo que aparezca un nuevo diff aprobado. Cuando se compre el dominio propio, añade el nuevo origen mediante el procedimiento seguro tras backup; no publiques secretos ni incluyas hosts que no controles.

## 4. Pagos y operación administrativa

El navegador no tiene permisos directos sobre la tabla `orders`; el administrador utiliza RPCs que validan el rol y limitan las columnas devueltas. El navegador no puede cambiar un pedido a `paid`. En esta versión, los pagos por transferencia y PayPhone requieren que una persona autorizada verifique el comprobante y apruebe el pedido desde el panel. No presentes el pago como automático hasta tener un webhook firmado o conciliación de pago verificada.

Afiliados siguen pausados. El correo ya tiene outbox y worker desplegado pero aún no envía: pg_net no está instalado, Vault está vacío y no existe scheduler. Los pagos siguen manuales hasta integrar un webhook firmado.

### Dominio público provisional confirmado

El propietario del proyecto confirmó que `https://lovecode-mu.vercel.app/` será la dirección pública mientras compra su dominio propio. Esta dirección ya está aplicada en canonical, Open Graph, sitemap, `robots.txt` y en el código remoto v2 de `get-gift-content`, que coincide con `main`. Falta comprobar la respuesta CORS real por si `ALLOWED_ORIGINS` sobrescribe el fallback.

La referencia anterior `corazoncodigo.me` ha sido retirada de la configuración SEO/CORS activa. La URL `lovecod.netlify.app` corresponde a la integración de vistas previas Netlify, no al host público elegido. El metadata del repositorio GitHub todavía puede mostrar `lovecode-eta.vercel.app`; no es la URL fuente para canonical ni sitemap y queda pendiente actualizar esa ficha desde la configuración del repositorio.

El archivo `vercel.json` reproduce en Vercel las cabeceras que antes se definían únicamente en `_headers` para Netlify, incluyendo siete rutas internas con `noindex`. CI contiene una prueba para evitar que ambas reglas se pierdan.

La URL provisional aún debe superar el preflight conectado (respuesta HTTP, HTTPS, cabeceras y CORS). Cuando se compre el dominio propio, coordina en una sola entrega el dominio de Vercel, DNS y HTTPS, canonical y Open Graph de las seis páginas públicas, sitemap, `robots.txt`, `ALLOWED_ORIGINS`, QR general y redirecciones desde la URL provisional.

## Preflight conectado de solo lectura

El repositorio incluye `npm run test:connected:readonly` para comprobar el dominio público y controles básicos del proyecto conectado **sin crear pedidos ni modificar datos**. Usa únicamente el sitio publicado, CORS de `get-gift-content`, consultas anónimas de comprobación sobre `orders`/`Pedidos` y un intento de listado (denegado) del bucket privado. El listado de Storage usa POST por contrato de la API, pero es una operación de lectura.

Requisitos:
- Node.js 20 o posterior.
- `PUBLIC_SITE_URL`: el origen HTTPS definitivo que verá el navegador, sin ruta, query ni fragmento.
- `SUPABASE_URL`: URL pública del proyecto.
- `SUPABASE_PUBLISHABLE_KEY` (preferida) o la clave heredada `SUPABASE_ANON_KEY`.

Usa solamente una clave publishable/anon. El script rechaza claves `sb_secret_` y JWT con rol `service_role`; nunca lee ni necesita secretos de servidor.

En PowerShell (sustituye los valores por los del proyecto; no guardes el archivo con valores reales):
```powershell
$env:PUBLIC_SITE_URL = "https://lovecode-mu.vercel.app"
$env:SUPABASE_URL = "https://<project-ref>.supabase.co"
$env:SUPABASE_PUBLISHABLE_KEY = "<publishable-key>"
npm run test:connected:readonly
```

El proceso no crea pedidos, no llama los workers de correo/fotos, no hace INSERT/UPDATE/DELETE, no sube ni borra archivos y no modifica configuración. Imprime solo nombres de comprobaciones, estados HTTP y resultados; no imprime la clave ni cuerpos de respuesta de tablas privadas. Si CORS falla, alinea el dominio definitivo con `ALLOWED_ORIGINS` en Edge Function Secrets desde el contexto seguro del panel. No añadas una URL que no controles.

Los tests unitarios usan respuestas simuladas y forman parte de `npm test`; no sustituyen la ejecución conectada real. Guarda el resultado sin copiar credenciales ni datos de pedidos.

## 5. Pruebas antes de producción

En local o CI:

```bash
npm test
```

En el entorno local de pruebas, además, completa:

- Pedido de cada plan y precio correcto calculado en servidor.
- Cupón válido, inválido, expirado y reutilizado.
- Pedido pendiente que permanece pendiente hasta aprobación.
- Demo gratuita que se activa y expira según el plan.
- Seguimiento privado con token correcto e incorrecto.
- Enlace compartible del regalo con token válido e inválido.
- Acceso anónimo denegado a tablas sensibles.
- Usuario autenticado sin rol denegado en el panel.
- Administrador puede aprobar/revocar pedidos.
- Subida de archivos por encima del tamaño permitido y con MIME no admitido debe fallar.
- Pruebas móviles en Android/iOS y escritorio.
- E2E, revisión de accesibilidad, Lighthouse y pentest controlado.

## 6. Publicación y rollback

1. Revisa el pull request y exige CI verde.
2. Haz backup de Supabase.
3. Aplica la migración en el clon local PostgreSQL 17 y guarda evidencias de las pruebas.
4. Fusiona el pull request a `main` solo tras revisión.
5. Confirma en Vercel que el deployment de `main` está Ready y prueba el preflight; después realiza el recorrido de compra de extremo a extremo con datos de prueba.
6. Monitorea errores, pedidos, almacenamiento y políticas.
7. Ten preparado rollback de frontend y procedimiento de recuperación de base de datos.

## 7. Limitaciones conocidas

- `music_library` conserva 30 objetos públicos de la biblioteca de audio; `user_uploads` queda público para los 10 enlaces históricos heredados. Las nuevas subidas usan `gift_photos_private`, privado y limitado a 5 MB con MIME permitido. get-gift-content, send-order-email y cleanup-orphaned-gift-photos están ACTIVE en versión 2 y sus fuentes coinciden byte por byte con `main`. Falta preflight CORS para validar el posible override `ALLOWED_ORIGINS`. Send-order-email exige x-edge-secret; cleanup exige doble activación. Verifica el comportamiento sin revelar secretos y no redespliegues sin diff aprobado.
- Los códigos privados antiguos deben regenerarse/entregarse por un canal verificado tras la migración.
- La suite CI incluye E2E locales de interfaz y Service Worker, pero no equivale a E2E conectados a Supabase real ni a un pentest.
- El QR promocional general usa el parámetro `?promo=regalo`; no crea atribuciones de terceros ni guarda datos personales. La experiencia `?promo=regalo` está cubierta por E2E local; falta verificarla en el dominio personalizado y con integración publicada.


## Catálogo de planes

El checkout solo ofrece demo gratuita (24 horas), básico (14 días), con fotos (75 días) y Ultra Premium (180 días o hosting extendido según la opción aprobada). La opción heredada Hub/Membresía de USD 2.50 fue retirada del selector y del panel. El precio y la duración autoritativos se aplican en las RPCs de servidor; nunca uses una etiqueta del navegador como prueba de pago.

## Entrega de código fuente Ultra

Los pedidos Ultra con opción ZIP deben cumplir uno de estos flujos:

- Pago pendiente: el administrador adjunta el enlace HTTPS del ZIP en la misma aprobación.
- Cupón prepagado: el pedido se activa inmediatamente; el administrador utiliza la acción **Adjuntar ZIP** del panel para completar la entrega.

La RPC `admin_set_order_zip` valida rol administrador, estado activo, plan Ultra y beneficio ZIP. El listado administrativo devuelve solamente `zip_ready`, no la URL privada del archivo. No devuelvas la URL ZIP en respuestas accesibles desde el navegador.

## Almacenamiento privado, entrega y rate limiting (migraciones 010–012)

1. La lectura de solo lectura del proyecto activo confirmó tres buckets: music_library público con 30 objetos, user_uploads público con 10 objetos históricos y gift_photos_private privado y vacío. El ledger remoto registra 010 y 011. No reejecutes esas migraciones.
2. En la instancia activa `get-gift-content` aparece como ACTIVE versión 2 y su archivo remoto coincide byte por byte con `main`, incluido el fallback del origen provisional. No necesita redeploy. Verifica el comportamiento CORS efectivo mediante preflight; no leas ni registres el valor de `ALLOWED_ORIGINS`.
3. Confirma presencia/configuración de SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, GIFT_RATE_LIMIT_SECRET (si se usa) y ALLOWED_ORIGINS desde un contexto servidor autorizado. Esta revisión no leyó ni reveló los valores. Nunca copies secretos a Vercel/Netlify ni al navegador.
4. La configuración `supabase/config.toml` desactiva la verificación JWT estándar solo para esta función porque el enlace de regalo usa un token UUID aleatorio como capacidad de lectura. La función limita a 30 solicitudes por minuto por dirección de origen, valida el token contra `get_gift_by_token` (que también bloquea regalos vencidos aunque el cron esté retrasado) y firma las fotos privadas durante una hora.
5. Prueba una foto nueva en el entorno de integración local: objeto visible en `gift_photos_private`, bucket marcado como privado, listado/descarga anónima denegados, URL firmada funcionando solo desde un enlace válido y respuesta 429 al superar 30 solicitudes por minuto.
6. Los 10 archivos históricos observados en user_uploads permanecen públicos para no romper regalos ya compartidos. El bucket privado sigue vacío. cleanup-orphaned-gift-photos solo opera en gift_photos_private con retención de 90 días, modo dry-run por defecto y doble activación. No habilitar borrado hasta revisar un dry-run real.

## 6. SEO, rastreo y PWA

- `manifest.json` utiliza `start_url`, `scope`, iconos y accesos directos relativos para que la PWA funcione tanto en la raíz del dominio como bajo una subruta de Pages.
- `robots.txt` apunta al sitemap canónico y evita que las URL con parámetros de campaña o seguimiento se indexen.
- `sitemap.xml` contiene únicamente la portada y las páginas públicas de información, ayuda y políticas. Si cambia el dominio canónico, actualiza también el sitemap y los enlaces `canonical`.
- Las rutas de administración, personalización, pago, pruebas y copias antiguas declaran `noindex, nofollow` en HTML y en `_headers`. Esto evita indexación, pero no sustituye autenticación ni controles de acceso.
- `npm run check:seo-pwa` valida manifiesto, iconos, sitemap, canonical, robots y cabeceras. Se ejecuta también dentro de `npm test`.
