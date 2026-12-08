# Seguridad — CorazónCódigo

**Estado — 7 de diciembre de 2026 (hora de Ecuador):** `main` verificado en `94854713176eeadbd7bd2e6c1d9eee01fc811221`; Quality Checks #1119 pasó. Vercel production READY, alias provisional verificado. Supabase Free y ACTIVE_HEALTHY (PostgreSQL 17.6.1.084). La auditoría read-only encontró una cuenta Auth y **cero usuarios con app_metadata.role=admin**; por ello la aprobación manual no se habilitará hasta que el propietario identifique y autorice su propia cuenta. No se modificó Auth ni se elevó ningún usuario.

## Bloqueo del usuario administrador detectado

El panel compara `data.user.app_metadata.role` con `admin`, y `public.is_app_admin()` vuelve a validar `auth.jwt()->'app_metadata'->>'role'` dentro de las RPC administrativas. La lectura conectada del 7 de diciembre encontró una cuenta Auth y ninguna con ese claim. No se asignó el rol automáticamente. El propietario debe identificar su propia cuenta en Supabase Dashboard y seguir el procedimiento por UUID de [MANUAL_SALES_LAUNCH.md](MANUAL_SALES_LAUNCH.md), renovando el JWT al iniciar sesión de nuevo. No otorgar privilegios a usuarios desconocidos ni usar `user_metadata`.

## Modelo de seguridad actual

- La clave Supabase `sb_publishable_...` es pública por diseño y puede estar en el cliente. Nunca incluyas `service_role`, `sb_secret`, claves de Resend ni secretos de Edge Functions en HTML o JavaScript.
- Las tablas de pedidos, afiliados, referidos, promociones, IPs, eventos y telemetría se restringen mediante RLS. El acceso administrativo a los pedidos se realiza mediante RPCs de proyección; el rol `authenticated` no tiene `SELECT` directo sobre `orders`. El acceso administrativo directo al resto de tablas sensibles exige `auth.jwt()->'app_metadata'->>'role' = 'admin'`.
- La creación de pedidos se realiza mediante `create_order_secure`; el servidor calcula el precio, fija el estado, valida los datos y consume promociones en una misma transacción.
- El estado del pedido se consulta con un token privado. El enlace compartible del regalo utiliza un token distinto.
- `get_gift_by_token` entrega únicamente los campos necesarios para mostrar el regalo y solo cuando el pedido está pagado y no ha vencido. Los pedidos históricos con `expires_at IS NULL` conservan el comportamiento activo legado.
- La página de pago del navegador no puede marcar una orden como pagada. La aprobación actual sigue siendo manual desde el panel administrativo.
- Las vistas heredadas `affiliate_summary` y `orders_with_time_left` cambian a `security_invoker = true` y no quedan disponibles directamente para `anon` ni `authenticated`; las políticas RLS de las tablas base se aplican bajo los permisos del rol consultor.
- El Service Worker no guarda respuestas de Supabase ni documentos dinámicos en Cache Storage.

Sitemap/robots y rutas internas se verifican en CI: seis URL canónicas, directivas de rastreo y siete workflows internos con `noindex`. La PWA usa scope y recursos relativos para funcionar en raíz o subruta.

Las Actions `checkout` v7.0.1 y `setup-node` v7.1.0 están fijadas por SHA completo con runtime Node 24; el proyecto mantiene Node 22. CI #1065 no presenta aviso Node 20.

El ejecutor SQL de pruebas solo acepta PostgreSQL en `localhost`, `127.0.0.1` o `::1`. Comprueba los parámetros `host`/`hostaddr` y rechaza perfiles `service`; el guard corre antes del primer `psql`. No uses `DATABASE_URL` de Supabase con `scripts/test-sql-migration.sh`.

El test `check:workflow-pins` falla si un workflow usa tags mutables o referencias sin SHA de 40 caracteres. Dependabot propone actualizaciones semanales de Actions y npm mediante PR para revisión; no hay auto-merge.

Migraciones 012–015 corrigen cron, Advisor, outbox de correo y retención privada. CI reproduce la secuencia en PostgreSQL 17 y comprueba reintentos, idempotencia y doble autorización de fotos. Las cuatro ya constan en el ledger remoto.

## Auditoría de la instancia activa (solo lectura)

