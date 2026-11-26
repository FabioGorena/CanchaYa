import QRCode from 'qrcode'
import { useCallback, useEffect, useState, type FormEvent } from 'react'
import { ApiError, api, subirImagen } from '../api'
import { Aviso } from '../components/Comunes'
import { SelectorUbicacion } from '../components/SelectorUbicacion'
import { useSesion } from '../sesion'
import type { ComplejoDetalle, Empleado } from '../types'

type Msg = { tipo: 'ok' | 'error'; texto: string } | null
const err = (e: unknown) => (e instanceof ApiError ? e.message : 'Error')

export function Configuracion() {
  const { complejoId, recargarComplejos } = useSesion()
  const [form, setForm] = useState<Omit<ComplejoDetalle, 'canchas' | 'fotos' | 'elementos' | 'plano' | 'estado' | 'id' | 'resenas' | 'calificacion' | 'numResenas'> | null>(null)
  const [estado, setEstado] = useState('')
  const [msg, setMsg] = useState<Msg>(null)

  useEffect(() => {
    if (!complejoId) return
    api<ComplejoDetalle>(`/api/complejos/${complejoId}`).then(c => {
      const { canchas: _c, fotos: _f, elementos: _e, plano: _p, estado: est, id: _i, resenas: _r, calificacion: _ca, numResenas: _n, ...resto } = c
      setForm(resto); setEstado(est)
    }).catch(e => setMsg({ tipo: 'error', texto: err(e) }))
  }, [complejoId])

  const guardar = async (e: FormEvent) => {
    e.preventDefault()
    try {
      await api(`/api/admin/complejos/${complejoId}`, { method: 'PUT', body: form })
      setMsg({ tipo: 'ok', texto: 'Datos del complejo guardados.' })
      recargarComplejos()
    } catch (x) { setMsg({ tipo: 'error', texto: err(x) }) }
  }

  if (!form) return <p className="vacio">Cargando…</p>
  const set = <K extends keyof typeof form>(k: K, v: (typeof form)[K]) => setForm({ ...form, [k]: v })

  return (
    <>
      <header>
        <p className="sub">Complejo · {estado}</p>
        <h1>Configuración</h1>
        <p className="texto">Lo que ven tus clientes en la app y las reglas de tus reservas.</p>
      </header>
      {msg && <Aviso tipo={msg.tipo}>{msg.texto}</Aviso>}

      <div className="dos">
        <form className="tarjeta" onSubmit={guardar} style={{ display: 'flex', flexDirection: 'column', gap: 14 }}>
          <h2 style={{ margin: 0 }}>Datos del complejo</h2>
          <label className="campo">Nombre<input value={form.nombre} onChange={e => set('nombre', e.target.value)} required minLength={3} maxLength={120} /></label>
          <label className="campo">Descripción<textarea rows={3} value={form.descripcion ?? ''} onChange={e => set('descripcion', e.target.value)} maxLength={2000} placeholder="Qué ofrece tu complejo, estacionamiento, cómo llegar…" /></label>
          <label className="campo">Dirección<input value={form.direccion} onChange={e => set('direccion', e.target.value)} required maxLength={200} /></label>
          <div className="campo">Ubicación en el mapa
            <SelectorUbicacion lat={form.latitud} lng={form.longitud}
              onChange={(la, lo, dir) => setForm(f => f && ({ ...f, latitud: la, longitud: lo, direccion: f.direccion.trim() ? f.direccion : dir ?? f.direccion }))} />
          </div>
          <label className="campo">Teléfono / WhatsApp<input value={form.telefono ?? ''} onChange={e => set('telefono', e.target.value)} maxLength={20} placeholder="70000000" /></label>

          <h2 style={{ margin: '8px 0 0' }}>Foto del complejo</h2>
          <p className="sub">La portada que ven tus clientes en el mapa y en la app (tu logo o una foto de las canchas).</p>
          <div style={{ display: 'flex', gap: 14, alignItems: 'center' }}>
            <div className="foto-portada">{form.fotoUrl ? <img src={form.fotoUrl} alt="Foto del complejo" /> : <span className="sub">Sin foto</span>}</div>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
              <label className="btn chico" style={{ cursor: 'pointer' }}>
                {form.fotoUrl ? 'Cambiar foto' : 'Subir foto'}
                <input type="file" accept="image/png,image/jpeg,image/webp" hidden onChange={async e => {
                  const f = e.target.files?.[0]; if (!f) return
                  try { set('fotoUrl', await subirImagen(f)); setMsg({ tipo: 'ok', texto: 'Foto cargada. Guarda los cambios para publicarla.' }) }
                  catch (x) { setMsg({ tipo: 'error', texto: err(x) }) }
                }} />
              </label>
              {form.fotoUrl && <button type="button" className="btn chico peligro" onClick={() => set('fotoUrl', null)}>Quitar</button>}
            </div>
          </div>

          <h2 style={{ margin: '8px 0 0' }}>Reglas de reserva</h2>
          <div className="fila">
            <label className="campo">Adelanto para confirmar (%)
              <input type="number" min={0} max={100} value={form.porcentajeAdelanto} onChange={e => set('porcentajeAdelanto', Number(e.target.value))} />
            </label>
            <label className="campo">Cancelar sin perder adelanto hasta (horas antes)
              <input type="number" min={0} max={72} value={form.horasLimiteCancelacion} onChange={e => set('horasLimiteCancelacion', Number(e.target.value))} />
            </label>
          </div>
          <p className="sub">A un cliente con 3 inasistencias se le pide siempre el 100 % por adelantado.</p>

          <h2 style={{ margin: '8px 0 0' }}>QR de cobro</h2>
          <p className="sub">Tus clientes ven este QR en la app para pagar el adelanto y luego te mandan el comprobante.</p>
          <div style={{ display: 'flex', gap: 14, alignItems: 'center' }}>
            <div style={{ width: 112, height: 112, borderRadius: 12, border: '1px dashed var(--borde-fuerte)', display: 'grid', placeItems: 'center', overflow: 'hidden', background: '#fafbf9', flexShrink: 0 }}>
              {form.qrPagoUrl ? <img src={form.qrPagoUrl} alt="QR de cobro" style={{ width: '100%', height: '100%', objectFit: 'contain' }} /> : <span className="sub">Sin QR</span>}
            </div>
            <div style={{ display: 'flex', flexDirection: 'column', gap: 8 }}>
              <label className="btn chico" style={{ cursor: 'pointer' }}>
                {form.qrPagoUrl ? 'Cambiar imagen' : 'Subir imagen del QR'}
                <input type="file" accept="image/png,image/jpeg,image/webp" hidden onChange={async e => {
                  const f = e.target.files?.[0]; if (!f) return
                  try { set('qrPagoUrl', await subirImagen(f)); setMsg({ tipo: 'ok', texto: 'QR cargado. Guarda los cambios para publicarlo.' }) }
                  catch (x) { setMsg({ tipo: 'error', texto: err(x) }) }
                }} />
              </label>
              {form.qrPagoUrl && <button type="button" className="btn chico peligro" onClick={() => set('qrPagoUrl', null)}>Quitar</button>}
            </div>
          </div>
          <div className="acciones" style={{ justifyContent: 'flex-end' }}><button className="btn prim">Guardar cambios</button></div>
        </form>

        <div style={{ display: 'flex', flexDirection: 'column', gap: 20 }}>
          <Equipo complejoId={complejoId!} />
          <CartelQr complejoId={complejoId!} nombre={form.nombre} />
        </div>
      </div>
    </>
  )
}

