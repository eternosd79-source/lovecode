# CorazónCódigo — Plan de cierre técnico

**Revisión:** 6 de diciembre de 2026  
**Rama de trabajo:** `quality/completion-2026-12`  
**Objetivo:** entregar un flujo estable para crear regalos digitales, ofrecer una experiencia gratuita desde un QR general y gestionar pedidos de forma segura, manteniendo Supabase en el plan gratuito.

## Alcance final

El proyecto incluye catálogo de experiencias, personalización, checkout seguro, pedidos, aprobación administrativa, seguimiento privado, enlace de regalo compartible, entrega de fotos privadas, QR promocional general y QR individual de seguimiento.

El QR promocional utiliza `?promo=regalo`, muestra la invitación gratuita de 24 horas y filtra las experiencias gratuitas. No almacena datos de quien lo distribuye. El QR de seguimiento se genera para cada pedido y abre el enlace privado correspondiente.

## Etapas de cierre

| Etapa | Entregable | Criterio de finalización |
|---|---|---|
| 1. Alcance y experiencia | Catálogo, personalización, QR general y navegación | Sin pantallas ni flujos que estén fuera del producto acordado |
| 2. Pedidos y pagos | Creación server-side, validación de precios/promos y aprobación administrativa | El navegador no puede marcar pedidos como pagados ni modificar datos sensibles |
| 3. Seguridad de datos | RLS, vistas seguras, funciones privilegiadas, tokens separados | Pruebas SQL de permisos y acceso mínimo aprobadas |
| 4. Fotos y entrega | Bucket privado, enlaces firmados y entrega de ZIP Ultra | Las fotos nuevas no son accesibles por lectura anónima |
| 5. Calidad | Pruebas Node, sintaxis, recursos PWA, Deno y PostgreSQL | CI verde en el commit actual y pruebas de regresión completas |
| 6. Publicación | Backup, clon local PostgreSQL 17, validación E2E, despliegue y rollback | Compra de prueba completa y verificación posterior al despliegue |

## Estado técnico conocido

- La primera integración está en `main` desde el commit `431aa66f8091b4486e9ca6948a36a1160a0becb3`.
- Para ese commit, GitHub Actions aprobó build y pruebas; Cloudflare Workers y GitHub Pages también informaron despliegues exitosos.
- La comprobación Supabase Preview falló por una política histórica duplicada. La rama `quality/completion-2026-12` prepara la reparación de ese conflicto, migración 011, expiración inmediata, rate limiting y pruebas adicionales.
- El historial actual de Supabase solo registra las migraciones `002`, `003` y `20260413215000`; por tanto, todavía se debe reconstruir la secuencia de actualización antes de tocar la instancia.
- La rama de Supabase figura con estado `MIGRATIONS_FAILED`. El proyecto aparece activo, pero eso no demuestra que el esquema esté listo para recibir las migraciones.
- La cuenta conectada solo tiene un proyecto Supabase y no hay Edge Functions desplegadas; la función `get-gift-content` existe en el repositorio, pero no en el proyecto activo.
- Las migraciones 008–010 añaden endurecimiento de acceso, RPCs administrativas y bucket privado. La migración 011 añade rate limiting server-side y bloqueo inmediato de regalos vencidos, incluso si el cron se retrasa.
- Las correcciones históricas 004/005/007 se encuentran en la rama de cierre, pendientes de CI y nueva revisión de Supabase Preview.

## Pendientes que bloquean declarar el 100%

1. Comparar tablas, columnas, índices, vistas, funciones, triggers y políticas de la instancia real con las migraciones 008–011.
2. Confirmar el estado de los buckets y compatibilidad con los regalos ya compartidos.
3. Preparar respaldo y procedimiento de recuperación antes de cualquier migración.
4. Aplicar las migraciones primero en el clon local PostgreSQL 17 y verificar el acceso administrativo.
5. Probar un pedido gratuito, uno pagado, un cupón, una aprobación, un QR de promoción y un enlace de regalo con fotos.
6. Ejecutar pruebas E2E en navegadores reales y revisar móvil, accesibilidad, rendimiento y errores.
7. Publicar solo tras aprobación, con rollback preparado y sin cambiar el plan gratuito.

## Reglas de operación

- No usar ni recomendar un plan de pago de Supabase.
- No publicar cambios automáticamente en producción.
- No exponer claves `service_role` en el navegador.
- No usar datos reales de clientes en pruebas.
- No considerar una CI verde como sustituto de la validación de integración local ni de la prueba final controlada.
- No marcar el proyecto al 100% hasta que las pruebas de integración y la validación de publicación estén completas.

## Pruebas locales

Requiere Node.js 20 o superior:

```bash
npm test
```

Las comprobaciones automatizadas cubren sintaxis, scripts inline, recursos PWA e invariantes de seguridad. No sustituyen la integración final con Supabase ni las pruebas E2E reales.

## Política de publicación

1. Revisar el diff y exigir CI verde en el commit actual.
2. Respaldar la base de datos.
3. Reconciliar y ejecutar migraciones primero en el clon local PostgreSQL 17.
4. Validar una compra completa y la entrega del regalo.
5. Fusionar el pull request únicamente tras revisión.
6. Desplegar y comprobar el sitio publicado.
7. Monitorear errores, pedidos, almacenamiento y seguridad; conservar el procedimiento de rollback.
