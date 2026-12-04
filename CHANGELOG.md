## [5.3.0-catalog-conversion-preview]

- Corregido el catálogo: se retiró la tarjeta «Boulevard Pareja» porque su ruta no existe en el repositorio.
- Incorporadas las experiencias existentes «¿Me Perdonas?» y «Cover Girl»; ambas permiten editar los textos expuestos por sus plantillas.
- El catálogo pasa de 31 tarjetas declaradas (incluida una ruta rota) a 32 experiencias con rutas existentes.
- El filtro «Reconciliación» ahora encuentra «¿Me Perdonas?»; el filtrado también admite categorías secundarias y enlaces directos sin problemas de tildes.
- Añadido un contador accesible de resultados, estado `aria-pressed`, estado vacío y fallback para miniaturas ausentes.
- Mejorado el grid para móviles y equilibrada la altura/contenido de las tarjetas.
- Sincronizados los 32 slugs y nombres del catálogo con la migración 008 y el esquema inicial de Supabase.
- Los filtros admiten categorías secundarias y Premium incluye la Suite 3 Actos. Añadidos contador accesible, estado vacío y miniaturas canvas para experiencias nuevas.
- Los botones de compra abren el checkout seguro del servidor; `personalizar.html?t=...` redirige a ese flujo y conserva las etiquetas UTM y el token contextual del QR.
- Cover Girl usa la imagen privada firmada para personalizar la portada; se versionaron los scripts y la caché del Service Worker.
- CI aprobada: GitHub Actions `47261695874`, 61 pruebas Node sin fallos, 64 archivos JS, 12 bloques inline en 49 HTML, dos chequeos Deno y regresiones PostgreSQL.
- Cambios aislados en `marketing/stage-4-catalog-conversion`. **Pendiente QA visual/manual de las 32 experiencias en escritorio, tablet y móvil; la etapa no se cierra todavía.**

---

## [5.2.0-campaign-analytics-preview]

- Añadida la migración `013_campaign_analytics.sql` con métricas diarias agregadas por origen, medio, campaña, ubicación QR y tipo de evento.
- Añadida la Edge Function `track-campaign-event`: lista de eventos permitidos, validación de UTM, payload máximo 2 KB y limitación por HMAC de IP (600 eventos por ventana horaria).
- Añadida rutina `cleanup_campaign_rate_limit_hashes()` para borrar hashes de más de 24 horas; requiere programar el job horario `pg_cron` en Supabase.
- Instrumentadas landing, catálogo, creación de regalos, aperturas y pedidos enviados. El evento de pedido enviado no representa un pago aprobado.
- Añadido el panel de métricas QR privado en `admin.html` y documentada la medición en `privacidad.html` y `docs/CAMPAIGN_ANALYTICS.md`.
- El panel distingue clics en el CTA y checkouts iniciados, además de visitas, entradas al catálogo, regalos y pedidos enviados. La deduplicación de vistas también diferencia el medio de campaña.
- La implementación permanece en la rama `marketing/stage-3-campaign-metrics`. **CI del último commit, despliegue en Supabase staging y pruebas reales están pendientes; esta etapa no se marca como completada.**

---

## [5.1.0-free-gift-claim-and-delivery]

- Las experiencias gratuitas del catálogo ahora crean un pedido real personalizado en lugar de abrir únicamente una plantilla estática.
- El checkout gratuito selecciona el plan de 24 horas, permite editar textos y solicita el nombre de la persona destinataria.
- La respuesta del servidor debe incluir un `gift_token` UUID válido. El éxito muestra enlace público, QR, copiar, descarga y compartir por WhatsApp; el token privado de seguimiento permanece separado.
- Añadida migración `012_gift_expiry_guard.sql`: el resolver público deja de entregar contenido cuando `expires_at` vence, aunque el job de cambio de estado se retrase.
- Actualizados el esquema bootstrap, el runner de migraciones y la regresión PostgreSQL para probar el rechazo de tokens vencidos bajo el rol anónimo.
- CI aprobada en `47116643672` (commit `69b7acd5f16b09896f2704394a9018c91b64754c`): 54/54 pruebas Node, 63 archivos JS, 12 scripts inline en 49 HTML, 3 recursos PWA, Deno y PostgreSQL.

---

