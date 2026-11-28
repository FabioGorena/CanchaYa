import { HubConnectionBuilder, HubConnectionState, LogLevel, type HubConnection } from '@microsoft/signalr'
import { useEffect, useRef } from 'react'
import { token } from './api'

/** Lo que manda la API cuando algo cambia. La pantalla recarga solo lo suyo. */
export type Cambio = { tipo: 'reservas' | 'pagos' | 'catalogo' | 'cuenta' | 'cobros' | 'notificaciones' | 'torneos'; complejoId: number | null }

let conexion: HubConnection | null = null
let iniciando: Promise<void> | null = null
const oyentes = new Set<(c: Cambio) => void>()
const seguidos = new Map<number, number>() // complejo → cuántas pantallas lo escuchan

function conectar() {
  if (conexion) return
  conexion = new HubConnectionBuilder()
    .withUrl('/hub', { accessTokenFactory: () => token.get() ?? '' })
    .withAutomaticReconnect([0, 2000, 5000, 10000, 20000])
    .configureLogging(LogLevel.Warning)
    .build()
  conexion.on('cambio', (c: Cambio) => oyentes.forEach(f => f(c)))
  // Al reconectar se vuelven a pedir los complejos y se avisa para recargar lo que se perdió
  conexion.onreconnected(async () => {
    for (const id of seguidos.keys()) await conexion!.invoke('Seguir', id).catch(() => {})
    oyentes.forEach(f => f({ tipo: 'reservas', complejoId: null }))
  })
  iniciando = conexion.start().catch(() => { conexion = null })
}

async function seguir(id: number) {
  seguidos.set(id, (seguidos.get(id) ?? 0) + 1)
  conectar()
  await iniciando
  if (conexion?.state === HubConnectionState.Connected) await conexion.invoke('Seguir', id).catch(() => {})
}

function dejar(id: number) {
  const n = (seguidos.get(id) ?? 1) - 1
  if (n > 0) { seguidos.set(id, n); return }
  seguidos.delete(id)
  if (conexion?.state === HubConnectionState.Connected) conexion.invoke('Dejar', id).catch(() => {})
}

export function cerrarTiempoReal() {
  seguidos.clear()
  conexion?.stop().catch(() => {})
  conexion = null
}

/**
 * Llama a `alCambiar` cuando llega un cambio de los tipos indicados (del complejo indicado, o propios del usuario).
 * Agrupa ráfagas de avisos en una sola recarga.
 */
export function useCambios(complejoId: number | null | undefined, tipos: Cambio['tipo'][], alCambiar: () => void) {
  const cb = useRef(alCambiar)
  cb.current = alCambiar
  const clave = tipos.join(',')
  useEffect(() => {
    if (!token.get()) return
    let espera: ReturnType<typeof setTimeout> | undefined
    const oyente = (c: Cambio) => {
      if (!clave.split(',').includes(c.tipo)) return
      if (c.complejoId != null && complejoId != null && c.complejoId !== complejoId) return
      clearTimeout(espera)
      espera = setTimeout(() => cb.current(), 250)
    }
    oyentes.add(oyente)
    if (complejoId) seguir(complejoId)
    else conectar()
    return () => { oyentes.delete(oyente); clearTimeout(espera); if (complejoId) dejar(complejoId) }
  }, [complejoId, clave])
}
