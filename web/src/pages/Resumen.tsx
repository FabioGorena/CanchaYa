import { useCallback, useEffect, useMemo, useState, type FormEvent } from 'react'
import { Link } from 'react-router-dom'
import { ApiError, api, bs, fechaLarga, hhmm, horaDe, hoyBolivia, isoBolivia } from '../api'
import { Aviso, Estado, Modal, Regresiva } from '../components/Comunes'
import { useSesion } from '../sesion'
import type { Alternativa, Bloqueo, Cancha, ComplejoDetalle, CuentaComplejo, Disponibilidad, PagoPendiente, Reserva } from '../types'
import { useCambios } from '../tiempoReal'

const HORAS = Array.from({ length: 15 }, (_, i) => 8 + i) // 08:00 a 22:00 (cierra 23:00): solo mientras carga

/** Horas que muestra el calendario: el horario real del complejo ese día, ampliado si hay reservas fuera de él. */
function horasDelDia(complejo: ComplejoDetalle | null, fecha: string, reservas: Reserva[], bloqueos: Bloqueo[]): number[] {
  const [a, m, d] = fecha.split('-').map(Number)
  const dia = new Date(Date.UTC(a, m - 1, d)).getUTCDay()
  const h = complejo?.horarios?.find(x => x.diaSemana === dia)
  let desde = h ? Number(h.apertura.slice(0, 2)) : 8
  let hasta = h ? Number(h.cierre.slice(0, 2)) : 23
  if (hasta <= desde) hasta = 24
  for (const x of [...reservas, ...bloqueos]) {
    if (x.inicio.slice(0, 10) !== fecha) continue
    desde = Math.min(desde, horaDe(x.inicio))
    const f = horaDe(x.fin); hasta = Math.max(hasta, f === 0 ? 24 : f)
  }
  if (!complejo) return HORAS
  return Array.from({ length: Math.max(1, hasta - desde) }, (_, i) => desde + i)
}
const ACTIVAS = ['Pendiente', 'Confirmada', 'Completada', 'NoAsistio']

/** Canchas que se ocupan junto con una: sus padres y sus hijas (canchas divisibles). */
function relacionadas(id: number, canchas: Cancha[]): number[] {
  const res = new Set<number>()
  let actual = canchas.find(c => c.id === id)
  while (actual?.padreId) { res.add(actual.padreId); actual = canchas.find(c => c.id === actual!.padreId) }
  const cola = [id]
  while (cola.length) {
    const x = cola.shift()!
    canchas.filter(c => c.padreId === x).forEach(h => { if (!res.has(h.id)) { res.add(h.id); cola.push(h.id) } })
  }
  return [...res]
}

/** Ordena para el calendario: cada cancha seguida de sus hijas. */
function ordenar(canchas: Cancha[]): (Cancha & { nivel: number })[] {
  const out: (Cancha & { nivel: number })[] = []
  const agregar = (c: Cancha, nivel: number) => { out.push({ ...c, nivel }); canchas.filter(h => h.padreId === c.id).forEach(h => agregar(h, nivel + 1)) }
  canchas.filter(c => !c.padreId || !canchas.some(p => p.id === c.padreId)).forEach(c => agregar(c, 0))
  return out
}

