/** Ids compartidos entre `Tabs` y `TabPanel` para `aria-controls` / `aria-labelledby`. */
export function idTab(base: string, id: string): string {
  return `${base}-tab-${id}`;
}

export function idPanel(base: string, id: string): string {
  return `${base}-panel-${id}`;
}
