import { useEffect, useRef, useState, type PointerEvent as PE } from 'react'
import { Link } from 'react-router-dom'
import { ApiError, api, bs } from '../api'
import { Aviso, COLOR_SUPERFICIE, IconoElemento, NOMBRE_ELEMENTO, SUPERFICIES } from '../components/Comunes'
import { useSesion } from '../sesion'
import type { Cancha, CanchaAdmin, ComplejoDetalle, Deporte, ElementoPlano, TipoElemento } from '../types'

// El plano es una pizarra libre: todo se mide en metros y no tiene borde. La vista (desplazamiento + zoom) es solo del editor.
const redondear = (v: number) => Math.round(v * 2) / 2          // se ajusta a medio metro
const limitar = (v: number, min: number, max: number) => Math.min(max, Math.max(min, v))
const TIPOS = Object.keys(NOMBRE_ELEMENTO) as TipoElemento[]
const ESCALA_MIN = 2, ESCALA_MAX = 40                            // píxeles por metro

/** Algo del plano: una cancha (reservable) o un elemento (entrada, baños...). Los elementos nuevos tienen id negativo. */
type Pieza = { clase: 'cancha'; d: Cancha } | { clase: 'elemento'; d: ElementoPlano }
type Sel = { clase: 'cancha' | 'elemento'; id: number } | null
type Caja = { posX: number; posY: number; ancho: number; alto: number }
type Vista = { x: number; y: number; escala: number }           // x, y: píxel de pantalla donde cae el metro (0,0)
type Arrastre =
  | { modo: 'mover' | 'tamano'; sel: NonNullable<Sel>; x0: number; y0: number; original: Caja; grupo: Cancha[] }
  | { modo: 'vista'; x0: number; y0: number; original: Vista }

function descendientes(id: number, cs: Cancha[]): Cancha[] {
  return cs.filter(c => c.padreId === id).flatMap(h => [h, ...descendientes(h.id, cs)])
}

/** Caja que envuelve todo lo dibujado (en metros). */
export function limitesPlano(cajas: Caja[]) {
  if (!cajas.length) return { x: 0, y: 0, w: 60, h: 40 }
  const x = Math.min(...cajas.map(c => c.posX)), y = Math.min(...cajas.map(c => c.posY))
  const x2 = Math.max(...cajas.map(c => c.posX + c.ancho)), y2 = Math.max(...cajas.map(c => c.posY + c.alto))
  return { x, y, w: x2 - x, h: y2 - y }
}

