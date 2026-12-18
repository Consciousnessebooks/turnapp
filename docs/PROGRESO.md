# PROGRESO — TURNAPP
Actualizado: 2026-12-17 (hora Argentina) — 1b-3b mergeada (#11) y verificada en producción; empieza la 1b-3c
Fase actual: 1b-3c — Portal, admin y vitrina
Rama de trabajo: claude/stoic-ride-yk4por (base: f778952)
PR abierto: ninguno
Último commit verificado: 7dead68 — npm ci, lint, typecheck (3 tsconfig), 836 unit, build, size 87,97/120 · 143,29/150 · 158,83/200 kB, e2e 140/140, audit high 0, gitleaks rango y árbol limpios, secretos OK, exit 0 (.verificacion/7dead68/)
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
## Checklist de la fase
- [ ] 1. Portal del paciente `/p` extraído con estados vacíos y título neutro (sin datos de ejemplo)
- [ ] 2. Admin `/admin/*` extraído del monolito sin datos ficticios ni `<style>` en línea; borrar src/legado
- [ ] 3. Vitrina `/vitrina/*` solo en previews (src/dev, fuera del build de producción)
- [ ] 4. CSP sin `style-src 'unsafe-inline'`; `inert` con Modal; `motivo` en Btn; `screenshots` del manifest; precache por ruta
- [ ] 5. Tests de qa-testing y captura con zoom al 200 %
- [ ] 6. Puerta de revisión
- [ ] 7. PR, CI verde y merge
## Próximo paso
Paso 1 de la 1b-3c: leer el portal del prototipo y la §4 del portal en ESPECIFICACION.
## Esperando a Martín
- Nada por ahora. M-06 (dominio) en pausa por decisión de Martín (N-12); vence antes de la Fase 5.
## Decisiones pendientes de Martín
- Profesional piloto (se pregunta en la Puerta del piloto, M-16)
## Problemas conocidos e intentos fallidos
- La sesión solo puede pushear a `claude/stoic-ride-yk4por` (restricción del entorno): la Fase 0 usa esa rama en vez de `fase-0-diagnostico` (ver DECISIONES).
- La API REST `repos/.../environments` responde 403 desde el proxy de la sesión: no se puede leer qué entornos hay.
- Un comando de Bash que mezcla un GET a `*.supabase.co` con un POST cualquiera lo bloquea la guarda: separar los comandos.
## Historial (una línea por sesión, la más nueva arriba)
- 2026-12-17 — Fase 1b-3b mergeada (#11) y verificada en producción; empieza la 1b-3c
- 2026-12-17 — Fase 1b-3a mergeada (#9) y verificada en producción; empieza la 1b-3b
- 2026-12-17 — Fase 1b-2 mergeada (#7) y verificada en producción; empieza la 1b-3a
- 2026-12-16 — Martín posterga el dominio (N-12); Fase 1b-1 mergeada (#4) y verificada en producción
- 2026-11-16 — Arranque completo (guarda, agentes, repo público → modo A, entorno con Docker y consulta read-only OK); empieza Fase 0
- 2026-11-13 — kit subido por Martín a main
