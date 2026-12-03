# CanchaYa – Sistema de reserva de canchas deportivas

Proyecto final de **Web III**, Universidad del Valle. Docente: Cristhian Montaño.

## Equipo

| Integrante | Parte principal |
|---|---|
| Fabio Mateo Gorena Orellana | App móvil Flutter (clientes y personal del complejo) |
| Santiago Bohorquez | API ASP.NET Core y base de datos PostgreSQL |
| Hugo Nava | Panel web React, scripts de despliegue y documentación |

Tablero de tareas en Trello: https://trello.com/b/Fwe1lGyT/canchaya-proyecto-final-web-iii

API REST propia en **ASP.NET Core (.NET 10)** + **PostgreSQL**. Sin Node.js ni Express.

---

## Avance 1 (10 %)

| Parte | Estado |
|---|---|
| Base de datos: las 20 tablas, con claves, restricciones CHECK/UNIQUE y el `EXCLUDE` anti-choques | ✅ Hecho y probado |
| Datos de prueba: usuarios por rol, deportes, complejo con canchas divisibles y polivalentes, horarios, tarifas, feriados 2026 | ✅ Hecho |
| API: estructura en capas (Controllers → Services → DbContext), las 19 entidades mapeadas con EF Core | ✅ Hecho |
| Autenticación JWT (registro, login, perfil) con contraseñas en BCrypt y 4 roles | ✅ Hecho |
| CRUD de deportes (solo superadmin) | ✅ Hecho |
| Complejos: búsqueda para el mapa (filtro por deporte y distancia), detalle con plano y canchas, registro, edición con autorización por recurso, aprobación por el superadmin | ✅ Hecho |
| Swagger con botón **Authorize** para probar con el token | ✅ Hecho |

## Avance 2 – Motor de reservas

| Parte | Estado |
|---|---|
| Disponibilidad por cancha y día (bloques de 1 hora con estado y precio) | ✅ Probado |
| Estado del plano por hora: libre, **parcial** (F11 con una mitad ocupada) u ocupada | ✅ Probado |
| Reservas con retención de 10 minutos, adelanto (30% o 100% con 3 inasistencias) | ✅ Probado |
| Choques bloqueados por PostgreSQL, respuesta 409 con horarios alternativos | ✅ Probado |
| Canchas divisibles: reservar la F11 ocupa sus mitades y viceversa | ✅ Probado |
| Tarifas nocturnas, feriados y precio base por deporte | ✅ Probado |
| Comprobante de pago, validación por el complejo, reembolsos al cancelar | ✅ Probado |
| Cancelación con política de horas, reservas manuales, bloqueos que cancelan y avisan | ✅ Probado |
| Check-in con el código del ticket (desde 30 min antes) | ✅ |
| Tareas automáticas: expirar retenciones y marcar inasistencias cada 30 s | ✅ |
| Notificaciones del usuario | ✅ |

## Avance 3 – Clientes, panel y torneos

| Parte | Estado |
|---|---|
| App Flutter: mapa de complejos, plano con estado en vivo, reserva por horas, pago del adelanto con QR, mis reservas, calificaciones | ✅ |
| App Flutter: modo personal (agenda del día, check-in con escáner, pagos, editor del plano) | ✅ |
| Panel web React: calendario del día, reservas manuales, bloqueos, canchas/horarios/tarifas, plano, pagos, reportes | ✅ |
| Superadmin: aprobación de complejos, deportes y cobro de comisiones con fecha de corte | ✅ |
| Torneos: inscripción de equipos, pagos de inscripción, llave/grupos, horario apartado en las canchas | ✅ |
| Tiempo real (SignalR): plano, calendario y hojas de reserva se actualizan solos | ✅ |

---

## Estructura

```
CanchaYa/
├── database/
│   ├── 01_esquema.sql          ← las 20 tablas
│   └── 02_datos_prueba.sql     ← datos de ejemplo
├── backend/
│   ├── CanchaYa.slnx           ← abrir con Visual Studio
│   └── CanchaYa.Api/
│       ├── Controllers/        ← endpoints
│       ├── Services/           ← reglas de negocio
│       ├── Data/               ← DbContext (EF Core + Npgsql)
│       ├── Models/             ← las 19 entidades
│       ├── DTOs/               ← lo que entra y sale de la API
│       └── Common/             ← errores y middleware
├── web/                        ← panel web React + Vite
├── mobile/                     ← app Flutter (Android, iOS y web)
├── docs/                       ← propuesta del proyecto
└── docker-compose.yml          ← PostgreSQL listo con los datos
```

---

## Cómo ejecutarlo

### Forma rápida (Windows + Docker Desktop)

1. Doble clic en **`iniciar.bat`**: levanta PostgreSQL en Docker con los datos de prueba, compila la API y la deja corriendo en una ventana aparte.
2. Abre **http://localhost:5159/swagger**.
3. Para dejar la base como nueva (borra lo que hayas creado en las pruebas): doble clic en **`reiniciar_base.bat`**.
4. Después de cambiar el código o el esquema: doble clic en **`actualizar.bat`** (detiene la API, recrea la base, compila y la vuelve a levantar).

