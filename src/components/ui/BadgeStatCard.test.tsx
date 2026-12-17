// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Users } from 'lucide-react';
import { Badge } from './Badge';
import { textoDeBadge } from './badgeColores';
import { StatCard } from './StatCard';

afterEach(cleanup);

describe('Badge', () => {
  it('pasa el color por custom properties y usa textColor para el texto', () => {
    render(
      <Badge color="var(--primary)" textColor="var(--primary-text)">
        Mensual
      </Badge>,
    );
    const badge = screen.getByText('Mensual');
    expect(badge.style.getPropertyValue('--badge-color')).toBe('var(--primary)');
    expect(badge.style.getPropertyValue('--badge-text')).toBe('var(--primary-text)');
  });

  it('sin textColor y con un color fuera de la tabla, el texto usa el mismo color', () => {
    render(<Badge color="#047857">Activo</Badge>);
    expect(screen.getByText('Activo').style.getPropertyValue('--badge-text')).toBe('#047857');
  });

  it('sin textColor y con un color de plan, el texto usa su token -text', () => {
    render(
      <>
        <Badge color="var(--plan-1)">1 por mes</Badge>
        <Badge color="#0891B2">4 por mes</Badge>
      </>,
    );
    expect(screen.getByText('1 por mes').style.getPropertyValue('--badge-text')).toBe(
      'var(--plan-1-text)',
    );
    expect(screen.getByText('4 por mes').style.getPropertyValue('--badge-text')).toBe(
      'var(--plan-4-text)',
    );
  });

  it('respeta style, className y atributos', () => {
    render(
      <Badge color="#047857" className="extra" style={{ marginLeft: '4px' }} title="Estado">
        Activo
      </Badge>,
    );
    const badge = screen.getByText('Activo');
    expect(badge.classList.contains('extra')).toBe(true);
    expect(badge.style.marginLeft).toBe('4px');
    expect(badge.getAttribute('title')).toBe('Estado');
  });
});

describe('textoDeBadge', () => {
  it.each([
    ['var(--plan-1)', 'var(--plan-1-text)'],
    ['var( --plan-1 )', 'var(--plan-1-text)'],
    ['#D97706', 'var(--plan-1-text)'],
    ['#d97706', 'var(--plan-1-text)'],
    [' #d97706 ', 'var(--plan-1-text)'],
    ['var(--warning)', 'var(--warning-text-on-bg)'],
    ['var(--danger)', 'var(--danger-text-on-bg)'],
    ['#dc2626', 'var(--danger-text-on-bg)'],
    ['var(--primary)', 'var(--primary-text)'],
    ['var(--success)', 'var(--success-text)'],
    ['var(--accent)', 'var(--plan-2-text)'],
    ['var(--plan-mas)', 'var(--plan-mas-text)'],
    ['var(--plan-sin)', 'var(--plan-sin-text)'],
    ['#64748B', 'var(--plan-sin-text)'],
  ])('%s → %s', (entrada, esperado) => {
    expect(textoDeBadge(entrada)).toBe(esperado);
  });

  it.each(['#123456', 'var(--desconocido)', 'rebeccapurple', 'var(--plan-1-text)'])(
    'un color desconocido (%s) se usa tal cual',
    (entrada) => {
      expect(textoDeBadge(entrada)).toBe(entrada);
    },
  );
});

describe('StatCard', () => {
  it('es un botón con nombre accesible de label y valor', async () => {
    const usuario = userEvent.setup();
    const onClick = vi.fn();
    render(
      <StatCard icon={Users} label="Pacientes" value={12} color="#0891b2" onClick={onClick} />,
    );
    const tarjeta = screen.getByRole('button', { name: 'Pacientes: 12' });
    expect(tarjeta.hasAttribute('aria-haspopup')).toBe(false);
    expect(tarjeta.getAttribute('type')).toBe('button');
    expect(tarjeta.style.getPropertyValue('--stat-color')).toBe('#0891b2');
    expect(tarjeta.querySelector('svg')?.getAttribute('aria-hidden')).toBe('true');
    await usuario.click(tarjeta);
    expect(onClick).toHaveBeenCalledTimes(1);
  });

  it('respeta style, className y aria-label', () => {
    render(
      <StatCard
        icon={Users}
        label="Cobrado"
        value="$ 10.000"
        color="var(--success)"
        className="extra"
        style={{ minWidth: '10rem' }}
        aria-label="Ver lo cobrado este mes"
      />,
    );
    const tarjeta = screen.getByRole('button', { name: 'Ver lo cobrado este mes' });
    expect(tarjeta.classList.contains('extra')).toBe(true);
    expect(tarjeta.style.minWidth).toBe('10rem');
    expect(tarjeta.style.getPropertyValue('--stat-color')).toBe('var(--success)');
  });

  it('abreDialogo agrega aria-haspopup="dialog"', () => {
    render(<StatCard icon={Users} label="Turnos hoy" value={3} color="#0891b2" abreDialogo />);
    const tarjeta = screen.getByRole('button', { name: 'Turnos hoy: 3' });
    expect(tarjeta.getAttribute('aria-haspopup')).toBe('dialog');
  });
});
