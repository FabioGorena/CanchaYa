import { useCallback, useEffect, useState } from 'react'
import { ApiError, api, bs, subirImagen } from '../api'
import { Aviso } from '../components/Comunes'
import type { CobrosResumen, Liquidacion, Parametros } from '../types'
import { useCambios } from '../tiempoReal'

const err = (e: unknown) => (e instanceof ApiError ? e.message : 'Error')
const fecha = (d: string) => d.split('-').reverse().join('/')

/** Lo que cobra CanchaYa: comisiones acumuladas, cortes y pagos por confirmar. */
export function SuperCobros() {
  const [r, setR] = useState<CobrosResumen | null>(null)
  const [p, setP] = useState<Parametros | null>(null)
  const [msg, setMsg] = useState<{ tipo: 'ok' | 'error'; texto: string } | null>(null)

  const cargar = useCallback(async () => {
    const [a, b] = await Promise.all([api<CobrosResumen>('/api/super/cobros'), api<Parametros>('/api/super/parametros')])
    setR(a); setP(b)
  }, [])
  useEffect(() => { cargar().catch(e => setMsg({ tipo: 'error', texto: err(e) })) }, [cargar])
  useCambios(null, ['cobros'], () => { cargar().catch(() => {}) })

  const corte = async (complejoId: number | null) => {
    if (!confirm(complejoId ? '¿Hacer el corte de este complejo con todo lo acumulado hasta hoy?' : '¿Hacer el corte de todos los complejos con lo acumulado hasta hoy?')) return
    try {
      const hoy = new Date(Date.now() - 4 * 3600e3).toISOString().slice(0, 10)
      const n = await api<Liquidacion[]>('/api/super/liquidaciones', { method: 'POST', body: { complejoId, hasta: hoy } })
      setMsg({ tipo: 'ok', texto: `Se generaron ${n.length} liquidaciones por ${bs(n.reduce((s, l) => s + l.total, 0))}. Los dueños ya recibieron el aviso.` })
      cargar()
    } catch (e) { setMsg({ tipo: 'error', texto: err(e) }) }
  }

  const revisar = async (l: Liquidacion, aprobar: boolean) => {
    const motivo = aprobar ? null : prompt('¿Por qué se rechaza el pago?') ?? ''
    try {
      await api(`/api/super/liquidaciones/${l.id}`, { method: 'PATCH', body: { aprobar, motivo } })
      setMsg({ tipo: 'ok', texto: aprobar ? `Pago de ${l.complejo} confirmado.` : `Pago de ${l.complejo} rechazado.` })
      cargar()
    } catch (e) { setMsg({ tipo: 'error', texto: err(e) }) }
  }

  const comision = async (id: number, valor: number) => {
    try { await api(`/api/super/complejos/${id}/comision`, { method: 'PUT', body: { porcentaje: valor } }); setMsg({ tipo: 'ok', texto: 'Comisión actualizada. Aplica a las próximas reservas.' }); cargar() }
    catch (e) { setMsg({ tipo: 'error', texto: err(e) }) }
  }

  if (!r || !p) return msg ? <Aviso tipo="error">{msg.texto}</Aviso> : <p className="vacio">Cargando…</p>

  return (
    <>
      <header className="cabecera">
        <div><p className="sub">Administración del sistema</p><h1>Cobros de CanchaYa</h1>
          <p className="texto">Cada reserva confirmada desde la app suma una comisión. El 1 de cada mes se hace el corte solo; también puedes hacerlo ahora.</p></div>
        <button className="btn prim" onClick={() => corte(null)} disabled={r.totalPorLiquidar === 0}>Hacer corte de todos</button>
      </header>
      {msg && <Aviso tipo={msg.tipo}>{msg.texto}</Aviso>}

      <section className="kpis escalon" style={{ gridTemplateColumns: 'repeat(3, minmax(0, 1fr))' }}>
        <div className="tarjeta kpi"><p>Acumulado sin cortar</p><p className="valor">{bs(r.totalPorLiquidar)}</p><p>se cobrará en el próximo corte</p></div>
        <div className="tarjeta kpi"><p>Por cobrar</p><p className="valor" style={{ color: r.totalAdeudado ? 'var(--ambar)' : undefined }}>{bs(r.totalAdeudado)}</p><p>liquidaciones sin pagar</p></div>
        <div className="tarjeta kpi"><p>Cobrado este mes</p><p className="valor" style={{ color: 'var(--verde)' }}>{bs(r.cobradoEsteMes)}</p><p>pagos confirmados</p></div>
      </section>

      {r.porRevisar.length > 0 && (
        <section className="tarjeta">
          <h2>Pagos por confirmar · {r.porRevisar.length}</h2>
          <div className="escalon" style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
            {r.porRevisar.map(l => (
              <div key={l.id} style={{ display: 'flex', gap: 16, alignItems: 'center', flexWrap: 'wrap', border: '1px solid var(--borde)', borderRadius: 12, padding: 12 }}>
                {l.comprobanteUrl && <a href={l.comprobanteUrl} target="_blank" rel="noreferrer"><img src={l.comprobanteUrl} alt="Comprobante" style={{ width: 72, height: 96, objectFit: 'cover', borderRadius: 8, border: '1px solid var(--borde)' }} /></a>}
                <div style={{ flex: 1, minWidth: 180 }}><strong>{l.complejo}</strong><p className="sub">{fecha(l.desde)} al {fecha(l.hasta)} · {l.reservas} reservas</p><p style={{ margin: '4px 0 0', fontWeight: 700, fontSize: 18 }}>{bs(l.total)}</p></div>
                <div className="acciones"><button className="btn chico peligro" onClick={() => revisar(l, false)}>Rechazar</button><button className="btn chico prim" onClick={() => revisar(l, true)}>Confirmar pago</button></div>
              </div>
            ))}
          </div>
        </section>
      )}

      <section className="tarjeta" style={{ padding: 0, overflow: 'hidden' }}>
        <h2 style={{ padding: '18px 18px 0' }}>Por complejo</h2>
        <div className="desborde">
          <table className="tabla">
            <thead><tr><th style={{ paddingLeft: 18 }}>Complejo</th><th>Comisión</th><th>Acumulado</th><th>Debe</th><th /></tr></thead>
            <tbody>
              {r.complejos.map(c => (
                <tr key={c.complejoId}>
                  <td style={{ paddingLeft: 18 }}><strong>{c.complejo}</strong><br /><span className="sub">{c.estado}</span></td>
                  <td>
                    <label style={{ display: 'inline-flex', alignItems: 'center', gap: 4 }}>
                      <input type="number" min={0} max={30} step={0.5} defaultValue={c.porcentaje} aria-label={`Comisión de ${c.complejo}`} className="btn chico" style={{ width: 72, padding: '0 8px' }}
                        onBlur={e => Number(e.target.value) !== c.porcentaje && comision(c.complejoId, Number(e.target.value))} /> %
                    </label>
                  </td>
                  <td>{bs(c.porLiquidar)} <span className="sub">({c.reservasPorLiquidar})</span></td>
                  <td>{c.adeudado > 0 ? <span className={`estado ${c.tieneVencidas ? 'Cancelada' : 'Pendiente'}`}>{bs(c.adeudado)}{c.tieneVencidas ? ' · vencida' : ''}</span> : '—'}</td>
                  <td style={{ textAlign: 'right', paddingRight: 18 }}>{c.porLiquidar > 0 && <button className="btn chico" onClick={() => corte(c.complejoId)}>Hacer corte</button>}</td>
                </tr>
              ))}
            </tbody>
          </table>
        </div>
      </section>

      <Configuracion p={p} onGuardado={x => { setP(x); setMsg({ tipo: 'ok', texto: 'Parámetros guardados.' }) }} onError={t => setMsg({ tipo: 'error', texto: t })} />
    </>
  )
}