export function Resumen() {
  const { usuario, complejoId, complejos } = useSesion()
  const [fecha, setFecha] = useState(hoyBolivia())
  const [complejo, setComplejo] = useState<ComplejoDetalle | null>(null)
  const [reservas, setReservas] = useState<Reserva[]>([])
  const [bloqueos, setBloqueos] = useState<Bloqueo[]>([])
  const [pagos, setPagos] = useState<PagoPendiente[]>([])
  const [error, setError] = useState('')
  const [detalle, setDetalle] = useState<Reserva | null>(null)
  const [modal, setModal] = useState<'manual' | 'bloqueo' | null>(null)
  const [, setTic] = useState(0)
  const [vencida, setVencida] = useState(false)

  // Aviso al dueño si debe una liquidación vencida a CanchaYa
  useEffect(() => {
    if (usuario?.rol !== 'admin' || !complejoId) return
    api<CuentaComplejo>(`/api/admin/complejos/${complejoId}/cuenta`).then(c => setVencida(c.tieneVencidas)).catch(() => {})
  }, [usuario, complejoId])

  const cargar = useCallback(async () => {
    if (!complejoId) return
    try {
      const [c, r, b, p] = await Promise.all([
        api<ComplejoDetalle>(`/api/complejos/${complejoId}`),
        api<Reserva[]>(`/api/admin/complejos/${complejoId}/reservas?fecha=${fecha}`),
        api<Bloqueo[]>(`/api/admin/complejos/${complejoId}/bloqueos?fecha=${fecha}`),
        api<PagoPendiente[]>(`/api/admin/complejos/${complejoId}/pagos/pendientes`),
      ])
      setComplejo(c); setReservas(r); setBloqueos(b); setPagos(p); setError('')
    } catch (e) {
      setError(e instanceof ApiError ? e.message : 'No se pudo cargar el complejo.')
    }
  }, [complejoId, fecha])

  useEffect(() => { cargar() }, [cargar])
  // Llega al instante cuando alguien reserva, paga, cancela o hace check-in
  useCambios(complejoId, ['reservas', 'pagos'], cargar)
  // Refresca los datos cada 30 s y la cuenta regresiva cada segundo
  useEffect(() => { const t = setInterval(cargar, 120000); return () => clearInterval(t) }, [cargar])
  useEffect(() => { const t = setInterval(() => setTic(x => x + 1), 1000); return () => clearInterval(t) }, [])

  const canchas = useMemo(() => ordenar(complejo?.canchas ?? []), [complejo])
  // eslint-disable-next-line @typescript-eslint/no-shadow
  const HORAS = useMemo(() => horasDelDia(complejo, fecha, reservas, bloqueos), [complejo, fecha, reservas, bloqueos])
  const activas = reservas.filter(r => ACTIVAS.includes(r.estado))

  // ----- indicadores -----
  const kpi = useMemo(() => {
    const hojas = (complejo?.canchas ?? []).filter(c => !(complejo?.canchas ?? []).some(h => h.padreId === c.id))
    const ocupadas = new Set<string>()
    for (const r of activas) {
      const afectadas = [r.canchaId, ...relacionadas(r.canchaId, complejo?.canchas ?? [])]
      for (let h = horaDe(r.inicio); h < horaDe(r.fin) || (horaDe(r.fin) === 0 && h < 24); h++)
        afectadas.filter(id => hojas.some(x => x.id === id)).forEach(id => ocupadas.add(`${id}-${h}`))
    }
    const capacidad = hojas.length * HORAS.length || 1
    const ingresos = reservas.flatMap(r => r.pagos)
      .filter(p => p.estado === 'aprobado')
      .reduce((s, p) => s + (p.tipo === 'reembolso' ? -p.monto : p.monto), 0)
    return {
      reservas: activas.length,
      confirmadas: activas.filter(r => r.estado !== 'Pendiente').length,
      pendientes: activas.filter(r => r.estado === 'Pendiente').length,
      ocupacion: Math.round((ocupadas.size / capacidad) * 100),
      ingresos,
    }
  }, [activas, reservas, complejo, HORAS])

  const ahora = Date.now()
  const llegadas = activas.filter(r => r.estado === 'Confirmada' && new Date(r.fin).getTime() > ahora)
    .sort((a, b) => a.inicio.localeCompare(b.inicio)).slice(0, 5)
  const retenidas = activas.filter(r => r.estado === 'Pendiente' && r.expiraEn)

  if (!complejoId) return <Aviso tipo="gris">No tienes complejos asignados todavía.</Aviso>
  const nombreComplejo = complejos.find(c => c.id === complejoId)?.nombre ?? complejo?.nombre

  return (
    <>
      <header className="cabecera">
        <div>
          <p className="sub">{nombreComplejo} · {fechaLarga(fecha)}</p>
          <h1>Hola, {usuario?.nombre.split(' ')[0]}</h1>
        </div>
        <div className="acciones">
          <label className="campo" style={{ flexDirection: 'row', alignItems: 'center' }}>
            <span className="sr">Día</span>
            <input type="date" value={fecha} onChange={e => setFecha(e.target.value || hoyBolivia())} />
          </label>
          <button className="btn" onClick={() => setModal('bloqueo')}>Bloquear horario</button>
          <button className="btn prim" onClick={() => setModal('manual')}>+ Reserva manual</button>
        </div>
      </header>

      <Aviso tipo="error">{error}</Aviso>
      {vencida && <Aviso tipo="error">Tienes un pago de comisiones vencido con CanchaYa. <Link to="/cuenta">Ver y pagar</Link></Aviso>}
      {complejo && complejo.estado !== 'aprobado' && (
        <Aviso tipo="ambar">Este complejo está <strong>{complejo.estado}</strong>: los clientes todavía no lo ven en la app hasta que el superadministrador lo apruebe.</Aviso>
      )}

      <section className="kpis escalon" aria-label="Indicadores del día">
        <div className="tarjeta kpi"><p>Reservas del día</p><p className="valor">{kpi.reservas}</p><p style={{ color: 'var(--verde)' }}>{kpi.confirmadas} confirmadas · {kpi.pendientes} pendientes</p></div>
        <div className="tarjeta kpi"><p>Ocupación del día</p><p className="valor">{kpi.ocupacion}%</p><div className="barra"><div style={{ width: `${kpi.ocupacion}%` }} /></div></div>
        <div className="tarjeta kpi"><p>Pagos por validar</p><p className="valor" style={{ color: pagos.length ? 'var(--ambar)' : undefined }}>{pagos.length}</p><Link to="/pagos" style={{ fontSize: 13, fontWeight: 600 }}>Revisar comprobantes →</Link></div>
        <div className="tarjeta kpi"><p>Cobrado (reservas del día)</p><p className="valor">{bs(kpi.ingresos)}</p><p>Adelantos y saldos aprobados</p></div>
      </section>

      <section className="tarjeta" aria-labelledby="cal-t">
        <div className="cabecera" style={{ marginBottom: 16, alignItems: 'center' }}>
          <h2 id="cal-t" style={{ margin: 0 }}>Calendario</h2>
          <div className="leyenda">
            <span><i className="muestra" style={{ background: 'var(--verde)' }} />Confirmada</span>
            <span><i className="muestra" style={{ background: 'var(--ambar-claro)', border: '1.5px dashed var(--ambar)' }} />Pendiente de pago</span>
            <span><i className="muestra blq relacionada" style={{ minHeight: 0, padding: 0 }} />Ocupada por cancha relacionada</span>
            <span><i className="muestra" style={{ background: '#1e40af' }} />Con check-in</span>
            <span><i className="muestra" style={{ background: 'var(--gris)' }} />Bloqueo</span>
          </div>
        </div>
        <div className="desborde">
          <div className="cal" style={{ gridTemplateColumns: `190px repeat(${HORAS.length}, minmax(0, 1fr))` }}>
            <div style={{ gridRow: 1, gridColumn: 1 }} />
            {HORAS.map((h, i) => <div key={h} className="h" style={{ gridRow: 1, gridColumn: i + 2 }}>{String(h).padStart(2, '0')}:00</div>)}

            {canchas.map((c, fila) => {
              const row = fila + 2
              const col = (iso: string) => Math.max(2, horaDe(iso) - HORAS[0] + 2)
              const fin = (iso: string) => { const h = horaDe(iso); return Math.min(HORAS.length + 2, (h === 0 ? 24 : h) - HORAS[0] + 2) }
              const propias = activas.filter(r => r.canchaId === c.id)
              const porOtra = activas.filter(r => r.canchaId !== c.id && relacionadas(r.canchaId, complejo!.canchas).includes(c.id))
              const bloqs = bloqueos.filter(b => b.canchaId === c.id || relacionadas(b.canchaId, complejo!.canchas).includes(c.id))
              return [
                <div key={`n${c.id}`} className={`nombre ${c.nivel ? 'hija' : ''}`} style={{ gridRow: row, marginLeft: c.nivel * 4 }}>
                  {c.nombre}<small>{c.deportes.map(d => d.deporte).join(' · ') || 'sin deportes'}</small>
                </div>,
                ...bloqs.map(b => (
                  <div key={`b${b.id}-${c.id}`} className="blq bloqueo" style={{ gridRow: row, gridColumn: `${col(b.inicio)} / ${fin(b.fin)}` }} title={b.motivo}>{b.motivo}</div>
                )),
                ...porOtra.map(r => (
                  <div key={`o${r.id}-${c.id}`} className="blq relacionada" style={{ gridRow: row, gridColumn: `${col(r.inicio)} / ${fin(r.fin)}` }} title={`Ocupada por ${r.cancha}`}>{r.cancha.split(' ').slice(-1)[0]}</div>
                )),
                ...propias.map(r => (
                  <button key={`r${r.id}`} className={`blq ${r.estado}`} style={{ gridRow: row, gridColumn: `${col(r.inicio)} / ${fin(r.fin)}` }}
                    onClick={() => setDetalle(r)} title={`${r.cliente} · ${hhmm(r.inicio)}–${hhmm(r.fin)} · ${r.estado}`}>
                    {r.cliente}{r.estado === 'Pendiente' && r.expiraEn ? <> · <Regresiva hasta={r.expiraEn} /></> : null}
                  </button>
                )),
              ]
            })}
          </div>
        </div>
        {canchas.length === 0 && <p className="vacio">Este complejo todavía no tiene canchas.</p>}
      </section>

      <div className="dos">
        <section className="tarjeta" aria-labelledby="lleg-t">
          <h2 id="lleg-t">Próximas llegadas</h2>
          <Checkin onHecho={cargar} />
          {llegadas.length === 0 && <p className="vacio">No hay reservas confirmadas por llegar este día.</p>}
          {llegadas.map(r => (
            <div key={r.id} className="linea-item">
              <div><strong style={{ fontSize: 14 }}>{hhmm(r.inicio)} · {r.cliente}</strong><p>{r.cancha} · {r.deporte} · {r.codigo}</p></div>
              <button className="btn chico linea" onClick={() => setDetalle(r)}>Ver</button>
            </div>
          ))}
        </section>
        <section className="tarjeta" aria-labelledby="atn-t">
          <h2 id="atn-t">Para atender</h2>
          <div style={{ display: 'flex', flexDirection: 'column', gap: 10 }}>
            {pagos.length > 0 && <Aviso tipo="ambar"><strong>{pagos.length} {pagos.length === 1 ? 'pago espera' : 'pagos esperan'}</strong> tu revisión. <Link to="/pagos">Revisar ahora</Link></Aviso>}
            {retenidas.map(r => (
              <Aviso key={r.id} tipo="ambar"><strong>{r.cliente}</strong> tiene {r.cancha} retenida {hhmm(r.inicio)}–{hhmm(r.fin)}. Si no paga en <Regresiva hasta={r.expiraEn!} />, se libera sola.</Aviso>
            ))}
            {bloqueos.map(b => <FilaBloqueo key={b.id} bloqueo={b} onQuitado={cargar} />)}
            {pagos.length === 0 && retenidas.length === 0 && bloqueos.length === 0 && <p className="vacio">Nada pendiente. Todo en orden.</p>}
          </div>
        </section>
      </div>

      {detalle && <DetalleReserva reserva={detalle} onCerrar={() => setDetalle(null)} onCambio={() => { setDetalle(null); cargar() }} />}
      {modal === 'manual' && complejo && <ReservaManual complejo={complejo} fecha={fecha} onCerrar={() => setModal(null)} onHecho={() => { setModal(null); cargar() }} />}
      {modal === 'bloqueo' && complejo && <NuevoBloqueo complejo={complejo} fecha={fecha} onCerrar={() => setModal(null)} onHecho={() => { setModal(null); cargar() }} />}
    </>
  )
}

