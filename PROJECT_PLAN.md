# CorazónCódigo — Plan de cierre para la primera venta manual

**Revisión:** 7 de diciembre de 2026 (hora de Ecuador)  
**Repositorio:** `eternosd79-source/lovecode`  
**Rama base:** `main`  
**Último main verificado antes de esta PR:** `94854713176eeadbd7bd2e6c1d9eee01fc811221` (PR #57 integrada).  
**CI de main:** Quality Checks #1119, run `47981916085`, completado con éxito.  
**Vercel:** deployment de producción `READY`; alias `lovecode-mu.vercel.app` verificado.  
**Supabase:** organización en Free; proyecto `ACTIVE_HEALTHY`, PostgreSQL 17.6.1.084.  
**Objetivo comercial:** transferencias/pagos manuales, revisión del abono por el propietario, aprobación manual en el panel y entrega por WhatsApp. No se requiere pago automático ni correo transaccional para la primera salida.

## Porcentajes actuales

| Área | Avance | Qué mide |
|---|---:|---|
| Desarrollo del código | **100%** | Implementación del producto y pruebas locales automatizadas dentro del alcance funcional. |
| Proyecto completo | **100%** | Catálogo, personalización, checkout, seguimiento, QR promocional general, PWA, contenido y documentación del producto. |
| Preparación para la primera venta manual | **58%** | 14 de 24 puntos ponderados completados. |

**Cálculo vigente:** (4 + 3 + 3 + 3 + 0 + 1 + 0) / (5 + 3 + 4 + 3 + 4 + 2 + 3) = 14/24 = 58,33%, redondeado a **58%**. Esta medición reemplaza la cifra provisional anterior de 63% (15/24): la verificación conectada de Auth descubrió que ninguna cuenta tiene actualmente el rol administrador, de modo que todavía no está habilitada la aprobación manual real.

El 100% de código/proyecto describe los entregables de software. No equivale a tener una cuenta administradora autorizada, backup restaurable, recorrido conectado validado o aceptación de producción.

## Etapas recalculadas — primera venta manual

| Etapa | Puntos | Estado | Pendiente para cerrar |
|---|---:|---|---|
| 1. Auditoría y recuperación | 4/5 | <badge color="warning">Pendiente 1</badge> | Backup lógico, exportación separada de Auth/Storage/metadatos y prueba real de restauración PostgreSQL 17. |
| 2. Mantenimiento de la base | 3/3 | <badge color="success">Completa</badge> | Migraciones 012/013, rate limiting y tareas de expiración están presentes; no reejecutar migraciones. |
| 3. Fotografías y retención | 3/4 | <badge color="warning">Pendiente 1</badge> | Ejecutar dry-run conectado y revisar el resultado. El bucket privado estaba vacío en la auditoría. No habilitar borrados automáticos aún. |
| 4. Entrega del regalo | 3/3 | <badge color="success">Completa en alcance manual</badge> | `get-gift-content` está ACTIVE v2. Los workers automáticos de correo/limpieza no son necesarios para empezar a vender manualmente. |
| 5. Recorrido conectado | 0/4 | <badge color="danger">Pendiente</badge> | Preflight HTTPS/CORS desde red operativa y una prueba integral con pedido ficticio, aprobación manual, tracking, regalo, fotos y vencimiento. |
| 6. Pago y aprobación manual | 1/2 | <badge color="warning">Pendiente 1</badge> | El código de revisión/aprobación existe, pero Auth tiene una cuenta y cero usuarios con `app_metadata.role=admin`. El propietario debe autorizar su propia cuenta y probar el panel. |
| 7. Aceptación final | 0/3 | <badge color="danger">Pendiente</badge> | Protección de `main`, homepage de GitHub, revisión legal/operativa, accesibilidad/dispositivos y procedimiento de rollback. |

**Pendientes:** 10 puntos de 24. No se contará como completo un punto por tener código o documentación: requiere la validación indicada.

## Modelo comercial que debe mantenerse

1. El checkout crea el pedido como `pending` mediante `create_order_secure`.
2. El cliente envía el comprobante por WhatsApp.
3. El propietario comprueba el abono directamente en el banco o PayPhone. El comprobante no se considera pago hasta que los fondos estén acreditados.
4. El propietario entra a `/admin.html` y presiona Aprobar. El frontend exige confirmación humana y la RPC comprueba `is_app_admin()`, estado pendiente, plan y beneficios.
5. La aprobación establece el estado y vencimiento en el servidor. Después, el propietario usa el código privado de seguimiento para obtener el entregable y enviarlo por WhatsApp.
6. Ultra hosting entrega el enlace del regalo y QR desde el rastreador; Ultra ZIP entrega el archivo HTTPS asociado al pedido.

No añadir webhook, pasarela automática ni aprobación automática al alcance de esta versión. El correo automático de pedidos también queda fuera: el propietario entrega por WhatsApp.

## Evidencia conectada

### GitHub y publicación
- PR #57 está integrada en `main` con el commit `94854713176eeadbd7bd2e6c1d9eee01fc811221`.
- Quality Checks #1119 terminó en éxito.
- La protección de `main` no está activa; no hay rulesets ni check obligatorio confirmados.
- El metadato `homepage` del repositorio aún apunta a un host Vercel anterior. Actualizar desde GitHub → About → Website a `https://lovecode-mu.vercel.app/`.
- La conexión disponible puede consultar, pero no crear rulesets ni modificar la protección del repositorio.

### Vercel
- Proyecto `lovecode`, deployment de producción `READY`.
- Alias `lovecode-mu.vercel.app` vinculado y verificado.
- La respuesta HTTP real, cabeceras y CORS siguen sin verificación desde el entorno de auditoría: el entorno no pudo resolver DNS. Esto no significa que el sitio esté caído.

### Supabase
- Organización `free`, proyecto `ACTIVE_HEALTHY`, PostgreSQL 17.6.1.084.
- Ledger remoto: migraciones 002–015 y `20260413215000_init_schema`. No reejecutar ni usar `db push` a ciegas.
- `orders` tiene RLS habilitado; `anon` no tiene SELECT directo ni permiso para ejecutar RPC de aprobación.
- `admin_list_orders` y `admin_approve_order` existen, fijan `search_path` y verifican `is_app_admin()`.
- `is_app_admin()` consulta `auth.jwt()->'app_metadata'->>'role' = 'admin'`.
- Conteo read-only: una cuenta Auth; cero cuentas con `raw_app_meta_data.role = 'admin'`. No se asignó rol a nadie.
- Las tres Edge Functions están ACTIVE v2. `get-gift-content` es la dependencia necesaria de la entrega de regalos.
- `pg_cron` y Vault están instalados; `pg_net` no. Vault tiene cero secretos. La cola de email tiene cero filas y no hay scheduler de correo/limpieza. Esto es coherente con mantener la entrega por WhatsApp y no activar workers opcionales.
- Storage: `music_library` público con 30 objetos; `user_uploads` público con 10 objetos históricos; `gift_photos_private` privado con 0 objetos, 5 MB y MIME limitado. Preservar los 40 objetos existentes.
- Advisor: cero hallazgos críticos y cero incidencias de health check. Avisos de SECURITY DEFINER siguen revisados y no deben resolverse revocando grants en bloque; el rol administrador se comprueba dentro de las funciones.
- Supabase Free puede pausar proyectos por baja actividad de base de datos durante una ventana de 7 días. Algunas solicitudes reales de usuarios al día suelen evitarlo, pero no es una garantía. Mantener tráfico real y revisar Dashboard; no hacer upgrade solo para evitar la pausa.

### Seguridad de pagos y administración
- El navegador no escribe el estado `paid` de `orders`.
- El servidor determina precio y vencimiento; la aprobación solo funciona con rol admin y pedido pendiente.
- Esta PR añade un aviso de confirmación antes de aprobar y mejora la guía para comprobar el abono real.
- Esta PR añade al rastreador la salida de enlace/QR para Ultra con hosting extendido; previamente solo mostraba el estado del hosting.

## Bloqueos que requieren acción del propietario

1. **Autorizar tu cuenta administradora.** Identificar tu usuario desde Supabase Dashboard → Authentication → Users. Seguir el SQL de UUID verificado documentado en [MANUAL_SALES_LAUNCH.md](MANUAL_SALES_LAUNCH.md). Cerrar sesión y volver a entrar para renovar el JWT. No se eleva ninguna cuenta automáticamente.
2. **Backup y restauración.** Seguir [SUPABASE_RECOVERY.md](SUPABASE_RECOVERY.md). Respaldar base, exportación Auth y objetos/configuración Storage; probar la restauración en PostgreSQL 17 local. No compartir contraseña de base de datos en el chat.
3. **Preflight conectado.** Desde un equipo con red, Node 20+ y una clave pública publishable/anon, ejecutar `npm run test:connected:readonly`. El script no crea pedidos ni cambia filas.
4. **Ensayo integral.** Con el backup probado, crear un pedido de ensayo y recorrer aprobación, tracking, link/QR, fotos, Ultra hosting/ZIP y expiración. No usar pagos ni datos de clientes reales.
5. **Legal y soporte.** Las páginas legales existen, pero su última actualización visible es abril de 2025; privacidad menciona PayPal mientras la web anuncia transferencia/PayPhone. Confirmar responsable, contacto, métodos reales, conservación de fotos, reembolsos y términos antes de publicidad. No inventar datos legales.
6. **GitHub.** Activar ruleset en Settings → Rules → Rulesets dirigido a `main`: PR obligatoria, check `test` obligatorio, bloquear force-push y borrado, sin bypass general. Confirmar la regla con una PR. Actualizar About → Website al host provisional.
7. **Aceptación final.** Revisar QR/PWA, accesibilidad, rendimiento, Android/iOS/escritorio y rollback.

## Decisiones y prohibiciones para esta fase

- Mantener Supabase Free; no crear proyectos ni branches de base de datos adicionales.
- No activar pago automático, webhook, correos de pedidos ni afiliados para el primer lanzamiento.
- No habilitar `pg_net`, secretos ni schedulers de workers automáticos sin un requisito futuro y backup probado.
- No activar limpieza ni eliminar/mover objetos de Storage hasta un dry-run revisado.
- No alterar RLS/grants por los warnings del Advisor sin contrato y regresiones.
- No leer ni publicar service_role, sb_secret, Resend ni EDGE_SHARED_SECRET.
- No reejecutar migraciones remotas registradas.
- No aprobar un pedido basándose solo en una captura de transferencia.
- No declarar 100% ni iniciar ventas a escala antes de completar los bloqueos y probar un pedido de ensayo.

## Pruebas automatizadas

Node.js 20+, Deno 2 y PostgreSQL 17 local/desechable:

```bash
npm test
npm run test:e2e
deno check supabase/functions/get-gift-content/index.ts
deno check supabase/functions/send-order-email/index.ts
deno check supabase/functions/cleanup-orphaned-gift-photos/index.ts
deno test tests/edge/maintenance.test.ts
bash scripts/test-sql-migration.sh
```

Las pruebas locales no son sustituto de la prueba conectada ni de la restauración real.
