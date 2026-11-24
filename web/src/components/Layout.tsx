import { useCallback, useEffect, useState } from 'react'
import { useCambios } from '../tiempoReal'
import type React from 'react'
import { NavLink, Outlet, useLocation } from 'react-router-dom'
import { api } from '../api'
import { useSesion } from '../sesion'
import type { PagoPendiente } from '../types'
import { Marca } from './Comunes'

export function Layout() {
  const { usuario, salir, complejos, complejoId, elegirComplejo } = useSesion()
  const [pagos, setPagos] = useState(0)
  const { pathname } = useLocation()
  const esSuper = usuario?.rol === 'superadmin'
  const puedeEditar = usuario?.rol === 'admin' || esSuper

  // Contador de pagos por validar en el menú: se actualiza al instante con cada comprobante
  const contarPagos = useCallback(() => {
    if (!complejoId) return
    api<PagoPendiente[]>(`/api/admin/complejos/${complejoId}/pagos/pendientes`).then(p => setPagos(p.length)).catch(() => {})
  }, [complejoId])
  useEffect(() => { contarPagos() }, [contarPagos])
  useCambios(complejoId, ['pagos', 'reservas'], contarPagos)

  return (
    <div className="app">
      <nav className="nav" aria-label="Menú principal">
        <Marca tam={28} />
        {esSuper && <span className="chip-rol">SUPERADMIN</span>}
        {!esSuper && <div style={{ height: 16 }} />}

        {complejos.length > 0 && (
          <select aria-label="Complejo" value={complejoId ?? ''} onChange={e => elegirComplejo(Number(e.target.value))}>
            {complejos.map(c => <option key={c.id} value={c.id}>{c.nombre}{c.estado !== 'aprobado' ? ` (${c.estado})` : ''}</option>)}
          </select>
        )}

        <Enlace a="/" icono="calendario" fin>Resumen y calendario</Enlace>
        <Enlace a="/pagos" icono="pagos">Pagos {pagos > 0 && <span className="contador">{pagos}</span>}</Enlace>
        <Enlace a="/torneos" icono="torneos">Torneos</Enlace>
        <span className="seccion">Mi complejo</span>
        <Enlace a="/canchas" icono="canchas">Canchas y precios</Enlace>
        {puedeEditar && <Enlace a="/plano" icono="plano">Plano del complejo</Enlace>}
        {puedeEditar && <Enlace a="/configuracion" icono="ajustes">Configuración y equipo</Enlace>}
        {puedeEditar && <Enlace a="/reportes" icono="reportes">Reportes</Enlace>}
        {usuario?.rol === 'admin' && <Enlace a="/cuenta" icono="cuenta">Mi cuenta con CanchaYa</Enlace>}

        {esSuper && (
          <>
            <span className="seccion">Sistema</span>
            <Enlace a="/super/complejos" icono="aprobar">Aprobar complejos</Enlace>
            <Enlace a="/super/cobros" icono="cuenta">Cobros</Enlace>
            <Enlace a="/super/deportes" icono="deportes">Deportes</Enlace>
          </>
        )}

        <div className="pie">
          <span><strong style={{ color: '#fff' }}>{usuario?.nombre}</strong><br />{usuario?.email}</span>
          <button className="btn chico" style={{ background: 'transparent', color: '#e8efea', borderColor: '#2c4235' }} onClick={salir}>Cerrar sesión</button>
        </div>
      </nav>
      <main className="contenido">
        <div key={pathname} className="pagina"><Outlet /></div>
      </main>
    </div>
  )
}

const ICONOS: Record<string, React.ReactNode> = {
  calendario: <><rect x="4" y="5" width="16" height="15" rx="2" /><path d="M4 10h16M9 3v4M15 3v4" /></>,
  pagos: <><rect x="3" y="6" width="18" height="12" rx="2" /><path d="M3 10h18M7 15h3" /></>,
  canchas: <><rect x="3" y="5" width="18" height="14" rx="2" /><path d="M12 5v14" /><circle cx="12" cy="12" r="2.5" /></>,
  plano: <><path d="M9 4 3 6v14l6-2 6 2 6-2V4l-6 2z" /><path d="M9 4v14M15 6v14" /></>,
  ajustes: <><circle cx="12" cy="12" r="3" /><path d="M12 3v2M12 19v2M3 12h2M19 12h2M5.6 5.6l1.4 1.4M17 17l1.4 1.4M5.6 18.4 7 17M17 7l1.4-1.4" /></>,
  aprobar: <><path d="M12 3l7 3v6c0 4-3 7-7 9-4-2-7-5-7-9V6z" /><path d="m9 12 2 2 4-4" /></>,
  reportes: <><path d="M4 20V10M10 20V4M16 20v-7M22 20H2" /></>,
  cuenta: <><path d="M4 7h16v12H4z" /><path d="M4 7l2-3h12l2 3" /><path d="M12 11v4M10 13h4" /></>,
  torneos: <><path d="M8 4h8v5a4 4 0 0 1-8 0z" /><path d="M8 6H5a3 3 0 0 0 3 4M16 6h3a3 3 0 0 1-3 4M12 13v4M9 20h6M10 17h4" /></>,
  deportes: <><circle cx="12" cy="12" r="8" /><path d="M4 12h16M12 4c3 3 3 13 0 16M12 4c-3 3-3 13 0 16" /></>,
}

function Enlace({ a, icono, fin, children }: { a: string; icono: string; fin?: boolean; children: React.ReactNode }) {
  return (
    <NavLink to={a} end={fin} className={({ isActive }) => (isActive ? 'activo' : '')}>
      <span style={{ display: 'flex', alignItems: 'center', gap: 10 }}>
        <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="1.7" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true">{ICONOS[icono]}</svg>
        <span>{children}</span>
      </span>
    </NavLink>
  )
}
