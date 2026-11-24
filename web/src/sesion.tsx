import { createContext, useCallback, useContext, useEffect, useState, type ReactNode } from 'react'
import { api, token } from './api'
import type { AuthResponse, ComplejoPersonal, Usuario } from './types'
import { cerrarTiempoReal } from './tiempoReal'

interface Sesion {
  usuario: Usuario | null
  cargando: boolean
  entrar: (email: string, password: string) => Promise<Usuario>
  salir: () => void
  complejos: ComplejoPersonal[]
  complejoId: number | null
  elegirComplejo: (id: number) => void
  recargarComplejos: () => Promise<void>
}

const Ctx = createContext<Sesion | null>(null)
const CLAVE_COMPLEJO = 'cy_complejo'

export function SesionProvider({ children }: { children: ReactNode }) {
  const [usuario, setUsuario] = useState<Usuario | null>(null)
  const [cargando, setCargando] = useState(true)
  const [complejos, setComplejos] = useState<ComplejoPersonal[]>([])
  const [complejoId, setComplejoId] = useState<number | null>(() => Number(localStorage.getItem(CLAVE_COMPLEJO)) || null)

  const recargarComplejos = useCallback(async () => {
    const lista = await api<ComplejoPersonal[]>('/api/admin/mis-complejos')
    setComplejos(lista)
    setComplejoId(actual => (actual && lista.some(c => c.id === actual) ? actual : lista[0]?.id ?? null))
  }, [])

  const salir = useCallback(() => {
    cerrarTiempoReal()
    token.borrar()
    setUsuario(null)
    setComplejos([])
  }, [])

  // Al abrir la página: si hay token guardado, se recupera el usuario
  useEffect(() => {
    const t = token.get()
    if (!t) { setCargando(false); return }
    api<Usuario>('/api/auth/me')
      .then(async u => {
        setUsuario(u)
        if (u.rol !== 'cliente') await recargarComplejos()
      })
      .catch(() => token.borrar())
      .finally(() => setCargando(false))
  }, [recargarComplejos])

  useEffect(() => {
    const alExpirar = () => salir()
    window.addEventListener('cy:sesion-expirada', alExpirar)
    return () => window.removeEventListener('cy:sesion-expirada', alExpirar)
  }, [salir])

  useEffect(() => {
    if (complejoId) localStorage.setItem(CLAVE_COMPLEJO, String(complejoId))
  }, [complejoId])

  const entrar = async (email: string, password: string) => {
    const r = await api<AuthResponse>('/api/auth/login', { method: 'POST', body: { email, password } })
    token.set(r.token)
    setUsuario(r.usuario)
    if (r.usuario.rol !== 'cliente') await recargarComplejos()
    return r.usuario
  }

  return (
    <Ctx.Provider value={{ usuario, cargando, entrar, salir, complejos, complejoId, elegirComplejo: setComplejoId, recargarComplejos }}>
      {children}
    </Ctx.Provider>
  )
}

export function useSesion() {
  const s = useContext(Ctx)
  if (!s) throw new Error('useSesion fuera de SesionProvider')
  return s
}
