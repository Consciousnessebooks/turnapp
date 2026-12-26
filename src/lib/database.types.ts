
export type Json = string | number | boolean | null | { [key: string]: Json | undefined } | Json[]

export type Database = {
  
  "graphql_public": {
          Tables: {
            [_ in never]: never
          }
          Views: {
            [_ in never]: never
          }
          Functions: {
            "graphql":
{ Args: { "extensions"?: Json,"operationName"?: string,"query"?: string,"variables"?: Json }; Returns: Json
                           }
          }
          Enums: {
            [_ in never]: never
          }
          CompositeTypes: {
            [_ in never]: never
          }
        },"public": {
          Tables: {
            "aceptaciones_legales": {
                  Row: {
                    "aceptado": string,"documento": string,"id": string,"paciente_id": string | null,"profesional_id": string,"version": string
                  }
                  ComputedFields: never
                  Insert: {
                    "aceptado"?: string,"documento": string,"id"?: string,"paciente_id"?: string | null,"profesional_id": string,"version": string
                  }
                  Update: {
                    "aceptado"?: string,"documento"?: string,"id"?: string,"paciente_id"?: string | null,"profesional_id"?: string,"version"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "aceptaciones_legales_paciente_fkey"
      columns: ["paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "pacientes"
      referencedColumns: ["id","profesional_id"]
    },{
      foreignKeyName: "aceptaciones_legales_profesional_id_fkey"
      columns: ["profesional_id"]
isOneToOne: false
      referencedRelation: "profesionales"
      referencedColumns: ["id"]
    }
                  ]
                },"admin_log": {
                  Row: {
                    "accion": string,"admin_user_id": string | null,"creado": string,"detalle": NonNullable<Json>,"entidad": string,"entidad_id": string | null,"id": number
                  }
                  ComputedFields: never
                  Insert: {
                    "accion": string,"admin_user_id"?: string | null,"creado"?: string,"detalle"?: NonNullable<Json>,"entidad": string,"entidad_id"?: string | null,"id"?: never
                  }
                  Update: {
                    "accion"?: string,"admin_user_id"?: string | null,"creado"?: string,"detalle"?: NonNullable<Json>,"entidad"?: string,"entidad_id"?: string | null,"id"?: never
                  }
                  Relationships: [
                    
                  ]
                },"alertas": {
                  Row: {
                    "creada": string,"detalle": string | null,"id": string,"leida": string | null,"paciente_id": string | null,"profesional_id": string | null,"tipo": string,"titulo": string,"turno_id": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "creada"?: string,"detalle"?: string | null,"id"?: string,"leida"?: string | null,"paciente_id"?: string | null,"profesional_id"?: string | null,"tipo": string,"titulo": string,"turno_id"?: string | null
                  }
                  Update: {
                    "creada"?: string,"detalle"?: string | null,"id"?: string,"leida"?: string | null,"paciente_id"?: string | null,"profesional_id"?: string | null,"tipo"?: string,"titulo"?: string,"turno_id"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "alertas_paciente_fkey"
      columns: ["paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "pacientes"
      referencedColumns: ["id","profesional_id"]
    },{
      foreignKeyName: "alertas_profesional_id_fkey"
      columns: ["profesional_id"]
isOneToOne: false
      referencedRelation: "profesionales"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "alertas_turno_fkey"
      columns: ["turno_id","profesional_id"]
isOneToOne: false
      referencedRelation: "turnos"
      referencedColumns: ["id","profesional_id"]
    }
                  ]
                },"bloqueos": {
                  Row: {
                    "creado": string,"fin": string,"id": string,"inicio": string,"mensaje": string | null,"profesional_id": string,"tipo": string
                  }
                  ComputedFields: never
                  Insert: {
                    "creado"?: string,"fin": string,"id"?: string,"inicio": string,"mensaje"?: string | null,"profesional_id": string,"tipo": string
                  }
                  Update: {
                    "creado"?: string,"fin"?: string,"id"?: string,"inicio"?: string,"mensaje"?: string | null,"profesional_id"?: string,"tipo"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "bloqueos_profesional_id_fkey"
      columns: ["profesional_id"]
isOneToOne: false
      referencedRelation: "profesionales"
      referencedColumns: ["id"]
    }
                  ]
                },"conflictos_agenda": {
                  Row: {
                    "creado": string,"fecha_ocurrencia": string,"id": string,"motivo": string,"paciente_id": string,"profesional_id": string,"recurrencia_id": string | null,"resuelto": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "creado"?: string,"fecha_ocurrencia": string,"id"?: string,"motivo": string,"paciente_id": string,"profesional_id": string,"recurrencia_id"?: string | null,"resuelto"?: string | null
                  }
                  Update: {
                    "creado"?: string,"fecha_ocurrencia"?: string,"id"?: string,"motivo"?: string,"paciente_id"?: string,"profesional_id"?: string,"recurrencia_id"?: string | null,"resuelto"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "conflictos_agenda_paciente_fkey"
      columns: ["paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "pacientes"
      referencedColumns: ["id","profesional_id"]
    },{
      foreignKeyName: "conflictos_agenda_recurrencia_fkey"
      columns: ["recurrencia_id","paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "recurrencias"
      referencedColumns: ["id","paciente_id","profesional_id"]
    }
                  ]
                },"feriados": {
                  Row: {
                    "cargado": string,"fecha": string,"fuente_url": string | null,"nombre": string,"tipo": string,"verificado": boolean
                  }
                  ComputedFields: never
                  Insert: {
                    "cargado"?: string,"fecha": string,"fuente_url"?: string | null,"nombre": string,"tipo": string,"verificado"?: boolean
                  }
                  Update: {
                    "cargado"?: string,"fecha"?: string,"fuente_url"?: string | null,"nombre"?: string,"tipo"?: string,"verificado"?: boolean
                  }
                  Relationships: [
                    
                  ]
                },"horarios_atencion": {
                  Row: {
                    "desde": string,"dia_semana": number,"hasta": string,"id": string,"profesional_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "desde": string,"dia_semana": number,"hasta": string,"id"?: string,"profesional_id": string
                  }
                  Update: {
                    "desde"?: string,"dia_semana"?: number,"hasta"?: string,"id"?: string,"profesional_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "horarios_atencion_profesional_id_fkey"
      columns: ["profesional_id"]
isOneToOne: false
      referencedRelation: "profesionales"
      referencedColumns: ["id"]
    }
                  ]
                },"intentos_vinculacion": {
                  Row: {
                    "creado": string,"exito": boolean,"id": number,"ip_hmac": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "creado"?: string,"exito": boolean,"id"?: never,"ip_hmac"?: string | null
                  }
                  Update: {
                    "creado"?: string,"exito"?: boolean,"id"?: never,"ip_hmac"?: string | null
                  }
                  Relationships: [
                    
                  ]
                },"notificaciones": {
                  Row: {
                    "creada_en": string,"cuerpo": string,"dedupe_key": string,"destinatario": string,"estado": string,"expira_en": string,"id": string,"intentos": number,"paciente_id": string | null,"prioridad": number,"profesional_id": string,"proximo_intento": string,"recibida_en": string | null,"reclamada_en": string | null,"terminada_en": string | null,"tipo": string,"titulo": string,"turno_id": string | null,"url": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "creada_en"?: string,"cuerpo": string,"dedupe_key": string,"destinatario": string,"estado"?: string,"expira_en": string,"id"?: string,"intentos"?: number,"paciente_id"?: string | null,"prioridad"?: number,"profesional_id": string,"proximo_intento"?: string,"recibida_en"?: string | null,"reclamada_en"?: string | null,"terminada_en"?: string | null,"tipo": string,"titulo": string,"turno_id"?: string | null,"url"?: string | null
                  }
                  Update: {
                    "creada_en"?: string,"cuerpo"?: string,"dedupe_key"?: string,"destinatario"?: string,"estado"?: string,"expira_en"?: string,"id"?: string,"intentos"?: number,"paciente_id"?: string | null,"prioridad"?: number,"profesional_id"?: string,"proximo_intento"?: string,"recibida_en"?: string | null,"reclamada_en"?: string | null,"terminada_en"?: string | null,"tipo"?: string,"titulo"?: string,"turno_id"?: string | null,"url"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "notificaciones_paciente_fkey"
      columns: ["paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "pacientes"
      referencedColumns: ["id","profesional_id"]
    },{
      foreignKeyName: "notificaciones_profesional_id_fkey"
      columns: ["profesional_id"]
isOneToOne: false
      referencedRelation: "profesionales"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "notificaciones_turno_fkey"
      columns: ["turno_id","profesional_id"]
isOneToOne: false
      referencedRelation: "turnos"
      referencedColumns: ["id","profesional_id"]
    }
                  ]
                },"paciente_accesos": {
                  Row: {
                    "creado": string,"id": string,"origen": string,"paciente_id": string,"profesional_id": string,"revocado": string | null,"token_hash": string,"ultimo_uso": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "creado"?: string,"id"?: string,"origen": string,"paciente_id": string,"profesional_id": string,"revocado"?: string | null,"token_hash": string,"ultimo_uso"?: string | null
                  }
                  Update: {
                    "creado"?: string,"id"?: string,"origen"?: string,"paciente_id"?: string,"profesional_id"?: string,"revocado"?: string | null,"token_hash"?: string,"ultimo_uso"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "paciente_accesos_paciente_fkey"
      columns: ["paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "pacientes"
      referencedColumns: ["id","profesional_id"]
    }
                  ]
                },"paciente_notas": {
                  Row: {
                    "actualizado": string,"creado": string,"id": string,"paciente_id": string,"profesional_id": string,"texto": string
                  }
                  ComputedFields: never
                  Insert: {
                    "actualizado"?: string,"creado"?: string,"id"?: string,"paciente_id": string,"profesional_id": string,"texto": string
                  }
                  Update: {
                    "actualizado"?: string,"creado"?: string,"id"?: string,"paciente_id"?: string,"profesional_id"?: string,"texto"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "paciente_notas_paciente_fkey"
      columns: ["paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "pacientes"
      referencedColumns: ["id","profesional_id"]
    }
                  ]
                },"pacientes": {
                  Row: {
                    "activo": boolean,"actualizado": string,"apellido": string,"creado": string,"duracion_min": number | null,"email": string | null,"honorario": number,"id": string,"link_videollamada": string | null,"modalidad": string | null,"nombre": string,"nombre_tutor": string | null,"profesional_id": string,"telefono": string | null,"telefono_anterior": string | null,"telefono_cambiado": string | null,"telefono_tutor": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "activo"?: boolean,"actualizado"?: string,"apellido": string,"creado"?: string,"duracion_min"?: number | null,"email"?: string | null,"honorario"?: number,"id"?: string,"link_videollamada"?: string | null,"modalidad"?: string | null,"nombre": string,"nombre_tutor"?: string | null,"profesional_id": string,"telefono"?: string | null,"telefono_anterior"?: string | null,"telefono_cambiado"?: string | null,"telefono_tutor"?: string | null
                  }
                  Update: {
                    "activo"?: boolean,"actualizado"?: string,"apellido"?: string,"creado"?: string,"duracion_min"?: number | null,"email"?: string | null,"honorario"?: number,"id"?: string,"link_videollamada"?: string | null,"modalidad"?: string | null,"nombre"?: string,"nombre_tutor"?: string | null,"profesional_id"?: string,"telefono"?: string | null,"telefono_anterior"?: string | null,"telefono_cambiado"?: string | null,"telefono_tutor"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "pacientes_profesional_id_fkey"
      columns: ["profesional_id"]
isOneToOne: false
      referencedRelation: "profesionales"
      referencedColumns: ["id"]
    }
                  ]
                },"profesionales": {
                  Row: {
                    "activo": boolean,"actualizado": string,"anticipacion_cancelacion_horas": number,"apellido": string,"aviso_dia_anterior": boolean,"creado": string,"direccion": string | null,"duracion_min": number,"email": string,"especialidad": string | null,"feriados_modo": string,"feriados_no_laborables": boolean,"honorario": number,"id": string,"limite": number | null,"minutos_pre_sesion": number,"mostrar_nombre_en_avisos": boolean,"nombre": string,"nombre_consultorio": string | null,"onboarding_completado": boolean,"plan": string,"telefono": string | null,"user_id": string | null,"zona_horaria": string
                  }
                  ComputedFields: never
                  Insert: {
                    "activo"?: boolean,"actualizado"?: string,"anticipacion_cancelacion_horas"?: number,"apellido": string,"aviso_dia_anterior"?: boolean,"creado"?: string,"direccion"?: string | null,"duracion_min"?: number,"email": string,"especialidad"?: string | null,"feriados_modo"?: string,"feriados_no_laborables"?: boolean,"honorario"?: number,"id"?: string,"limite"?: number | null,"minutos_pre_sesion"?: number,"mostrar_nombre_en_avisos"?: boolean,"nombre": string,"nombre_consultorio"?: string | null,"onboarding_completado"?: boolean,"plan"?: string,"telefono"?: string | null,"user_id"?: string | null,"zona_horaria"?: string
                  }
                  Update: {
                    "activo"?: boolean,"actualizado"?: string,"anticipacion_cancelacion_horas"?: number,"apellido"?: string,"aviso_dia_anterior"?: boolean,"creado"?: string,"direccion"?: string | null,"duracion_min"?: number,"email"?: string,"especialidad"?: string | null,"feriados_modo"?: string,"feriados_no_laborables"?: boolean,"honorario"?: number,"id"?: string,"limite"?: number | null,"minutos_pre_sesion"?: number,"mostrar_nombre_en_avisos"?: boolean,"nombre"?: string,"nombre_consultorio"?: string | null,"onboarding_completado"?: boolean,"plan"?: string,"telefono"?: string | null,"user_id"?: string | null,"zona_horaria"?: string
                  }
                  Relationships: [
                    
                  ]
                },"push_log": {
                  Row: {
                    "creado": string,"http_status": number | null,"id": number,"intento": number,"latencia_ms": number | null,"motivo": string | null,"notificacion_id": string,"servicio": string | null,"suscripcion_id": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "creado"?: string,"http_status"?: number | null,"id"?: never,"intento": number,"latencia_ms"?: number | null,"motivo"?: string | null,"notificacion_id": string,"servicio"?: string | null,"suscripcion_id"?: string | null
                  }
                  Update: {
                    "creado"?: string,"http_status"?: number | null,"id"?: never,"intento"?: number,"latencia_ms"?: number | null,"motivo"?: string | null,"notificacion_id"?: string,"servicio"?: string | null,"suscripcion_id"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "push_log_notificacion_id_fkey"
      columns: ["notificacion_id"]
isOneToOne: false
      referencedRelation: "notificaciones"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "push_log_suscripcion_id_fkey"
      columns: ["suscripcion_id"]
isOneToOne: false
      referencedRelation: "suscripciones_push"
      referencedColumns: ["id"]
    }
                  ]
                },"recurrencias": {
                  Row: {
                    "ancla": string,"creada": string,"dia_semana": number,"duracion_min": number | null,"hora_local": string,"id": string,"intervalo_semanas": number | null,"ordinal": number | null,"paciente_id": string,"profesional_id": string,"semanas": (number)[] | null,"tipo": string,"vigente_desde": string,"vigente_hasta": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "ancla": string,"creada"?: string,"dia_semana": number,"duracion_min"?: number | null,"hora_local": string,"id"?: string,"intervalo_semanas"?: number | null,"ordinal"?: number | null,"paciente_id": string,"profesional_id": string,"semanas"?: (number)[] | null,"tipo": string,"vigente_desde": string,"vigente_hasta"?: string | null
                  }
                  Update: {
                    "ancla"?: string,"creada"?: string,"dia_semana"?: number,"duracion_min"?: number | null,"hora_local"?: string,"id"?: string,"intervalo_semanas"?: number | null,"ordinal"?: number | null,"paciente_id"?: string,"profesional_id"?: string,"semanas"?: (number)[] | null,"tipo"?: string,"vigente_desde"?: string,"vigente_hasta"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "recurrencias_paciente_fkey"
      columns: ["paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "pacientes"
      referencedColumns: ["id","profesional_id"]
    }
                  ]
                },"respuestas_feriado": {
                  Row: {
                    "bloqueo_id": string | null,"creada": string,"fecha": string,"id": string,"preguntas_enviadas": number,"profesional_id": string,"respondida": string | null,"respuesta": string
                  }
                  ComputedFields: never
                  Insert: {
                    "bloqueo_id"?: string | null,"creada"?: string,"fecha": string,"id"?: string,"preguntas_enviadas"?: number,"profesional_id": string,"respondida"?: string | null,"respuesta"?: string
                  }
                  Update: {
                    "bloqueo_id"?: string | null,"creada"?: string,"fecha"?: string,"id"?: string,"preguntas_enviadas"?: number,"profesional_id"?: string,"respondida"?: string | null,"respuesta"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "respuestas_feriado_bloqueo_fkey"
      columns: ["bloqueo_id","profesional_id"]
isOneToOne: false
      referencedRelation: "bloqueos"
      referencedColumns: ["id","profesional_id"]
    },{
      foreignKeyName: "respuestas_feriado_fecha_fkey"
      columns: ["fecha"]
isOneToOne: false
      referencedRelation: "feriados"
      referencedColumns: ["fecha"]
    },{
      foreignKeyName: "respuestas_feriado_profesional_id_fkey"
      columns: ["profesional_id"]
isOneToOne: false
      referencedRelation: "profesionales"
      referencedColumns: ["id"]
    }
                  ]
                },"super_admin": {
                  Row: {
                    "creado": string,"user_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "creado"?: string,"user_id": string
                  }
                  Update: {
                    "creado"?: string,"user_id"?: string
                  }
                  Relationships: [
                    
                  ]
                },"suscripciones_push": {
                  Row: {
                    "acceso_id": string | null,"activa": boolean,"auth": string,"creada": string,"endpoint": string,"fallos_consecutivos": number,"id": string,"p256dh": string,"paciente_id": string | null,"plataforma": string | null,"profesional_id": string,"ultimo_ok": string | null,"ultimo_visto": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "acceso_id"?: string | null,"activa"?: boolean,"auth": string,"creada"?: string,"endpoint": string,"fallos_consecutivos"?: number,"id"?: string,"p256dh": string,"paciente_id"?: string | null,"plataforma"?: string | null,"profesional_id": string,"ultimo_ok"?: string | null,"ultimo_visto"?: string | null
                  }
                  Update: {
                    "acceso_id"?: string | null,"activa"?: boolean,"auth"?: string,"creada"?: string,"endpoint"?: string,"fallos_consecutivos"?: number,"id"?: string,"p256dh"?: string,"paciente_id"?: string | null,"plataforma"?: string | null,"profesional_id"?: string,"ultimo_ok"?: string | null,"ultimo_visto"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "suscripciones_push_acceso_fkey"
      columns: ["acceso_id","paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "paciente_accesos"
      referencedColumns: ["id","paciente_id","profesional_id"]
    },{
      foreignKeyName: "suscripciones_push_paciente_fkey"
      columns: ["paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "pacientes"
      referencedColumns: ["id","profesional_id"]
    },{
      foreignKeyName: "suscripciones_push_profesional_id_fkey"
      columns: ["profesional_id"]
isOneToOne: false
      referencedRelation: "profesionales"
      referencedColumns: ["id"]
    }
                  ]
                },"turnos": {
                  Row: {
                    "actualizado": string,"ajustado_dst": boolean,"creado": string,"estado": string,"fecha_ocurrencia": string | null,"fin": string,"honorario": number,"id": string,"inicio": string,"movido_desde": string | null,"origen": string,"paciente_id": string,"profesional_id": string,"recurrencia_id": string | null
                  }
                  ComputedFields: never
                  Insert: {
                    "actualizado"?: string,"ajustado_dst"?: boolean,"creado"?: string,"estado"?: string,"fecha_ocurrencia"?: string | null,"fin": string,"honorario": number,"id"?: string,"inicio": string,"movido_desde"?: string | null,"origen": string,"paciente_id": string,"profesional_id": string,"recurrencia_id"?: string | null
                  }
                  Update: {
                    "actualizado"?: string,"ajustado_dst"?: boolean,"creado"?: string,"estado"?: string,"fecha_ocurrencia"?: string | null,"fin"?: string,"honorario"?: number,"id"?: string,"inicio"?: string,"movido_desde"?: string | null,"origen"?: string,"paciente_id"?: string,"profesional_id"?: string,"recurrencia_id"?: string | null
                  }
                  Relationships: [
                    {
      foreignKeyName: "turnos_paciente_fkey"
      columns: ["paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "pacientes"
      referencedColumns: ["id","profesional_id"]
    },{
      foreignKeyName: "turnos_recurrencia_fkey"
      columns: ["recurrencia_id","paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "recurrencias"
      referencedColumns: ["id","paciente_id","profesional_id"]
    }
                  ]
                },"turnos_eventos": {
                  Row: {
                    "acceso_id": string | null,"actor": string,"antes": Json | null,"creado": string,"despues": Json | null,"evento": string,"id": number,"profesional_id": string,"turno_id": string
                  }
                  ComputedFields: never
                  Insert: {
                    "acceso_id"?: string | null,"actor": string,"antes"?: Json | null,"creado"?: string,"despues"?: Json | null,"evento": string,"id"?: never,"profesional_id": string,"turno_id": string
                  }
                  Update: {
                    "acceso_id"?: string | null,"actor"?: string,"antes"?: Json | null,"creado"?: string,"despues"?: Json | null,"evento"?: string,"id"?: never,"profesional_id"?: string,"turno_id"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "turnos_eventos_acceso_fkey"
      columns: ["acceso_id"]
isOneToOne: false
      referencedRelation: "paciente_accesos"
      referencedColumns: ["id"]
    },{
      foreignKeyName: "turnos_eventos_turno_fkey"
      columns: ["turno_id","profesional_id"]
isOneToOne: false
      referencedRelation: "turnos"
      referencedColumns: ["id","profesional_id"]
    }
                  ]
                },"vinculaciones_pendientes": {
                  Row: {
                    "aprobada": string | null,"canjeada": string | null,"codigo_hash": string,"creada": string,"expira": string,"id": string,"paciente_id": string | null,"profesional_id": string | null,"secreto_hash": string
                  }
                  ComputedFields: never
                  Insert: {
                    "aprobada"?: string | null,"canjeada"?: string | null,"codigo_hash": string,"creada"?: string,"expira": string,"id"?: string,"paciente_id"?: string | null,"profesional_id"?: string | null,"secreto_hash": string
                  }
                  Update: {
                    "aprobada"?: string | null,"canjeada"?: string | null,"codigo_hash"?: string,"creada"?: string,"expira"?: string,"id"?: string,"paciente_id"?: string | null,"profesional_id"?: string | null,"secreto_hash"?: string
                  }
                  Relationships: [
                    {
      foreignKeyName: "vinculaciones_pendientes_paciente_fkey"
      columns: ["paciente_id","profesional_id"]
isOneToOne: false
      referencedRelation: "pacientes"
      referencedColumns: ["id","profesional_id"]
    }
                  ]
                }
          }
          Views: {
            "v_turnos_hoy": {
                  Row: {
                    "estado": string,"fin": string,"honorario": number,"id": string,"inicio": string,"origen": string,"paciente_id": string,"recurrencia_id": string | null
                  }
                  ComputedFields: never
                  Relationships: [
                    
                  ]
                }
          }
          Functions: {
            "admin_dashboard":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"admin_plataforma":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"admin_profesionales":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"admin_reactivar_profesional":
{ Args: { "p_profesional_id": string }; Returns: Json
                           },
"admin_resumen_profesional":
{ Args: { "p_profesional_id": string }; Returns: Json
                           },
"admin_suspender_profesional":
{ Args: { "p_profesional_id": string }; Returns: Json
                           },
"agregar_extra":
{ Args: { "p_duracion_min"?: number,"p_fecha": string,"p_honorario"?: number,"p_hora": string,"p_paciente_id": string }; Returns: string
                           },
"alta_paciente":
{ Args: { "p_paciente": Json,"p_primera"?: string,"p_primera_hora"?: string,"p_series"?: Json }; Returns: Json
                           },
"aplicar_cambio_plan":
{ Args: { "p_desde"?: string,"p_nuevo_plan": Json,"p_paciente_id": string,"p_recurrencia_id"?: string }; Returns: Json
                           },
"aprobar_vinculacion":
{ Args: { "p_codigo": string,"p_paciente_id": string }; Returns: Json
                           },
"borrar_bloqueo":
{ Args: { "p_bloqueo_id": string }; Returns: Json
                           },
"cambiar_honorario":
{ Args: { "p_avisar"?: boolean,"p_desde": string,"p_honorario": number,"p_paciente_id": string }; Returns: number
                           },
"cancelar_turno":
{ Args: { "p_turno_id": string }; Returns: Json
                           },
"crear_bloqueo":
{ Args: { "p_desde": string,"p_hasta"?: string,"p_hora_desde"?: string,"p_hora_hasta"?: string,"p_mensaje"?: string,"p_tipo": string }; Returns: Json
                           },
"dar_de_baja_paciente":
{ Args: { "p_paciente_id": string }; Returns: Json
                           },
"generar_turnos":
{ Args: { "p_hasta"?: string,"p_profesional_id": string }; Returns: {
              "conflictos": number,"creados": number
            }[]
                           },
"guardar_horario_atencion":
{ Args: { "p_horario": Json }; Returns: number
                           },
"marcar_asistencia":
{ Args: { "p_estado": string,"p_turno_id": string }; Returns: undefined
                           },
"mover_turno":
{ Args: { "p_fecha": string,"p_hora": string,"p_turno_id": string }; Returns: Json
                           },
"ping":
{ Args: Record<PropertyKey, never>; Returns: Json
                           },
"portal_aprobar_vinculacion":
{ Args: { "p_codigo": string,"p_ip"?: unknown,"p_token": string }; Returns: Json
                           },
"portal_cancelar":
{ Args: { "p_token": string,"p_turno_id": string }; Returns: Json
                           },
"portal_canjear_link":
{ Args: { "p_token": string }; Returns: Json
                           },
"portal_confirmar_recepcion":
{ Args: { "p_notificacion_id": string,"p_token": string }; Returns: undefined
                           },
"portal_editar_telefono":
{ Args: { "p_telefono": string,"p_token": string }; Returns: Json
                           },
"portal_guardar_suscripcion":
{ Args: { "p_auth": string,"p_endpoint": string,"p_p256dh": string,"p_plataforma"?: string,"p_token": string }; Returns: Json
                           },
"portal_ics":
{ Args: { "p_token": string }; Returns: Json
                           },
"portal_registrar_privacidad":
{ Args: { "p_token": string,"p_version": string }; Returns: undefined
                           },
"portal_salir":
{ Args: { "p_token": string }; Returns: undefined
                           },
"portal_token_ics":
{ Args: { "p_token": string }; Returns: Json
                           },
"portal_ver":
{ Args: { "p_token": string }; Returns: Json
                           },
"portal_vinculacion_canjear":
{ Args: { "p_secreto": string }; Returns: Json
                           },
"portal_vinculacion_iniciar":
{ Args: { "p_secreto": string }; Returns: Json
                           },
"profesional_vista_portal":
{ Args: { "p_paciente_id": string }; Returns: Json
                           },
"proponer_cambio_plan":
{ Args: { "p_desde"?: string,"p_nuevo_plan": Json,"p_paciente_id": string,"p_recurrencia_id"?: string }; Returns: Json
                           },
"reactivar_paciente":
{ Args: { "p_paciente_id": string }; Returns: undefined
                           },
"reenviar_acceso":
{ Args: { "p_paciente_id": string }; Returns: Json
                           },
"resolver_conflicto":
{ Args: { "p_accion": string,"p_conflicto_id": string,"p_fecha"?: string,"p_hora"?: string }; Returns: Json
                           },
"responder_feriado":
{ Args: { "p_fecha": string,"p_respuesta": string }; Returns: Json
                           },
"resumen_mes":
{ Args: { "p_mes": string,"p_paciente_id": string }; Returns: Json
                           },
"sugerir_huecos":
{ Args: { "p_cantidad"?: number,"p_duracion_min"?: number,"p_fecha": string,"p_hora": string }; Returns: Json
                           },
"vista_previa_bloqueo":
{ Args: { "p_desde": string,"p_hasta"?: string,"p_hora_desde"?: string,"p_hora_hasta"?: string,"p_tipo": string }; Returns: {
              "cobertura": string,"fin": string,"inicio": string,"paciente_id": string,"turno_id": string
            }[]
                           }
          }
          Enums: {
            [_ in never]: never
          }
          CompositeTypes: {
            [_ in never]: never
          }
        }
}

