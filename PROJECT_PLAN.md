# CorazónCódigo — Plan de cierre técnico

**Revisión:** 6 de diciembre de 2026  
**Rama de trabajo:** `quality/completion-2026-12`  
**PR de revisión:** #4 (borrador, abierto, no fusionado)  
**Objetivo:** cerrar el código del flujo de regalos digitales, validar su calidad y dejar la integración de Supabase para la última fase, manteniendo el plan gratuito.

## Porcentajes de avance

| Área | Avance estimado | Qué significa |
|---|---:|---|
| Código de cierre en la rama | **95%** | El CI completo está verde; faltan revisión, integración con main y algún alcance opcional desactivado. |
| Proyecto completo | **70%** | El código está preparado, pero la base real, los despliegues y las pruebas E2E no están completados. |
| Preparación para producción | **30%** | Las pruebas automatizadas pasan; no hay migración ni validación de producción. |

Los porcentajes son estimaciones de gestión, no métricas calculadas por GitHub. No se considera 100% hasta cerrar la integración final y probar el flujo real.

## Etapas

| Etapa | Estado | Criterio |
|---|---|---|
| 1. Alcance y experiencia | Completada en código | Catálogo, personalización, QR general, navegación y recursos locales comprobados |
| 2. Pedidos y pagos | Completada en código; pago manual | RPC de creación, cálculo de precios y promociones en servidor, aprobación administrativa; la confirmación de pago sigue siendo manual |
| 3. Seguridad de datos | Completada en código/CI | Migraciones versionadas, separación de tokens, RLS, RPCs y regresiones aprobadas en PostgreSQL 17 |
| 4. Fotos y entrega | Completada en código/CI | Bucket privado preparado, URLs firmadas, rate limiting y bloqueo inmediato de regalos vencidos |
| 5. Calidad | Completada en CI | Sintaxis, scripts inline, recursos HTML/PWA, Deno y replay de migraciones |
| 6. Integración y publicación | Pendiente | Reconciliación real de Supabase, backup, despliegue Edge, E2E y verificación posterior |

## Evidencia de CI — SHA actual de cierre

La ejecución verde de GitHub Actions sobre la rama de cierre verificó:

- 61 archivos JavaScript pasan el chequeo de sintaxis.
- 10 scripts inline pasan sintaxis en 45 páginas HTML.
- 105 recursos locales comprobados y 45 páginas HTML escaneadas.
- 58 pruebas Node: 58 pasaron, 0 fallaron.
- Deno 2 valida `get-gift-content` y `send-order-email`.
- El replay de migraciones 004–011 y las pruebas de seguridad pasa sobre PostgreSQL 17.

Esto prueba el repositorio y una base de prueba efímera. No prueba la instancia Supabase real ni una compra en producción.

## Estado técnico confirmado

- La integración inicial está en `main` desde el commit `431aa66f8091b4486e9ca6948a36a1160a0becb3`.
- El cierre adicional está en el PR #4. El PR está abierto como borrador y no se ha fusionado.
- El PR modifica 23 archivos y la rama está 107 commits por delante de main, sin divergencia. El historial se puede compactar mediante squash al fusionar.
- La instancia Supabase real sigue sin cambios por este trabajo. No se aplicaron 008–011, no se creó el bucket privado y no se desplegaron Edge Functions.
- El historial de Supabase observado registra `002`, `003` y `20260413215000`; existen efectos de SQL histórico que no coinciden completamente con ese ledger.
- No hay un entorno staging separado. Para respetar Supabase Free se utilizará PostgreSQL 17 local con copia sanitizada para el preflight.
- `pg_cron` está instalado en el esquema `pg_catalog`; la migración 011 descubre dinámicamente el esquema de la extensión.
- El Service Worker almacena solo el app shell público. Pedidos, rastreo, panel de administración y regalos personalizados siguen siendo network-only.
- El módulo de afiliados está pausado: no se presenta como función activa ni realiza operaciones de base de datos desde el navegador.
- El correo automático tiene una Edge Function protegida, pero todavía no se activa desde checkout; falta un evento server-to-server de confianza.
- Transferencias y PayPhone requieren verificación y aprobación manual. No existe todavía webhook firmado de pago.

## Lo que falta para el 100% del proyecto

1. Revisar y aprobar el PR #4; fusionar mediante squash solo después de la revisión.
2. Reconstruir el historial real de migraciones antes de ejecutar cualquier cambio remoto. No hacer `supabase db push` ciegamente.
3. Crear un backup recuperable y un plan de rollback.
4. Ensayar el esquema actual y la cadena de actualización en PostgreSQL 17 local, con una copia sanitizada y estructura compatible con Supabase.
5. En la última fase, y solo con autorización, aplicar los cambios validados a la instancia Supabase existente, manteniendo el plan Free.
6. Configurar los secretos y desplegar las Edge Functions.
7. Ejecutar E2E reales: pedido gratuito, pedido pendiente, cupón válido e inválido, aprobación, tokens privados y compartibles, fotos privadas, ZIP, expiración, regalos antiguos y vistas móviles.
8. Verificar el dominio publicado, QR general, caché PWA, accesibilidad, rendimiento, errores y rollback.
9. Decidir si el módulo de afiliados se reactiva con RPCs seguras o se retira del alcance; mantenerlo pausado hasta esa decisión.

## Reglas de operación

- No usar planes ni servicios de pago de Supabase.
- No crear ramas/proyectos Supabase adicionales para staging.
- No aplicar SQL ni cambiar Storage en la instancia real hasta la etapa final autorizada.
- No exponer claves `service_role`, secretos Edge o claves de Resend en el navegador.
- No usar datos reales de clientes en pruebas.
- No considerar CI verde como sustituto de E2E ni de verificación de producción.
- No declarar 100% mientras la integración real, las pruebas E2E y la publicación sigan pendientes.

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

1. Revisar el PR #4 y exigir CI verde en el SHA actual.
2. Fusionar solo después de revisión y autorización.
3. Realizar el preflight y backup en local antes de la última fase de Supabase.
4. Aplicar el plan remoto aprobado, probar una compra completa y comprobar acceso administrativo y entrega.
5. Desplegar y verificar el sitio/funciones solo después de validar.
6. Mantener el procedimiento de rollback y vigilar errores, pedidos y almacenamiento.
