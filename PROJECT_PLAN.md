# CorazónCódigo — Plan de mejora y control de entregas

## Alcance vigente — 3 de diciembre de 2026

CorazónCódigo es una plataforma B2C de regalos digitales románticos para cualquier persona que quiera sorprender a su pareja. Un restaurante es únicamente un punto de difusión publicitaria: el anuncio en caja invita a escanear un QR, visitar CorazónCódigo, descubrir una experiencia gratuita y conocer el catálogo.

**Fuera de alcance:** vender software a restaurantes, gestionar locales, mesas, cuentas de gerentes o paneles multi-restaurante. Cualquier código heredado para esa operación debe revisarse y retirarse antes de publicar la versión final.

## Medición de avance de la estrategia QR

La auditoría anterior fijó una **base estimada del 58%** para el alcance B2C y la campaña QR. Es una estimación de preparación funcional/comercial, no un recuento de líneas de código ni una certificación de producción.

| Etapa | Trabajo | Peso del proyecto |
|---|---|---:|
| 1 | Publicidad, landing page y recorrido de entrada QR | 9% |
| 2 | Reclamo y entrega controlada del regalo gratuito | 8% |
| 3 | Códigos QR y medición de campañas | 6% |
| 4 | Catálogo, mensajes y conversión | 5% |
| 5 | Pagos, pedidos y entrega de compras | 5% |
| 6 | Seguridad y protección de usuarios/operaciones | 5% |
| 7 | Pruebas integrales y lanzamiento | 4% |
| **Pendiente inicial** | | **42%** |

**Etapa 1 — estado: 100% completada en la rama `marketing/stage-1-qr-landing` (implementación y CI).** Evidencia: ejecución GitHub Actions `47113470047` aprobada el 3 de diciembre de 2026; 52/52 pruebas Node, 63 archivos JS, 12 scripts inline en 49 HTML, 3 recursos PWA, Deno check y regresiones SQL PostgreSQL. No está publicada en producción.

**Etapa 2 — estado: 100% completada en la rama `marketing/stage-2-free-gift` (implementación y CI).** Evidencia: GitHub Actions `47116643672` aprobada el 3 de diciembre de 2026; 54/54 pruebas Node, 63 archivos JS, 12 scripts inline en 49 HTML, 3 recursos PWA, Deno check y regresiones PostgreSQL incluidas las migraciones 008–012 y el bloqueo de regalos vencidos.

La Etapa 2 convierte las experiencias marcadas gratis en pedidos reales: nombre del destinatario, edición de textos, creación server-side, enlace público con `gift_token` separado del token privado de seguimiento y QR para copiar, WhatsApp o descargar. El enlace deja de resolver al superar `expires_at`, aunque el trabajo programado de expiración se retrase.

**Etapa 3 — implementación y CI completadas; integración real pendiente:** creada la migración 013 y la Edge Function `track-campaign-event`; se instrumentan landing, catálogo, creación de regalos, aperturas y pedidos enviados. El panel `admin.html` agrupa métricas por origen, medio, campaña y ubicación del QR. La medición usa etiquetas UTM temporales de sesión; no registra nombres, órdenes, enlaces de regalo ni IP sin protección. El limitador usa HMAC de IP y un máximo de 600 eventos por ventana horaria, con rutina de limpieza de hashes de más de 24 horas.

**Evidencia CI de la Etapa 3:** GitHub Actions `47257638124` aprobada el 3 de diciembre de 2026 (hora de Ecuador), en el commit `2a33a312c03916bed33dd4095afbb56310f4906f`. Pasaron `deno check` para las dos Edge Functions, la suite JavaScript/seguridad, los smoke tests, 64 archivos JavaScript, 12 scripts inline en 49 HTML, 3 recursos PWA y la aplicación de migraciones/regresiones PostgreSQL que incluye la 013. Esta validación usa PostgreSQL efímero de CI; no modifica la instancia Supabase conectada.

**Pendientes de cierre de la Etapa 3:** identificar o disponer de un Supabase staging separado, aplicar allí las migraciones 012–013, desplegar `track-campaign-event`, configurar `CAMPAIGN_RATE_LIMIT_SECRET`, `ALLOWED_ORIGINS` y el job horario `pg_cron`, y probar el escaneo real del QR con apertura del regalo en otro dispositivo. La analítica falla de forma independiente y no debe bloquear los regalos ni los pedidos.

