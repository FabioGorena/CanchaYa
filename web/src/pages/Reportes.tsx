import { useCallback, useEffect, useState } from 'react'
import { ApiError, api, bs, hoyBolivia } from '../api'
import { Aviso } from '../components/Comunes'
import { useSesion } from '../sesion'
import { useCambios } from '../tiempoReal'
import type { Reporte } from '../types'

const RANGOS = [{ d: 7, t: '7 días' }, { d: 30, t: '30 días' }, { d: 90, t: '3 meses' }]
const hh = (h: number) => `${String(h).padStart(2, '0')}:00`
const dm = (f: string) => { const [, m, d] = f.split('-'); return `${Number(d)}/${Number(m)}` }
// Rampa secuencial de un solo tono (verde de la marca), de claro a oscuro
const RAMPA = ['#EEF6F0', '#CFE8D6', '#A3D3B1', '#6DB886', '#3F9A60', '#15803D']

function restar(fecha: string, dias: number) {
  const d = new Date(fecha + 'T12:00:00'); d.setDate(d.getDate() - dias + 1)
  return d.toISOString().slice(0, 10)
}

/** Reportes del complejo: lo que entra, qué canchas rinden, a qué horas y quiénes vuelven. */
export function Reportes() {
  const { complejoId } = useSesion()
  const [dias, setDias] = useState(30)
  const [r, setR] = useState<Reporte | null>(null)
  const [error, setError] = useState('')
  const [tabla, setTabla] = useState(false)

  const cargar = useCallback(() => {
    if (!complejoId) return
    const hasta = hoyBolivia()
    api<Reporte>(`/api/admin/complejos/${complejoId}/reportes?desde=${restar(hasta, dias)}&hasta=${hasta}`)
      .then(x => { setR(x); setError('') }).catch(e => setError(e instanceof ApiError ? e.message : 'Error'))
  }, [complejoId, dias])
  useEffect(() => { cargar() }, [cargar])
  useCambios(complejoId, ['reservas', 'pagos'], cargar)

  return (
    <>
      <header className="cabecera">
        <div><p className="sub">Tu negocio en números</p><h1>Reportes</h1></div>
        <div className="segmentos" role="group" aria-label="Periodo">
          {RANGOS.map(x => <button key={x.d} aria-pressed={dias === x.d} onClick={() => setDias(x.d)}>{x.t}</button>)}
        </div>
      </header>
      <Aviso tipo="error">{error}</Aviso>
      {!r ? <p className="vacio">Cargando…</p> : <>
        <section className="kpis escalon" aria-label="Resumen">
          <div className="tarjeta kpi"><p>Ingresos</p><p className="valor">{bs(r.resumen.ingresos)}</p><p>ticket promedio {bs(r.resumen.ticketPromedio)}</p></div>
          <div className="tarjeta kpi"><p>Reservas jugadas</p><p className="valor">{r.resumen.reservas}</p><p>{r.resumen.porcentajeApp} % llegaron por la app</p></div>
          <div className="tarjeta kpi"><p>Ocupación</p><p className="valor">{r.resumen.ocupacion}%</p><div className="barra"><div style={{ transform: `scaleX(${r.resumen.ocupacion / 100})` }} /></div></div>
          <div className="tarjeta kpi"><p>Cancelaciones · inasistencias</p><p className="valor">{r.resumen.cancelaciones} · {r.resumen.inasistencias}</p><p>en el periodo</p></div>
        </section>

        <section className="tarjeta">
          <div className="cabecera" style={{ alignItems: 'center', marginBottom: 12 }}>
            <h2 style={{ margin: 0 }}>Ingresos por día</h2>
            <button className="btn chico" onClick={() => setTabla(t => !t)} aria-pressed={tabla}>{tabla ? 'Ver gráfico' : 'Ver tabla'}</button>
          </div>
          {tabla ? (
            <div className="desborde" style={{ maxHeight: 320 }}>
              <table className="tabla"><thead><tr><th>Día</th><th>Reservas</th><th>Ingresos</th></tr></thead>
                <tbody>{r.porDia.map(d => <tr key={d.fecha}><td>{dm(d.fecha)}</td><td>{d.reservas}</td><td>{bs(d.ingresos)}</td></tr>)}</tbody></table>
            </div>
          ) : <Barras datos={r.porDia} />}
        </section>

        <div className="dos">
          <section className="tarjeta">
            <h2>Ocupación por cancha</h2>
            <div className="escalon" style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
              {r.porCancha.map(c => (
                <div key={c.canchaId} className="fila-bar" title={`${c.cancha}: ${c.horasReservadas} de ${c.horasAbiertas} horas · ${bs(c.ingresos)}`}>
                  <div className="fila-bar-txt"><strong>{c.cancha}</strong><span>{c.ocupacion}% · {bs(c.ingresos)}</span></div>
                  <div className="pista"><div style={{ transform: `scaleX(${Math.min(1, c.ocupacion / 100)})` }} /></div>
                </div>
              ))}
            </div>
          </section>
          <section className="tarjeta">
            <h2>¿A qué hora juegan?</h2>
            <Horas datos={r.porHora} />
            <div style={{ display: 'flex', gap: 10, flexWrap: 'wrap', marginTop: 14 }}>
              {r.horasPico.length > 0 && <Aviso tipo="ok"><strong>Horas pico:</strong> {r.horasPico.map(hh).join(', ')}</Aviso>}
              <Aviso tipo="ambar"><strong>Horas muertas:</strong> {r.horasMuertas.map(hh).join(', ')}. Una promoción en esas horas puede llenarlas.</Aviso>
            </div>
          </section>
        </div>

        <div className="dos">
          <section className="tarjeta">
            <h2>Deportes</h2>
            {r.porDeporte.length === 0 ? <p className="vacio">Sin reservas en el periodo.</p> : (
              <div style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
                {r.porDeporte.map(d => {
                  const max = Math.max(...r.porDeporte.map(x => x.reservas))
                  return (
                    <div key={d.nombre} className="fila-bar" title={`${d.nombre}: ${d.reservas} reservas · ${bs(d.ingresos)}`}>
                      <div className="fila-bar-txt"><strong>{d.nombre}</strong><span>{d.reservas} · {bs(d.ingresos)}</span></div>
                      <div className="pista"><div style={{ transform: `scaleX(${d.reservas / max})` }} /></div>
                    </div>
                  )
                })}
              </div>
            )}
          </section>
          <section className="tarjeta" style={{ padding: 0, overflow: 'hidden' }}>
            <h2 style={{ padding: '18px 18px 0' }}>Clientes frecuentes</h2>
            {r.clientes.length === 0 ? <p className="vacio" style={{ padding: 18 }}>Aún no hay clientes que repitan.</p> : (
              <table className="tabla">
                <thead><tr><th style={{ paddingLeft: 18 }}>Cliente</th><th>Reservas</th><th>Gastó</th><th>Faltas</th></tr></thead>
                <tbody>{r.clientes.map((c, i) => (
                  <tr key={c.cliente}><td style={{ paddingLeft: 18 }}>{i === 0 && '★ '}<strong>{c.cliente}</strong></td><td>{c.reservas}</td><td>{bs(c.gastado)}</td><td>{c.inasistencias > 0 ? <span className="estado Cancelada">{c.inasistencias}</span> : '—'}</td></tr>
                ))}</tbody>
              </table>
            )}
          </section>
        </div>
      </>}
    </>
  )
}