function Checkin({ onHecho }: { onHecho: () => void }) {
  const [codigo, setCodigo] = useState('')
  const [msg, setMsg] = useState<{ tipo: 'ok' | 'error'; texto: string } | null>(null)
  const enviar = async (e: FormEvent) => {
    e.preventDefault()
    try {
      const r = await api<Reserva>('/api/admin/checkin', { method: 'POST', body: { codigo } })
      setMsg({ tipo: 'ok', texto: `Check-in listo: ${r.cliente} · ${r.cancha} ${hhmm(r.inicio)}` })
      setCodigo('')
      onHecho()
    } catch (err) {
      setMsg({ tipo: 'error', texto: err instanceof ApiError ? err.message : 'Error' })
    }
  }
  return (
    <form onSubmit={enviar} style={{ display: 'flex', flexDirection: 'column', gap: 8, marginBottom: 8 }}>
      <div style={{ display: 'flex', gap: 8 }}>
        <label className="campo" style={{ flex: 1 }}>
          <span>Código del ticket (o escanéalo con un lector QR)</span>
          <input value={codigo} onChange={e => setCodigo(e.target.value.toUpperCase())} placeholder="CY-7F3K9Q" maxLength={12} />
        </label>
        <button className="btn prim" style={{ alignSelf: 'flex-end' }} disabled={codigo.length < 4}>Check-in</button>
      </div>
      {msg && <Aviso tipo={msg.tipo}>{msg.texto}</Aviso>}
    </form>
  )
}

