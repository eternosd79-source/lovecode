# CorazónCódigo — Plan de mejora y control de entregas

## Avance medido de esta rama — 2 de diciembre de 2026

**Avance global estimado: 80%** (ponderado por el peso de cada etapa; se refiere a trabajo implementado en el repositorio, no a producción).

| Etapa | Peso | Avance | Aporte al total |
|---|---:|---:|---:|
| 1. Seguridad | 25% | 90% | 22.50% |
| 2. Backend | 20% | 78% | 15.60% |
| 3. Frontend | 15% | 80% | 12.00% |
| 4. Pruebas | 15% | 96% | 14.40% |
| 5. Rendimiento | 10% | 55% | 5.50% |
| 6. Comercialización | 15% | 66% | 9.90% |
| **Total ponderado** | **100%** | | **79.90% ≈ 80%** |

### Qué significa cada porcentaje

- **Seguridad 90%:** RLS, roles, pedidos/cupones server-side, tokens separados, auditoría y bucket privado para fotos nuevas están en código; faltan staging real, retención de archivos y prueba con usuarios/roles reales.
- **Backend 78%:** además de pedido, precio, cupón y atribución QR, una Edge Function valida el token de regalo y firma las fotos privadas durante una hora. Faltan webhook/verificación PayPhone, afiliados server-side, notificaciones y rate limiting.
- **Frontend 80%:** seguimiento privado, QR de restaurante, dashboard del gerente y subida privada de fotos con preview temporal separado de la ruta persistida; faltan pruebas visuales en dispositivos y optimización final del flujo comercial.
- **Pruebas 96%:** sintaxis de 63 archivos JS, 10 scripts inline en 47 HTML, 3 recursos PWA existentes, 52 pruebas Node y 28 bloques SQL de regresión en PostgreSQL 16 para migraciones 008–011; faltan E2E multi-navegador, staging Supabase real, Lighthouse y pentest.
- **Rendimiento 55%:** Service Worker v4.1 con caché sincronizada, CSS versionado, SVG liviano en cabecera, preconnect de fuentes, carga diferida de QR de pago, headers y respeto de movimiento reducido; faltan mediciones Lighthouse y optimización con datos reales.
- **Comercialización 66%:** QR por mesa/campaña, atribución en la transacción, dashboard de gerente multi-tenant y descarga PNG de QR están implementados y simulados en PostgreSQL; faltan onboarding real, acuerdos comerciales, comisiones y piloto.

## Objetivo

Preparar el repositorio para operar como producto comercial, con seguridad por capas,
pruebas repetibles y una experiencia de cliente clara. Los cambios se desarrollan en
una rama separada; no se despliegan automáticamente a producción.

## Etapas y pesos de seguimiento

| Etapa | Alcance | Peso global |
|---|---|---:|
| 1. Seguridad | RLS, roles, pedidos, cupones, XSS, almacenamiento | 25% |
| 2. Backend | pagos, pedidos, notificaciones, afiliados, recuperación | 20% |
| 3. Frontend | navegación, catálogo, checkout, móvil, accesibilidad | 15% |
| 4. Pruebas | unitarias, integración, regresión, seguridad | 15% |
| 5. Rendimiento | recursos, PWA, caché, SEO, compatibilidad | 10% |
| 6. Comercialización | QR por restaurante, métricas, despliegue, documentación | 15% |
| **Total** | | **100%** |

## Fases y criterios de salida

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

### Etapa 6 — Comercialización
- [x] QR por restaurante/campaña/mesa con token no autenticador y atribución validada por trigger SQL.
- [x] Dashboard de gerente con RLS multi-tenant, métricas básicas, pedidos y QR en solo lectura.
- [x] Herramienta admin para crear restaurantes, emitir/activar/desactivar QR, pausar/reactivar locales y preparar SQL de asignación de gerente.
- [x] Descarga PNG de los QR por mesa/campaña desde el panel de restaurante.
- [ ] Incorporar onboarding comercial, contrato/condiciones, prueba con un comercio y métricas acordadas.
- [ ] Definir comisiones, facturación, soporte y operación.
- [ ] Revisar derechos de música, privacidad y conservación de fotos.
- [ ] Prueba piloto con un restaurante.
- [ ] Despliegue de producción, monitoreo y plan de rollback.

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
