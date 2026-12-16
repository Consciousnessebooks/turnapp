# TESTS — TURNAPP

Mapa de las 8 reglas fundacionales (ESPECIFICACION §2.2) a los tests que las prueban. Lo completa `qa-testing` a medida que se escriben. Un test se lista solo si existe en el repo y pasa en CI.

| Regla | Qué tiene que probarse | Tests (archivo › nombre) | Estado |
|---|---|---|---|
| 1. Reserva automática por sesiones por mes | Generación 1/2/3/4/Más sin duplicados ni choques; extras sin tocar el patrón; backtesting §8.3 | — | Sin tests todavía |
| 2. Aislamiento de datos | Matriz RLS: paciente A no ve ni toca datos de B; solo el profesional modifica; FKs de tenant; Super Admin solo agregados | — | Sin tests todavía |
| 3. Resumen mensual (día 25) | Fechas del mes siguiente (patrón + extras), honorario y total; turnos confirmados por defecto; reloj simulado | — | Sin tests todavía |
| 4. Cancelación por el paciente | Anticipación mínima validada en el servidor; aviso al profesional; WhatsApp si falta menos | — | Sin tests todavía |
| 5. Multiplataforma | e2e en 360 y 1280 px; instalabilidad | `e2e/humo.spec.ts`, `e2e/pwa.spec.ts` › "es instalable según Chromium (CDP)" (chromium-360 y chromium-1280) | Parcial: instalabilidad solo en Chromium por CDP; falta WebKit/iOS y la instalación guiada (Fases 5–6, v1.1) |
| 6. Bloqueo por el profesional | Día, franja o varios días; cancela afectados y manda un mensaje a cada paciente (en el piloto: mensaje genérico o fecha de regreso) | — | Sin tests todavía |
| 7. Cambio de sesiones por mes sin huecos | Desde una fecha; no toca el pasado; detecta choques; lista de horarios liberados | — | Sin tests todavía |
| 8. Honorarios individuales | Cambio afecta solo futuros no cancelados desde la fecha; el honorario aparece en todos los avisos de turnos y montos | — | Sin tests todavía |

## Flujos críticos (ESPECIFICACION §8.1)
| Flujo | Tests | Estado |
|---|---|---|
| Landing → Login → panel o error controlado (dos roles) | `e2e/humo.spec.ts` › "Ver demo" (encabezado), "Admin" (encabezado), "Demo profesional" (centro), "Super Admin" (centro): lleva al login y el ingreso da error controlado; "Volver" desde el login regresa a la landing | Parcial: cubre el error controlado sin backend; falta llegar al panel con login real (Fase 2/3). Pasa local en 17505e7 (10/10); CI desde 1b-1 |
| Alta de paciente y "Pegar lista" | — | Sin tests todavía |
| Portal del paciente y cancelación | — | Sin tests todavía |
| Bloqueo y feriado | — | Sin tests todavía |
| Offline e instalación | `e2e/pwa.spec.ts`: un solo manifest (`/manifest.webmanifest`, `application/manifest+json`); `/sw.js` JavaScript con no-cache; la página queda controlada por el SW tras recargar; sin conexión `/panel/hoy` abre el shell; sin shell en caché muestra "Sin conexión" y "Volver a intentar" sin violaciones de CSP; instalable por CDP; `/offline.html` en 360 y 1280 sin errores de consola, botón ≥ 48 px y sin scroll horizontal. `src/sw/rutas.test.ts`: qué maneja el SW. `scripts/manifest.test.ts`: valores de §7.2, íconos, apple-touch-icon sin alfa, badge monocromo | Parcial: falta persistencia del portal y borrado al "Salir" (Fase 5), banner "Hay una versión nueva" (1b-3) y screenshots del manifest (1b-3) |

