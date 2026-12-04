# Despliegue — CorazónCódigo

**Estado actual (4 de diciembre de 2026):** las ramas `security/hardening-2026-12` y `marketing/stage-1-qr-landing`, `marketing/stage-2-free-gift` y `marketing/stage-3-campaign-metrics` contienen mejoras de código y pruebas. Ninguna de estas ramas está fusionada en `main` ni publicada en producción. Las migraciones Supabase 008–013, la nueva función de métricas y los secretos aún deben validarse en staging. No uses este documento como autorización para publicar directamente.

## 1. Plataforma y publicación estática

El sitio está construido con HTML, CSS y JavaScript vanilla. Para una publicación estática en Netlify:

- Base directory: raíz del repositorio.
- Build command: vacío (no existe un paso de bundling).
- Publish directory: `.`.
- Asegúrate de que Netlify publica el archivo `_headers`.
- Mantén HTTPS activo y redirige HTTP a HTTPS.

**Integración de Cloudflare pendiente de aclaración:** GitHub muestra un check «Workers Builds: lovecod» que apunta a un servicio Cloudflare Workers externo. Este repositorio no contiene `wrangler.toml`, `wrangler.json` ni `wrangler.jsonc`, y el destino documentado del sitio es Netlify estático. El check de Cloudflare falló el 4 de diciembre de 2026, pero GitHub no expone la causa del build. Antes de usar Cloudflare como destino de publicación, revisa en su panel la configuración del servicio `lovecod`, su comando de build y el directorio de publicación. No añadas un Worker ni cambies el destino de producción hasta confirmar esa configuración.

El `package.json` añadido se utiliza para pruebas, no compila el sitio.

## 2. Base de datos Supabase

### Estado de la instancia Supabase actualmente conectada — auditoría 3 de diciembre de 2026

La conexión disponible muestra un único proyecto activo; no hay un entorno staging separado confirmado. El historial de migraciones visible contiene `002`, `003` y `20260413215000_init_schema`. La lista de Edge Functions desplegadas está vacía y las migraciones 008–013 no aparecen aplicadas. Esta instancia no debe tratarse como staging ni recibir las migraciones de esta rama hasta confirmar su propósito y disponer de respaldo y entorno de prueba aislado.

El asesor de seguridad detecta como crítico que `public.Pedidos` tiene RLS desactivado. También detecta las vistas `affiliate_summary` y `orders_with_time_left` con comportamiento SECURITY DEFINER, 10 funciones SECURITY DEFINER ejecutables por `anon` y/o `authenticated`, 13 funciones con `search_path` mutable, protección de contraseñas filtradas desactivada y políticas permisivas duplicadas en `orders`. Revisar permisos, dependencias y uso real antes de modificar estos objetos. No habilitar RLS de forma aislada: sin políticas diseñadas y probadas se bloqueará el acceso.

### Si ya existe una instancia con pedidos

1. Haz un backup completo.
2. Crea una instancia de staging y copia la estructura/datos de prueba necesarios.
3. Confirma que la estructura base y las migraciones 002–007 están aplicadas.
4. Ejecuta `supabase/migrations/008_security_hardening.sql` en staging.
5. Ejecuta `supabase/migrations/009_restaurant_partners.sql` y después `supabase/migrations/010_order_access_rpcs.sql`. Revisa errores SQL y las políticas activas.
6. Ejecuta `supabase/migrations/011_private_gift_photos.sql`, `012_gift_expiry_guard.sql` y `013_campaign_analytics.sql` en ese orden. Revisa cada salida antes de continuar.
7. Despliega las funciones Edge `get-gift-content` y `track-campaign-event` y configura sus secretos según las secciones 3 y 10 de este documento.
8. Crea un usuario administrador y asigna `app_metadata.role = admin` desde un contexto confiable. El procedimiento SQL exacto está en `SECURITY.md`.
9. Inicia sesión de nuevo y comprueba que el usuario administrador accede al panel y un usuario autenticado normal no.

### Si es una instalación nueva