export function Plano() {
  const { complejoId } = useSesion()
  const [complejo, setComplejo] = useState<ComplejoDetalle | null>(null)
  const [canchas, setCanchas] = useState<Cancha[]>([])
  const [elementos, setElementos] = useState<ElementoPlano[]>([])
  const [deportes, setDeportes] = useState<Deporte[]>([])
  const [sel, setSel] = useState<Sel>(null)
  const [nuevas, setNuevas] = useState<Set<string>>(new Set())
  const [arrastrando, setArrastrando] = useState(false)
  const [cambios, setCambios] = useState(false)
  const [msg, setMsg] = useState<{ tipo: 'ok' | 'error'; texto: string } | null>(null)
  const lienzo = useRef<HTMLDivElement>(null)
  const arrastre = useRef<Arrastre | null>(null)
  const idTemporal = useRef(-1)
  const [vista, setVista] = useState<Vista>({ x: 40, y: 40, escala: 8 })
  const vistaRef = useRef(vista); vistaRef.current = vista

  const cargar = async () => {
    if (!complejoId) return
    const [c, d] = await Promise.all([api<ComplejoDetalle>(`/api/complejos/${complejoId}`), api<Deporte[]>('/api/deportes')])
    setComplejo(c); setCanchas(c.canchas); setElementos(c.elementos ?? []); setDeportes(d); setCambios(false)
    return c
  }
  useEffect(() => {
    cargar().then(c => c && requestAnimationFrame(() => ajustar([...c.canchas, ...(c.elementos ?? [])])))
      .catch(e => setMsg({ tipo: 'error', texto: e instanceof ApiError ? e.message : 'Error' }))
  }, [complejoId]) // eslint-disable-line

  /** Encuadra todo lo dibujado en la pantalla. */
  const ajustar = (cajas: Caja[] = [...canchas, ...elementos]) => {
    const r = lienzo.current?.getBoundingClientRect()
    if (!r) return
    const l = limitesPlano(cajas)
    const escala = limitar(Math.min((r.width - 80) / l.w, (r.height - 80) / l.h), ESCALA_MIN, ESCALA_MAX)
    setVista({ escala, x: (r.width - l.w * escala) / 2 - l.x * escala, y: (r.height - l.h * escala) / 2 - l.y * escala })
  }

  /** Zoom manteniendo fijo el punto (px, py) de la pantalla. */
  const zoom = (factor: number, px?: number, py?: number) => {
    const r = lienzo.current?.getBoundingClientRect()
    if (!r) return
    const v = vistaRef.current
    const cx = px ?? r.width / 2, cy = py ?? r.height / 2
    const escala = limitar(v.escala * factor, ESCALA_MIN, ESCALA_MAX)
    const k = escala / v.escala
    setVista({ escala, x: cx - (cx - v.x) * k, y: cy - (cy - v.y) * k })
  }

  // Rueda del mouse / pellizco del trackpad: zoom hacia el cursor (listener no pasivo para poder cancelar el scroll)
  useEffect(() => {
    const el = lienzo.current
    if (!el) return
    const h = (e: WheelEvent) => {
      e.preventDefault()
      const r = el.getBoundingClientRect()
      if (e.ctrlKey || Math.abs(e.deltaY) > Math.abs(e.deltaX)) zoom(Math.exp(-e.deltaY * (e.ctrlKey ? 0.01 : 0.0015)), e.clientX - r.left, e.clientY - r.top)
      else setVista(v => ({ ...v, x: v.x - e.deltaX, y: v.y - e.deltaY }))
    }
    el.addEventListener('wheel', h, { passive: false })
    return () => el.removeEventListener('wheel', h)
  }, []) // eslint-disable-line

  // Avisar antes de salir con cambios sin guardar
  useEffect(() => {
    if (!cambios) return
    const h = (e: BeforeUnloadEvent) => e.preventDefault()
    window.addEventListener('beforeunload', h)
    return () => window.removeEventListener('beforeunload', h)
  }, [cambios])

  const tocar = () => { setCambios(true); setMsg(null) }
  const moverCaja = (s: NonNullable<Sel>, caja: Partial<Caja>) => {
    if (s.clase === 'cancha') setCanchas(cs => cs.map(c => (c.id === s.id ? { ...c, ...caja } : c)))
    else setElementos(es => es.map(e => (e.id === s.id ? { ...e, ...caja } : e)))
    tocar()
  }

  const empezar = (e: PE, s: NonNullable<Sel>, caja: Caja, modo: 'mover' | 'tamano') => {
    e.stopPropagation()
    e.currentTarget.setPointerCapture(e.pointerId)
    setSel(s)
    setArrastrando(true)
    arrastre.current = { sel: s, modo, x0: e.clientX, y0: e.clientY, original: { ...caja }, grupo: s.clase === 'cancha' && modo === 'mover' ? descendientes(s.id, canchas) : [] }
  }

  const empezarVista = (e: PE) => {
    setSel(null)
    e.currentTarget.setPointerCapture(e.pointerId)
    arrastre.current = { modo: 'vista', x0: e.clientX, y0: e.clientY, original: vista }
    setArrastrando(true)
  }

  const mover = (e: PE) => {
    const a = arrastre.current
    if (!a) return
    if (a.modo === 'vista') {
      setVista({ ...a.original, x: a.original.x + e.clientX - a.x0, y: a.original.y + e.clientY - a.y0 })
      return
    }
    const dx = (e.clientX - a.x0) / vista.escala
    const dy = (e.clientY - a.y0) / vista.escala
    const o = a.original
    if (a.modo === 'tamano') {
      moverCaja(a.sel, { ancho: Math.max(1, redondear(o.ancho + dx)), alto: Math.max(1, redondear(o.alto + dy)) })
      return
    }
    const nx = redondear(o.posX + dx) - o.posX
    const ny = redondear(o.posY + dy) - o.posY
    moverCaja(a.sel, { posX: o.posX + nx, posY: o.posY + ny })
    // La cancha grande arrastra a sus divisiones
    if (a.grupo.length) {
      const mov = new Map(a.grupo.map(c => [c.id, { posX: c.posX + nx, posY: c.posY + ny }]))
      setCanchas(cs => cs.map(c => (mov.has(c.id) ? { ...c, ...mov.get(c.id)! } : c)))
    }
  }
  const soltar = () => { arrastre.current = null; setArrastrando(false) }

  const agregarElemento = (tipo: TipoElemento) => {
    const id = idTemporal.current--
    const grande = tipo === 'parqueo' || tipo === 'graderia' || tipo === 'area_verde'
    // Aparece en el centro de lo que se está viendo
    const r = lienzo.current?.getBoundingClientRect()
    const ancho = grande ? 16 : 6, alto = grande ? 10 : 6
    const cx = r ? (r.width / 2 - vista.x) / vista.escala : 10, cy = r ? (r.height / 2 - vista.y) / vista.escala : 10
    const nuevo: ElementoPlano = { id, tipo, etiqueta: NOMBRE_ELEMENTO[tipo], posX: redondear(cx - ancho / 2), posY: redondear(cy - alto / 2), ancho, alto, rotacion: 0 }
    setElementos(es => [...es, nuevo])
    setNuevas(n => new Set(n).add(`elemento-${id}`))
    setSel({ clase: 'elemento', id })
    tocar()
  }

  const quitarElemento = (id: number) => { setElementos(es => es.filter(e => e.id !== id)); setSel(null); tocar() }

  const guardar = async () => {
    if (!complejoId) return
    try {
      const c = await api<ComplejoDetalle>(`/api/admin/complejos/${complejoId}/plano`, {
        method: 'PUT',
        body: {
          canchas: canchas.map(({ id, posX, posY, ancho, alto, rotacion }) => ({ id, posX, posY, ancho, alto, rotacion })),
          elementos: elementos.map(({ tipo, etiqueta, posX, posY, ancho, alto, rotacion }) => ({ tipo, etiqueta, posX, posY, ancho, alto, rotacion })),
        },
      })
      setCanchas(c.canchas); setElementos(c.elementos); setCambios(false); setSel(null)
      setMsg({ tipo: 'ok', texto: 'Plano guardado. Así lo verán tus clientes en la app.' })
    } catch (e) { setMsg({ tipo: 'error', texto: e instanceof ApiError ? e.message : 'Error' }) }
  }

  // Crear una cancha rápida desde el plano (los detalles se completan en "Canchas")
  const [creando, setCreando] = useState(false)
  const crearCancha = async (nombre: string, deporteId: number, precio: number, superficie: string) => {
    try {
      if (cambios) await guardar()
      const r = await api<CanchaAdmin>(`/api/admin/complejos/${complejoId}/canchas`, {
        method: 'POST', body: { nombre, padreId: null, superficie, techada: false, iluminacion: true, deportes: [{ deporteId, precioBase: precio }] },
      })
      const c = await cargar()
      if (c) ajustar([...c.canchas, ...c.elementos])
      setNuevas(n => new Set(n).add(`cancha-${r.cancha.id}`))
      setSel({ clase: 'cancha', id: r.cancha.id })
      setCreando(false)
      setMsg({ tipo: 'ok', texto: `${nombre} creada. Arrástrala a su lugar y guarda el plano.` })
    } catch (e) { setMsg({ tipo: 'error', texto: e instanceof ApiError ? e.message : 'Error' }) }
  }

  const piezas: Pieza[] = [
    ...elementos.map(d => ({ clase: 'elemento' as const, d })),
    ...[...canchas].sort((a, b) => (a.padreId ? 1 : 0) - (b.padreId ? 1 : 0)).map(d => ({ clase: 'cancha' as const, d })),
  ]
  const canchaSel = sel?.clase === 'cancha' ? canchas.find(c => c.id === sel.id) : undefined
  const elSel = sel?.clase === 'elemento' ? elementos.find(e => e.id === sel.id) : undefined
  const cajaSel: Caja | undefined = canchaSel ?? elSel

  const teclado = (e: React.KeyboardEvent, s: NonNullable<Sel>, c: Caja) => {
    const paso = e.shiftKey ? 5 : 0.5
    const m: Record<string, Partial<Caja>> = {
      ArrowLeft: { posX: c.posX - paso }, ArrowRight: { posX: c.posX + paso },
      ArrowUp: { posY: c.posY - paso }, ArrowDown: { posY: c.posY + paso },
    }
    if (m[e.key]) { e.preventDefault(); e.stopPropagation(); setSel(s); moverCaja(s, m[e.key]) }
    if ((e.key === 'Delete' || e.key === 'Backspace') && s.clase === 'elemento') { e.preventDefault(); quitarElemento(s.id) }
  }

  const px = (m: number, eje: 'x' | 'y') => m * vista.escala + (eje === 'x' ? vista.x : vista.y)
  const malla = vista.escala * 5   // una línea cada 5 m

  return (
    <>
      <header className="cabecera">
        <div>
          <p className="sub">{complejo?.nombre}</p>
          <h1>Plano del complejo</h1>
          <p className="texto">Es una pizarra libre: arrastra el fondo para moverte, usa la rueda o los botones para el zoom y dibuja tan grande como sea tu complejo. Tus clientes ven solo lo dibujado, bien encuadrado.</p>
        </div>
        <div className="acciones">
          {cambios && <span className="sub">Cambios sin guardar</span>}
          <button className="btn prim" disabled={!cambios} onClick={guardar}>Guardar plano</button>
        </div>
      </header>
      {msg && <Aviso tipo={msg.tipo}>{msg.texto}</Aviso>}

      <div style={{ display: 'flex', flexWrap: 'wrap', gap: 20, alignItems: 'flex-start' }}>
        <section className="tarjeta" style={{ flex: '999 1 560px', minWidth: 0, padding: 16 }} aria-label="Lienzo del plano">
          <div ref={lienzo} className={`lienzo pizarra${arrastre.current?.modo === 'vista' ? ' moviendo' : ''}`}
            style={{ backgroundSize: `${malla}px ${malla}px, ${malla}px ${malla}px, ${vista.escala >= 6 ? malla / 5 : malla}px ${vista.escala >= 6 ? malla / 5 : malla}px`, backgroundPosition: `${vista.x}px ${vista.y}px` }}
            onPointerMove={mover} onPointerUp={soltar} onPointerCancel={soltar} onPointerDown={empezarVista}>
            <div className="controles-zoom" onPointerDown={e => e.stopPropagation()}>
              <button className="btn chico" onClick={() => zoom(1.25)} aria-label="Acercar">+</button>
              <button className="btn chico" onClick={() => zoom(0.8)} aria-label="Alejar">−</button>
              <button className="btn chico" onClick={() => ajustar()}>Encuadrar</button>
              <span className="sub escala-txt">{Math.round(vista.escala * 10) / 10} px/m</span>
            </div>
            {piezas.map(p => {
              const k = `${p.clase}-${p.d.id}`
              const s = { clase: p.clase, id: p.d.id }
              const elegida = sel?.clase === p.clase && sel.id === p.d.id
              const esMadre = p.clase === 'cancha' && canchas.some(h => h.padreId === p.d.id)
              const estilo: React.CSSProperties = {
                left: px(p.d.posX, 'x'), top: px(p.d.posY, 'y'), width: p.d.ancho * vista.escala, height: p.d.alto * vista.escala,
                transform: p.d.rotacion ? `rotate(${p.d.rotacion}deg)` : undefined,
                ...(p.clase === 'cancha' ? { backgroundColor: COLOR_SUPERFICIE[p.d.superficie] ?? '#2f8a4c' } : {}),
              }
              const clases = ['pieza', elegida && 'sel', elegida && arrastrando && 'arrastrando', nuevas.has(k) && 'nueva',
                p.clase === 'cancha' && p.d.padreId && 'hija', esMadre && 'padre', p.clase === 'elemento' && `elemento ${p.d.tipo}`].filter(Boolean).join(' ')
              return (
                <div key={k} className={clases} style={estilo} role="button" tabIndex={0}
                  aria-label={p.clase === 'cancha' ? `Cancha ${p.d.nombre}` : (p.d.etiqueta ?? NOMBRE_ELEMENTO[p.d.tipo])}
                  onPointerDown={esMadre ? e => { e.stopPropagation(); setSel(s) } : e => empezar(e, s, p.d, 'mover')}
                  onAnimationEnd={() => setNuevas(n => { const x = new Set(n); x.delete(k); return x })}
                  onKeyDown={e => teclado(e, s, p.d)}>
                  {p.clase === 'cancha'
                    ? <span className="etiqueta" onPointerDown={esMadre ? e => empezar(e, s, p.d, 'mover') : undefined}>{p.d.nombre}</span>
                    : <span className="contenido-el"><IconoElemento tipo={p.d.tipo} tam={18} />{p.d.ancho * vista.escala > 56 && (p.d.etiqueta ?? NOMBRE_ELEMENTO[p.d.tipo])}</span>}
                  {elegida && <span className="tirador" onPointerDown={e => empezar(e, s, p.d, 'tamano')} aria-label="Cambiar tamaño" />}
                </div>
              )
            })}
          </div>
          <p className="sub" style={{ marginTop: 12 }}>Todo se mide en metros y se ajusta cada medio metro. Teclado: flechas para mover (Shift = 5 m), Supr para quitar un elemento.</p>
        </section>

        <aside style={{ flex: '1 1 300px', maxWidth: 380, display: 'flex', flexDirection: 'column', gap: 16 }}>
          <section className="tarjeta" style={{ display: 'flex', flexDirection: 'column', gap: 12 }} aria-label="Agregar al plano">
            <h2 style={{ margin: 0 }}>Agregar</h2>
            {creando
              ? <NuevaCancha deportes={deportes} onCrear={crearCancha} onCancelar={() => setCreando(false)} />
              : <button className="btn prim" onClick={() => setCreando(true)}>+ Cancha</button>}
            <p className="sub">Elementos del complejo (se ven en la app, no se reservan):</p>
            <div className="paleta">
              {TIPOS.map(t => <button key={t} onClick={() => agregarElemento(t)}><IconoElemento tipo={t} />{NOMBRE_ELEMENTO[t]}</button>)}
            </div>
          </section>

          {cajaSel && (
            <section className="tarjeta" style={{ display: 'flex', flexDirection: 'column', gap: 14 }} aria-label="Propiedades">
              {canchaSel && <>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'flex-start', gap: 8 }}>
                  <div><p className="sub" style={{ color: 'var(--azul)', fontWeight: 600, textTransform: 'uppercase', fontSize: 12 }}>Cancha</p><h2 style={{ margin: '4px 0 0' }}>{canchaSel.nombre}</h2></div>
                  <Link className="btn chico" to="/canchas">Editar datos</Link>
                </div>
                <p className="sub">{SUPERFICIES[canchaSel.superficie]}{canchaSel.techada ? ' · techada' : ''}{canchaSel.padreId ? ` · parte de ${canchas.find(c => c.id === canchaSel.padreId)?.nombre}` : ''}</p>
                <div className="etiquetas">{canchaSel.deportes.map(d => <span key={d.deporteId} className="etq"><i style={{ background: d.color }} />{d.deporte} · {bs(d.precioBase)}</span>)}</div>
              </>}
              {elSel && <>
                <div style={{ display: 'flex', justifyContent: 'space-between', alignItems: 'center' }}>
                  <p className="sub" style={{ color: 'var(--azul)', fontWeight: 600, textTransform: 'uppercase', fontSize: 12 }}>Elemento</p>
                  <button className="btn chico peligro" onClick={() => quitarElemento(elSel.id)}>Quitar</button>
                </div>
                <div className="fila">
                  <label className="campo">Tipo<select value={elSel.tipo} onChange={e => { setElementos(es => es.map(x => (x.id === elSel.id ? { ...x, tipo: e.target.value as TipoElemento } : x))); tocar() }}>{TIPOS.map(t => <option key={t} value={t}>{NOMBRE_ELEMENTO[t]}</option>)}</select></label>
                  <label className="campo">Texto<input value={elSel.etiqueta ?? ''} maxLength={60} onChange={e => { setElementos(es => es.map(x => (x.id === elSel.id ? { ...x, etiqueta: e.target.value } : x))); tocar() }} /></label>
                </div>
              </>}
              <div className="fila">
                {(['posX', 'posY', 'ancho', 'alto'] as const).map(k => (
                  <label key={k} className="campo" style={{ fontWeight: 500 }}>{{ posX: 'X (m)', posY: 'Y (m)', ancho: 'Ancho (m)', alto: 'Largo (m)' }[k]}
                    <input type="number" step={0.5} min={k === 'ancho' || k === 'alto' ? 1 : -5000} max={k === 'ancho' || k === 'alto' ? 1000 : 5000} value={cajaSel[k]}
                      onChange={e => moverCaja(sel!, { [k]: k === 'ancho' || k === 'alto' ? Math.max(1, redondear(Number(e.target.value))) : redondear(Number(e.target.value)) })} />
                  </label>
                ))}
              </div>
            </section>
          )}
        </aside>
      </div>
    </>
  )
}