/** Barras verticales de ingresos por día, con tooltip al pasar el mouse o tocar. */
function Barras({ datos }: { datos: Reporte['porDia'] }) {
  const [sel, setSel] = useState<number | null>(null)
  const max = Math.max(1, ...datos.map(d => d.ingresos))
  const paso = datos.length > 45 ? 14 : datos.length > 14 ? 5 : 1
  const total = datos.reduce((s, d) => s + d.ingresos, 0)
  if (total === 0) return <p className="vacio">Todavía no hay ingresos en este periodo.</p>
  return (
    <div className="grafico" role="img" aria-label={`Ingresos por día. Máximo ${bs(max)}.`} onMouseLeave={() => setSel(null)}>
      <div className="eje-y" aria-hidden="true"><span>{bs(max)}</span><span>{bs(max / 2)}</span><span>Bs 0</span></div>
      <div className="barras" style={{ gridTemplateColumns: `repeat(${datos.length}, minmax(0, 1fr))` }}>
        {datos.map((d, i) => (
          <div key={d.fecha} className={`col ${sel === i ? 'sel' : ''}`} onMouseEnter={() => setSel(i)} onClick={() => setSel(i)}>
            <div className="bar" style={{ transform: `scaleY(${d.ingresos / max})` }} />
            {i % paso === 0 && <span className="eje-x">{dm(d.fecha)}</span>}
            {sel === i && <div className="tip" style={{ left: i > datos.length * 0.7 ? 'auto' : '50%', right: i > datos.length * 0.7 ? 0 : 'auto' }}><strong>{dm(d.fecha)}</strong><br />{bs(d.ingresos)} · {d.reservas} reservas</div>}
          </div>
        ))}
      </div>
    </div>
  )
}

/** Franja de 24 horas: más oscuro = más reservas empiezan a esa hora. */
function Horas({ datos }: { datos: Reporte['porHora'] }) {
  const visibles = datos.filter(h => h.hora >= 7 && h.hora <= 23)
  const max = Math.max(1, ...visibles.map(h => h.reservas))
  return (
    <div>
      <div className="calor" role="img" aria-label="Reservas por hora de inicio">
        {visibles.map(h => {
          const n = h.reservas === 0 ? 0 : Math.min(RAMPA.length - 1, 1 + Math.floor((h.reservas / max) * (RAMPA.length - 2)))
          return <div key={h.hora} className="celda" style={{ background: RAMPA[n] }} title={`${hh(h.hora)}: ${h.reservas} reservas`}><span>{h.hora}</span></div>
        })}
      </div>
      <div className="leyenda" style={{ marginTop: 8 }} aria-hidden="true">
        <span>Menos</span>{RAMPA.map(c => <i key={c} className="muestra" style={{ background: c }} />)}<span>Más</span>
      </div>
    </div>
  )
}