Ejecuta `supabase_schema.sql` completo, ya que incluye el esquema y las migraciones 008–013 al final. No detengas el script antes de completar las seis migraciones. Alternativamente, instala la cadena de migraciones en orden: 008, 009, 010, 011, 012 y 013. No ejecutes ambas rutas sin verificar la base de datos.

Las migraciones 008–011 incorporan tokens privados/compartibles, RLS, atribución QR por restaurante, permisos por RPC y entrega administrativa de ZIP. La migración 008 crea tokens nuevos para pedidos históricos. Prepara un procedimiento de recuperación para clientes que aún conservan el identificador antiguo y no conocen su nuevo código privado.

## 3. Variables y secretos

El navegador solo debe recibir datos públicos: URL de Supabase, clave publishable, enlace de pago público y número público de WhatsApp.

Nunca expongas estas variables en Netlify como código descargable ni en archivos JavaScript:
- `SUPABASE_SERVICE_ROLE_KEY`
- `sb_secret_...`
- `RESEND_API_KEY`
- `EDGE_SHARED_SECRET`

Los secretos de la función `send-order-email` se configuran en Supabase Edge Function Secrets. La función requiere `EDGE_SHARED_SECRET` y no debe invocarse directamente desde el navegador. El envío automático está desactivado desde checkout hasta conectar un evento confiable de servidor.

La configuración `window.__ENV` solo se utiliza si existe un paso de inyección en el despliegue. Las variables de Netlify no se convierten automáticamente en variables JavaScript del navegador en un sitio estático.

## 4. Pagos y operación administrativa

El navegador no tiene permisos directos sobre la tabla `orders`; el administrador y el gerente usan RPCs que validan el rol y limitan las columnas devueltas. El navegador no puede cambiar un pedido a `paid`. En esta versión, los pagos por transferencia y PayPhone requieren que una persona autorizada verifique el comprobante y apruebe el pedido desde el panel. No presentes el pago como automático hasta tener un webhook firmado o conciliación de pago verificada.

Las operaciones de afiliados y el correo automático están temporalmente desactivados hasta migrarlos a procesos de servidor.

## 5. Pruebas antes de producción

En local o CI:

```bash
npm test
```

En staging, además, completa:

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
3. Aplica la migración en staging y guarda evidencias de las pruebas.
4. Fusiona el pull request a `main` solo tras revisión.
5. Despliega Netlify y prueba una compra de extremo a extremo.
6. Monitorea errores, pedidos, almacenamiento y políticas.
7. Ten preparado rollback de frontend y procedimiento de recuperación de base de datos.

## 7. Limitaciones conocidas

- El bucket `user_uploads` queda público únicamente para enlaces heredados. Las nuevas subidas usan `gift_photos_private`, privado y limitado a 5 MB con MIME permitido. Despliega `get-gift-content` para emitir URLs firmadas de una hora a partir de un token de regalo válido.
- Los códigos privados antiguos deben regenerarse/entregarse por un canal verificado tras la migración.
- La suite CI no equivale a pruebas E2E ni a pentesting.
- La infraestructura base de QR, atribución y aislamiento multi-tenant está en la rama de mejora; falta validarla en staging, activar un comercio piloto y acordar operación/comisiones.


## 8. Piloto de restaurantes (migración 009)

Después de aplicar y validar la migración 008 en staging, ejecuta `supabase/migrations/009_restaurant_partners.sql` y valida ambas migraciones antes de seguir los pasos de `RESTAURANT_ONBOARDING.md` para crear un local, generar un QR por mesa y asignar un gerente. Comprueba con dos usuarios de prueba que cada gerente consulta solo su propio restaurante, sus QR y sus pedidos. El dashboard de gerente no aprueba pagos ni altera pedidos.

No actives ningún piloto en producción hasta completar esa prueba y acordar con el comercio datos, comisiones, soporte y tratamiento de fotos/música.

## Catálogo de planes

