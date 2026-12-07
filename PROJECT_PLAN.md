# CorazónCódigo — Plan de cierre técnico

**Revisión:** 6 de diciembre de 2026 (hora de Ecuador)  
**Rama principal:** `main`  
**Integración de cierre:** PR #4–#18 y #20–#23 fusionados; último commit de código validado `6d34d5ead5623632dadc9d5b7d73c27e5bb5d5d0`
**Objetivo:** completar el código del flujo de regalos digitales y dejar toda modificación de la instancia real de Supabase para la última fase, manteniendo el plan gratuito.

## Porcentajes de avance

| Área | Avance estimado | Qué significa |
|---|---:|---|
| Desarrollo del código | **100%** | El alcance acordado está integrado en `main`; Quality checks #991 valida 67 JS, 143 recursos, 31 miniaturas, 63 pruebas Node (incluidas 4 del Service Worker), 9 E2E, Deno 2 y replay de migraciones en PostgreSQL 17. |
| Proyecto completo | **74%** | La interfaz local tiene nueve E2E automatizados. La auditoría de solo lectura confirma que la instancia activa ya registra migraciones 004–011, tiene el bucket privado y dos Edge Functions activas. Siguen pendientes reconciliar ledger/esquema, validar secretos, programar la limpieza y ejecutar recorridos E2E conectados de pedidos/administración/entrega y dominio personalizado. |
| Preparación para producción | **37%** | CI #991 y GitHub Pages #104 terminaron correctamente. La instancia ya tiene migraciones, bucket privado y Edge Functions activas, pero aún faltan backup/rollback comprobados, verificación de secretos, job de limpieza, E2E conectados y dominio personalizado. |

Los porcentajes son estimaciones de gestión, no métricas calculadas por GitHub. El 100% de código significa que el trabajo de código acordado está integrado; no significa que el sistema esté validado en producción.

## Etapas

| Etapa | Estado | Criterio |
|---|---|---|
| 1. Alcance y experiencia | Completada en código | Catálogo, personalización, QR general, navegación y recursos locales comprobados |
| 2. Pedidos y pagos | Completada en código; pago manual | Creación segura, cálculo server-side, validación de promociones y aprobación administrativa; no hay webhook de pago firmado |
| 3. Seguridad de datos | Completada en código/CI | Migraciones 004–011, separación de tokens, RLS, RPCs, límites de solicitudes y regresiones aprobadas en PostgreSQL 17 |
| 4. Fotos y entrega | Completada en código/CI | Bucket privado preparado para nuevas fotos, URLs firmadas, rate limiting y bloqueo inmediato de regalos vencidos |
| 5. Calidad y pruebas de interfaz local | Completada en CI | 67 JS, 12 scripts inline, 143 recursos, 9 E2E con Chromium, matriz 320–1440 px, SEO/PWA, Deno 2 y replay PostgreSQL 17 |
| 6. Integración y publicación | Parcial | Ledger y esquema presentes, bucket privado creado y dos Edge Functions activas; faltan reconciliación completa, backup/rollback, verificación de secretos, limpieza programada, E2E conectados y dominio personalizado |

## Evidencia de CI

La ejecución de Quality checks #991 sobre el commit actual `6d34d5ead5623632dadc9d5b7d73c27e5bb5d5d0` terminó correctamente:

- 67 archivos JavaScript pasan el chequeo de sintaxis.
- 12 scripts inline pasan sintaxis en 46 páginas HTML.
- 143 recursos locales comprobados, incluidas 31 miniaturas del catálogo.
- 63 pruebas Node: 63 pasaron, 0 fallaron; cuatro cubren de forma aislada la frontera de caché del Service Worker.
- 9/9 E2E con Chromium: catálogo y miniaturas, QR válido e inválido, filtros, vista previa, checkout, menú móvil accesible, matriz 320–1440 px y dos escenarios con Service Worker real: admin sin caché/503 no-store offline y shell público offline.
- Las cuatro pruebas del Service Worker verifican el precache del shell público, el fallback de navegación raíz offline, el 503/no-store de administración privada offline y la exclusión de respuestas y tokens de Supabase de CacheStorage.
- SEO/PWA check: manifiesto con scope relativo, seis URL canónicas del sitemap, directivas de rastreo y siete workflows internos noindex.
- Deno 2 valida `get-gift-content`
- El replay de migraciones 004–011 y las pruebas de seguridad pasa sobre PostgreSQL 17.

GitHub Pages #104 también terminó correctamente y publicó `https://eternosd79-source.github.io/lovecode/`. Esto valida el workflow de Pages, pero no verifica el dominio personalizado ni las compras y entregas conectadas a Supabase.