## Seguridad transversal (ESPECIFICACION §7.1 y §5.5)
| Qué | Tests | Estado |
|---|---|---|
| Headers de seguridad y caché: `public/_headers` como fuente única; `vercel.json` idéntico (mismas reglas, mismas cabeceras, sin bloques de más); CSP sin `unsafe-eval`, `script-src 'self'` sin más fuentes, `frame-ancestors 'none'`, `connect-src` solo con https/wss del proyecto; HSTS, nosniff, Referrer-Policy, Permissions-Policy; `/assets/*` immutable; `/`, `/index.html`, `/sw.js`, `/manifest.webmanifest` no-cache; parser de `_headers` (comentarios, reglas múltiples, `:` en valores, error con número de línea, cabecera repetida en una regla sin distinguir mayúsculas) | `scripts/cabeceras.test.ts` | Cubierto en unit |
| Fallback SPA de Vercel: el rewrite no captura `/assets/`, `/icons/`, `/sw.js`, manifests ni `/favicon.svg`, y sí las rutas de la app | `scripts/cabeceras.test.ts` › "rewrite SPA de vercel.json" | Cubierto en unit (regex del `source` como RegExp anclada; no prueba el motor de Vercel) |
| Headers servidos de verdad: `/` con la CSP exacta de `/*`, nosniff, X-Frame-Options y `text/html`; JS de `/assets/` con content-type de JavaScript | `e2e/cabeceras.spec.ts` (contra `vite preview`, 360 y 1280 px) | Cubierto contra el preview; en producción (Vercel/Cloudflare) NO VERIFICADO por test |
| Cero violaciones de CSP (`securitypolicyviolation`) en landing y login | `e2e/cabeceras.spec.ts` y `afterEach` de `e2e/humo.spec.ts` (registro en `e2e/csp.ts`), con un test de control que demuestra que el registro detecta una violación real | Cubierto |
| Guarda de CI: ningún workflow ni acción compuesta usa secretos de Supabase (`secrets.SUPABASE_*` sin distinguir mayúsculas, `secrets['...']`, `toJSON(secrets)`, `secrets: inherit`) | `scripts/ci/sin-secretos-supabase.test.ts` (dirs temporales y repo real) | Cubierto |
| Detección de clave secreta en el frontend (`sb_secret_` y JWT `service_role`, base64url sin padding, espacios alrededor) | `src/lib/claves.test.ts` | Cubierto |
| Service worker nunca intercepta Supabase (§7.2): `*.supabase.co`, `*.supabase.in`, wss/realtime, mayúsculas; hosts parecidos (`supabase.co.evil.com`) tampoco se manejan por ser otro origen; solo `{type: 'SKIP_WAITING'}` activa la versión nueva | `src/sw/rutas.test.ts` (unit) y `e2e/pwa.spec.ts` › "el service worker no intercepta Supabase ni lo guarda en caché" (pedido real abortado en la red, ningún pedido hecho por el SW, ninguna clave de `caches` con "supabase") | Cubierto |

## Diseño y accesibilidad (ESPECIFICACION §4.1, §4.2, §4.10)
| Qué | Tests | Estado |
|---|---|---|
| Contraste WCAG por par: texto ≥ 4,5:1, texto grande, íconos y anillos de foco ≥ 3:1, en fondos claros, oscuros, Super Admin, toasts, botones con gradiente (los dos extremos) y página offline; badges: `--plan-*-text`, `--warning-text-on-bg`, `--danger-text-on-bg`, `--primary-text` y `--success-text` sobre `--card`, `--bg` y sobre su color al 9 % encima de cada una; anillo de foco: `--focus-on-color` sobre `--primary`, `--primary-2`, `--accent` y los tres toasts, `--focus-color` sobre `--bg`, `--card`, `--primary-bg`, `--admin-bg` y `--dark-bg-1`; pares que NO llegan documentados (`--muted`/`--bg`, `--danger`/`--danger-bg`, `--primary`/`--card`, `--warning-text` sobre el badge de warning); cada `color:` y cada `--focus-color:` de `src/components/ui/*.module.css` tiene par medido | `src/styles/contraste.test.ts` | Cubierto para tokens y componentes base; `textColor` explícito y `StatCard.color` los mide quien los usa |
| Color de texto de Badge (`textoDeBadge`): tokens y hex (sin distinguir mayúsculas) → token `-text`; color desconocido se usa tal cual | `src/components/ui/BadgeStatCard.test.tsx` › "textoDeBadge" | Cubierto |
| Modal accesible: `role="dialog"`, `aria-modal`, `aria-labelledby`/`aria-describedby`, foco inicial e `initialFocusRef`, Tab/Shift+Tab atrapado y circular (también con un enfocable final oculto por `display:none`, `hidden`, `inert` o `aria-hidden`), Escape, devuelve el foco, fondo cierra salvo `closeOnOverlay={false}`, scroll del body bloqueado y restaurado solo al cerrar el último de dos modales (en los dos órdenes), modales apilados | `src/components/ui/Modal.test.tsx`, `src/components/ui/useFocoAtrapado.test.tsx` (jsdom) | Cubierto |
| Tabs: `tablist` con nombre, `tab`/`tabpanel` asociados, `aria-selected`, roving tabindex, flechas circulares, Home/End, contador con texto oculto | `src/components/ui/Tabs.test.tsx` (jsdom) | Cubierto |
| Btn (`type="button"` por defecto, variantes, `style`/`className`/`aria-*`, `disabled`, `portal`), Toast (`success`/`info` en `role="status"`, `error` en `role="alert"`, las dos regiones siempre montadas, `portal`) y PushPill (región `role="status"` siempre montada, "Cerrar aviso", `portal`), Badge y StatCard (custom properties, nombre accesible "Pacientes: 12", `abreDialogo` → `aria-haspopup="dialog"`) | `src/components/ui/Btn.test.tsx`, `Avisos.test.tsx`, `BadgeStatCard.test.tsx` (jsdom) | Cubierto (jsdom no aplica CSS: los tamaños de 16 px y 48 px del portal se miden en e2e desde la 1b-3) |
| Registro del service worker (`src/sw/registrar.ts`): una sola vez, nada en desarrollo ni sin soporte, `onRegisterError` → `errorRegistro` y aviso a suscriptores sin nada en consola, `onNeedRefresh`/`onOfflineReady`, `actualizar()` | `src/sw/registrar.test.ts` (`virtual:pwa-register` con `vi.mock`) | Cubierto en unit; el banner llega en la 1b-3 |
| axe sin serious/critical en pantallas | — | Pendiente (Fase 4) |
