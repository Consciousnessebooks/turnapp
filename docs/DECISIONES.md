# DECISIONES — TURNAPP

Formato de cada decisión: contexto, decisión, alternativas descartadas, cómo verificarla, fuente. Claude Code agrega acá cada decisión nueva, cada dato `[VERIFICAR]` verificado (URL y fecha) y cada aprobación de Martín (cita textual). Las decisiones de Martín (D-01 a D-06) mandan sobre la especificación y las auditorías.

## Decisiones de Martín (13/11/2026)

### D-01 · Repo público o privado: lo detecta Claude Code
Martín no sabe la visibilidad del repo. En la primera sesión, Claude Code la detecta con la API REST de GitHub (solo lectura), junto con lo que permite el plan (protección de rama, rulesets, entornos con secretos), y aplica la protección y el modo de despliegue correspondientes (ESPECIFICACION §5.3). Si hace falta algo de Martín, se lo pide con clics exactos (M-14, M-05). Resultado de la detección (2026-11-16, `gh api repos/Consciousnessebooks/turnapp`): **público**, dueño de tipo User, rama por defecto `main`; `branches/main/protection` → 404 "Branch not protected" (protección disponible y sin activar); `rulesets` → `[]`. Por §5.3: **modo A (automático)** y **M-14 variante A** (ruleset `proteger-main`). Por ser público, los riesgos de seguridad de la Fase 0 van solo en el chat.

### D-02 · Dominio propio: SÍ (única excepción al costo $0)
Claude Code verifica precio y requisitos vigentes (.com.ar en NIC Argentina y alternativas) y le da a Martín los pasos exactos para comprarlo. Hosting gratuito que permita uso comercial y dominio propio. El origen definitivo (`https://app.<dominio>`) queda listo antes de que el primer paciente instale la PWA o active avisos (Fase 1c, antes de la Fase 5). Por qué `app.`: el origen de la PWA queda fijo para siempre y el dominio raíz queda libre para un sitio comercial. Dominio elegido: _(pendiente, informe de Fase 0)_.

### D-03 · "Sesiones por mes" reemplaza a las frecuencias
Textual de Martín: "Necesitamos que tenga la opción de cargar cuántas sesiones por mes, hasta 4, pero con la posibilidad de agregar extras. Pueden ser 1, 2, 3, 4 o más."
Modelo (ESPECIFICACION §3): selector "1 · 2 · 3 · 4 · Más" con día y hora habitual; 1 = mismo ordinal (5º → último); 2 = cada dos semanas desde la primera sesión (alternativa 1ª y 3ª semana); 3 = tres semanas elegidas; 4 = todas las semanas con la 5ª incluida por defecto y opción "máximo 4 por mes"; "Más" = varios horarios fijos y/o más de 4 por mes; sesiones extra en cualquier momento, que cuentan en el día 25 y en el total del mes. Regla 7 = "cambio de sesiones por mes" sin huecos. Migración: semanal → 4, quincenal → 2 (conservando la paridad), mensual → 1, bimestral → cada 8 semanas, trimestral → cada 12 semanas (Martín pidió "cada N semanas"; 8 y 12 son la aproximación entera más cercana sin pasar de 2 y 3 meses; el informe de migración le muestra al profesional las próximas fechas para que ajuste). Backtesting obligatorio de todos los patrones (§8.3). Martín valida la pantalla de alta en la preview (M-17) antes de cerrar la Fase 4.
Decisiones de detalle tomadas por el editor del kit: la primera sesión siempre se agenda en la fecha elegida y, si no coincide con el patrón, queda como extra; "semana del mes" = ordinal del día de la semana (`ceil(día/7)`); en 3 por mes no se usa la 5ª semana; "Sin horario fijo" vive dentro de "Más"; colores por opción en §3.3.

### D-04 · Feriados: preguntar antes, nunca cancelar en silencio
14 días antes, "Atiendo / No atiendo" por cada feriado con turnos (se repite a los 7 días y el día anterior); "No atiendo" crea un bloqueo que avisa a los pacientes; sin respuesta, nada cambia. Lista oficial mantenida y verificada, con puentes por decreto. Configuración para automatizarlo (ESPECIFICACION §3.8). Reemplaza el `atiende_feriados = false` del borrador.

### D-05 · Piloto primero
Recorte "Piloto 1" con un profesional real (ESPECIFICACION §2.5 y §9): "Crear profesional" de 3 campos adelantado a la Fase 3, plan "Fundador" gratis y sin límite, carga rápida y "Pegar lista". Las 8 reglas siguen obligatorias para el MVP final; solo cambia el orden (reglas 6 y 7 completas en v1.1). Quién es el profesional piloto: Claude Code se lo pregunta a Martín en M-16.

### D-06 · Estructura de la entrega
Martín sube el kit a `main` antes de la primera sesión (guía). Por eso `CLAUDE.md`, `.claude/agents/` y el hook cargan desde la primera sesión, sin una fase de arranque con reinicio.

## Contradicciones entre auditorías resueltas por el editor del kit (criterio: lo más seguro que no frene el piloto)

| # | Tema | Posiciones | Decisión |
|---|---|---|---|
| C-01 | Token de Supabase para la sesión | producto-ux A10: un solo token de GitHub e introspección por workflow; seguridad C-2 y claude-code C4: token de solo lectura con alcance vía network secret | Token de alcance "Database: Read" del proyecto, solo para `/database/query/read-only`, más la guarda. Un token de escritura en GitHub no se usa para leer. Plan B: M-04. |
| C-02 | MFA del Super Admin | producto-ux M7: recomendado en el piloto, obligatorio en v1.1; seguridad C-6: obligatorio en el servidor (`aal2`) | Obligatorio en el servidor desde la Fase 3, con recuperación documentada antes de activarlo y segundo autenticador sugerido. Son 2 minutos de Martín. |
| C-03 | Vinculación de la app instalada en iPhone | pwa-push A5: cookie de traspaso + código de 6 dígitos; seguridad C-5: vinculación inversa con 8 caracteres o pepper + límite global; producto-ux C5: no borrar el fragmento, "Copiar/Pegar código" | Capas: fragmento que no se borra hasta estar instalada, cookie de traspaso (iOS 17.2+) y, de respaldo, vinculación inversa con código de 8 caracteres, "Copiar código" y "Pegar código", límite global y por IP. El código de 6 dígitos desaparece. El profesional también puede aprobar el código en el consultorio. |
| C-04 | Nombre del profesional en los avisos | producto-ux A9: siempre; seguridad M-6 y pwa-push M6: nunca por defecto | Apagado por defecto; el profesional puede activar "Mostrar mi nombre en los avisos". El caso de dos profesionales se resuelve al abrir el aviso. En avisos se dice "turno", no "sesión". |
| C-05 | Largo del cuerpo del aviso | producto-ux: 120; pwa-push: 178 | 120 caracteres, con versión corta y "Tocá para ver las fechas". |
| C-06 | Instalar en Android antes de activar avisos | pwa-push M7: recomendado; producto-ux C5: opcional | Permitido sin instalar (verificado en el dispositivo), con sugerencia persistente de instalar y detección de pérdida del permiso. |
| C-07 | Actualizar ramas apiladas | producto-ux M6: rebase; claude-code A2: merge | Merge de `origin/main` (rebase exige force push, prohibido). |
| C-08 | Mover una sesión | producto-ux C4: turno nuevo vinculado y el original "reprogramado"; seguridad A-6: misma fila con `fecha_ocurrencia` conservada | Misma fila (idempotencia garantizada), con `movido_desde` y el evento en `turnos_eventos`. |
| C-09 | Límite del alta rápida | producto-ux: 6 campos y 7 interacciones; claude-code B2: 7 y 10; Martín pidió "día y hora habitual" | 7 campos visibles (2 precargados) y 8 interacciones como máximo, contadas por el e2e. |
| C-10 | "Required reviewers" en el entorno `produccion` | seguridad C-1: "si está disponible" | No se usa: la regla de rama impide usar los secretos desde otra rama y el merge de Martín ya es la aprobación. Se evita un clic sin capacidad real de evaluación. |
| C-11 | Arranque | claude-code C2: Fase 0a con PR y reinicio de sesión, script de extracción | Innecesario con el kit subido a `main` (D-06). Las verificaciones de C2 (subagentes visibles, guarda activa) quedan como pasos del Arranque. |
| C-12 | Repo privado gratuito sin secretos de entorno | seguridad C-1: deploy manual o integración de Supabase; claude-code C3: sin protección, la guarda manda | Modo M (manual) por defecto, sin secretos de producción en GitHub; se le ofrece a Martín hacerlo público como opción; la base se aplica antes del merge. |
| C-13 | Generar VAPID y `CRON_SECRET` | seguridad A-8 y pwa-push A1: workflow aparte | Modo A: `bootstrap-secretos.yml` disparado por Martín. Modo M: generación en el navegador de Martín desde Plataforma. Nunca en la sesión ni en el chat. |
| C-14 | SMTP | borrador: Gmail; producto-ux A10: config como código; pwa-push M4: puertos | Proveedor con dominio propio (D-02); Gmail por 465 solo de respaldo temporal; config como código en modo A. |
| C-15 | Avisos previos a la sesión | borrador: 15/30/60; producto-ux A5: día anterior + 1 hora | Día anterior a las 19:00 activado y pre-sesión 1 hora por defecto, configurables. |
| C-16 | Tamaño del backtesting | producto-ux M9: 12 × 60 × 1 para el piloto; borrador: 18 × 200 × 3 con horario de verano | Piloto con todos los escenarios de D-03 y D-04 en 12 × 60 × 1; final completo con dos zonas con horario de verano. |
| C-17 | Cola de avisos y feed `.ics` | seguridad M-2 y A-7 vs pwa-push C1 y M4 (superpuestas) | Fusionadas: reclamo atómico con revalidación de vigencia; feed con token propio de solo lectura más descarga de eventos sueltos. |

## Decisiones técnicas heredadas del borrador (vigentes; detalle en ESPECIFICACION)
- Lógica de agenda en SQL como fuente única de verdad; frontend solo muestra (§3.6).
- TypeScript estricto, React Router, TanStack Query, zod, CSS Modules con tokens; sin Tailwind (§7.1).
- Producción recibe base y funciones solo por el workflow (modo A) o por pedido manual probado (modo M); nunca desde la sesión (§5.3–5.4).
- Origen y `id`/`scope`/`start_url` del manifest fijos para siempre (§7.2).
- Riesgo aceptado: `CRON_SECRET` legible en `net.http_request_queue`; mitigado porque `enviar-push` no recibe parámetros (§7.4).
- La clave privada VAPID no tiene copia: si se pierde, todos reactivan avisos.
- Publicaciones de Realtime permitidas (lista blanca para el test de catálogo): ninguna por ahora; si se usa Realtime para Alertas, solo la tabla `alertas` con RLS.

