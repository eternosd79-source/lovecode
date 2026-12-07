# CorazónCódigo — Plan de cierre técnico

**Revisión:** 6 de diciembre de 2026 (hora de Ecuador)  
**Rama principal:** `main`  
**Integración de cierre:** PR #4–#22 fusionados; commit de código validado `6d34d5ead5623632dadc9d5b7d73c27e5bb5d5d0`
**Objetivo:** completar el código del flujo de regalos digitales y dejar toda modificación de la instancia real de Supabase para la última fase, manteniendo el plan gratuito.

## Porcentajes de avance

| Área | Avance estimado | Qué significa |
|---|---:|---|
| Desarrollo del código | **100%** | El alcance acordado está integrado; Quality #991 valida 67 JS, 12 bloques inline, 143 recursos, 31 miniaturas, 63 pruebas Node, 9 E2E, Deno 2 y PostgreSQL 17. Incluye validador SEO/PWA. |
| Proyecto completo | **75%** | La interfaz local tiene nueve E2E, el Service Worker offline está probado, SEO/PWA técnico validado y el menú es accesible entre 320 y 1440 px. Siguen pendientes integración real, recorridos conectados de pedidos/administración/entrega y dominio personalizado. |
| Preparación para producción | **38%** | CI #991 valida SEO/PWA, 63 pruebas Node y 9 E2E; Pages #104 y Cloudflare Workers build terminaron correctamente. Siguen pendientes DNS/TLS del dominio, secretos y Edge Functions reales, backup/rollback y pruebas integradas en producción. |

Los porcentajes son estimaciones de gestión, no métricas calculadas por GitHub. El 100% de código significa que el trabajo de código acordado está integrado; no significa que el sistema esté validado en producción.

## Etapas

| Etapa | Estado | Criterio |
|---|---|---|
| 1. Alcance y experiencia | Completada en código | Catálogo, personalización, QR general, navegación y recursos locales comprobados |
| 2. Pedidos y pagos | Completada en código; pago manual | Creación segura, cálculo server-side, validación de promociones y aprobación administrativa; no hay webhook de pago firmado |
| 3. Seguridad de datos | Completada en código/CI | Migraciones 004–011, separación de tokens, RLS, RPCs, límites de solicitudes y regresiones aprobadas en PostgreSQL 17 |
| 4. Fotos y entrega | Completada en código/CI | Bucket privado preparado para nuevas fotos, URLs firmadas, rate limiting y bloqueo inmediato de regalos vencidos |
| 5. Calidad y pruebas de interfaz local | Completada en CI | Sintaxis, 12 bloques inline, recursos HTML/PWA, SEO/canonical/sitemap/robots, 9 E2E con Chromium, accesibilidad móvil, matriz 320–1440 px, Deno 2 y PostgreSQL 17 |
| 6. Integración y publicación | Pendiente | Reconciliación de Supabase real, backup y rollback, secretos/Edge, E2E conectados a servicios reales y verificación del dominio |

## Evidencia de CI

La ejecución de Quality checks #991 sobre el commit de código validado `6d34d5ead5623632dadc9d5b7d73c27e5bb5d5d0` terminó correctamente:

- 67 archivos JavaScript pasan el chequeo de sintaxis.
- 12 scripts inline pasan sintaxis en 46 páginas HTML.
- 143 recursos locales comprobados, incluidas 31 miniaturas del catálogo.
- 63 pruebas Node: 63 pasaron, 0 fallaron; cuatro cubren de forma aislada la frontera de caché del Service Worker.
- 9/9 E2E con Chromium: catálogo, QR, filtros, preview, checkout, menú móvil accesible, matriz 320–1440 px, administración privada offline y app shell público offline.
- Cuatro pruebas unitarias y dos E2E reales del Service Worker verifican precache/fallback público, exclusión de administración y datos privados, y respuesta 503/no-store offline.
- Deno 2 valida `get-gift-content` y `send-order-email`.
- El replay de migraciones 004–011 y las pruebas de seguridad pasa sobre PostgreSQL 17.

GitHub Pages #104 terminó correctamente y publicó `https://eternosd79-source.github.io/lovecode/`; el build de Cloudflare Workers también pasó. Esto valida los workflows, pero no verifica DNS/TLS del dominio personalizado ni compras y entregas conectadas a Supabase.

Los PR #4–#22 están integrados en `main`; PR #20 añadió dos E2E reales offline, PR #21 fijó acciones GitHub por SHA y PR #22 añadió sitemap, robots, canonical y manifiesto PWA relativo. Las pruebas no crean pedidos reales ni modifican servicios remotos.

La CI prueba el repositorio, una base PostgreSQL efímera y la interfaz local. No prueba la instancia Supabase real ni una compra en producción.

## Estado técnico confirmado

