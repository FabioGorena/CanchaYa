import L from 'leaflet'
import 'leaflet/dist/leaflet.css'
import { useEffect, useRef, useState } from 'react'

type Props = { lat: number; lng: number; onChange: (lat: number, lng: number, direccion?: string) => void }
type Lugar = { display_name: string; lat: string; lon: string }

// Pin propio (el de Leaflet necesita imágenes sueltas que Vite no copia)
const pin = L.divIcon({
  className: 'pin-mapa',
  html: '<span class="pin-gota"><span class="pin-punto"></span></span><span class="pin-sombra"></span>',
  iconSize: [36, 46], iconAnchor: [18, 44],
})

const r6 = (v: number) => Math.round(v * 1e6) / 1e6

/** Mapa para elegir la ubicación del complejo: tocar, arrastrar el pin o buscar una dirección. */
export function SelectorUbicacion({ lat, lng, onChange }: Props) {
  const caja = useRef<HTMLDivElement>(null)
  const mapa = useRef<L.Map | null>(null)
  const marca = useRef<L.Marker | null>(null)
  const cambio = useRef(onChange); cambio.current = onChange
  const [busqueda, setBusqueda] = useState('')
  const [resultados, setResultados] = useState<Lugar[]>([])
  const [buscando, setBuscando] = useState(false)

  useEffect(() => {
    if (!caja.current || mapa.current) return
    const m = L.map(caja.current, { zoomControl: true, attributionControl: true }).setView([lat || -17.3935, lng || -66.157], 16)
    L.tileLayer('https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Base/MapServer/tile/{z}/{y}/{x}', { maxZoom: 19, maxNativeZoom: 16, attribution: '© Esri · OpenStreetMap' }).addTo(m)
    L.tileLayer('https://server.arcgisonline.com/ArcGIS/rest/services/Canvas/World_Light_Gray_Reference/MapServer/tile/{z}/{y}/{x}', { maxZoom: 19, maxNativeZoom: 16 }).addTo(m)
    const mk = L.marker([lat || -17.3935, lng || -66.157], { icon: pin, draggable: true, autoPan: true }).addTo(m)
    mk.on('dragstart', () => caja.current?.classList.add('arrastrando-pin'))
    mk.on('dragend', () => {
      caja.current?.classList.remove('arrastrando-pin')
      const p = mk.getLatLng(); cambio.current(r6(p.lat), r6(p.lng))
    })
    m.on('click', (e: L.LeafletMouseEvent) => { mk.setLatLng(e.latlng); cambio.current(r6(e.latlng.lat), r6(e.latlng.lng)) })
    mapa.current = m; marca.current = mk
    // El contenedor puede cambiar de tamaño al montarse dentro de una tarjeta
    setTimeout(() => m.invalidateSize(), 120)
    return () => { m.remove(); mapa.current = null }
  }, []) // eslint-disable-line

  // Si cambia desde fuera (otro complejo), mover el pin
  useEffect(() => {
    const mk = marca.current, m = mapa.current
    if (!mk || !m) return
    const p = mk.getLatLng()
    if (Math.abs(p.lat - lat) > 1e-6 || Math.abs(p.lng - lng) > 1e-6) { mk.setLatLng([lat, lng]); m.setView([lat, lng]) }
  }, [lat, lng])

  const buscar = async () => {
    if (busqueda.trim().length < 3) return
    setBuscando(true)
    try {
      const url = `https://nominatim.openstreetmap.org/search?format=json&limit=5&countrycodes=bo&accept-language=es&q=${encodeURIComponent(busqueda)}`
      setResultados(await (await fetch(url)).json())
    } catch { setResultados([]) } finally { setBuscando(false) }
  }

  const elegir = (l: Lugar) => {
    const la = r6(Number(l.lat)), lo = r6(Number(l.lon))
    marca.current?.setLatLng([la, lo]); mapa.current?.flyTo([la, lo], 17, { duration: 0.6 })
    setResultados([]); setBusqueda('')
    onChange(la, lo, l.display_name.split(',').slice(0, 3).join(',').trim())
  }

  const miUbicacion = () => navigator.geolocation?.getCurrentPosition(p => {
    const la = r6(p.coords.latitude), lo = r6(p.coords.longitude)
    marca.current?.setLatLng([la, lo]); mapa.current?.flyTo([la, lo], 17, { duration: 0.6 }); onChange(la, lo)
  })

  return (
    <div className="selector-ubicacion">
      <div className="buscador-mapa">
        <input value={busqueda} placeholder="Buscar dirección o lugar…" onChange={e => setBusqueda(e.target.value)}
          onKeyDown={e => { if (e.key === 'Enter') { e.preventDefault(); buscar() } }} />
        <button type="button" className="btn chico" onClick={buscar} disabled={buscando}>{buscando ? 'Buscando…' : 'Buscar'}</button>
        <button type="button" className="btn chico" onClick={miUbicacion} title="Usar mi ubicación">📍</button>
        {resultados.length > 0 && (
          <ul className="resultados-mapa">
            {resultados.map(r => <li key={r.lat + r.lon}><button type="button" onClick={() => elegir(r)}>{r.display_name}</button></li>)}
          </ul>
        )}
      </div>
      <div ref={caja} className="mapa-ubicacion" />
      <p className="sub">Toca el mapa o arrastra el pin hasta la puerta del complejo. Así tus clientes llegan con "Cómo llegar".</p>
    </div>
  )
}
