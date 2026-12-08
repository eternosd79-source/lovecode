# Recuperación segura de Supabase — CorazónCódigo

**Revisión:** 7 de diciembre de 2026 (hora de Ecuador)  
**Estado de Supabase:** la auditoría de metadatos y datos agregados sigue siendo la de solo lectura del 7 de diciembre; la PR #55 y la sincronización posterior de documentación no realizaron escrituras remotas, despliegues de funciones ni cambios de secretos. **Último `main` verificado:** `52880026f03afcda77ee7b06a936c7bd34947b24`. La auditoría de solo lectura confirmó que las tres Edge Functions están ACTIVE en versión 2 y sus fuentes remotas coinciden byte por byte con `main`, incluido el fallback CORS Vercel de `get-gift-content`. El efecto de `ALLOWED_ORIGINS` sigue sin verificarse por preflight; no se leyó su valor.  
**Objetivo:** preservar pedidos y enlaces históricos, mantener Supabase Free y completar los workers tras backup y preflight.

## Estado actual confirmado

Proyecto activo PostgreSQL 17.6.1.084, plan Free. La auditoría consultó solo ledger, metadatos, catálogos y conteos; no se leyeron valores de secretos.

- El ledger registra migraciones 002–015 y `20260413215000_init_schema`. No reejecutar migraciones registradas ni usar `supabase db push` a ciegas.
- `public.orders` y `public."Pedidos"` tienen RLS. anon y authenticated no tienen SELECT directo sobre pedidos. `tracking_token` y `gift_token` son distintos.
- Las vistas heredadas `affiliate_summary` y `orders_with_time_left` usan `security_invoker=true`.
- RPC administrativas fijan `search_path` y validan `is_app_admin()`.
- Cron actual: `cleanup-gift-delivery-rate-limits` a `17 * * * *`, `expire_old_orders` diaria y `expire-lovecode-orders` cada hora.
- Inventario Storage de solo lectura (7 dic 2026): `music_library` público, 30 objetos, sin límite de tamaño ni MIME allowlist reportado; `user_uploads` público, 10 objetos históricos, 5 MB, JPEG/PNG/WebP/GIF; `gift_photos_private` privado, 0 objetos, 5 MB, JPEG/PNG/WebP/GIF. Total: 40 objetos. No se ha descargado, movido ni eliminado ningún objeto.
- Edge Functions activas en versión 2 y byte-equivalentes a `main`: `get-gift-content`, `send-order-email` y `cleanup-orphaned-gift-photos`. `get-gift-content` ya contiene el fallback CORS Vercel; el preflight aún debe comprobar si `ALLOWED_ORIGINS` lo sobrescribe.
- `order_notification_outbox` existe con RLS y sin SELECT directo para navegador; 0 filas. Dos pedidos pendientes existentes no fueron retroencolados; nuevas inserciones elegibles activan el trigger.
- Vault está instalado pero no hay secretos registrados. `pg_net` no está instalado.
- No existen jobs `lovecode-order-email-outbox` ni `cleanup-orphaned-gift-photos`; por eso los workers están desplegados pero no operativos aún.
- No se movieron ni borraron objetos de Storage. Deben preservarse los 30 objetos de `music_library` y los 10 históricos de `user_uploads`; `gift_photos_private` permanece vacío.

## Respaldo externo obligatorio mientras Supabase permanece en Free

El plan Free no incluye respaldos diarios automáticos administrados por Supabase ni PITR. Supabase recomienda exportar periódicamente los datos con su CLI y guardar copias fuera del proyecto. Por eso, el backup restaurable sigue pendiente; no basta con tener las migraciones en GitHub.

### 1. Exportación lógica de PostgreSQL

