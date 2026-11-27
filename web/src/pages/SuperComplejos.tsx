import { useCallback, useEffect, useState } from 'react'
import { ApiError, api } from '../api'
import { Aviso, Estado } from '../components/Comunes'
import { useSesion } from '../sesion'
import type { ComplejoResumen } from '../types'

export function SuperComplejos() {
  const { recargarComplejos } = useSesion()
  const [pendientes, setPendientes] = useState<ComplejoResumen[]>([])
  const [aprobados, setAprobados] = useState<ComplejoResumen[]>([])
  const [msg, setMsg] = useState<{ tipo: 'ok' | 'error'; texto: string } | null>(null)

  const cargar = useCallback(async () => {
    const [p, a] = await Promise.all([
      api<ComplejoResumen[]>('/api/admin/complejos/pendientes'),
      api<ComplejoResumen[]>('/api/complejos'),
    ])
    setPendientes(p); setAprobados(a)
  }, [])
  useEffect(() => { cargar().catch(() => {}) }, [cargar])

  const cambiar = async (c: ComplejoResumen, estado: 'aprobado' | 'suspendido') => {
    try {
      await api(`/api/admin/complejos/${c.id}/estado?estado=${estado}`, { method: 'PATCH' })
      setMsg({ tipo: 'ok', texto: estado === 'aprobado' ? `${c.nombre} ya aparece en la app para los clientes.` : `${c.nombre} quedó suspendido y no aparece en la app.` })
      await Promise.all([cargar(), recargarComplejos()])
    } catch (e) { setMsg({ tipo: 'error', texto: e instanceof ApiError ? e.message : 'Error' }) }
  }

  return (
    <>
      <header><p className="sub">Administración del sistema</p><h1>Complejos</h1></header>
      {msg && <Aviso tipo={msg.tipo}>{msg.texto}</Aviso>}

      <section className="tarjeta">
        <h2>Solicitudes por aprobar · {pendientes.length}</h2>
        {pendientes.length === 0 && <p className="vacio">No hay solicitudes nuevas.</p>}
        {pendientes.map(c => (
          <div key={c.id} className="linea-item">
            <div>
              <strong>{c.nombre}</strong> <Estado valor={c.estado} />
              <p>{c.direccion} · {c.latitud}, {c.longitud} · {c.deportes.length ? c.deportes.map(d => d.nombre).join(', ') : 'todavía sin canchas'}</p>
            </div>
            <div className="acciones">
              <button className="btn chico peligro" onClick={() => cambiar(c, 'suspendido')}>Rechazar</button>
              <button className="btn chico prim" onClick={() => cambiar(c, 'aprobado')}>Aprobar</button>
            </div>
          </div>
        ))}
      </section>

      <section className="tarjeta">
        <h2>Publicados en la app · {aprobados.length}</h2>
        <div className="desborde">
          <table className="tabla">
            <thead><tr><th>Complejo</th><th>Deportes</th><th>Desde</th><th>Estado</th><th /></tr></thead>
            <tbody>
              {aprobados.map(c => (
                <tr key={c.id}>
                  <td><strong>{c.nombre}</strong><br /><span className="sub">{c.direccion}</span></td>
                  <td>{c.deportes.map(d => d.nombre).join(', ')}</td>
                  <td>{c.precioDesde != null ? `Bs ${c.precioDesde}` : '—'}</td>
                  <td><Estado valor={c.estado} /></td>
                  <td style={{ textAlign: 'right' }}><button className="btn chico peligro" onClick={() => confirm(`¿Suspender ${c.nombre}? Dejará de aparecer en la app.`) && cambiar(c, 'suspendido')}>Suspender</button></td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>
    </>
  )
}
