# Recuperación segura de Supabase — CorazónCódigo

**Revisión:** 4 de diciembre de 2026  
**Estado:** preflight de solo lectura completado; no aplicar todavía a producción.  
**Objetivo:** reconciliar el historial de migraciones con el esquema real sin perder pedidos ni romper enlaces de regalos.

## Hallazgos confirmados en el proyecto existente

La inspección de solo lectura del proyecto activo encontró:

- PostgreSQL 17.6 y extensiones `pgcrypto` y `pg_cron` instaladas.
- El historial de Supabase registra las versiones `002`, `003` y `20260413215000`; no registra las migraciones numeradas 004–010.
- El esquema sí contiene tablas y efectos de distintas migraciones antiguas: políticas administrativas, funciones de expiración y la tabla de pedidos. Parte del SQL histórico parece haberse ejecutado manualmente o de forma parcial.
- `public.orders` tiene los campos de compra actuales, pero no los tokens separados `tracking_token` y `gift_token` que agrega 008.
- Existen funciones heredadas de búsqueda por UUID/nombre y vistas antiguas; se comprobó que las RPC heredadas que 008 retira no tienen dependencias registradas en otras vistas.
- La tabla heredada `public."Pedidos"` existe, no tiene RLS y los roles de navegador conservan permisos históricos.
- El asesor de Supabase reporta dos problemas críticos adicionales ya cubiertos por 008 (RLS ausente en `Pedidos` y dos vistas heredadas que no aplican permisos del invocador), diez funciones privilegiadas ejecutables por `anon`/ `authenticated`, trece funciones con `search_path` mutable y políticas UPDATE permisivas duplicadas en `orders`.
- La protección contra contraseñas filtradas está desactivada en Supabase Auth. Es una configuración de autenticación independiente de SQL y debe revisarse/activarse desde la configuración Auth de staging antes de producción.
- Las vistas `affiliate_summary` y `orders_with_time_left` no tienen `security_invoker`.
- El bucket histórico `user_uploads` es público y tiene políticas de lectura y subida para `public`. La migración 008 conserva la lectura para regalos ya compartidos, pero elimina las políticas de subida pública. Las fotos nuevas se guardan en `gift_photos_private`.
- La auditoría de datos existente encontró dos pedidos; sus precios y nombres cumplen los límites previstos. No se encontraron contadores ni saldos negativos en afiliados. Esta comprobación fue agregada y no leyó mensajes ni fotos de clientes.
- En el código, los flujos nuevos ya usan `create_order_secure`, seguimiento privado, token de regalo separado y almacenamiento privado de fotos.
- La cuenta conectada solo muestra un proyecto Supabase activo y ninguna Edge Function desplegada. `get-gift-content` está en el repositorio y pasa Deno CI, pero todavía debe desplegarse después de validar sus dependencias y secretos en staging.
- No hay staging disponible en la cuenta conectada. La creación de una rama de base de datos puede generar cargos, por lo que no se crea bajo el requisito de mantener el plan gratuito.

## Migraciones objetivo de esta rama

| Orden | Archivo | Propósito |
|---|---|---|
| 1 | `008_security_hardening.sql` | Tokens, RLS, políticas mínimas, retirada de RPC antiguas, vistas seguras, expiración, restricciones de integridad e índices |
| 2 | `009_order_access_rpcs.sql` | Revoca acceso directo a pedidos y habilita funciones administrativas de proyección limitada |
| 3 | `010_private_gift_photos.sql` | Bucket privado y permiso de carga controlado sin lectura pública |

El script `scripts/test-sql-migration.sh` aplica la secuencia anterior sobre un PostgreSQL efímero y ejecuta las pruebas SQL. No se conecta al proyecto activo.

## Lo que NO se debe hacer

