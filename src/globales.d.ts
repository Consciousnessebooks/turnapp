/**
 * `true` solo en los builds que incluyen la vitrina (scripts/vitrina.ts). Vite lo reemplaza por
 * una constante: con `false`, el import de src/dev desaparece del bundle de producción.
 */
declare const __VITRINA__: boolean;
