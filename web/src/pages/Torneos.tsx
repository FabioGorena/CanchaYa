import { useCallback, useEffect, useMemo, useState } from 'react'
import { ApiError, api, bs, hhmm, hoyBolivia, isoBolivia } from '../api'
import { Aviso, Cajon, Interruptor, Modal } from '../components/Comunes'
import { useSesion } from '../sesion'
import type { ComplejoDetalle, Deporte } from '../types'
import { useCambios } from '../tiempoReal'

// ------------------------------------------------------------------ tipos de la API
interface TorneoResumen {
  id: number; nombre: string; deporteId: number; deporte: string; formato: string; estado: string; publico: boolean
  complejoId: number; complejo: string; organizador: string; fechaInicio: string; fechaFin: string; cierreInscripciones: string
  cupo: number; inscritos: number; enEspera: number; precioInscripcion: number; premio: string | null; campeon: string | null
  soyOrganizador: boolean
}
interface Miembro { usuarioId: number; nombre: string; fotoUrl: string | null; esCapitan: boolean }
interface Equipo { id: number; nombre: string; color: string; estado: string; grupo: string | null; capitanId: number; capitan: string; codigo: string | null; miembros: Miembro[]; pagoEstado: string | null; comprobanteUrl: string | null }
interface Caja { pagados: number; enRevision: number; pendientes: number; recaudado: number; paraPremio: number; paraOrganizador: number; reembolsos: number; organizadorPagadoEn: string | null; organizadorRecibidoEn: string | null }
interface Partido {
  id: number; fase: string; grupo: string | null; ronda: number; orden: number; estado: string
  localId: number | null; local: string | null; colorLocal: string | null; visitaId: number | null; visita: string | null; colorVisita: string | null
  golesLocal: number | null; golesVisita: number | null; penalesLocal: number | null; penalesVisita: number | null; ganadorId: number | null
  canchaId: number | null; cancha: string | null; inicio: string | null; fin: string | null
}
interface Fila { grupo: string | null; posicion: number; equipoId: number; equipo: string; color: string; pj: number; pg: number; pe: number; pp: number; gf: number; gc: number; dg: number; pts: number }
interface Detalle {
  resumen: TorneoResumen; descripcion: string | null; minEquipos: number; jugadoresMin: number; jugadoresMax: number; motivoRechazo: string | null
  puedoGestionar: boolean; puedoProgramar: boolean; equipos: Equipo[]; partidos: Partido[]; tabla: Fila[]
  desglose: { precio: number; canchas: number; premio: number; organizador: number }; caja: Caja | null; organizadorEsComplejo: boolean
  horario: Horario
}
interface Horario { diasSemana: number; horaInicio: string | null; horaFin: string | null; canchasNecesarias: number; canchas: { id: number; nombre: string }[]; turnos: number }
interface CanchaLibre { id: number; nombre: string; choques: number; detalle: string[] }

const DIAS = ['Dom', 'Lun', 'Mar', 'Mié', 'Jue', 'Vie', 'Sáb']
const textoDias = (m: number) => {
  if (m === 0 || m === 127) return 'Todos los días'
  if (m === 65) return 'Sáb y Dom'
  if (m === 62) return 'Lun a Vie'
  return [1, 2, 3, 4, 5, 6, 0].filter(i => m & (1 << i)).map(i => DIAS[i]).join(', ')
}

