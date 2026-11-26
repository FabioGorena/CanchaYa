import { useCallback, useEffect, useState } from 'react'
import { ApiError, api, bs } from '../api'
import { Aviso, Cajon, COLOR_SUPERFICIE, DIAS, Interruptor, SUPERFICIES } from '../components/Comunes'
import { useSesion } from '../sesion'
import type { Cancha, CanchaAdmin, ComplejoDetalle, Deporte, Horario, Tarifa } from '../types'
import { useCambios } from '../tiempoReal'

const HORAS = Array.from({ length: 25 }, (_, h) => `${String(h).padStart(2, '0')}:00`)
const hh = (t: string) => t.slice(0, 5)

export function Canchas() {
  const { complejoId, usuario } = useSesion()
  const [complejo, setComplejo] = useState<ComplejoDetalle | null>(null)
  const [deportes, setDeportes] = useState<Deporte[]>([])
  const [editando, setEditando] = useState<number | 'nueva' | null>(null)
  const [msg, setMsg] = useState('')
  const esDueno = usuario?.rol === 'admin' || usuario?.rol === 'superadmin'

  const cargar = useCallback(async () => {
    if (!complejoId) return
    const [c, d] = await Promise.all([api<ComplejoDetalle>(`/api/complejos/${complejoId}`), api<Deporte[]>('/api/deportes')])
    setComplejo(c); setDeportes(d)
  }, [complejoId])
  useEffect(() => { cargar().catch(() => {}) }, [cargar])
  useCambios(complejoId, ['catalogo'], () => { cargar().catch(() => {}) })

  const canchas = complejo?.canchas ?? []
  const madres = canchas.filter(c => !c.padreId)

  return (
    <>
      <header className="cabecera">
        <div>
          <p className="sub">{complejo?.nombre}</p>
          <h1>Canchas</h1>
          <p className="texto">Deportes y precios, horario de atención y tarifas especiales de cada cancha. Una cancha puede dividirse en otras más chicas.</p>
        </div>
        {esDueno && <button className="btn prim" onClick={() => setEditando('nueva')}>+ Nueva cancha</button>}
      </header>
      {msg && <Aviso tipo="ok">{msg}</Aviso>}

      <div className="rejilla escalon">
        {madres.flatMap(m => [m, ...canchas.filter(h => h.padreId === m.id)]).map(c => (
          <button key={c.id} className="tarjeta clic cancha-card" onClick={() => setEditando(c.id)} aria-label={`Editar ${c.nombre}`}>
            <div className={`franja ${c.padreId ? 'hija' : ''}`} style={{ background: COLOR_SUPERFICIE[c.superficie] }}>
              <strong>{c.nombre}</strong>
            </div>
            <div className="info">
              <span>
                {SUPERFICIES[c.superficie]}{c.techada ? ' · techada' : ''}{c.iluminacion ? ' · con luz' : ''}
                {c.padreId && <> · parte de <strong>{canchas.find(x => x.id === c.padreId)?.nombre}</strong></>}
                {canchas.some(h => h.padreId === c.id) && <> · se divide en {canchas.filter(h => h.padreId === c.id).length}</>}
              </span>
              <div className="etiquetas">
                {c.deportes.map(d => <span key={d.deporteId} className="etq"><i style={{ background: d.color }} />{d.deporte} · {bs(d.precioBase)}</span>)}
              </div>
            </div>
          </button>
        ))}
      </div>
      {complejo && canchas.length === 0 && <p className="vacio">Todavía no hay canchas. Crea la primera para empezar a recibir reservas.</p>}

      {editando !== null && complejo && (
        <EditorCancha
          key={String(editando)}
          id={editando === 'nueva' ? null : editando}
          complejo={complejo}
          deportes={deportes}
          soloLectura={!esDueno}
          onCerrar={() => setEditando(null)}
          onGuardado={(texto, cerrar) => { setMsg(texto); if (cerrar) setEditando(null); cargar() }}
          onCreada={id => setEditando(id)}
        />
      )}
    </>
  )
}

type Pestana = 'datos' | 'horario' | 'tarifas'

