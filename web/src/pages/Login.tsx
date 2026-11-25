import { useState, type FormEvent } from 'react'
import { Navigate, useNavigate } from 'react-router-dom'
import { ApiError } from '../api'
import { Aviso, Marca } from '../components/Comunes'
import { useSesion } from '../sesion'

const PRUEBA = [
  ['admin@canchaya.bo', 'Dueño del complejo'],
  ['empleado@canchaya.bo', 'Recepcionista'],
  ['superadmin@canchaya.bo', 'Superadministrador'],
]

export function Login() {
  const { usuario, entrar, salir } = useSesion()
  const navegar = useNavigate()
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState('')
  const [enviando, setEnviando] = useState(false)

  if (usuario && usuario.rol !== 'cliente') return <Navigate to="/" replace />

  const enviar = async (e: FormEvent) => {
    e.preventDefault()
    setError('')
    setEnviando(true)
    try {
      const u = await entrar(email, password)
      if (u.rol === 'cliente') {
        salir()
        setError('Este panel es para complejos deportivos. Los clientes reservan desde la app CanchaYa.')
      } else navegar('/')
    } catch (err) {
      setError(err instanceof ApiError ? err.message : 'No se pudo iniciar sesión.')
    } finally {
      setEnviando(false)
    }
  }

  return (
    <div className="login">
      <section className="lado" aria-label="CanchaYa">
        <Collage />
        <div className="lado-contenido">
          <Marca tam={36} animado />
          <div>
            <h1>Tu complejo deportivo, sin cuaderno ni WhatsApp.</h1>
            <p>Reservas sin choques, pagos validados en un clic y un plano de tus canchas que tus clientes ven en vivo desde la app.</p>
            <ul className="sellos">
              <li>Sin choques de horario</li><li>Pagos en un clic</li><li>Todo en tiempo real</li>
            </ul>
          </div>
          <p style={{ fontSize: 13 }}>Panel para dueños, recepcionistas y administración.</p>
        </div>
      </section>
      <form onSubmit={enviar} className="entrar">
        <h2>Iniciar sesión</h2>
        <label className="campo">Correo<input type="email" autoComplete="username" required value={email} onChange={e => setEmail(e.target.value)} /></label>
        <label className="campo">Contraseña<input type="password" autoComplete="current-password" required value={password} onChange={e => setPassword(e.target.value)} /></label>
        <Aviso tipo="error">{error}</Aviso>
        <button className="btn prim" disabled={enviando}>{enviando ? 'Entrando…' : 'Entrar'}</button>
        <div className="prueba">
          Usuarios de prueba (contraseña <code>CanchaYa123</code>):<br />
          {PRUEBA.map(([correo, rol]) => (
            <span key={correo}>
              <button type="button" onClick={() => { setEmail(correo); setPassword('CanchaYa123') }}>{correo}</button> · {rol}<br />
            </span>
          ))}
        </div>
      </form>
    </div>
  )
}

const FOTOS = [['futbol', 'Fútbol'], ['basquet', 'Básquet'], ['tenis', 'Tenis'], ['voley', 'Vóley'], ['futsal', 'Futsal'], ['padel', 'Pádel']]

/** Mosaico de canchas vistas desde arriba que se desliza despacio (solo decorativo). */
function Collage() {
  const columnas = [[0, 3], [1, 4], [2, 5]]
  return (
    <div className="collage" aria-hidden="true">
      {columnas.map((col, c) => (
        <div key={c} className={`col-collage c${c}`}>
          {[...col, ...col].map((i, k) => (
            <figure key={k} style={{ ['--i' as string]: c + (k % 2) * 3 }}>
              <img src={`/fotos/${FOTOS[i][0]}.jpg`} alt="" loading={k < 2 ? 'eager' : 'lazy'} />
              <figcaption>{FOTOS[i][1]}</figcaption>
            </figure>
          ))}
        </div>
      ))}
    </div>
  )
}
