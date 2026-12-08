# CorazónCódigo — Plan de cierre técnico

**Revisión:** 7 de diciembre de 2026 (hora de Ecuador)  
**Rama principal:** main  
**Última validación:** Quality Checks #1060 y Pages #118 correctos sobre el commit de referencia.  
**Commit de referencia:** 819685b564d9097cf8abc8ddf3e6684d7625c397  
**Objetivo:** terminar el producto y sus pruebas conectadas antes de la fase separada de preparación para producción. Mantener Supabase Free.

## Porcentajes de avance

| Área | Avance estimado | Evidencia y límite |
|---|---:|---|
| Desarrollo del código | **100%** | CI #1060 y Pages #118 están verdes: 74 pruebas Node, 9 E2E Chromium, Deno 2, PostgreSQL 17, migraciones 004–015, SEO/PWA y verificaciones de recursos. |
| Proyecto completo | **89%** | Se añadieron la cola de notificaciones, el trabajador de correo, la retención privada, migraciones 014/015, el despliegue de sus Edge Functions y la doble autorización de limpieza. |
| Preparación para producción | **37%** | Faltan backup restaurable, rollback probado, configuración operativa de workers, pruebas conectadas, dominio y aceptación final. |

Los porcentajes son estimaciones ponderadas de gestión, no métricas automáticas. El 100% del código significa que el alcance de desarrollo de esta versión está implementado y que su CI está verde; no significa que todas las funciones estén operativas con credenciales o que el producto esté listo para producción.

Desglose de los 15 puntos añadidos sobre la base del 74%: 3 por auditoría estructural, 3 por mantenimiento/cron, 2 por paridad inicial de Edge Functions, 1 por remediación Advisor, 3 por retención privada, 1 por outbox transaccional, 1 por despliegue verificado de workers y 1 por migraciones/worker en el entorno activo.

## Etapas y criterios de cierre

| Etapa | Estado actual | Qué falta |
|---|---|---|
| 1. Auditoría y reconciliación (5 puntos) | **4/5**. Comparados ledger, columnas, RLS, grants, policies, funciones, índices, vistas, triggers, Storage, cron y workers. El plan Free no incluye snapshots diarios automáticos: falta generar dump lógico con Supabase CLI v3+, exportar ambos buckets Storage y probar restauración PostgreSQL 17 local. | Backup recuperable, restauración sanitizada PostgreSQL 17 y comparación final antes de escrituras. |
| 2. Mantenimiento automático (3 puntos) | **3/3**. Migraciones 012/013, idempotencia y regresiones; el cron de rate limits está activo y tiene historial de ejecución. | Sin pendiente de código. |
| 3. Retención de fotos (4 puntos) | **3/4**. Migración 015 y worker activo; referencias comprobadas, política de 90 días, simulación predeterminada y dos barreras. | Dry-run conectado con configuración segura y revisión del resultado. El bucket privado está vacío. |
| 4. Edge Functions (4 puntos) | **3/4**. Las tres funciones están activas y coinciden byte por byte con main. | Instalar/configurar pg_net, verificar secretos Edge en contexto seguro y configurar Vault. |
| 5. Recorridos conectados (4 puntos) | **0/4**. CI local tiene 9 E2E Chromium y replay PostgreSQL 17. | E2E controlados sobre la instancia conectada: pedido, cupón, aprobación, seguimiento, regalo, foto, ZIP, expiración y correo. |
| 6. Correo, pagos y afiliados (3 puntos) | **2/3**. Outbox transaccional, RPC de claim/retry, trabajador de correo y función Edge desplegados. Pagos manuales; afiliados pausados. | Configurar pg_net/Vault y probar entrega real; conservar pagos manuales hasta webhook firmado y definir el alcance de afiliados. |
| 7. Validación funcional final (3 puntos) | **0/3**. CI, Pages y recursos locales validados. | Aceptación conectada, dominio personalizado, QR, PWA, accesibilidad y dispositivos objetivo. |

## Evidencia de CI y publicación

Quality checks #1060 sobre `819685b564d9097cf8abc8ddf3e6684d7625c397` y GitHub Pages #118 terminaron correctamente:
- 70 archivos JavaScript, 12 bloques inline en 46 HTML, 143 recursos locales y 31 miniaturas.
- 74/74 pruebas Node y 9/9 E2E Chromium.
- Deno 2 para las tres Edge Functions y helpers.
- PostgreSQL 17 reproduce migraciones 004–015 y sus regresiones.
- Pruebas de outbox/reintentos, permisos, cron, retención, referencias privadas y doble activación.
- SEO/PWA, referencias Actions fijadas por SHA y runner SQL limitado a PostgreSQL local.