**Auditoría de la conexión Supabase disponible (3 de diciembre de 2026):** solo hay un proyecto activo conectado y no se confirmó que sea staging. Su historial registra únicamente `002`, `003` y `20260413215000_init_schema`; no tiene Edge Functions desplegadas y no aparecen aplicadas las migraciones 008–013. Por seguridad, no se ejecutaron migraciones ni despliegues sobre esa instancia.

**Hallazgos críticos que pasan a la Etapa 6:** `public.Pedidos` tiene RLS desactivado; existen dos vistas con comportamiento SECURITY DEFINER (`affiliate_summary` y `orders_with_time_left`); 10 funciones SECURITY DEFINER son ejecutables por `anon` y/o `authenticated`; 13 funciones tienen `search_path` mutable; la protección de contraseñas filtradas está desactivada y existe una combinación de políticas permisivas duplicadas en `orders`. Debe revisarse el uso de cada objeto y definirse sus permisos antes de corregirlos; habilitar RLS sin políticas apropiadas puede bloquear el sistema. No se aplicó ninguna remediación automática.

**Etapa 4 — catálogo y conversión (80% estimado; implementación y CI aprobadas):** el catálogo queda con 32 experiencias y rutas existentes; se retiró la referencia rota a `Boulevard_Pareja` y se incorporaron `perdon_osito` y `cover_girl` con campos de texto personalizables. La migración 008 y `supabase_schema.sql` sincronizan los 32 slugs y nombres con el catálogo. El filtro Reconciliación encuentra «¿Me Perdonas?», el filtro Premium incluye también la Suite 3 Actos, y los enlaces directos admiten categorías con o sin tildes. Se añadieron contador de resultados accesible, estado `aria-pressed`, estado vacío, fallback de miniatura, grid responsive y miniaturas canvas para las dos experiencias nuevas.

Los botones «Personalizar y Comprar» ahora abren el asistente conectado a `create_order_secure`; se corrigió el listener para usar `event.currentTarget`. La ruta heredada `personalizar.html?t=...` se conserva como redirección al checkout seguro y preserva `utm_source`, `utm_medium`, `utm_campaign`, `utm_content` y el contexto `qr`. La foto privada entregada por la función de regalos puede integrarse en la portada Cover Girl. El Service Worker subió a `cc-v4.2.0` y precarga `style.css?v=8`.

**Evidencia CI de la Etapa 4:** GitHub Actions `47261695874` aprobada el 3 de diciembre de 2026 (hora de Ecuador), sobre el commit `b59544270765bb4b0504405cd662fd4d4836226f`. Pasaron 61 pruebas Node (0 fallos), sintaxis de 64 archivos JavaScript, 12 bloques inline en 49 HTML, los dos `deno check`, smoke tests de las 32 rutas, y aplicación de migraciones/regresiones PostgreSQL.

**Pendientes de cierre de la Etapa 4:** prueba visual y funcional de las 32 experiencias en escritorio, tablet y móvil; comprobar cada formulario dinámico y sus textos en la vista previa; probar fotos privadas, música, condiciones/precios y errores; revisar teclado, foco, contraste y carga real del checkout. No sumar sus 5 puntos hasta completar estos controles y validar el recorrido en navegador.



**Avance ponderado cerrado: 75% (58% base + 9 + 8 puntos).** La etapa 3 ya tiene código y CI aprobados, pero sus seis puntos no se suman al avance cerrado hasta validar la integración en staging y el recorrido real. Esta cifra mide hitos validados, no certifica operación en producción.

**Pendiente antes de promocionar públicamente:** implementar y probar límites antiabuso/rate limiting del regalo gratis (Etapa 6), aplicar y validar las migraciones en un Supabase staging real y completar pruebas de extremo a extremo.

### Criterio para declarar el proyecto al 100%

- La persona llega desde el QR de campaña y entiende la oferta.
- Puede reclamar/usar el regalo gratuito según las condiciones publicadas.
- Puede descubrir el catálogo y realizar una compra.
- Los pedidos y pagos se confirman y entregan correctamente.
- La seguridad, la privacidad y los límites antiabuso están probados.
- Las métricas muestran el rendimiento de las campañas sin recopilar datos innecesarios.
- La web se prueba en navegadores y móviles, y el despliegue tiene respaldo y rollback.

