// @vitest-environment jsdom
import { afterEach, describe, expect, it, vi } from 'vitest';
import { cleanup, render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { Users } from 'lucide-react';
import { Badge } from './Badge';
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

  it('sin textColor el texto usa el mismo color', () => {
    render(<Badge color="#047857">Activo</Badge>);
    expect(screen.getByText('Activo').style.getPropertyValue('--badge-text')).toBe('#047857');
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

describe('StatCard', () => {
  it('es un botón con nombre accesible de label y valor', async () => {
    const usuario = userEvent.setup();
    const onClick = vi.fn();
    render(
      <StatCard icon={Users} label="Pacientes" value={12} color="#0891b2" onClick={onClick} />,
    );
    const tarjeta = screen.getByRole('button', { name: /^Pacientes\s*12$/ });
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
});