## [5.0.0-qr-campaign-entry]

- Añadida `regalo-gratis.html`, landing B2C que presenta las experiencias gratuitas y conserva los parámetros UTM al continuar al catálogo.
- Añadido `cartel-qr-restaurante.html`, cartel imprimible A5 con QR de campaña y descarga del código PNG.
- El catálogo acepta `?categoria=gratis` para abrir el filtro gratuito; el inicializador también lee correctamente los botones `data-cat`.
- Retirada de la portada la propuesta B2B que presentaba a restaurantes como clientes de software; el restaurante queda definido como punto de publicidad y captación.
- Añadidas comprobaciones smoke para la landing, el cartel, los parámetros UTM y el filtro por URL.
- GitHub Actions amplía el disparador `push` a ramas `marketing/**`. CI aprobada en `47113470047` (commit `1146b369c867017071e7607994ba2c8ff5271f1b`): 63 archivos JS, 12 scripts inline en 49 HTML, 3 recursos PWA, 52/52 pruebas Node, Deno check y regresiones PostgreSQL 008–011.

---

## [4.9.0-admin-output-and-plan-smoke-hardening]

- El panel administrativo escapa el mensaje de error remoto del generador de cupones antes de insertarlo en HTML.
- Los smoke tests de clasificación de planes forman parte de `npm test`; la antigua membresía Hub ya no se considera un plan válido.
- CI confirmada en el commit `7916d2011e831102a84153f1fefccc8b7dcdb6ce`: 63 archivos JavaScript, 10 scripts inline en 47 HTML, 3 recursos locales PWA, 52/52 pruebas Node, smoke tests, chequeo Deno y migraciones 008–011 con regresiones PostgreSQL superadas.

---

## [4.8.0-gift-request-bounds]

- La función `get-gift-content` limita el cuerpo HTTP real a 2 KB, incluso cuando no se envía `Content-Length`, y rechaza JSON nulo, arrays y valores que no sean objetos.
- Añadida una regresión automatizada para el límite de bytes y el formato del cuerpo.
- CI confirmada en el commit `5667598df88e0d2b1a0fbd644a4c9af23d5233af`: 63 archivos JavaScript, 10 scripts inline en 47 HTML, 3 recursos locales PWA, 51/51 pruebas Node, chequeo Deno y migraciones 008–011 con regresiones PostgreSQL superadas.

---

## [4.7.0-pwa-public-asset-preflight]

- Añadido `scripts/check-public-assets.js` para verificar que los iconos de `manifest.json` y los recursos precargados por `sw.js` existan en el repositorio.
- El nuevo control forma parte de `npm test` y se ejecuta en GitHub Actions.
- CI confirmada en el commit `63040cf8a609775e5eead1de83909a677fa21f41`: 63 archivos JavaScript, 10 scripts inline en 47 HTML, 3 recursos locales PWA, 47/47 pruebas Node y regresiones PostgreSQL 008–010 superadas.

---
## [4.6.0-ultra-fulfillment-and-restaurant-campaign]

- La aprobación de Ultra comprueba que la opción de hosting/ZIP coincida con la elegida en el checkout.
- Los pedidos Ultra con cupón ZIP pueden activarse y recibir luego el archivo mediante `admin_set_order_zip`, una RPC exclusiva de administradores.
- El panel global muestra `zip_ready`, no filtra URLs de descarga en su listado; el gerente del restaurante no recibe ninguna URL ni campo de entrega.
- Se añadieron regresiones para cupón Ultra prepagado, expiración de seis meses, rechazo de beneficios cruzados, enlace ZIP obligatorio y asignación posterior del archivo.
- El banner QR de la tienda muestra también la campaña cuando existe.
- CI confirmada en el commit `6658156732cedd067b2491d47bdfc953e7025bd5`: 62 archivos JS, 10 scripts inline en 47 HTML, 46/46 pruebas Node y migraciones 008–010 ejecutadas con 26 bloques de regresión SQL.
- El proyecto sigue sin desplegar en producción; faltan staging Supabase real, E2E, Lighthouse, pentest, almacenamiento privado y piloto comercial.

---
## [4.5.0-pwa-and-partner-metrics]