## Objetivo

Preparar el repositorio para operar como producto comercial, con seguridad por capas,
pruebas repetibles y una experiencia de cliente clara. Los cambios se desarrollan en
una rama separada; no se despliegan automáticamente a producción.

## Ponderación técnica anterior (histórica; no usar para el porcentaje de la campaña B2C)

| Etapa | Alcance | Peso global |
|---|---|---:|
| 1. Seguridad | RLS, roles, pedidos, cupones, XSS, almacenamiento | 25% |
| 2. Backend | pagos, pedidos, notificaciones, afiliados, recuperación | 20% |
| 3. Frontend | navegación, catálogo, checkout, móvil, accesibilidad | 15% |
| 4. Pruebas | unitarias, integración, regresión, seguridad | 15% |
| 5. Rendimiento | recursos, PWA, caché, SEO, compatibilidad | 10% |
| 6. Comercialización | QR por restaurante, métricas, despliegue, documentación | 15% |
| **Total** | | **100%** |

## Registro técnico heredado de la rama de hardening

### Etapa 1 — Seguridad
- [x] Rama aislada de trabajo creada.
- [x] Migración de endurecimiento RLS y política por rol administrativo preparada.
- [x] Creación de pedidos y consumo de cupón centralizados en RPC.
- [x] Seguimiento basado en token privado, no prefijo de UUID.
- [x] Token compartible de regalo separado del token privado de seguimiento.
- [x] Los regalos compartidos cargan contenido mediante una Edge Function que valida el token con una RPC y solo entrega pedidos activos.
- [x] Eliminadas del personalizador las búsquedas por UUID y por nombre del destinatario.
- [x] Panel administrativo exige `app_metadata.role = admin`.
- [x] Página de pago ya no puede activar un pedido desde el navegador.
- [x] La caché del Service Worker excluye APIs y documentos dinámicos.
- [x] Auditoría de pedidos ampliada a inserciones, actualizaciones y eliminaciones.
- [x] Función de email exige secreto de servidor y escapa datos HTML.
- [x] Fotos nuevas usan bucket privado `gift_photos_private`, límite de 5 MB y MIME permitido; no hay política de lectura anónima.
- [x] Edge Function `get-gift-content` firma medios privados solo después de validar el token de regalo; URLs con una hora de vigencia.
- [ ] Definir retención y limpieza automática de fotos privadas huérfanas.
- [ ] Aplicar la migración en Supabase de staging y comprobar políticas reales.
- [ ] Probar flujos anon/auth/admin con claves de prueba.
- [x] Almacenamiento privado para fotos nuevas y URLs firmadas por token de regalo.
- [ ] Migrar/gestionar por separado las fotos antiguas de `user_uploads` sin romper enlaces ya compartidos.

### Etapa 2 — Backend
- [x] Pedido creado con precio calculado en servidor y estado controlado.
- [x] Cupón se valida y consume en la misma transacción del pedido.
- [x] Edge Function entrega el contenido del regalo y firma imágenes de `gift_photos_private` después de validar el token.
- [x] Atribución QR y asignación del comercio aplicadas desde un trigger server-side.
- [ ] Confirmación de PayPhone mediante webhook firmado o conciliación verificable.
- [ ] Reimplementar afiliados y comisiones con RPCs de servidor.
- [ ] Limitar abuso del plan demo y validación de cupones.
- [ ] Rehabilitar notificaciones mediante evento servidor-a-servidor.

### Etapa 3 — Frontend
- [x] Código privado explicado y copiable en la confirmación.
- [x] Campo de rastreo solicita el token privado completo.
- [x] Las fotos locales se suben a un bucket privado; el preview usa un `blob:` temporal que nunca se persiste en el pedido.
- [x] Banner de contexto QR y dashboard de gerente con consultas explícitas por comercio.
- [ ] Prueba visual en móviles reales y tablets.
- [ ] Revisión WCAG de contraste, teclado, etiquetas y foco.
- [ ] Revisión de formularios, mensajes de error y estados de carga.
- [ ] Optimización de catálogo y flujo específico para restaurantes.

