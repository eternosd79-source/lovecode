# Despliegue — CorazónCódigo

**Estado actual — 6 de diciembre de 2026:** PR #4–#18, #20–#24, #29 y #32–#36 integrados en main (25b9b55cfb02d433138e98e55ff1527007a7eb53). Quality checks #1045 pasó: 70 archivos JS, 12 bloques inline en 46 HTML, 143 recursos, 72/72 pruebas Node, 9/9 E2E, SEO/PWA, pines Actions, Deno 2 y PostgreSQL 17. Pages #113 terminó correctamente. Las migraciones 012 y 013 pasan doble replay local; el ledger real registra 002–011 y 20260413215000, pero todavía no 012/013. Siguen pendientes backup/rollback, conexión real, dominio personalizado y E2E integrados. Supabase Free se mantiene.

CI #1045 valida el manifiesto con scope relativo, sitemap de seis URL canónicas, directivas de `robots.txt` y siete workflows internos con `noindex`. El dominio personalizado sigue pendiente de verificación DNS.

GitHub Actions usa `checkout` v7.0.1 y `setup-node` v7.1.0 fijadas por SHA completo (runtime Node 24); Node 22 permanece para las pruebas del proyecto.

El script `scripts/test-sql-migration.sh` bloquea destinos remotos antes de ejecutar `psql`: solo permite PostgreSQL en `localhost`, `127.0.0.1` o `::1`, y rechaza hosts/hostaddr remotos y perfiles `service`. Siete pruebas cubren el guardado. Usa una base desechable PostgreSQL 17 local.

Las tres referencias de Actions del workflow están fijadas por SHA completo y `npm run check:workflow-pins` detecta tags mutables. Dependabot abre PRs semanales para Actions y npm, lunes 04:00 y 04:15, hora de Ecuador; requieren revisión.

Migraciones 012 y 013 se comprueban con doble ejecución consecutiva en PostgreSQL 17 local. La 012 deja una sola tarea cron horaria y comprueba permisos/retención; la 013 elimina el índice duplicado y el solapamiento SELECT de templates. Ambas siguen sin aplicarse a Supabase remoto.

## 1. Plataforma y publicación estática

El sitio está construido con HTML, CSS y JavaScript vanilla. Para una publicación estática en Netlify:

- Base directory: raíz del repositorio.
- Build command: vacío (no existe un paso de bundling).
- Publish directory: `.`.
- Asegúrate de que Netlify publica el archivo `_headers`.
- Mantén HTTPS activo y redirige HTTP a HTTPS.

El `package.json` añadido se utiliza para pruebas, no compila el sitio.

## 2. Base de datos Supabase

### Si ya existe una instancia con pedidos

1. Haz un backup completo.
2. Como el proyecto debe seguir en Supabase Free, no crees ramas ni proyectos Supabase adicionales. Restaura un backup sanitizado en un entorno local de PostgreSQL 17 para ensayar el esquema y las migraciones.
3. Sigue primero el [procedimiento de recuperación de Supabase](SUPABASE_RECOVERY.md). El ledger registra 002–011 y 20260413215000; 012/013 aún no están registradas. No reejecutes 004–011. Compara primero el estado vivo con las correcciones antes de preparar cualquier reconciliación.
4. En el clon PostgreSQL 17, compara la estructura, políticas y funciones reales con el historial y con los archivos de migración. No reejecutes 008–011, pues ya constan en el ledger remoto.
5. Las 012 y 013 aún no figuran en el ledger. Compara su efecto con el estado vivo: el job cleanup-gift-delivery-rate-limits ya existe y las políticas/índices de templates/referrals deben reconciliarse antes de aplicar cualquier cambio. Solo planifica 012/013 tras backup, restauración y rollback ensayado.
6. Crea un usuario administrador y asigna `app_metadata.role = admin` desde un contexto confiable. El procedimiento SQL exacto está en `SECURITY.md`.
7. Inicia sesión de nuevo y comprueba que el usuario administrador accede al panel y un usuario autenticado normal no.

### Si es una instalación nueva

Ejecuta supabase_schema.sql completo solo para una instalación nueva y vacía; ahora incluye la cadena 008–013. Alternativamente, instala las migraciones en orden. No ejecutes el bootstrap sobre una instancia existente ni mezcles ambas rutas. No ejecutes ambas rutas sin verificar la base de datos.

Las migraciones 008–013 incorporan tokens privados/compartibles, RLS, permisos de pedidos mediante RPCs administrativas, restricciones de integridad y almacenamiento privado de fotos. La migración 008 crea tokens nuevos para pedidos históricos. Prepara una comunicación verificada para clientes que aún conservan el identificador antiguo y no conocen su nuevo código privado. No regeneres ni envíes tokens por un canal no autenticado.

## 3. Variables y secretos

El navegador solo debe recibir datos públicos: URL de Supabase, clave publishable, enlace de pago público y número público de WhatsApp.