function DetalleReserva({ reserva: r, onCerrar, onCambio }: { reserva: Reserva; onCerrar: () => void; onCambio: () => void }) {
  const [error, setError] = useState('')
  const accion = async (fn: () => Promise<unknown>) => {
    try { await fn(); onCambio() } catch (e) { setError(e instanceof ApiError ? e.message : 'Error') }
  }
  return (
    <Modal titulo={r.cliente} onCerrar={onCerrar}>
      <div style={{ display: 'flex', gap: 8, alignItems: 'center' }}><Estado valor={r.estado} /><span className="sub">{r.codigo} · {r.origen === 'manual' ? 'registrada en el complejo' : 'desde la app'}</span></div>
      <dl className="datos">
        <dt>Cancha</dt><dd>{r.cancha} · {r.deporte}</dd>
        <dt>Horario</dt><dd>{hhmm(r.inicio)} – {hhmm(r.fin)}</dd>
        <dt>Total</dt><dd>{bs(r.total)}</dd>
        <dt>Adelanto</dt><dd>{bs(r.adelanto)}</dd>
        {r.expiraEn && <><dt>Retención</dt><dd>quedan <Regresiva hasta={r.expiraEn} /></dd></>}
        {r.checkinEn && <><dt>Check-in</dt><dd>{hhmm(r.checkinEn)}</dd></>}
      </dl>
      {r.pagos.length > 0 && (
        <table className="tabla">
          <thead><tr><th>Pago</th><th>Monto</th><th>Estado</th></tr></thead>
          <tbody>{r.pagos.map(p => <tr key={p.id}><td>{p.tipo} · {p.metodo}</td><td>{bs(p.monto)}</td><td><Estado valor={p.estado} /></td></tr>)}</tbody>
        </table>
      )}
      <Aviso tipo="error">{error}</Aviso>
      <div className="acciones">
        {r.estado === 'Confirmada' && <button className="btn prim" onClick={() => accion(() => api('/api/admin/checkin', { method: 'POST', body: { codigo: r.codigo } }))}>Hacer check-in</button>}
        {(r.estado === 'Pendiente' || r.estado === 'Confirmada') && (
          <button className="btn peligro" onClick={() => confirm('¿Cancelar esta reserva? Se avisará al cliente y, si pagó adelanto, se registrará la devolución.') && accion(() => api(`/api/reservas/${r.id}/cancelar`, { method: 'PATCH' }))}>Cancelar reserva</button>
        )}
      </div>
    </Modal>
  )
}

