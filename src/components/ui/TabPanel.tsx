import type { HTMLAttributes } from 'react';
import { idPanel, idTab } from './tabsIds';

export interface TabPanelProps extends HTMLAttributes<HTMLDivElement> {
  /** Mismo `idBase` que el `Tabs` que lo controla. */
  idBase: string;
  /** Clave de la pestaña a la que pertenece. */
  tabId: string;
}

/** Contenido de una pestaña: `role="tabpanel"` asociado a su `Tabs` por id. */
export function TabPanel({ idBase, tabId, children, ...rest }: TabPanelProps) {
  return (
    <div
      role="tabpanel"
      id={idPanel(idBase, tabId)}
      aria-labelledby={idTab(idBase, tabId)}
      tabIndex={0}
      {...rest}
    >
      {children}
    </div>
  );
}
