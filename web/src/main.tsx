import { StrictMode, type ReactNode } from 'react'
import { createRoot } from 'react-dom/client'
import { BrowserRouter, Navigate, Route, Routes } from 'react-router-dom'
import './styles.css'
import { SesionProvider, useSesion } from './sesion'
import { Layout } from './components/Layout'
import { Login } from './pages/Login'
import { Resumen } from './pages/Resumen'
import { Pagos } from './pages/Pagos'
import { Plano } from './pages/Plano'
import { Canchas } from './pages/Canchas'
import { Configuracion } from './pages/Configuracion'
import { Cuenta } from './pages/Cuenta'
import { Reportes } from './pages/Reportes'
import { SuperCobros } from './pages/SuperCobros'
import { SuperComplejos } from './pages/SuperComplejos'
import { SuperDeportes } from './pages/SuperDeportes'
import { Torneos } from './pages/Torneos'

function Protegida({ children, roles }: { children: ReactNode; roles?: string[] }) {
  const { usuario, cargando } = useSesion()
  if (cargando) return <p style={{ padding: 40 }}>Cargando…</p>
  if (!usuario) return <Navigate to="/login" replace />
  if (roles && !roles.includes(usuario.rol)) return <Navigate to="/" replace />
  return <>{children}</>
}

createRoot(document.getElementById('root')!).render(
  <StrictMode>
    <SesionProvider>
      <BrowserRouter>
        <Routes>
          <Route path="/login" element={<Login />} />
          <Route element={<Protegida><Layout /></Protegida>}>
            <Route index element={<Resumen />} />
            <Route path="pagos" element={<Pagos />} />
            <Route path="canchas" element={<Canchas />} />
            <Route path="torneos" element={<Torneos />} />
            <Route path="configuracion" element={<Protegida roles={['admin', 'superadmin']}><Configuracion /></Protegida>} />
            <Route path="reportes" element={<Protegida roles={['admin', 'superadmin']}><Reportes /></Protegida>} />
            <Route path="cuenta" element={<Protegida roles={['admin']}><Cuenta /></Protegida>} />
            <Route path="super/cobros" element={<Protegida roles={['superadmin']}><SuperCobros /></Protegida>} />
            <Route path="plano" element={<Protegida roles={['admin', 'superadmin']}><Plano /></Protegida>} />
            <Route path="super/complejos" element={<Protegida roles={['superadmin']}><SuperComplejos /></Protegida>} />
            <Route path="super/deportes" element={<Protegida roles={['superadmin']}><SuperDeportes /></Protegida>} />
          </Route>
          <Route path="*" element={<Navigate to="/" replace />} />
        </Routes>
      </BrowserRouter>
    </SesionProvider>
  </StrictMode>,
)