- Proyecto PostgreSQL 17.6.1.084, plan Free. Esta revisión consultó solo metadatos y datos agregados.
- Ledger 002–015 y `20260413215000_init_schema`; no reejecutar migraciones.
- `orders` y `public."Pedidos"` tienen RLS; anon/authenticated no tienen SELECT directo. Tokens de seguimiento y regalo separados.
- Vistas heredadas con `security_invoker=true`; RPC administrativas con search_path fijado e is_app_admin().
- `order_notification_outbox` existe con RLS y sin SELECT directo para navegador; tiene 0 filas. Dos pedidos pendientes ya existentes no fueron retroencolados.
- Las tres Edge Functions están ACTIVE en versión 2 y sus archivos desplegados coinciden byte por byte con `main`, incluidos los módulos compartidos de correo y limpieza.
- `gift_photos_private` es privado, 5 MB, MIME limitado y 0 objetos. `user_uploads` sigue público con 10 objetos históricos.
- Vault está instalado pero no tiene secretos registrados. `pg_net` no está instalado. No existen jobs lovecode-order-email-outbox ni cleanup-orphaned-gift-photos.
- El cron de rate limits está activo; continúan los dos jobs de expiración.
- Las funciones de correo/limpieza exigen autenticación server-to-server. El borrado privado exige además PHOTO_CLEANUP_ENABLED=true y gift_photo_cleanup_enabled=true; no hay scheduler sin la bandera Vault.
- No se leyeron valores de secretos ni se activaron workers. La consulta actual de Supabase Advisor devuelve 15 avisos de funciones SECURITY DEFINER y un aviso por protección de contraseñas filtradas desactivada (no incluida en Free). Una comprobación SQL de solo lectura validó que las cinco RPC administrativas (`admin_approve_order`, `admin_delete_order`, `admin_list_orders`, `admin_revoke_order`, `admin_set_order_zip`) fijan `search_path`, no permiten `anon` y verifican `is_app_admin()` en el cuerpo; `authenticated` puede invocarlas, pero no omite esa comprobación. Cinco RPC públicas (`create_order_secure`, `get_gift_by_token`, `get_public_paid_order_count`, `search_order_by_id`, `validate_promo_code`) son ejecutables por `anon` por diseño funcional y también fijan `search_path`. No se modificaron grants. La advertencia de SECURITY DEFINER debe seguir vigilada, pero no implica por sí sola que un usuario autenticado pueda administrar pedidos.

Esta auditoría no sustituye backup restaurable, E2E conectados ni aceptación funcional. No activar pg_net, secretos, schedulers ni borrado antes del preflight y rollback.

## Migraciones y despliegue

### Proyecto Supabase existente

1. Realiza un backup y restaura una copia sanitizada en PostgreSQL 17 local. No crees ramas ni proyectos Supabase adicionales: el proyecto permanece en el plan Free.
2. Sigue [SUPABASE_RECOVERY.md](SUPABASE_RECOVERY.md). El ledger registra 002–015 y 20260413215000. No reejecutes migraciones 002–015 ni uses db push a ciegas; cualquier cambio futuro requiere backup, diff y rollback.
3. Sobre el clon local PostgreSQL 17, realiza el preflight completo antes de ejecutar `supabase/migrations/008_security_hardening.sql`.
4. Crea/autoriza un usuario administrador y asigna el rol mediante `auth.users.raw_app_meta_data` desde SQL Editor como propietario del proyecto:

```sql
UPDATE auth.users
SET raw_app_meta_data = coalesce(raw_app_meta_data, '{}'::jsonb)
  || '{"role":"admin"}'::jsonb
WHERE email = 'admin@example.com';
```

5. Cierra e inicia sesión de nuevo con ese administrador para renovar el JWT.
6. Prueba acceso anónimo, acceso de usuario autenticado sin rol, acceso de administrador, creación de pedidos, seguimiento, regalos, cupones y aprobación de pedidos.
7. Solo después de validar todo en el entorno local, planifica la aplicación en producción con backup y rollback.

### Instalación nueva

Puedes ejecutar el archivo completo `supabase_schema.sql`, que incluye el esquema base y termina aplicando las migraciones 008–015. Alternativamente, aplica la cadena de migraciones en orden. No mezcles ambas rutas sin revisar el estado de la base de datos.

## Riesgos y funciones pendientes

- **Fotografías:** las nuevas subidas utilizan el bucket privado `gift_photos_private`, con límite de 5 MB y MIME permitido. La Edge Function `get-gift-content` valida el token de regalo y emite URLs firmadas de una hora. `user_uploads` sigue público solo para enlaces históricos; no se utiliza para nuevas subidas. La migración 015 y cleanup-orphaned-gift-photos están desplegadas. La limpieza usa 90 días y dos banderas; falta configurar pg_net/Vault, ejecutar dry-run real y revisar el resultado antes del scheduler.
- **Historial de pedidos:** la migración genera nuevos tokens privados y de regalo para registros existentes. Los clientes antiguos necesitarán recibir sus nuevos códigos por un canal verificado.
- **Pedidos:** la consulta administrativa devuelve una proyección limitada y no expone mensajes, fotografías, música ni enlaces de regalos.
- **Afiliados:** las operaciones de afiliados están pausadas en el cliente hasta que existan RPCs con autorización y validación server-side.
- **Correo:** migration 014 crea outbox transaccional y send-order-email v2 procesa lotes con reintentos/idempotencia. Falta instalar pg_net, configurar Vault/Edge secrets y programar el worker; el navegador nunca invoca la función.
- **Pagos:** PayPhone y las transferencias no disponen todavía de confirmación automática mediante webhook firmado. El flujo actual requiere conciliación y aprobación manual.
- **Autenticación:** el asesor actual de Supabase indica que la protección contra contraseñas filtradas está desactivada. Esta protección no está incluida en el plan Free. No se ampliará el plan solo por este aviso; mantén contraseñas largas y MFA para las cuentas administrativas.
- **Abuso:** la migración 011 incorpora un contador fijo de 30 solicitudes por minuto para la entrega de regalos. La clave de rate limit es un HMAC de la dirección de origen; no se guarda la IP en texto claro y los roles de navegador no pueden leer la tabla ni ejecutar el RPC. La limpieza se programa cada hora cuando `pg_cron` está disponible.