function ReservaManual({ complejo, fecha, onCerrar, onHecho }: { complejo: ComplejoDetalle; fecha: string; onCerrar: () => void; onHecho: () => void }) {
  const [canchaId, setCanchaId] = useState(complejo.canchas[0]?.id ?? 0)
  const cancha = complejo.canchas.find(c => c.id === canchaId)
  const [deporteId, setDeporteId] = useState(cancha?.deportes[0]?.deporteId ?? 0)
  const [dia, setDia] = useState(fecha)
  const [hora, setHora] = useState<number | null>(null)
  const [horas, setHoras] = useState(1)
  const [email, setEmail] = useState('')
  const [nombre, setNombre] = useState('')
  const [error, setError] = useState('')
  const [alternativas, setAlternativas] = useState<Alternativa[]>([])
  const [disp, setDisp] = useState<Disponibilidad | null>(null)
  const [cargando, setCargando] = useState(false)
  const [enviando, setEnviando] = useState(false)

  useEffect(() => { setDeporteId(cancha?.deportes[0]?.deporteId ?? 0) }, [canchaId]) // eslint-disable-line

  // Horas reales de la cancha ese día (libres, ocupadas y pasadas), igual que en la app
  const cargarDisp = useCallback(async () => {
    // Al cambiar de cancha, el deporte se actualiza un instante después: no se pide con un deporte que esa cancha no tiene
    if (!canchaId || !dia || !cancha?.deportes.some(d => d.deporteId === deporteId)) return
    setCargando(true)
    try {
      setDisp(await api<Disponibilidad>(`/api/canchas/${canchaId}/disponibilidad?fecha=${dia}&deporteId=${deporteId}`))
      setError('')
    } catch (e) {
      setDisp(null); setError(e instanceof ApiError ? e.message : 'No se pudo cargar el horario de la cancha.')
    } finally { setCargando(false) }
  }, [canchaId, deporteId, dia, cancha])
  useEffect(() => { cargarDisp() }, [cargarDisp])
  // Si alguien reserva mientras el formulario está abierto, las horas se actualizan solas
  useCambios(complejo.id, ['reservas'], cargarDisp)

  const bloques = disp?.abierto ? disp.bloques : []
  const indice = hora === null ? -1 : bloques.findIndex(b => horaDe(b.inicio) === hora)
  // Horas seguidas libres desde la elegida (máximo 4): si a las 9 ya hay reserva y llegas a las 7, solo caben 2
  const maxHoras = useMemo(() => {
    if (indice < 0) return 0
    let n = 0
    for (let i = indice; i < bloques.length && bloques[i].estado === 'libre' && n < 4; i++) n++
    return n
  }, [bloques, indice])
  const motivo = useMemo(() => {
    if (indice < 0 || maxHoras === 0 || maxHoras >= 4) return ''
    const hasta = hhmm(bloques[indice + maxHoras - 1].fin)
    return indice + maxHoras >= bloques.length
      ? `Hasta las ${hasta}: a esa hora cierra la cancha.`
      : `Hasta las ${hasta}: desde esa hora la cancha ya está ocupada.`
  }, [bloques, indice, maxHoras])

  // La hora elegida deja de valer si ya no está libre; la duración nunca pasa de lo que cabe
  useEffect(() => {
    if (hora !== null && (indice < 0 || bloques[indice].estado !== 'libre')) setHora(null)
  }, [bloques, indice, hora])
  useEffect(() => { if (maxHoras > 0 && horas > maxHoras) setHoras(maxHoras) }, [maxHoras, horas])
  const total = indice < 0 ? 0 : bloques.slice(indice, indice + Math.min(horas, maxHoras)).reduce((s, b) => s + b.precio, 0)

  const enviar = async (e: FormEvent) => {
    e.preventDefault()
    if (indice < 0 || maxHoras === 0) { setError('Elige una hora libre.'); return }
    const n = Math.min(horas, maxHoras)
    setError(''); setAlternativas([]); setEnviando(true)
    try {
      await api('/api/admin/reservas', { method: 'POST', body: { canchaId, deporteId, inicio: bloques[indice].inicio, fin: bloques[indice + n - 1].fin, clienteEmail: email || null, nombreCliente: nombre || null } })
      onHecho()
    } catch (err) {
      if (err instanceof ApiError) { setError(err.message); if (Array.isArray(err.datos)) setAlternativas(err.datos as Alternativa[]) }
      cargarDisp()
    } finally { setEnviando(false) }
  }
  const libres = bloques.filter(b => b.estado === 'libre').length
  return (
    <Modal titulo="Reserva manual" onCerrar={onCerrar}>
      <p className="texto" style={{ margin: 0 }}>Para clientes que llaman o vienen en persona. Queda confirmada y el adelanto se registra como pagado en efectivo.</p>
      <form onSubmit={enviar} style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
        <div className="fila">
          <label className="campo">Cancha<select value={canchaId} onChange={e => { setCanchaId(Number(e.target.value)); setHora(null) }}>{complejo.canchas.map(c => <option key={c.id} value={c.id}>{c.nombre}</option>)}</select></label>
          <label className="campo">Deporte<select value={deporteId} onChange={e => setDeporteId(Number(e.target.value))}>{cancha?.deportes.map(d => <option key={d.deporteId} value={d.deporteId}>{d.deporte} · {bs(d.precioBase)}/h</option>)}</select></label>
        </div>
        <div className="fila3">
          <label className="campo">Día<input type="date" value={dia} min={hoyBolivia()} onChange={e => { setDia(e.target.value); setHora(null) }} required /></label>
          <label className="campo">Desde
            <select value={hora ?? ''} onChange={e => { setHora(e.target.value === '' ? null : Number(e.target.value)); setHoras(1) }} required disabled={cargando || !disp?.abierto || libres === 0}>
              <option value="">{cargando ? 'Cargando…' : !disp?.abierto ? 'No atiende' : libres === 0 ? 'Sin horas libres' : 'Elige'}</option>
              {bloques.filter(b => b.estado !== 'pasado').map(b => (
                <option key={b.inicio} value={horaDe(b.inicio)} disabled={b.estado !== 'libre'}>{b.hora}{b.estado === 'ocupado' ? ' · ocupada' : ''}</option>
              ))}
            </select>
          </label>
          <label className="campo">Horas
            <select value={Math.min(horas, Math.max(maxHoras, 1))} onChange={e => setHoras(Number(e.target.value))} disabled={maxHoras === 0}>
              {[1, 2, 3, 4].map(h => <option key={h} value={h} disabled={h > maxHoras}>{h}{h > maxHoras && maxHoras > 0 ? ' · no cabe' : ''}</option>)}
            </select>
          </label>
        </div>
        {motivo && <Aviso tipo="gris">{motivo}</Aviso>}
        {indice >= 0 && maxHoras > 0 && (
          <p className="texto" style={{ margin: 0 }}>
            {bloques[indice].hora} – {hhmm(bloques[indice + Math.min(horas, maxHoras) - 1].fin)} · Total {bs(total)}
          </p>
        )}
        <div className="fila">
          <label className="campo">Nombre del cliente<input value={nombre} onChange={e => setNombre(e.target.value)} placeholder="Juan Pérez" maxLength={100} disabled={!!email} /></label>
          <label className="campo">Correo (si tiene cuenta)<input type="email" value={email} onChange={e => setEmail(e.target.value)} placeholder="cliente@correo.com" /></label>
        </div>
        <Aviso tipo="error">{error}</Aviso>
        {alternativas.length > 0 && (
          <Aviso tipo="gris">Horarios libres: {alternativas.map(a => `${a.cancha} ${hhmm(a.inicio)}`).join(' · ')}</Aviso>
        )}
        <div className="acciones" style={{ justifyContent: 'flex-end' }}>
          <button type="button" className="btn" onClick={onCerrar}>Cancelar</button>
          <button className="btn prim" disabled={enviando || indice < 0 || maxHoras === 0}>{enviando ? 'Guardando…' : 'Guardar reserva'}</button>
        </div>
      </form>
    </Modal>
  )
}

