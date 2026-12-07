# ❤️ CorazónCódigo — Código para Amarte

> **Experiencias web románticas personalizadas con tu música, tus fotos y tus palabras.**

**31 experiencias temáticas inmersivas | Desde $1.50 USD**

> Estado: PR #4–#18, #20–#24, #29 y #32 integrados en `main` (`4db19e17fe4f6e68030cd1d74052af1d4146ba26`). Quality checks #1028 y GitHub Pages #108 pasaron: 70 archivos JavaScript, 12 bloques inline en 46 HTML, 143 recursos locales (31 miniaturas), 70/70 pruebas Node, 9/9 E2E, SEO/PWA, verificador de Actions, Deno 2 y PostgreSQL 17. La migración local 012 corrige el cron de limpieza y pasa una prueba de reejecución idempotente. Supabase real permanece intacta y el plan Free se mantiene.

---

## 📋 Tabla de Contenidos

1. [Descripción](#descripción)
2. [Características](#características)
3. [Arquitectura](#arquitectura)
4. [Setup Local](#setup-local)
5. [Deploy](#deploy)
6. [Seguridad](#seguridad)
7. [Contribuir](#contribuir)
8. [FAQ](#faq)

---

## 📝 Descripción

**CorazónCódigo** es una plataforma SPA (Single Page Application) que permite crear y personalizar **31 experiencias web románticas únicas**:

- 🎨 **Diseño Inmersivo**: Temas como Matriz, Cristal 3D, Corazón Latido, Galaxia, etc.
- 🎵 **Tu Música**: Biblioteca de 31 canciones + opción de subir la tuya
- 📸 **Tus Fotos**: Integración de imágenes personalizadas
- 💬 **Tus Mensajes**: Personalización de textos y dedicatorias
- 🎁 **Regalo Digital**: Link único para compartir via WhatsApp o email
- 💳 **Pagos Flexible**: Transferencia manual + PayPhone (Ecuador)

---

## ✨ Características

### Experiencias Disponibles (31)
- ✅ Árbol Flores Doradas
- ✅ Agencia de Osos
- ✅ Razones en Burbujas
- ✅ Boulevard Pareja
- ✅ Lluvia Matrix
- ✅ Corazón Latido Ruby
- ✅ [+25 más...]

### Planes de Precios
| Plan | Precio | Incluye |
|------|--------|---------|
| **Demo Gratis** | $0 | Experiencia de prueba durante 24 horas |
| **Básico** | $1.50 | Personalización, duración de 14 días |
| **Con Fotos** | $3.00 | Personalización con fotografías, duración de 75 días |
| **Ultra Premium** | $4.50 | Fotos, música y opción de ZIP o hosting extendido |


### Funcionalidades Principales
- 🎯 Catálogo filtrable por categoría
- 🎛️ Editor de música (trim, play, preview)
- 📋 Wizard de 4 pasos para personalización
- 🔍 Búsqueda de órdenes previas
- 📤 Descarga de ZIP (código fuente)
- 🤝 Módulo de afiliados preparado (operaciones temporalmente pausadas hasta completar sus RPCs seguras)
- 📱 PWA (Responsive + Offline)
- 🔔 Mensajes de estado con Toast
- 🎬 Previsualización en tiempo real

---

## 🏗️ Arquitectura

### Stack Tecnológico
```
Frontend:  HTML5 + CSS3 + JavaScript (Vanilla)
Backend:   Supabase (PostgreSQL + Auth + Storage)
Database:  PostgreSQL (RLS, Triggers, Auditing)
Payment:   Manual Bank Transfer + PayPhone
CDN:       jsDelivr, cdnjs, Supabase Storage
PWA:       Service Worker + IndexedDB
```

### Estructura de Archivos
```
lovecode/
├── index.html              # Página principal (SPA)
├── style.css               # Estilos globales
├── app.js                  # App legacy (deprecated)
├── pasarela.js             # Gateway de pagos
├── manifest.json           # PWA config
├── sw.js                   # Service Worker
│
├── js/
│   ├── env-config.js       # 🔒 Credenciales (centralizado)
│   ├── sanitizer.js        # 🛡️ Protección XSS
│   ├── app-namespace.js    # 📦 Namespace modular
│   ├── error-handler.js    # 🚨 Manejo de errores
│   ├── performance.js      # ⚡ Optimizaciones
│   ├── config.js           # Configuración + Supabase init
│   ├── catalog.js          # Catálogo de experiencias
│   ├── checkout.js         # Wizard de compra
│   ├── tracking.js         # Búsqueda de órdenes
│   ├── affiliates.js       # Sistema de afiliados
│   ├── bot-flow.js         # Flow simplificado
│   ├── audio-editor.js     # Editor de música
│   ├── preview.js          # Previsualización 2D
│   ├── three-preview.js    # Previsualización 3D
│   ├── thumbnails.js       # Canvas thumbnails
│   ├── video-resumen.js    # Generador de video
│   ├── ui.js               # Componentes UI
│   ├── main.js             # Inicialización
│   └── tracking.js         # Analytics
│
├── supabase/
│   ├── migrations/
│   │   ├── 001_init_schema.sql
│   │   ├── 002_expires_at.sql
│   │   ├── ...
│   │   └── 007_rls_improvements.sql
│   └── functions/
│       └── send-order-email/
│
├── [31 carpetas de experiencias]/
│   ├── index.html
│   ├── app.js
│   └── style.css
│
├── .env.example            # Variables de entorno
├── SECURITY.md             # Guía de seguridad
├── CHANGELOG.md            # Historial de cambios
└── README.md               # Este archivo
```

### Flujo de Datos
```
Usuario
   ↓
Catálogo (catalog.js)
   ↓
Seleccionar experiencia
   ↓
Wizard Checkout (checkout.js)
   - Paso 1: Fotos/Música
   - Paso 2: Música (trim)
   - Paso 3: Mensajes
   - Paso 4: Revisión
   ↓
Validar (Sanitizer.js)
   ↓
Crear orden (RPC create_order_secure)
   ↓
Supabase (BD + Storage)
   ↓
Generar link + QR (tracking.js)
   ↓
Enviar por WhatsApp/Email
   ↓
Usuario recibe regalo digital ✨
```

### Módulos Principales

#### **env-config.js** (Seguridad)
- Centraliza credenciales Supabase
- Sistema de fallback para dev
- Listo para variables de entorno en prod

#### **app-namespace.js** (Arquitectura)
- Namespace `window.APP` modular
- Módulos: Database, Logger, State
- Event bus para comunicación

#### **sanitizer.js** (XSS Prevention)
- Funciones de escape HTML
- Validación de URLs, emails, teléfonos
- Creación segura de elementos DOM

#### **performance.js** (Rendimiento)
- Lazy loading de imágenes
- Splash screen optimizado (300ms)
- Service Worker registration
- Web Vitals monitoring

#### **error-handler.js** (Observabilidad)
- Captura errores uncaught
- Promesas rechazadas
- Network errors
- Performance monitoring
- Listo para Sentry

---

## 🚀 Setup Local

### Requisitos
- Node.js 20+ (pruebas automatizadas)
- Deno 2 (comprobación de Edge Functions)
- PostgreSQL 17 (reproducción local de migraciones y regresiones SQL)
- Git
- Editor de código (VS Code recomendado)
- Navegador moderno

### Instalación
```bash
# 1. Clonar repositorio
git clone https://github.com/eternosd79-source/lovecode.git
cd lovecode

# 2. Servir el sitio estático en local (no requiere bundler)
python3 -m http.server 8000

# 3. Abrir http://localhost:8000

# 4. Ejecutar verificaciones del frontend
npm test

# 5. Comprobar las dos funciones Edge (Deno 2)
deno check supabase/functions/get-gift-content/index.ts
deno check supabase/functions/send-order-email/index.ts

# 6. Con PostgreSQL 17 local y DATABASE_URL configurado,
# reproducir migraciones 004–012 y regresiones SQL:
bash scripts/test-sql-migration.sh
```

### Testing Local
```bash
# Verificar que funciona todo:
# 1. DevTools > Console
# ✓ ENV_CONFIG cargado
# ✓ Sanitizer.js loaded
# ✓ APP Namespace created
# ✓ Error handler initialized
# ✓ Performance optimizations loaded

# 2. Seleccionar una experiencia
# 3. Completar el wizard
# 4. Verificar que genera link/QR correctamente
```

---

## 📦 Deploy

El proyecto es un sitio estático HTML/CSS/JavaScript. El cierre de código, el endurecimiento y la restauración de los recursos gráficos de Boulevard Pareja están integrados en `main`. El procedimiento de verificación local y el orden de migraciones Supabase 008–012 están en
[DEPLOYMENT.md](DEPLOYMENT.md).

No configures despliegue automático directamente desde esta rama hacia producción.
Primero ejecuta CI, sigue [SUPABASE_RECOVERY.md](SUPABASE_RECOVERY.md), valida las migraciones en PostgreSQL 17 local y revisa el pull request. No crees ramas/proyectos adicionales de Supabase; el plan Free se mantiene.

---

## 🔒 Seguridad

- La clave Supabase publishable del navegador es pública por diseño; nunca expongas
  `service_role`, `sb_secret`, claves de Resend ni secretos de Edge Functions.
- Los pedidos se crean y administran mediante RPCs con validación de rol.
- El rol `authenticated` no tiene acceso directo a la tabla `orders`.
- El seguimiento usa un token privado; el enlace público del regalo usa otro token distinto.
- El panel administrativo recibe únicamente las columnas necesarias para gestionar pedidos.
- Las fotos nuevas se guardan en el bucket privado `gift_photos_private` y se entregan mediante URLs firmadas después de validar el token del regalo.
- El bucket público `user_uploads` se conserva únicamente para enlaces históricos; no se usa para nuevas subidas.
- Los pagos todavía requieren verificación y aprobación manual; no hay webhook firmado
  activado en esta versión.

Consulta [SECURITY.md](SECURITY.md)
antes de usar el sistema con usuarios reales.

---

## 🤝 Contribuir

### Reportar Bugs
```bash
# 1. Abrir issue en GitHub
# 2. Describir el problema
# 3. Incluir:
#    - Navegador + versión
#    - Pasos para reproducir
#    - Error en console (DevTools)
```

### Agregar Experiencias
```bash
# 1. Crear carpeta: /[nombre-experiencia]/
# 2. Copiar estructura de template existente
# 3. Personalizar HTML/CSS/JS
# 4. Agregar a catalog.js
# 5. PR a GitHub
```

### Mejorar Código
- Fork el repositorio
- Crear branch: `feature/mejora-x`
- Hacer cambios
- PR con descripción clara

---

## 🙋 FAQ

### ¿Cómo personalizo una experiencia?
1. Ve a Catálogo
2. Click en "Comprar"
3. Completa 4 pasos del wizard
4. Genera link y comparte

### ¿Cómo pago?
- **Manual**: Transferencia bancaria (Pichincha, Loja, Produbanco)
- **PayPhone**: Link de PayPhone (si habilitado)
- **WhatsApp**: Confirmar pago manual por WhatsApp

### ¿Puedo usar mi propia música?
Sí, en el editor puedes:
- Seleccionar de las 31 canciones
- Pegar URL de YouTube/Vimeo
- Ajustar inicio y duración

### ¿Cómo descargo el código fuente?
- Plan **Ultra** ($4.50) incluye ZIP con código
- Click en "Descargar ZIP" después de pagar

### ¿Funciona offline?
Parcialmente:
- ✅ Abrir la carcasa pública del catálogo cuando ya se instaló el Service Worker.
- ❌ Pedidos, rastreo y regalos personalizados requieren conexión; esas páginas no se guardan en caché.
- ❌ Crear nuevas (necesita internet)

### ¿Es seguro mi información?
Sí:
- 🔒 Credenciales centralizadas (env-config.js)
- 🔒 XSS protection (sanitizer.js)
- 🔒 El repositorio contiene migraciones RLS y pruebas de regresión; la instancia Supabase activa aún no las ha recibido, por lo que esto no certifica la seguridad de producción.
- 🔒 HTTPS obligatorio
- 🔒 Audit log de cambios

---

## 📞 Soporte

- **WhatsApp**: [+593 99 048 0389](https://wa.me/593990480389)
- **Email**: [email]
- **Issues**: [GitHub Issues](https://github.com/tuuser/lovecode/issues)

---

## 📄 Licencia

Todos los derechos reservados © 2025 CorazónCódigo

---

## 🙏 Créditos

- **Músicas**: Artistas varios (licencias incluidas)
- **Librerías**: Three.js, Supabase, Font Awesome
- **Inspiración**: Comunidad de desarrolladores

---

**Última actualización**: 6 de diciembre de 2026  
**Versión**: 3.1.0  
**Status**: Código, E2E locales, CI, SEO/PWA y Pages validados; integración real, dominio personalizado y producción siguen pendientes

## Seguridad y estado del proyecto

La rama de endurecimiento prepara el flujo de regalos con pedidos creados en el servidor, acceso administrativo mediante RPCs, códigos privados de seguimiento y un enlace independiente para compartir cada regalo. Las fotografías nuevas utilizan almacenamiento privado y entrega mediante enlaces firmados.

### QR general para ofrecer una experiencia gratuita

El QR promocional abre el catálogo con una invitación a probar una experiencia gratuita durante 24 horas. El enlace de campaña es:

`https://corazoncodigo.me/?promo=regalo`

Este QR no identifica a quien lo distribuye ni guarda atribución personal. El QR de seguimiento de un regalo se genera por separado después de crear el pedido.

### Estado de publicación — 6 de diciembre de 2026

Los PR #4–#18, #20–#24, #29 y #32 están integrados en `main`. PR #24 limita las pruebas SQL a bases locales; PR #29 fija Actions y habilita Dependabot; PR #32 añade la migración idempotente 012 para reparar la limpieza programada. `main` apunta a `4db19e17fe4f6e68030cd1d74052af1d4146ba26`.

La ejecución de Quality checks #1028 sobre el commit actual terminó correctamente:
- 70 archivos JavaScript pasan el chequeo de sintaxis.
- 12 scripts inline pasan sintaxis en 46 páginas HTML.
- 143 recursos locales comprobados, incluidas 31 miniaturas de catálogo.
- 70 pruebas Node correctas, 0 fallos, incluidas cuatro regresiones aisladas del Service Worker.
- 9/9 pruebas E2E de Chromium: catálogo y miniaturas, QR válido e inválido, filtros, vista previa, checkout, navegación móvil accesible (ARIA, Escape y foco), matriz 320–1440 px y dos pruebas de Service Worker: admin sin caché/503 no-store offline y app shell público offline.
- SEO/PWA check valida manifiesto con rutas relativas, seis URL canónicas de sitemap, directivas `robots.txt` y siete workflows internos con `noindex`.
- Deno 2 valida ambas funciones Edge.
- Las Actions `checkout` v7.0.1 y `setup-node` v7.1.0 están fijadas por SHA completo y usan Node 24; el proyecto conserva Node 22 para sus pruebas. CI #1028 terminó sin aviso de runtime Node 20.
- Las migraciones 004–012 y las regresiones SQL pasan en PostgreSQL 17.

Los E2E del navegador cubren la interfaz estática local. Las solicitudes HTTPS externas están bloqueadas durante esas pruebas: no se conecta a Supabase, no se crean pedidos y no se suben archivos. Por eso no sustituyen las pruebas conectadas de pedidos, cupones, autenticación y entrega contra la instancia real.

El script `scripts/test-sql-migration.sh` comprueba `DATABASE_URL` antes de ejecutar el primer `psql`: solo admite `localhost`, `127.0.0.1` o `::1`; rechaza hosts remotos, parámetros `host`/`hostaddr` y perfiles `service`. Sus siete pruebas pasaron en CI.

El despliegue de GitHub Pages #108 terminó correctamente en `https://eternosd79-source.github.io/lovecode/`. Esto valida el flujo de Pages, pero no la verificación del dominio personalizado ni los recorridos conectados a los servicios reales.

Las cuatro pruebas nuevas del Service Worker validan que solo se precargue el shell público, que la navegación raíz tenga fallback offline, que `admin.html` quede en red y responda 503/no-store offline, y que las respuestas/tokens de Supabase no entren en CacheStorage.

La instancia Supabase real no ha sido modificada: no se aplicaron migraciones 008–012, no se creó el bucket privado y no se desplegaron Edge Functions. El plan Supabase Free se mantiene.

Para ejecutar las verificaciones:
```bash
npm test
npm run test:e2e
deno check supabase/functions/get-gift-content/index.ts
deno check supabase/functions/send-order-email/index.ts
bash scripts/test-sql-migration.sh
```

**Estado:** código y E2E locales validados; integración real, dominio personalizado y pruebas de producción siguen pendientes.


## Automatización de dependencias

Las tres referencias externas de GitHub Actions están fijadas por SHA de 40 caracteres. `npm run check:workflow-pins` detecta referencias mutables y se ejecuta en `npm test`. Dependabot propone actualizaciones semanales de Actions el lunes a las 04:00 y de npm a las 04:15, hora de Ecuador; cada cambio llega como PR para revisión.