## Pruebas

Requiere Node.js 20 o superior:

```bash
npm test
```

La suite verifica sintaxis JavaScript e invariantes estáticas. No reemplaza pruebas de integración con Supabase, E2E en navegadores reales, Lighthouse ni un pentest controlado.

## Reglas para contribuciones

- No enviar cambios directamente a `main`.
- Revisar el diff y exigir CI verde antes de fusionar.
- No incluir credenciales privadas, archivos `.env`, comprobantes ni datos reales de clientes.
- No usar pedidos ni fotografías de clientes reales en entornos de prueba.
- No declarar el producto listo para producción hasta completar los controles operativos anteriores.


## Acceso a pedidos — migración 009

La migración `supabase/migrations/009_order_access_rpcs.sql` revoca SELECT/INSERT/UPDATE/DELETE directos sobre `public.orders` para `anon` y `authenticated` y expone únicamente RPCs administrativas con comprobación de rol: `admin_list_orders`, `admin_approve_order`, `admin_revoke_order`, `admin_delete_order` y `admin_set_order_zip`. El contador público utiliza `get_public_paid_order_count`, que devuelve un agregado y no registros de pedidos. Aplica 009 después de 008 y valida primero en PostgreSQL 17 local.

## Verificación adicional de expiración y catálogo

La migración 008 fija el `search_path` de la tarea programada `expire_old_orders()` y mantiene sus permisos solo para el propietario/rol de tarea. Los triggers heredados de expiración pasan a ejecutarse como invoker y respetan un `expires_at` ya asignado por las RPCs seguras. La prueba PostgreSQL comprueba la aprobación Ultra con hosting extendido de nueve meses.

El producto heredado "Membresía Hub" de USD 2.50 se retiró del selector, del redireccionamiento a WhatsApp y del panel de duraciones. Los planes actualmente ofrecidos son demo gratuita, básico, con fotos y Ultra Premium. El servidor mantiene la lista blanca y no acepta planes inventados o retirados.

## Entrega de código fuente Ultra

La migración 009 incluye `admin_set_order_zip` para completar pedidos Ultra prepagados que hayan seleccionado ZIP. El listado administrativo expone solo un indicador booleano `zip_ready`, nunca la URL del archivo. La RPC verifica `app_metadata.role = admin`, que el pedido esté activo y que el beneficio registrado sea ZIP. El enlace de descarga no se incluye en listados administrativos ni en respuestas públicas.

## Fotografías privadas — migración 010

La migración `supabase/migrations/010_private_gift_photos.sql` crea `gift_photos_private` como bucket no público, limita tamaño y MIME, y permite únicamente INSERT de nombres UUID con extensiones permitidas. No crea ninguna política de lectura anónima.

El personalizador guarda una referencia interna al objeto, no una URL pública. `get-gift-content` se invoca con el token de regalo; consulta `get_gift_by_token` con la clave de servidor y genera URLs firmadas de una hora mediante Storage. La función devuelve solo el contenido del regalo activo. get-gift-content ya está activa y su contenido desplegado coincide con el repositorio; verificar secretos/orígenes en el preflight y redesplegar solo si hay un diff aprobado.

La función tiene `verify_jwt = false` porque la URL de regalo es una capacidad de acceso con token aleatorio. No se usa como autenticación de usuario ni como acceso administrativo; el token se valida de nuevo dentro de la RPC. La clave service-role solo existe en el entorno servidor.

`user_uploads` se conserva público exclusivamente para fotos de regalos antiguos. No se deben enviar nuevas fotografías a ese bucket. La retención automática está implementada en la migración 015 y `cleanup-orphaned-gift-photos` está desplegada; faltan pg_net/Vault, un dry-run conectado revisado y validar el ciclo completo en integración.


## Operación manual de ventas

El comprador crea un pedido pendiente. El propietario comprueba el abono directamente en su banco/PayPhone y recién entonces aprueba desde el panel. El navegador no puede alterar el estado a `paid`; la RPC del servidor valida rol, estado, plan y vencimiento. El panel ahora incluye confirmación de ingreso real. El comprobante por WhatsApp no sustituye la conciliación del dinero. La primera versión entrega por WhatsApp; no depende de webhook ni de correo automático.