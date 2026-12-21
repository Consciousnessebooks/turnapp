# BACKLOG — TURNAPP

Lo mantiene el subagente `producto-negocio`. Ítems para después del MVP (copiados de ESPECIFICACION §12 el 2026-11-16). Hallazgos MEDIO/BAJO de auditorías: ver "Backlog de auditorías" en DECISIONES.md.

| Prioridad | Ítem | Por qué |
|---|---|---|
| Alta | Registro de cobro por sesión (pagado/pendiente, medio) y saldo; alias o CBU en el resumen | Así se cobra en Argentina |
| Alta | Lista de espera que ofrece por aviso el hueco liberado | Extiende la regla 7 |
| Alta | Reprogramación autogestionada dentro de reglas del profesional | Menos mensajes |
| Media | Tasa de asistencia y política de ausentes | Ya pedido |
| Media | Notas por sesión cifradas | Requiere análisis legal (Ley 26.529) |
| Media | Videollamada con sala generada por sesión (por ejemplo Jitsi) | Gratis |
| Media | Códigos de referido funcionales | Crecimiento |
| Media | Modo demo con datos ficticios aislados | Recupera "Ver demo" |
| Media | Exportar reporte mensual y exportación completa de datos | Portabilidad |
| Media | "Compartir mis horarios libres" y resumen matinal del profesional | Agrado |
| Baja | MercadoPago para suscripciones | Requiere cobro definido |
| Baja | Plan Clínica con secretaría | Monetización |
| Baja | Pacientes en otra zona horaria | Exterior |
| Baja | Modo oscuro, varios consultorios por día, comprobante simple "No válido como factura" | Preferencias |

## Revisión fin de Fase 1b (2026-12-18, SHA 2fd1300)

| Prioridad | Ítem | Problema | Propuesta | Impacto | Esfuerzo | Privacidad |
|---|---|---|---|---|---|---|
| Media | Feriados nacionales en agenda y portal | La vitrina muestra un turno confirmado el viernes 25 de diciembre (Navidad). En Argentina hay feriados puente y por decreto que cambian en el año | Lista de feriados versionada en el repo (sin servicio externo, costo cero), marcar el día en Agenda y en el calendario del portal, y que el profesional decida "atiendo / no atiendo" con el aviso "Feriado sin consultorio" de §4.8. Vitrina: evitar fechas feriado | Alto | M | Ninguno |
| Baja | "Cancelados" en Hoy sin período | El profesional no sabe si son de hoy o del mes | Etiqueta "Cancelados del mes" (o "hoy"), igual que "Total del mes" | Bajo | S | Ninguno |
| Baja | Turno pasado en "Turnos de hoy" | A las 15:00 el turno de las 09:00 se ve igual que uno pendiente | Atenuarlo con "Ya pasó", como en el portal. Sin agregar pasos ni campos | Medio | S | Ninguno |
| Baja | Día cancelado invisible en el calendario del portal | El 21 cancelado aparece en Lista pero no en Calendario; el paciente puede creer que no existió | Marca discreta (tachado o borde gris) con texto accesible "cancelado" | Bajo | S | Ninguno |
| Después del piloto (pedido de Martín, 2026-12-18) | Comprobante de pago del paciente | El profesional cobra por transferencia y recibe los comprobantes sueltos por WhatsApp; después tiene que cruzar a mano quién pagó qué sesión o qué mes | Desde el portal, botón opcional "Subir comprobante" (foto o PDF) en el turno o en el total del mes, con 1–2 toques y sin campos obligatorios. En el panel aparece "Comprobante recibido" asociado al turno o al mes, y el profesional lo puede ver y marcar como cobrado. Se complementa con "Registro de cobro por sesión" (prioridad alta) | Alto | M | Alto: es un dato personal y financiero. Bucket de Storage privado con RLS, de modo que solo el paciente dueño sube y solo su profesional ve. Nunca URL pública: solo URL firmada de corta duración. Validar tipo y tamaño. Avisos sin monto ni archivo ("Tenés una novedad en TURNAPP"). Retención definida, por ejemplo borrar a los 12 meses o al dar de baja al paciente, con la cifra a decidir por Martín. Nada en logs. Límite gratuito de Storage de Supabase [VERIFICAR] |
| Media (antes del piloto si entra en 2c-2) | Alerta "Se vinculó un dispositivo" al canjear el link | El link sirve 30 días para vincular más dispositivos; si el WhatsApp se reenvía, un tercero puede vincular y, al sexto, desalojar al legítimo sin que nadie se entere. §4 ya lista la alerta "dispositivos vinculados", pero `canjear_link` no la crea | En cada canje, alerta in-app al profesional ("<Apellido> vinculó un dispositivo nuevo", sin datos clínicos) y en el portal "Tus dispositivos vinculados: n" con "Salir de los demás" solo si es fácil. No consumir el link: un paciente mayor abre primero en el navegador de WhatsApp y después en Chrome, o reinstala | Alto | S | Bajo: mejora la detección; el título no lleva datos clínicos |
| Baja | Cancelaciones por cambio de plan o bloqueo en el portal | `datos_portal` devuelve `cancelado_cambio_plan` y `cancelado_bloqueo`; un paciente de 70 años puede leer muchos "cancelados" tras un cambio de plan y asustarse | En la UI de 2c/5: `cancelado_cambio_plan` no se muestra (o "Ya no está en tu agenda"); `cancelado_bloqueo` y `cancelado_profesional` como "Lo canceló tu profesional", sin motivo | Medio | S | Ninguno |
| Media | Alias o CBU en el portal | El paciente ve honorario por turno pero no a dónde transferir; termina preguntando por WhatsApp | Mostrar el alias opcional de Configuración junto al total del mes, con "Copiar alias" (1 toque). Sin campo obligatorio | Alto | S | Bajo: dato financiero del profesional que él decide publicar |
| Media (v1.1) | Un dispositivo con avisos de varios dueños | Con la regla de N-28 (gana el último que registra el endpoint), un celular compartido pierde avisos: un paciente con dos profesionales en el mismo teléfono, la madre con dos hijos pacientes, o el profesional que prueba el portal en su propio celular | Que un endpoint pueda tener varios dueños (tabla de relación), con el envío agrupado por endpoint y sin mezclar textos entre consultorios. Hasta entonces: no reasignar el endpoint de un profesional a un paciente | Medio | M | Medio: un mismo aparato recibe avisos de dos consultorios; los textos ya van sin nombre ni datos clínicos (§4.8) |
| Baja | "Dashboard" en el admin | Anglicismo; el resto de la UI está en castellano | "Resumen" o "Números" (solo lo ve el Super Admin) | Bajo | S | Ninguno |
