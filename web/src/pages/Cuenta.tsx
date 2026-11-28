import { useCallback, useEffect, useState } from 'react'
import { ApiError, api, bs, subirImagen } from '../api'
import { Aviso, Modal } from '../components/Comunes'
import { useSesion } from '../sesion'
import type { CuentaComplejo, Liquidacion } from '../types'
import { useCambios } from '../tiempoReal'

const fecha = (d: string) => d.split('-').reverse().join('/')
const NOMBRE: Record<string, string> = { pendiente: 'Por pagar', en_revision: 'En revisión', pagada: 'Pagada', liquidada: 'En liquidación', anulada: 'Anulada' }

/** Lo que el complejo le debe a CanchaYa por las reservas que llegan desde la app. */
export function Cuenta() {
  const { complejoId } = useSesion()
  const [c, setC] = useState<CuentaComplejo | null>(null)
  const [pagar, setPagar] = useState<Liquidacion | null>(null)
  const [msg, setMsg] = useState<{ tipo: 'ok' | 'error'; texto: string } | null>(null)

  const cargar = useCallback(() => {
    if (!complejoId) return
    api<CuentaComplejo>(`/api/admin/complejos/${complejoId}/cuenta`).then(setC).catch(e => setMsg({ tipo: 'error', texto: e instanceof ApiError ? e.message : 'Error' }))
  }, [complejoId])
  useEffect(() => { cargar() }, [cargar])
  useCambios(complejoId, ['cuenta'], cargar)

  if (!c) return msg ? <Aviso tipo="error">{msg.texto}</Aviso> : <p className="vacio">Cargando…</p>
  const abiertas = c.liquidaciones.filter(l => l.estado !== 'pagada')

  return (
    <>
      <header>
        <p className="sub">Tu cuenta con CanchaYa</p>
        <h1>Comisiones</h1>
        <p className="texto">Por cada reserva que llega desde la app y se confirma, CanchaYa cobra el <strong>{c.porcentaje} %</strong> del total. Las reservas que registras tú a mano no pagan comisión. Cada mes se hace el corte y tienes {c.diasParaPagar} días para pagar.</p>
      </header>
      {msg && <Aviso tipo={msg.tipo}>{msg.texto}</Aviso>}
      {c.tieneVencidas && <Aviso tipo="error">Tienes una liquidación vencida. Págala para que tu complejo siga apareciendo en la app.</Aviso>}

      <section className="kpis escalon" aria-label="Resumen de la cuenta" style={{ gridTemplateColumns: 'repeat(3, minmax(0, 1fr))' }}>
        <div className="tarjeta kpi"><p>Acumulado este periodo</p><p className="valor">{bs(c.porLiquidar)}</p><p>{c.reservasPorLiquidar} reservas desde la app</p></div>
        <div className="tarjeta kpi"><p>Por pagar</p><p className="valor" style={{ color: c.adeudado > 0 ? 'var(--ambar)' : undefined }}>{bs(c.adeudado)}</p><p>{abiertas.length} {abiertas.length === 1 ? 'liquidación abierta' : 'liquidaciones abiertas'}</p></div>
        <div className="tarjeta kpi"><p>Comisión</p><p className="valor">{c.porcentaje} %</p><p>del total de cada reserva</p></div>
      </section>

      <section className="tarjeta" style={{ padding: 0, overflow: 'hidden' }}>
        <h2 style={{ padding: '18px 18px 0' }}>Liquidaciones</h2>
        {c.liquidaciones.length === 0 ? <p className="vacio" style={{ padding: 18 }}>Todavía no hubo cortes. El primero se hace el 1 del próximo mes.</p> : (
          <div className="desborde">
            <table className="tabla">
              <thead><tr><th style={{ paddingLeft: 18 }}>Periodo</th><th>Reservas</th><th>Total</th><th>Vence</th><th>Estado</th><th /></tr></thead>
              <tbody>
                {c.liquidaciones.map(l => (
                  <tr key={l.id}>
                    <td style={{ paddingLeft: 18 }}>{fecha(l.desde)} al {fecha(l.hasta)}</td>
                    <td>{l.reservas}</td>
                    <td style={{ fontWeight: 700 }}>{bs(l.total)}</td>
                    <td>{fecha(l.venceEn)}</td>
                    <td><span className={`estado ${l.vencida ? 'Cancelada' : l.estado === 'pagada' ? 'Confirmada' : 'Pendiente'}`}>{l.vencida ? 'Vencida' : NOMBRE[l.estado]}</span></td>
                    <td style={{ textAlign: 'right', paddingRight: 18 }}>{l.estado === 'pendiente' && <button className="btn chico prim" onClick={() => setPagar(l)}>Pagar</button>}</td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
      </section>

      <section className="tarjeta" style={{ padding: 0, overflow: 'hidden' }}>
        <h2 style={{ padding: '18px 18px 0' }}>Detalle por reserva</h2>
        {c.comisiones.length === 0 ? <p className="vacio" style={{ padding: 18 }}>Aún no hay reservas desde la app.</p> : (
          <div className="desborde">
            <table className="tabla">
              <thead><tr><th style={{ paddingLeft: 18 }}>Reserva</th><th>Cancha</th><th>Total</th><th>Comisión</th><th>Estado</th></tr></thead>
              <tbody>
                {c.comisiones.map(x => (
                  <tr key={x.id}>
                    <td style={{ paddingLeft: 18 }}><strong>{x.codigo}</strong><br /><span className="sub">{x.inicio.slice(0, 10).split('-').reverse().join('/')}</span></td>
                    <td>{x.cancha}</td>
                    <td>{bs(x.base)}</td>
                    <td style={{ fontWeight: 700 }}>{bs(x.monto)} <span className="sub">({x.porcentaje} %)</span></td>
                    <td><span className={`estado ${x.estado === 'anulada' ? 'Expirada' : x.estado === 'liquidada' ? 'Confirmada' : 'Pendiente'}`}>{x.estado === 'pendiente' ? 'Acumulada' : NOMBRE[x.estado]}</span></td>
                  </tr>
                ))}
              </tbody>
            </table>
          </div>
        )}
        <p className="sub" style={{ padding: '0 18px 18px' }}>Si una reserva se cancela y se devuelve el adelanto, su comisión se anula.</p>
      </section>

      {pagar && <PagarLiquidacion l={pagar} qr={c.qrPlataforma} onCerrar={() => setPagar(null)} onHecho={() => { setPagar(null); setMsg({ tipo: 'ok', texto: 'Comprobante enviado. CanchaYa lo confirmará pronto.' }); cargar() }} />}
    </>
  )
}

function PagarLiquidacion({ l, qr, onCerrar, onHecho }: { l: Liquidacion; qr: string | null; onCerrar: () => void; onHecho: () => void }) {
  const [error, setError] = useState('')
  const [subiendo, setSubiendo] = useState(false)
  const subir = async (f: File) => {
    setSubiendo(true); setError('')
    try {
      const url = await subirImagen(f)
      await api(`/api/admin/liquidaciones/${l.id}/comprobante`, { method: 'POST', body: { comprobanteUrl: url } })
      onHecho()
    } catch (e) { setError(e instanceof ApiError ? e.message : 'Error') } finally { setSubiendo(false) }
  }
  return (
    <Modal titulo={`Pagar ${bs(l.total)}`} onCerrar={onCerrar}>
      <p className="texto" style={{ margin: 0 }}>Escanea el QR de CanchaYa con la app de tu banco, paga {bs(l.total)} y sube la captura del comprobante.</p>
      {qr ? <img src={qr} alt="QR de pago de CanchaYa" style={{ width: '100%', maxHeight: 300, objectFit: 'contain', borderRadius: 12, border: '1px solid var(--borde)' }} />
        : <Aviso tipo="gris">CanchaYa todavía no publicó su QR. Escríbenos para coordinar el pago.</Aviso>}
      <Aviso tipo="error">{error}</Aviso>
      <label className="btn prim" style={{ cursor: 'pointer' }}>
        {subiendo ? 'Subiendo…' : 'Subir comprobante'}
        <input type="file" accept="image/png,image/jpeg,image/webp" hidden disabled={subiendo} onChange={e => { const f = e.target.files?.[0]; if (f) subir(f) }} />
      </label>
    </Modal>
  )
}