## Backlog de auditorías (hallazgos MEDIO/BAJO que no entran al piloto)
- Web Vitals de campo y presupuestos de tamaño como bloqueo (pwa-push M9): Fase 8; en el piloto solo se miden.
- Feed `.ics` del profesional (producto-ux M4), ajuste de honorarios en bloque (A11), embudo de instalación (pwa-push A5), varios profesionales con selector (producto-ux M5): v1.1.
- Proyecto `turnapp-staging` (seguridad A-1): opcional, solo si Martín tiene un segundo proyecto gratuito libre.
- MCP de Supabase (claude-code, datos verificados #17): no se usa; alcanza con el endpoint read-only.
- Notas clínicas cifradas, comprobantes, modo oscuro, varios consultorios: backlog de producto (§12).

## Datos verificados por el editor del kit (13/11/2026; reverificar antes de usar)
- Hooks de Claude Code: `PreToolUse` bloquea con `exit 2` aunque falle el JSON; `permissionDecision: "deny"` con exit 0 también; matcher `Edit|Write`; `disableAllHooks` existe en settings (por eso la guarda bloquea escribir `.claude/settings*.json`). https://code.claude.com/docs/en/hooks
- Subagentes: solo `name` y `description` obligatorios; `tools` y `disallowedTools` aceptan lista separada por comas; un directorio `agents` nuevo no se detecta en una sesión ya abierta. https://code.claude.com/docs/en/sub-agents
- Rotación de una clave legacy filtrada: crear secret key nueva, migrar, desactivar las legacy y revocar el secreto JWT legacy desde "JWT signing keys" ("Migrate JWT secret", "Rotate keys", y pasarlo de "Previously used" a "Revoked"); revocar antes de que venzan los tokens cierra sesiones activas. https://supabase.com/docs/guides/security/rotate-leaked-api-keys · https://supabase.com/docs/guides/auth/signing-keys
- Tokens personales de Supabase: con alcance por defecto, permiso "Database" con "Read", empiezan con `sbp_fc`; los de acceso total figuran "Legacy". https://supabase.com/docs/guides/platform/personal-access-tokens

## Registro de decisiones nuevas (Claude Code)
_(agregá acá, la más nueva arriba)_

### N-30 · 2026-12-27 · Fase 2d: deploy de la base a producción (modo A)
- **Orden de `deploy-produccion.yml`** (push a `main` con cambios en `supabase/**` o a mano): vincular → dry-run en JSON → freno sobre esa lista exacta → respaldo de estructura → migrar → comprobar que no quedan pendientes → Edge Functions solo si existe alguna (hoy no). Entorno `produccion` (solo `main`), `permissions: contents: read`, una sola corrida a la vez.
- **CLI 3.2.0** (de su código fuente y `--help`): `--remote` (no `--linked`), `db push --remote --yes --skip-vault`, `db dump` sin `--data-only` ya es solo estructura. El token y la contraseña se pasan solo a los pasos que los usan, nunca a `npm ci`.
- **Respaldo:** artifact de 7 días (`actions/upload-artifact` v7.0.2 fijado por SHA verificado con `git ls-remote`). Es público como el repo, pero es solo estructura, que ya es pública. Si el dump tiene algo con forma de clave, frena antes de subir y antes de migrar. Con datos reales vale §5.2.
- **Frontend:** el deploy no lo toca; hoy el frontend no usa la base (N-10). El orden base → frontend llega en la Fase 3.
- **El deploy no espera al CI de `main`:** lo compensan los checks obligatorios `verificar` y `base` en el ruleset `proteger-main` (M-05).
- **Freno de migraciones** (`scripts/ci/freno-migraciones.sh`, job `base`): sobre las migraciones nuevas o modificadas, frena `drop table/column/schema/materialized view/extension/sequence/owned/database`, cualquier `drop ... cascade`, `truncate`, `delete from` y `alter table ... drop` (incluye `drop not null` y `drop constraint`) fuera de cuerpos de función. Los bloques `do` se revisan enteros. Pasa solo con la primera línea `-- APROBADO-POR-MARTIN: AAAA-MM-DD PR #n` citada igual en este archivo. Límite conocido: no ve una función destructiva creada y llamada en la misma migración; lo cubre la revisión. Las 33 migraciones actuales pasan.
- **`sin-secretos-supabase.sh`:** solo `deploy-produccion.yml` puede usar `secrets.SUPABASE_*`; `toJSON(secrets)` y `secrets: inherit` siguen prohibidos en todos.
- **`ping.yml`:** dos veces por día y a mano, POST a `rpc/ping` con la clave publishable (variable de repositorio `SUPABASE_PUBLISHABLE_KEY`, rechazada si no empieza con `sb_publishable_`). Job `mantenimiento`: si `main` lleva 45 días sin commits, abre un issue.
  - Verificado el 2026-12-27: el plan gratuito pausa el proyecto tras 7 días de poca actividad y avisa por email una semana antes (https://supabase.com/docs/guides/platform/free-project-pausing); GitHub desactiva los workflows programados de un repo público tras 60 días sin actividad (https://docs.github.com/en/actions/how-tos/manage-workflow-runs/disable-and-enable-workflows).
- **Token del deploy (M-05):** token personal con alcance de proyecto, distinto del de lectura de la sesión: Project settings, API keys, Connection pooling y Production branches en lectura. Sin "API key secrets" (permite leer la clave secreta) ni Database/Migrations (`db push` usa la contraseña). Fuente: https://supabase.com/docs/guides/platform/personal-access-tokens (2026-12-27).
- **Arreglos de la puerta (qa-testing, auditor-seguridad, arquitecto-supabase):**
  - Freno: revisa entero todo cuerpo entre dólares de una sentencia `do`, con o sin `language` antes (antes `do language 'plpgsql'` lo esquivaba); suma `merge … then delete`, `drop policy`, `disable row level security` y `no force row level security`; ante SQL raro falla cerrado. Límites aceptados, cubiertos por la revisión: el comando de `cron.schedule($$…$$)`, una función destructiva creada y llamada en la misma migración, SQL armado en tiempo de ejecución (`execute format(...)`) y `alter type ... drop attribute`.
  - `sin-secretos`: el entorno `produccion` solo aparece en `deploy-produccion.yml`, en cualquier forma; `secrets[expr]` con índice no literal prohibido en todos.
  - Deploy: espera hasta 40 minutos que `verificar` y `base` del mismo SHA estén en success (job con solo `checks: read`); comprueba que la CLI sea la de `package.json` antes de recibir secretos; se dispara también con `package-lock.json` y con el freno.
  - Token del deploy sin permiso de Edge Functions hasta la Fase 3 (privilegio de más mientras no hay funciones).
  - `pg_cron` se activa a mano desde el dashboard antes del merge (M-05 parte 6); la migración usa `if not exists`, así que es compatible. Fuente: https://supabase.com/docs/guides/cron/install (2026-12-27).
  - `docs/MANUAL-OPERACION.md`: qué hacer si el deploy falla a mitad (no re-correr a ciegas, corregir hacia adelante, rollback solo con el "sí" de Martín, nunca editar una migración registrada), pausa del plan gratuito y renovación de tokens.
  - Condición de salida (auditor-seguridad): antes de que haya datos reales, el respaldo pasa a §5.2 (cifrado y fuera de GitHub); el artifact público sirve solo mientras sea estructura.
- **NO VERIFICADO hasta la primera corrida:** que link, dry-run, dump y push funcionen en el runner contra producción con esos permisos; la forma del JSON del dry-run (sacada del código de v3.2.0); que `rpc/ping` responda con la clave publishable; `pg_cron` en producción (N-21). El ping falla hasta que la 2d esté en producción, por eso M-05 va antes del merge.

### N-30a · 2026-12-27 · M-20 resuelto: token de solo lectura con alcance
- Martín generó un token personal de Supabase con alcance de proyecto (TURNAPP) y un único permiso: Database → Read (`database_read`, el que pide el endpoint de solo lectura). Fuentes consultadas el 2026-12-27: la referencia "v1 read only query" de la Management API y el anuncio "Scope your personal access tokens" en el blog de Supabase. No se usó el preset "Read-only" porque incluye las claves del proyecto.
- El secreto viejo, atado a la ruta exacta, tenía prioridad sobre el nuevo y seguía mandando el token vencido: hubo que borrarlo. Queda un solo secreto para el host de la Management API.
- Introspección de solo lectura (2026-12-27): producción no tiene `supabase_migrations.schema_migrations` (nunca se aplicó una migración), `public` tiene las mismas 11 tablas y 2 vistas que `supabase/fixtures/esquema-produccion.sql`, 3 usuarios de Auth, extensiones de fábrica sin btree_gist ni pg_cron. La réplica de CI sigue siendo fiel.
- Dueños verificados (2026-12-27, consulta de solo lectura pedida por arquitecto-supabase): en `public` no hay tablas, vistas, secuencias ni funciones cuyo dueño no sea `postgres` (0 filas), así que el `set schema` de `20261218100300_legado.sql` puede moverlas al correr como `postgres`. `pg_cron` está disponible (1.6.4) y no instalada.

### N-29 · 2026-12-21 · Fase 2c-3: vinculación inversa y token ics
- **Vinculación inversa (§6.2):** usa `vinculaciones_pendientes` e `intentos_vinculacion` de la 2a, sin tablas nuevas en public.
  - `portal_vinculacion_iniciar(secreto)` (anon): secreto base64url de 43 caracteres; guarda sha256 del secreto y HMAC del código (ver arreglos de la puerta). Código `ABCD-EFGH` del alfabeto §6.2 sin sesgo (rechazo de bytes >= 248), válido 10 minutos. Tope de 500 vinculaciones vigentes sin canjear en la plataforma (`P0001 limite_llamadas`).
  - `portal_aprobar_vinculacion(token, codigo, ip)` (anon, link o dispositivo, cuenta como escritura) y `aprobar_vinculacion(paciente_id, codigo)` (profesional, desde la ficha). Una aprobación fallida responde `{"aprobada": false}` sin distinguir motivo y sin error, para que el intento quede registrado.
  - Límite global: 50 fallidas por hora cierra 15 minutos. Por IP: 10 por hora, IP solo aceptada desde `service_role` (Edge Function de la Fase 3), guardada como HMAC con pepper en `interno.vinculacion_config`.
  - NO VERIFICADO: qué header de IP es confiable detrás del gateway; no se lee ningún header. Riesgo aceptado hasta la Fase 3: mientras anon llame directo, el límite por IP se esquiva; quedan el global, el tope de 500 (que a su vez es un riesgo de denegación de servicio, ver abajo) y las 20 escrituras por token. En la Fase 3 se decide sacar el grant a anon y que llame solo la Edge Function.
  - `portal_vinculacion_canjear(secreto)` (anon): pendiente o token de dispositivo una sola vez; todo lo demás `28000`. Locks consultorio → vinculación → paciente. Mismas reglas que el canje: tope de 5 dispositivos y alerta "Se vinculó un dispositivo nuevo a {Apellido}".
  - Los dispositivos vinculados suman al conteo del link, pero la vinculación no se frena por el cupo de 10 canjes (exige token válido o sesión del profesional, más el código).
  - Tests de concurrencia con dblink: dos canjes del mismo secreto (uno gana) y dos vinculaciones con 4 dispositivos previos (quedan 5 activos). Cierra el pendiente de N-27.
- **Token ics (§7.6):** `portal_token_ics(token)` rota el único ics del paciente (cuenta como escritura). `portal_ics(token)` acepta solo ics, vence sin uso a los 180 días, devuelve zona, dirección (solo si no es virtual) y eventos `{uid, inicio, fin, estado, sequence}` desde 31 días atrás, máx. 400, sin descartados ni datos del profesional. Las demás `portal_*` siguen rechazando el ics.
- **Retención:** el job diario también revoca ics sin uso de 180 días, borra vinculaciones vencidas o canjeadas hace 30 días e intentos de más de 24 horas.
- **Arreglos de la puerta (revisor-codigo, auditor-seguridad, qa-testing):**
  - Las funciones para anon llevan el prefijo `portal_` (CLAUDE.md: anon solo ejecuta `portal_*` y `ping`): `portal_vinculacion_iniciar` y `portal_vinculacion_canjear`. El catálogo 000 ya no tiene excepción.
  - El código se guarda como HMAC-SHA256 con el pepper de `interno.vinculacion_config`: con un SHA-256 simple, los 31^8 códigos se recorren offline.
  - El corte global, el límite por IP y el registro de intentos aplican solo a la vía del portal. La aprobación del profesional desde la ficha la limita su cuota 'agenda' (600 por hora) y no queda cerrada por el corte global.
  - `portal_ics` y `portal_token_ics` también las ejecuta `service_role` (Edge Function `calendario`, Fase 3).
  - Feed con más de 400 turnos: entran primero los que no terminaron; se caen los pasados más viejos, nunca un futuro.
- **Riesgos aceptados hasta la Fase 3 (arquitecto-supabase):** con 500 llamadas anónimas cada 10 minutos se llena el tope de vinculaciones vigentes y se frena la vinculación inversa en toda la plataforma; y unos 3 tokens válidos alcanzan para disparar el cierre global de 15 minutos. Ninguno expone datos; solo frenan el camino de respaldo. En la Fase 3 la Edge Function con límite por IP pasa a ser la única que llama (sin grant a anon). Se vigila en `admin_plataforma`.
- **Mejoras futuras (BAJO):** que `canjear_link` use `crear_dispositivo` para no duplicar el tope de 5; recibir la IP como texto; contador de `sequence` en `turnos` si el feed crece.
- **Pasan a la Fase 3** (necesitan Edge Functions): el traspaso por cookie (`portal-traspaso`), el `.ics` servido por `calendario` y el test de integración con `supabase-js` junto con esas funciones.

### N-28 · 2026-12-21 · Fase 2c-2 dividida otra vez
- **Por qué:** lo que quedaba de la 2c (N-26) supera las ~1500 líneas por PR.
- **2c-2:** `admin_*` agregadas (con `aal2`, `admin_log`, suspender/reactivar), `portal_guardar_suscripcion` con hosts permitidos y `portal_confirmar_recepcion`.
- **Decisiones de la 2c-2:**
  - `admin_*` exigen fila en `super_admin` y `aal2` (`interno.admin_de_sesion`); con `aal1` dan `42501 sin_permiso`. Solo números de pacientes; de los profesionales sí nombre, apellido y email (lista "Profesionales" de §4).
  - Estado del profesional: "Invitado" = sin `user_id`; un invitado no se reactiva (lo activa aceptar la invitación).
  - Suspender: `activo = false`, desactiva las suscripciones del consultorio (profesional y pacientes), descarta los avisos pendientes y deja `admin_log` solo con contadores. Cerrar sesiones de Auth queda para la Edge Function de la Fase 3. Reactivar no reactiva suscripciones: cada dispositivo las vuelve a guardar.
  - "Accesos sin enviar" no es medible (la base no sabe si el link se mandó): se muestra sin acceso / link sin abrir / abiertos.
  - Último ping: no se registra (`ping` es de solo lectura); lo muestra el workflow de la 2d.
  - Hosts de avisos permitidos en `interno.hosts_push` (fcm.googleapis.com, push.services.mozilla.com, push.apple.com, notify.windows.com; host exacto o subdominio), cambiable solo por migración. NO VERIFICADO contra la documentación de cada proveedor: es la lista de §7.4, la más conservadora. Endpoint `https://`, sin usuario, puerto ni fragmento, hasta 1000 caracteres; claves p256dh de 65 bytes (0x04) y auth de 16.
  - Un endpoint ya registrado por otro dueño pasa al último que lo guarda (`admin_log` `suscripcion_reasignada`, sin datos). Máximo 5 suscripciones activas por paciente. Límite de 10 por hora por token, además de los de N-27.
  - `portal_confirmar_recepcion` responde igual siempre (sin oráculo); marca `ultimo_visto` y `notificaciones.recibida_en` (columna nueva, el rollback no la borra) solo si el aviso es de ese paciente.
- **Arreglos de la puerta de la 2c-2:**
  - Reasignar un endpoint solo entre pacientes del mismo profesional (madre con dos hijos en un celular). Si es del profesional o de otro consultorio, no se toca y responde `22023 endpoint_en_uso`, para que el portal diga que en ese celular los avisos ya los recibe otra cuenta (producto-negocio y auditor-seguridad). Un dispositivo con varios dueños queda en el backlog (v1.1).
  - Riesgo aceptado (auditor-seguridad): `endpoint_en_uso` confirma que ese endpoint ya está registrado por otra cuenta; requiere poseer el endpoint (alta entropía, no enumerable) y da un mensaje claro al paciente legítimo. Los intentos rechazados no consumen cupo (riesgo de N-21).
  - Hosts de avisos con etiquetas DNS válidas.
  - `turnos_proximos_7_dias` ya los excluye: cuenta solo `confirmado` y un descartado siempre es `cancelado_profesional`.
- **Para la 2d y las Fases 3, 5 y 6 (arquitecto-supabase, auditor-seguridad):**
  - El worker de la cola revalida `profesionales.activo` y `suscripciones_push.activa` justo antes de enviar (suspender no frena un aviso ya en `enviando`); reclama y suelta en transacción corta, sin bloquear notificación y suscripción a la vez (o en el orden suscripción → notificación), para no chocar con suspender y confirmar recepción.
  - enviar-push repite la validación de hosts y no sigue redirecciones.
  - La Edge Function de suspender cierra las sesiones de Auth (Fase 3); hasta entonces el panel deja de responder porque `profesional_actual_id` exige `activo`.
  - Verificar la lista de hosts contra la documentación de cada proveedor antes de la Fase 5.
  - `admin_plataforma` solo ve jobs agendados por `postgres`; los límites de la 2c-2 también se deshacen con la transacción (riesgo de N-21). Índice por `notificaciones.creada_en` cuando crezca.
  - UI de la Fase 4: al reactivar, avisar que los pacientes tienen que volver a activar los avisos.
- **2c-3:** vinculación inversa (`portal_aprobar_vinculacion`, `vinculacion_*`, traspaso), token `ics`, test de concurrencia del canje y test de integración con `supabase-js` contra el stack local.

### N-27 · 2026-12-20 · Fase 2c-1: portal del paciente
- **Un solo error de token:** `28000 acceso_invalido` (403) para token mal formado, inexistente, revocado, vencido, `ics`, o paciente/profesional inactivo. Cierra el pendiente de N-22 (las `portal_*` rechazan pacientes inactivos).
- **Tokens:** las `portal_*` aceptan el link (30 días) y el de dispositivo (usado en los últimos 180 días); el canje solo acepta el link. Máx. 5 dispositivos: al sexto se revoca el de uso más viejo con sus suscripciones. `ultimo_uso` se actualiza también al leer.
- **Locks:** consultorio → acceso → paciente → turnos, el mismo orden que la agenda. Por eso `portal_ver` se serializa con las operaciones de agenda de ese profesional; aceptable para el piloto, revisar si el portal crece.
- **Límite (§6.8):** 20 escrituras por hora por token (canje, cancelar, teléfono, privacidad). Ver y salir no cuentan. Mismo riesgo aceptado de N-21.
- **Link al dar de alta:** solo por `alta_paciente`, que ahora devuelve `token` una única vez. "Reenviar acceso" revoca todo (link, dispositivos, ics) y las suscripciones; rechaza pacientes de baja y devuelve `telefono_cambiado` si fue hace menos de 7 días.
- **Lo que ve el paciente (`portal_ver` y la vista previa):**
  - sus datos y las versiones aceptadas del aviso de privacidad;
  - nombre del consultorio, dirección solo si la modalidad no es virtual, link de videollamada solo si es virtual, celular del profesional, anticipación y zona;
  - turnos desde el mes anterior (máx. 400) con `cancelable`, sin descartados.
  - Nunca: notas, especialidad, ni nombre del profesional.
- **Teléfono:** el portal edita solo el del paciente (E.164), con alerta al profesional; el del tutor no.
- **`version_minima`:** fila única de `interno.plataforma`, cambia solo por migración.
- **Limpieza diaria (07:00 UTC, `limpiar-accesos-portal`):** revoca dispositivos sin uso de 180 días y links de más de 30, borra revocados de más de 30 días y ventanas de límite vencidas.
- **Arreglos de la puerta (e751168):**
  - El link sigue sirviendo 30 días (§6.2; producto-negocio lo confirmó por los pacientes mayores que lo abren en más de un navegador), pero cada canje genera la alerta "Se vinculó un dispositivo nuevo a {Apellido}" y hay un tope de 10 canjes por link (el 11.º da el error único). Si el profesional ve algo raro, "Reenviar acceso" revoca todo.
  - Límite por paciente además del de token: 40 escrituras por hora (`interno.limites_portal_paciente`), para que crear tokens nuevos no multiplique el cupo.
  - Las lecturas (`portal_ver`, vista previa) ya no toman el lock del consultorio; solo las escrituras y `portal_salir`.
  - El primer select del acceso filtra revocados.
  - `portal_cancelar` responde `turno_no_confirmado` también para un turno pasado (sin el detalle de `turno_pasado` del profesional).
  - Riesgo aceptado: la limpieza diaria no toma el lock del consultorio; un choque con un reenvío a las 07:00 UTC aborta una de las dos y el job reintenta al día siguiente. Los dispositivos de la vinculación inversa (2c-2) van a contar para el tope del link vigente (decidir y testear en la 2c-2). `interno.limites_portal_paciente` usa FK simple a `pacientes(id)` (tabla interna sin acceso desde la API; `id` es único). Falta un test de dos canjes concurrentes contra el tope de 5 (2c-2).

### N-26 · 2026-12-20 · Fase 2c dividida en dos sub-PRs
- **Por qué:** las funciones de §6.2, §6.8 y §8 juntas superan las ~1500 líneas por PR (regla 3).
- **2c-1 Portal:** accesos (link, canje a dispositivo, reenviar), `portal_ver`, `portal_cancelar`, `portal_editar_telefono`, `portal_registrar_privacidad`, `portal_salir`, límites de escritura, `profesional_vista_portal` y `ping()`.
- **2c-2 Resto:** `admin_*` agregadas, `portal_guardar_suscripcion` (con lista de hosts permitidos, anti-SSRF), `portal_confirmar_recepcion`, vinculación inversa (`portal_aprobar_vinculacion`, `vinculacion_*`, traspaso), token `ics` y test de integración con `supabase-js` contra el stack local.

### N-25 · 2026-12-20 · Fase 2b-4: panel sobre el esquema nuevo
- **Alcance (N-20):** solo lectura. Las pantallas que escriben (No atiendo, horario de atención, conflictos, borrar bloqueo, cambio de plan) son de la Fase 4, con los pendientes anotados en N-22, N-23 y N-24.
- **Plan mostrado:** se deriva de la serie vigente con `planDeSerie` hacia las claves de `lib/planes` para no tocar la UI: cada 1/2/8/12 semanas → 4 por mes / 2 por mes / cada 8 / cada 12; `mensual_ordinal` y una semana del mes → 1 por mes; dos semanas → 2; tres → 3 por mes (clave nueva `tres_por_mes`, color `--plan-3`); cuatro → 4. El resto (cada 3 o 4 semanas) se muestra "Sin plan" hasta que la Fase 4 rehaga las etiquetas.
- **Serie vigente:** la que no terminó antes de hoy y empezó primero. Con un cambio de plan futuro se sigue mostrando la actual. Un paciente que solo tiene una serie futura (alta que arranca más adelante) muestra esa serie: es la que va a tener.
- **Zona:** fechas y horas del panel en America/Argentina/Buenos_Aires (`lib/fechas`), igual que el resto de la UI. Mostrar la zona del profesional queda para cuando haya uno fuera de Argentina.
- **Descartados:** el panel excluye los turnos con evento `conflicto_descartado` (predicado de N-23), con una consulta a `turnos_eventos` solo si hay cancelados en el rango.

### N-24 · 2026-12-19 · Fase 2b-3: datos de feriados (`[VERIFICAR]` de §3.8)
- **Fuentes oficiales leídas el 2026-12-19:**
  - Ley 27.399, arts. 1, 6 y 7: https://www.argentina.gob.ar/normativa/nacional/ley-27399-281835/texto
  - Decreto 614/2025 (trasladables que caen en fin de semana: los decide la Jefatura de Gabinete): https://www.argentina.gob.ar/normativa/nacional/decreto-614-2025-416911/texto
  - Resolución JGM 164/2025 (no laborables turísticos 2026: 23/3, 10/7 y 7/12): https://www.argentina.gob.ar/normativa/nacional/resoluci%C3%B3n-164-2025-421799/texto
- **NO VERIFICADO:**
  - el calendario oficial ya armado: la página de Jefatura arma las fechas con JavaScript y la de 2027 da 404;
  - las fechas de Carnaval y Semana Santa: se calculan desde la Pascua;
  - la fecha efectiva de los trasladables: se calcula con el art. 6;
  - el traslado del 20/11/2027 (cae sábado) y los días turísticos de 2027: no se encontró norma;
  - boletinoficial.gob.ar no está en los hosts permitidos de la sesión.
- **Decisión** (la más segura para los datos, que no frena el piloto):
  - Se cargan los feriados que salen de la ley más los turísticos de 2026 por la Res. 164/2025. Los de fecha calculada llevan en `fuente_url` la URL de la ley.
  - No se cargan el 20/11/2027 ni turísticos de 2027.
  - Un feriado que falta nunca cancela nada: sin fila, no hay pregunta ni bloqueo, y el profesional atiende normal. El job del día 1 alerta al Super Admin.
  - Los turísticos se cargan como `no_laborable` (la resolución los llama "días no laborables con fines turísticos"), así que solo cuentan si el profesional activa los no laborables.
  - Jueves Santo: `no_laborable`. El 2/4/2026 coincide con Malvinas y queda como inamovible; la tabla tiene una fila por fecha.
- **Pendiente:** Martín confirma el calendario 2027 con el navegador (M-23) antes del primer feriado con preguntas (14 días antes del 8/2/2027).
- **Datos cargados** (20261219101400): 3 filas de diciembre de 2026 y 16 de 2027, con `on conflict do nothing`.
  - Alerta "Revisá los feriados de {año}" si un año cargado desde enero tiene menos de 4 trasladables, desde noviembre del año anterior. Hoy salta para 2027 por el 20/11 sin decidir.
- **Lógica de la 2b-3** (7b0cabe, 9fbd570):
  - **Preguntas de feriado:** se hacen 14, 7 y 1 día antes, solo si ese día hay turnos confirmados, y nunca el mismo día del feriado. Los turnos agendados después de la primera pregunta entran en las siguientes.
  - **"No atiendo":**
    - Crea un bloqueo de día completo con el mensaje de §3.8. El aviso al paciente usa el título y el cuerpo de §4.8 ("Cambió tu turno / El {día} no hay turno (feriado). Retomamos el ...").
    - No se deshace por la RPC: se deshace borrando el bloqueo. Sí se puede pasar de "Atiendo" a "No atiendo".
  - **Modo automático:** bloquea y avisa 14 días antes, aunque ese día no haya turnos todavía.
  - **`no_laborable`:** se tiene en cuenta solo si el profesional lo activa (`feriados_no_laborables`, que ya existía desde la 2a).
  - **`resumen_mes`:** `honorario_por_turno` es null si el honorario varía en el mes, y entonces el honorario va por fecha.
  - **Cambios después del resumen:** si el resumen del mes ya salió, un trigger en `turnos` encola "Hay cambios en tus turnos de {mes}": uno por paciente, mes y transacción. No avisa por los turnos que crea el generador.
  - **Horario de atención:**
    - Se copia de `legado.profesionales`.
    - Sin horario cargado, `proximo_hueco` sigue usando el día entero, y `proximos_huecos` usa lunes a viernes de 8:00 a 18:00.
    - `fuera_de_horario` solo avisa: nunca impide agendar.
- **Arreglos de la puerta de la 2b-3** (0574ba4):
  - **Un solo aviso por acción:** `turnos_cambio_resumen` es un constraint trigger diferido. No encola si la misma transacción ya avisó a ese paciente, y su dedupe es por paciente, mes y día local.
  - **`feriados.verificado`:** por defecto es false. Están en true las fechas fijas de la ley y diciembre de 2026; en false, Carnaval, Semana Santa y los trasladables calculados. El modo automático pregunta en las no verificadas. M-23 las pasa a true.
  - **"No atiendo" y automático:** no pasan el texto del sistema por `validar_mensaje_bloqueo`.
  - **Horario de atención:** acepta "24:00" como fin.
  - **Alerta de `feriados_uno`:** ya no lleva el UUID del consultorio.
  - **Diferido a la Fase 7:** la alerta de `generar_horizonte_uno` (de main) todavía lleva el UUID, porque la usan 040 y 060.
  - **No se carga el 20/11/2027:** el Decreto 614/2025 deja que la Jefatura de Gabinete lo mueva al viernes o al lunes. Queda para M-23 y la alerta de faltantes lo mantiene visible.
  - **`proximo_hueco` en un día sin horario cargado:** devuelve null, coherente con §3.12. La UI ofrece igual elegir día y hora.
- **Bajos aceptados en la segunda ronda (43585d1):**
  - El aviso de cambios detecta el aviso de la misma acción con `creada_en = now()`. Depende de que nadie cargue `creada_en` a mano, y omite el aviso si en la misma transacción hubo un aviso de otro tipo para ese paciente. Hoy ningún job encola avisos junto con una operación sobre turnos; revisarlo en las Fases 5 y 6.
  - El rollback borra la columna `verificado` (es nueva en esta fase).
  - Tests: el rango semiabierto de 100 y un helper `simular_commit()` quedan como mejora.
- **NO VERIFICADO:**
  - el disparo del trigger diferido en un commit real (los tests usan `set constraints all immediate`);
  - el job `feriados-diario` disparado de verdad por pg_cron (los tests llaman al núcleo con reloj simulado);
  - `proximos_huecos` en una zona con horario de verano;
  - la copia desde `legado.profesionales` con datos reales.

### N-23 · 2026-12-19 · Fase 2b-2b: cambio de plan, conflictos y bloqueos
- **Contexto:** §3.7 (regla 7) y los pendientes de N-22. Mismo patrón que la 2b-2: un núcleo en `interno` que recibe la fecha de referencia y una RPC pública `security definer` que cuenta la llamada.
- **Alcance del cambio de plan:** reemplaza todas las series del paciente que siguen vigentes en `desde`; con `p_recurrencia_id`, solo esa serie ("cambiar día y hora").
  - `nuevo_plan` usa el formato de series del alta, más un `ancla` opcional para elegir la opción.
  - Se valida todo antes de tocar nada; cualquier error devuelve `series_invalidas`.
  - `desde` toma por defecto la próxima sesión y no puede ser pasada.
- **`proponer_cambio_plan`** (cuota `lectura`, solo lectura): mira desde `desde` hasta el horizonte, y como mínimo 8 semanas.
  - Devuelve `sentido` (baja, sube o igual), las bajas y los horarios que se liberan.
  - Las fechas nuevas vienen marcadas como libre, ocupado o bloqueado. Las ocupadas no traen datos del otro turno y sí un hueco sugerido.
  - Las opciones aparecen solo al bajar: el ancla de "cada N semanas", o las semanas {1,3} o {2,4} del mes.
  - Los turnos que se van a dar de baja no cuentan como ocupados.
- **`aplicar_cambio_plan`** (con lock):
  - cierra las series viejas con `vigente_hasta = desde - 1`;
  - deja en `cancelado_cambio_plan` sus turnos futuros desde `desde`, sin tocar el pasado ni las extras;
  - crea las series nuevas y genera;
  - resuelve los conflictos abiertos de las series viejas;
  - manda un solo aviso al paciente ("Desde el … cambian tus turnos. Tocá para ver tus fechas."), con la regla de cobertura de §7.6.
  
  El estado `cancelado_cambio_plan` ya existía en el CHECK, así que no hizo falta migración.
  
  Un cambio de plan nunca deja dos sesiones el mismo día. Si en `desde` hay un turno de la serie vieja que no se cancela (ya empezó, se realizó o el paciente faltó), la serie nueva arranca al día siguiente, y la propuesta no muestra esa fecha. Lo encontró qa-testing en el caso P5 de 080. Alternativa descartada: aceptar las dos sesiones y dejar que el profesional cancele una a mano.
- **`resolver_conflicto`:**
  - `descartar` deja un turno `cancelado_profesional` en el horario del patrón, para que el generador no lo reintente, y no avisa: el paciente nunca tuvo ese turno.
  - `mover` valida choques y bloqueos, guarda `movido_desde` con el horario del patrón y avisa.
- **`borrar_bloqueo`:** solo si el bloqueo todavía no empezó; si no, devuelve `bloqueo_empezado`.
  - Lo que ese bloqueo canceló sigue cancelado, porque el paciente ya recibió el aviso y revivirlo en silencio confunde.
  - El generador corre enseguida y crea lo que no tenía turno.
  - Alternativa descartada: revivir los turnos cancelados, porque obligaría a mandar un segundo aviso de cada uno.
- **`interno.texto_bloqueo_por_defecto`:** la plantilla del bloqueo pasó a una función, y el test de 120 caracteres la llama (BAJO de N-22). `crear_bloqueo` se redefine con `create or replace`.
- **Arreglos de la puerta de la 2b-2b** (0f22042, 9ec7af4):
  - **Borrar un bloqueo que ya avisó:** el generador crea turnos dentro del rango anterior. Cada paciente con turnos nuevos ahí recibe un solo aviso de cambio con la primera fecha nueva, más la cobertura, y lo ya cancelado sigue cancelado.
  - **Mover un conflicto pasado:** el aviso vence al empezar el turno nuevo, no en el horario viejo.
  - **`series_de_plan`:** valida los formatos antes de convertir y siempre responde `series_invalidas`. Las semanas válidas son 1 a 4, como el CHECK de `recurrencias`.
  - **Paridad:** con `p_recurrencia_id`, el mismo N y sin ancla, se conserva la paridad de la serie vieja (`interno.plan_con_paridad`). Las opciones se devuelven para toda serie "cada N semanas".
  - **Propuesta:** "ocupado" también contra ocurrencias sin turno de otras series. El aviso dice la fecha real de inicio (`nueva_desde`). No hay aviso si no cambia nada.
  - **Conteos:** `sentido`, bajas y liberados se cuentan desde `nueva_desde` y sin ocurrencias bloqueadas o en conflicto. `turnos_cancelados` de `borrar_bloqueo` cuenta solo los de ese bloqueo: `crear_bloqueo` guarda `bloqueo_id` en el evento.
  - **Concurrencia:** el lock advisory se toma antes de leer y cancelar. Test 090 con dblink contra el job.
  - **Turnos descartados (pedido de producto):** se distinguen por el evento `conflicto_descartado` de `turnos_eventos`, que es solo inserción. El portal y las métricas (2c) tienen que excluirlos con `not exists (select 1 from public.turnos_eventos e where e.turno_id = t.id and e.profesional_id = t.profesional_id and e.evento = 'conflicto_descartado')`.
- **Diferido:**
  - **Registro de quién borró un bloqueo que no creó turnos:** no hay tabla adecuada, porque `turnos_eventos` exige un turno; los turnos recreados sí llevan el evento `bloqueo_borrado`. Va a la Fase 7 (auditoría).
  - **Ocurrencias de un bloqueo borrado más allá del horizonte:** las crea el job después, sin aviso propio. El paciente ya recibió "Tocá para ver tus fechas"; se revisa en la Fase 6.
  - **Pantalla (2b-4):** la confirmación de borrar un bloqueo tiene que listar los turnos que no vuelven; el cambio de plan tiene que avisar cuántas fechas quedan para resolver en Alertas (producto-negocio).
  - **Tests de la 2b-3:** el alta de 005 y la aplicación de 006 usan fechas relativas a hoy. Con feriados automáticos, hay que fijar la referencia o descontarlos (qa-testing).
  - **Segunda ronda de la puerta (5/5 APROBADO, solo BAJO):**
    - El comentario de `cambio_plan.sql:224` dice que gana la serie "más antigua", pero el generador ordena por fecha, hora y `creada`. Si la serie nueva empieza más temprano ese día gana ella, y el conflicto le queda al otro paciente, registrado y con alerta. La propuesta ya lo marca como "ocupado" (arquitecto-supabase).
    - El aviso de `borrar_bloqueo` también llega a pacientes con ocurrencias más allá del horizonte que nunca recibieron el aviso del bloqueo. Es seguro y se acepta así (arquitecto-supabase).
    - `turnos_cancelados` devuelve 0 en bloqueos creados antes de la 100800, porque su evento no guarda `bloqueo_id`. Solo afecta el número que se devuelve, y en producción no hay bloqueos de la 2b-2 (revisor-codigo).
    - Tests (qa-testing):
      - el invariante de avisos de 080 no incluye los nombres de pila de los profesionales de prueba;
      - 090 no se corrió contra el código sin el lock al principio. NO VERIFICADO que detecte la regresión; se cubre por diseño con el assert "espera el lock advisory".
    - Con tutor, el aviso nuevo de `borrar_bloqueo` también lleva "Turno de {nombre}"; ya estaba diferido a la Fase 3 en N-22 (auditor-seguridad).
- **Pendiente para la 2b-3:**
  - el aviso de cambios cuando el resumen del día 25 ya salió;
  - el "hueco más cercano" busca hoy solo en el mismo día: el horario de atención se suma con los feriados.
- **Cómo se verifica:** `supabase/tests/006_cambio_plan_permisos.test.sql` y `supabase/tests/backtesting/080_cambio_plan.test.sql` (4→2, 2→4, 1→2 y cambio a mitad de mes con horario de verano en America/Santiago).

### N-22 · 2026-12-19 · Fase 2b-2: operaciones de agenda
- **Estructura:** cada operación tiene un núcleo en `interno`, que recibe la fecha de referencia (así lo usa el backtesting), y una RPC `security definer` en `public`. La RPC toma el profesional de la sesión, cuenta la llamada y llama al núcleo con `now()`. Un turno o paciente de otro consultorio da 42501, el mismo error que uno inexistente, para no revelar que existe.
- **Límite de llamadas** (`interno.cuotas_llamadas`):
  - `generar_turnos`: 30 por hora;
  - el resto de las operaciones de agenda: 600 por hora;
  - las llamadas que fallan no cuentan, y la vista previa de bloqueos no tiene límite.
- **Alta:** la primera sesión se agenda siempre en la fecha elegida. Si no encaja en el patrón, queda como extra y la serie arranca en la próxima ocurrencia (§3.2).
- **Baja (`dar_de_baja_paciente`):**
  - el paciente pasa a `activo = false`;
  - los turnos futuros quedan `cancelado_profesional`;
  - las series se cierran el día anterior a la baja y se resuelven sus conflictos abiertos;
  - se borran sus suscripciones a avisos;
  - no se avisa al paciente.
- **`pacientes.activo`:** `authenticated` ya no puede hacer UPDATE directo. Se reactiva con `reactivar_paciente`, que no recupera las series.
- **Choques:**
  - un choque devuelve `23P01 choque_horario` con el próximo hueco libre del mismo día;
  - otros rechazos: `en_bloqueo` y `fecha_pasada`;
  - sugerir huecos según el horario de atención queda para la 2b-3.
- **Cobertura (§7.6):** cada operación devuelve `avisos_activos`, `sin_avisos` o `ultimo_aviso_fallo`. En los dos últimos casos deja una alerta pendiente "Avisale por WhatsApp".
- **Mensaje del bloqueo:**
  - admite `{turno}`, `{proxima}`, `{desde}` y `{hasta}`;
  - rechaza palabras prohibidas para avisos (regla 12);
  - si el texto pasa de 120 caracteres, se rechaza con `mensaje_largo` (no se recorta: podría perderse la fecha de vuelta sin que el profesional lo vea). El texto por defecto usa fechas cortas y entra en 120 todo el año (test).
- **Avisos con tutor:** el título es "Turno de {nombre}".
- **Honorario desde una fecha:** se rechaza una fecha de inicio posterior al horizonte.
- **Mover:** `movido_desde` guarda siempre el horario original, aunque el turno se mueva varias veces.
- **Zona horaria:** un trigger la valida contra `pg_timezone_names` (pendiente de N-21).
- **Tamaño:** el PR tiene unas 2170 líneas sin los tipos, más que el tope de ~1500: 1275 de migraciones y 779 de tests. Se dejó afuera el cambio de plan (§3.7), que pasa a la 2b-2b. Partirlo más dejaría operaciones a medias.
- **Pendiente para la 2b-2b:**
  - cambio de plan;
  - funciones para resolver un conflicto a mano y para borrar un bloqueo.
- **Arreglos de la puerta de la 2b-2:**
  - `{proxima}` sale de `interno.proxima_sesion`, que mira también las series más allá del horizonte.
  - `cambiar_honorario` rechaza fechas pasadas, y se revocó el UPDATE directo de `pacientes.honorario`.
  - La vista previa de bloqueos tiene un grupo de cuota `lectura` de 1200 por hora.
  - La lista de palabras prohibidas se amplió, e incluye el nombre, el apellido, el consultorio y la especialidad del profesional, como palabras completas.
  - Una serie incompleta en el alta devuelve `series_invalidas`.
  - `crear_bloqueo` marca resueltos los conflictos que cubre.
  - La zona horaria se compara por nombre exacto con `pg_timezone_names`, así que `america/argentina/buenos_aires` se rechaza. La UI tiene que mandar siempre el nombre canónico (2b-4).
- **Diferido a fases posteriores** (puerta de la 2b-2):
  - **Fase 6:** la revalidación de §7.4 ("turno no cancelado ni movido → descartada") no puede valer para los avisos `cambio`, `cancelacion_profesional` y `bloqueo`, que justamente hablan de un turno movido o cancelado. La revalidación tiene que ser por tipo de aviso, con su test (arquitecto-supabase).
  - **Fase 6:** las llamadas que fallan no cuentan en la cuota, porque el error deshace la transacción. Riesgo aceptado: la tabla no crece (una fila por profesional y grupo) y cada llamada está acotada. Se cubre con un límite en el borde (auditor-seguridad).
  - **Fase del portal (3/2c):** la baja borra las suscripciones, pero no revoca `paciente_accesos` ni cancela avisos ya encolados. Las `portal_*` tienen que rechazar a los pacientes inactivos, o la baja tiene que revocar los accesos (auditor-seguridad).
  - **Segunda ronda de la puerta (todos APROBADO, solo BAJO):**
    - El filtro del nombre del profesional no ignora tildes ("Perez" pasa contra "Pérez") ni detecta "Lic" sin punto. Además, un apellido que es palabra común ("Paz", "Mayo", "Del") puede rechazar un mensaje propio legítimo. Es lo más seguro para los datos (rechaza, no filtra). En la 2b-4 la UI tiene que explicar `mensaje_no_permitido`; en la Fase 6, comparar con `unaccent` y `\mlic\M` (auditor-seguridad, revisor-codigo, arquitecto-supabase).
    - `mensaje_largo` solo se controla cuando hay pacientes afectados. Si en el futuro se reenvía el mensaje de un bloqueo, hay que validar el largo también ahí (arquitecto-supabase).
    - Tests (qa-testing, revisor-codigo):
      - el test de los 120 caracteres copia la plantilla en vez de llamarla;
      - falta el caso sin próxima sesión;
      - en la 2b-3, el alta de 005 tiene que fijar la referencia o descontar feriados;
      - hay tres líneas muertas en 005:173-175;
      - falta un caso de `proxima_sesion` en una zona con horario de verano, para el backtesting final.
      
      Van a la 2b-2b.
  - **Aviso de privacidad (Fase 3):** con tutor, el aviso "Turno de {nombre}" muestra el nombre del menor en la pantalla bloqueada (auditor-seguridad).

### N-21 · 2026-12-19 · Fase 2b-1: motor de generación
- **Núcleo y entrada:** el núcleo es `interno.generar_turnos_profesional(id, hasta, referencia)`, que solo ejecuta el dueño y recibe la fecha de referencia como parámetro (reloj simulado del backtesting). `public.generar_turnos(id, hasta)` es la única RPC de `public` que puede ejecutar `authenticated` (el catálogo lo fija con una lista cerrada). Usa `now()`, rechaza con 42501 si el consultorio no es el propio y nunca pasa del horizonte.
- **DST:**
  - una hora inexistente pasa a la primera hora válida posterior (02:30 → 03:00), con `ajustado_dst`;
  - una hora ambigua queda en la primera de las dos;
  - `fin = inicio + minutos` es tiempo absoluto: nunca se suman días a un `timestamptz`.
- **Qué no se genera:** ocurrencias que ya empezaron a la hora de referencia, ocurrencias dentro de un bloqueo, y sesiones movidas o canceladas (idempotencia por `(recurrencia_id, fecha_ocurrencia)`).
- **Conflictos:** lo que ya está en la agenda siempre gana. Entre ocurrencias nuevas, el orden es fecha, después `hora_local` (gana la más temprana del día) y después `creada`/`id` (a igual hora, la serie más antigua). Antes de cada insert se chequea el solape con `exists`; el handler de `exclusion_violation` sigue como red ante carreras. Una ocurrencia con conflicto abierto no se reintenta sola, para que no ocupe un horario que se libera sin que el profesional lo decida; la resolución llega en la 2b-2.
- **Job del horizonte** (cambio por revisor-codigo):
  - `pg_cron` (creado `with schema pg_catalog`) llama a las 06:15 UTC (03:15 en Argentina) al procedure `interno.generar_horizonte_todos`.
  - El procedure hace `commit` después de cada profesional. Si uno falla, deja su alerta y sigue con el siguiente; el lock de cada consultorio se libera antes de pasar al próximo (lo controla el test 040).
  - Como un procedure con `set search_path` no puede hacer `commit`, fija el `search_path` con `set_config` local en cada transacción.
  - El lock va por `interno.bloquear_profesional(uuid)`, que reutiliza la 2b-2.
  - El job `limpiar-historial-cron` borra los domingos las corridas de más de 30 días.
- **pg_cron y permisos** (auditor-seguridad):
  - el catálogo controla que `anon`, `authenticated`, `authenticator` y `service_role` no tengan USAGE ni CREATE en `cron` ni grants propios sobre sus tablas;
  - pg_cron le da SELECT a PUBLIC sobre `cron.job` y SELECT/DELETE sobre `job_run_details`. El grant es de `supabase_admin` y `postgres` no lo puede revocar. Sin USAGE del esquema esas tablas no se alcanzan, y además tienen RLS por usuario.
- [VERIFICAR] en la 2d: que `pg_cron` se pueda crear en `pg_catalog` en producción y que los dos jobs aparezcan.
- **Diferido a la 2b-2** (revisores):
  - al cerrar una serie (cambio de plan) o dar de baja un paciente, marcar resueltos los conflictos abiertos desde esa fecha, con test;
  - límite de llamadas a `generar_turnos`;
  - validar `profesionales.zona_horaria` contra `pg_timezone_names`: hoy solo se valida el largo, y un consultorio con zona inválida no genera turnos aunque el job sigue (arquitecto-supabase);
  - tests 040 y 060: confirman datos con dblink y los borran al empezar y al terminar; si fallan a mitad de camino, quedan filas de prueba en el stack local hasta la próxima corrida. Sumar `pacientes` y `auth.users` al control de limpieza del 060 (revisor-codigo y qa-testing);
  - la baja de paciente va por función: hoy un `update` directo de `activo` deja los turnos futuros ya generados (qa-testing);
  - la UI (2b-4/Fase 4) traduce a mensajes en español los errores que no son de exclusión.
- **Backtesting:** vive en `supabase/tests/backtesting/` (`supabase test db` toma la subcarpeta, probado). El piloto corre 365 días × 60 pacientes en unos 3 s. Se probaron dos errores a propósito (sin saltear bloqueos y "último del mes" mal calculado) y los tests fallaron, como debían.
- **Rollback:** `supabase/rollback/20261219100000_motor_agenda.sql`. `scripts/ci/replica-produccion.sh` lo corre antes del rollback de la 2a.
- **Pendiente:**
  - escala final 18 × 200 × 3 (etapa final);
  - el escenario "primera sesión en 5ª semana como extra", que depende del alta (2b-2).

### N-20 · 2026-12-19 · Fase 2b dividida en cuatro sub-PRs
- **Por qué:** §3 completo más el backtesting del piloto superan largamente las ~1500 líneas por PR (regla 3). Cada sub-PR es mergeable solo y no rompe nada, porque producción recién recibe las migraciones en la 2d.
- **2b-1 Motor de generación (§3.6):**
  - ocurrencias por patrón, `generar_turnos` con horizonte rodante, DST, exclusión → `conflictos_agenda`, salteo de bloqueos, idempotencia y duración en cascada;
  - backtesting del piloto para los patrones de §3.3 y §3.4 (12 meses × 60 pacientes).
- **2b-2 Operaciones:**
  - alta de paciente con series, extra, mover, cancelar con cobertura, bloqueos, realizado/ausente y honorario desde una fecha (§3.5, §3.9, §3.10, §3.14);
  - `proponer_cambio_plan`/`aplicar_cambio_plan` (§3.7), con sus escenarios de backtesting.
- **2b-3 Feriados y resumen (§3.8, §3.11, §3.12):** datos oficiales (con fuente verificada), preguntas y modo automático, `resumen_mes`, huecos según horario de atención, y el resto de los escenarios del backtesting.
- **2b-4 Frontend:** `src/services/panel.ts` y la vitrina leen el esquema nuevo (siguen de solo lectura; la escritura desde la UI es de la Fase 4).
- **§3.13 (migración de frecuencias viejas) no aplica:** con "Reconstruir" (N-11) y la decisión de Martín de que todos los datos actuales son de prueba, no se copian pacientes ni turnos viejos (N-19), así que no hay frecuencias que convertir. El escenario "migración de frecuencias viejas" de §8.3 queda fuera del backtesting por el mismo motivo. Si apareciera un profesional real antes de la 2d, se revisa.

### N-19 · 2026-12-18 · Fase 2a: esquema nuevo en modo expandir
- **Estrategia "Reconstruir" (N-11) sin borrar nada:** las tablas, vistas y funciones viejas pasan al esquema `legado` con `set schema` (no expuesto por la API, todo revocado). `pagos`, `codigos_referido` y `lista_espera` también quedan en `legado`. El borrado va en un PR de contracción posterior con `-- APROBADO-POR-MARTIN`. Hay rollback probado en `supabase/rollback/20261218100300_legado.sql` (réplica de producción → migraciones → rollback → migraciones, todo exit 0, datos viejos intactos).
- **Super Admin:** la fila de Martín se copia a la tabla nueva. Los profesionales y pacientes de prueba no se copian, porque son todos de prueba (decisión de Martín).
- **`suscripciones_push` (se aparta de §7.4):** `profesional_id` siempre NOT NULL, para la FK de tenant; el dueño es el paciente cuando `paciente_id` no es null. Reemplaza el `num_nonnulls = 1` literal y permite que la RLS por consultorio cubra la tabla entera.
- **Escritura de agenda:** `authenticated` solo lee series, turnos, bloqueos y conflictos. Crear, mover y cancelar va por funciones con bloqueo en la 2b, para que las reglas (anticipación, cobertura, choques) no dependan del cliente.
- **Fuera de la 2a:** `metricas_web` (etapa final) y `v_admin_dashboard` (pasa a funciones `admin_*` agregadas en la 2c).
- **Trigger de límite de plan:** rechaza primero, con 42501, las filas de otro consultorio. Si no, un trigger BEFORE (que corre antes del WITH CHECK de la RLS) le revelaba a A el `limite_plan` de B.
- **Panel del profesional:** `src/services/panel.ts` sigue leyendo las columnas viejas (`pacientes.frecuencia`, `turnos.fecha`...). Se adapta en la 2b, junto con la regla que pasa una serie (`recurrencias`) a "Sesiones por mes", porque la base va antes que el frontend y las migraciones llegan a producción recién en la 2d. Hoy no se rompe nada: producción no tiene variables de Supabase (N-10).
- **Fixtures:** `supabase/tests/fixtures` pasa a `supabase/fixtures`, porque `supabase test db` ejecutaba el fixture como si fuera un test.
- **CLI de Supabase:** `supabase@3.2.0` (MIT, publicado 2026-11-16) se fija como devDependency exacta (regla 11).
- **CI, job `base`:** `npm ci --ignore-scripts` y después `npm rebuild supabase` (solo ese paquete corre su postinstall, que baja el binario), `supabase start` sin los servicios que la 2a no usa, `db reset`, `npm run test:db` y tipos regenerados con `git diff --exit-code`.
- **Evidencia sin claves:** `supabase start` imprime las claves de demostración del stack local. gitleaks las marcó en `.verificacion/` (ignorado por git, pero escaneado por `gitleaks dir`). Desde ahora ese log guarda solo el código de salida.
- **Solo inserción y `on delete set null`** (auditor-seguridad, revisor-codigo y arquitecto-supabase): borrar un `paciente_accesos` con eventos fallaba con `solo_insercion`, porque el set null es un UPDATE en cascada (reproducido en local). `interno.rechazar_modificacion(col)` deja pasar solo el UPDATE que pone esa FK en null sin cambiar nada más. Se usa en `turnos_eventos.acceso_id` y `admin_log.admin_user_id`. Se mantiene la FK, en vez de guardar el uuid suelto, para que no queden referencias a accesos borrados. Limitación aceptada (BAJO, qa y arquitecto): el dueño de la tabla (`postgres`) o `service_role` puede poner esa FK en null a mano sin borrar nada. Ningún rol de la API tiene UPDATE, ese rol igual podría desactivar el trigger y el efecto es el mismo que borrar el acceso.
- **Puerta de la 2a, arreglos del arquitecto:**
  - índice único parcial en `conflictos_agenda` (un conflicto abierto por ocurrencia, para que el generador nocturno sea idempotente);
  - `pacientes_numero_seq` pasa a `legado` aunque no sea OWNED BY;
  - el rollback quita también del historial la versión del esquema `interno` (bug encontrado por `scripts/ci/replica-produccion.sh`);
  - el CI corre `supabase db lint --level warning --fail-on warning` y la réplica del fixture de producción → migraciones → rollback → migraciones.
- **Lint sobre la réplica sin `legado`:** las 4 funciones viejas fallan porque apuntan a tablas que ahora son las nuevas. No se pueden usar (esquema no expuesto, EXECUTE revocado) y se borran en la contracción.
- **Para más adelante (revisores):**
  - validar el host del `endpoint` de `suscripciones_push` contra la lista permitida (anti-SSRF, §7.4), en la 2c/Fase 6;
  - índice de la cola de avisos con `proximo_intento` cuando llegue el `skip locked`, en la Fase 6;
  - `localhost` en `supabase/config.toml` es solo del stack local: Auth de producción se configura con URLs exactas en la 2d/Fase 3;
  - `npm audit` muestra 4 moderate (umbral high en 0); se revisan al actualizar dependencias.
- **Revoke global de EXECUTE** (observación de qa): `alter default privileges ... revoke execute on functions from public` vale para las funciones creadas por `postgres`. Cada función nueva igual lleva su `revoke`/`grant` explícito y el test de catálogo lo controla.
- **NO VERIFICADO: introspección actualizada de producción.** `POST .../database/query/read-only` responde 401 "Invalid access token" (2026-12-18, varios intentos, `select 1`): el token de solo lectura del entorno venció o se revocó. Mientras tanto vale el fixture de la Fase 0 (2026-11-16). Antes de aplicar en producción (2d) hay que renovar el token o hacer M-04.

### N-18 · 2026-12-18 · Vitrina solo en previews: cómo se decide en el build
- Constante de build `__VITRINA__` (vite `define`), calculada por `scripts/vitrina.ts`: `VERCEL_ENV=production` → siempre false; `VERCEL_ENV=preview`, `TURNAPP_VITRINA=1` o `vite` en modo desarrollo → true; cualquier otro caso → false. Con false, Vite elimina el `import('../dev/Vitrina')` y el chunk no existe en `dist/` (comprobado: build normal sin ninguna coincidencia de "vitrina" en `dist/`; build con `TURNAPP_VITRINA=1` genera `assets/Vitrina-*.js`). El chunk queda fuera del precache (`globIgnores`).
- Fuente: https://vercel.com/docs/environment-variables/system-environment-variables (actualizada 2026-11-17, leída 2026-12-18): `VERCEL_ENV` está disponible en build y en ejecución, con valores production, preview y development.
- NO VERIFICADO: si la opción "Automatically expose System Environment Variables" viene activada por defecto en el proyecto de Vercel — la documentación no lo dice. Si estuviera apagada, la preview sale sin vitrina (falla del lado seguro, nunca en producción); se confirma mirando una preview de este PR.
- La vitrina usa un cliente simulado (`src/dev/clienteVitrina.ts`) con la misma forma que las consultas reales de los services y una sesión de profesional simulada: las pantallas son las mismas que en producción, solo cambian los datos. Los datos ficticios (`src/dev/datosVitrina.ts`) se calculan relativos a hoy para que "Hoy" y "Agenda" siempre tengan turnos.
- **Portal del paciente (§4.6), cambios a propósito respecto del prototipo:** gradiente del header #0e7490 → #155e75 (blanco sobre #0891b2 daba 3,68:1; peor caso ahora 4,60:1); el cuadrado de fecha muestra solo el número y al lado va el día completo (no se abrevian días para pacientes); leyenda a 16 px (regla del portal) en lugar de 14; turnos cancelados ("Cancelado") y pasados ("Ya pasó") sin botón; con menos horas que la anticipación no hay botón deshabilitado sino texto y "Escribirle por WhatsApp" con mensaje "Hola, te escribo por mi turno del {día} a las {hora}." (sin nada clínico; sin celular del profesional no hay link); "Letra más grande" pasa de 16 a 20 px y botones de 48 a 56 px, y no se recuerda entre visitas hasta la Fase 5. Lista/Calendario son botones con `aria-pressed`; el calendario es una tabla con el nombre completo del día. Avisos, privacidad, calendario externo y "Salir de este dispositivo" llegan en la Fase 5.
- **Regla:** `TURNAPP_VITRINA` nunca se carga en el proyecto de Vercel y el comando de build no usa `--mode development` (auditor-seguridad, BAJO): con esas dos condiciones, aunque Vercel no expusiera `VERCEL_ENV`, la vitrina no entra a producción. Igual, lo peor que mostraría son datos ficticios con un cliente simulado que no toca Supabase.
- **Texto de "menos de 24 horas" en el portal:** dice "Faltan menos de {N} horas para este turno, así que ya no se puede cancelar desde acá. Si no podés venir, escribile a tu profesional." Es más explícito que el de §4.8 porque dice qué hacer (producto-negocio, BAJO). Se alinea la especificación cuando se toque §4.8 en la Fase 5.
- **Puerta de revisión de la 1b-3c-2 (2fd1300):** revisor-codigo, auditor-seguridad, frontend-ux, especialista-pwa-push, qa-testing y producto-negocio, los seis APROBADO. Se aplicó lo siguiente: el banner pasó a `<aside aria-label="Vista previa">` (axe `region`); se quitó el foco propio de 2 px del índice para usar el global de 3 px; se agregó un comentario que justifica el doble cast del cliente simulado; un test e2e ahora falla si el chunk `Vitrina-*` entra al precache, y `pwa.spec` incluye `Vitrina` entre los diferidos. Producto-negocio anotó 5 ítems en BACKLOG ("Revisión fin de Fase 1b"; feriados nacionales con prioridad media, porque la vitrina mostró un turno el 25 de diciembre). Quedan aceptados: el `animationDelay` dinámico de la tarjeta del portal, que `eq()` del cliente simulado no filtre (hay un solo profesional ficticio) y que la vitrina sin conexión caiga en ErrorRuta.
- **Filtro de pacientes por día (pedido de Martín al revisar la vitrina, 2026-12-18):** desplegable "Todos los días" / Lunes … Domingo en la pestaña Pacientes, combinable con búsqueda, sesiones por mes y orden. Si la lista queda vacía dice "Ningún paciente coincide con los filtros". Se agregó en este mismo PR porque todavía no estaba mergeado. revisor-codigo APROBADO (con evidencia en 6068cc6).
- **Navegación de la vitrina (qa-testing, MEDIO):** PanelProfesional y PanelAdmin aceptan una ruta `base` opcional (por defecto la real); la vitrina pasa `/vitrina/panel` y `/vitrina/admin` para que las pestañas y "Configuración" no la saquen al panel real. Hay tests unitarios y e2e que lo controlan.
- **Comprobante de pago del paciente (pedido de Martín):** queda en BACKLOG para después del piloto. Martín pidió que primero todo funcione y después se sumen funciones y cambios estéticos.
- Aceptado (qa, BAJO): en las últimas 5 horas del último día del mes, el turno "pronto" de la vitrina cae en el mes siguiente y la vista inicial del portal no muestra el caso WhatsApp. Solo afecta a la vitrina; el e2e usa reloj fijo.
- **Capturas del manifest:** 2 `narrow` 720x1280 (portal y Hoy) y 1 `wide` 1280x720 (Agenda), PNG de 16 a 51 KB en `public/capturas/`, fuera del precache, con datos de la vitrina. Fuentes leídas 2026-12-18: https://developer.mozilla.org/en-US/docs/Web/Progressive_web_apps/Manifest/Reference/screenshots y https://web.dev/articles/web-apps/richer-install-ui (lados de 320 a 3840 px, el mayor ≤ 2,3 veces el menor, misma proporción por `form_factor`, PNG o JPEG, hasta 8). NO VERIFICADO: versiones mínimas de Chrome (developer.chrome.com no está permitido en la red de la sesión) y que la UI enriquecida aparezca en un Android real (matriz M-11). Las capturas se regeneran a mano con Playwright sobre la vitrina; si cambian mucho las pantallas, se rehacen.

### N-17 · 2026-12-17 · Fase 1b-3c partida en dos: admin y CSP primero, vitrina y portal después
- **Partición:** la 1b-3c (N-15) se divide para que cada PR quede cerca de ~1500 líneas.
  - **1b-3c-1:** admin propio, CSP estricta, `inert` y `motivo`.
  - **1b-3c-2:** vitrina `/vitrina/*` solo en previews, pantallas del portal con datos de la vitrina, `screenshots` del manifest.
  - `/p` sigue mostrando "Este link ya no funciona" hasta la Fase 5. Las funciones `portal_*` y los accesos con token llegan con la Fase 2, y sin acceso válido no se muestra nada (§4.9).
- **Admin:** `src/features/admin` con pestañas por ruta: `/admin/profesionales` (entrada), `/admin/dashboard` y `/admin/plataforma`. Una ruta desconocida lleva a Profesionales.
  - Las tres pestañas muestran estados vacíos que explican qué va a aparecer. No hay datos de ejemplo (regla 10) ni botones deshabilitados.
  - "Crear profesional" llega con la Fase 3 y Dashboard y Plataforma con la v1.1 (§2.5).
  - Se borra `src/legado` completo, junto con su excepción en ESLint y en Prettier.
- **CSP:** `style-src 'self'` sin `'unsafe-inline'`.
  - Sin el monolito no quedan `<style>` ni atributos `style` en el HTML.
  - Los valores dinámicos de React (`style={vars}` en Badge, StatCard, FilaTurno y TarjetaPaciente) se aplican por CSSOM, que la CSP no regula.
  - e2e 138/140 con la CSP nueva. Las 2 fallas esperan el nombre del chunk viejo (`PanelLegado-*`) y las actualiza qa-testing.
- **Precache:** con el admin extraído, Rollup arma un chunk `ui-*` con lo que comparten solo el panel y el admin (pestañas, modal). Queda fuera del precache como ellos: 11 entradas, 534 KiB. El `users-*` que anotó especialista-pwa-push (BAJO de la 1b-3b) ya no existe.
- **`inert`:** cada Modal vuelve inerte a todo hijo de `body` que no sea su propio fondo.
  - Un conteo por elemento permite modales apilados y cierres en cualquier orden.
  - El efecto va antes del foco atrapado: al abrir, el foco previo se lee en el mismo ciclo; al cerrar, se quita `inert` antes de devolver el foco. Probado en Chromium: el `activeElement` no cambia en el mismo ciclo en que se pone `inert`.
- **`motivo` en Btn:** con `disabled` y `motivo`, el texto se muestra debajo del botón (16 px en el portal) y se asocia con `aria-describedby`. En desarrollo y en Vitest, un Btn del portal deshabilitado sin `motivo` escribe un error en la consola. Los e2e corren contra el build de producción, así que ahí no hay red de seguridad: la cubren los unit.
- **Dependencia nueva `@axe-core/playwright` 4.14.1 (devDependency, fija):** para el control de axe sin serious/critical de §8.2. Verificado con `npm view` el 2026-12-18: es la `latest`, licencia MPL-2.0 y su única dependencia es `axe-core ~4.14.1`. `npm audit --audit-level=high` sigue en 0. No entra al bundle.
- **Revisión de qa-testing en la 1b-3c-1, corregido (5f24089):**
  - MEDIO: dos modales montados en el mismo commit quedaban inertes los dos. Ahora el fondo lleva `data-modal-fondo` y un Modal no toca el fondo de uno montado después.
  - BAJO: al cerrar, el Modal le quitaba `inert` a un elemento que ya era inerte por otra razón.
- **Pendientes de qa-testing (BAJO):** el diálogo de Hoy tiene dos botones "Cerrar" (la X y el del pie), que se revisan con frontend-ux; "Salir" del admin sin e2e hasta tener sesión real (Fase 2); `/ingresar` usa 143,36 de 150 kB.
- **Puerta de revisión de la 1b-3c-1:** revisor-codigo, qa-testing, auditor-seguridad, frontend-ux y especialista-pwa-push, todos APROBADO.
  - Corregido:
    - `motivo` va en un contenedor en columna, así sigue debajo del botón dentro de una fila flex (frontend-ux y revisor-codigo, MEDIO). Usa `--text-3`, así que es solo para fondo claro.
    - JSDoc de Btn alineado con lo que hace.
    - El Modal respeta `data-sin-inerte`, para que las regiones de anuncio montadas por portal fuera de `#root` sigan vivas con un diálogo abierto (revisor-codigo, MEDIO).
    - Título del estado vacío del admin como `h2`.
    - Íconos de las pestañas del admin como en el prototipo: Dashboard `Home`, Plataforma `Settings`.
    - Comentario huérfano en `.prettierignore`.
  - Cambio a propósito respecto del prototipo: la pestaña admin activa usa `--on-dark-text` porque la inactiva pasó a `--admin-tab-inactive` (#a78bfa, que en el prototipo era el color de la activa). El orden de las pestañas sigue §4.7.
  - Aceptado: el diálogo de Hoy conserva dos botones "Cerrar" (la X y el del pie, como en el prototipo). Tienen el mismo nombre y la misma función, así que cumplen 2.4.4 y 3.2.4 (frontend-ux).
  - Pendiente con disparador (especialista-pwa-push, MEDIO): `globIgnores` es una lista negra con nombres que elige Rolldown. `ui-*` sale del barrel `src/components/ui/index.ts` y no es estable. **Antes de cargar `/p` o `/inicio` con `React.lazy`** (Fase 5 o presupuesto de tamaño), el precache tiene que pasar a una lista blanca derivada del grafo real (`build.manifest`) o a nombres fijados con un prefijo inequívoco (`diferido-*`). Se suma un e2e que borre la caché de runtime antes de cortar la red.
  - Pendiente (frontend-ux y revisor-codigo, BAJO): Toast y PushPill se montan por portal con `data-sin-inerte` cuando tengan uso real (Fases 4 y 6). Mientras haya un Modal abierto, el banner "Hay una versión nueva" (dentro de `#root`) no se anuncia hasta cerrarlo.

### N-16 · 2026-12-17 · Fase 1b-3b: panel del profesional de solo lectura
- **Alcance:** el panel pasa a `src/features/profesional` (Hoy, Agenda, Pacientes, Alertas y Configuración) con pestañas por ruta (`/panel/:tab`; Configuración desde la cabecera, sin pestaña, como pide §4.5). En esta sub-fase el panel **solo lee**: las acciones del prototipo (cancelar, bloquear, recordatorios, "Push", alta y edición) solo cambiaban el estado en memoria o simulaban avisos, así que se sacan en vez de migrarlas. Llegan con datos reales en la Fase 4 (agenda y alta) y la 6 (avisos). Alertas y Configuración muestran estados vacíos en lugar de datos de ejemplo (regla 10).
- **Acceso a datos:** `src/services/panel.ts` con las columnas reales de la introspección de Fase 0 (`pacientes.hora_turno`, `nombre_tutor`; `turnos.fecha` + `hora_inicio`), no las del monolito (que pedía columnas inexistentes, DIAGNOSTICO §5). Se piden solo las columnas que se muestran: nada de `notas_internas`, `nota_sesion`, tokens ni suscripciones (minimización, regla 12). Los errores se muestran con un texto fijo sin detalle técnico (resuelve el pendiente `notify(error.message)` de N-15 para el panel). La Fase 2 reconstruye el esquema y cambia solo este archivo.
- **Frecuencia → "Sesiones por mes":** `src/lib/planes.ts` muestra la frecuencia vieja con la equivalencia de D-03 (semanal "4 por mes", quincenal "2 por mes", mensual "1 por mes", bimestral y trimestral "Cada 8/12 semanas") y los tokens `--plan-*`.
- **Fechas:** `src/lib/fechas.ts` trabaja con fechas de calendario 'AAAA-MM-DD' y calcula "hoy" y la hora del saludo en `America/Argentina/Buenos_Aires`, así un dispositivo con otro huso no corre el día.
- **Cliente en el contexto de sesión:** `useSesion().cliente` expone el cliente que ya cargó `SesionProvider` (opcional en el tipo para no tocar los dobles de los tests).
- **Íconos de plan:** el reloj y el ícono de paciente usan el tono `-text` del plan (`textoDeBadge`) por `stroke`, no el color brillante, para pasar holgado 3:1 sobre el fondo teñido.
- **Monolito:** `src/legado/PanelLegado.jsx` queda solo con el admin (148 líneas); el portal de vista previa del prototipo se borra y vuelve con el portal real en la 1b-3c.
- **Tamaño del PR por encima de ~1500 líneas (excepción):** la 1b-3b cambia unas 5000 líneas, que se reparten así: 2382 de tests y fixtures, 887 borradas del monolito, 36 de docs y unas 1680 de código y estilos del panel. Partirla dejaba un panel sin tests o un monolito duplicado entre dos PRs. Se revisa como un solo PR y los revisores reciben el desglose.
- **Pendientes que dejó qa-testing (BAJO):**
  - Al volver de Alertas se vuelven a pedir los datos del mes. Un test fija este comportamiento; se revisa cuando Alertas tenga datos reales (Fase 4).
  - El buscador también encuentra por nombre aunque la etiqueta dice "por apellido", que es el texto de §4.5. Se deja así porque ayuda.
  - En Chromium, el nombre accesible del StatCard tiene un espacio antes de los dos puntos.
- **Revisión de la 1b-3b, corregido:**
  - revisor-codigo (CRÍTICO): faltaban íconos en el admin del monolito. Se agregaron en 4d4438a, más un test de render del admin y `no-undef` para src/legado en ESLint (9907559).
  - frontend-ux (4 ALTO y 4 MEDIO/BAJO), corregidos en 5d9b9a5 y 5e2e67b:
    - nombre accesible de la tira de días (WCAG 2.5.3);
    - foco visible del día elegido;
    - días de 44 px o más, con la semana como texto;
    - reflow al 200 % en filas, badges y pestañas;
    - cabecera en una fila;
    - estado "Estás sin conexión" con reintento al volver la red;
    - título en carga y en error;
    - pestañas dentro de `<nav>`;
    - anuncios de semana y día.
- **Pendientes de la revisión de la 1b-3b:**
  - Fase 4: skeleton de carga.
  - Fase 2:
    - Sin red, supabase-js (postgrest-js) hace 3 reintentos y el panel tarda unos 7 s en mostrar "Estás sin conexión". Se revisa junto con la configuración del cliente; un e2e fija hoy 4 pedidos cortados.
    - La RLS actual (`pac_all`, `turno_all` y `prof_update`, todas `ALL` sin `with_check` propio) no alcanza para un piloto con datos reales (auditor-seguridad, MEDIO). Hasta que se reconstruya, ningún paciente real.
    - `nombre_tutor` se baja solo para calcular `conTutor`: pasará a un booleano desde una vista o una RPC.
  - 1b-3c: el `<style>` en línea y los datos ficticios del admin legado.
  - especialista-pwa-push (MEDIO):
    - Antes de pasar a Cloudflare (Fase 1c), el CacheFirst de `/assets/` no tiene que guardar respuestas `text/html`: con `not_found_handling: "single-page-application"` un chunk inexistente devolvería `index.html` con 200. En Vercel no pasa.
    - Sin red, `useCarga` puede pasar directo a "Estás sin conexión" sin pedir nada (hoy tarda unos 7 s por los reintentos). Se hace con la próxima vuelta del panel y se ajusta el e2e que fija 4 pedidos cortados.
  - especialista-pwa-push (BAJO):
    - e2e de panel sin red con el service worker activo;
    - "Volver a intentar" de ErrorRuta sin red lleva a /inicio;
    - el panel abre sin red solo si se visitó con red en esta versión del service worker;
    - el chunk compartido `users-*.js` sigue en el precache.


### N-15 · 2026-12-17 · Fase 1b-3: partida en tres sub-PRs y router
- **Partición (regla 3, PR < ~1500 líneas):** el monolito tiene 1200 líneas y cada pantalla pasa a TypeScript con CSS Modules, así que un solo PR superaría el límite de nuevo. Se divide en:
  - **1b-3a — Router y entrada:** React Router con las rutas de §7.1, cliente Supabase en `src/lib/supabase.ts` con error claro si faltan variables, `/inicio` despachador, Landing y Login extraídos con los textos de §4.3 y §4.4, `/legal/*` provisorias, banner "Hay una versión nueva", título neutro. Panel, portal y admin quedan montados en sus rutas con el código actual mientras se extraen.
  - **1b-3b — Panel profesional:** tabs Hoy, Agenda, Pacientes, Alertas y Configuración con `ApptRow` y estados vacíos; acceso a datos en `src/services/` para que la Fase 2 cambie solo esa capa.
  - **1b-3c — Portal, admin y vitrina:** `/p`, `/admin/*`, vitrina `/vitrina/*` solo en previews, quitar `style-src 'unsafe-inline'`, `screenshots` del manifest, `inert` y `motivo` en Btn, captura con zoom al 200 %.
- **Hallazgos de qa-testing en la 1b-3a, corregidos:** anillo de foco blanco (`--focus-on-color`) en las pantallas oscuras porque `--focus-color` da 2,90:1 sobre la tarjeta translúcida; borde de los campos del login con `--dark-input-border #64748b` (3,26:1 como mínimo; `--dark-border` del prototipo da 1,2:1); la región de error del login sigue en el árbol de accesibilidad cuando está vacía; banner de actualización sin opacidad y con borde blanco; una cuenta sin acceso sale de "cargando" aunque no llegue SIGNED_OUT; `salir` invalida el rol en vuelo antes de cerrar la sesión. **Pendiente para la 1b-3b (especialista-pwa-push):** el precache incluye el chunk del monolito (`PanelLegado-*.js`), que también baja un paciente; se ajusta cuando exista el chunk del portal.
- **Presupuesto de tamaño por ruta (§8.1):** antes, el build sin variables plegaba `createClient` y lo sacaba del bundle, así que los 64 kB medidos no eran lo que baja producción con variables. Ahora el cliente se carga con import dinámico desde `SesionProvider` (chunk `supabase-*.js`) y `.size-limit.json` mide la entrada sin Supabase (≤ 120 kB), `/ingresar` (≤ 150 kB) y todo (≤ 200 kB, `/panel/hoy`). **Pendiente para la Fase 5 (hallazgo de qa-testing):** `SesionProvider` envuelve todas las rutas, así que `/p` hoy baja también el cliente (142,6 kB, más que los 120 kB de `/p`). El portal no usa la autenticación de Supabase (usa su propio token, §6.2), así que en la Fase 5 `/p` queda fuera de `SesionProvider` y llama a `portal_ver` sin supabase-js completo; ahí se agrega el test e2e que mide lo que baja cada ruta.
- **Correcciones de la puerta de revisión de la 1b-3a:**
  - Sesión (revisor-codigo, ALTO): los eventos del mismo usuario con rol ya resuelto (`TOKEN_REFRESHED`, `SIGNED_IN` al volver a la pestaña, `USER_UPDATED`) no vuelven a "cargando", así el panel no se desmonta ni pierde lo que se estaba escribiendo.
  - Cliente (auditor-seguridad): `flowType: 'pkce'` y `detectSessionInUrl: false`; un link con `#access_token` de otra cuenta ya no abre sesión. El canje en `/auth/callback` llega en la Fase 3.
  - Landing (frontend-ux, ALTO): sin scroll horizontal con zoom al 200 % en 360 px (nav que se acomoda en dos líneas, título que corta palabras largas y `@media (max-width: 15rem)`).
  - Login: validación propia en español (`noValidate`), error asociado a los campos (`aria-describedby`, `aria-invalid`), mensaje si no se pudo verificar la cuenta, "Un momento..." mientras carga la sesión.
  - `/inicio` y las rutas protegidas muestran "No pudimos abrir tu cuenta" cuando hay sesión pero falla el rol. Pantalla de error propia del router (`errorElement`) en español y sin detalles; si falla un chunk viejo después de un deploy, recarga una sola vez.
  - Banner: si `actualizar()` falla vuelve a habilitar el botón; si el SW nuevo no toma el control, recarga a los 5 s. Rutas con `RUTAS.*`; token `--on-dark-primary-text`.
- **Pendientes anotados por la revisión de la 1b-3a:**
  - 1b-3b: precache solo del shell y de los chunks de `/p` e `/inicio` (sacar `PanelLegado-*.js`; `supabase-*.js` se precachea mientras `/inicio` dependa de `SesionProvider`); `useEffect` de carga del monolito (error `set-state-in-effect`) se resuelve al extraer el panel.
  - 1b-3c: datos ficticios del admin fuera del chunk de producción (regla 10); `og:image` de 1200×630 con URL absoluta cuando haya origen definitivo (Fase 1c).
  - Antes de cargar las variables de Supabase en Vercel: reemplazar `notify(error.message)` del monolito (N-10).
  - Fase 2: e2e de los tres casos de `/inicio` con stack local y sesión; `version_minima` desde `ping()` ("Actualizando TURNAPP…").
  - Fase 3: `mi_rol()` con estado "suspendido" (hoy un profesional suspendido entra al panel; la autorización real es RLS).
  - Fase 5: token de paciente en `/inicio`, "Vincular esta app", aplicar la versión nueva en el portal tras 30 minutos en segundo plano; revisar `categories: ["medical"]` del manifest.
- **React Router 7.18.7** (regla de 2 semanas, npm, consultado 2026-12-17): la 8.5.3 es del 2026-11-24 pero pide React ≥ 19.2.7 y el proyecto está en React 18.3.1. Subir React queda para otra fase con su propia verificación. Licencia MIT, Node ≥ 20.

### N-14 · 2026-12-16 · Fase 1b-2: base visual
- **Versiones (regla de 2 semanas, npm, consultado 2026-12-16):** @fontsource-variable/dm-sans 5.3.0 (5.3.1 es del 2026-12-06, muy nueva), vite-plugin-pwa 2.0.0, workbox-* 7.4.1, @testing-library/react 16.3.3, @testing-library/dom 10.4.2, @testing-library/user-event 14.6.14, jsdom 31.0.1. jsdom 31 pide Node ≥ 22.22.2: `engines` sube a `>=22.22.2 <23` (CI usa el último 22 por `.nvmrc`). `npm audit` queda con 4 moderadas en `glob`/`minimatch` que trae workbox-build (solo build); `--audit-level=high` pasa.
- **Fuente propia:** se importa `wght.css` del paquete (latin y latin-ext con `unicode-range`: el navegador baja solo latin para texto en español). La CSP ya no permite Google Fonts; `style-src 'unsafe-inline'` sigue hasta la 1b-3 por los estilos en línea del monolito.
- **Tokens:** `src/styles/tokens.css` con los valores de §4.1. frontend-ux agregó `--danger-text-on-bg #b91c1c` porque `#dc2626` sobre `#fef2f2` da 4,41:1 (no llega a AA); se usa en el texto del botón `danger`.
- **Componentes base (frontend-ux), cambios a propósito respecto del prototipo:** tabs inactivas claras con `--text-3` (antes `#94a3b8`, 2,56:1) y texto 12px; activa admin en `--on-dark-text` porque la inactiva ahora es `--admin-tab-inactive` (§4.1); contador de alertas 12px con texto oculto "N sin leer"; "TURNAPP" del aviso en primer plano con `--on-dark-text-2`; Badge con `textColor` para usar los tokens `-text`; Modal con botón "Cerrar", título obligatorio (`aria-labelledby`) y `closeOnOverlay`; Btn respeta `style` (bug §4.9). Toast y PushPill mantienen la región `role="status"` siempre montada.
- **Service worker y manifest (especialista-pwa-push):** `injectManifest` con `src/sw/sw.ts`; las navegaciones de la app reciben el `index.html` precacheado (shell y chunks siempre de la misma versión; actualización por aviso con `registerType: 'prompt'`), sin shell ni red muestra `/offline.html` (sin scripts, CSS externo). Sin `clientsClaim`: el modo sin conexión funciona desde la segunda visita. El manifest no se precachea (vite-plugin-pwa 2.0.0 lo agrega igual; `sinManifest()` lo filtra en el SW) y los íconos tampoco. Ninguna ruta acepta Supabase ni otros orígenes. Gradiente del logo `#0891b2 → #0e7490`, el del prototipo. `description` del manifest neutra ("Tus turnos y avisos, en un solo lugar."), porque se ve en el teléfono del paciente.
- **Riesgo aceptado hasta la 1b-3:** sin el banner "Hay una versión nueva", una versión nueva queda en espera hasta que se cierren todas las pestañas de TURNAPP (comportamiento estándar de un service worker). Hoy solo hay usuarios de prueba; el banner llega en la 1b-3 conectado a `src/sw/registrar.ts`.
- **Pendientes de PWA para la 1b-3:** `/inicio` (hoy `start_url` abre el shell y se ve la landing), `screenshots` del manifest con la vitrina, banner de actualización, precache por ruta cuando haya chunks. El build muestra un aviso `inlineDynamicImports option is deprecated` del plugin con Vite 8 que no falla.
- **Dependencias de runtime fijadas:** §7.1 permite `^` en runtime con lockfile, pero qa-testing pidió versión exacta (regla 11) y no cuesta nada: la fuente y workbox-* quedan exactas (5.3.0 y 7.4.1). Dependabot propone las subas.
- **Color del body:** texto por defecto `--on-dark-text`, porque el fondo del body es el oscuro (antes `--ink` sobre `--dark-bg-1`, 1,1:1).
- **Correcciones de la puerta de revisión (frontend-ux, revisor-codigo, auditor-seguridad):** colores por plan de §3.3 como tokens `--plan-*` con su `-text` medido sobre el fondo del badge (9 % sobre `--bg`): `--plan-1-text #a04a06` y `--warning-text-on-bg #a04a06` porque `#b45309` da 4,37:1 ahí; `--plan-sin-text #5b6a80`. Badge sin `textColor` usa el `-text` de su color (`badgeColores.ts`). Variante `portal` (16px, objetivos 48px) en Btn, Toast y PushPill. Foco: `outline` con `--focus-color`; clase global `superficie-color` y `--focus-on-color #ffffff` para fondos de color. StatCard con separador accesible ("Turnos hoy: 3") y `abreDialogo`. Modal con contador de modales abiertos para el scroll del body. Toast de error con `role="alert"`. `enfocables()` descarta ocultos. `registrar.ts` expone `errorRegistro`. Texto de la página sin conexión: "Puede que no haya internet." (no afirma la causa).
- **Excepción de tamaño del PR de la 1b-2:** unas 1900 líneas sin tests ni lockfile, más que el ~1500 de la regla 3. Partirlo exigiría revertir y re-aplicar commits en la única rama que la sesión puede pushear (`claude/stoic-ride-yk4por`), con más riesgo que beneficio. Se acepta como excepción; el cuerpo del PR describe los cambios por tema (estilos, componentes, prototipo, PWA, tests) para que se revise por partes.
- **Procedimiento de emergencia para forzar una versión nueva sin el banner** (especialista-pwa-push): (1) en `src/sw/sw.ts`, `install` → `self.skipWaiting()` y `activate` → `clients.claim()` junto con el borrado de la caché de assets; PR, CI verde y merge. (2) Como `/sw.js` va con `no-cache` y el rewrite no lo toca, los navegadores bajan el SW nuevo en la próxima navegación, al volver a visible o cada 60 minutos. (3) El SW nuevo toma el control; las pestañas abiertas cambian de versión al navegar o reabrir (recargar a la fuerza con `client.navigate` está [VERIFICAR] en iOS). (4) Si el SW mismo está roto: publicar uno autodestructivo (`selfDestroying: true` de vite-plugin-pwa) y en la versión siguiente volver al normal. (5) Después, sacar `skipWaiting`/`claim` y volver al flujo con banner. NO VERIFICADO: que el chequeo de `sw.js` ignore la caché HTTP con el `updateViaCache` por defecto.
- **Condición antes de cualquier paciente real:** el banner "Hay una versión nueva" (1b-3) tiene que estar en producción.
- **Pendientes para la 1b-3 que dejó la revisión:** `inert` en la raíz mientras hay un Modal; prop `motivo` en Btn deshabilitado (el portal nunca muestra un botón deshabilitado sin explicación); captura a zoom 200 % en 360 px; título neutro ("TURNAPP") en `/p` e `/inicio`; revisar `categories: ['medical']` y los atajos del manifest cuando el paciente tenga su entrada propia; StatCard verificada con axe en navegador.
- **Prototipo y capturas:** `npm run prototipo` (vite.prototipo.config.ts, sin build) sirve `docs/prototipo/`. La fuente del prototipo sale del paquete local, así las capturas no dependen de Google. `scripts/capturas-prototipo.ts` fija la fecha en 2026-12-15 10:30 (Buenos Aires) y saca 25 pantallas, modales y estados (incluidos "Verificando...", cancelaciones, alerta expandida, toast con aviso, calendario y editar teléfono) en 360 y 1280 px a `docs/prototipo/capturas/` (JPEG 80).

### N-13 · 2026-12-16 · Fase 1b-1: tooling, CI y headers
- **Versiones:** la última publicada hace al menos 2 semanas (fecha del tag o de npm). Actions fijadas por SHA de commit: checkout v7.0.1 (3d3c42e, 2026-07-17), setup-node v7.2.0 (8fccf15, 2026-12-01), cache v6.1.0 (55cc834, 2026-06-23). Gitleaks por imagen `v8.30.1` con digest (tag del 2026-03-12). Fuente: `git ls-remote` + fecha del commit del tag en github.com, consultado 2026-12-16.
- **Monolito fuera del lint y de Prettier:** `src/App.jsx` tiene 17 errores de ESLint (reglas de react-hooks v7: `Date.now` en render, funciones usadas antes de declararse; props sin usar). Corregirlos ahí es reescribir el monolito; se va extrayendo en la Fase 1b-3 y cada pieza extraída entra al lint estricto. Tampoco se reformatea (diff enorme sin valor). `allowJs: false`: TypeScript solo revisa los `.ts`/`.tsx`.
- **`restrict-template-expressions` con `allowNumber`:** interpolar números en textos es seguro; es configuración de la regla, no un desactivado.
- **CSP provisoria:** `style-src 'self' 'unsafe-inline' https://fonts.googleapis.com` y `font-src 'self' https://fonts.gstatic.com`, porque el monolito usa estilos en línea, un `<style>` y DM Sans de Google. Se quitan en la 1b-2 (fuente autoalojada) y la 1b-3 (CSS Modules). `script-src 'self'` sin excepciones desde ya. Sin `upgrade-insecure-requests` (rompe `vite preview` en http://localhost; HSTS ya cubre producción).
- **Fuente única de headers:** `public/_headers` (formato Cloudflare). `vite preview` lee la regla `/*` (así el e2e ve la CSP real) y un test unitario compara `vercel.json` con `_headers`. `dist/_headers` queda publicado en Vercel como archivo estático: no tiene nada sensible.
- **Fallback SPA:** Vercel reescribe a `/index.html` todo salvo `/assets/`, `/icons/`, `/sw.js`, `/manifest.webmanifest`, `/manifest.json` y `/favicon.svg`. En Cloudflare, `not_found_handling: single-page-application` sirve el index en navegaciones; que los assets inexistentes den 404 queda `[VERIFICAR]` en la Fase 1c (puede requerir `run_worker_first`).
- **Gitleaks en CI por rango:** el historial viejo tiene 3 hallazgos ya rotados (N-08, N-09), así que se escanean los commits nuevos del PR o push más todos los archivos del árbol actual (`gitleaks dir`). El escaneo de todo el historial se corre a mano en cada fase y debe seguir dando exactamente esos 3.
- **Presupuesto de tamaño:** 150 kB gzip para JS+CSS inicial (el límite de `/ingresar` de §8.1) mientras haya un solo bundle; con el router de la 1b-3 se separa por ruta.
- **`npm ci --ignore-scripts` en CI:** ninguna dependencia necesita scripts de instalación (Vite 8 usa binarios opcionales; los navegadores se instalan aparte).
- **Ajustes de la puerta de revisión (1b-1):** control de secretos de Supabase sin distinguir mayúsculas, con `secrets['...']`, `toJSON(secrets)`, `secrets: inherit` y `.github/actions/`, y sin `|| true`; en la rama principal no se cancelan runs; Dependabot con `cooldown` de 14 días (docs.github.com, "Dependabot options reference", consultado 2026-12-16); HSTS de 2 años como el que ya mandaba Vercel (sin `preload` hasta el dominio propio); tsconfig separado para navegador (`src/`) y Node (configs, scripts, e2e); error ante una cabecera repetida en `_headers`. La imagen de gitleaks no la actualiza Dependabot: se revisa a mano al empezar cada fase.
- **Pendientes para la Fase 2 (arquitecto-supabase):** (1) cuando el e2e use el stack local, `vite.config.ts` agrega a `connect-src` solo en preview el origen http/ws de `VITE_SUPABASE_URL` si es localhost o 127.0.0.1, con un test de que la CSP publicada nunca contiene localhost; (2) el CLI `supabase` por npm descarga su binario en `postinstall` [VERIFICAR]: con `--ignore-scripts` hace falta `npm rebuild supabase` o `supabase/setup-cli` fijado por SHA; (3) la base va en un job `base` aparte, con caché de imágenes.
- **Google Fonts es provisorio:** cada visitante le manda su IP a Google hasta la 1b-2 (fuente autoalojada). Tiene que estar resuelto antes de que entre cualquier paciente real.

### N-12 · 2026-12-16 · Dominio postergado: la Fase 1c se hace más adelante
Textual de Martín (chat): "sigamos sin el dominio por el momento, luego migramos todo".
- Se sigue con la Fase 1b sobre el origen actual (turnapp-4typ.vercel.app). M-06 (compra de miturnapp.com.ar) queda en pausa, no cancelado.
- Límite: el origen definitivo tiene que estar listo antes de la Fase 5 (instalación de la PWA y avisos) y antes de que cualquier paciente real instale la app, porque cambiar el origen después rompe instalaciones y suscripciones (§5.1). Se lo recuerdo a Martín al cerrar la Fase 4.
- Los headers de seguridad se escriben para los dos destinos (vercel.json y public/_headers + wrangler.jsonc) para que la migración sea solo de DNS y deploy.

### N-11 · 2026-11-17 · Decisiones de Martín sobre base, dominio y datos de prueba
Textual de Martín (chat, 2026-11-17): "1 Reconstruir, 2 esta bien ese dominio, pero hay que conseguirlo y migrar todo, o como?, 3 Son todos de prueba hasta que haya un profesional real".
- Base: **Reconstruir** (§5.4). La migración de reconstrucción lleva `-- APROBADO-POR-MARTIN: AAAA-MM-DD PR #n` y cita esta entrada.
- Dominio: **miturnapp.com.ar** aprobado; falta comprarlo (M-06). No hay datos que migrar: el dominio solo cambia desde dónde se sirve la app; la base sigue en el mismo proyecto de Supabase. El cambio de origen se hace en la Fase 1c, antes de que ningún paciente instale la app (§5.1).
- Datos: los 3 usuarios de Auth, los 2 profesionales, los 5 pacientes y los 16 turnos son de prueba; se pueden borrar en la reconstrucción.

### N-10 · 2026-11-16 · Fase 1a: alcance del hotfix
- Las claves de Supabase salen del código y pasan a `VITE_SUPABASE_URL`/`VITE_SUPABASE_ANON_KEY` (§5.5). La clave legacy embebida ya estaba deshabilitada, así que producción no pierde nada: sin variables, el login muestra "El ingreso no está disponible en este momento". Las variables con la clave publishable nueva se cargan en Vercel cuando la base esté lista (Fase 2/3): hoy, aunque el login anduviera, no hay grants y los nombres no coinciden.
- Fuera del hotfix (quedan para la 1b): actualizar Vite a una versión mayor por `npm audit` (1 high y 1 moderate, solo del servidor de desarrollo, no del build publicado), el resto de los datos de demo en pantallas y la reestructura.
- Verificación de rol con `maybeSingle()`: sin fila es "sin acceso" (aviso y cierre de sesión); un error de red o permisos muestra "El ingreso no está disponible" y no cierra la sesión (observación de frontend-ux).
- Pendientes de revisor-codigo para la 1b: reemplazar `notify(error.message)` por mensajes propios (altas, ediciones, generación de turnos); `addPatient` solo local con token `Math.random` (usar `onAddPatient` o estado vacío); textos "Ver demo"/"Demo profesional" de la landing. Se corrigió en la 1a la doble verificación de rol al montar (solo `onAuthStateChange`).
- auditor-seguridad: "Salir" y el cierre por "sin acceso" usan `cerrarSesion()` (si falla el cierre global, borra la sesión local); el cliente no se crea si la clave es `sb_secret_` o un JWT `service_role`. **Condición antes de cargar las variables en Vercel:** reemplazar todo `notify(error.message)` por mensajes propios. El `service_role` filtrado del historial queda cubierto por la revocación del secreto HS256 (N-08). gitleaks en CI va con `--log-opts=origin/main..HEAD` (el historial completo siempre da 3 hallazgos viejos). Headers de seguridad (CSP, nosniff, Referrer-Policy, frame-ancestors) y `npm audit --audit-level=high` en 0: Fase 1b.
- Pendientes de revisor-codigo (re-revisión) para la 1b: verificar el rol solo en `INITIAL_SESSION`/`SIGNED_IN` o al cambiar de usuario (hoy también en `TOKEN_REFRESHED`, ya pasaba en main); aviso fijo en consola si `claveEsSecreta` rechaza la clave.
- Pendientes de frontend-ux para la 1b: decidir por `error.code` (email no confirmado), avisar "Sesión iniciada" después del rol, región viva siempre montada, contrastes del Toast y textos grises, inputs de 16 px y rem.
- Se agrega `role="status"` al aviso (observación de qa-testing) para que el error sea accesible y el humo lo busque por rol.

### N-09 · 2026-11-16 · PR #2 squash-mergeado; rama de la sesión reutilizada
#2 entró a la rama principal como 84494b1 (squash). Como la sesión solo puede pushear a `claude/stoic-ride-yk4por` y force push está prohibido, se mergeó la rama principal sobre la rama de la sesión (2997a58) y se aplicó encima el hotfix: el diff del PR contiene solo la Fase 1a. M-14 verificado por API: ruleset `proteger-main` activo, sin bypass, con deletion, non_fast_forward y pull_request (0 aprobaciones). M-03: Martín confirmó el cambio de la contraseña de la base y de Gmail ("listo 1, listo 2", 2026-11-16); no hay forma de verificarlo con solo lectura.

### N-08 · 2026-11-16 · M-03: secreto JWT legacy revocado (captura de Martín)
Captura de "Project Settings" → "JWT Keys" → pestaña "JWT Signing Keys": clave "Current" ECC (P-256); "Previously used keys" vacío; en "Revoked keys" la HS256 (Shared Secret), rotada "7 hours ago" al 2026-11-16. Los JWT legacy (anon y service_role) ya no se aceptan. Corrección al pedido: el botón "Migrate JWT secret" no aparece cuando la migración ya está hecha (https://supabase.com/docs/guides/auth/signing-keys, leído 2026-11-16).

### N-07 · 2026-11-16 · Fixture de producción: ubicación y EXECUTE de funciones
- Se mantiene en `supabase/tests/fixtures/` (lo pide §5.4). NO VERIFICADO si `npx supabase test db` toma `.sql` de subcarpetas de `supabase/tests/`: se comprueba al empezar la Fase 2; si los toma, se mueve a `supabase/fixtures/` (observación de auditor-seguridad).
- El fixture revoca grants de tablas y privilegios por defecto (producción no tiene), pero deja EXECUTE de funciones para PUBLIC porque así está en producción (arquitecto-supabase). auditor-seguridad proponía revocarlo; se prioriza que la réplica sea fiel. Se corrige en la reconstrucción.

### N-06 · 2026-11-16 · Qué se publica del diagnóstico (repo público)
Contexto: revisor-codigo pidió no publicar riesgos ni datos para apuntar a cuentas; arquitecto-supabase pidió más detalle estructural. Decisión: en el repo quedan los hechos de estructura (los exige §9 Fase 0 y el fixture los contiene de todos modos) sin valoraciones de riesgo; la introspección versionada se redacta (sin `execute_*`, `security_definer`, `rls`, `config`, `opciones`, `acl` ni privilegios); UUIDs de Auth, dominios de email y sospechas de cuentas van solo al chat. El commit 13b2e09 ya publicó los UUID de los 3 usuarios: no son secretos y no se reescribe el historial (force push prohibido).

### N-05 · 2026-11-16 · `.verificacion/` en .gitignore
CLAUDE.md asume que `.verificacion/` está ignorado y no lo estaba. Se agrega la línea en la Fase 0 (único cambio fuera de `docs/` y `supabase/tests/fixtures/`, sin efecto en build ni producción).

### N-04 · 2026-11-16 · Recomendación de base: reconstruir (pendiente del "Reconstruir" de Martín)
Contexto: conteo exacto 2 profesionales, 5 pacientes, 16 turnos de abril 2026 (a confirmar por Martín que son de prueba); el modelo de frecuencias, las fechas sin zona y la falta de integridad de tenant obligan a rehacer casi todo. Decisión propuesta: reconstruir `public` con drops explícitos del inventario de DIAGNOSTICO §9 (§5.4). Alternativa descartada: adoptar (solo si hay pacientes reales, con la migración de §3.13). Verificación: DIAGNOSTICO.md §6–§9.

### N-03 · 2026-11-16 · Dominio y hosting (datos [VERIFICAR])
- Disponibilidad por RDAP oficial de NIC Argentina, `https://rdap.nic.ar/domain/<nombre>` (consultado 2026-11-16): turnapp.com.ar, turnapp.ar y turnosapp.com.ar registrados; turnappsalud.com.ar y miturnapp.com.ar libres (404).
- Arancel NIC: ARS 8.500/año .com.ar y ARS 25.500/año .ar, según búsqueda web que cita `https://nic.ar/es/dominios/aranceles` (2026-11-16). nic.ar no responde desde la sesión: NO VERIFICADO en la fuente directa; Martín lo ve en la pantalla de pago.
- Requisitos NIC: CUIT/CUIL y Clave Fiscal nivel 2 o superior, por TAD. Fuente: búsqueda web (tiendanube.com/blog/como-registrar-dominio-com-ar-en-nic, 2026-11-16). NO VERIFICADO en nic.ar.
- Cloudflare Workers: "Requests to static assets are free and unlimited" y plan Free por defecto, `https://developers.cloudflare.com/workers/platform/pricing/index.md` (leído 2026-11-16). `https://www.cloudflare.com/terms/` (leído 2026-11-16): sin cláusula de uso personal o no comercial.
- Vercel Hobby: "restricted to non-commercial personal use only", `https://vercel.com/docs/limits/fair-use-guidelines` (búsqueda web 2026-11-16).
Decisión propuesta: miturnapp.com.ar en NIC (Martín elige el nombre; turnappsalud.com.ar queda como alternativa: "salud" en el origen revela el tipo de servicio en teléfonos compartidos, observación de producto-negocio), DNS en Cloudflare, hosting Cloudflare Workers con assets estáticos.

### N-02 · 2026-11-16 · Rama de trabajo de la sesión
Contexto: CLAUDE.md pide ramas `fase-<id>-<tema>`, pero el entorno de esta sesión solo permite pushear a `claude/stoic-ride-yk4por`. Decisión: la Fase 0 vive en `claude/stoic-ride-yk4por` (creada desde `origin/main` 310c1f9) y su PR sale de ahí. Fases siguientes: rama propia si el entorno lo permite; si no, la rama de la sesión correspondiente. Alternativa descartada: pushear a otra rama sin permiso del entorno. Verificación: `git push -u origin claude/stoic-ride-yk4por` funcionó.

### N-01 · 2026-11-16 · Diagnóstico del entorno del Arranque
- Workflows: se pueden pushear archivos en `.github/workflows/` (commit 4413979 con un workflow `workflow_dispatch` inofensivo, borrado en 7fd26a7). No hace falta `docs/ci/`.
- Docker funciona (`sudo dockerd`, `docker run --rm hello-world` exit 0): el stack local de Supabase es evidencia válida.
- CLI de Supabase: `supabase@3.2.0` por npm descarga el binario sin problemas (probado en el scratchpad); se va a fijar como devDependency exacta en la Fase 1b/2.
- gitleaks no está instalado: plan, imagen Docker oficial con tag exacto.
- `repos/.../environments` da 403 desde el proxy de la sesión: NO VERIFICADO qué entornos existen; se confirma con Martín en M-05 (Fase 2d).
- Consulta de solo lectura a producción: OK (HTTP 201, `[{"ok":1}]`). No hace falta M-04.
