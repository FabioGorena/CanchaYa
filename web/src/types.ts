// Tipos que devuelve la API (mismos nombres que los DTO de C#, en camelCase)

export type Rol = 'cliente' | 'admin' | 'empleado' | 'superadmin'

export interface Usuario {
  id: number
  nombre: string
  email: string
  telefono: string | null
  rol: Rol
  inasistencias: number
  fotoUrl: string | null
}

export interface AuthResponse {
  token: string
  expiraEn: string
  usuario: Usuario
}

export interface Deporte {
  id: number
  nombre: string
  icono: string
  color: string
}

export interface CanchaDeporte {
  deporteId: number
  deporte: string
  color: string
  precioBase: number
}

export interface Cancha {
  id: number
  padreId: number | null
  nombre: string
  superficie: string
  techada: boolean
  iluminacion: boolean
  posX: number
  posY: number
  ancho: number
  alto: number
  rotacion: number
  deportes: CanchaDeporte[]
}

export interface ComplejoDetalle {
  id: number
  nombre: string
  descripcion: string | null
  direccion: string
  latitud: number
  longitud: number
  telefono: string | null
  estado: string
  horasLimiteCancelacion: number
  porcentajeAdelanto: number
  qrPagoUrl: string | null
  plano: { imagenUrl: string | null; ancho: number; alto: number } | null
  canchas: Cancha[]
  fotos: string[]
  elementos: ElementoPlano[]
  fotoUrl: string | null
  calificacion: number | null
  numResenas: number
  resenas: Resena[]
  /** Horario del complejo por día (0 = domingo): abre con la primera cancha y cierra con la última. */
  horarios?: Horario[]
}

export interface BloqueHora { hora: string; inicio: string; fin: string; estado: 'libre' | 'ocupado' | 'pasado'; precio: number }

export interface Disponibilidad {
  canchaId: number
  abierto: boolean
  apertura: string | null
  cierre: string | null
  bloques: BloqueHora[]
}

export interface Resena {
  id: number
  usuario: string
  fotoUsuario: string | null
  puntuacion: number
  comentario: string | null
  fecha: string
  cancha: string
}

export interface ComplejoResumen {
  id: number
  nombre: string
  direccion: string
  latitud: number
  longitud: number
  estado: string
  precioDesde: number | null
  distanciaKm: number | null
  deportes: Deporte[]
  fotoUrl: string | null
  telefono: string | null
  calificacion: number | null
  resenas: number
}

export interface ComplejoPersonal {
  id: number
  nombre: string
  estado: string
  porcentajeAdelanto: number
  horasLimiteCancelacion: number
}

export type EstadoReserva = 'Pendiente' | 'Confirmada' | 'Completada' | 'Cancelada' | 'NoAsistio' | 'Expirada'

export interface Pago {
  id: number
  tipo: 'adelanto' | 'saldo' | 'reembolso'
  metodo: string
  monto: number
  estado: 'pendiente' | 'aprobado' | 'rechazado'
  comprobanteUrl: string | null
  fecha: string
}

export interface Reserva {
  id: number
  codigo: string
  estado: EstadoReserva
  complejoId: number
  complejo: string
  canchaId: number
  cancha: string
  deporteId: number
  deporte: string
  inicio: string
  fin: string
  total: number
  adelanto: number
  expiraEn: string | null
  origen: 'app' | 'manual'
  usuarioId: number
  cliente: string
  checkinEn: string | null
  pagos: Pago[]
  direccion: string
  latitud: number
  longitud: number
  telefonoComplejo: string | null
  puedeCalificar: boolean
  miPuntuacion: number | null
}

export interface Bloqueo {
  id: number
  canchaId: number
  cancha: string
  inicio: string
  fin: string
  motivo: string
  reservasCanceladas: number
  /** Horario apartado para un torneo: se libera desde el torneo, no desde aquí. */
  deTorneo?: boolean
}

export interface PagoPendiente {
  pagoId: number
  tipo: string
  monto: number
  comprobanteUrl: string | null
  fecha: string
  reserva: Reserva
}

export interface Alternativa {
  canchaId: number
  cancha: string
  inicio: string
  fin: string
}

export type TipoElemento = 'entrada' | 'parqueo' | 'banos' | 'cafeteria' | 'graderia' | 'vestuario' | 'recepcion' | 'area_verde' | 'juegos' | 'otro'

export interface ElementoPlano {
  id: number
  tipo: TipoElemento
  etiqueta: string | null
  posX: number
  posY: number
  ancho: number
  alto: number
  rotacion: number
}

export interface Horario { diaSemana: number; apertura: string; cierre: string }

export interface Tarifa { deporteId: number; diaSemana: number; horaInicio: string; horaFin: string; precioHora: number; aplicaFeriado: boolean }

export interface CanchaAdmin { cancha: Cancha; horarios: Horario[]; tarifas: Tarifa[]; reservasFuturas: number }

export interface Empleado { usuarioId: number; nombre: string; email: string; permiso: 'recepcion' | 'gestion' }

export interface Comision { id: number; codigo: string; cancha: string; inicio: string; base: number; porcentaje: number; monto: number; estado: 'pendiente' | 'liquidada' | 'anulada'; fecha: string }

export interface Liquidacion { id: number; complejoId: number; complejo: string; desde: string; hasta: string; reservas: number; total: number; estado: 'pendiente' | 'en_revision' | 'pagada'; venceEn: string; vencida: boolean; comprobanteUrl: string | null; pagadaEn: string | null }

export interface CuentaComplejo { porcentaje: number; porLiquidar: number; reservasPorLiquidar: number; adeudado: number; tieneVencidas: boolean; qrPlataforma: string | null; diasParaPagar: number; comisiones: Comision[]; liquidaciones: Liquidacion[] }

export interface CuentaFila { complejoId: number; complejo: string; estado: string; porcentaje: number; porLiquidar: number; reservasPorLiquidar: number; adeudado: number; tieneVencidas: boolean; enRevision: number }

export interface CobrosResumen { totalPorLiquidar: number; totalAdeudado: number; cobradoEsteMes: number; complejos: CuentaFila[]; porRevisar: Liquidacion[] }

export interface Parametros { comisionDefecto: number; diasParaPagar: number; qrPlataforma: string | null }

export interface Reporte {
  desde: string; hasta: string
  resumen: { reservas: number; ingresos: number; ticketPromedio: number; ocupacion: number; cancelaciones: number; inasistencias: number; porcentajeApp: number }
  porDia: { fecha: string; reservas: number; ingresos: number }[]
  porCancha: { canchaId: number; cancha: string; horasReservadas: number; horasAbiertas: number; ocupacion: number; ingresos: number }[]
  porHora: { hora: number; reservas: number }[]
  horasPico: number[]; horasMuertas: number[]
  porDeporte: { nombre: string; reservas: number; ingresos: number }[]
  clientes: { cliente: string; reservas: number; gastado: number; inasistencias: number; cancelaciones: number }[]
}
