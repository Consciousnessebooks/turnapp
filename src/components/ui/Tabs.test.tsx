// @vitest-environment jsdom
import { useState } from 'react';
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, render, screen, within } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Bell, Calendar, Home, Users } from 'lucide-react';
import { Tabs, type TabItem } from './Tabs';
import { TabPanel } from './TabPanel';

afterEach(cleanup);

type Clave = 'hoy' | 'agenda' | 'pacientes' | 'alertas';

const ITEMS: TabItem<Clave>[] = [
  { id: 'hoy', label: 'Hoy', icon: Home },
  { id: 'agenda', label: 'Agenda', icon: Calendar },
  { id: 'pacientes', label: 'Pacientes', icon: Users },
  { id: 'alertas', label: 'Alertas', icon: Bell, badge: 3 },
];

function Demo({ onChange = () => undefined }: { onChange?: (id: Clave) => void }) {
  const [valor, setValor] = useState<Clave>('hoy');
  return (
    <>
      <Tabs
        items={ITEMS}
        value={valor}
        onChange={(id) => {
          onChange(id);
          setValor(id);
        }}
        ariaLabel="Secciones del panel"
        idBase="panel"
      />
      <TabPanel idBase="panel" tabId={valor}>
        Contenido {valor}
      </TabPanel>
    </>
  );
}

function pestanas() {
  return screen.getAllByRole('tab');
}

function seleccionada() {
  return pestanas().find((t) => t.getAttribute('aria-selected') === 'true');
}

describe('Tabs', () => {
  it('tiene tablist con nombre, tabs y tabpanel asociados', () => {
    render(<Demo />);
    const lista = screen.getByRole('tablist', { name: 'Secciones del panel' });
    expect(within(lista).getAllByRole('tab')).toHaveLength(4);
    const panel = screen.getByRole('tabpanel');
    const hoy = screen.getByRole('tab', { name: 'Hoy' });
    expect(hoy.getAttribute('aria-controls')).toBe(panel.id);
    expect(panel.getAttribute('aria-labelledby')).toBe(hoy.id);
    expect(screen.getByRole('tabpanel', { name: 'Hoy' })).toBe(panel);
  });

  it('aria-selected y roving tabindex: solo la activa es tabulable', () => {
    render(<Demo />);
    for (const tab of pestanas()) {
      const activa = tab.getAttribute('aria-selected') === 'true';
      expect(tab.getAttribute('tabindex')).toBe(activa ? '0' : '-1');
      expect(tab.getAttribute('type')).toBe('button');
    }
    expect(seleccionada()?.textContent).toContain('Hoy');
  });

  it('el click selecciona y mueve el tabindex', async () => {
    const usuario = userEvent.setup();
    const onChange = vi.fn();
    render(<Demo onChange={onChange} />);
    await usuario.click(screen.getByRole('tab', { name: 'Agenda' }));
    expect(onChange).toHaveBeenCalledWith('agenda');
    expect(seleccionada()?.textContent).toContain('Agenda');
    expect(screen.getByRole('tab', { name: 'Agenda' }).getAttribute('tabindex')).toBe('0');
    expect(screen.getByRole('tab', { name: 'Hoy' }).getAttribute('tabindex')).toBe('-1');
  });

  it('flechas circulares, Home y End mueven selección y foco', async () => {
    const usuario = userEvent.setup();
    render(<Demo />);
    screen.getByRole('tab', { name: 'Hoy' }).focus();

    await usuario.keyboard('{ArrowLeft}');
    expect(seleccionada()?.id).toBe('panel-tab-alertas');
    expect(document.activeElement).toBe(seleccionada());

    await usuario.keyboard('{ArrowRight}');
    expect(seleccionada()?.id).toBe('panel-tab-hoy');
    expect(document.activeElement).toBe(seleccionada());

    await usuario.keyboard('{ArrowRight}');
    expect(seleccionada()?.id).toBe('panel-tab-agenda');

    await usuario.keyboard('{End}');
    expect(seleccionada()?.id).toBe('panel-tab-alertas');
    expect(document.activeElement).toBe(seleccionada());

    await usuario.keyboard('{Home}');
    expect(seleccionada()?.id).toBe('panel-tab-hoy');
    expect(document.activeElement).toBe(seleccionada());
  });

  it('otras teclas no cambian la pestaña', async () => {
    const usuario = userEvent.setup();
    const onChange = vi.fn();
    render(<Demo onChange={onChange} />);
    screen.getByRole('tab', { name: 'Hoy' }).focus();
    await usuario.keyboard('{ArrowDown}a');
    expect(onChange).not.toHaveBeenCalled();
  });

  it('Tab desde la pestaña activa va al panel, no a las otras pestañas', async () => {
    const usuario = userEvent.setup();
    render(<Demo />);
    screen.getByRole('tab', { name: 'Hoy' }).focus();
    await usuario.tab();
    expect(document.activeElement).toBe(screen.getByRole('tabpanel'));
  });

  it('el contador tiene texto oculto "N sin leer" y el número visual va aria-hidden', () => {
    render(<Demo />);
    const alertas = screen.getByRole('tab', { name: /Alertas/ });
    expect(alertas.textContent).toContain('3 sin leer');
    const numero = within(alertas).getByText('3');
    expect(numero.getAttribute('aria-hidden')).toBe('true');
    // Nombre accesible: "Alertas, 3 sin leer" (sin el número duplicado).
    expect(screen.getByRole('tab', { name: /^Alertas\s*, 3 sin leer$/ })).toBe(alertas);
  });

  it('el contador acepta badgeLabel y no se muestra con 0', () => {
    render(
      <Tabs
        items={[
          { id: 'a', label: 'A', icon: Bell, badge: 2, badgeLabel: '2 alertas nuevas' },
          { id: 'b', label: 'B', icon: Bell, badge: 0 },
        ]}
        value="a"
        onChange={() => undefined}
        ariaLabel="x"
        idBase="x"
      />,
    );
    expect(screen.getByRole('tab', { name: /A/ }).textContent).toContain('2 alertas nuevas');
    expect(screen.getByRole('tab', { name: 'B' }).textContent).toBe('B');
  });

  it('los íconos son decorativos', () => {
    render(<Demo />);
    for (const svg of document.querySelectorAll('[role="tab"] svg')) {
      expect(svg.getAttribute('aria-hidden')).toBe('true');
    }
  });
});