function Configuracion({ p, onGuardado, onError }: { p: Parametros; onGuardado: (p: Parametros) => void; onError: (t: string) => void }) {
  const [f, setF] = useState(p)
  const guardar = async () => {
    try { onGuardado(await api<Parametros>('/api/super/parametros', { method: 'PUT', body: f })) } catch (e) { onError(err(e)) }
  }
  return (
    <section className="tarjeta" style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
      <h2 style={{ margin: 0 }}>Configuración de cobro</h2>
      <div style={{ display: 'flex', gap: 20, flexWrap: 'wrap', alignItems: 'flex-start' }}>
        <div style={{ display: 'flex', flexDirection: 'column', gap: 12, flex: '1 1 260px' }}>
          <label className="campo">Comisión para complejos nuevos (%)<input type="number" min={0} max={30} step={0.5} value={f.comisionDefecto} onChange={e => setF({ ...f, comisionDefecto: Number(e.target.value) })} /></label>
          <label className="campo">Días para pagar cada liquidación<input type="number" min={1} max={60} value={f.diasParaPagar} onChange={e => setF({ ...f, diasParaPagar: Number(e.target.value) })} /></label>
        </div>
        <div style={{ display: 'flex', gap: 12, alignItems: 'center' }}>
          <div style={{ width: 120, height: 120, borderRadius: 12, border: '1px dashed var(--borde-fuerte)', display: 'grid', placeItems: 'center', overflow: 'hidden', background: '#fafbf9' }}>
            {f.qrPlataforma ? <img src={f.qrPlataforma} alt="QR de CanchaYa" style={{ width: '100%', height: '100%', objectFit: 'contain' }} /> : <span className="sub">Sin QR</span>}
          </div>
          <label className="btn chico" style={{ cursor: 'pointer' }}>QR donde pagan los complejos
            <input type="file" accept="image/png,image/jpeg,image/webp" hidden onChange={async e => { const x = e.target.files?.[0]; if (x) try { setF({ ...f, qrPlataforma: await subirImagen(x) }) } catch (y) { onError(err(y)) } }} />
          </label>
        </div>
      </div>
      <div className="acciones" style={{ justifyContent: 'flex-end' }}><button className="btn prim" onClick={guardar}>Guardar</button></div>
    </section>
  )
}