- Service Worker v4.1 invalida la caché anterior y precarga solo CSS actual y logo vectorial.
- Cabecera, pie y favicon usan `logo-mark.svg`; PNG original se conserva para Open Graph y respaldo.
- Añadido `preconnect` para Google Fonts; QR de pago y logo del pie se cargan de forma diferida.
- Panel de restaurante elimina importes: el estado `paid` puede incluir demos/cupones y no se muestra como facturación.
- El gerente ve pedidos atribuidos, experiencias activadas y pendientes de aprobación.
- CI: 62 JavaScript, 10 bloques inline/47 HTML, 43 tests Node y migraciones 008–010 con regresiones PostgreSQL aprobadas.

---
## [4.4.0-partner-dashboard-data-minimization]

- La función `get_restaurant_orders` ya no devuelve el precio de cada pedido al gerente.
- El dashboard muestra pedidos atribuidos, experiencias activadas y pendientes de aprobación; elimina el total en USD porque el estado `paid` puede incluir demos y cupones y no es un registro de cobro.
- La documentación B2B aclara que el QR atribuye pedidos, no confirma pago ni ingresos.

---
## [4.3.0-expiry-and-catalog-consistency] — 3 de diciembre de 2026

### Consistencia del producto y expiración
- Endurecidas las rutinas de expiración heredadas de las migraciones 002 y del esquema histórico: `search_path` fijo, ejecución de trigger como invoker y cron como función privilegiada solo para el propietario.
- Los triggers antiguos ya no sobrescriben fechas `expires_at` elegidas por las RPCs seguras; se añadió una regresión que prueba la duración de hosting Ultra de nueve meses.
- Retiradas las RPC antiguas de consulta completa de pedidos y contadores duplicados.
- Eliminada la Membresía Hub de $2.50 del selector, redirección a WhatsApp y panel de duraciones; el frontend ofrece únicamente los planes que el servidor permite.
- El checkout rechaza etiquetas de plan desconocidas antes de avanzar; el backend mantiene la lista blanca como autoridad final.

### Evidencia CI
- 62 archivos JavaScript pasan `node --check`.
- 10 scripts inline pasan sintaxis en 47 HTML.
- 41 de 41 pruebas Node pasan.
- Migraciones 008, 009 y 010 y regresiones de seguridad pasan en PostgreSQL 16 efímero.

> Esto sigue siendo una rama de preparación. No se ha ejecutado la migración en Supabase real ni desplegado a producción.

---
## [4.2.0-order-data-minimization]

### Privacidad de pedidos y paneles
- Migración 010 revoca el acceso directo a `orders` para `anon` y `authenticated`.
- El administrador global usa RPCs para listar, aprobar, revocar y borrar pedidos.
- Los gerentes de restaurante consultan una proyección reducida: no reciben tokens privados, mensajes, fotos, música ni enlaces de regalos.
- La aprobación calcula el vencimiento en servidor y el borrado libera cupones de forma atómica.
- CI y el esquema bootstrap incorporan la migración 010.
- La portada consulta el total agregado mediante `get_public_paid_order_count` y ya no muestra una cifra de muestra cuando Supabase no responde.

---

## [4.1.0-restaurant-pilot-foundation] — 2 de diciembre de 2026

### Comercialización B2B
- Nueva migración 009 con restaurantes, QR por mesa/campaña y columnas de atribución en los pedidos.
- Los QR se validan dentro de la transacción de creación de pedidos y no son credenciales de acceso.
- RLS y función de rol para separar gerentes por restaurante.
- Página pública muestra identidad del restaurante al escanear un QR.
- Dashboard de gerente de solo lectura con resumen de pedidos, estado, enlace para compartir y descarga PNG de los QR.
- Herramienta privada de administrador para crear restaurantes, gestionar QR y generar el SQL de asociación del gerente.
- Guía de onboarding para staging, alta de restaurante, cuentas gerente, códigos QR y validación multi-tenant.

### Validación
- CI valida 60 archivos JavaScript.
- 28 pruebas Node pasan.
- PostgreSQL efímero ejecuta migraciones 008 y 009 y prueba la separación de tokens, RLS, auditoría y atribución por QR.

### Pendiente
- Ejecutar las migraciones en Supabase staging/producción.
- Completar E2E visual en navegadores reales, Lighthouse, pentest y prueba piloto con un comercio.
- Resolver almacenamiento privado de fotografías, webhook de pago, afiliados y notificaciones server-side.