/** Bloqueo en "Para atender": se puede quitar (con confirmación en dos pasos, sin ventanas emergentes). */
function FilaBloqueo({ bloqueo: b, onQuitado }: { bloqueo: Bloqueo; onQuitado: () => void }) {
  const [confirmar, setConfirmar] = useState(false)
  const [quitando, setQuitando] = useState(false)
  const [error, setError] = useState('')
  const quitar = async () => {
    setQuitando(true); setError('')
    try { await api(`/api/admin/bloqueos/${b.id}`, { method: 'DELETE' }); onQuitado() }
    catch (e) { setError(e instanceof ApiError ? e.message : 'No se pudo quitar el bloqueo.'); setConfirmar(false) }
    finally { setQuitando(false) }
  }
  return (
    <Aviso tipo="gris">
      <strong>{b.cancha}</strong> bloqueada {hhmm(b.inicio)}–{hhmm(b.fin)}: {b.motivo}.
      {!b.deTorneo && (
        <span style={{ display: 'inline-flex', gap: 6, marginLeft: 8 }}>
          {confirmar
            ? <>
                <button className="btn chico prim" onClick={quitar} disabled={quitando}>{quitando ? 'Quitando…' : 'Sí, liberar'}</button>
                <button className="btn chico" onClick={() => setConfirmar(false)} disabled={quitando}>No</button>
              </>
            : <button className="btn chico linea" onClick={() => setConfirmar(true)}>Quitar bloqueo</button>}
        </span>
      )}
      {error && <span style={{ display: 'block', color: 'var(--rojo)', marginTop: 4 }}>{error}</span>}
    </Aviso>
  )
}