type DatabaseWithoutInternals = Omit<Database, '__InternalSupabase'>

type DefaultSchema = DatabaseWithoutInternals[Extract<keyof Database, "public">]

export type Tables<
  DefaultSchemaTableNameOrOptions extends
    | keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
        DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? (DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"] &
      DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Views"])[TableName] extends {
      Row: infer R
    }
    ? R
    : never
  : DefaultSchemaTableNameOrOptions extends keyof (DefaultSchema["Tables"] & DefaultSchema["Views"])
  ? (DefaultSchema["Tables"] & DefaultSchema["Views"])[DefaultSchemaTableNameOrOptions] extends {
      Row: infer R
    }
    ? R
    : never
  : never

export type TablesInsert<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Insert: infer I
    }
    ? I
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Insert: infer I
    }
    ? I
    : never
  : never

export type TablesUpdate<
  DefaultSchemaTableNameOrOptions extends
    | keyof DefaultSchema["Tables"]
    | { schema: keyof DatabaseWithoutInternals },
  TableName extends DefaultSchemaTableNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"]
    : never = never
> = DefaultSchemaTableNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaTableNameOrOptions["schema"]]["Tables"][TableName] extends {
      Update: infer U
    }
    ? U
    : never
  : DefaultSchemaTableNameOrOptions extends keyof DefaultSchema["Tables"]
  ? DefaultSchema["Tables"][DefaultSchemaTableNameOrOptions] extends {
      Update: infer U
    }
    ? U
    : never
  : never

