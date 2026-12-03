# Alta y operación de un restaurante piloto

**Estado:** infraestructura implementada en la rama `security/hardening-2026-12`. Aún requiere aplicación y validación en Supabase staging antes de usarla con un comercio real.

## Qué incluye

- Un registro por restaurante.
- Uno o varios códigos QR por mesa, evento o campaña.
- Una URL pública que identifica la mesa/campaña, pero no concede acceso a pedidos.
- Atribución aplicada por PostgreSQL al crear el pedido.
- Un usuario gerente asociado a un único restaurante.
- Un panel de solo lectura en `/restaurant-dashboard.html` que muestra pedidos atribuidos, experiencias activadas y pendientes de aprobación (no facturación).
- Los gerentes solo consultan las referencias de pedidos y códigos QR de su propio local. El panel no muestra nombres de clientes, importes, facturación ni contenido de regalos. No pueden aprobar pagos, modificar pedidos, ver afiliados ni consultar otro comercio.

## 1. Aplicar migraciones en staging

Para una instalación existente, realiza un backup y comprueba que la cadena 001–008 está aplicada. Luego ejecuta, en este orden:

```sql
-- Ejecutar el contenido completo de:
-- supabase/migrations/009_restaurant_partners.sql
-- supabase/migrations/010_order_access_rpcs.sql
```

Para una instalación nueva, ejecuta el archivo completo `supabase_schema.sql`, que incorpora las migraciones 008, 009 y 010 al final. No ejecutes ambas rutas a la vez sin revisar primero el historial de migraciones.

## 2. Crear el restaurante

La forma recomendada es entrar al panel global de administrador y abrir **Gestionar restaurantes** (`/restaurant-admin.html`). Desde esa pantalla puedes crear el local y asignar color/contacto. También puedes usar SQL Editor, conectado como propietario del proyecto:

```sql
INSERT INTO public.restaurants (
  slug,
  business_name,
  status,
  primary_color,
  contact_name,
  contact_email
)
VALUES (
  'casa-romantica',
  'Casa Romántica',
  'active',
  '#C026D3',
  'Responsable del local',
  'contacto@restaurante.example'
)
RETURNING id, slug, business_name;
```

Guarda el UUID devuelto; lo utilizarás al asociar el gerente y crear los QR. El slug debe ser único y estar formado por minúsculas, números y guiones.

## 3. Crear un QR por mesa o campaña

En `restaurant-admin.html`, selecciona el restaurante, introduce la mesa o campaña y pulsa **Crear código QR**. El panel muestra el enlace, permite copiarlo y descargar el PNG. Alternativamente, utiliza el UUID del restaurante en SQL:

```sql
INSERT INTO public.restaurant_qr_codes (
  restaurant_id,
  table_label,
  campaign_label,
  active
)
VALUES (
  '<RESTAURANT_UUID>',
  'Mesa 01',
  'Aniversarios',
  true
)
RETURNING id, qr_token, table_label, campaign_label;
```

Repite para las mesas, salones o campañas que quieras medir. Cada fila produce un token QR diferente. El gerente podrá descargar el PNG de cada código desde su panel para imprimirlo.

La URL para imprimir es:

```text
https://lovecod.netlify.app/?qr=<QR_TOKEN>#catalogo
```

Sustituye el host por el dominio canónico configurado para el sitio si es diferente. El token QR es un identificador de atribución; no es una contraseña ni permite consultar pedidos.

## 4. Crear el acceso del gerente

1. Crea el usuario en Supabase Authentication.
2. Confirma que puede iniciar sesión con correo y contraseña.
3. Asigna el rol y el UUID del local desde SQL Editor como propietario del proyecto:

```sql
UPDATE auth.users
SET raw_app_meta_data =
  coalesce(raw_app_meta_data, '{}'::jsonb) ||
  jsonb_build_object(
    'role', 'restaurant_manager',
    'restaurant_id', '<RESTAURANT_UUID>'
  )
WHERE email = 'gerente@restaurante.example';
```

4. Comprueba que se modificó exactamente un usuario.
5. Pide al gerente que cierre sesión y vuelva a iniciarla; así recibe un JWT actualizado con el rol y el UUID firmado.
6. Entrega la dirección `/restaurant-dashboard.html` y sus credenciales por un canal privado.

La versión actual asocia cada cuenta gerente a un solo restaurante. No reutilices una misma cuenta para gestionar varios locales.

## 5. Validación obligatoria antes del piloto

En staging, crea dos restaurantes de prueba y dos cuentas gerente distintas. Con un QR válido, completa un pedido de prueba y comprueba:

- El storefront muestra el nombre y la mesa correctos.
- El pedido queda vinculado al restaurante y al código QR en columnas internas.
- El token QR no queda dentro del JSON que recibe la página pública del regalo.
- El gerente A ve únicamente los pedidos y QR del restaurante A.
- El gerente B no ve pedidos, datos de perfil ni QR del restaurante A.
- Un usuario autenticado normal no puede abrir el panel.
- Un visitante anónimo no puede leer directamente las tablas de restaurantes, QR ni pedidos.
- Un QR inactivo o inventado no puede atribuir un pedido.
- El panel no ofrece acciones de aprobación, borrado ni edición.

Para una prueba local de las migraciones:

```bash
npm test
bash scripts/test-sql-migration.sh
```

El workflow de GitHub Actions ejecuta ambas suites sobre un PostgreSQL efímero. Esto no sustituye la comprobación contra el proyecto Supabase de staging.

## 6. Operación comercial acordada con el local

Antes de imprimir o distribuir QR, acuerda por escrito:

- Quién controla el usuario gerente y cómo revocar su acceso.
- Qué mesa/campaña representa cada QR.
- Qué datos del cliente verá el restaurante (en esta versión, pedidos atribuidos y datos operativos limitados).
- Quién verifica comprobantes y aprueba pagos.
- Condiciones de precio, comisión, facturación y soporte.
- Retención de fotos y eliminación de datos.
- Cómo se reemplaza un QR si se imprime mal o se filtra.

## Limitaciones actuales

- El dashboard es de solo lectura; la activación de pagos y la entrega de ZIP Ultra siguen en el panel administrativo global.
- No hay todavía facturación, contratos, liquidación automática de comisiones ni multi-local por una misma cuenta.
- Las fotos nuevas se guardan en `gift_photos_private` y se entregan con URLs firmadas por `get-gift-content`. `user_uploads` permanece público solo para regalos históricos; queda pendiente definir retención/limpieza.
- El módulo de afiliados está pausado mientras se construye su backend autorizado.
- La función de correo no se reactiva desde el navegador.
- El QR no confirma un pago ni acredita que una venta fue cobrada; solo registra la atribución del pedido.

No publiques los QR para clientes reales hasta que todos los controles anteriores hayan sido verificados en staging y el comercio haya aceptado las condiciones operativas.


**Métrica del dashboard:** el número de experiencias activadas refleja estados de pedido (`paid`), lo que incluye demos/cupones. No debe presentarse como cobros ni ingresos. Los pagos todavía requieren conciliación y aprobación manual por el administrador global.