function NuevoBloqueo({ complejo, fecha, onCerrar, onHecho }: { complejo: ComplejoDetalle; fecha: string; onCerrar: () => void; onHecho: () => void }) {
  const [canchaId, setCanchaId] = useState(complejo.canchas[0]?.id ?? 0)
  const [dia, setDia] = useState(fecha)
  const [desde, setDesde] = useState(17)
  const [hasta, setHasta] = useState(19)
  const [motivo, setMotivo] = useState('')
  const [error, setError] = useState('')
  const [resultado, setResultado] = useState<Bloqueo | null>(null)
  // Horas del horario real del complejo ese día (antes fijas de 08:00 a 23:00)
  const horasBloqueo = useMemo(() => horasDelDia(complejo, dia, [], []), [complejo, dia])
  const finBloqueo = [...horasBloqueo.slice(1), horasBloqueo[horasBloqueo.length - 1] + 1]
  useEffect(() => {
    if (!horasBloqueo.includes(desde)) setDesde(horasBloqueo[0])
    if (!finBloqueo.includes(hasta)) setHasta(finBloqueo[Math.min(1, finBloqueo.length - 1)])
  }, [horasBloqueo]) // eslint-disable-line

  const enviar = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    if (hasta <= desde) { setError('La hora final debe ser mayor que la inicial.'); return }
    try {
      setResultado(await api<Bloqueo>('/api/admin/bloqueos', { method: 'POST', body: { canchaId, inicio: isoBolivia(dia, desde), fin: isoBolivia(dia, hasta), motivo } }))
    } catch (err) { setError(err instanceof ApiError ? err.message : 'Error') }
  }
  if (resultado) return (
    <Modal titulo="Cancha bloqueada" onCerrar={onHecho}>
      <Aviso tipo="ok">{resultado.cancha} quedó bloqueada de {hhmm(resultado.inicio)} a {hhmm(resultado.fin)}.</Aviso>
      {resultado.reservasCanceladas > 0 && <Aviso tipo="ambar">Se cancelaron {resultado.reservasCanceladas} reservas que se cruzaban. Los clientes recibieron el aviso y se registró la devolución de sus adelantos.</Aviso>}
      <button className="btn prim" onClick={onHecho}>Listo</button>
    </Modal>
  )
  return (
    <Modal titulo="Bloquear horario" onCerrar={onCerrar}>
      <form onSubmit={enviar} style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
        <label className="campo">Cancha<select value={canchaId} onChange={e => setCanchaId(Number(e.target.value))}>{complejo.canchas.map(c => <option key={c.id} value={c.id}>{c.nombre}</option>)}</select></label>
        <div className="fila3">
          <label className="campo">Día<input type="date" value={dia} onChange={e => setDia(e.target.value)} required /></label>
          <label className="campo">Desde<select value={desde} onChange={e => setDesde(Number(e.target.value))}>{horasBloqueo.map(h => <option key={h} value={h}>{String(h).padStart(2, '0')}:00</option>)}</select></label>
          <label className="campo">Hasta<select value={hasta} onChange={e => setHasta(Number(e.target.value))}>{finBloqueo.map(h => <option key={h} value={h}>{String(h % 24).padStart(2, '0')}:00</option>)}</select></label>
        </div>
        <label className="campo">Motivo<input value={motivo} onChange={e => setMotivo(e.target.value)} required minLength={3} placeholder="Mantenimiento, lluvia, evento privado…" /></label>
        <Aviso tipo="ambar">Si hay reservas en ese horario, se cancelan y se avisa a los clientes.</Aviso>
        <Aviso tipo="error">{error}</Aviso>
        <div className="acciones" style={{ justifyContent: 'flex-end' }}>
          <button type="button" className="btn" onClick={onCerrar}>Cancelar</button>
          <button className="btn prim">Bloquear</button>
        </div>
      </form>
    </Modal>
  )
}
