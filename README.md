# ❤️ CorazónCódigo — Código para Amarte

> **Experiencias web románticas personalizadas con tu música, tus fotos y tus palabras.**

**31 experiencias temáticas inmersivas | Desde $1.50 USD**

> **Estado (7 de diciembre de 2026):** desarrollo del código **100%**; proyecto completo **100%** en alcance de software, contenido y pruebas locales; preparación para producción **58%** (15/26 puntos ponderados). URL pública provisional: `https://lovecode-mu.vercel.app/` (se actualizará cuando se compre el dominio propio). `main` auditada en `52880026` (PR #53–#55 integradas). Quality Checks #1112 y sus seis comprobaciones publicadas terminaron en éxito; Quality Checks #1106 cuantificó 79/79 pruebas Node, 9/9 E2E Chromium, Deno 2 y PostgreSQL 17. Vercel y Cloudflare reportaron éxito. El preflight HTTP/HTTPS/CORS real sigue pendiente. La rama `main` aún no tiene protección activa y el enlace Website de GitHub conserva el host antiguo; ambos pendientes están documentados en `PRODUCTION_GITHUB_GUARDRAILS.md`. Las tres Edge Functions siguen activas, pero el código remoto de `get-gift-content` aún conserva el fallback anterior y se debe desplegar tras backup/restauración. Supabase Free se conserva; no se ha modificado el proyecto remoto.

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
│   │   └── 015_private_photo_retention_worker.sql
│   └── functions/
│       ├── get-gift-content/
│       ├── send-order-email/
│       └── cleanup-orphaned-gift-photos/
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
# reproducir migraciones 004–015 y regresiones SQL:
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
- 🔒 El repositorio contiene migraciones RLS y pruebas de regresión; la instancia Supabase activa registra las migraciones 002–015 y mantiene RLS; la auditoría fue de solo lectura y no equivale a una certificación de producción.
- 🔒 HTTPS obligatorio
- 🔒 Audit log de cambios

---

## 📞 Soporte

- **WhatsApp**: [+593 99 048 0389](https://wa.me/593990480389)
- **Issues**: [GitHub Issues](https://github.com/eternosd79-source/lovecode/issues)

---

## 📄 Licencia

Todos los derechos reservados © 2025 CorazónCódigo

---

## 🙏 Créditos

- **Músicas**: Artistas varios (licencias incluidas)
- **Librerías**: Three.js, Supabase, Font Awesome
- **Inspiración**: Comunidad de desarrolladores

---

**Última actualización**: 7 de diciembre de 2026  
**Versión**: 4.0.0  
**Status**: Código y CI locales validados; URL provisional Vercel seleccionada; integración real y preparación para producción siguen pendientes

## Seguridad y estado del proyecto

La rama de endurecimiento prepara el flujo de regalos con pedidos creados en el servidor, acceso administrativo mediante RPCs, códigos privados de seguimiento y un enlace independiente para compartir cada regalo. Las fotografías nuevas utilizan almacenamiento privado y entrega mediante enlaces firmados.

### QR general para ofrecer una experiencia gratuita

El QR promocional abre el catálogo con una invitación a probar una experiencia gratuita durante 24 horas. El enlace de campaña es:

`https://lovecode-mu.vercel.app/?promo=regalo`

Este QR no identifica a quien lo distribuye ni guarda atribución personal. El QR de seguimiento de un regalo se genera por separado después de crear el pedido.

### Estado de publicación — 7 de diciembre de 2026

PR #44–#55 están integradas en `main`. El commit más reciente verificado es `52880026f03afcda77ee7b06a936c7bd34947b24`.

- Quality Checks #1112: las seis comprobaciones publicadas de `main` finalizaron correctamente.
- Quality Checks #1106: 79/79 pruebas Node, 9/9 E2E Chromium, Deno 2 y PostgreSQL 17; todas pasaron.
- El build de GitHub Pages, Cloudflare Workers y el deployment de Vercel reportaron éxito para el último commit.
- La URL pública provisional confirmada es `https://lovecode-mu.vercel.app/`; el dominio propio se comprará más adelante.
- `vercel.json` establece cabeceras de seguridad y reglas `noindex`/no-store para páginas internas; las pruebas automatizadas verifican las reglas.
- Canonical, Open Graph, sitemap, `robots.txt` y QR general utilizan el host Vercel provisional.
- El preflight conectado `npm run test:connected:readonly` aún debe ejecutarse contra el host publicado para confirmar respuesta HTTP, HTTPS, cabeceras, CORS y acceso anónimo. El navegador de esta auditoría no pudo abrir la URL, así que no se considera esa comprobación aprobada.
- El ledger Supabase registra migraciones 002–015 y `20260413215000_init_schema`.
- Las tres Edge Functions están ACTIVE. `send-order-email` y `cleanup-orphaned-gift-photos` siguen coincidiendo con `main`; `get-gift-content` todavía conserva la versión remota anterior al nuevo fallback CORS, y no se redeplegará hasta completar backup y restauración verificable.
- Vault está instalado pero sin secretos registrados; `pg_net` no está instalado. No hay schedulers para correo ni limpieza privada.
- El outbox tiene 0 filas; el bucket privado está vacío y los 10 objetos históricos de `user_uploads` siguen intactos.

Desarrollo del código **100%**; proyecto completo **100%**; preparación para producción **58%** (15/26 puntos). Restan backup/restauración, despliegue seguro de la función Edge, workers, E2E conectados y aceptación final del host/QR/PWA. Supabase Free se mantiene. `main` sigue sin ruleset de protección y el metadato Website de GitHub aún debe cambiarse a `https://lovecode-mu.vercel.app/`.

## Automatización de dependencias

Las tres referencias externas de GitHub Actions están fijadas por SHA de 40 caracteres. `npm run check:workflow-pins` detecta referencias mutables y se ejecuta en `npm test`. Dependabot propone actualizaciones semanales de Actions el lunes a las 04:00 y de npm a las 04:15, hora de Ecuador; cada cambio llega como PR para revisión.
