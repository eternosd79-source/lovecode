# Auditoría conectada — preparación para la primera venta manual

**Fecha:** 7 de diciembre de 2026 (hora de Ecuador)  
**Repositorio:** `eternosd79-source/lovecode`  
**Main verificado antes de esta PR:** `94854713176eeadbd7bd2e6c1d9eee01fc811221`  
**CI:** Quality Checks #1119, run `47981916085`, éxito  
**Vercel:** producción `READY`, alias `lovecode-mu.vercel.app` verificado  
**Supabase:** Free, `ACTIVE_HEALTHY`, PostgreSQL 17.6.1.084

## Resumen

El alcance de venta aprobado por el propietario es manual: el comprador crea el pedido, paga por el método publicado, envía comprobante por WhatsApp; el propietario verifica el abono directamente en su cuenta, aprueba el pedido en el panel y entrega el regalo por WhatsApp. No se requiere webhook, aprobación automática ni worker de email para la primera salida.

**Preparación para venta manual: 58% (14/24 puntos).** El 63% previo era provisional; se corrigió al comprobar que la cuenta Auth todavía no tiene el rol admin, lo que bloquea la aprobación real.

## Evidencia

### GitHub
- PR #57 fue fusionada por squash a `main` en `94854713176eeadbd7bd2e6c1d9eee01fc811221`.
- Quality Checks #1119 terminó con éxito.
- `main` continúa sin protección; la lista de rulesets estaba vacía y no había checks requeridos.
- El metadato `homepage` seguía en `https://lovecode-eta.vercel.app`; corregir a `https://lovecode-mu.vercel.app/` desde About del repositorio.
- La conexión GitHub disponible es de lectura; no puede activar reglas ni editar ese metadato.

### Vercel y host
- Proyecto `lovecode` y deployment de producción `READY`.
- El alias `lovecode-mu.vercel.app` está verificado y asignado al deployment.
- El entorno de auditoría no pudo completar el request HTTP: falló la resolución DNS. No se concluye que la web esté caída; quedan pendientes HTTP 200, HTTPS, cabeceras, canonical, sitemap y CORS desde una red operativa.

### Supabase
- Organización Free; proyecto `ACTIVE_HEALTHY`; PostgreSQL 17.6.1.084.
- Ledger 002–015 y `20260413215000_init_schema`. No reejecutar migraciones.
- `orders` con RLS; anon sin SELECT directo ni permiso para aprobar.
- `admin_list_orders` y `admin_approve_order` están desplegadas en base y protegidas por `is_app_admin()`, que consulta `app_metadata.role=admin`.
- Una cuenta Auth y cero usuarios con ese claim. Es el bloqueo actual para el panel. No se asignó el rol porque no se verificó qué cuenta pertenece al propietario.
- Tres Edge Functions ACTIVE v2; `get-gift-content` es necesaria para entregar los regalos. Los workers de email y limpieza quedan fuera del alcance manual inicial.
- Vault instalado con cero secretos; `pg_net` no instalado; outbox de correo 0 filas; cron actuales para limpieza de límites y expiración. No hace falta crear workers automáticos de correo para la primera venta.
- Storage: 30 objetos en `music_library`, 10 históricos en `user_uploads`, 0 en `gift_photos_private`. No se movió ni borró nada.
- Advisor: cero findings críticos y cero health issues; los warnings SECURITY DEFINER no se modificaron a ciegas.

## Porcentaje y pesos

| Etapa | Puntos | Estado |
|---|---:|---|
| Auditoría y backup | 4/5 | Restauración no probada |
| Mantenimiento DB | 3/3 | Completa |
| Retención de fotos | 3/4 | Falta dry-run conectado |
| Entrega requerida | 3/3 | `get-gift-content` activa; correos automáticos fuera de alcance |
| Recorridos conectados | 0/4 | No hay preflight/E2E conectado |
| Pago y aprobación manual | 1/2 | Falta rol del propietario y prueba panel |
| Aceptación final | 0/3 | Faltan ruleset, legal, dispositivos y rollback |
| **Total** | **14/24 = 58,33%** | **58%** |

## Correcciones incluidas en esta PR

- El panel pide confirmación expresa de que los fondos se han acreditado antes de llamar a `admin_approve_order`; la guía operativa indica que una captura no basta.
- El rastreador de Ultra con hosting extendido ahora muestra el enlace de regalo con copiar, abrir y QR. Antes solo mostraba el estado del hosting.
- Se añaden pruebas de regresión para ambos cambios.
- Se agrega el runbook [MANUAL_SALES_LAUNCH.md](MANUAL_SALES_LAUNCH.md).

## Próximos pasos que requieren al propietario

1. Asignar rol admin únicamente a la cuenta propia identificada en Auth y renovar sesión.
2. Hacer backup completo y probar restauración PostgreSQL 17. Storage y Auth requieren exportación separada; seguir `SUPABASE_RECOVERY.md`.
3. Ejecutar `npm run test:connected:readonly` desde equipo con conectividad y clave pública publishable/anon.
4. Realizar compra de ensayo sin pago real ni datos de clientes y comprobar aprobación, regalo y entregables.
5. Actualizar términos/privacidad/cookies (visibles como abril 2025; privacidad menciona PayPal aunque la web anuncia transferencia/PayPhone) con los datos reales del responsable.
6. Activar ruleset de `main` y actualizar el homepage de GitHub.
7. Aceptar QR/PWA, rendimiento, accesibilidad, móviles y rollback.

## Alcance excluido

Pagos automáticos, webhooks, aprobación automática, correo de confirmación y afiliados. El propietario entrega por WhatsApp y Supabase permanece Free.

No se hicieron escrituras de datos, cambios de secretos, despliegues remotos, modificaciones de Storage ni cambios de plan en esta revisión.