### Etapa 4 — Pruebas
- [x] Pruebas de regresión estáticas de seguridad añadidas.
- [x] Verificación automática de sintaxis JavaScript y de tipos de la Edge Function con Deno añadidas.
- [x] Panel administrativo: mensaje de error remoto escapado antes de insertarlo en HTML, con regresión automatizada.
- [x] Smoke tests de catálogo y planes integrados a `npm test`; el plan retirado Hub se rechaza como desconocido.
- [x] La función de regalos limita el cuerpo HTTP transmitido a 2 KB y rechaza JSON que no sea un objeto; regresión automatizada incluida.
- [x] GitHub Actions ejecuta sintaxis JS, scripts inline, validación PWA, pruebas Node, Deno check y regresiones PostgreSQL 008–011.
- [x] CI verde en GitHub: 63 archivos JavaScript, 10 scripts inline en 47 HTML, 3 recursos PWA, 52/52 pruebas Node y migraciones 008–011 con 28 bloques SQL de regresión PostgreSQL (última ejecución confirmada: 3 de diciembre de 2026).
- [ ] Confirmar en el head actual la comprobación `deno check` de `get-gift-content`.
- [ ] Pruebas de integración contra Supabase staging.
- [ ] Pruebas E2E en Chromium, Firefox y WebKit.
- [ ] Pentest controlado y revisión de hallazgos.

### Etapa 5 — Rendimiento
- [x] API y documentos dinámicos excluidos del Cache Storage.
- [x] Cache PWA v4.1 sincronizada con CSS v7 y logo SVG vectorial.
- [x] Recursos de pago diferidos y preconnect para fuentes.
- [x] Cache version actualizado para invalidar caché antigua.
- [x] Encabezados HTTP básicos añadidos para Netlify.
- [ ] Lighthouse móvil y correcciones de LCP, CLS e INP.
- [ ] Auditoría de tamaños de imágenes, fuentes, scripts y música.
- [ ] Revisar caché PWA, modo offline y actualizaciones.

### Funciones multi-restaurante heredadas — fuera del alcance del producto
- [ ] Retirar del alcance final las cuentas de restaurantes, mesas, gerentes, panel multi-tenant y gestión de locales.
- [ ] Conservar únicamente el concepto de campaña publicitaria QR y atribución de tráfico que sea útil para CorazónCódigo.
- [ ] No publicar ni fusionar las funciones B2B multi-restaurante como producto.
- [ ] La validación comercial consiste en probar la publicidad de CorazónCódigo en un establecimiento como canal de captación, no como cliente de software.

## Riesgos y requisitos para el despliegue

1. Hacer backup de la base de datos antes de aplicar las migraciones 008–011.
2. Aplicar las migraciones base y 002–007 en staging; después aplicar 008, 009, 010 y 011 en ese orden.
3. Revisar los permisos y tablas existentes: la migración 008 presupone que se aplicaron
   el esquema base y las migraciones 002–007.
4. Asignar el rol mediante `auth.users.raw_app_meta_data` desde SQL Editor como propietario
   del proyecto. Nunca usar `user_metadata` como fuente de autorización.
5. La migración genera tokens nuevos para pedidos históricos. Los clientes antiguos que
   solo tengan el UUID anterior necesitarán recibir su nuevo código por un canal verificado.
6. El bucket `user_uploads` permanece público solo para fotos históricas. Las fotos nuevas van a `gift_photos_private` y se entregan mediante `get-gift-content`. Define aún retención y limpieza de objetos huérfanos.
7. Las funciones de afiliados están pausadas en el frontend hasta su migración segura.
8. La notificación por correo queda desactivada desde el checkout y requiere invocación
   desde un flujo de servidor con `EDGE_SHARED_SECRET`.

## Cómo ejecutar las pruebas

Requiere Node.js 20 o superior:

```bash
npm test
```

El control automático verifica sintaxis JavaScript, scripts inline, archivos locales declarados por PWA/Service Worker e invariantes de seguridad. No sustituye pruebas E2E, integración contra Supabase staging, revisión manual ni pentesting.

## Política de publicación

- Trabajar en una rama de mejora.
- Exigir CI exitoso y revisión del pull request.
- Aplicar migraciones primero en staging.
- Validar una compra completa con un pedido de prueba.
- Publicar a producción solo después de aprobación explícita y backup.
