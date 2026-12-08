# Operación de ventas manuales — CorazónCódigo

**Alcance:** primera salida comercial con pagos verificados y aprobación humana.  
**Plan de infraestructura:** Supabase Free ($0).  
**URL provisional:** https://lovecode-mu.vercel.app/  
**Dominio propio:** se añadirá cuando el propietario lo compre.

## Modelo de operación aprobado

La plataforma registra el pedido y prepara el regalo; el propietario verifica el pago, aprueba el pedido y entrega el regalo por WhatsApp. No se exige pasarela automática, webhook de pago, aprobación automática ni correo transaccional para iniciar ventas.

## Flujo del comprador

1. Entra al catálogo, elige una de las experiencias y personaliza el regalo.
2. Envía el pedido desde el checkout. El servidor crea el pedido con estado `pending` mediante `create_order_secure`; el navegador no puede marcarlo como pagado.
3. La pantalla de confirmación muestra el código privado de seguimiento. El cliente debe guardarlo.
4. Realiza la transferencia o el pago con el método publicado y envía el comprobante al WhatsApp de soporte.
5. Consulta el estado desde **Mis Pedidos** usando su código privado. Mientras el propietario no lo apruebe, el pedido sigue pendiente.

## Flujo del propietario

1. Abre `/admin.html` e inicia sesión con la cuenta de Supabase Auth autorizada como administrador.
2. Busca el pedido en la lista administrativa y revisa su referencia, cliente, plan y estado.
3. **Verifica el abono directamente en la cuenta bancaria o en PayPhone.** Una captura, recibo o mensaje del cliente no es prueba suficiente de que el dinero llegó.
4. Solo después de confirmar el ingreso real, presiona **Aprobar** y confirma el aviso de verificación. La RPC `admin_approve_order` valida el rol, acepta únicamente pedidos pendientes y establece el estado y vencimiento en el servidor.
5. Copia el código privado de seguimiento desde el panel. Abre **Mis Pedidos** en la web, consulta ese código y, cuando el pedido esté activo, obtiene el entregable correspondiente.
6. Envía el enlace del regalo o el ZIP al comprador por WhatsApp. Nunca publiques el código privado o el enlace de un regalo en redes, comentarios o espacios públicos.

## Entrega según el plan

- **Demo, Básico y Con Fotos:** después de la aprobación, el rastreador muestra el enlace del regalo, botón para abrirlo, opción para copiarlo y QR.
- **Ultra Premium con hosting extendido:** después de la aprobación, el rastreador muestra el estado del hosting y el enlace del regalo con opciones de abrir, copiar y QR. La rama incorpora esa salida para que el propietario pueda entregarla.
- **Ultra Premium con código fuente ZIP:** al aprobar, el panel solicita un enlace de descarga HTTPS. El rastreador entrega el ZIP; el propietario debe comprobar que el enlace corresponde al pedido antes de aprobar.

La vigencia empieza al aprobar el pedido, no al crear la solicitud. Los periodos los aplica la RPC del servidor según el plan almacenado.

## Habilitar la cuenta administradora — bloqueo actual

La auditoría de solo lectura encontró una cuenta en Supabase Auth y **cero** cuentas con `app_metadata.role = 'admin'`. El panel comprueba ese claim antes de mostrar la administración y `is_app_admin()` vuelve a comprobarlo en el servidor. Por eso no se debe permitir la primera venta pagada hasta que el propietario autorice su propia cuenta.

1. En Supabase Dashboard → Authentication → Users, identifica personalmente la cuenta que pertenece al propietario y copia su UUID.
2. En SQL Editor, como propietario del proyecto, ejecuta el siguiente cambio sustituyendo el marcador por el UUID que acabas de verificar:

```sql
UPDATE auth.users
SET raw_app_meta_data =
  coalesce(raw_app_meta_data, '{}'::jsonb) || '{"role":"admin"}'::jsonb
WHERE id = '<UUID_DE_LA_CUENTA_VERIFICADA>'
RETURNING id, raw_app_meta_data ->> 'role' AS role;
```

3. Confirma que se actualizó exactamente una fila y que el rol devuelto es `admin`.
4. Cierra sesión en el panel y vuelve a iniciar sesión para obtener un JWT nuevo. Comprueba que el panel permite entrar y listar pedidos.
5. No asignes el rol a una cuenta desconocida, no uses `user_metadata` y no publiques el UUID ni los datos de acceso.