function Equipo({ complejoId }: { complejoId: number }) {
  const [lista, setLista] = useState<Empleado[]>([])
  const [email, setEmail] = useState('')
  const [permiso, setPermiso] = useState<'recepcion' | 'gestion'>('recepcion')
  const [msg, setMsg] = useState<Msg>(null)
  const cargar = useCallback(() => api<Empleado[]>(`/api/admin/complejos/${complejoId}/empleados`).then(setLista), [complejoId])
  useEffect(() => { cargar().catch(() => {}) }, [cargar])

  const agregar = async (e: FormEvent) => {
    e.preventDefault()
    try {
      const r = await api<Empleado>(`/api/admin/complejos/${complejoId}/empleados`, { method: 'POST', body: { email, permiso } })
      setMsg({ tipo: 'ok', texto: `${r.nombre} ya puede entrar al panel con su cuenta.` }); setEmail(''); cargar()
    } catch (x) { setMsg({ tipo: 'error', texto: err(x) }) }
  }
  const quitar = async (p: Empleado) => {
    if (!confirm(`¿Quitar a ${p.nombre} del equipo?`)) return
    try { await api(`/api/admin/complejos/${complejoId}/empleados/${p.usuarioId}`, { method: 'DELETE' }); cargar() }
    catch (x) { setMsg({ tipo: 'error', texto: err(x) }) }
  }

  return (
    <section className="tarjeta" style={{ display: 'flex', flexDirection: 'column', gap: 12, alignSelf: 'flex-start' }}>
      <h2 style={{ margin: 0 }}>Equipo</h2>
      <p className="sub">Recepción ve el calendario, valida pagos y hace check-in. No puede cambiar canchas ni precios.</p>
      {msg && <Aviso tipo={msg.tipo}>{msg.texto}</Aviso>}
      {lista.length === 0 && <p className="vacio">Todavía no agregaste personal.</p>}
      <div className="escalon" style={{ display: 'flex', flexDirection: 'column' }}>
        {lista.map(p => (
          <div key={p.usuarioId} className="linea-item">
            <div><strong style={{ fontSize: 14 }}>{p.nombre}</strong><p>{p.email} · {p.permiso === 'gestion' ? 'Gestión' : 'Recepción'}</p></div>
            <button className="btn chico peligro" onClick={() => quitar(p)}>Quitar</button>
          </div>
        ))}
      </div>
      <form onSubmit={agregar} style={{ display: 'flex', flexDirection: 'column', gap: 8, borderTop: '1px solid var(--borde)', paddingTop: 12 }}>
        <label className="campo">Correo de su cuenta en CanchaYa<input type="email" required value={email} onChange={e => setEmail(e.target.value)} placeholder="persona@correo.com" /></label>
        <div style={{ display: 'flex', gap: 8 }}>
          <select className="btn" value={permiso} onChange={e => setPermiso(e.target.value as 'recepcion' | 'gestion')} aria-label="Permiso"><option value="recepcion">Recepción</option><option value="gestion">Gestión</option></select>
          <button className="btn prim" style={{ flex: 1 }}>Agregar al equipo</button>
        </div>
      </form>
    </section>
  )
}

