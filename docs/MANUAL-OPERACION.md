# MANUAL DE OPERACIÓN — TURNAPP

Para Martín. Qué hacer en las situaciones de todos los días, sin saber programar.

## Retomar el trabajo con Claude Code
Abrí una sesión nueva en https://claude.ai/code con el repo `Consciousnessebooks/turnapp` y escribí solamente:

> Seguí

Claude Code lee `docs/PROGRESO.md`, retoma donde quedó y te contesta en 5 líneas qué hizo y qué necesita.

## Cómo mergear un PR (M-13)
1. Abrí el link del PR que te pasó Claude Code.
2. Esperá a que diga "All checks have passed". Si hay una cruz roja, no mergees y avisale.
3. Hacé lo que dice la sección "Cómo probarlo" del PR.
4. Tocá "Merge pull request" y después "Confirm merge".
5. Respondele a Claude Code: "Mergeado #n" (con el número del PR).

## Email de Supabase avisando que el proyecto se pausó
El plan gratuito pausa el proyecto si la base tiene poca actividad durante 7 días; Supabase avisa por email una semana antes y se puede restaurar hasta 1 año después (https://supabase.com/docs/guides/platform/free-project-pausing, leído 2026-12-27). El workflow "Ping a la base" consulta la base dos veces por día para que no pase.
- **Si llega el aviso de que se va a pausar:** abrí https://github.com/Consciousnessebooks/turnapp/actions/workflows/ping.yml y fijate si las últimas corridas tienen tilde verde. Si dice que el workflow está desactivado, tocá "Enable workflow". Si hay cruces rojas, avisale a Claude Code.
- **Si ya se pausó:**
  1. Abrí https://supabase.com/dashboard/project/hszobstcatbyzijbdnpv
  2. Tocá "Resume project", confirmá y esperá a que diga que está activo.
  3. En https://github.com/Consciousnessebooks/turnapp/actions/workflows/ping.yml tocá "Run workflow" → "Run workflow" y esperá el tilde verde.
  4. Avisale a Claude Code en la próxima sesión.
- **Issue "Mantenimiento: TURNAPP necesita un commit":** lo abre el mismo workflow cuando `main` lleva 45 días sin cambios (GitHub apaga los workflows programados de un repo público a los 60 días sin actividad). Pedile a Claude Code un commit de mantenimiento o mergeá un PR pendiente, y cerrá el issue.

## Si el deploy a producción falla
El workflow "Deploy a producción" corre solo después de cada merge que toca `supabase/` y te manda un email si falla. Abrí la corrida fallida desde https://github.com/Consciousnessebooks/turnapp/actions/workflows/deploy-produccion.yml y mirá qué paso tiene la cruz roja.
- **No lo vuelvas a correr a ciegas.** Pasale a Claude Code el link de la corrida; él lee el log y te dice qué hacer.
- **"CI del commit en verde" falló:** el CI de ese commit dio error. No se tocó producción. Se arregla con un PR nuevo.
- **"Versión del CLI", "Vincular el proyecto" o error de conexión o permisos (token vencido, contraseña cambiada, proyecto pausado):** es un problema del entorno, no del código. Se arregla eso (por ejemplo, un token nuevo, M-05 parte 2) y se vuelve a correr: https://github.com/Consciousnessebooks/turnapp/actions/workflows/deploy-produccion.yml → "Run workflow" → "Run workflow". Como las migraciones aplicadas quedan registradas, la segunda corrida aplica solo las que faltan.
- **"Respuesta inesperada del dry-run":** la herramienta de Supabase cambió su respuesta. No se saltea ese paso: Claude Code lo corrige en un PR y el deploy corre de nuevo al mergearlo.
- **"Freno de migraciones destructivas":** una migración borra datos sin tu aprobación escrita. No se toca producción. Se corrige en un PR.
- **"Aplicar migraciones" falló a mitad:** cada migración se aplica entera o no se aplica (salvo sentencias `concurrently`, que no usamos), pero las anteriores de la misma corrida quedan aplicadas. Claude Code mira en el log qué archivo falló y verifica con la consulta de solo lectura qué quedó registrado. Lo normal es corregir hacia adelante con una migración nueva en un PR. Volver atrás se hace solo con tu "sí" escrito, aplicando los archivos de `supabase/rollback/` de la fase más nueva a la más vieja, nunca al revés.
- **Nunca se edita una migración que ya quedó registrada en producción**: se agrega otra nueva.
- Antes de migrar, el workflow guarda el esquema de la base como "respaldo-esquema-…" (7 días) en la página de la corrida, en "Artifacts".

## Vencimiento del token de solo lectura de la sesión
La sesión de Claude Code consulta la base con un token de solo lectura que cargaste en el entorno. Si Claude Code te dice que la consulta de solo lectura responde 401 o 403, el token venció o se borró: generá uno nuevo con los mismos permisos (solo "Database: Read" del proyecto `hszobstcatbyzijbdnpv`) y cargalo en el mismo lugar del entorno. Nunca lo pegues en el chat.
Fecha de vencimiento del token actual: NO VERIFICADO (Claude Code no puede verla; anotala acá cuando lo generes).

## Si pegaste algo secreto en el chat por error
Tratalo como filtrado: revocá ese valor en el dashboard donde lo creaste y generá uno nuevo directo ahí. Claude Code te da los pasos exactos.

## Vencimiento de los tokens de despliegue
- **Token `github-actions-turnapp`** (M-05 parte 2, secreto `SUPABASE_ACCESS_TOKEN` del entorno `produccion`): vence al año. Fecha de vencimiento: NO VERIFICADO (anotala acá cuando lo generes). Un mes antes, generá uno nuevo con los mismos permisos de M-05, reemplazá el secreto en https://github.com/Consciousnessebooks/turnapp/settings/environments → `produccion` → "Environment secrets" → `SUPABASE_ACCESS_TOKEN` (lápiz) → pegar → "Update secret", y borrá el viejo en https://supabase.com/dashboard/account/tokens. Si vence antes, el deploy falla en "Vincular el proyecto" (ver arriba).
- **Contraseña de la base** (`SUPABASE_DB_PASSWORD`): no vence. Si la cambiás en Supabase, actualizá también el secreto del entorno `produccion`, o el próximo deploy falla.
- **Clave publishable** (variable `SUPABASE_PUBLISHABLE_KEY`): no vence; si la rotás en Supabase, actualizá la variable o el ping falla.