CI usa web local y PostgreSQL efímero. No equivale a crear pedidos reales, enviar correo real ni borrar objetos de Storage.

## Estado Supabase confirmado por lectura

Proyecto activo PostgreSQL 17.6.1.084, plan Free.
- El ledger registra 002–015 y `20260413215000_init_schema`. No reejecutar migraciones registradas.
- `orders` y `public."Pedidos"` tienen RLS; anon y authenticated no tienen SELECT directo. `tracking_token` y `gift_token` son distintos.
- `affiliate_summary` y `orders_with_time_left` usan `security_invoker=true`.
- Cron existente: `cleanup-gift-delivery-rate-limits` (17 * * * *), `expire_old_orders` (diario), `expire-lovecode-orders` (cada hora).
- `gift_photos_private` es privado, 5 MB, MIME limitado y 0 objetos. `user_uploads` sigue público con 10 objetos históricos, intactos.
- `send-order-email` v2, `cleanup-orphaned-gift-photos` v2 y `get-gift-content` v1 están activas; las tres fuentes desplegadas coinciden byte por byte con main.
- `order_notification_outbox` existe con RLS y sin SELECT directo para navegador; tiene 0 filas. Los 2 pedidos pendientes existentes no fueron retroencolados; nuevas inserciones elegibles sí activan el trigger.
- Vault está instalado pero no tiene secretos registrados. `pg_net` no está instalado. No existen los jobs `lovecode-order-email-outbox` ni `cleanup-orphaned-gift-photos`.
- Por ello, las funciones están desplegadas pero envío y limpieza programados aún no operan. El código exige secretos de servidor y activación explícita.

## Trabajo restante para el 100%

1. Obtener y probar un backup restaurable; restaurar copia sanitizada en PostgreSQL 17 y completar diff de esquema/ledger.
2. Configurar pg_net y secretos Vault/Edge en contexto seguro; no ponerlos en frontend, logs o GitHub.
3. Ejecutar dry-run real de fotos, revisar conteos y referencias y solo después habilitar ambas banderas y programar el job semanal.
4. Programar el worker de correo cada cinco minutos y probar un pedido de prueba, reintentos y clave idempotente de Resend.
5. Ejecutar E2E conectados de pedidos, promociones, aprobación, seguimiento, regalo, fotos, ZIP y expiración.
6. Mantener pagos manuales sin webhook firmado; afiliados siguen pausados hasta decidir alcance y RPC autorizadas.
7. Completar aceptación de QR/PWA, accesibilidad, rendimiento, dominio personalizado, Android/iOS/escritorio y rollback.

## Reglas de operación

- Mantener Supabase Free; no crear proyectos ni ramas adicionales.
- No reejecutar migraciones 002–015.
- No habilitar pg_net, crear secretos, programar workers ni borrar Storage antes de backup, preflight y aprobación.
- No exponer service_role, sb_secret, Resend ni EDGE_SHARED_SECRET.
- No borrar ni privatizar `user_uploads` sin plan de compatibilidad.
- No usar datos reales de clientes en pruebas.
- No declarar producción lista por CI verde.

## Pruebas locales

Node.js 20+, Deno 2 y PostgreSQL 17 desechable:

```bash
npm test
npm run test:e2e
deno check supabase/functions/get-gift-content/index.ts
deno check supabase/functions/send-order-email/index.ts
deno check supabase/functions/cleanup-orphaned-gift-photos/index.ts
deno test tests/edge/maintenance.test.ts
bash scripts/test-sql-migration.sh
```

El runner SQL admite únicamente localhost, 127.0.0.1 o ::1; no apuntarlo a Supabase.

## Política de cierre

1. Exigir CI verde y revisar diff.
2. Obtener backup y probar restauración antes de operaciones remotas.
3. Ensayar en copia sanitizada PostgreSQL 17.
4. Configurar secretos de servidor y workers sin exponer valores.
5. Ejecutar E2E conectados con datos de prueba.
6. Verificar entrega de correo, fotos, tokens, cron, QR, dominio y rollback.
7. Mantener el plan Free y monitorear errores, pedidos, almacenamiento y seguridad.
