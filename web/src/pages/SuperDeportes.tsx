import { useCallback, useEffect, useState, type FormEvent } from 'react'
import { ApiError, api } from '../api'
import { Aviso } from '../components/Comunes'
import type { Deporte } from '../types'

const VACIO = { nombre: '', icono: 'sports_soccer', color: '#2563EB' }

export function SuperDeportes() {
  const [deportes, setDeportes] = useState<Deporte[]>([])
  const [form, setForm] = useState(VACIO)
  const [editando, setEditando] = useState<number | null>(null)
  const [msg, setMsg] = useState<{ tipo: 'ok' | 'error'; texto: string } | null>(null)

  const cargar = useCallback(() => api<Deporte[]>('/api/deportes').then(setDeportes), [])
  useEffect(() => { cargar().catch(() => {}) }, [cargar])

  const guardar = async (e: FormEvent) => {
    e.preventDefault()
    try {
      if (editando) await api(`/api/deportes/${editando}`, { method: 'PUT', body: form })
      else await api('/api/deportes', { method: 'POST', body: form })
      setMsg({ tipo: 'ok', texto: editando ? 'Deporte actualizado.' : `${form.nombre} agregado al catálogo.` })
      setForm(VACIO); setEditando(null); cargar()
    } catch (err) { setMsg({ tipo: 'error', texto: err instanceof ApiError ? err.message : 'Error' }) }
  }

  const eliminar = async (d: Deporte) => {
    if (!confirm(`¿Eliminar ${d.nombre}?`)) return
    try { await api(`/api/deportes/${d.id}`, { method: 'DELETE' }); setMsg({ tipo: 'ok', texto: `${d.nombre} eliminado.` }); cargar() }
    catch (err) { setMsg({ tipo: 'error', texto: err instanceof ApiError ? err.message : 'Error' }) }
  }

  return (
    <>
      <header><p className="sub">Administración del sistema</p><h1>Deportes</h1><p className="texto">Catálogo que usan todos los complejos para configurar sus canchas.</p></header>
      {msg && <Aviso tipo={msg.tipo}>{msg.texto}</Aviso>}
      <section className="tarjeta" style={{ padding: 0, overflow: 'hidden' }}>
        <div className="desborde">
          <table className="tabla">
            <thead><tr><th style={{ paddingLeft: 18 }}>Color</th><th>Nombre</th><th>Ícono</th><th /></tr></thead>
            <tbody>
              {deportes.map(d => (
                <tr key={d.id}>
                  <td style={{ paddingLeft: 18 }}><i className="muestra" style={{ background: d.color, width: 18, height: 18 }} /></td>
                  <td><strong>{d.nombre}</strong></td>
                  <td><code>{d.icono}</code></td>
                  <td style={{ textAlign: 'right', paddingRight: 18, whiteSpace: 'nowrap' }}>
                    <button className="btn chico" onClick={() => { setEditando(d.id); setForm({ nombre: d.nombre, icono: d.icono, color: d.color }) }}>Editar</button>{' '}
                    <button className="btn chico peligro" onClick={() => eliminar(d)}>Eliminar</button>
                  </td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
        <form onSubmit={guardar} style={{ borderTop: '1px solid var(--borde)', padding: 18, display: 'flex', flexWrap: 'wrap', gap: 10, alignItems: 'flex-end', background: '#fafbf9' }}>
          <label className="campo" style={{ flex: '2 1 160px' }}>{editando ? 'Editar deporte' : 'Nuevo deporte'}<input value={form.nombre} onChange={e => setForm({ ...form, nombre: e.target.value })} required placeholder="Ej.: Pádel" /></label>
          <label className="campo" style={{ flex: '2 1 160px' }}>Ícono<input value={form.icono} onChange={e => setForm({ ...form, icono: e.target.value })} required /></label>
          <label className="campo" style={{ flex: '1 1 90px' }}>Color<input type="color" value={form.color} onChange={e => setForm({ ...form, color: e.target.value.toUpperCase() })} style={{ padding: 4 }} /></label>
          <button className="btn prim">{editando ? 'Guardar' : 'Agregar'}</button>
          {editando && <button type="button" className="btn" onClick={() => { setEditando(null); setForm(VACIO) }}>Cancelar</button>}
        </form>
      </section>
    </>
  )
}