### Forma manual

#### 1. Base de datos

**Opción A – con Docker** (carga el esquema y los datos solo):

```bash
docker compose up -d
```

**Opción B – con PostgreSQL instalado** (pgAdmin o consola):

```bash
psql -U postgres -c "CREATE DATABASE canchaya"
psql -U postgres -d canchaya -f database/01_esquema.sql
psql -U postgres -d canchaya -f database/02_datos_prueba.sql
```

Si tu contraseña de `postgres` no es `postgres`, cámbiala en
`backend/CanchaYa.Api/appsettings.json` → `ConnectionStrings:CanchaYa`.

#### 2. API

Abre `backend/CanchaYa.slnx` en Visual Studio y presiona **F5**, o desde la consola:

```bash
cd backend/CanchaYa.Api
dotnet run
```

Se abre Swagger en **http://localhost:5159/swagger**.

#### 3. Probar en Swagger

1. `POST /api/auth/login` con un usuario de prueba.
2. Copia el `token` de la respuesta.
3. Botón **Authorize** → pega el token → **Authorize**.
4. Ya puedes probar los endpoints protegidos.

---

## Usuarios de prueba

Contraseña de todos: **`CanchaYa123`**

| Correo | Rol |
|---|---|
| superadmin@canchaya.bo | superadmin |
| admin@canchaya.bo | admin (dueño del "Complejo Deportivo Demo") |
| empleado@canchaya.bo | empleado |
| cliente@canchaya.bo | cliente |

---

## Endpoints de este avance

| Método | Ruta | Acceso | Qué hace |
|---|---|---|---|
| POST | `/api/auth/register` | Público | Registra cliente (o dueño con `esPropietario: true`) |
| POST | `/api/auth/login` | Público | Devuelve el token JWT |
| GET | `/api/auth/me` | Con token | Datos del usuario |
| GET | `/api/deportes` | Público | Catálogo de deportes |
| POST / PUT / DELETE | `/api/deportes` | Superadmin | Administrar deportes |
| GET | `/api/complejos?deporteId=&lat=&lng=&radioKm=` | Público | Complejos aprobados para el mapa |
| GET | `/api/complejos/{id}` | Público | Detalle con plano y canchas |
| GET | `/api/admin/complejos/mios` | Admin | Mis complejos |
| POST | `/api/admin/complejos` | Admin | Registrar complejo (queda pendiente) |
| PUT | `/api/admin/complejos/{id}` | Admin dueño | Editar (403 si no es tuyo) |
| GET | `/api/admin/complejos/pendientes` | Superadmin | Complejos por aprobar |
| PATCH | `/api/admin/complejos/{id}/estado?estado=aprobado` | Superadmin | Aprobar o suspender |
| GET | `/api/canchas/{id}/disponibilidad?fecha=&deporteId=` | Público | Bloques de 1 hora con estado y precio |
| GET | `/api/complejos/{id}/estado?fecha=&hora=21:00` | Público | Estado de cada cancha para pintar el plano |
| POST | `/api/reservas` | Con token | Reservar (queda Pendiente 10 min) |
| GET | `/api/reservas/mias` · `/api/reservas/{id}` | Con token | Mis reservas / detalle |
| PATCH | `/api/reservas/{id}/cancelar` | Cliente o personal | Cancelar (con reembolso si había adelanto) |
| POST | `/api/reservas/{id}/pagos` | Cliente | Enviar comprobante del adelanto |
| GET | `/api/admin/complejos/{id}/reservas?fecha=` | Personal | Calendario del día |
| POST | `/api/admin/reservas` | Personal | Reserva manual (queda Confirmada) |
| GET | `/api/admin/complejos/{id}/pagos/pendientes` | Personal | Comprobantes y reembolsos por revisar |
| PATCH | `/api/admin/pagos/{id}/validar` | Personal | Aprobar o rechazar un comprobante |
| POST | `/api/admin/checkin` | Personal | Check-in con el código del ticket |
| POST | `/api/admin/bloqueos` | Personal | Bloquear cancha (cancela y avisa a los afectados) |
| GET · PATCH | `/api/notificaciones` · `/api/notificaciones/leer` | Con token | Mis avisos |

"Personal" = dueño del complejo, empleado asignado a él o superadmin. Todas las horas van en hora de Bolivia (`-04:00`).

---

## Lo que ya demuestra la base de datos

El constraint `no_solapar_cancha` de la tabla `ocupacion` impide reservar la misma cancha
en horarios que se cruzan. Como una reserva ocupa también las canchas padre e hijas,
**si la cancha de fútbol 11 está reservada de 20:00 a 21:00, PostgreSQL rechaza una reserva
de la mitad de fútbol 7 de 20:30 a 21:30**:

```
ERROR: conflicting key value violates exclusion constraint "no_solapar_cancha"
```

## Avance 3: panel web (React)

1. Levanta la API con `iniciar.bat` (o `actualizar.bat` para recompilar y dejar la base limpia).
2. Doble clic en `iniciar_panel.bat` (la primera vez instala dependencias).
3. Abre http://localhost:5173 (si ese puerto ya está ocupado por otro proyecto, Vite usa el 5174; mira la ventana "CanchaYa Panel").

Usuarios: admin@canchaya.bo, empleado@canchaya.bo o superadmin@canchaya.bo, con la contraseña `CanchaYa123`.

| Pantalla | Qué hace |
|---|---|
| Resumen y calendario | Indicadores del día, calendario canchas por horas (las canchas divisibles se bloquean entre sí), reserva manual, bloqueos, check-in por código |
| Pagos | Revisar el comprobante del adelanto, aprobar o rechazar, marcar devoluciones |
| Plano del complejo | Arrastrar y redimensionar canchas; la cancha grande mueve sus divisiones |
| Aprobar complejos (superadmin) | Aprobar, rechazar o suspender complejos |
| Deportes (superadmin) | Catálogo de deportes |

## Avance 4: canchas editables, plano con elementos y app movil

- Panel: pagina **Canchas y precios** (crear, editar deportes y precios, horario, tarifas especiales, eliminar), plano con **elementos** (entrada, parqueo, banos, cafeteria...) y **Configuracion y equipo** (datos del complejo, QR de cobro, personal).
- Base de datos: 20 tablas (nueva `elemento_plano`) y columna `qr_pago_url`.
- API: CRUD de canchas, horarios, tarifas, equipo y subida de imagenes (`POST /api/archivos`).
- App movil Flutter en `mobile/` (un solo codigo para Android, iOS y web):
  1. `app_preparar.bat` la primera vez (crea Android/iOS/web/Windows e instala paquetes).
  2. `app_movil.bat` para abrirla en modo desarrollo en http://localhost:5300, o
  3. `app_web.bat` para compilarla y servirla desde la API en http://localhost:5159/app/
  Usuario de prueba: cliente@canchaya.bo / CanchaYa123

## Avance 5: roles en la app, comisiones y celular

- La app muestra una experiencia distinta segun el rol: cliente (reservar), dueno y personal (reservas del dia, pagos, check-in con camara) y superadmin (cobros y aprobacion de complejos). El dueno puede cambiar a "Reservar como cliente".
- Cobro de CanchaYa: cada reserva de la app confirmada genera una comision (% del total, por complejo). El 1 de cada mes se hace el corte automatico (liquidacion); el complejo paga al QR de CanchaYa, sube el comprobante y el superadmin lo confirma. Tablas nuevas: comision, liquidacion, parametro (23 en total).
- Panel: "Mi cuenta con CanchaYa" (dueno) y "Cobros" (superadmin).
- **Celular:** con la API abierta, `celular.bat` compila la version web y el APK. En el celular (misma Wi-Fi): http://IP_DE_LA_PC:5159/app/ o descarga http://IP_DE_LA_PC:5159/descargas/CanchaYa.apk (la IP sale en celular.log).

---

## Scripts de mantenimiento (Windows)

| Archivo | Qué hace |
|---|---|
| `LEVANTAR_Y_ACTUALIZAR.bat` | Docker + migraciones 04 y 05 (sin borrar datos) + compila y levanta la API + recompila la app web + panel + túnel para el celular |
| `ACTUALIZAR_API.bat` | Solo migraciones + recompilar y reiniciar la API (el enlace del túnel no cambia) |
| `app_web.bat` | Recompila la app Flutter para web y la publica en `/app/` |
| `LIMPIAR_PRUEBAS_QA.bat` | Borra los datos de la revisión QA del 02/12/2026 |

Migraciones sobre una base que ya tiene datos: `03_migrar_pagos_torneo.sql`, `04_migrar_horario_torneo.sql`, `05_migrar_ocupacion_mitades.sql`.

### Revisión QA (02/12/2026)
- Si llegas a las 07:00 y ya hay una reserva a las 09:00, la app y el panel solo dejan elegir hasta 2 horas y dicen por qué ("hasta las 09:00: desde esa hora la cancha ya está reservada"). Si alguien reserva mientras la hoja está abierta, la duración se recorta sola.
- Las dos mitades de una cancha divisible ya se pueden reservar a la vez (antes la segunda daba 409). La F11 sigue chocando con cualquier mitad ocupada.
- La barra "hora de llegada" usa el horario real del complejo (antes fija 08–22). El calendario y los formularios del panel también.
- Nuevo: quitar un bloqueo desde el panel (`DELETE /api/admin/bloqueos/{id}`).
- Arreglado: la app web pedía `ink_sparkle.frag` y la API respondía 404 (error en consola al tocar botones).