/** QR imprimible: el cliente lo escanea en el complejo y entra directo a reservar. */
function CartelQr({ complejoId, nombre }: { complejoId: number; nombre: string }) {
  const [base, setBase] = useState(() => {
    try { return localStorage.getItem('cy_app_url') || `${location.protocol}//${location.hostname}:5159/app/` } catch { return `http://${location.hostname}:5159/app/` }
  })
  const [img, setImg] = useState('')
  const enlace = `${base.replace(/\/?$/, '/')}?complejo=${complejoId}`
  useEffect(() => {
    QRCode.toDataURL(enlace, { margin: 1, width: 600, color: { dark: '#0E1A13', light: '#FFFFFF' } }).then(setImg).catch(() => setImg(''))
    try { localStorage.setItem('cy_app_url', base) } catch { /* sin almacenamiento */ }
  }, [enlace, base])

  const imprimir = () => {
    const w = window.open('', '_blank', 'width=720,height=900')
    if (!w) return
    w.document.write(`<!doctype html><html><head><title>${nombre} · CanchaYa</title><style>
      body{font-family:Inter,system-ui,sans-serif;display:grid;place-items:center;min-height:96vh;margin:0;color:#0E1A13}
      .c{border:3px solid #15803D;border-radius:28px;padding:40px 48px;text-align:center;max-width:520px}
      h1{font-size:34px;margin:0 0 6px}p{color:#5B6B61;font-size:18px;margin:0 0 20px}img{width:340px;height:340px}
      .m{margin-top:18px;font-weight:800;color:#15803D;font-size:22px}
    </style></head><body><div class="c"><h1>${nombre}</h1><p>Escanea y reserva tu cancha en segundos</p><img src="${img}" alt="QR"><div class="m">CanchaYa</div></div>
    <script>window.onload=()=>setTimeout(()=>window.print(),300)<\/script></body></html>`)
    w.document.close()
  }

  return (
    <section className="tarjeta" style={{ display: 'flex', flexDirection: 'column', gap: 12 }}>
      <h2 style={{ margin: 0 }}>QR para tu complejo</h2>
      <p className="sub">Imprímelo y ponlo en la entrada o en WhatsApp: el cliente lo escanea y entra directo a reservar en tu complejo.</p>
      <div style={{ display: 'flex', gap: 16, alignItems: 'center', flexWrap: 'wrap' }}>
        {img && <img src={img} alt={`QR para reservar en ${nombre}`} style={{ width: 132, height: 132, borderRadius: 12, border: '1px solid var(--borde)' }} />}
        <div style={{ flex: 1, minWidth: 200, display: 'flex', flexDirection: 'column', gap: 8 }}>
          <label className="campo">Dirección de la app<input value={base} onChange={e => setBase(e.target.value)} /></label>
          <div className="acciones">
            <button type="button" className="btn prim chico" onClick={imprimir} disabled={!img}>Imprimir cartel</button>
            <button type="button" className="btn chico" onClick={() => navigator.clipboard?.writeText(enlace)}>Copiar enlace</button>
          </div>
        </div>
      </div>
    </section>
  )
}