function EditorCancha({ id, complejo, deportes, soloLectura, onCerrar, onGuardado, onCreada }: {
  id: number | null; complejo: ComplejoDetalle; deportes: Deporte[]; soloLectura: boolean
  onCerrar: () => void; onGuardado: (msg: string, cerrar: boolean) => void; onCreada: (id: number) => void
}) {
  const [pestana, setPestana] = useState<Pestana>('datos')
  const [datos, setDatos] = useState<CanchaAdmin | null>(null)
  const [error, setError] = useState('')
  const [form, setForm] = useState({ nombre: '', padreId: null as number | null, superficie: 'cesped_sintetico', techada: false, iluminacion: true, deportes: [] as { deporteId: number; precioBase: number }[] })
  const [horarios, setHorarios] = useState<Horario[]>([])
  const [aTodas, setATodas] = useState(false)
  const [tarifas, setTarifas] = useState<Tarifa[]>([])

  useEffect(() => {
    if (id === null) { setForm(f => ({ ...f, deportes: deportes[0] ? [{ deporteId: deportes[0].id, precioBase: 100 }] : [] })); return }
    api<CanchaAdmin>(`/api/admin/canchas/${id}`).then(d => {
      setDatos(d)
      const c = d.cancha
      setForm({ nombre: c.nombre, padreId: c.padreId, superficie: c.superficie, techada: c.techada, iluminacion: c.iluminacion, deportes: c.deportes.map(x => ({ deporteId: x.deporteId, precioBase: x.precioBase })) })
      setHorarios(d.horarios)
      setTarifas(d.tarifas)
    }).catch(e => setError(e instanceof ApiError ? e.message : 'Error'))
  }, [id]) // eslint-disable-line

  // Canchas que pueden ser madre: no ella misma ni sus divisiones
  const descendientes = (cid: number): number[] => complejo.canchas.filter(c => c.padreId === cid).flatMap(h => [h.id, ...descendientes(h.id)])
  const posiblesMadres = complejo.canchas.filter(c => c.id !== id && !(id !== null && descendientes(id).includes(c.id)))
  const nombreDep = (d: number) => deportes.find(x => x.id === d)?.nombre ?? '?'

  const guardar = async () => {
    setError('')
    try {
      if (pestana === 'datos') {
        if (id === null) {
          const r = await api<CanchaAdmin>(`/api/admin/complejos/${complejo.id}/canchas`, { method: 'POST', body: form })
          onGuardado(`${r.cancha.nombre} creada. Ya aparece en el plano: acomódala donde va.`, false)
          onCreada(r.cancha.id)
        } else {
          await api(`/api/admin/canchas/${id}`, { method: 'PUT', body: form })
          onGuardado(`${form.nombre} guardada.`, true)
        }
      } else if (pestana === 'horario') {
        await api(`/api/admin/canchas/${id}/horarios?aplicarATodas=${aTodas}`, { method: 'PUT', body: horarios.map(h => ({ ...h, apertura: hh(h.apertura), cierre: hh(h.cierre) })) })
        onGuardado(aTodas ? 'Horario aplicado a todas las canchas del complejo.' : 'Horario guardado.', true)
      } else {
        await api(`/api/admin/canchas/${id}/tarifas`, { method: 'PUT', body: tarifas.map(t => ({ ...t, horaInicio: hh(t.horaInicio), horaFin: hh(t.horaFin) })) })
        onGuardado('Tarifas guardadas.', true)
      }
    } catch (e) { setError(e instanceof ApiError ? e.message : 'Error') }
  }

  const eliminar = async () => {
    if (!id || !confirm(`¿Eliminar ${form.nombre}? El historial de reservas se conserva.`)) return
    try { await api(`/api/admin/canchas/${id}`, { method: 'DELETE' }); onGuardado(`${form.nombre} eliminada.`, true) }
    catch (e) { setError(e instanceof ApiError ? e.message : 'Error') }
  }

  const libres = deportes.filter(d => !form.deportes.some(x => x.deporteId === d.id))
  const pestanas = id === null ? null : (
    <div className="pestanas" role="tablist">
      {(['datos', 'horario', 'tarifas'] as Pestana[]).map(p => (
        <button key={p} role="tab" aria-selected={pestana === p} onClick={() => { setPestana(p); setError('') }}>
          {{ datos: 'Datos y deportes', horario: 'Horario', tarifas: 'Tarifas especiales' }[p]}
        </button>
      ))}
    </div>
  )

  return (
    <Cajon
      titulo={id === null ? 'Nueva cancha' : form.nombre || 'Cancha'}
      sub={datos?.reservasFuturas ? `${datos.reservasFuturas} reservas por delante` : complejo.nombre}
      onCerrar={onCerrar}
      pestanas={pestanas}
      pie={soloLectura ? <button className="btn" onClick={onCerrar}>Cerrar</button> : <>
        {id !== null && pestana === 'datos' && <button className="btn peligro" style={{ marginRight: 'auto' }} onClick={eliminar}>Eliminar</button>}
        <button className="btn" onClick={onCerrar}>Cancelar</button>
        <button className="btn prim" onClick={guardar}>{id === null ? 'Crear cancha' : 'Guardar'}</button>
      </>}
    >
      <Aviso tipo="error">{error}</Aviso>
      <fieldset disabled={soloLectura} style={{ border: 0, padding: 0, margin: 0, display: 'flex', flexDirection: 'column', gap: 16 }}>
        {pestana === 'datos' && <>
          <label className="campo">Nombre<input value={form.nombre} onChange={e => setForm({ ...form, nombre: e.target.value })} placeholder="Ej.: Cancha 3 - Fútbol 5" maxLength={80} /></label>
          <div className="fila">
            <label className="campo">Superficie
              <select value={form.superficie} onChange={e => setForm({ ...form, superficie: e.target.value })}>
                {Object.entries(SUPERFICIES).map(([k, v]) => <option key={k} value={k}>{v}</option>)}
              </select>
            </label>
            <label className="campo">Es parte de
              <select value={form.padreId ?? ''} onChange={e => setForm({ ...form, padreId: e.target.value ? Number(e.target.value) : null })}>
                <option value="">Ninguna (cancha independiente)</option>
                {posiblesMadres.map(c => <option key={c.id} value={c.id}>{c.nombre}</option>)}
              </select>
            </label>
          </div>
          {form.padreId && <Aviso tipo="gris">Si alguien reserva <strong>{complejo.canchas.find(c => c.id === form.padreId)?.nombre}</strong>, esta cancha se bloquea, y al revés.</Aviso>}
          <div style={{ display: 'flex', gap: 24, flexWrap: 'wrap' }}>
            <Interruptor marcado={form.techada} onCambio={v => setForm({ ...form, techada: v })}>Techada</Interruptor>
            <Interruptor marcado={form.iluminacion} onCambio={v => setForm({ ...form, iluminacion: v })}>Iluminación para la noche</Interruptor>
          </div>

          <div>
            <p style={{ margin: '0 0 8px', fontWeight: 600, fontSize: 14 }}>Deportes y precio por hora</p>
            <p className="sub" style={{ marginBottom: 10 }}>Con más de un deporte, la cancha es polivalente: el cliente elige qué jugar al reservar.</p>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
              {form.deportes.map((d, i) => (
                <div key={d.deporteId} className="dep-fila">
                  <span className="etq" style={{ height: 40, borderRadius: 10, padding: '0 12px' }}><i style={{ background: deportes.find(x => x.id === d.deporteId)?.color }} />{nombreDep(d.deporteId)}</span>
                  <label className="campo" style={{ flexDirection: 'row', alignItems: 'center', gap: 6 }}>
                    <span className="sub">Bs</span>
                    <input type="number" min={0} step={10} value={d.precioBase} aria-label={`Precio de ${nombreDep(d.deporteId)}`}
                      onChange={e => setForm({ ...form, deportes: form.deportes.map((x, j) => (j === i ? { ...x, precioBase: Number(e.target.value) } : x)) })} />
                  </label>
                  <button type="button" className="icono-btn" aria-label={`Quitar ${nombreDep(d.deporteId)}`} disabled={form.deportes.length === 1}
                    onClick={() => setForm({ ...form, deportes: form.deportes.filter((_, j) => j !== i) })}>×</button>
                </div>
              ))}
            </div>
            {libres.length > 0 && (
              <select className="btn chico" style={{ marginTop: 10 }} value="" aria-label="Agregar deporte"
                onChange={e => e.target.value && setForm({ ...form, deportes: [...form.deportes, { deporteId: Number(e.target.value), precioBase: form.deportes[0]?.precioBase ?? 100 }] })}>
                <option value="">+ Agregar deporte</option>
                {libres.map(d => <option key={d.id} value={d.id}>{d.nombre}</option>)}
              </select>
            )}
          </div>
        </>}

        {pestana === 'horario' && <>
          <p className="texto" style={{ margin: 0 }}>Horas en que la cancha se puede reservar. Apaga un día para cerrarlo.</p>
          {DIAS.map((nombre, dia) => {
            const h = horarios.find(x => x.diaSemana === dia)
            const set = (cambio: Partial<Horario> | null) => setHorarios(hs => cambio === null
              ? hs.filter(x => x.diaSemana !== dia)
              : h ? hs.map(x => (x.diaSemana === dia ? { ...x, ...cambio } : x)) : [...hs, { diaSemana: dia, apertura: '08:00', cierre: '23:00', ...cambio }])
            return (
              <div key={dia} className="dia-fila">
                <Interruptor marcado={!!h} onCambio={v => set(v ? {} : null)}>{nombre}</Interruptor>
                {h ? <>
                  <select className="btn chico" value={hh(h.apertura)} aria-label={`Abre el ${nombre}`} onChange={e => set({ apertura: e.target.value })}>{HORAS.slice(0, 24).map(x => <option key={x}>{x}</option>)}</select>
                  <select className="btn chico" value={hh(h.cierre)} aria-label={`Cierra el ${nombre}`} onChange={e => set({ cierre: e.target.value })}>{HORAS.slice(1, 24).map(x => <option key={x}>{x}</option>)}</select>
                </> : <span className="sub" style={{ gridColumn: 'span 2' }}>Cerrado</span>}
              </div>
            )
          })}
          <Interruptor marcado={aTodas} onCambio={setATodas}>Aplicar este horario a todas las canchas del complejo</Interruptor>
        </>}

        {pestana === 'tarifas' && <>
          <p className="texto" style={{ margin: 0 }}>Cambian el precio base en ciertas horas: horario nocturno, fin de semana o feriados. Fuera de estas horas se cobra el precio base.</p>
          {tarifas.length > 0 && (
            <div className="tar-fila sub" aria-hidden="true"><span>Deporte</span><span>Día</span><span>Desde</span><span>Hasta</span><span>Bs/hora</span><span /></div>
          )}
          {tarifas.map((t, i) => {
            const set = (c: Partial<Tarifa>) => setTarifas(ts => ts.map((x, j) => (j === i ? { ...x, ...c } : x)))
            return (
              <div key={i} className="tar-fila">
                <select className="btn chico" value={t.deporteId} aria-label="Deporte" onChange={e => set({ deporteId: Number(e.target.value) })}>{form.deportes.map(d => <option key={d.deporteId} value={d.deporteId}>{nombreDep(d.deporteId)}</option>)}</select>
                <select className="btn chico" value={t.diaSemana} aria-label="Día" onChange={e => set({ diaSemana: Number(e.target.value) })}>{DIAS.map((d, k) => <option key={k} value={k}>{d.slice(0, 3)}</option>)}</select>
                <select className="btn chico" value={hh(t.horaInicio)} aria-label="Desde" onChange={e => set({ horaInicio: e.target.value })}>{HORAS.slice(0, 24).map(x => <option key={x}>{x}</option>)}</select>
                <select className="btn chico" value={hh(t.horaFin)} aria-label="Hasta" onChange={e => set({ horaFin: e.target.value })}>{HORAS.slice(1, 24).map(x => <option key={x}>{x}</option>)}</select>
                <input className="btn chico" type="number" min={0} step={10} value={t.precioHora} aria-label="Precio por hora" onChange={e => set({ precioHora: Number(e.target.value) })} style={{ fontWeight: 600, padding: '0 8px' }} />
                <button type="button" className="icono-btn" aria-label="Quitar tarifa" onClick={() => setTarifas(ts => ts.filter((_, j) => j !== i))}>×</button>
              </div>
            )
          })}
          {tarifas.length === 0 && <p className="vacio">Sin tarifas especiales: siempre se cobra el precio base.</p>}
          <div className="acciones">
            <button type="button" className="btn chico" onClick={() => setTarifas(ts => [...ts, { deporteId: form.deportes[0]?.deporteId ?? 0, diaSemana: 1, horaInicio: '18:00', horaFin: '23:00', precioHora: Math.round((form.deportes[0]?.precioBase ?? 100) * 1.25), aplicaFeriado: false }])}>+ Una tarifa</button>
            <button type="button" className="btn chico linea" onClick={() => setTarifas(ts => [
              ...ts.filter(x => !(x.horaInicio.startsWith('18') && !x.aplicaFeriado)),
              ...form.deportes.flatMap(d => DIAS.map((_, k) => ({ deporteId: d.deporteId, diaSemana: k, horaInicio: '18:00', horaFin: '23:00', precioHora: Math.round(d.precioBase * 1.25), aplicaFeriado: false }))),
            ])}>Nocturna +25 % toda la semana</button>
          </div>
        </>}
      </fieldset>
    </Cajon>
  )
}

export type { Cancha }
