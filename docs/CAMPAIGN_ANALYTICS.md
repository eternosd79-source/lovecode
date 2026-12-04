# Métricas privadas de campañas QR

## Qué se mide

La plataforma registra únicamente contadores agregados por día y por etiquetas de campaña:

- `landing_view`: visita a la landing promocional.
- `catalog_view`: entrada a la portada/catálogo.
- `catalog_cta_click`: clic para continuar desde la landing.
- `gift_creation_started`: inicio del flujo de creación de regalo gratuito.
- `free_gift_created`: regalo gratuito creado correctamente en el servidor.
- `gift_opened`: apertura válida de un enlace público de regalo.
- `paid_checkout_started`: inicio del checkout de un plan de pago.
- `paid_order_submitted`: pedido de pago enviado. No equivale a pago aprobado ni a ingresos.

La unidad es el evento, no una persona única. Las vistas de página se deduplican dentro de una pestaña/sesión cuando el navegador permite usar `sessionStorage`. No se registran URL completas, nombres, correos, identificadores de pedidos, tokens de regalo ni contenido personalizado.

## Protección antiabuso

La Edge Function `track-campaign-event` valida origen, método, tamaño, evento y etiquetas UTM. Aplica un máximo de 600 eventos por ventana horaria y origen de red para no bloquear escaneos legítimos desde redes compartidas. La IP no se persiste: se transforma en HMAC-SHA-256 con una clave privada del servidor y una marca de hora; la tabla conserva solo hashes temporales y se limpia al superar 24 horas.

La función falla de forma cerrada para analítica si falta la clave HMAC o la configuración del servidor. El catálogo, checkout y entrega de regalos no dependen de este endpoint: la medición es opcional y nunca debe bloquear una compra o un regalo.

## Configuración de Supabase

1. Aplicar primero las migraciones en un proyecto de staging: `supabase db push`.
2. Generar una clave aleatoria privada de al menos 32 caracteres. Por ejemplo, en un equipo con OpenSSL: `openssl rand -hex 32`.
3. Guardar esa clave como secreto del proyecto, nunca en archivos del repositorio:

   ```bash
   supabase secrets set CAMPAIGN_RATE_LIMIT_SECRET="VALOR_ALEATORIO_GENERADO"
   ```

4. Confirmar que Supabase dispone de `SUPABASE_URL` y `SUPABASE_SERVICE_ROLE_KEY` en el entorno de la función. La clave de servicio solo se usa dentro de la Edge Function.
5. Desplegar la función:

   ```bash
   supabase functions deploy track-campaign-event
   ```

6. Configurar `ALLOWED_ORIGINS` con los dominios exactos que servirán la web, separados por comas. No añadir comodines.
7. Abrir `admin.html` con una cuenta cuyo `app_metadata.role` sea `admin` y verificar que el panel «Resultados de campañas QR» carga los contadores.

## Verificaciones de lanzamiento

- Escanear el QR de prueba y confirmar que la landing registra `landing_view`.
- Continuar al catálogo y verificar que se conserva la atribución UTM.
- Crear un regalo de prueba y abrirlo desde otro navegador/dispositivo; el evento `gift_opened` debe quedar atribuido a la misma campaña.
- Verificar que el dashboard solo devuelve conteos agregados y nunca filas de usuarios o pedidos.
- Probar 601 solicitudes dentro de una ventana horaria desde el entorno de pruebas; la última debe ser limitada.
- Confirmar que un origen no autorizado no recibe permiso CORS.

La CI usa una instancia PostgreSQL de prueba. La migración, el secreto, la función y el job de limpieza aún deben aplicarse/configurarse en Supabase staging antes de habilitar la medición real en producción.