function NuevaCancha({ deportes, onCrear, onCancelar }: { deportes: Deporte[]; onCrear: (n: string, d: number, p: number, s: string) => void; onCancelar: () => void }) {
  const [nombre, setNombre] = useState('')
  const [dep, setDep] = useState(deportes[0]?.id ?? 0)
  const [precio, setPrecio] = useState(150)
  const [sup, setSup] = useState('cesped_sintetico')
  return (
    <form style={{ display: 'flex', flexDirection: 'column', gap: 10 }} onSubmit={e => { e.preventDefault(); onCrear(nombre.trim(), dep, precio, sup) }}>
      <label className="campo">Nombre<input autoFocus value={nombre} onChange={e => setNombre(e.target.value)} required minLength={2} placeholder="Cancha 4" /></label>
      <div className="fila">
        <label className="campo">Deporte<select value={dep} onChange={e => setDep(Number(e.target.value))}>{deportes.map(d => <option key={d.id} value={d.id}>{d.nombre}</option>)}</select></label>
        <label className="campo">Bs / hora<input type="number" min={0} step={10} value={precio} onChange={e => setPrecio(Number(e.target.value))} /></label>
      </div>
      <label className="campo">Superficie<select value={sup} onChange={e => setSup(e.target.value)}>{Object.entries(SUPERFICIES).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></label>
      <div className="acciones"><button type="button" className="btn chico" onClick={onCancelar}>Cancelar</button><button className="btn chico prim">Crear y ubicar</button></div>
    </form>
  )
}