Requisitos: Supabase CLI **v3.x** y Docker Desktop para ejecutar `pg_dump` en un contenedor; instala PostgreSQL 17/`psql` para las exportaciones de metadatos y la restauración local. Antes de ejecutar, comprueba `supabase --version` y consulta `supabase db dump --help`, `supabase storage ls --help` y `supabase storage cp --help`. En CLI v3 los comandos `db dump` y Storage (`storage ls`/`storage cp`) apuntan a la pila local por defecto: nunca omitas el selector de destino en este respaldo. Antes de cada exportación, comprueba la línea `Target:` que la CLI imprime en stderr y continúa solo si identifica el proyecto remoto esperado; si indica `local stack`, detente y corrige el selector. `db dump` admite `--remote=<postgres-url>`; Storage exige `--remote=<project-ref>` y no acepta una URL PostgreSQL. La sintaxis de v3 requiere adjuntar el valor con `=`.  para el volcado de PostgreSQL administrado pasa la URL explícitamente con `--remote="$env:SUPABASE_DB_URL"` (el valor debe ser una URL `postgres://` o `postgresql://`). Para Storage usa `--remote="$env:PROJECT_REF"`, donde `PROJECT_REF` es la referencia de 20 caracteres del proyecto; los comandos de Storage no aceptan una URL PostgreSQL como destino. No uses los flags heredados `--linked`, `--project-ref`, `--db-url` ni `--local`: en CLI v3 están obsoletos y se eliminarán en v4. No ejecutes `db push`, `db reset`, `storage mv` ni `storage rm` durante el respaldo.

Desde el panel del proyecto, abre **Connect** y obtén la cadena de conexión. Ejecuta los comandos en tu propio equipo; no compartas la contraseña aquí, no la pongas en archivos versionados y no guardes la cadena en logs o capturas:

```powershell
New-Item -ItemType Directory -Force ../lovecode-backups/storage | Out-Null

supabase db dump --remote="$env:SUPABASE_DB_URL" -f ../lovecode-backups/roles.sql --role-only
supabase db dump --remote="$env:SUPABASE_DB_URL" -f ../lovecode-backups/schema.sql
supabase db dump --remote="$env:SUPABASE_DB_URL" -f ../lovecode-backups/data.sql --use-copy --data-only -x "storage.buckets_vectors" -x "storage.vector_indexes"
```

La cadena de conexión debe estar disponible solo en la sesión local privada como variable `SUPABASE_DB_URL`; `PROJECT_REF` debe contener la referencia del proyecto. Cárgalas desde tu gestor de contraseñas o de forma segura en la sesión actual; no uses `echo`, no las pongas en comandos guardados, archivos versionados, logs ni en el chat. El CLI ejecuta `pg_dump` mediante Docker y excluye esquemas gestionados por Supabase (incluidos `auth`, `storage` y los creados por extensiones); por tanto, estos tres archivos no incluyen por sí solos las cuentas Auth ni todos los metadatos de Storage. El backup SQL tampoco contiene los bytes de los archivos de Storage.

### 2. Exportación separada de Storage

Lista y copia los tres buckets al disco local. La copia es de lectura; no uses `storage mv` ni `storage rm`. La auditoría de solo lectura encontró 30 objetos en `music_library`, 10 en `user_uploads` y 0 en `gift_photos_private`.

```powershell
supabase storage ls ss:///music_library --recursive --remote="$env:PROJECT_REF" --experimental
supabase storage cp -r ss:///music_library ../lovecode-backups/storage/music_library --remote="$env:PROJECT_REF" --experimental

supabase storage ls ss:///user_uploads --recursive --remote="$env:PROJECT_REF" --experimental
supabase storage cp -r ss:///user_uploads ../lovecode-backups/storage/user_uploads --remote="$env:PROJECT_REF" --experimental

supabase storage ls ss:///gift_photos_private --recursive --remote="$env:PROJECT_REF" --experimental
# La auditoría encontró 0 objetos privados: conserva la configuración del bucket;
# solo ejecuta storage cp -r si la lista muestra objetos.
```

Estado de la auditoría de solo lectura (7 dic 2026): `music_library` es público y conserva **30 objetos**; `user_uploads` es público y conserva **10 objetos históricos**; `gift_photos_private` es privado y tiene **0 objetos**. Mantén los 40 objetos inventariados intactos. Después de exportar, compara el listado/cantidad con el directorio local y genera hashes SHA-256. Guarda la copia cifrada fuera de Supabase y fuera del repositorio.

En PowerShell (Windows), genera el manifiesto de hashes fuera del repositorio:

```powershell
Get-ChildItem ../lovecode-backups -File -Recurse |
  Get-FileHash -Algorithm SHA256 |
  Export-Csv ../lovecode-backups.sha256.csv -NoTypeInformation
```

En macOS/Linux:

```bash
find ../lovecode-backups -type f -print0 | sort -z | xargs -0 sha256sum > ../lovecode-backups.sha256
```


Exporta además los metadatos de los objetos, porque `storage.objects` guarda sus rutas, versiones y metadatos. Esta consulta es de solo lectura; el archivo puede contener nombres, identificadores de propietario y metadatos de usuario, por lo que debe quedar cifrado y fuera del repositorio:

```powershell
psql "$env:SUPABASE_DB_URL" -X -t -A -c "select coalesce(jsonb_agg(to_jsonb(o) order by o.bucket_id, o.name), '[]'::jsonb) from storage.objects o" > ../lovecode-backups/storage-objects-metadata.json
```

El backup de Storage queda compuesto por tres partes: bytes descargados por bucket, `storage-buckets.json` (configuración) y `storage-objects-metadata.json` (metadatos). La restauración de `storage.objects` nunca se hace con INSERT/UPDATE SQL: es un registro gestionado por Storage y debe recuperarse mediante el procedimiento soportado de la API.

### 3. Exportación separada de Auth

La lectura de solo lectura encontró **1 usuario Auth y 1 identidad** (sin sesiones activas). El dump CLI omite el esquema gestionado `auth`, así que esas filas no quedan cubiertas por `roles.sql`, `schema.sql` ni `data.sql`. Supabase documenta que los usuarios pueden exportarse consultando `auth.users` y `auth.identities` desde SQL Editor.

Exporta ambas tablas como JSON desde tu equipo. Incluyen datos de identidad y campos sensibles de autenticación (hashes y tokens); cifra los archivos, no los abras ni los compartas y nunca los subas a GitHub:

```powershell
psql "$env:SUPABASE_DB_URL" -X -t -A -c "select coalesce(jsonb_agg(to_jsonb(u)), '[]'::jsonb) from auth.users u" > ../lovecode-backups/auth-users.json
psql "$env:SUPABASE_DB_URL" -X -t -A -c "select coalesce(jsonb_agg(to_jsonb(i)), '[]'::jsonb) from auth.identities i" > ../lovecode-backups/auth-identities.json
```

Estas exportaciones son archivos de custodia, no una restauración probada. No hagas INSERT directo en `auth.users` ni `auth.identities` de un proyecto Supabase. Antes de depender de ellas para recuperación, valida el procedimiento soportado de recreación/migración de Auth y la recuperación de acceso; las sesiones y tokens deben renovarse según corresponda.

### 4. Validación de recuperación

1. Comprueba que `roles.sql`, `schema.sql` y `data.sql` existen, no están vacíos y tienen hashes registrados.
2. Comprueba que los archivos de los buckets se pueden abrir localmente y que el listado descargado coincide con Storage.
3. Restaura primero en un entorno local desechable compatible con Supabase/PostgreSQL 17. No uses el proyecto activo ni una rama/proyecto Supabase de pago para este ensayo.
4. Revisa esquema, conteos de tablas, RLS, grants, funciones, triggers y políticas Storage; crea usuarios de prueba, nunca clientes reales.
5. Prueba en local el flujo de pedido, el acceso administrativo, seguimiento, regalo y fotografías.
6. Conserva el backup intacto y anota el resultado de la restauración. No consideres el backup verificado hasta completar esta prueba.

Además de los bytes de los objetos, guarda el inventario de configuración de buckets, porque el dump de base de datos omite los esquemas gestionados de Storage y no reconstruye por sí solo los buckets. Esta consulta es de solo lectura y produce un JSON que se conserva fuera del repositorio:

```powershell
psql "$env:SUPABASE_DB_URL" -X -t -A -c "select coalesce(jsonb_agg(to_jsonb(b) order by b.id), '[]'::jsonb) from storage.buckets b" > ../lovecode-backups/storage-buckets.json
```

Revisa que el JSON enumere exactamente `music_library`, `user_uploads` y `gift_photos_private`, y conserva sus límites, MIME allowlists, versión y configuración lifecycle. No ejecutes INSERT/UPDATE sobre `storage.buckets` ni cambies permisos durante esta fase de respaldo.

La copia de PostgreSQL no recrea Edge Functions, secretos, ajustes de Auth, API keys, dominios, ajustes de Realtime ni configuración de proyecto; documenta y valida esos componentes por separado. El proyecto activo usa Vault, pero la lectura actual encontró **0 secretos**. Nunca exportes ni publiques secretos en el repositorio.