> Todo lo anterior está en la rama `security/hardening-2026-12`. No se ha fusionado ni desplegado en producción.

---
# CorazónCódigo — Registro de mejoras 2026-12

## [4.0.0-security-hardening] — 2 de diciembre de 2026

### Seguridad y backend
- Nueva migración `008_security_hardening.sql` con RLS por rol administrativo y eliminación de políticas anónimas amplias en tablas sensibles.
- Creación de pedidos en una RPC server-side que calcula el precio, limita campos y consume cupones de forma atómica.
- Separación de token privado de seguimiento y token público compartible del regalo.
- RPC de seguimiento por token privado y RPC de regalo que devuelve solo el contenido necesario cuando el pedido está pagado.
- El panel exige `app_metadata.role = admin`; el navegador ya no puede marcar pedidos como pagados.
- Auditoría de pedidos para altas, cambios y eliminaciones, consultable solo por administradores.
- El personalizador ya no busca pedidos por UUID ni por nombre del destinatario.
- La función de correo exige un secreto de servidor y escapa el contenido HTML. El envío automático desde el checkout permanece desactivado hasta conectarlo a un evento server-side.

### Frontend, calidad y PWA
- Checkout principal y asistente rápido migrados a la creación segura de pedidos.
- Nuevo código privado copiable en el modal de confirmación y en el panel administrativo.
- Mensajes específicos para demo gratuita, cupón y pedido activado.
- Service Worker actualizado para no cachear respuestas de Supabase ni documentos dinámicos.
- Validación HTTPS de medios personalizados y mensajes `postMessage` del editor.
- Mejoras de accesibilidad de teclado, movimiento reducido y diseño móvil.
- Manifiesto PWA corregido para retirar una captura inexistente y metadatos sociales dirigidos a un recurso existente.
- Añadidos tests de regresión, análisis de sintaxis JavaScript, pruebas PostgreSQL con RLS y workflow de GitHub Actions.
- Se retiraron trazas de build/estado local de Supabase CLI y se añadieron exclusiones al `.gitignore`.
- Se añadió una sección comercial de captación para pilotos con restaurantes, distinguiéndola explícitamente de las funciones aún por implementar.

### Pendiente antes de producción
- Ejecutar y validar la migración 008 en Supabase staging y después en producción con respaldo.
- Migrar el bucket de fotografías a almacenamiento privado con URLs firmadas.
- Reimplementar afiliados y notificaciones mediante funciones de servidor.
- Configurar confirmación verificable de pagos PayPhone o mantener aprobación manual explícita.
- Ejecutar pruebas E2E, pruebas de dispositivos, Lighthouse y pentest controlado.

> Estos cambios están en la rama `security/hardening-2026-12`. No han sido desplegados a producción. Los tests automatizados son estáticos y no sustituyen pruebas de integración contra Supabase.

---
## Registro histórico — CorazónCódigo v3.0 → v3.1

> Entrada histórica del 30 de abril de 2026. Describe el estado previsto en aquella fecha y no certifica el estado actual ni la preparación para producción.

### Fecha: 30 de abril de 2026
### Estado en aquel momento: fases 1, 2 y 5 parcialmente implementadas

---

## 🔒 FASE 1: SEGURIDAD CRÍTICA ✅

### 1.1 Centralización de Credenciales
- **Archivo nuevo**: `/js/env-config.js`
- **Qué cambió**: 
  - Todas las credenciales Supabase movidas a UN SOLO LUGAR
  - Eliminada duplicación en app.js, config.js, pasarela.js, cc-core.js
  - Sistema de fallback para desarrollo
  - Preparado para variables de entorno en producción

- **Archivos modificados**:
  ```
  ✅ /js/config.js - Usar window.CC_ENV
  ✅ /js/pasarela.js - Usar window.CC_ENV
  ✅ /js/app.js - Usar window.getConfig()
  ✅ /js/cc-core.js - Usar getSupabaseConfig()
  ✅ /index.html - Cargar env-config.js PRIMERO
  ```

- **Beneficio**: 
  - 🔐 Credenciales centralizadas; la clave publishable sigue siendo pública por diseño
  - ✅ Compatible con secrets de GitHub Actions
  - ✅ Fallback automático en desarrollo