No se ejecutó esta modificación durante la auditoría: la identidad de la cuenta no se debe inferir ni elevar automáticamente.

## Comprobación técnica previa a la primera venta

- [ ] El propietario ya puede iniciar sesión en `/admin.html` con su propio usuario administrador.
- [ ] Se creó un backup lógico y se probó su restauración fuera del proyecto activo. El dump de PostgreSQL no contiene por sí solo los bytes de Storage ni toda la configuración/Auth; seguir [SUPABASE_RECOVERY.md](SUPABASE_RECOVERY.md).
- [ ] Desde una máquina con conexión de red, correr `npm run test:connected:readonly` con `PUBLIC_SITE_URL=https://lovecode-mu.vercel.app`, `SUPABASE_URL=https://qmnbcmioylgmcbzqrjiv.supabase.co` y una clave **publishable/anon**. No utilizar service_role ni sb_secret.
- [ ] Con el backup ya probado, hacer un pedido de ensayo no real: verificar creación pendiente, token de seguimiento, aprobación manual, link de regalo, fotos y expiración.
- [ ] Ensayar Ultra hosting y Ultra ZIP por separado, sin utilizar dinero ni datos de clientes.
- [ ] Ejecutar el dry-run de retención de fotos y revisar los resultados antes de habilitar cualquier limpieza.
- [ ] Revisar políticas legales y datos de contacto antes de anunciar públicamente el servicio.
- [ ] Activar el ruleset de protección de `main` y probar que el check `test` sea obligatorio.

## Lo que queda fuera de la primera salida comercial

- No se implementa ni activa pago automático, webhook, conciliación automática o aprobación automática.
- No se necesita el worker de correo de pedidos: el propietario se comunica y entrega por WhatsApp.
- No se programa la limpieza automática de fotos hasta que haya backup restaurable y dry-run revisado.
- El programa de afiliados permanece pausado.
- No se crea una rama ni un proyecto adicional de Supabase. Se mantiene el plan Free.
- El dominio propio se configura más adelante, en una entrega coordinada que actualice Vercel, canonical, sitemap, robots, CORS y QR.

## Cuidado de Supabase Free

La lectura conectada del 7 de diciembre de 2026 confirmó el proyecto `ACTIVE_HEALTHY`, PostgreSQL 17.6.1.084 y organización en plan Free. La captura de consumo compartida muestra uso bajo frente a los límites visibles. Aun así, Supabase puede pausar proyectos Free con poca actividad de base de datos durante una ventana de siete días; unas pocas solicitudes reales de usuarios al día suelen bastar, aunque no es garantía. Revisa el Dashboard y el estado de actividad con regularidad. Consulta la [documentación oficial de pausa de proyectos](https://supabase.com/docs/guides/platform/free-project-pausing).

No hagas solicitudes artificiales intensivas ni cambies a Pro solo para evitar la pausa. Si recibes aviso de inactividad, visita el Dashboard y genera actividad legítima desde la aplicación. Si el proyecto llega a pausarse, reanúdalo desde el Dashboard; antes de cambios operativos conserva el backup.

## Evidencia de la última revisión conectada

- GitHub `main` verificado en `94854713176eeadbd7bd2e6c1d9eee01fc811221`; Quality Checks #1119 terminó en éxito.
- Vercel reporta el deployment de producción `READY` y el alias provisional `lovecode-mu.vercel.app` verificado.
- Supabase organización `free`; proyecto `ACTIVE_HEALTHY`; cero hallazgos críticos y cero incidencias de health check en Advisor.
- Las funciones `get-gift-content`, `send-order-email` y `cleanup-orphaned-gift-photos` están ACTIVE v2. Solo `get-gift-content` es necesaria para servir los regalos; los workers automáticos no son requisitos de la venta manual inicial.
- RLS está activo en `orders`; el rol anon no tiene SELECT directo y no puede ejecutar las RPC de administración.
- En el momento de la auditoría, hay una cuenta Auth y ninguna tiene el claim administrador.
- El preflight HTTP/HTTPS/CORS no pudo ejecutarse desde el entorno de auditoría por un fallo de resolución DNS. Esto no prueba que el sitio esté caído: el test debe repetirse desde una máquina con red operativa.

**No marcar el lanzamiento al 100% hasta completar los checks críticos del propietario y verificar una compra de ensayo de extremo a extremo.**