/** Canchas del deporte con su disponibilidad para el horario; se eligen con clic. */
function ElegirCanchas({ q, necesarias, elegidas, onCambio }: { q: { complejoId: number; deporteId: number; fechaInicio: string; fechaFin: string; diasSemana: number; horaInicio: string; horaFin: string; torneoId?: number }; necesarias: number; elegidas: number[]; onCambio: (v: number[]) => void }) {
  const [l, setL] = useState<CanchaLibre[] | null>(null)
  const [error, setError] = useState<string | null>(null)
  const clave = JSON.stringify(q)
  useEffect(() => {
    let vivo = true
    setL(null); setError(null)
    const t = setTimeout(() => {
      api<CanchaLibre[]>('/api/torneos/disponibilidad', { method: 'POST', body: JSON.parse(clave) })
        .then(r => { if (!vivo) return; setL(r); if (elegidas.length === 0) onCambio(r.filter(c => c.choques === 0).slice(0, necesarias).map(c => c.id)) })
        .catch(e => vivo && setError(e instanceof ApiError ? e.message : 'Error'))
    }, 300)
    return () => { vivo = false; clearTimeout(t) }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [clave])
  if (error) return <Aviso tipo="ambar">{error}</Aviso>
  if (!l) return <p className="sub">Revisando qué canchas están libres…</p>
  return (
    <div className="canchas-libres">
      {l.map(c => (
        <button key={c.id} type="button" disabled={c.choques > 0} className={elegidas.includes(c.id) ? 'sel' : ''}
          onClick={() => onCambio(elegidas.includes(c.id) ? elegidas.filter(x => x !== c.id) : [...elegidas, c.id])}>
          <strong>{c.nombre}</strong>
          <span>{c.choques === 0 ? 'Libre todo el horario' : `${c.choques} choque${c.choques > 1 ? 's' : ''}: ${c.detalle[0]}`}</span>
        </button>
      ))}
      <p className="sub">{elegidas.length === necesarias ? `✓ ${necesarias} elegida${necesarias > 1 ? 's' : ''}` : `Elige ${necesarias} (llevas ${elegidas.length})`}</p>
    </div>
  )
}

const FORMATOS: Record<string, string> = { eliminacion: 'Eliminación directa', liga: 'Liga (todos contra todos)', grupos: 'Grupos y eliminación' }
const EXPLICACION: Record<string, string[]> = {
  eliminacion: ['Se sortean los cruces: cada equipo juega contra otro.', 'El que gana pasa a la siguiente ronda; el que pierde queda fuera.', 'Si empatan, se define por penales.', 'Los dos últimos que quedan juegan la final.'],
  liga: ['Cada equipo juega una vez contra cada uno de los demás.', 'Ganar da 3 puntos, empatar 1 y perder 0.', 'La tabla de posiciones ordena a los equipos por puntos.', 'El primero de la tabla al final es el campeón.'],
  grupos: ['Se reparten los equipos en grupos (A, B…) de 3 o 4.', 'Dentro de su grupo, todos juegan contra todos.', 'Los 2 primeros de cada grupo pasan a la fase de eliminación.', 'Desde ahí, el que pierde queda fuera, hasta la final.'],
}
const ESTADOS: Record<string, string> = { solicitado: 'Por responder', rechazado: 'Rechazado', inscripciones: 'Inscripciones', en_curso: 'En juego', finalizado: 'Finalizado', cancelado: 'Cancelado' }
const PAGOS: Record<string, [string, string]> = { pagado: ['Pagado ✓', 'ok'], revision: ['Revisar pago', 'rev'], pendiente: ['Sin pagar', 'gris'], reembolso: ['Por devolver', 'mal'], reembolsado: ['Devuelto', 'gris'] }
const urlArchivo = (u: string) => (u.startsWith('/') ? `${import.meta.env.VITE_API ?? ''}${u}` : u)
const fecha = (f: string) => new Date(f + 'T12:00:00').toLocaleDateString('es-BO', { day: 'numeric', month: 'short' })
const rango = (a: string, b: string) => (a === b ? fecha(a) : `${fecha(a)} – ${fecha(b)}`)
const iniciales = (n: string) => { const p = n.replace(/\b(los|las|el|la|de|del|fc|club)\b/gi, ' ').trim().split(/\s+/).filter(Boolean); return (p.length >= 2 ? p[0][0] + p[1][0] : (p[0] ?? n).slice(0, 2)).toUpperCase() }
const nombreRonda = (r: number, total: number) => (['Final', 'Semifinal', 'Cuartos', 'Octavos'][total - r] ?? `Ronda ${r}`)

function Escudo({ nombre, color, tam = 30 }: { nombre: string; color: string; tam?: number }) {
  return (
    <svg width={tam} height={tam * 1.12} viewBox="0 0 40 45" aria-hidden className="escudo">
      <path d="M20 1 38 6v15c0 11-8 19-18 23C10 40 2 32 2 21V6z" fill={color} stroke="rgba(0,0,0,.15)" />
      <path d="M20 1 38 6v15c0 11-8 19-18 23z" fill="rgba(255,255,255,.12)" />
      <text x="20" y="25" textAnchor="middle" fontSize="14" fontWeight="800" fill="#fff" fontFamily="var(--display)">{iniciales(nombre)}</text>
    </svg>
  )
}

function ChipEstado({ estado }: { estado: string }) {
  return <span className={`chip-torneo ${estado}`}>{estado === 'en_curso' && <i className="vivo" />}{ESTADOS[estado] ?? estado}</span>
}

// ------------------------------------------------------------------ página
export function Torneos() {
  const { complejoId } = useSesion()
  const [lista, setLista] = useState<TorneoResumen[] | null>(null)
  const [abierto, setAbierto] = useState<number | null>(null)
  const [creando, setCreando] = useState(false)
  const [msg, setMsg] = useState<{ tipo: 'ok' | 'error'; texto: string } | null>(null)

  const cargar = useCallback(async () => {
    if (!complejoId) return
    setLista(await api<TorneoResumen[]>(`/api/admin/complejos/${complejoId}/torneos`))
  }, [complejoId])
  useEffect(() => { cargar().catch(() => {}) }, [cargar])
  useCambios(null, ['torneos'], () => { cargar().catch(() => {}) })

  const grupos: [string, TorneoResumen[]][] = useMemo(() => {
    const l = lista ?? []
    return [
      ['Propuestas de jugadores por responder', l.filter(t => t.estado === 'solicitado')],
      ['En juego', l.filter(t => t.estado === 'en_curso')],
      ['Con inscripciones abiertas', l.filter(t => t.estado === 'inscripciones')],
      ['Terminados', l.filter(t => t.estado === 'finalizado')],
      ['Rechazados y cancelados', l.filter(t => t.estado === 'rechazado' || t.estado === 'cancelado')],
    ]
  }, [lista])

  return (
    <>
      <header style={{ display: 'flex', alignItems: 'flex-end', gap: 16, flexWrap: 'wrap' }}>
        <div style={{ flex: 1, minWidth: 280 }}>
          <h1>Torneos</h1>
          <p className="texto">Crea torneos abiertos para que los jugadores inscriban sus equipos, o acepta las propuestas que te mandan. Cuando inicies, se sortea el fixture; asígnale cancha y hora a cada partido (la cancha queda apartada) y carga los resultados: la llave avanza sola.</p>
        </div>
        <button className="btn prim" onClick={() => setCreando(true)}>+ Crear torneo</button>
      </header>
      {msg && <Aviso tipo={msg.tipo}>{msg.texto}</Aviso>}
      {lista === null ? <p className="vacio">Cargando…</p> : lista.length === 0 ? (
        <section className="tarjeta vacio-torneos">
          <div className="trofeo-grande" aria-hidden>🏆</div>
          <h2>Todavía no hay torneos</h2>
          <p className="texto">Un torneo llena tus canchas en horarios flojos y trae equipos nuevos. Crea el primero en un minuto.</p>
          <button className="btn prim" onClick={() => setCreando(true)}>Crear torneo</button>
        </section>
      ) : grupos.filter(([, l]) => l.length > 0).map(([titulo, l]) => (
        <section key={titulo} style={{ marginTop: 22 }}>
          <h2 style={{ fontSize: 18, marginBottom: 12 }}>{titulo} {titulo.startsWith('Propuestas') && <span className="contador" style={{ background: '#ff5a3c', color: '#fff' }}>{l.length}</span>}</h2>
          <div className="rejilla-torneos">
            {l.map((t, i) => (
              <button key={t.id} className="tarjeta torneo-card" style={{ animationDelay: `${i * 40}ms` }} onClick={() => setAbierto(t.id)}>
                <div className="torneo-top">
                  <ChipEstado estado={t.estado} />
                  <span className="sub">{t.deporte}</span>
                </div>
                <h3>{t.nombre}</h3>
                <p className="sub">{FORMATOS[t.formato]} · {rango(t.fechaInicio, t.fechaFin)} · organiza {t.organizador}</p>
                {t.estado === 'inscripciones' && (
                  <div className="cupo">
                    <div className="cupo-barra"><i style={{ width: `${Math.min(100, (t.inscritos / t.cupo) * 100)}%` }} /></div>
                    <span>{t.inscritos}/{t.cupo} equipos{t.enEspera > 0 && ` · ${t.enEspera} en espera`}</span>
                  </div>
                )}
                {t.campeon && <p className="campeon-linea">🏆 {t.campeon}</p>}
                {t.premio && !t.campeon && <p className="sub">Premio: {t.premio}</p>}
              </button>
            ))}
          </div>
        </section>
      ))}

      {abierto !== null && <DetalleTorneo id={abierto} onCerrar={() => { setAbierto(null); cargar().catch(() => {}) }} onMsg={setMsg} />}
      {creando && complejoId && (
        <CrearTorneo complejoId={complejoId} onCerrar={() => setCreando(false)}
          onCreado={id => { setCreando(false); setMsg({ tipo: 'ok', texto: 'Torneo publicado: ya se pueden inscribir equipos desde la app.' }); cargar().catch(() => {}); setAbierto(id) }} />
      )}
    </>
  )
}

// ------------------------------------------------------------------ detalle en cajón lateral
function DetalleTorneo({ id, onCerrar, onMsg }: { id: number; onCerrar: () => void; onMsg: (m: { tipo: 'ok' | 'error'; texto: string } | null) => void }) {
  const [d, setD] = useState<Detalle | null>(null)
  const [pest, setPest] = useState('equipos')
  const [error, setError] = useState<string | null>(null)
  const [partido, setPartido] = useState<Partido | null>(null)
  const [motivo, setMotivo] = useState<string | null>(null)
  const [pago, setPago] = useState<Equipo | null>(null)
  const [canchas, setCanchas] = useState<number[] | null>(null)
  const [motivoPago, setMotivoPago] = useState('')

  const cargar = useCallback(async () => { setD(await api<Detalle>(`/api/torneos/${id}`)) }, [id])
  useEffect(() => { cargar().catch(e => setError(e instanceof ApiError ? e.message : 'Error')) }, [cargar])
  useCambios(null, ['torneos'], () => { cargar().catch(() => {}) })

  const accion = async (ruta: string, body: unknown, ok: string, method = 'POST') => {
    setError(null)
    try { setD(await api<Detalle>(`/api/torneos/${id}/${ruta}`, { method, body })); onMsg({ tipo: 'ok', texto: ok }); return true }
    catch (e) { setError(e instanceof ApiError ? e.message : 'Error'); return false }
  }

  if (!d) return <Cajon titulo="Torneo" onCerrar={onCerrar}>{error ? <Aviso tipo="error">{error}</Aviso> : <p className="vacio">Cargando…</p>}</Cajon>
  const t = d.resumen
  const inscritos = d.equipos.filter(e => e.estado === 'inscrito'), espera = d.equipos.filter(e => e.estado === 'espera')
  const llave = d.partidos.filter(p => p.fase === 'eliminatoria')
  const pestanas: [string, string][] = [['equipos', `Equipos (${inscritos.length})`],
    ...(t.formato === 'liga' ? [['fixture', 'Partidos'], ['tabla', 'Posiciones']] as [string, string][] : []),
    ...(t.formato === 'grupos' ? [['grupos', 'Grupos'], ['llave', 'Eliminación']] as [string, string][] : []),
    ...(t.formato === 'eliminacion' ? [['llave', 'Cruces']] as [string, string][] : [])]
  const gestiona = d.puedoGestionar && t.estado === 'en_curso'

  const pie = d.puedoGestionar && (
    t.estado === 'solicitado' ? <>
      <button className="btn peligro" onClick={() => setMotivo('')}>Rechazar</button>
      <button className="btn prim" onClick={() => d.horario.horaInicio ? setCanchas([]) : accion('responder', { aceptar: true, motivo: null }, `Aceptaste "${t.nombre}": ya se pueden inscribir equipos.`)}>Aceptar torneo</button>
    </> : t.estado === 'inscripciones' ? <>
      <button className="btn peligro" onClick={() => confirm('¿Cancelar el torneo? Se avisa a todos los equipos.') && accion('cancelar', undefined, 'Torneo cancelado.')}>Cancelar</button>
      <button className="btn prim" disabled={inscritos.length < d.minEquipos}
        title={inscritos.length < d.minEquipos ? `Faltan ${d.minEquipos - inscritos.length} equipos para el mínimo` : undefined}
        onClick={() => confirm(`¿Cerrar inscripciones y sortear entre ${inscritos.length} equipos?`) && accion('iniciar', undefined, '¡Torneo iniciado! Se sorteó el fixture.').then(ok => ok && setPest(t.formato === 'liga' ? 'fixture' : t.formato === 'grupos' ? 'grupos' : 'llave'))}>
        Sortear e iniciar ({inscritos.length}/{d.minEquipos} mín.)
      </button>
    </> : t.estado === 'en_curso' ? <button className="btn peligro" onClick={() => confirm('¿Cancelar el torneo en juego? Se liberan las canchas apartadas.') && accion('cancelar', undefined, 'Torneo cancelado.')}>Cancelar torneo</button> : null
  )

  return (
    <Cajon titulo={t.nombre} sub={`${t.deporte} · ${FORMATOS[t.formato]} · ${ESTADOS[t.estado]}`} onCerrar={onCerrar} pie={pie || undefined}
      pestanas={<div className="pestanas" role="tablist">{pestanas.map(([k, n]) => <button key={k} role="tab" aria-selected={pest === k} onClick={() => setPest(k)}>{n}</button>)}</div>}>
      {error && <Aviso tipo="error">{error}</Aviso>}
      {t.campeon && (
        <div className="banner-campeon"><span>🏆</span><div><small>CAMPEÓN</small><strong>{t.campeon}</strong></div></div>
      )}
      {t.estado === 'solicitado' && <Aviso tipo="ambar"><strong>{t.organizador}</strong> propone este torneo en tu complejo. Si lo aceptas, se abren las inscripciones en la app y él queda como organizador; tú asignas las canchas.</Aviso>}
      {t.estado === 'rechazado' && d.motivoRechazo && <Aviso tipo="gris">Rechazado: {d.motivoRechazo}</Aviso>}
      <div className="datos-torneo">
        <div><small>Fechas</small><strong>{rango(t.fechaInicio, t.fechaFin)}</strong></div>
        <div><small>Cierre inscripciones</small><strong>{new Date(t.cierreInscripciones).toLocaleString('es-BO', { day: 'numeric', month: 'short', hour: '2-digit', minute: '2-digit' })}</strong></div>
        <div><small>Equipos</small><strong>{d.minEquipos} a {t.cupo} · {d.jugadoresMin}–{d.jugadoresMax} jug.</strong></div>
        <div><small>Inscripción</small><strong>{t.precioInscripcion > 0 ? `${bs(t.precioInscripcion)} / equipo` : 'Gratis'}</strong></div>
        {t.premio && <div style={{ gridColumn: '1 / -1' }}><small>Premio</small><strong>{t.premio}</strong></div>}
        {d.horario.horaInicio && <div><small>Horario</small><strong>{textoDias(d.horario.diasSemana)} · {d.horario.horaInicio}–{d.horario.horaFin}</strong></div>}
        {d.horario.horaInicio && (
          <div><small>Canchas apartadas</small>
            <strong>{d.horario.canchas.length ? d.horario.canchas.map(c => c.nombre).join(', ') : `${d.horario.canchasNecesarias} por elegir`}</strong>
            {d.puedoProgramar && (t.estado === 'inscripciones' || t.estado === 'en_curso') && <button className="btn chico" style={{ marginTop: 6 }} onClick={() => setCanchas(d.horario.canchas.map(c => c.id))}>{d.horario.canchas.length ? 'Cambiar' : 'Apartar'}</button>}
          </div>
        )}
      </div>
      {t.precioInscripcion > 0 && (
        <div className="desglose">
          <div className="desglose-barra">
            <i style={{ flex: d.desglose.canchas, background: '#15803d' }} title="Complejo" />
            {d.desglose.premio > 0 && <i style={{ flex: d.desglose.premio, background: '#f5b83d' }} title="Premio" />}
            {d.desglose.organizador > 0 && <i style={{ flex: d.desglose.organizador, background: '#7c3aed' }} title="Organizador" />}
          </div>
          <div className="desglose-ley">
            <span><b style={{ background: '#15803d' }} />Para ti (canchas): {bs(d.desglose.canchas)}</span>
            {d.desglose.premio > 0 && <span><b style={{ background: '#f5b83d' }} />Premio: {bs(d.desglose.premio)}</span>}
            {d.desglose.organizador > 0 && <span><b style={{ background: '#7c3aed' }} />Organizador: {bs(d.desglose.organizador)}</span>}
          </div>
        </div>
      )}
      {d.caja && t.precioInscripcion > 0 && t.estado !== 'solicitado' && t.estado !== 'rechazado' && (
        <div className="caja-torneo">
          <div><small>Recaudado</small><strong style={{ color: '#15803d' }}>{bs(d.caja.recaudado)}</strong></div>
          <div><small>Pagaron</small><strong>{d.caja.pagados}</strong></div>
          <div><small>Por revisar</small><strong style={{ color: d.caja.enRevision ? '#b45309' : undefined }}>{d.caja.enRevision}</strong></div>
          <div><small>Por devolver</small><strong style={{ color: d.caja.reembolsos ? '#dc2626' : undefined }}>{d.caja.reembolsos}</strong></div>
          {d.desglose.organizador > 0 && !d.organizadorEsComplejo && (
            <div style={{ gridColumn: '1 / -1', display: 'flex', alignItems: 'center', gap: 10 }}>
              <span style={{ flex: 1 }}>Para el organizador ({t.organizador}): <strong>{bs(d.caja.paraOrganizador)}</strong>
                {d.caja.organizadorRecibidoEn ? ' · pagado y confirmado ✓' : d.caja.organizadorPagadoEn ? ' · marcado como pagado, falta que confirme' : ' · se paga cuando termina el torneo'}</span>
              {d.puedoProgramar && t.estado === 'finalizado' && !d.caja.organizadorPagadoEn && d.caja.paraOrganizador > 0 && (
                <button className="btn chico prim" onClick={() => confirm(`¿Ya le transferiste ${bs(d.caja!.paraOrganizador)} a ${t.organizador}?`) && accion('pagar-organizador', undefined, 'Pago al organizador registrado.')}>Ya le pagué</button>
              )}
            </div>
          )}
        </div>
      )}
      <details className="como-funciona"><summary>¿Cómo se juega? · {FORMATOS[t.formato]}</summary><ol>{EXPLICACION[t.formato]?.map(p => <li key={p}>{p}</li>)}</ol></details>
      {d.descripcion && <p className="texto" style={{ whiteSpace: 'pre-wrap' }}>{d.descripcion}</p>}

      {pest === 'equipos' && (
        <div className="lista-equipos">
          {inscritos.length === 0 && <p className="vacio">Todavía no hay equipos inscritos.</p>}
          {[...inscritos, ...espera, ...d.equipos.filter(e => e.estado === 'retirado' && e.pagoEstado === 'reembolso')].map(e => (
            <div key={e.id} className={`equipo-fila ${e.estado}`}>
              <Escudo nombre={e.nombre} color={e.color} />
              <div style={{ flex: 1, minWidth: 0 }}>
                <strong>{e.nombre}</strong> {e.estado === 'espera' && <span className="sub">· en espera</span>} {e.grupo && <span className="sub">· Grupo {e.grupo}</span>}
                <div className="sub">Capitán {e.capitan} · {e.miembros.length}/{d.jugadoresMax} jugadores{e.miembros.length < d.jugadoresMin && <span style={{ color: '#b45309' }}> (faltan {d.jugadoresMin - e.miembros.length})</span>}</div>
              </div>
              {t.precioInscripcion > 0 && e.estado === 'inscrito' && PAGOS[e.pagoEstado ?? 'pendiente'] && (
                <span className={`chip-pago ${PAGOS[e.pagoEstado ?? 'pendiente'][1]}`}>{PAGOS[e.pagoEstado ?? 'pendiente'][0]}</span>
              )}
              {d.puedoProgramar && e.pagoEstado === 'revision' && <button className="btn chico prim" onClick={() => setPago(e)}>Ver comprobante</button>}
              {d.puedoProgramar && e.pagoEstado === 'reembolso' && (
                <button className="btn chico" onClick={() => confirm(`¿Ya le devolviste ${bs(t.precioInscripcion)} a ${e.capitan}?`) && accion(`equipos/${e.id}/reembolsado`, undefined, 'Devolución registrada.')}>Ya devolví</button>
              )}
              {e.codigo && <code className="codigo">{e.codigo}</code>}
              {d.puedoGestionar && t.estado === 'inscripciones' && (
                <button className="btn chico peligro" onClick={() => confirm(`¿Sacar a ${e.nombre} del torneo?`) && accion(`equipos/${e.id}`, undefined, `${e.nombre} fue retirado.`, 'DELETE')}>Retirar</button>
              )}
            </div>
          ))}
        </div>
      )}

      {pest === 'llave' && (llave.length === 0
        ? <p className="vacio">{t.formato === 'grupos' && t.estado === 'en_curso' ? 'La llave se arma cuando se jueguen todos los partidos de grupos.' : 'La llave se sortea al iniciar el torneo.'}</p>
        : <Llave partidos={llave} onPartido={gestiona ? setPartido : undefined} campeon={t.campeon} />)}

      {pest === 'fixture' && (d.partidos.length === 0 ? <p className="vacio">El fixture se sortea al iniciar.</p> :
        [...new Set(d.partidos.map(p => p.ronda))].map(r => (
          <div key={r} style={{ marginBottom: 14 }}>
            <p className="etq-fecha">FECHA {r}</p>
            {d.partidos.filter(p => p.ronda === r).map(p => <FilaPartido key={p.id} p={p} onClick={gestiona ? () => setPartido(p) : undefined} />)}
          </div>
        )))}

      {pest === 'tabla' && <Tabla filas={d.tabla} clasifican={1} />}

      {pest === 'grupos' && (d.tabla.length === 0 ? <p className="vacio">Los grupos se sortean al iniciar.</p> :
        [...new Set(d.tabla.map(f => f.grupo))].sort().map(g => (
          <div key={g ?? ''} style={{ marginBottom: 20 }}>
            <h3 style={{ margin: '0 0 8px' }}>Grupo {g}</h3>
            <Tabla filas={d.tabla.filter(f => f.grupo === g)} clasifican={2} />
            {d.partidos.filter(p => p.fase === 'grupo' && p.grupo === g).map(p => <FilaPartido key={p.id} p={p} onClick={gestiona ? () => setPartido(p) : undefined} />)}
          </div>
        )))}

      {gestiona && pest !== 'equipos' && <p className="sub" style={{ marginTop: 10 }}>Haz clic en un partido para asignarle cancha y hora o cargar el resultado.</p>}

      {partido && <EditarPartido d={d} p={partido} onCerrar={() => setPartido(null)}
        onGuardar={async (ruta, body, ok) => { if (await accion(`partidos/${partido.id}/${ruta}`, body, ok, 'PUT')) setPartido(null) }} />}
      {canchas !== null && d.horario.horaInicio && (
        <Modal titulo="Canchas para el torneo" onCerrar={() => setCanchas(null)}>
          <p className="sub">{textoDias(d.horario.diasSemana)} · {d.horario.horaInicio}–{d.horario.horaFin} · {d.horario.turnos} días de juego. Quedan bloqueadas para reservas en ese horario.</p>
          <ElegirCanchas q={{ complejoId: t.complejoId, deporteId: t.deporteId, fechaInicio: t.fechaInicio, fechaFin: t.fechaFin, diasSemana: d.horario.diasSemana, horaInicio: d.horario.horaInicio, horaFin: d.horario.horaFin!, torneoId: t.id }}
            necesarias={d.horario.canchasNecesarias} elegidas={canchas} onCambio={setCanchas} />
          <div className="acciones"><button className="btn" onClick={() => setCanchas(null)}>Volver</button>
            <button className="btn prim" disabled={canchas.length === 0} onClick={async () => {
              const ok = t.estado === 'solicitado'
                ? await accion('responder', { aceptar: true, motivo: null, canchaIds: canchas }, `Aceptaste "${t.nombre}" y apartaste las canchas.`)
                : await accion('horario', { canchaIds: canchas }, 'Canchas apartadas.', 'PUT')
              if (ok) setCanchas(null)
            }}>{t.estado === 'solicitado' ? 'Aceptar y apartar' : 'Apartar estas canchas'}</button></div>
        </Modal>
      )}
      {pago && (
        <Modal titulo={`Comprobante de ${pago.nombre}`} onCerrar={() => setPago(null)}>
          <p className="sub">Debe ser una transferencia de <strong>{bs(t.precioInscripcion)}</strong> con la referencia <code className="codigo">{pago.codigo}</code>. Revisa que el dinero llegó a tu cuenta.</p>
          {pago.comprobanteUrl && <a href={urlArchivo(pago.comprobanteUrl)} target="_blank" rel="noreferrer"><img src={urlArchivo(pago.comprobanteUrl)} alt="Comprobante" style={{ maxWidth: '100%', maxHeight: 420, borderRadius: 12, display: 'block', margin: '10px auto' }} /></a>}
          <label className="campo">Si no coincide, ¿qué le decimos al equipo?<input value={motivoPago} onChange={e => setMotivoPago(e.target.value)} placeholder="Ej: el monto no coincide" /></label>
          <div className="acciones">
            <button className="btn peligro" onClick={async () => { if (await accion(`equipos/${pago.id}/pago`, { aprobar: false, motivo: motivoPago || null }, 'Le avisamos al equipo.')) { setPago(null); setMotivoPago('') } }}>No coincide</button>
            <button className="btn prim" onClick={async () => { if (await accion(`equipos/${pago.id}/pago`, { aprobar: true }, `Pago de ${pago.nombre} confirmado.`)) setPago(null) }}>Recibí {bs(t.precioInscripcion)}</button>
          </div>
        </Modal>
      )}
      {motivo !== null && (
        <Modal titulo="Rechazar el torneo" onCerrar={() => setMotivo(null)}>
          <label className="campo">Motivo (lo ve quien lo propuso)
            <textarea rows={3} value={motivo} onChange={e => setMotivo(e.target.value)} placeholder="Esas fechas tenemos otro evento. ¿Te parece la semana siguiente?" />
          </label>
          <div className="acciones"><button className="btn" onClick={() => setMotivo(null)}>Volver</button>
            <button className="btn peligro" onClick={async () => { if (await accion('responder', { aceptar: false, motivo: motivo || null }, 'Le avisamos al organizador.')) setMotivo(null) }}>Rechazar</button></div>
        </Modal>
      )}
    </Cajon>
  )
}

function FilaPartido({ p, onClick }: { p: Partido; onClick?: () => void }) {
  const jugado = p.estado !== 'pendiente'
  return (
    <div className={`partido-fila ${onClick && p.localId && p.visitaId ? 'clic' : ''}`} onClick={p.localId && p.visitaId ? onClick : undefined}>
      <span className="eq der">{p.local ?? 'Por definir'} {p.local && <Escudo nombre={p.local} color={p.colorLocal ?? '#15803d'} tam={22} />}</span>
      <span className={`marcador ${jugado ? 'jugado' : ''}`}>
        {jugado ? <>{p.golesLocal ?? 0} – {p.golesVisita ?? 0}{p.penalesLocal != null && <small> ({p.penalesLocal}-{p.penalesVisita} p)</small>}{p.estado === 'walkover' && p.localId && p.visitaId && <small> W.O.</small>}</>
          : p.inicio ? <>{new Date(p.inicio).toLocaleDateString('es-BO', { weekday: 'short', day: 'numeric' })} {hhmm(p.inicio)}</> : 'vs'}
      </span>
      <span className="eq">{p.visita && <Escudo nombre={p.visita} color={p.colorVisita ?? '#15803d'} tam={22} />} {p.visita ?? 'Por definir'}</span>
      {p.cancha && !jugado && <span className="sub cancha-partido">{p.cancha}</span>}
    </div>
  )
}

function Tabla({ filas, clasifican }: { filas: Fila[]; clasifican: number }) {
  if (filas.length === 0) return <p className="vacio">La tabla aparece cuando empiece el torneo.</p>
  return (
    <div className="desborde">
      <table className="tabla tabla-pos">
        <thead><tr><th>#</th><th style={{ textAlign: 'left' }}>Equipo</th><th>PJ</th><th>G</th><th>E</th><th>P</th><th>GF</th><th>GC</th><th>DG</th><th>Pts</th></tr></thead>
        <tbody>
          {filas.map(f => (
            <tr key={f.equipoId} className={f.posicion <= clasifican ? 'clasifica' : ''}>
              <td>{f.posicion}</td>
              <td style={{ textAlign: 'left' }}><span style={{ display: 'inline-flex', alignItems: 'center', gap: 8 }}><Escudo nombre={f.equipo} color={f.color} tam={20} />{f.equipo}</span></td>
              <td>{f.pj}</td><td>{f.pg}</td><td>{f.pe}</td><td>{f.pp}</td><td>{f.gf}</td><td>{f.gc}</td><td>{f.dg > 0 ? `+${f.dg}` : f.dg}</td><td><strong>{f.pts}</strong></td>
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}

/** Llave en columnas por ronda, con conectores. */
function Llave({ partidos, onPartido, campeon }: { partidos: Partido[]; onPartido?: (p: Partido) => void; campeon: string | null }) {
  const rondas = [...new Set(partidos.map(p => p.ronda))].sort((a, b) => a - b)
  const total = rondas[rondas.length - 1]
  return (
    <div className="llave desborde">
      {rondas.map((r, i) => (
        <div key={r} className="llave-col" style={{ animationDelay: `${i * 90}ms` }}>
          <p className="etq-fecha">{nombreRonda(r, total).toUpperCase()}</p>
          <div className="llave-partidos">
            {partidos.filter(p => p.ronda === r).sort((a, b) => a.orden - b.orden).map(p => {
              const lado = (id: number | null, nombre: string | null, color: string | null, goles: number | null, pen: number | null) => (
                <div className={`llave-eq ${p.ganadorId && p.ganadorId !== id ? 'perdio' : ''} ${p.ganadorId === id && id ? 'gano' : ''}`}>
                  {nombre ? <Escudo nombre={nombre} color={color ?? '#15803d'} tam={18} /> : <span className="hueco" />}
                  <span className="n">{nombre ?? (p.estado === 'walkover' ? 'Pasa directo' : 'Por definir')}</span>
                  {p.estado !== 'pendiente' && nombre && p.localId && p.visitaId && <b>{goles ?? 0}{pen != null && <small>({pen})</small>}</b>}
                </div>
              )
              return (
                <button key={p.id} className="llave-partido" disabled={!onPartido || !p.localId || !p.visitaId || (p.estado === 'walkover' && (!p.localId || !p.visitaId))}
                  onClick={() => onPartido?.(p)}>
                  {lado(p.localId, p.local, p.colorLocal, p.golesLocal, p.penalesLocal)}
                  {lado(p.visitaId, p.visita, p.colorVisita, p.golesVisita, p.penalesVisita)}
                  {p.inicio && p.estado === 'pendiente' && <span className="llave-hora">{p.cancha} · {new Date(p.inicio).toLocaleDateString('es-BO', { weekday: 'short', day: 'numeric' })} {hhmm(p.inicio)}</span>}
                </button>
              )
            })}
          </div>
        </div>
      ))}
      <div className="llave-col campeon-col">
        <p className="etq-fecha">CAMPEÓN</p>
        <div className="llave-partidos"><div className={`copa ${campeon ? 'hay' : ''}`}><span>🏆</span>{campeon ?? '¿Quién será?'}</div></div>
      </div>
    </div>
  )
}

function EditarPartido({ d, p, onCerrar, onGuardar }: { d: Detalle; p: Partido; onCerrar: () => void; onGuardar: (ruta: string, body: unknown, ok: string) => void }) {
  const jugado = p.estado !== 'pendiente'
  const [modo, setModo] = useState(d.puedoProgramar && !p.inicio && !jugado ? 'programar' : 'resultado')
  const [gl, setGl] = useState(p.golesLocal ?? 0), [gv, setGv] = useState(p.golesVisita ?? 0)
  const [pl, setPl] = useState(0), [pv, setPv] = useState(0)
  const [canchas, setCanchas] = useState<{ id: number; nombre: string }[]>([])
  const [cancha, setCancha] = useState<number | null>(p.canchaId)
  const hoy = hoyBolivia()
  const [dia, setDia] = useState(d.resumen.fechaInicio > hoy ? d.resumen.fechaInicio : hoy)
  const [hora, setHora] = useState(19), [min, setMin] = useState(60)
  const eliminatoria = p.fase === 'eliminatoria'

  useEffect(() => {
    if (!d.puedoProgramar) return
    api<ComplejoDetalle>(`/api/complejos/${d.resumen.complejoId}`).then(c => {
      const l = c.canchas.filter(k => k.deportes.some(x => x.deporteId === d.resumen.deporteId)).map(k => ({ id: k.id, nombre: k.nombre }))
      setCanchas(l); setCancha(x => x ?? l[0]?.id ?? null)
    }).catch(() => {})
  }, [d])

  const Paso = ({ v, set }: { v: number; set: (n: number) => void }) => (
    <div className="paso-goles"><button className="btn chico" onClick={() => set(Math.max(0, v - 1))}>−</button><span key={v} className="num">{v}</span><button className="btn chico" onClick={() => set(v + 1)}>+</button></div>
  )

  return (
    <Modal titulo={`${p.local} vs ${p.visita}`} onCerrar={onCerrar}>
      {d.puedoProgramar && !jugado && (
        <div className="segmentos" style={{ marginBottom: 14 }}>
          <button aria-pressed={modo === 'programar'} onClick={() => setModo('programar')}>Cancha y hora</button>
          <button aria-pressed={modo === 'resultado'} onClick={() => setModo('resultado')}>Resultado</button>
        </div>
      )}
      {modo === 'resultado' ? <>
        <div className="marcador-grande">
          <div><Escudo nombre={p.local!} color={p.colorLocal ?? '#15803d'} tam={44} /><strong>{p.local}</strong><Paso v={gl} set={setGl} /></div>
          <span className="guion">–</span>
          <div><Escudo nombre={p.visita!} color={p.colorVisita ?? '#15803d'} tam={44} /><strong>{p.visita}</strong><Paso v={gv} set={setGv} /></div>
        </div>
        {eliminatoria && gl === gv && (
          <div className="penales"><p>Empate en la llave: define por penales</p>
            <div className="marcador-grande chico"><Paso v={pl} set={setPl} /><span className="guion">–</span><Paso v={pv} set={setPv} /></div></div>
        )}
        <div className="acciones" style={{ flexWrap: 'wrap' }}>
          <button className="btn chico" onClick={() => onGuardar('resultado', { golesLocal: 0, golesVisita: 0, walkover: 'local' }, `W.O.: pasa ${p.local}.`)}>W.O. gana {p.local}</button>
          <button className="btn chico" onClick={() => onGuardar('resultado', { golesLocal: 0, golesVisita: 0, walkover: 'visita' }, `W.O.: pasa ${p.visita}.`)}>W.O. gana {p.visita}</button>
          <span style={{ flex: 1 }} />
          <button className="btn prim" disabled={eliminatoria && gl === gv && pl === pv}
            onClick={() => onGuardar('resultado', { golesLocal: gl, golesVisita: gv, ...(eliminatoria && gl === gv ? { penalesLocal: pl, penalesVisita: pv } : {}) }, 'Resultado guardado.')}>Guardar resultado</button>
        </div>
      </> : <>
        <div className="fila">
          <label className="campo">Cancha<select value={cancha ?? ''} onChange={e => setCancha(Number(e.target.value))}>{canchas.map(k => <option key={k.id} value={k.id}>{k.nombre}</option>)}</select></label>
          <label className="campo">Día<input type="date" min={hoy} value={dia} onChange={e => setDia(e.target.value)} /></label>
          <label className="campo">Hora<select value={hora} onChange={e => setHora(Number(e.target.value))}>{Array.from({ length: 16 }, (_, i) => i + 7).map(h => <option key={h} value={h}>{String(h).padStart(2, '0')}:00</option>)}</select></label>
          <label className="campo">Duración<select value={min} onChange={e => setMin(Number(e.target.value))}>{[40, 50, 60, 90, 120].map(m => <option key={m} value={m}>{m} min</option>)}</select></label>
        </div>
        <p className="sub">La cancha queda bloqueada para reservas en ese horario. Si ya hay una reserva, te avisamos y eliges otro.</p>
        <div className="acciones"><button className="btn" onClick={onCerrar}>Volver</button>
          <button className="btn prim" disabled={!cancha} onClick={() => onGuardar('programar', { canchaId: cancha, inicio: isoBolivia(dia, hora), minutos: min }, 'Partido programado: la cancha quedó apartada.')}>Apartar cancha</button></div>
      </>}
    </Modal>
  )
}

// ------------------------------------------------------------------ crear
function CrearTorneo({ complejoId, onCerrar, onCreado }: { complejoId: number; onCerrar: () => void; onCreado: (id: number) => void }) {
  const [deportes, setDeportes] = useState<Deporte[]>([])
  const hoy = hoyBolivia()
  const enDias = (n: number) => { const x = new Date(hoy + 'T12:00:00'); x.setDate(x.getDate() + n); return x.toISOString().slice(0, 10) }
  const [f, setF] = useState({
    deporteId: 0, nombre: '', descripcion: '', formato: 'eliminacion', publico: true, cupoEquipos: 8, minEquipos: 4,
    jugadoresMin: 5, jugadoresMax: 10, precioInscripcion: 0, fondoPremio: 0, premio: '', dias: 0, horaInicio: '09:00', horaFin: '13:00', canchasN: 1, canchaIds: [] as number[], fechaInicio: enDias(7), fechaFin: enDias(7), cierre: enDias(6),
  })
  const [error, setError] = useState<string | null>(null)
  const [enviando, setEnviando] = useState(false)
  const set = <K extends keyof typeof f>(k: K, v: (typeof f)[K]) => setF(x => ({ ...x, [k]: v }))

  useEffect(() => {
    Promise.all([api<ComplejoDetalle>(`/api/complejos/${complejoId}`), api<Deporte[]>('/api/deportes')]).then(([c, d]) => {
      const ids = new Set(c.canchas.flatMap(k => k.deportes.map(x => x.deporteId)))
      const l = d.filter(x => ids.has(x.id))
      setDeportes(l); setF(x => ({ ...x, deporteId: x.deporteId || l[0]?.id || 0 }))
    }).catch(() => {})
  }, [complejoId])

  const enviar = async () => {
    setEnviando(true); setError(null)
    try {
      const r = await api<Detalle>('/api/torneos', { method: 'POST', body: {
        complejoId, deporteId: f.deporteId, nombre: f.nombre, descripcion: f.descripcion || null, formato: f.formato, publico: f.publico,
        cupoEquipos: f.cupoEquipos, minEquipos: f.minEquipos, jugadoresMin: f.jugadoresMin, jugadoresMax: f.jugadoresMax,
        precioInscripcion: f.precioInscripcion, fondoPremio: f.precioInscripcion > 0 ? f.fondoPremio : 0, gananciaOrganizador: 0, premio: f.premio || null,
        diasSemana: f.dias, horaInicio: f.horaInicio, horaFin: f.horaFin, canchasNecesarias: f.canchasN, canchaIds: f.canchaIds, fechaInicio: f.fechaInicio, fechaFin: f.fechaFin,
        cierreInscripciones: `${f.cierre}T23:59:00-04:00`,
      } })
      onCreado(r.resumen.id)
    } catch (e) { setError(e instanceof ApiError ? e.message : 'Error'); setEnviando(false) }
  }

  return (
    <Cajon titulo="Crear torneo" sub="Se publica al instante en la app" onCerrar={onCerrar}
      pie={<><button className="btn" onClick={onCerrar}>Cancelar</button><button className="btn prim" disabled={enviando || f.nombre.trim().length < 4 || !f.deporteId || f.canchaIds.length !== f.canchasN || f.horaFin <= f.horaInicio} onClick={enviar}>{enviando ? 'Publicando…' : 'Publicar torneo'}</button></>}>
      {error && <Aviso tipo="error">{error}</Aviso>}
      <label className="campo">Nombre<input value={f.nombre} maxLength={80} onChange={e => set('nombre', e.target.value)} required /></label>
      <div className="fila" style={{ marginTop: 12 }}>
        <label className="campo">Deporte<select value={f.deporteId} onChange={e => set('deporteId', Number(e.target.value))}>{deportes.map(d => <option key={d.id} value={d.id}>{d.nombre}</option>)}</select></label>
        <label className="campo">Formato<select value={f.formato} onChange={e => { set('formato', e.target.value); if (e.target.value === 'grupos' && f.minEquipos < 6) set('minEquipos', 6) }}>
          {Object.entries(FORMATOS).map(([k, v]) => <option key={k} value={k}>{v}</option>)}</select></label>
        <label className="campo">Cupo de equipos<input type="number" min={3} max={32} value={f.cupoEquipos} onChange={e => set('cupoEquipos', Number(e.target.value))} /></label>
        <label className="campo">Mínimo para jugarse<input type="number" min={f.formato === 'grupos' ? 6 : 3} max={f.cupoEquipos} value={f.minEquipos} onChange={e => set('minEquipos', Number(e.target.value))} /></label>
        <label className="campo">Jugadores mín. por equipo<input type="number" min={1} max={30} value={f.jugadoresMin} onChange={e => set('jugadoresMin', Number(e.target.value))} /></label>
        <label className="campo">Jugadores máx. (con suplentes)<input type="number" min={f.jugadoresMin} max={30} value={f.jugadoresMax} onChange={e => set('jugadoresMax', Number(e.target.value))} /></label>
        <label className="campo">Empieza<input type="date" min={hoy} value={f.fechaInicio} onChange={e => { set('fechaInicio', e.target.value); if (f.fechaFin < e.target.value) set('fechaFin', e.target.value) }} /></label>
        <label className="campo">Termina<input type="date" min={f.fechaInicio} value={f.fechaFin} onChange={e => set('fechaFin', e.target.value)} /></label>
        <label className="campo">Cierran las inscripciones<input type="date" min={hoy} max={f.fechaInicio} value={f.cierre} onChange={e => set('cierre', e.target.value)} /></label>
        <label className="campo">Inscripción por equipo (Bs)<input type="number" min={0} value={f.precioInscripcion} onChange={e => set('precioInscripcion', Number(e.target.value))} /></label>
        <label className="campo">De eso, para el premio (Bs)<input type="number" min={0} max={f.precioInscripcion} value={f.fondoPremio} disabled={f.precioInscripcion <= 0} onChange={e => set('fondoPremio', Number(e.target.value))} /></label>
      </div>
      <div style={{ marginTop: 14 }}>
        <p className="etq-fecha">Días de juego (sin marcar = todos)</p>
        <div className="segmentos" style={{ flexWrap: 'wrap', marginTop: 6 }}>
          {[1, 2, 3, 4, 5, 6, 0].map(i => <button key={i} type="button" aria-pressed={!!(f.dias & (1 << i))} onClick={() => { set('dias', f.dias ^ (1 << i)); set('canchaIds', []) }}>{DIAS[i]}</button>)}
        </div>
      </div>
      <div className="fila" style={{ marginTop: 12 }}>
        <label className="campo">Desde<select value={f.horaInicio} onChange={e => { set('horaInicio', e.target.value); set('canchaIds', []) }}>{Array.from({ length: 16 }, (_, i) => `${String(i + 7).padStart(2, '0')}:00`).map(h => <option key={h}>{h}</option>)}</select></label>
        <label className="campo">Hasta<select value={f.horaFin} onChange={e => { set('horaFin', e.target.value); set('canchaIds', []) }}>{Array.from({ length: 16 }, (_, i) => `${String(i + 8).padStart(2, '0')}:00`).map(h => <option key={h}>{h}</option>)}</select></label>
        <label className="campo">Canchas a la vez<input type="number" min={1} max={6} value={f.canchasN} onChange={e => { set('canchasN', Number(e.target.value)); set('canchaIds', []) }} /></label>
      </div>
      {f.deporteId > 0 && f.horaFin > f.horaInicio && (
        <div style={{ marginTop: 10 }}>
          <p className="etq-fecha">Canchas a apartar</p>
          <ElegirCanchas q={{ complejoId, deporteId: f.deporteId, fechaInicio: f.fechaInicio, fechaFin: f.fechaFin, diasSemana: f.dias, horaInicio: f.horaInicio, horaFin: f.horaFin }}
            necesarias={f.canchasN} elegidas={f.canchaIds} onCambio={v => set('canchaIds', v)} />
        </div>
      )}
      <label className="campo" style={{ marginTop: 12 }}>Premio<input value={f.premio} maxLength={120} onChange={e => set('premio', e.target.value)} placeholder="Bs 1.000 + trofeo y medallas" /></label>
      <label className="campo" style={{ marginTop: 12 }}>Reglas y descripción<textarea rows={4} maxLength={1500} value={f.descripcion} onChange={e => set('descripcion', e.target.value)} placeholder="2 tiempos de 20 min. Tarjetas amarillas acumulables…" /></label>
      <div style={{ marginTop: 12 }}><Interruptor marcado={f.publico} onCambio={v => set('publico', v)}>Abierto: cualquiera lo ve en la app y puede inscribirse</Interruptor></div>
    </Cajon>
  )
}