Nunca expongas estas variables en Netlify como código descargable ni en archivos JavaScript:
- `SUPABASE_SERVICE_ROLE_KEY`
- `sb_secret_...`
- `RESEND_API_KEY`
- `EDGE_SHARED_SECRET`

Los secretos de la función `send-order-email` se configuran en Supabase Edge Function Secrets. La función requiere `EDGE_SHARED_SECRET` y no debe invocarse directamente desde el navegador. El envío automático está desactivado desde checkout hasta conectar un evento confiable de servidor. Vault existe en el proyecto, pero pg_net no está instalado; el patrón webhook/pg_net deberá instalarse y probarse en la fase final.

La configuración `window.__ENV` solo se utiliza si existe un paso de inyección en el despliegue. Las variables de Netlify no se convierten automáticamente en variables JavaScript del navegador en un sitio estático. Las funciones Edge usan `https://corazoncodigo.me` como origen CORS predeterminado. Si se publica en otro dominio, configura `ALLOWED_ORIGINS` con una lista separada por comas en Edge Function Secrets; no añadas dominios no controlados.

## 4. Pagos y operación administrativa

El navegador no tiene permisos directos sobre la tabla `orders`; el administrador utiliza RPCs que validan el rol y limitan las columnas devueltas. El navegador no puede cambiar un pedido a `paid`. En esta versión, los pagos por transferencia y PayPhone requieren que una persona autorizada verifique el comprobante y apruebe el pedido desde el panel. No presentes el pago como automático hasta tener un webhook firmado o conciliación de pago verificada.

Las operaciones de afiliados y el correo automático están temporalmente desactivados hasta migrarlos a procesos de servidor. Vault está instalado, pero pg_net no; su habilitación y las claves para el webhook quedan para la fase final.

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
5. Despliega Netlify y prueba una compra de extremo a extremo.
6. Monitorea errores, pedidos, almacenamiento y políticas.
7. Ten preparado rollback de frontend y procedimiento de recuperación de base de datos.

## 7. Limitaciones conocidas

- El bucket `user_uploads` queda público únicamente para enlaces heredados. Las nuevas subidas usan `gift_photos_private`, privado y limitado a 5 MB con MIME permitido. get-gift-content ya está ACTIVE y su código desplegado coincide con el repositorio; verifica secretos y configuración de CORS durante el preflight y despliega de nuevo solo si existe un diff aprobado.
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

1. La lectura del proyecto activo confirmó que gift_photos_private ya existe privado y vacío; user_uploads sigue público con 10 objetos históricos. El ledger remoto registra 010 y 011. No reejecutes esas migraciones.
2. En la instancia activa get-gift-content ya aparece como ACTIVE y su contenido coincide con el repositorio. No la vuelvas a desplegar por rutina; verifica versión, variables de entorno y CORS autorizado.
3. Confirma presencia/configuración de SUPABASE_URL, SUPABASE_SERVICE_ROLE_KEY, GIFT_RATE_LIMIT_SECRET (si se usa) y ALLOWED_ORIGINS desde un contexto servidor autorizado. Esta revisión no leyó ni reveló los valores. Nunca copies secretos a Netlify ni al navegador.
4. La configuración `supabase/config.toml` desactiva la verificación JWT estándar solo para esta función porque el enlace de regalo usa un token UUID aleatorio como capacidad de lectura. La función limita a 30 solicitudes por minuto por dirección de origen, valida el token contra `get_gift_by_token` (que también bloquea regalos vencidos aunque el cron esté retrasado) y firma las fotos privadas durante una hora.
5. Prueba una foto nueva en el entorno de integración local: objeto visible en `gift_photos_private`, bucket marcado como privado, listado/descarga anónima denegados, URL firmada funcionando solo desde un enlace válido y respuesta 429 al superar 30 solicitudes por minuto.
6. Los 10 archivos históricos observados en user_uploads permanecen públicos para no romper regalos ya compartidos. El bucket privado está vacío y no se observaron referencias de pedidos a rutas privadas. No muevas ni borres objetos hasta completar un procedimiento separado de migración y comprobar los enlaces.

## 6. SEO, rastreo y PWA

- `manifest.json` utiliza `start_url`, `scope`, iconos y accesos directos relativos para que la PWA funcione tanto en la raíz del dominio como bajo una subruta de Pages.
- `robots.txt` apunta al sitemap canónico y evita que las URL con parámetros de campaña o seguimiento se indexen.
- `sitemap.xml` contiene únicamente la portada y las páginas públicas de información, ayuda y políticas. Si cambia el dominio canónico, actualiza también el sitemap y los enlaces `canonical`.
- Las rutas de administración, personalización, pago, pruebas y copias antiguas declaran `noindex, nofollow` en HTML y en `_headers`. Esto evita indexación, pero no sustituye autenticación ni controles de acceso.
- `npm run check:seo-pwa` valida manifiesto, iconos, sitemap, canonical, robots y cabeceras. Se ejecuta también dentro de `npm test`.