Los PR #4–#18 y #20–#22 están integrados en `main`; PR #11 añadió E2E locales, PR #13 incorporó el escenario móvil, PR #15 añadió accesibilidad de teclado y matriz de viewport y PR #17 añadió pruebas aisladas de privacidad del Service Worker. Las pruebas bloquean solicitudes HTTPS externas, así que no crean pedidos ni modifican servicios reales.

La CI prueba el repositorio, una base PostgreSQL efímera y la interfaz local. No prueba la instancia Supabase real ni una compra en producción.

Las Actions `checkout` v7.0.1 y `setup-node` v7.1.0 están fijadas por SHA completo y usan runtime Node 24; el proyecto conserva Node 22. CI #991 no presenta aviso de Node 20.

## Estado técnico confirmado

- Los PR #4–#18 y #20–#22 están integrados en `main`; el código, los recursos y nueve E2E locales, además de cuatro pruebas unitarias de privacidad del Service Worker, están integrados.
- Se corrigió la reproducibilidad de migraciones históricas 004–007 y se añadieron protecciones de rate limiting y expiración en 008–011.
- `get-gift-content` y `send-order-email` aparecen activas en la instancia. El contenido desplegado de ambas coincide exactamente con los archivos del repositorio; esto no confirma que sus secretos estén configurados ni que el flujo real funcione de extremo a extremo.
- El Service Worker almacena solo el app shell público; pedidos, rastreo, administración y regalos personalizados permanecen fuera de Cache Storage.
- La auditoría de solo lectura confirmó que el ledger registra 002–011 y 20260413215000; `public.orders` tiene RLS y tokens separados, `public.Pedidos` tiene RLS y no concede acceso directo a roles de navegador. No volver a aplicar 008–011 ni ejecutar `supabase db push` hasta reconciliar el ledger con el esquema.
- El registro de migraciones incluye `002`–`011` y `20260413215000`. La migración base con versión temporal aparece después de las numeradas; esta discrepancia de orden se debe resolver antes de cualquier nueva migración remota.
- No hay un entorno staging separado. Para respetar Supabase Free se usará PostgreSQL 17 local con copia sanitizada para el preflight.
- Hay dos jobs activos de expiración (uno diario y otro horario). La migración 011 busca `job` y `schedule()` en `pg_catalog`, aunque el programador real está en `cron`; el error se captura y el job de limpieza no se crea. Preparar una migración correctiva 012 y regresión local que descubran/usen `cron.job` y `cron.schedule()` antes de cualquier aplicación remota.
- El módulo de afiliados permanece pausado y no realiza operaciones de base de datos desde el navegador.
- El correo automático tiene una Edge Function protegida, pero checkout aún no la activa; falta un evento server-to-server confiable.
- Transferencias y PayPhone requieren verificación y aprobación manual. No existe todavía webhook firmado de pago.
- `gift_photos_private` ya existe como bucket privado, con límite de 5 MB y MIME permitido. En la auditoría no había objetos ni referencias activas a fotos privadas. `user_uploads` sigue público para compatibilidad histórica; no borrar ni hacer privado ese contenido sin plan de migración.

## Lo que falta para el 100% del proyecto

1. Reconciliar el ledger (002–011 y 20260413215000) con tablas, columnas, índices, vistas, funciones, triggers, permisos, políticas y jobs. No ejecutar `supabase db push` ni repetir 008–011 a ciegas.
2. Crear un respaldo recuperable y un plan de rollback antes de tocar la instancia real.
3. Ensayar el esquema actual y la cadena de actualización en PostgreSQL 17 local, con una copia sanitizada y estructura compatible con Supabase.
4. En la última fase autorizada, aplicar solo correcciones mínimas que el preflight demuestre necesarias; las migraciones 008–011 ya aparecen en el ledger y no deben repetirse. Mantener Supabase Free.
5. Verificar en el entorno servidor los secretos requeridos por ambas Edge Functions activas; no exponerlos. Solo redeplegar si una comparación posterior detecta divergencia de código o configuración.
6. Ejecutar E2E conectados al entorno real después de reconciliar Supabase: pedido gratuito, pedido pendiente, cupón válido e inválido, aprobación administrativa, tokens privados y compartibles, fotos privadas, ZIP, expiración, regalos antiguos y dispositivos móviles. Los nueve E2E locales (incluidos dos con Service Worker real) y cuatro pruebas Node aisladas del Service Worker ya están automatizados en CI y no sustituyen estos recorridos integrados.
7. Verificar el QR general `?promo=regalo` en el dominio personalizado, caché PWA, accesibilidad, rendimiento, errores y rollback.
8. Preparar y probar localmente la migración correctiva 012 para programar `cleanup_gift_delivery_rate_limits()` en el esquema real `cron`; además, definir retención y limpieza segura de fotos huérfanas. Conservar el bucket público histórico solo para compatibilidad hasta resolver la migración de esos archivos.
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