El checkout solo ofrece demo gratuita (24 horas), básico (14 días), con fotos (75 días) y Ultra Premium (180 días o hosting extendido según la opción aprobada). La opción heredada Hub/Membresía de USD 2.50 fue retirada del selector y del panel. El precio y la duración autoritativos se aplican en las RPCs de servidor; nunca uses una etiqueta del navegador como prueba de pago.

## 8. Entrega de código fuente Ultra

Los pedidos Ultra con opción ZIP deben cumplir uno de estos flujos:

- Pago pendiente: el administrador adjunta el enlace HTTPS del ZIP en la misma aprobación.
- Cupón prepagado: el pedido se activa inmediatamente; el administrador utiliza la acción **Adjuntar ZIP** del panel para completar la entrega.

La RPC `admin_set_order_zip` valida rol administrador, estado activo, plan Ultra y beneficio ZIP. El listado administrativo devuelve solamente `zip_ready`, no la URL privada del archivo. No compartas el enlace ZIP desde el panel del restaurante.

## 9. Almacenamiento privado y entrega de regalos (migración 011)

1. Aplica `supabase/migrations/011_private_gift_photos.sql` después de 010.
2. Despliega la Edge Function: `supabase functions deploy get-gift-content`.
3. Confirma que `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY` están configuradas como secretos/variables de servidor de Supabase. Nunca las copies a Netlify ni al navegador.
4. La configuración `supabase/config.toml` desactiva la verificación JWT estándar solo para esta función porque el enlace de regalo usa un token UUID aleatorio como capacidad de lectura. La función valida ese token contra `get_gift_by_token`, que solo entrega regalos activos; luego firma las fotos privadas durante una hora.
5. Prueba una foto nueva en staging: objeto visible en `gift_photos_private`, bucket marcado como privado, listado/descarga anónima denegados y URL firmada funcionando solo desde un enlace válido.
6. Los archivos antiguos de `user_uploads` permanecen públicos para no romper regalos ya compartidos. No muevas ni borres esos objetos hasta completar un procedimiento separado de migración y comprobar los enlaces históricos.

## 10. Entrega de regalos de 24 horas y analítica de campañas QR

### Regalos compartidos
- Aplica la migración `012_gift_expiry_guard.sql` después de 011. El resolver público debe dejar de devolver datos cuando `expires_at` vence, aunque el job que cambia el estado de la orden se retrase.
- Despliega `get-gift-content` y prueba el enlace público de regalo desde otro navegador/dispositivo. El token público `gift_token` no es el código privado de seguimiento.

### Métricas QR
1. Aplica `013_campaign_analytics.sql` después de 012.
2. Genera un secreto aleatorio de al menos 32 caracteres con `openssl rand -hex 32` y guárdalo como secreto de Supabase:
   `supabase secrets set CAMPAIGN_RATE_LIMIT_SECRET="VALOR_ALEATORIO_GENERADO"`.
3. Confirma que la función tiene `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY` en el entorno del servidor. Nunca copies la clave de servicio al navegador ni a Netlify.
4. Define `ALLOWED_ORIGINS` con los dominios exactos de producción y staging, separados por comas.
5. Despliega `track-campaign-event`:
   `supabase functions deploy track-campaign-event`.
6. Habilita `pg_cron` en Supabase y programa la limpieza horaria de hashes HMAC antiguos:
   `select cron.schedule('campaign-rate-limit-cleanup', '15 * * * *', $$select public.cleanup_campaign_rate_limit_hashes();$$);`.
7. En `admin.html`, comprueba que el panel «Resultados de campañas QR» carga los contadores y distingue visitas, clics, catálogo, regalos, checkout iniciado y pedidos enviados. «Pedidos enviados» no significa pagos aprobados.
8. Realiza una prueba controlada: escanea el QR, abre el regalo en otro dispositivo y confirma la atribución. Verifica que los registros no incluyen nombres, pedidos, tokens ni IP sin protección.

La analítica es opcional: si la Edge Function no está configurada, debe fallar sin bloquear la creación o la apertura de regalos ni el checkout. La CI usa PostgreSQL de prueba y no aplica migraciones ni secretos a Supabase staging/producción.
