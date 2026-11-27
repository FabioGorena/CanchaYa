import { useCallback, useEffect, useState } from 'react'
import { ApiError, api, bs, hhmm } from '../api'
import { Aviso, Estado, Regresiva } from '../components/Comunes'
import { useSesion } from '../sesion'
import type { PagoPendiente } from '../types'
import { useCambios } from '../tiempoReal'

export function Pagos() {
  const { complejoId } = useSesion()
  const [lista, setLista] = useState<PagoPendiente[]>([])
  const [selId, setSelId] = useState<number | null>(null)
  const [motivo, setMotivo] = useState('')
  const [msg, setMsg] = useState<{ tipo: 'ok' | 'error'; texto: string } | null>(null)
  const [, setTic] = useState(0)

  const cargar = useCallback(async () => {
    if (!complejoId) return
    const p = await api<PagoPendiente[]>(`/api/admin/complejos/${complejoId}/pagos/pendientes`)
    setLista(p)
    setSelId(actual => (actual && p.some(x => x.pagoId === actual) ? actual : p[0]?.pagoId ?? null))
  }, [complejoId])

  useEffect(() => { cargar().catch(() => {}) }, [cargar])
  useCambios(complejoId, ['pagos', 'reservas'], () => { cargar().catch(() => {}) })
  useEffect(() => { const t = setInterval(() => cargar().catch(() => {}), 120000); return () => clearInterval(t) }, [cargar])
  useEffect(() => { const t = setInterval(() => setTic(x => x + 1), 1000); return () => clearInterval(t) }, [])

  const sel = lista.find(p => p.pagoId === selId)

  const validar = async (aprobar: boolean) => {
    if (!sel) return
    if (!aprobar && !motivo.trim() && sel.tipo === 'adelanto') { setMsg({ tipo: 'error', texto: 'Escribe el motivo del rechazo para que el cliente sepa qué corregir.' }); return }
    try {
      const r = await api<{ estado: string; cliente: string }>(`/api/admin/pagos/${sel.pagoId}/validar`, { method: 'PATCH', body: { aprobar, motivo: motivo || null } })
      setMsg({ tipo: 'ok', texto: sel.tipo === 'reembolso' ? `Devolución a ${r.cliente} marcada como hecha.` : aprobar ? `Pago aprobado: la reserva de ${r.cliente} quedó Confirmada.` : `Comprobante rechazado. ${r.cliente} tiene 10 minutos para enviar otro.` })
      setMotivo('')
      await cargar()
    } catch (e) { setMsg({ tipo: 'error', texto: e instanceof ApiError ? e.message : 'Error' }) }
  }

  return (
    <>
      <header>
        <h1>Validación de pagos</h1>
        <p className="texto">Revisa el comprobante del adelanto. Al aprobarlo, la reserva pasa a <strong>Confirmada</strong> y el cliente recibe su ticket. Los reembolsos se marcan aquí cuando ya devolviste el dinero.</p>
      </header>
      {msg && <Aviso tipo={msg.tipo}>{msg.texto}</Aviso>}

      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 20, alignItems: 'flex-start' }}>
        <section className="tarjeta" style={{ flex: '999 1 520px', minWidth: 0, padding: 0, overflow: 'hidden' }} aria-label="Pagos por revisar">
          {lista.length === 0 ? <p className="vacio" style={{ padding: 20 }}>No hay pagos por revisar.</p> : (
            <div className="desborde">
              <table className="tabla">
                <thead><tr><th style={{ paddingLeft: 18 }}>Cliente</th><th>Reserva</th><th>Tipo</th><th>Monto</th><th>Tiempo</th></tr></thead>
                <tbody>
                  {lista.map(p => (
                    <tr key={p.pagoId} className={`clic ${p.pagoId === selId ? 'sel' : ''}`} onClick={() => { setSelId(p.pagoId); setMsg(null) }}>
                      <td style={{ paddingLeft: 18 }}><strong>{p.reserva.cliente}</strong></td>
                      <td>{p.reserva.cancha}<br /><span className="sub">{p.reserva.inicio.slice(0, 10)} · {hhmm(p.reserva.inicio)}–{hhmm(p.reserva.fin)}</span></td>
                      <td>{p.tipo === 'reembolso' ? 'Devolver' : 'Adelanto'}</td>
                      <td style={{ fontWeight: 600 }}>{bs(p.monto)}</td>
                      <td>{p.tipo === 'adelanto' && p.reserva.expiraEn ? <span className="estado pendiente"><Regresiva hasta={p.reserva.expiraEn} /></span> : '—'}</td>
                    </tr>
                  ))}
                </tbody>
              </table>
            </div>
          )}
        </section>

        {sel && (
          <aside className="tarjeta" style={{ flex: '1 1 340px', maxWidth: 420, display: 'flex', flexDirection: 'column', gap: 14 }} aria-label="Detalle del pago">
            <div style={{ display: 'flex', justifyContent: 'space-between' }}>
              <div><p className="sub" style={{ color: 'var(--azul)', fontWeight: 600, textTransform: 'uppercase', fontSize: 12 }}>{sel.tipo === 'reembolso' ? 'Devolución' : 'Comprobante'}</p><h2 style={{ margin: '4px 0 0' }}>{sel.reserva.cliente}</h2></div>
              <span className="sub">{sel.reserva.codigo}</span>
            </div>
            {sel.comprobanteUrl ? (
              <a href={sel.comprobanteUrl} target="_blank" rel="noreferrer">
                <img src={sel.comprobanteUrl} alt="Comprobante enviado por el cliente" style={{ width: '100%', maxHeight: 320, objectFit: 'contain', borderRadius: 12, border: '1px solid var(--borde)', background: '#f7f9f6' }}
                  onError={e => { (e.target as HTMLImageElement).style.display = 'none' }} />
                <span style={{ fontSize: 13 }}>Abrir comprobante en otra pestaña</span>
              </a>
            ) : sel.tipo === 'reembolso' ? <Aviso tipo="ambar">Devuelve {bs(sel.monto)} al cliente (por QR o en efectivo) y márcalo como hecho.</Aviso> : null}
            <dl className="datos">
              <dt>Cancha</dt><dd>{sel.reserva.cancha} · {sel.reserva.deporte}</dd>
              <dt>Horario</dt><dd>{sel.reserva.inicio.slice(0, 10)}, {hhmm(sel.reserva.inicio)} a {hhmm(sel.reserva.fin)}</dd>
              <dt>Total</dt><dd>{bs(sel.reserva.total)}</dd>
              <dt>{sel.tipo === 'reembolso' ? 'A devolver' : 'Adelanto'}</dt><dd>{bs(sel.monto)}</dd>
              <dt>Reserva</dt><dd><Estado valor={sel.reserva.estado} /></dd>
            </dl>
            {sel.tipo === 'adelanto' ? (
              <>
                <label className="campo">Motivo (si se rechaza)<textarea rows={2} value={motivo} onChange={e => setMotivo(e.target.value)} placeholder="Ej.: el monto no coincide" /></label>
                <div style={{ display: 'flex', gap: 10 }}>
                  <button className="btn peligro" style={{ flex: 1 }} onClick={() => validar(false)}>Rechazar</button>
                  <button className="btn prim" style={{ flex: 2 }} onClick={() => validar(true)}>Aprobar y confirmar</button>
                </div>
              </>
            ) : <button className="btn prim" onClick={() => validar(true)}>Marcar devolución como hecha</button>}
          </aside>
        )}
      </div>
    </>
  )
}
