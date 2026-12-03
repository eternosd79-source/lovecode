# CorazónCódigo — Plan de mejora y control de entregas

## Avance medido de esta rama — 2 de diciembre de 2026

**Avance global estimado: 79%** (ponderado por el peso de cada etapa; se refiere a trabajo implementado en el repositorio, no a producción).

| Etapa | Peso | Avance | Aporte al total |
|---|---:|---:|---:|
| 1. Seguridad | 25% | 88% | 22.00% |
| 2. Backend | 20% | 76% | 15.20% |
| 3. Frontend | 15% | 79% | 11.85% |
| 4. Pruebas | 15% | 95% | 14.25% |
| 5. Rendimiento | 10% | 55% | 5.50% |
| 6. Comercialización | 15% | 66% | 9.90% |
| **Total ponderado** | **100%** | | **78.70% ≈ 79%** |

### Qué significa cada porcentaje

- **Seguridad 88%:** controles RLS, rol admin, creación segura, tokens separados y validación de archivos están en código; faltan staging real, bucket privado y prueba con usuarios/roles reales.
- **Backend 76%:** precio, pedido, cupón, expiración y atribución QR se validan en servidor; las RPCs de gerentes devuelven solo referencias/estados/mesa/campaña, sin importes ni datos personales. Faltan webhook/verificación PayPhone, afiliados server-side, notificaciones server-side y rate limiting.
- **Frontend 79%:** seguimiento privado, enlace de regalo, mensajes de confirmación, banner QR de restaurante y panel de lectura para gerentes con recuentos operativos (no cifra ingresos); faltan pruebas visuales en dispositivos y personalización/operación final del piloto.
- **Pruebas 95%:** sintaxis de 63 archivos JS, 10 scripts inline en 47 HTML, 47 pruebas Node y regresiones PostgreSQL 008–010 de RLS, pedidos, QR, auditoría, proyección mínima y aislamiento multi-tenant; faltan E2E multi-navegador, Lighthouse y pentest.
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
- [x] Los regalos compartidos cargan contenido mediante una RPC limitada y solo si el pedido está pagado.
- [x] Eliminadas del personalizador las búsquedas por UUID y por nombre del destinatario.
- [x] Panel administrativo exige `app_metadata.role = admin`.
- [x] Página de pago ya no puede activar un pedido desde el navegador.
- [x] La caché del Service Worker excluye APIs y documentos dinámicos.
- [x] Auditoría de pedidos ampliada a inserciones, actualizaciones y eliminaciones.
- [x] Función de email exige secreto de servidor y escapa datos HTML.
- [ ] Aplicar la migración en Supabase de staging y comprobar políticas reales.
- [ ] Probar flujos anon/auth/admin con claves de prueba.
- [ ] Completar almacenamiento privado y URLs firmadas para fotografías.

### Etapa 2 — Backend
- [x] Pedido creado con precio calculado en servidor y estado controlado.
- [x] Cupón se valida y consume en la misma transacción del pedido.
- [x] Atribución QR y asignación del comercio aplicadas desde un trigger server-side.
- [ ] Confirmación de PayPhone mediante webhook firmado o conciliación verificable.
- [ ] Reimplementar afiliados y comisiones con RPCs de servidor.
- [ ] Limitar abuso del plan demo y validación de cupones.
- [ ] Rehabilitar notificaciones mediante evento servidor-a-servidor.

### Etapa 3 — Frontend
- [x] Código privado explicado y copiable en la confirmación.
- [x] Campo de rastreo solicita el token privado completo.
- [x] Banner de contexto QR y dashboard de gerente con consultas explícitas por comercio.
- [ ] Prueba visual en móviles reales y tablets.
- [ ] Revisión WCAG de contraste, teclado, etiquetas y foco.
- [ ] Revisión de formularios, mensajes de error y estados de carga.
- [ ] Optimización de catálogo y flujo específico para restaurantes.

### Etapa 4 — Pruebas
- [x] Pruebas de regresión estáticas de seguridad añadidas.
- [x] Verificación automática de sintaxis JavaScript añadida.
- [x] GitHub Actions ejecuta sintaxis JS, scripts inline, validación de recursos PWA, regresiones Node y PostgreSQL de migraciones 008/009/010.
- [x] CI verde en GitHub: 62 archivos JavaScript, 10 scripts inline en 47 páginas HTML, 47 pruebas Node y migraciones 008/009/010 con 26 bloques SQL de regresión PostgreSQL (última ejecución confirmada: 3 de diciembre de 2026).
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

1. Hacer backup de la base de datos antes de aplicar las migraciones 008 y 009.
2. Aplicar las migraciones base y 002–007 en staging; después aplicar 008 y 009 en ese orden.
3. Revisar los permisos y tablas existentes: la migración 008 presupone que se aplicaron
   el esquema base y las migraciones 002–007.
4. Asignar el rol mediante `auth.users.raw_app_meta_data` desde SQL Editor como propietario
   del proyecto. Nunca usar `user_metadata` como fuente de autorización.
5. La migración genera tokens nuevos para pedidos históricos. Los clientes antiguos que
   solo tengan el UUID anterior necesitarán recibir su nuevo código por un canal verificado.
6. El bucket `user_uploads` continúa público para compatibilidad con regalos ya creados.
   No almacenar allí fotos sensibles hasta migrar a objetos privados y URLs firmadas.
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