La guía oficial también advierte que el dump no incluye la clave raíz de cifrado de Vault/pgsodium y que la restauración a otro proyecto puede necesitarla para descifrar secretos/columnas. La lectura actual encontró 0 secretos en Vault; no se leyó ni se exportó la clave. Antes de un futuro cambio de proyecto o restauración fuera del entorno local, verifica el estado de Vault y sigue el procedimiento oficial de recuperación de clave desde el panel/API, guardándola solo en un gestor seguro. Nunca la pongas en SQL, GitHub, logs ni en este chat.

Para conservar el historial de migraciones en una copia que vaya a un proyecto Supabase nuevo, la guía de Supabase prescribe exportar por separado el esquema y los datos de `supabase_migrations`. No apliques ese historial sobre el proyecto activo ni lo mezcles con un replay de migraciones: es parte de un procedimiento de restauración aparte.

```powershell
supabase db dump --remote="$env:SUPABASE_DB_URL" -f ../lovecode-backups/history_schema.sql --schema supabase_migrations
supabase db dump --remote="$env:SUPABASE_DB_URL" -f ../lovecode-backups/history_data.sql --use-copy --data-only --schema supabase_migrations
```

Durante un restore en un proyecto nuevo, verifica con especial cuidado los default privileges: Supabase advierte que el proyecto destino puede tener privilegios por defecto más amplios que los del dump. El ensayo local debe comparar los grants y policies reales antes de considerar la copia recuperable.

## Migraciones 014/015 y estado funcional

| Migración | Estado remoto | Propósito |
|---|---|---|
| 014 — order_notification_outbox | Registrada | Outbox privado, trigger transaccional, claim/retry y dispatch protegido de correo. |
| 015 — private_photo_retention_worker | Registrada | Dispatcher y scheduler semanal de limpieza privada con retención de 90 días y dos banderas de activación. |

### Correo
- Las nuevas órdenes elegibles se encolan dentro de la transacción.
- El outbox reclama lotes con `FOR UPDATE SKIP LOCKED`, backoff y límite de intentos.
- `send-order-email` v2 exige `x-edge-secret`, rechaza solicitudes con Origin y usa clave Resend idempotente por pedido.
- El outbox tiene 0 filas; los 2 pedidos pendientes ya existentes no se retroencolaron para evitar notificaciones históricas inesperadas.
- Falta pg_net, secretos Vault `order_email_worker_url`, `order_email_worker_api_key`, `order_email_worker_edge_secret`, configuración de Edge Secrets y job cada cinco minutos. No se han creado esos secretos ni el job.

### Fotografías privadas
- `cleanup-orphaned-gift-photos` v2 verifica referencias desde `orders.photo_urls`, `orders.dynamic_texts` y `Pedidos.url_foto`.
- Solo lista/borra mediante la API de Storage en `gift_photos_private`; nunca elimina filas de `storage.objects`.
- Solo considera nombres UUID de la aplicación y objetos con más de 90 días sin referencia.
- Dry-run es el comportamiento predeterminado. El borrado requiere `PHOTO_CLEANUP_ENABLED=true` en Edge y `gift_photo_cleanup_enabled=true` en Vault antes de programar el job semanal.
- Falta pg_net, secretos de Vault/Edge, dry-run real y revisión de resultados. El bucket privado está vacío hoy.
- `user_uploads` no forma parte del proceso y sus 10 objetos históricos no se deben borrar ni privatizar.

## Seguridad y permisos

