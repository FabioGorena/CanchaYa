// Cliente HTTP de la API de CanchaYa. En desarrollo, Vite reenvía /api a http://localhost:5159.
const BASE = import.meta.env.VITE_API_URL ?? ''
const CLAVE_TOKEN = 'cy_token'

export class ApiError extends Error {
  status: number
  datos?: unknown
  constructor(mensaje: string, status: number, datos?: unknown) {
    super(mensaje)
    this.status = status
    this.datos = datos
  }
}

export const token = {
  get: () => localStorage.getItem(CLAVE_TOKEN),
  set: (t: string) => localStorage.setItem(CLAVE_TOKEN, t),
  borrar: () => localStorage.removeItem(CLAVE_TOKEN),
}

/** Convierte la respuesta de error de la API (o de la validación de ASP.NET) en un mensaje legible. */
function mensajeDeError(cuerpo: unknown, status: number): string {
  if (cuerpo && typeof cuerpo === 'object') {
    const c = cuerpo as { mensaje?: string; errors?: Record<string, string[]>; title?: string }
    if (c.mensaje) return c.mensaje
    if (c.errors) return Object.values(c.errors).flat().join(' ')
    if (c.title) return c.title
  }
  if (status === 401) return 'Tu sesión terminó. Vuelve a iniciar sesión.'
  if (status === 403) return 'No tienes permiso para esto.'
  return 'No se pudo conectar con el servidor.'
}

export async function api<T>(ruta: string, opciones: { method?: string; body?: unknown } = {}): Promise<T> {
  const t = token.get()
  let res: Response
  try {
    res = await fetch(BASE + ruta, {
      method: opciones.method ?? 'GET',
      headers: {
        ...(opciones.body !== undefined ? { 'Content-Type': 'application/json' } : {}),
        ...(t ? { Authorization: `Bearer ${t}` } : {}),
      },
      body: opciones.body !== undefined ? JSON.stringify(opciones.body) : undefined,
    })
  } catch {
    throw new ApiError('No se pudo conectar con la API. ¿Está corriendo?', 0)
  }

  const texto = await res.text()
  const cuerpo = texto ? JSON.parse(texto) : undefined

  if (!res.ok) {
    if (res.status === 401 && t) window.dispatchEvent(new Event('cy:sesion-expirada'))
    throw new ApiError(mensajeDeError(cuerpo, res.status), res.status, (cuerpo as { datos?: unknown })?.datos)
  }
  return cuerpo as T
}

// ------------------------- Fechas en hora de Bolivia (UTC-4) -------------------------

const OFFSET_MS = -4 * 60 * 60 * 1000

/** Fecha de hoy en Bolivia, formato AAAA-MM-DD. */
export function hoyBolivia(): string {
  return new Date(Date.now() + OFFSET_MS).toISOString().slice(0, 10)
}

/** "2026-11-27" + 20 → "2026-11-27T20:00:00-04:00" */
export function isoBolivia(fecha: string, hora: number): string {
  // 24:00 (o más) es la medianoche: pasa al día siguiente para que la fecha sea válida
  if (hora >= 24) {
    const [a, m, d] = fecha.split('-').map(Number)
    const sig = new Date(Date.UTC(a, m - 1, d + Math.floor(hora / 24))).toISOString().slice(0, 10)
    return `${sig}T${String(hora % 24).padStart(2, '0')}:00:00-04:00`
  }
  return `${fecha}T${String(hora).padStart(2, '0')}:00:00-04:00`
}

/** Hora local de Bolivia (0-23) de un ISO como "2026-11-27T20:00:00-04:00". */
export function horaDe(iso: string): number {
  return new Date(new Date(iso).getTime() + OFFSET_MS).getUTCHours()
}

/** "20:00" */
export function hhmm(iso: string): string {
  const d = new Date(new Date(iso).getTime() + OFFSET_MS)
  return `${String(d.getUTCHours()).padStart(2, '0')}:${String(d.getUTCMinutes()).padStart(2, '0')}`
}

export function bs(monto: number): string {
  // Montos grandes sin centavos para que se lean de un vistazo (Bs 109.050 en vez de Bs 109.049,75)
  const grande = Math.abs(monto) >= 1000
  return 'Bs ' + monto.toLocaleString('es-BO', { minimumFractionDigits: !grande && monto % 1 ? 2 : 0, maximumFractionDigits: grande ? 0 : 2 })
}

export function fechaLarga(fecha: string): string {
  const [a, m, d] = fecha.split('-').map(Number)
  return new Date(Date.UTC(a, m - 1, d)).toLocaleDateString('es-BO', { weekday: 'long', day: 'numeric', month: 'long', timeZone: 'UTC' })
}

/** Sube una imagen a la API y devuelve su URL pública. */
export async function subirImagen(archivo: File): Promise<string> {
  const datos = new FormData()
  datos.append('archivo', archivo)
  const t = token.get()
  const res = await fetch(BASE + '/api/archivos', { method: 'POST', body: datos, headers: t ? { Authorization: `Bearer ${t}` } : {} })
  const cuerpo = await res.json().catch(() => undefined)
  if (!res.ok) throw new ApiError(mensajeDeError(cuerpo, res.status), res.status)
  return (cuerpo as { url: string }).url
}