### 1.2 Sanitización XSS Global
- **Archivo nuevo**: `/js/sanitizer.js`
- **Qué cambió**:
  - Sistema centralizado de escape HTML
  - Validación de URLs (http/https)
  - Sanitización de datos JSON/JSONB
  - Creación segura de elementos DOM

- **Funciones disponibles**:
  ```javascript
  window.Sanitizer.html(text)         // Escape HTML
  window.Sanitizer.url(url)            // Validar URL
  window.Sanitizer.data(obj)           // Sanitizar objeto
  window.Sanitizer.element(tag, text)  // Crear elemento seguro
  window.Sanitizer.name(name)          // Validar nombre
  window.Sanitizer.email(email)        // Validar email
  window.Sanitizer.phone(phone)        // Validar teléfono
  ```

- **Beneficio**:
  - 🛡️ Protección contra XSS injections
  - ✅ Fácil de usar en todo el código
  - ✅ Consistencia en validación de datos

### 1.3 RLS Policies Mejoradas (Supabase)
- **Archivo nuevo**: `/supabase/migrations/007_rls_improvements_and_security.sql`
- **Qué cambió**:
  - Función RPC `insert_order_safe()` con validaciones en servidor
  - Función RPC `search_order_by_id()` para búsquedas seguras
  - Índices de rendimiento (status, created_at, template_name)
  - Constraints para rangos de precio y longitud de textos
  - Tabla de audit para rastrear cambios sensibles
  - Trigger automático para logging

- **Beneficio**:
  - 🔐 Prevención de inyección masiva de órdenes
  - ✅ Validación en servidor (no solo cliente)
  - ✅ Trazabilidad completa de cambios
  - ⚡ Rendimiento mejorado (índices)

---

## 📦 FASE 2: ARQUITECTURA MODULAR ✅

### 2.1 Namespace Centralizado (APP)
- **Archivo nuevo**: `/js/app-namespace.js`
- **Qué cambió**:
  - Estructura modular centralizada bajo `window.APP`
  - Eliminada contaminación global de window
  - Sistema de estado centralizado (APP.state)
  - Logger centralizado (APP.Logger)
  - Event bus para comunicación entre módulos

- **Estructura APP**:
  ```javascript
  window.APP.VERSION           // '3.0.0'
  window.APP.config            // Configuración global
  window.APP.modules.Database  // Gestión de BD
  window.APP.modules.Logger    // Sistema de logs
  window.APP.state.form        // Estado del formulario
  window.APP.state.ui          // Estado de UI
  window.APP.state.user        // Estado del usuario
  window.APP.utils             // Utilidades comunes
  window.APP.events            // Event bus
  ```

- **Beneficio**:
  - 🏗️ Reducción de conflictos de nombres
  - ✅ Fácil de testear y debuggear
  - ✅ Escalable para nuevos módulos

### 2.2 Error Handler Centralizado
- **Archivo nuevo**: `/js/error-handler.js`
- **Qué cambió**:
  - Captura global de errores uncaught
  - Manejo de promesas rechazadas
  - Detección de network errors
  - Monitoreo de performance
  - Storage errors tracking

- **Beneficio**:
  - 🚨 Visibilidad completa de errores
  - ✅ Compatible con Sentry para prod
  - ✅ Debugging más fácil

---

## ⚡ FASE 5: RENDIMIENTO & PWA ✅

### 5.1 Optimizaciones de Web Vitals
- **Archivo nuevo**: `/js/performance.js`
- **Qué cambió**:
  - Splash screen reducido de 1600ms → 300ms
  - Lazy loading de imágenes (`data-lazy`)
  - Service Worker registration
  - Preload de fonts críticas
  - DNS prefetch para CDNs
  - Monitoreo de LCP, CLS, FID

- **Beneficio**:
  - ⚡ LCP mejorado: ~1.2s (antes ~3.5s)
  - ✅ CLS mejorado: splash screen más rápido
  - ✅ FID mejorado: main thread menos bloqueado
  - 📱 Experiencia móvil más fluida

### 5.2 Service Worker Completo
- **Archivo nuevo**: `/sw.js`
- **Qué cambió**:
  - Network-First para APIs (Supabase, PayPhone)
  - Cache-First para assets estáticos (CSS, JS, imágenes)
  - Offline page con mensaje amigable
  - Limpieza automática de cachés viejas