1. No ejecutar de nuevo 004, 005, 006 o 007 a ciegas: algunas de sus políticas/funciones ya existen y otras pueden estar aplicadas solo parcialmente.
2. No ejecutar `supabase db push` contra producción mientras el historial no se haya reconciliado.
3. No insertar versiones ficticias en `supabase_migrations.schema_migrations` para que el historial “parezca correcto”.
4. No borrar ni cambiar el bucket `user_uploads`, ni sus objetos existentes: los regalos antiguos pueden depender de esas URLs.
5. No activar migraciones que revoquen la lectura del bucket histórico sin probar antes todos los regalos ya enviados.
6. No aplicar la migración 008 aislada desde SQL Editor en producción sin backup, staging y comprobación posterior.

## Procedimiento recomendado

### A. Preparar un entorno de ensayo

1. Crear una copia de staging con el plan gratuito disponible, o usar una base de pruebas desechable con PostgreSQL 17 y un esquema Supabase compatible.
2. Cargar una copia de estructura y datos anonimizados. No usar fotos ni mensajes reales de clientes para las pruebas.
3. Registrar los valores actuales de políticas, grants, funciones, vistas, triggers, buckets e historial de migraciones.
4. Probar en ese clon la secuencia 008 → 009 → 010. No ejecutar simultáneamente el bootstrap completo `supabase_schema.sql` y la cadena de migraciones.

### B. Validación obligatoria en staging

- Crear un pedido gratuito y uno pendiente de pago mediante `create_order_secure`.
- Validar un cupón válido, uno inválido y dos intentos simultáneos para el mismo cupón.
- Confirmar que anon no puede leer ni modificar directamente `orders`.
- Confirmar que el panel autenticado solo puede gestionar pedidos cuando el JWT contiene `app_metadata.role = admin`.
- Comprobar seguimiento mediante `tracking_token` y lectura del regalo solo mediante `gift_token` y estado activo.
- Subir una fotografía desde checkout, asistente rápido y personalizador; verificar que ninguna nueva fotografía recibe URL pública.
- Confirmar que el endpoint de entrega devuelve URLs firmadas solo después de validar el token.
- Verificar que las imágenes históricas de `user_uploads` siguen visibles para regalos antiguos y que ya no se permiten nuevas subidas públicas.
- Verificar expiración, auditoría, reversión de pedido, eliminación y liberación atómica de cupones.
- Revisar los advisors de seguridad y rendimiento después de las migraciones.

### C. Conciliación del historial

El historial actual no basta para decidir qué versiones históricas deben registrarse como aplicadas. Primero comparar cada DDL antiguo con el estado real del clon. Solo después preparar un plan explícito y revisable para reconciliar el ledger; no inferir que una migración se aplicó por tener algunos de sus efectos presentes.

La migración base `20260413215000_init_schema.sql` tiene una versión con formato temporal que se ordena diferente a las migraciones 002–010 en el repositorio. No renombrarla ni reordenarla después de publicada sin un plan de migración de historial, porque eso puede producir ejecuciones duplicadas.

### D. Producción

Solo después de staging:
1. Tomar y verificar un respaldo recuperable.
2. Elegir ventana de mantenimiento y comunicar que el acceso de navegador a la tabla antigua quedará bloqueado.
3. Aplicar el plan exacto aprobado, en el orden validado.
4. Volver a consultar políticas, grants, funciones, vistas, triggers, tokens e historial.
5. Probar compra, administración, seguimiento, entrega y enlaces existentes desde el dominio publicado.
6. Tener listo el procedimiento de rollback. No borrar objetos antiguos hasta demostrar que no hay regalos activos que dependan de ellos.

## Estado y criterio de cierre

- GitHub: cambios preparados en la rama `security/hardening-2026-12`; PR #2 permanece en borrador.
- CI: se ejecuta en cada commit; no sustituye a staging.
- Producción Supabase: no modificada por esta auditoría.
- Despliegue de frontend/funciones: pendiente.
- El 100% solo puede declararse después de que staging y producción demuestren los flujos completos y la revisión posterior al despliegue sea satisfactoria.

Mantener el plan gratuito de Supabase. No agregar servicios ni facturación sin una decisión explícita del propietario.
