import { useEffect, type ReactNode } from 'react'

/** Marca de CanchaYa: pin de ubicación con una cancha dentro y la pelota en el centro (igual que en la app). */
export function Logo({ tam = 32, animado = false }: { tam?: number; animado?: boolean }) {
  return (
    <svg className={animado ? 'logo-pin animado' : 'logo-pin'} width={tam} height={tam * 1.18} viewBox="0 0 100 118" aria-hidden="true">
      <defs>
        <linearGradient id="cy-pin" x1="0" y1="0" x2="1" y2="1"><stop offset="0" stopColor="#22A355" /><stop offset="1" stopColor="#166534" /></linearGradient>
      </defs>
      <path className="gota" d="M50 118 L16.15 81.14 A46 46 0 1 1 83.85 81.14 Z" fill="url(#cy-pin)" />
      <g className="lineas" fill="none" stroke="#fff" strokeWidth="4.5" strokeLinecap="round" strokeLinejoin="round">
        <rect x="25" y="33" width="50" height="34" rx="4" pathLength={1} />
        <line x1="50" y1="33" x2="50" y2="67" pathLength={1} />
        <circle cx="50" cy="50" r="8.5" pathLength={1} />
      </g>
      <circle className="pelota" cx="50" cy="50" r="5.5" fill="#B8F04A" />
    </svg>
  )
}

/** "Cancha" + "Ya" con el acento de la marca. */
export function Marca({ tam = 32, animado = false }: { tam?: number; animado?: boolean }) {
  return <div className="marca"><Logo tam={tam} animado={animado} /><span>Cancha<b>Ya</b></span></div>
}

export function Modal({ titulo, onCerrar, children }: { titulo: string; onCerrar: () => void; children: ReactNode }) {
  useEffect(() => {
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && onCerrar()
    window.addEventListener('keydown', esc)
    return () => window.removeEventListener('keydown', esc)
  }, [onCerrar])
  return (
    <div className="velo" onMouseDown={e => e.target === e.currentTarget && onCerrar()}>
      <div className="modal" role="dialog" aria-modal="true" aria-label={titulo}>
        <header>
          <h2>{titulo}</h2>
          <button className="x" onClick={onCerrar} aria-label="Cerrar">×</button>
        </header>
        {children}
      </div>
    </div>
  )
}

export function Aviso({ tipo, children }: { tipo: 'ok' | 'error' | 'ambar' | 'gris'; children: ReactNode }) {
  if (!children) return null
  return <div className={`aviso ${tipo}`} role={tipo === 'error' ? 'alert' : 'status'}>{children}</div>
}

export function Estado({ valor }: { valor: string }) {
  const texto = valor === 'NoAsistio' ? 'No asistió' : valor.charAt(0).toUpperCase() + valor.slice(1)
  return <span className={`estado ${valor}`}>{texto}</span>
}

/** Cuenta regresiva "08:12" hasta un instante ISO. */
export function Regresiva({ hasta }: { hasta: string }) {
  const restante = Math.max(0, new Date(hasta).getTime() - Date.now())
  const m = Math.floor(restante / 60000)
  const s = Math.floor((restante % 60000) / 1000)
  return <>{String(m).padStart(2, '0')}:{String(s).padStart(2, '0')}</>
}

/** Panel lateral para editar con calma sin perder de vista la página. */
export function Cajon({ titulo, sub, onCerrar, children, pie, pestanas }: {
  titulo: string; sub?: string; onCerrar: () => void; children: ReactNode; pie?: ReactNode; pestanas?: ReactNode
}) {
  useEffect(() => {
    const esc = (e: KeyboardEvent) => e.key === 'Escape' && onCerrar()
    window.addEventListener('keydown', esc)
    return () => window.removeEventListener('keydown', esc)
  }, [onCerrar])
  return (
    <>
      <div className="cajon-velo" onMouseDown={onCerrar} />
      <aside className="cajon" role="dialog" aria-modal="true" aria-label={titulo}>
        <header>
          <div>{sub && <p className="sub">{sub}</p>}<h2 style={{ fontSize: 22, marginTop: 2 }}>{titulo}</h2></div>
          <button className="x" onClick={onCerrar} aria-label="Cerrar">×</button>
        </header>
        {pestanas}
        <div className="cuerpo">{children}</div>
        {pie && <footer>{pie}</footer>}
      </aside>
    </>
  )
}