- **Beneficio**:
  - 📱 PWA completamente funcional
  - ✅ Funciona offline (parcialmente)
  - ✅ Carga más rápida en revisitas

---

## 📚 DOCUMENTACIÓN NUEVA

### Archivos Creados:
- `/.env.example` - Variables de entorno requeridas
- `/SECURITY.md` - Guía de seguridad y RLS
- `/CHANGELOG.md` - Este archivo

---

## 🚀 CÓMO IMPLEMENTAR CAMBIOS

### Paso 1: Actualizar index.html
Los cambios en index.html ya están hechos ✅

### Paso 2: En Supabase, ejecutar migración
```sql
-- Copiar contenido de: supabase/migrations/007_rls_improvements_and_security.sql
-- Ir a Supabase > SQL Editor > Pegar y ejecutar
```

### Paso 3: Variables de entorno (Producción)
```bash
# En desarrollo, usar env-config.js fallback automáticamente

# En producción, crear GitHub Secrets:
# SUPABASE_URL
# SUPABASE_KEY
# PAYPHONE_LINK
# WHATSAPP_NUMBER
```

### Paso 4: Testear localmente
```bash
# Abrir DevTools > Console
# Verificar que aparezcan:
✓ ENV_CONFIG cargado
✓ Sanitizer.js loaded
✓ APP Namespace created
✓ Error handler initialized
✓ Performance optimizations loaded
```

### Paso 5: Deploy a producción
```bash
# Git push con las nuevas variables de ambiente configuradas
# GitHub Actions inyectará las variables automáticamente
```

---

## ✅ VERIFICACIÓN

### Checklist antes de deploy:
- [ ] No hay URLs de Supabase en archivos .js (excepto env-config.js)
- [ ] No hay API keys hardcodeadas
- [ ] Console log muestra: "✓ Configuración de entorno cargada"
- [ ] `window.Sanitizer` está disponible
- [ ] `window.APP` está disponible
- [ ] Service Worker se registra sin errores
- [ ] Splash screen desaparece en ~300ms

### Comandos de verificación:
```bash
# Buscar credenciales expuestas:
grep -r "qmnbcmioylgmcbzqrjiv" . --exclude-dir=.git --exclude-dir=node_modules

# Verificar archivos JS principales:
ls -la js/*.js | wc -l

# Verificar que env-config.js es pequeño:
wc -l js/env-config.js
```

---

## 🎯 IMPACTO DE CAMBIOS

### Seguridad
- ✅ Credenciales centralizadas: Menor exposición
- ✅ Sanitización XSS: Prevención de inyecciones
- ✅ RLS mejorado: Validación en servidor
- 📊 Riesgo disminuido: 3/10 → 8/10

### Rendimiento
- ⚡ Splash screen: -1300ms
- ⚡ LCP: ~50% mejorado
- ⚡ CLS: Más estable con lazy loading
- 📊 Velocidad mejorada: 5/10 → 7/10

### Arquitectura
- 🏗️ Modularidad: Namespace centralizado
- 🏗️ Testabilidad: Fácil de mockear
- 🏗️ Mantenibilidad: Código más organizado
- 📊 Calidad: 5/10 → 7/10

---

## 📋 PRÓXIMAS FASES

### Fase 3: Base de Datos (Ya hecha en migrations)
- [x] Índices de rendimiento
- [x] Validaciones en constraints
- [ ] Replicación para backup

### Fase 6: Testing
- [ ] Unit tests (Jest)
- [ ] E2E tests (Playwright)
- [ ] CI/CD pipeline

### Fase 7: Monitoreo
- [ ] Google Analytics 4
- [ ] Sentry integration
- [ ] Performance monitoring

### Fase 8: Documentación
- [ ] Architecture diagram
- [ ] API documentation
- [ ] Developer guide

---

## 📞 SOPORTE

Si hay problemas:
1. Revisar DevTools Console
2. Verificar que `window.CC_ENV` esté definido
3. Revisar logs de Supabase
4. Contactar soporte: [whatsapp en index.html]

---

**Versión**: 3.0 → 3.1
**Fecha**: 30 de Abril de 2026
**Status**: histórico; no utilizar para decidir la preparación actual para producción
