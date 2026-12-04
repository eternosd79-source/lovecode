# Historial de cambios — CorazónCódigo

## Rama de endurecimiento — 4 de diciembre de 2026

### Pedidos y seguridad
- La creación de pedidos valida planes, precios y promociones desde el servidor.
- El seguimiento privado usa un token independiente del enlace público para compartir un regalo.
- Las tablas sensibles aplican RLS y las consultas de administración pasan por RPCs con comprobación de rol.
- Las funciones privilegiadas establecen un `search_path` explícito y las vistas heredadas aplican los permisos del usuario consultor.
- Se mantienen pruebas de regresión SQL para permisos, cupones, expiración, tokens y acceso a pedidos.

### Experiencia QR
- Se incorpora un enlace QR promocional general: `?promo=regalo`.
- El enlace presenta una invitación a probar experiencias gratuitas durante 24 horas y abre el filtro de plantillas gratuitas.
- Los QR privados de seguimiento y descarga de regalos continúan funcionando de forma independiente.
- La campaña genérica no registra identidad ni atribución de terceros.

### Fotografías y entrega
- Las nuevas fotografías se almacenan en el bucket privado `gift_photos_private`.
- La función `get-gift-content` valida el token de regalo activo y genera enlaces firmados de corta duración.
- El enlace ZIP de los pedidos Ultra se gestiona desde una RPC exclusiva del administrador y no se devuelve en listados públicos.

### Calidad y publicación
- Se amplía la cobertura de pruebas de sintaxis JavaScript, scripts inline, recursos PWA y regresiones PostgreSQL.
- Los cambios continúan en una rama separada; no se publican en producción automáticamente.
- La publicación queda condicionada a reconciliar las migraciones con la instancia Supabase real, verificar almacenamiento y ejecutar una compra de extremo a extremo en staging.

## Alcance del producto

CorazónCódigo ofrece experiencias digitales personalizables, checkout, seguimiento privado, enlaces compartibles, catálogo de plantillas, panel de administración y promoción general mediante QR. Se mantiene el objetivo de operar con el plan gratuito de Supabase.
