# PROGRESO — TURNAPP
Actualizado: 2026-12-20 (hora Argentina) — 2b-3 mergeada (#19); sigue la 2b-4
Fase actual: 2b-3 — Feriados, resumen del mes y horario de atención (§3.8, §3.11, §3.12; pendientes de N-23)
Rama de trabajo: claude/stoic-ride-yk4por (base: 342934b)
PR abierto: ninguno
Último commit verificado: 43585d1 (después solo docs) — npm ci, lint, typecheck, 995 unit, build, size 159.33 kB, audit high 0, secretos OK, db reset, db lint sin resultados, test:db "Files=19, Tests=714, Result: PASS" (dos veces), réplica OK, tipos sin diff, e2e 234/234, gitleaks árbol y rango limpios, exit 0 (.verificacion/43585d1/)
## Arranque (terminado 2026-11-16)
- [x] 1. CLAUDE.md cargado; los 7 subagentes aparecen en la herramienta de agentes
- [x] 2. `bash .claude/hooks/probar-guardia.sh` → "TODAS LAS PRUEBAS PASARON (118 casos)", exit 0. `git push origin main` real → "BLOQUEADO por .claude/hooks/guardia.sh: push a main prohibido"
- [x] 3. YAML de los 7 `.claude/agents/*.md` válido (name, description, tools, model) con python3 + yaml, exit 0
- [x] 4. Repo público (owner User), `main` sin protección (404 "Branch not protected"), rulesets `[]` → modo A, M-14 variante A. Push de `.github/workflows/` permitido (4413979, borrado en 7fd26a7). API de environments: 403 del proxy (NO VERIFICADO)
- [x] 5. Entorno: node v22.23.4, npm 10.9.9, Docker OK (`docker run --rm hello-world` exit 0), supabase CLI 3.2.0 por npm OK, psql presente, gitleaks no instalado. HTTP: registry.npmjs.org 200, hszobstcatbyzijbdnpv.supabase.co/rest/v1/ 401 (esperado sin clave), cdn.playwright.dev 400, developer.mozilla.org 302, fcm.googleapis.com 404, turnapp-4typ.vercel.app 200. Consulta de solo lectura `select 1 as ok` → HTTP 201 `[{"ok":1}]`
- [x] 6. Pedido pendiente: M-14 variante A (se manda con el informe de Fase 0). M-01 completo.
## Fase 0 (mergeada 2026-11-16, #2 → 84494b1)
- Diagnóstico en docs/DIAGNOSTICO.md; 5 revisores APROBADO.
## Fase 1a (mergeada 2026-11-17, #3 → 7996e27)
- Hotfix del login, versiones exactas, humo e2e; producción verificada.
## Fase 1b-1 (mergeada 2026-12-16, #4 → 93f68d4)
- [x] 1. Vite 8 y herramientas con versión exacta, audit 0 (0759da9)
- [x] 2. claveEsSecreta extraída a src/lib/claves.ts (e353d8f)
- [x] 3. TypeScript estricto, ESLint, Prettier, Vitest, size-limit, .nvmrc, engines (be77e6e)
- [x] 4. Headers y CSP en public/_headers, vercel.json, wrangler.jsonc y vite preview (6772913)
- [x] 5. ci.yml + Dependabot + control de secretos de Supabase (c02d158)
- [x] 6. Tests de qa-testing: 46 unit, e2e 18/18 con CSP (035f8d2, ea3b2de)
- [x] 7. Puerta de revisión: qa-testing, revisor-codigo, auditor-seguridad y arquitecto-supabase APROBADO; ajustes aplicados (efe918e..daf9a0b)
- [x] 8. CI verde en 9189599 (run 49916832323). Mergeado #4 → 93f68d4. Producción: CSP, HSTS 2 años, nosniff, DENY, no-referrer, Permissions-Policy; /panel/hoy 200; /assets inexistente 404; Playwright 360 y 1280 en / y /panel/hoy: 0 violaciones de CSP, 0 errores de consola
## Fase 1b-2 (mergeada 2026-12-17, #7 → e216fa2)
- Tokens, fuente propia, componentes base, service worker y manifest; 4 revisores APROBADO; CI verde en 10cdadd (run 49930609549). Producción: CSP y headers OK, manifest, sw.js, offline.html e íconos 200, /assets inexistente 404; Playwright 360 y 1280: service worker activo, fuente DM Sans Variable cargada, 0 errores de consola
## Fase 1b-3a (mergeada 2026-12-17, #9 → f2dfe43)
- Router, landing, login, /inicio, aviso de versión nueva; 5 revisores APROBADO; CI verde en 21298a2 (run 50155487501). Producción: CSP, HSTS y nosniff; Playwright 360 y 1280 en /, /ingresar, /inicio, /cualquier-cosa, /panel/hoy (→ /ingresar) y /legal/terminos: 200, textos esperados, validación "Escribí tu email.", sin scroll horizontal, 0 errores de consola
## Fase 1b-3b (mergeada 2026-12-17, #11 → f778952)
- Panel del profesional de solo lectura (Hoy, Agenda, Pacientes, Alertas, Configuración), services con columnas reales, monolito reducido al admin; 5 revisores APROBADO; CI verde en bc3e02a (run 50203202674). Producción: CSP, HSTS y nosniff; chunk PanelProfesional 200; Playwright 360 y 1280 en /, /ingresar, /inicio, /cualquier-cosa, /panel/hoy (→ /ingresar sin variables, N-10) y /legal/terminos: 200, textos esperados, sin scroll horizontal, 0 errores de consola
## Fase 1b-3c-1 (mergeada 2026-12-18, #12 → 5765ef2)
- Admin propio sin datos de ejemplo, src/legado borrado, CSP `style-src 'self'`, `inert` en Modal, `motivo` en Btn; 5 revisores APROBADO; CI verde en dd6e75b (run 50209683177; la falla de db016f0 era una carrera del test de Enter, corregida). Producción: CSP sin 'unsafe-inline'; chunk PanelAdmin 200; Playwright 360 y 1280 en /, /ingresar, /inicio, /cualquier-cosa, /panel/hoy y /admin (→ /ingresar sin variables, N-10) y /legal/terminos: 200, textos esperados, sin scroll horizontal, 0 errores de consola ni de CSP
## Fase 1b-3c-2 (mergeada 2026-12-18, #13 → 235c032) — cierra la Fase 1b
- Vitrina solo en previews (N-18), portal del paciente de presentación, capturas del manifest, filtro de pacientes por día (pedido de Martín), navegación de la vitrina; 6 revisores APROBADO; CI verde en 7657bd4 (run 50394624499). Producción: CSP `style-src 'self'` y HSTS; manifest con `screenshots` y /capturas/portal.png 200; Playwright 360 y 1280 en /, /ingresar, /inicio, /vitrina y /vitrina/portal ("Esta página no existe", sin vitrina), /panel/pacientes y /admin (→ /ingresar, N-10), /legal/terminos y /cualquier-cosa: 200, sin desborde, 0 errores de consola (una primera pasada a 1280 cayó durante el cambio de deploy y dio 404 de assets; repetida dos veces, limpia)
## Fase 2a (mergeada 2026-12-19, #14 → a3196d2)
- Esquema nuevo de §6.3 en modo expandir (lo viejo en `legado`), RLS, 209 asserts pgTAP, job `base` en CI con db lint y réplica de producción; 4 revisores APROBADO; CI verde en e8df313 (run 50427370749). Sin efecto en producción hasta la 2d.
## Fase 2b-1 (mergeada 2026-12-19, #16 → 671cfc7)
- Motor de generación (ocurrencias por patrón, horizonte rodante con pg_cron, DST, conflictos, bloqueos), 356 asserts con backtesting del piloto; 4 revisores APROBADO; CI verde en 80edc58 (run 50437584340). Sin efecto en producción hasta la 2d.
## Fase 2b-2 (mergeada 2026-12-19, #17 → bfece6e)
- Operaciones de agenda (alta/baja/reactivar, extra, mover, cancelar, asistencia, honorario, bloqueos con avisos, cuotas, zona horaria), 517 asserts; 4 revisores APROBADO en segunda ronda; CI verde en 7a28224 (run 50506263723). Sin efecto en producción hasta la 2d.
## Fase 2b-2b (mergeada 2026-12-19, #18 → 342934b)
- Cambio de plan (§3.7) con propuesta y opciones, resolver conflictos, borrar bloqueos, 646 asserts con concurrencia contra el job; 5 revisores APROBADO en segunda ronda; CI verde en 380e20c (run 50534559102). Sin efecto en producción hasta la 2d.
## Checklist de la fase
- [x] 1. Feriados oficiales 2026-2027 verificados en argentina.gob.ar (URL, fecha y decretos en DECISIONES) y cargados por migración
- [x] 2. Preguntas de feriado (14, 7 y 1 día antes), "Atiendo"/"No atiendo", modo automático, `no_laborable` opcional, job diario y alerta de feriados faltantes
- [x] 3. `resumen_mes(paciente, mes)` (§3.11) y aviso de cambios si el resumen ya salió (pendiente de N-23)
- [x] 4. Horario de atención (§3.12) reconciliado con `dias_atencion`/`hora_inicio`/`hora_fin`; huecos sugeridos dentro del horario y en otros días
- [x] 5. Backtesting de feriados en los tres modos con puentes, invariantes del resumen; tests 005/006 con referencia fija
- [x] 6. Verificación completa, puerta de revisión, PR y merge (#19 → 18c368b)
## Próximo paso
Paso 1: verificar los feriados en la fuente oficial.
## Esperando a Martín
- M-20 (renovar el token de solo lectura de Supabase; no frena la 2b, sí la 2d). M-06 (dominio) en pausa por decisión de Martín (N-12); vence antes de la Fase 5.
## Decisiones pendientes de Martín
- Profesional piloto (se pregunta en la Puerta del piloto, M-16)
## Problemas conocidos e intentos fallidos
- La sesión solo puede pushear a `claude/stoic-ride-yk4por` (restricción del entorno): la Fase 0 usa esa rama en vez de `fase-0-diagnostico` (ver DECISIONES).
- La API REST `repos/.../environments` responde 403 desde el proxy de la sesión: no se puede leer qué entornos hay.
- Un comando de Bash que mezcla un GET a `*.supabase.co` con un POST cualquiera lo bloquea la guarda: separar los comandos.
## Historial (una línea por sesión, la más nueva arriba)
- 2026-12-20 — Fase 2b-3 mergeada (#19); sigue la 2b-4
- 2026-12-20 — 2b-3: puerta APROBADA (5 revisores) en 43585d1; PR abierto, esperando CI y merge
- 2026-12-19 — Fase 2b-2b mergeada (#18); empieza la 2b-3
- 2026-12-19 — Fase 2b-2 mergeada (#17); empieza la 2b-2b
- 2026-12-19 — Fase 2b-1 mergeada (#16); empieza la 2b-2
- 2026-12-19 — Fase 2a mergeada (#14); 2b dividida en cuatro sub-PRs (N-20); empieza la 2b-1
- 2026-12-19 — 2a: esquema nuevo, RLS, 209 asserts pgTAP, CI de base; puerta APROBADA; PR abierto
- 2026-12-18 — Fase 1b-3c-2 mergeada (#13) y verificada en producción; termina la Fase 1b; empieza la 2a
- 2026-12-18 — Fase 1b-3c-1 mergeada (#12) y verificada en producción; empieza la 1b-3c-2
- 2026-12-17 — Fase 1b-3b mergeada (#11) y verificada en producción; empieza la 1b-3c
- 2026-12-17 — Fase 1b-3a mergeada (#9) y verificada en producción; empieza la 1b-3b
- 2026-12-17 — Fase 1b-2 mergeada (#7) y verificada en producción; empieza la 1b-3a
- 2026-12-16 — Martín posterga el dominio (N-12); Fase 1b-1 mergeada (#4) y verificada en producción
- 2026-11-16 — Arranque completo (guarda, agentes, repo público → modo A, entorno con Docker y consulta read-only OK); empieza Fase 0
- 2026-11-13 — kit subido por Martín a main
