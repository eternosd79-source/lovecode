# CorazónCódigo — Plan de cierre técnico

**Revisión:** 6 de diciembre de 2026 (hora de Ecuador)  
**Rama principal:** `main`  
**Integración de cierre:** PR #4 fusionado (`96ea41ee4a19bcf88dd287ebb6e891b33abcb4b5`); PR #5 fusionado (`5add9adafc0e0e74157efc14a37a3b4c6315f102`)  
**Objetivo:** completar el código del flujo de regalos digitales y dejar toda modificación de la instancia real de Supabase para la última fase, manteniendo el plan gratuito.

## Porcentajes de avance

| Área | Avance estimado | Qué significa |
|---|---:|---|
| Desarrollo del código | **100%** | El alcance de código acordado, incluida la experiencia Boulevard Pareja y sus cuatro recursos visuales, está integrado en `main`; Quality checks #921 pasó tras la última restauración. |
| Proyecto completo | **70%** | La base real, los secretos/despliegues Edge, las pruebas E2E reales y la verificación posterior siguen pendientes. |
| Preparación para producción | **30%** | La automatización del repositorio está validada; todavía no hay integración real ni validación de publicación. |

Los porcentajes son estimaciones de gestión, no métricas calculadas por GitHub. El 100% de código significa que el trabajo de código acordado está integrado; no significa que el sistema esté validado en producción.

## Etapas

| Etapa | Estado | Criterio |
|---|---|---|
| 1. Alcance y experiencia | Completada en código | Catálogo, personalización, QR general, navegación y recursos locales comprobados |
| 2. Pedidos y pagos | Completada en código; pago manual | Creación segura, cálculo server-side, validación de promociones y aprobación administrativa; no hay webhook de pago firmado |
| 3. Seguridad de datos | Completada en código/CI | Migraciones 004–011, separación de tokens, RLS, RPCs, límites de solicitudes y regresiones aprobadas en PostgreSQL 17 |
| 4. Fotos y entrega | Completada en código/CI | Bucket privado preparado para nuevas fotos, URLs firmadas, rate limiting y bloqueo inmediato de regalos vencidos |
| 5. Calidad | Completada en CI | Sintaxis, scripts inline, recursos HTML/PWA, Deno 2 y replay de migraciones |
| 6. Integración y publicación | Pendiente | Reconciliación de Supabase real, respaldo, despliegue Edge, pruebas E2E y verificación posterior |

## Evidencia de CI

La ejecución de Quality checks #921 asociada al PR #5, sobre el SHA `40bdd2bcf08808c681b7ed1a4ba06cd6cd149b1e`, terminó correctamente:

- 62 archivos JavaScript pasan el chequeo de sintaxis.
- 10 scripts inline pasan sintaxis en 46 páginas HTML.
- 110 recursos locales comprobados en 46 páginas HTML.
- 58 pruebas Node: 58 pasaron, 0 fallaron.
- Deno 2 valida `get-gift-content` y `send-order-email`.
- El replay de migraciones 004–011 y las pruebas de seguridad pasa sobre PostgreSQL 17.

El PR #4 quedó integrado en `main` mediante squash en `96ea41ee4a19bcf88dd287ebb6e891b33abcb4b5`. Después, el PR #5 restauró los cuatro recursos visuales originales de Boulevard Pareja y se fusionó mediante squash en `5add9adafc0e0e74157efc14a37a3b4c6315f102`, que es el commit actual de `main`.

La CI prueba el repositorio y una base PostgreSQL efímera. No prueba la instancia Supabase real ni una compra en producción.

La CI prueba el repositorio y una base PostgreSQL efímera. No prueba la instancia Supabase real ni una compra en producción.

## Estado técnico confirmado

- El cierre de código del PR #4 está integrado en `main`.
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
6. Ejecutar E2E reales: pedido gratuito, pedido pendiente, cupón válido e inválido, aprobación administrativa, tokens privados y compartibles, fotos privadas, ZIP, expiración, regalos antiguos y dispositivos móviles.
7. Verificar el QR general `?promo=regalo`, el dominio publicado, caché PWA, accesibilidad, rendimiento, errores y rollback.
8. Definir retención y limpieza de fotos huérfanas; conservar el bucket público histórico solo para compatibilidad hasta resolver la migración de esos archivos.
9. Decidir si afiliados se reactiva con RPCs seguras o se retira del alcance. Mantenerlo pausado hasta esa decisión.
10. Definir el evento server-to-server de correo y, si se desea automatizar la confirmación de pagos, implementar y probar un webhook firmado. Hasta entonces, la aprobación de pagos continúa siendo manual.

## Reglas de operación

- Mantener Supabase en el plan gratuito; no crear ramas ni proyectos Supabase adicionales para staging.
- No aplicar SQL ni cambiar Storage en la instancia real hasta la última fase autorizada.
- No exponer claves `service_role`, secretos Edge o claves de Resend en el navegador.
- No usar datos reales de clientes en pruebas.
- No considerar CI verde como sustituto de E2E ni de verificación de producción.
- La sección «Para restaurantes y cafeterías» permanece eliminada.
- El QR general es únicamente para la promoción de regalos definida para el negocio; no añadir referencias a restaurantes ni cafeterías.

## Pruebas locales

Requisitos: Node.js 20+, Deno 2 y PostgreSQL 17.

```bash
npm test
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