- Outbox tiene RLS; anon/authenticated no tienen SELECT directo. RPC de claim/mark no son ejecutables por anon/authenticated; service_role puede invocarlas.
- Migración 013 elimina el índice redundante `referrals.affiliate_id` y el solapamiento SELECT de `templates`.
- La consulta read-only verificó que las cinco RPC administrativas fijan `search_path`, bloquean `anon` y lanzan `No autorizado` si `is_app_admin()` es falso; ese helper valida el claim `app_metadata.role=admin`, nunca `user_metadata`. Cinco RPC públicas permiten `anon` de forma intencional para pedido, regalo, contador agregado, seguimiento y validación de promociones. No se modificaron grants.
- Revisión del Security/Performance Advisor con `get_issues` (7 dic 2026): los chequeos de seguridad, rendimiento y salud finalizaron; **cero hallazgos críticos**. Se detectan 5 funciones `SECURITY DEFINER` ejecutables por `anon` y 10 ejecutables por `authenticated` (las cinco RPC administrativas requieren además `is_app_admin()`; las cinco RPC públicas son accesibles intencionalmente para sus flujos). Estos avisos necesitan pruebas de contrato y autorización; no son por sí solos una orden para revocar permisos.
- El linter también informa RLS activado sin políticas en cinco tablas (`private.api_rate_limit_secret`, `private.api_rate_limits`, `public.gift_delivery_rate_limits`, `public.order_notification_outbox` y `public."Pedidos"`). En este modelo se espera que permanezcan cerradas al acceso directo; confirma el acceso exclusivamente por funciones/controladores previstos antes de crear políticas.
- Se detectan tres claves foráneas sin índice (`orders.template_id`, `promo_codes.used_by`, `referrals.order_id`) y once índices sin uso observado. Son observaciones de rendimiento, no incidentes críticos. No crear/eliminar índices en la base activa sin revisar carga real y medir el efecto; los índices “sin uso” pueden reflejar el bajo tráfico actual.
- `auth_leaked_password_protection` sigue desactivada y el plan Free no incluye esa opción. Mantener Free; documentar la limitación y compensarla con políticas de contraseña, MFA cuando corresponda, protección de sesión y monitoreo, sin asumir que una opción Pro está habilitada.
- No se leyeron valores de Edge Secrets, Resend ni Vault.

## Evidencia de CI/publicación

Quality Checks #1078 sobre el commit de código actual `0afdbf4bc9a7b924f3805283d17fdfe9cc1828b6` y Pages #122 pasaron:
- 74/74 pruebas Node y 9/9 E2E Chromium.
- Deno 2 para tres Edge Functions y helpers.
- PostgreSQL 17, replay 004–015 y regresiones de outbox/reintentos, cron, retención y doble autorización.
- SEO/PWA y recursos locales.

CI utiliza PostgreSQL efímero y mocks locales de Vault/pg_net que no realizan solicitudes de red. No equivale a entrega real de Resend ni a borrado real de Storage.

## Procedimiento final — con backup y autorización

1. Obtener un backup descargable y verificar restauración antes de cualquier cambio remoto.
2. Restaurar copia sanitizada en PostgreSQL 17 y reconciliar el ledger 002–015 con la migración base 20260413215000.
3. Habilitar pg_net solo si el plan operativo lo aprueba.
4. Crear secretos Vault/Edge en contexto seguro; nunca copiar valores a logs, GitHub, documentos o navegador.
5. Ejecutar dry-run de fotos, revisar conteos y referencias; solo después habilitar ambas banderas y programar el job semanal.
6. Programar el worker de correo y probar un pedido de prueba, reintentos e idempotencia de Resend.
7. Ejecutar E2E conectados de pedidos, cupones, aprobación, seguimiento, regalo, fotos, ZIP y vencimientos.
8. Validar rollback, dominio, QR, PWA, accesibilidad y dispositivos.
9. Mantener Supabase Free; no crear ramas ni proyectos adicionales.

## Lo que no se debe hacer

- No reejecutar migraciones 002–015 ni aplicar `supabase_schema.sql` sobre una instancia existente.
- No ejecutar `supabase db push` a ciegas.
- No habilitar pg_net, schedulers o borrado antes del backup, preflight y dry-run.
- No leer/copiar secretos en texto claro.
- No borrar ni privatizar `user_uploads`.
- No utilizar pedidos ni fotografías reales de clientes en E2E.
- No declarar producción lista solo por CI verde.

## Estado del proyecto

Código 100%; proyecto 100% en alcance de software, contenido y pruebas locales; preparación para producción 58% (15/26 puntos ponderados; 57,69% redondeado, según `PROJECT_PLAN.md`). Restan backup/restore verificable, pg_net/Vault/secretos, schedulers, prueba real del correo y dry-run de fotos, E2E conectados y aceptación final. En esta revisión no se realizaron escrituras remotas, no se consultaron valores de secretos y el plan Free se mantiene.