export type Enums<
  DefaultSchemaEnumNameOrOptions extends
    | keyof DefaultSchema["Enums"]
    | { schema: keyof DatabaseWithoutInternals },
  EnumName extends DefaultSchemaEnumNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"]
    : never = never
> = DefaultSchemaEnumNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[DefaultSchemaEnumNameOrOptions["schema"]]["Enums"][EnumName]
  : DefaultSchemaEnumNameOrOptions extends keyof DefaultSchema["Enums"]
  ? DefaultSchema["Enums"][DefaultSchemaEnumNameOrOptions]
  : never

export type CompositeTypes<
  PublicCompositeTypeNameOrOptions extends
    | keyof DefaultSchema["CompositeTypes"]
    | { schema: keyof DatabaseWithoutInternals },
  CompositeTypeName extends PublicCompositeTypeNameOrOptions extends {
    schema: keyof DatabaseWithoutInternals
  }
    ? keyof DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"]
    : never = never
> = PublicCompositeTypeNameOrOptions extends { schema: keyof DatabaseWithoutInternals }
  ? DatabaseWithoutInternals[PublicCompositeTypeNameOrOptions["schema"]]["CompositeTypes"][CompositeTypeName]
  : PublicCompositeTypeNameOrOptions extends keyof DefaultSchema["CompositeTypes"]
  ? DefaultSchema["CompositeTypes"][PublicCompositeTypeNameOrOptions]
  : never

export const Constants = {
  "graphql_public": {
          Enums: {
            
          }
        },"public": {
          Enums: {
            
          }
        }
} as const
