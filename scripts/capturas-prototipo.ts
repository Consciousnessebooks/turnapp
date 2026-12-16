// Capturas de referencia del prototipo (ESPECIFICACION §4.11), en 360 y 1280 px.
// Uso: con `npm run prototipo` corriendo en otra terminal, `node scripts/capturas-prototipo.ts`.
// Fija la fecha para que las capturas sean reproducibles y bloquea Google Fonts (la fuente
// sale del paquete local, ver docs/prototipo/fuente-prototipo.css).
import { mkdirSync } from 'node:fs';
import { chromium, type Page } from '@playwright/test';

const URL_PROTOTIPO = 'http://localhost:5180/';
const SALIDA = new URL('../docs/prototipo/capturas/', import.meta.url);
const FECHA_FIJA = new Date('2026-12-15T10:30:00-03:00');

type Paso = {
  nombre: string;
  accion: (p: Page) => Promise<void>;
  modal?: boolean;
  /** Captura apenas termina la acción (estados que duran poco, como "Verificando..."). */
  sinEspera?: boolean;
};

const boton = (p: Page, nombre: string | RegExp) =>
  p.getByRole('button', { name: nombre }).first().click();

const entrarComo = (rol: 'Ver demo' | 'Admin') => async (p: Page) => {
  await p.goto(URL_PROTOTIPO);
  await boton(p, rol);
  await boton(p, /Ingresar/);
  await p.waitForTimeout(400);
};

const PASOS: Paso[] = [
  {
    nombre: '01-landing',
    accion: async (p) => {
      await p.goto(URL_PROTOTIPO);
    },
  },
  {
    nombre: '02-login',
    accion: async (p) => {
      await boton(p, 'Ver demo');
    },
  },
  { nombre: '03-profesional-hoy', accion: entrarComo('Ver demo') },
  { nombre: '04-modal-recordatorios', accion: (p) => boton(p, 'Recordatorios'), modal: true },
  { nombre: '05-modal-turnos-hoy', accion: (p) => boton(p, /^Turnos hoy/), modal: true },
  {
    nombre: '06-modal-pacientes-activos',
    accion: (p) => boton(p, /^Pacientes activos/),
    modal: true,
  },
  { nombre: '07-modal-total-del-mes', accion: (p) => boton(p, /^Total del mes/), modal: true },
  { nombre: '08-modal-cancelados', accion: (p) => boton(p, /^Cancelados/), modal: true },
  { nombre: '09-profesional-agenda', accion: (p) => boton(p, /^Agenda/) },
  { nombre: '10-modal-bloquear-dia', accion: (p) => boton(p, 'Bloquear día'), modal: true },
  { nombre: '11-profesional-pacientes', accion: (p) => boton(p, /^Pacientes$/) },
  { nombre: '12-modal-nuevo-paciente', accion: (p) => boton(p, 'Nuevo'), modal: true },
  { nombre: '13-modal-editar-paciente', accion: (p) => boton(p, 'Editar'), modal: true },
  { nombre: '14-profesional-alertas', accion: (p) => boton(p, /^Alertas/) },
  {
    nombre: '15-portal-paciente',
    accion: async (p) => {
      await boton(p, /^Pacientes$/);
      await boton(p, 'Portal');
      await p.waitForTimeout(300);
    },
  },
  { nombre: '16-admin-dashboard', accion: entrarComo('Admin') },
  { nombre: '17-admin-profesionales', accion: (p) => boton(p, 'Profesionales') },
  { nombre: '18-admin-plataforma', accion: (p) => boton(p, 'Plataforma') },
  {
    nombre: '19-login-verificando',
    accion: async (p) => {
      await p.goto(URL_PROTOTIPO);
      await boton(p, 'Ver demo');
      await boton(p, /Ingresar/);
    },
    sinEspera: true,
  },
  {
    nombre: '20-modal-cancelar-turno-profesional',
    accion: async (p) => {
      await p.waitForTimeout(800);
      await p.locator('button:has(svg.lucide-x)').first().click();
    },
    modal: true,
  },
  {
    nombre: '21-alerta-expandida',
    accion: async (p) => {
      await boton(p, /^Alertas/);
      await boton(p, /canceló/);
    },
  },
  { nombre: '22-toast-y-aviso', accion: (p) => boton(p, /Enviar recordatorio mensual/) },
  {
    nombre: '23-portal-calendario',
    accion: async (p) => {
      await boton(p, /^Pacientes$/);
      await boton(p, 'Portal');
      await boton(p, 'Calendario');
    },
  },
  {
    nombre: '24-modal-cancelar-turno-paciente',
    accion: async (p) => {
      await boton(p, 'Lista');
      await p.getByRole('button', { name: 'Cancelar', exact: true }).last().click();
    },
    modal: true,
  },
  { nombre: '25-modal-editar-telefono', accion: (p) => boton(p, 'Editar'), modal: true },
];

async function capturar(ancho: number): Promise<void> {
  const navegador = await chromium.launch();
  const pagina = await navegador.newPage({ viewport: { width: ancho, height: 800 } });
  await pagina.clock.setFixedTime(FECHA_FIJA);
  await pagina.route(/fonts\.(googleapis|gstatic)\.com/, (ruta) => ruta.abort());
  for (const paso of PASOS) {
    await paso.accion(pagina);
    if (!paso.sinEspera) await pagina.waitForTimeout(600);
    const archivo = new URL(`${paso.nombre}-${String(ancho)}.jpg`, SALIDA);
    await pagina.screenshot({
      path: archivo.pathname,
      fullPage: !paso.modal,
      type: 'jpeg',
      quality: 80,
    });
    if (paso.modal) {
      await pagina.mouse.click(4, 4);
      await pagina.waitForTimeout(300);
    }
  }
  await navegador.close();
}

mkdirSync(SALIDA, { recursive: true });
for (const ancho of [360, 1280]) await capturar(ancho);
console.log(`Capturas en ${SALIDA.pathname}`);