export function Interruptor({ marcado, onCambio, children }: { marcado: boolean; onCambio: (v: boolean) => void; children: ReactNode }) {
  return <label className="interruptor"><input type="checkbox" role="switch" checked={marcado} onChange={e => onCambio(e.target.checked)} />{children}</label>
}

const TRAZOS: Record<string, ReactNode> = {
  entrada: <><path d="M10 4h8v16h-8" /><path d="M4 12h10" /><path d="M11 9l3 3-3 3" /></>,
  parqueo: <><rect x="4" y="4" width="16" height="16" rx="3" /><path d="M10 16V8h3a2.5 2.5 0 0 1 0 5h-3" /></>,
  banos: <><circle cx="8" cy="6" r="1.6" /><circle cx="16" cy="6" r="1.6" /><path d="M8 9v11M6 10h4l-1 5M16 9l-3 6h6l-3-6M16 15v5M12 4v16" /></>,
  cafeteria: <><path d="M5 9h11v5a5 5 0 0 1-5 5h-1a5 5 0 0 1-5-5z" /><path d="M16 10h1.5a2.5 2.5 0 0 1 0 5H16" /><path d="M9 3v3M12 3v3" /></>,
  graderia: <><path d="M3 20h18M3 20v-4h6v-4h6V8h6v12" /></>,
  vestuario: <><path d="M9 4l3 2 3-2 5 3-2 4-2-1v10H8V10l-2 1-2-4z" /></>,
  recepcion: <><path d="M4 18h16M6 18v-5h12v5" /><circle cx="12" cy="8" r="3" /></>,
  area_verde: <><path d="M12 21v-6" /><path d="M7 15a5 5 0 1 1 10 0z" /><path d="M9 10a3 3 0 1 1 6 0" /></>,
  juegos: <><circle cx="12" cy="12" r="8" /><path d="M12 4v16M4 12h16" /></>,
  otro: <><rect x="5" y="5" width="14" height="14" rx="3" /><path d="M12 9v6M9 12h6" /></>,
}

export function IconoElemento({ tipo, tam = 20 }: { tipo: string; tam?: number }) {
  return (
    <svg width={tam} height={tam} viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">
      {TRAZOS[tipo] ?? TRAZOS.otro}
    </svg>
  )
}

export const NOMBRE_ELEMENTO: Record<string, string> = {
  entrada: 'Entrada', parqueo: 'Parqueo', banos: 'Baños', cafeteria: 'Cafetería', graderia: 'Graderías',
  vestuario: 'Vestuarios', recepcion: 'Recepción', area_verde: 'Área verde', juegos: 'Juegos niños', otro: 'Otro',
}

export const SUPERFICIES: Record<string, string> = {
  cesped_sintetico: 'Césped sintético', cesped_natural: 'Césped natural', parquet: 'Parquet',
  cemento: 'Cemento', arcilla: 'Arcilla', arena: 'Arena', goma: 'Goma',
}

export const COLOR_SUPERFICIE: Record<string, string> = {
  cesped_sintetico: '#2f8a4c', cesped_natural: '#3d8f3a', parquet: '#c9793e',
  cemento: '#7c8a91', arcilla: '#b8563a', arena: '#c9a35a', goma: '#3f6fb0',
}

export const DIAS = ['Domingo', 'Lunes', 'Martes', 'Miércoles', 'Jueves', 'Viernes', 'Sábado']
