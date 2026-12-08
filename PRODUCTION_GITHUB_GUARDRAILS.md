# Protección de producción para GitHub — CorazónCódigo

**Auditoría:** 7 de diciembre de 2026, hora de Ecuador  
**Repositorio:** `eternosd79-source/lovecode`  
**Rama objetivo:** `main`  
**Último commit comprobado:** `37eb223f2e99621eb648fa12be4537f02044133a`

## Hallazgo comprobado

La lectura de la API de GitHub devolvió:
- `protected=false` para `main`.
- `protection.enabled=false`.
- Ningún check obligatorio configurado (`enforcement_level=off`, `contexts=[]`, `checks=[]`).
- La lista de rulesets del repositorio estaba vacía.

El check de CI llamado `test` sí existe y terminó correctamente en Quality Checks #1108. Los estados publicados de Vercel y Cloudflare Workers para el commit también fueron satisfactorios. Son evidencias de que el pipeline funciona; no significa que la rama ya esté protegida ni que se haya probado el sitio conectado.

## Metadatos públicos del repositorio

La API de GitHub también devolvió el campo `homepage` con el valor antiguo `https://lovecode-eta.vercel.app`. Actualízalo en la sección **About** del repositorio para que apunte a la URL provisional pública:

`https://lovecode-mu.vercel.app/`

Este campo es solo metadato del repositorio; no cambia el dominio canonical del sitio ni la configuración de Vercel. Cuando se compre el dominio propio, actualiza este campo junto con canonical, sitemap, `robots.txt`, Open Graph y CORS.

## Configuración recomendada

Un administrador del repositorio debe abrir:

**GitHub → repository `lovecode` → Settings → Rules → Rulesets → New ruleset → New branch ruleset.**

Configurar:

1. **Nombre:** `Protect main for production`.
2. **Enforcement status:** `Active`.
3. **Target branches:** incluir solo `main`.
4. **Require a pull request before merging:** activado.
5. **Require status checks to pass before merging:** activado; añadir el check `test` del workflow Quality Checks. Confirmar el nombre exacto en el selector de GitHub antes de guardar.
6. **Block force pushes:** activado.
7. **Restrict deletions:** activado.
8. **Bypass list:** vacía o limitada estrictamente a una cuenta/app de mantenimiento imprescindible. No dejar bypass general.
9. **Aprobaciones:** no imponer una aprobación externa si el proyecto tiene una sola persona autorizada para revisar; hacerlo bloquearía el flujo normal de una PR propia. Añadir al menos un revisor cuando exista una segunda persona de confianza.

El check `test` es el requisito mínimo recomendado porque es la tarea de CI que ejecuta regresiones JavaScript/seguridad, E2E Chromium, revisión Deno y pruebas PostgreSQL 17. No marques un check de despliegue como obligatorio hasta confirmar que está presente y estable también en los eventos de pull request.

## Prueba obligatoria después de activarlo

- Abrir una PR pequeña y confirmar que GitHub muestra el check `test` como requerido.
- Confirmar que la PR no se puede fusionar mientras el check está pendiente o falla.
- Confirmar que se puede fusionar después de que todos los checks requeridos terminen correctamente.
- Confirmar que un push directo a `main`, el force-push y el borrado de la rama quedan bloqueados.
- Revisar el panel de rulesets y confirmar que el ruleset aparece como **Active** y apunta a `main`.

No se debe asumir que el control está activo hasta completar estas pruebas.

## Límite de esta auditoría

La conexión GitHub disponible en esta sesión permitió consultar branches, protección y rulesets, pero no crear ni activar reglas de repositorio. Por eso este control queda pendiente del propietario con permisos de administración o edición de reglas. GitHub documenta la disponibilidad de rulesets para repositorios públicos en GitHub Free y los requisitos de permisos:

- [Reglas disponibles para rulesets](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/available-rules-for-rulesets)
- [Crear rulesets para un repositorio](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-rulesets/creating-rulesets-for-a-repository)

La protección de GitHub no reemplaza backup, pruebas conectadas, secretos seguros ni rollback. Mantener Supabase en el plan Free; no hacer cambios remotos de base de datos ni modificar secretos como parte de esta tarea.