- Los PR #4–#22 están integrados; código, recursos, nueve E2E de navegador, cuatro pruebas unitarias del Service Worker, SEO/PWA y acciones GitHub fijadas por SHA están integrados.
- Se corrigió la reproducibilidad de migraciones históricas 004–007 y se añadieron protecciones de rate limiting y expiración en 008–011.
- Las Edge Functions tienen SDK fijado, comprobación Deno 2 y CORS restringido por defecto al dominio oficial; los dominios alternativos requieren `ALLOWED_ORIGINS`.
- El Service Worker almacena solo el app shell público; pedidos, rastreo, administración y regalos personalizados permanecen fuera de Cache Storage.
- La instancia Supabase real no fue modificada por esta integración. No se aplicaron migraciones 008–011, no se creó el bucket privado y no se desplegaron Edge Functions.
- El historial de Supabase observado registra `002`, `003` y `20260413215000`; existen efectos SQL históricos que no coinciden completamente con ese ledger.
- No hay un entorno staging separado. Para respetar Supabase Free se usará PostgreSQL 17 local con copia sanitizada para el preflight.
- `pg_cron` está instalado en el esquema `pg_catalog`; la migración 011 descubre dinámicamente el esquema de la extensión.
- El módulo de afiliados permanece pausado y no realiza operaciones de base de datos desde el navegador.
- El correo automático tiene una Edge Function protegida, pero checkout aún no la activa; falta un evento server-to-server confiable.
- Transferencias y PayPhone requieren verificación y aprobación manual. No existe todavía webhook firmado de pago.
- Las nuevas fotos están preparadas para el bucket privado `gift_photos_private`; el bucket histórico `user_uploads` sigue público por compatibilidad y no se ha migrado retroactivamente.

## Lo que falta para el 100% del proyecto

1. Reconstruir el historial real de migraciones y comparar tablas, columnas, índices, vistas, funciones, triggers y políticas. No ejecutar `supabase db push` a ciegas.
2. Crear un respaldo recuperable y un plan de rollback antes de tocar la instancia real.
3. Ensayar el esquema actual y la cadena de actualización en PostgreSQL 17 local, con una copia sanitizada y estructura compatible con Supabase.
4. En la última fase autorizada, aplicar únicamente el plan validado a la instancia Supabase existente, manteniendo Supabase Free.
5. Configurar secretos Edge solo en el entorno servidor y desplegar `get-gift-content` y `send-order-email` cuando corresponda.
6. Ejecutar E2E conectados al entorno real después de reconciliar Supabase: pedido gratuito, pedido pendiente, cupón válido e inválido, aprobación administrativa, tokens privados y compartibles, fotos privadas, ZIP, expiración, regalos antiguos y dispositivos móviles. Los nueve E2E de interfaz local y cuatro pruebas unitarias aisladas del Service Worker ya están automatizados en CI y no sustituyen estos recorridos integrados.
7. Verificar el QR general `?promo=regalo` en el dominio personalizado, caché PWA, accesibilidad, rendimiento, errores y rollback.
8. Definir retención y limpieza de fotos huérfanas; conservar el bucket público histórico solo para compatibilidad hasta resolver la migración de esos archivos.
9. Decidir si afiliados se reactiva con RPCs seguras o se retira del alcance. Mantenerlo pausado hasta esa decisión.
10. Definir el evento server-to-server de correo y, si se desea automatizar la confirmación de pagos, implementar y probar un webhook firmado. Hasta entonces, la aprobación de pagos continúa siendo manual.

## Reglas de operación

- Mantener Supabase en el plan gratuito; no crear ramas ni proyectos Supabase adicionales para staging.
- No aplicar SQL ni cambiar Storage en la instancia real hasta la última fase autorizada.
- No exponer claves `service_role`, secretos Edge o claves de Resend en el navegador.
- No usar datos reales de clientes en pruebas.
- No considerar los E2E locales ni CI verde como sustituto de pruebas conectadas a Supabase o de verificación de producción.

## Pruebas locales

Requisitos: Node.js 20+, Deno 2 y PostgreSQL 17.

```bash
npm test
npm run test:e2e
deno check supabase/functions/get-gift-content/index.ts
deno check supabase/functions/send-order-email/index.ts
bash scripts/test-sql-migration.sh
```

Para la prueba SQL, configura `DATABASE_URL` apuntando a una base PostgreSQL 17 local y desechable. No la apuntes al proyecto Supabase real.

## Política de publicación

1. Confirmar que el commit de `main` tiene CI verde.
2. Realizar preflight y backup recuperable antes de la fase Supabase.
3. Aplicar el plan remoto aprobado solo después de reconciliar el historial.
4. Desplegar las Edge Functions y verificar acceso administrativo, pagos, pedidos y entrega.
5. Probar el sitio y el QR en dispositivos reales, comprobar errores y conservar rollback.
6. Mantener Supabase Free y vigilar errores, pedidos, almacenamiento y seguridad.
