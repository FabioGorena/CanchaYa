-- =====================================================================
--  CanchaYa - Esquema de base de datos (PostgreSQL 15+)
--  28 tablas agrupadas en 6 dominios:
--    1) Usuarios y seguridad   2) Complejos y canchas
--    3) Horarios y precios     4) Reservas y pagos
--    5) Cobro de la plataforma (comisiones y liquidaciones)
--    6) Torneos (equipos, partidos y llaves)
--  Ejecutar sobre una base vacia:  psql -U postgres -d canchaya -f 01_esquema.sql
-- =====================================================================

CREATE EXTENSION IF NOT EXISTS btree_gist;   -- necesaria para el EXCLUDE anti-choques

-- =====================================================================
-- 1) USUARIOS Y SEGURIDAD
-- =====================================================================

CREATE TABLE usuario (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre          VARCHAR(100) NOT NULL,
    email           VARCHAR(150) NOT NULL UNIQUE,
    telefono        VARCHAR(20),
    password_hash   TEXT         NOT NULL,
    rol             VARCHAR(20)  NOT NULL DEFAULT 'cliente'
                    CHECK (rol IN ('cliente', 'admin', 'empleado', 'superadmin')),
    inasistencias   INT          NOT NULL DEFAULT 0 CHECK (inasistencias >= 0),
    foto_url        TEXT,                                    -- foto de perfil
    activo          BOOLEAN      NOT NULL DEFAULT TRUE,
    creado_en       TIMESTAMPTZ  NOT NULL DEFAULT now()
);

CREATE TABLE refresh_token (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    usuario_id      BIGINT       NOT NULL REFERENCES usuario(id) ON DELETE CASCADE,
    token_hash      TEXT         NOT NULL UNIQUE,
    expira_en       TIMESTAMPTZ  NOT NULL,
    revocado        BOOLEAN      NOT NULL DEFAULT FALSE,
    creado_en       TIMESTAMPTZ  NOT NULL DEFAULT now()
);

CREATE TABLE notificacion (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    usuario_id      BIGINT       NOT NULL REFERENCES usuario(id) ON DELETE CASCADE,
    titulo          VARCHAR(120) NOT NULL,
    mensaje         TEXT         NOT NULL,
    leida           BOOLEAN      NOT NULL DEFAULT FALSE,
    fecha           TIMESTAMPTZ  NOT NULL DEFAULT now()
);

-- =====================================================================
-- 2) COMPLEJOS Y CANCHAS
-- =====================================================================

CREATE TABLE complejo (
    id                        BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    propietario_id            BIGINT        NOT NULL REFERENCES usuario(id),
    nombre                    VARCHAR(120)  NOT NULL,
    descripcion               TEXT,
    direccion                 VARCHAR(200)  NOT NULL,
    latitud                   NUMERIC(9,6)  NOT NULL CHECK (latitud  BETWEEN -90  AND 90),
    longitud                  NUMERIC(9,6)  NOT NULL CHECK (longitud BETWEEN -180 AND 180),
    telefono                  VARCHAR(20),
    qr_pago_url               TEXT,                         -- QR de cobro del complejo (el cliente paga el adelanto ahí)
    foto_url                  TEXT,                         -- foto de portada / logo del complejo
    estado                    VARCHAR(20)   NOT NULL DEFAULT 'pendiente'
                              CHECK (estado IN ('pendiente', 'aprobado', 'suspendido')),
    horas_limite_cancelacion  INT           NOT NULL DEFAULT 2  CHECK (horas_limite_cancelacion >= 0),
    porcentaje_adelanto       INT           NOT NULL DEFAULT 30 CHECK (porcentaje_adelanto BETWEEN 0 AND 100),
    comision_porcentaje       NUMERIC(5,2)  NOT NULL DEFAULT 5  CHECK (comision_porcentaje BETWEEN 0 AND 30), -- lo que cobra CanchaYa por reserva
    creado_en                 TIMESTAMPTZ   NOT NULL DEFAULT now()
);

-- N:M usuario <-> complejo (empleados del complejo)
CREATE TABLE empleado_complejo (
    usuario_id      BIGINT       NOT NULL REFERENCES usuario(id)  ON DELETE CASCADE,
    complejo_id     BIGINT       NOT NULL REFERENCES complejo(id) ON DELETE CASCADE,
    permiso         VARCHAR(20)  NOT NULL DEFAULT 'recepcion'
                    CHECK (permiso IN ('recepcion', 'gestion')),
    PRIMARY KEY (usuario_id, complejo_id)
);

-- 1:1 con complejo
CREATE TABLE plano_complejo (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    complejo_id     BIGINT       NOT NULL UNIQUE REFERENCES complejo(id) ON DELETE CASCADE,
    imagen_url      TEXT,
    ancho           INT          NOT NULL DEFAULT 1000 CHECK (ancho > 0),
    alto            INT          NOT NULL DEFAULT 600  CHECK (alto  > 0)
);

-- Elementos del plano que no se reservan: entrada, parqueo, baños, cafetería, etc.
CREATE TABLE elemento_plano (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    complejo_id     BIGINT       NOT NULL REFERENCES complejo(id) ON DELETE CASCADE,
    tipo            VARCHAR(20)  NOT NULL
                    CHECK (tipo IN ('entrada', 'parqueo', 'banos', 'cafeteria', 'graderia',
                                    'vestuario', 'recepcion', 'area_verde', 'juegos', 'otro')),
    etiqueta        VARCHAR(60),
    -- Plano libre tipo pizarra: coordenadas en metros, sin un borde fijo
    pos_x           REAL         NOT NULL DEFAULT 0   CHECK (pos_x  BETWEEN -5000 AND 5000),
    pos_y           REAL         NOT NULL DEFAULT 0   CHECK (pos_y  BETWEEN -5000 AND 5000),
    ancho           REAL         NOT NULL DEFAULT 8   CHECK (ancho  BETWEEN 0.5 AND 1000),
    alto            REAL         NOT NULL DEFAULT 8   CHECK (alto   BETWEEN 0.5 AND 1000),
    rotacion        REAL         NOT NULL DEFAULT 0
);
CREATE INDEX ix_elemento_plano_complejo ON elemento_plano (complejo_id);

CREATE TABLE deporte (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    nombre          VARCHAR(50)  NOT NULL UNIQUE,
    icono           VARCHAR(50)  NOT NULL,
    color           CHAR(7)      NOT NULL CHECK (color ~ '^#[0-9A-Fa-f]{6}$')
);

-- padre_id: canchas divisibles (una de futbol 11 contiene sus canchas de futbol 7 / 5)
-- pos_x, pos_y, ancho, alto: posicion en el plano, normalizada de 0 a 1
CREATE TABLE cancha (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    complejo_id     BIGINT       NOT NULL REFERENCES complejo(id) ON DELETE CASCADE,
    padre_id        BIGINT       REFERENCES cancha(id) ON DELETE SET NULL,
    nombre          VARCHAR(80)  NOT NULL,
    superficie      VARCHAR(30)  NOT NULL DEFAULT 'cesped_sintetico'
                    CHECK (superficie IN ('cesped_sintetico', 'cesped_natural', 'parquet',
                                          'cemento', 'arcilla', 'arena', 'goma')),
    techada         BOOLEAN      NOT NULL DEFAULT FALSE,
    iluminacion     BOOLEAN      NOT NULL DEFAULT TRUE,
    -- Posición en el plano en metros (plano libre, crece con lo que se dibuja)
    pos_x           REAL         NOT NULL DEFAULT 0   CHECK (pos_x  BETWEEN -5000 AND 5000),
    pos_y           REAL         NOT NULL DEFAULT 0   CHECK (pos_y  BETWEEN -5000 AND 5000),
    ancho           REAL         NOT NULL DEFAULT 20  CHECK (ancho  BETWEEN 0.5 AND 1000),
    alto            REAL         NOT NULL DEFAULT 20  CHECK (alto   BETWEEN 0.5 AND 1000),
    rotacion        REAL         NOT NULL DEFAULT 0,
    activa          BOOLEAN      NOT NULL DEFAULT TRUE,
    CHECK (padre_id IS NULL OR padre_id <> id)
);

-- N:M cancha <-> deporte: canchas polivalentes
CREATE TABLE cancha_deporte (
    cancha_id       BIGINT        NOT NULL REFERENCES cancha(id)  ON DELETE CASCADE,
    deporte_id      BIGINT        NOT NULL REFERENCES deporte(id) ON DELETE RESTRICT,
    precio_base     NUMERIC(10,2) NOT NULL CHECK (precio_base >= 0),
    PRIMARY KEY (cancha_id, deporte_id)
);

CREATE TABLE foto (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    complejo_id     BIGINT       NOT NULL REFERENCES complejo(id) ON DELETE CASCADE,
    cancha_id       BIGINT       REFERENCES cancha(id) ON DELETE CASCADE,
    url             TEXT         NOT NULL,
    orden           INT          NOT NULL DEFAULT 0
);

-- =====================================================================
-- 3) HORARIOS Y PRECIOS
-- =====================================================================

-- dia_semana: 0 = domingo ... 6 = sabado
CREATE TABLE horario_atencion (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    cancha_id       BIGINT       NOT NULL REFERENCES cancha(id) ON DELETE CASCADE,
    dia_semana      SMALLINT     NOT NULL CHECK (dia_semana BETWEEN 0 AND 6),
    hora_apertura   TIME         NOT NULL,
    hora_cierre     TIME         NOT NULL,
    UNIQUE (cancha_id, dia_semana)
);

CREATE TABLE tarifa (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    cancha_id       BIGINT        NOT NULL REFERENCES cancha(id)  ON DELETE CASCADE,
    deporte_id      BIGINT        NOT NULL REFERENCES deporte(id),
    dia_semana      SMALLINT      NOT NULL CHECK (dia_semana BETWEEN 0 AND 6),
    hora_inicio     TIME          NOT NULL,
    hora_fin        TIME          NOT NULL,
    precio_hora     NUMERIC(10,2) NOT NULL CHECK (precio_hora >= 0),
    aplica_feriado  BOOLEAN       NOT NULL DEFAULT FALSE,
    CHECK (hora_inicio < hora_fin)
);

CREATE TABLE feriado (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    fecha           DATE         NOT NULL UNIQUE,
    descripcion     VARCHAR(100) NOT NULL
);

-- =====================================================================
-- 4) RESERVAS Y PAGOS
-- =====================================================================

CREATE TABLE serie_reserva (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    usuario_id      BIGINT       NOT NULL REFERENCES usuario(id),
    cancha_id       BIGINT       NOT NULL REFERENCES cancha(id),
    deporte_id      BIGINT       NOT NULL REFERENCES deporte(id),
    dia_semana      SMALLINT     NOT NULL CHECK (dia_semana BETWEEN 0 AND 6),
    hora_inicio     TIME         NOT NULL,
    hora_fin        TIME         NOT NULL,
    fecha_desde     DATE         NOT NULL,
    fecha_hasta     DATE         NOT NULL,
    estado          VARCHAR(20)  NOT NULL DEFAULT 'activa'
                    CHECK (estado IN ('activa', 'cancelada', 'finalizada')),
    CHECK (fecha_desde <= fecha_hasta)
);

CREATE TABLE reserva (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    codigo          VARCHAR(12)   NOT NULL UNIQUE,          -- va en el QR del ticket
    usuario_id      BIGINT        NOT NULL REFERENCES usuario(id),
    cancha_id       BIGINT        NOT NULL REFERENCES cancha(id),
    deporte_id      BIGINT        NOT NULL REFERENCES deporte(id),
    serie_id        BIGINT        REFERENCES serie_reserva(id) ON DELETE SET NULL,
    inicio          TIMESTAMPTZ   NOT NULL,
    fin             TIMESTAMPTZ   NOT NULL,
    total           NUMERIC(10,2) NOT NULL CHECK (total >= 0),
    adelanto        NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (adelanto >= 0 AND adelanto <= total),
    estado          VARCHAR(20)   NOT NULL DEFAULT 'Pendiente'
                    CHECK (estado IN ('Pendiente', 'Confirmada', 'Completada',
                                      'Cancelada', 'NoAsistio', 'Expirada')),
    expira_en       TIMESTAMPTZ,                             -- fin de la retencion de 10 min
    origen          VARCHAR(10)   NOT NULL DEFAULT 'app' CHECK (origen IN ('app', 'manual')),
    nombre_cliente  VARCHAR(100),                            -- reservas manuales de clientes sin cuenta
    checkin_en      TIMESTAMPTZ,
    creado_en       TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CHECK (inicio < fin)
);

CREATE TABLE bloqueo (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    cancha_id       BIGINT       NOT NULL REFERENCES cancha(id) ON DELETE CASCADE,
    inicio          TIMESTAMPTZ  NOT NULL,
    fin             TIMESTAMPTZ  NOT NULL,
    motivo          VARCHAR(150) NOT NULL,
    creado_por      BIGINT       NOT NULL REFERENCES usuario(id),
    CHECK (inicio < fin)
);

-- Una fila por cada cancha que queda ocupada (la elegida + sus padres + sus hijas).
-- El EXCLUDE impide que dos ocupaciones de la misma cancha se solapen en el tiempo.
CREATE TABLE ocupacion (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    cancha_id       BIGINT       NOT NULL REFERENCES cancha(id) ON DELETE CASCADE,
    reserva_id      BIGINT       REFERENCES reserva(id) ON DELETE CASCADE,
    bloqueo_id      BIGINT       REFERENCES bloqueo(id) ON DELETE CASCADE,
    rango           TSTZRANGE    NOT NULL,
    CHECK ((reserva_id IS NULL) <> (bloqueo_id IS NULL)),   -- exactamente uno de los dos
    CONSTRAINT no_solapar_cancha EXCLUDE USING gist (cancha_id WITH =, rango WITH &&)
);

CREATE TABLE pago (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    reserva_id      BIGINT        NOT NULL REFERENCES reserva(id) ON DELETE CASCADE,
    tipo            VARCHAR(12)   NOT NULL CHECK (tipo IN ('adelanto', 'saldo', 'reembolso')),
    metodo          VARCHAR(12)   NOT NULL CHECK (metodo IN ('qr', 'efectivo')),
    monto           NUMERIC(10,2) NOT NULL CHECK (monto > 0),
    comprobante_url TEXT,
    estado          VARCHAR(12)   NOT NULL DEFAULT 'pendiente'
                    CHECK (estado IN ('pendiente', 'aprobado', 'rechazado')),
    revisado_por    BIGINT        REFERENCES usuario(id),
    fecha           TIMESTAMPTZ   NOT NULL DEFAULT now()
);

CREATE TABLE resena (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    reserva_id      BIGINT       NOT NULL UNIQUE REFERENCES reserva(id) ON DELETE CASCADE,
    usuario_id      BIGINT       NOT NULL REFERENCES usuario(id),
    complejo_id     BIGINT       NOT NULL REFERENCES complejo(id) ON DELETE CASCADE,
    puntuacion      SMALLINT     NOT NULL CHECK (puntuacion BETWEEN 1 AND 5),
    comentario      TEXT,
    fecha           TIMESTAMPTZ  NOT NULL DEFAULT now()
);

-- =====================================================================
-- INDICES PARA LAS CONSULTAS MAS FRECUENTES
-- =====================================================================
CREATE INDEX ix_complejo_estado        ON complejo (estado);
CREATE INDEX ix_cancha_complejo        ON cancha (complejo_id);
CREATE INDEX ix_cancha_padre           ON cancha (padre_id);
CREATE INDEX ix_reserva_usuario        ON reserva (usuario_id);
CREATE INDEX ix_reserva_cancha_inicio  ON reserva (cancha_id, inicio);
CREATE INDEX ix_reserva_pendientes     ON reserva (expira_en) WHERE estado = 'Pendiente';
CREATE INDEX ix_pago_reserva           ON pago (reserva_id);
CREATE INDEX ix_notificacion_usuario   ON notificacion (usuario_id, leida);
CREATE INDEX ix_resena_complejo        ON resena (complejo_id, fecha DESC);

-- =====================================================================
-- 5) COBRO DE LA PLATAFORMA
--    CanchaYa no toca el dinero de las reservas: cada reserva confirmada por la
--    app genera una comisión (deuda del complejo). Periódicamente se agrupan en
--    una liquidación que el complejo paga al QR de CanchaYa.
-- =====================================================================

-- Parámetros generales del sistema (clave/valor)
CREATE TABLE parametro (
    clave           VARCHAR(50)  PRIMARY KEY,
    valor           TEXT,
    descripcion     VARCHAR(200)
);

-- Corte de cuenta de un complejo: suma de comisiones de un periodo
CREATE TABLE liquidacion (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    complejo_id     BIGINT        NOT NULL REFERENCES complejo(id) ON DELETE CASCADE,
    desde           DATE          NOT NULL,
    hasta           DATE          NOT NULL,
    reservas        INT           NOT NULL CHECK (reservas >= 0),
    total           NUMERIC(10,2) NOT NULL CHECK (total >= 0),
    estado          VARCHAR(15)   NOT NULL DEFAULT 'pendiente'
                    CHECK (estado IN ('pendiente', 'en_revision', 'pagada')),
    vence_en        DATE          NOT NULL,
    comprobante_url TEXT,
    pagada_en       TIMESTAMPTZ,
    creada_en       TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CHECK (desde <= hasta)
);
CREATE INDEX ix_liquidacion_complejo ON liquidacion (complejo_id, estado);

-- Una comisión por cada reserva hecha en la app cuyo adelanto se aprobó
CREATE TABLE comision (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    complejo_id     BIGINT        NOT NULL REFERENCES complejo(id) ON DELETE CASCADE,
    reserva_id      BIGINT        NOT NULL UNIQUE REFERENCES reserva(id) ON DELETE CASCADE,
    base            NUMERIC(10,2) NOT NULL CHECK (base >= 0),       -- total de la reserva
    porcentaje      NUMERIC(5,2)  NOT NULL CHECK (porcentaje BETWEEN 0 AND 30),
    monto           NUMERIC(10,2) NOT NULL CHECK (monto >= 0),
    estado          VARCHAR(15)   NOT NULL DEFAULT 'pendiente'
                    CHECK (estado IN ('pendiente', 'liquidada', 'anulada')),
    liquidacion_id  BIGINT        REFERENCES liquidacion(id) ON DELETE SET NULL,
    creada_en       TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CHECK ((estado = 'liquidada') = (liquidacion_id IS NOT NULL))
);
CREATE INDEX ix_comision_complejo ON comision (complejo_id, estado);


-- =====================================================================
-- 6) TORNEOS
--    Los organiza el complejo, o un usuario lo propone y el complejo lo acepta.
--    Inscripción abierta por equipos: el capitán crea el equipo y comparte un
--    código de 6 letras para que se sumen los demás. Si se llena el cupo, los
--    equipos nuevos quedan en lista de espera.
--    Formatos: eliminación directa, liga (todos contra todos) y grupos + llave.
-- =====================================================================
CREATE TABLE torneo (
    id                    BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    complejo_id           BIGINT        NOT NULL REFERENCES complejo(id) ON DELETE CASCADE,
    organizador_id        BIGINT        NOT NULL REFERENCES usuario(id),
    deporte_id            BIGINT        NOT NULL REFERENCES deporte(id),
    nombre                VARCHAR(80)   NOT NULL,
    descripcion           TEXT,
    formato               VARCHAR(12)   NOT NULL CHECK (formato IN ('eliminacion', 'liga', 'grupos')),
    estado                VARCHAR(14)   NOT NULL DEFAULT 'solicitado'
                          CHECK (estado IN ('solicitado', 'rechazado', 'inscripciones', 'en_curso', 'finalizado', 'cancelado')),
    publico               BOOLEAN       NOT NULL DEFAULT TRUE,          -- privado: no sale en la lista, se entra con el enlace
    cupo_equipos          INT           NOT NULL CHECK (cupo_equipos BETWEEN 3 AND 32),
    min_equipos           INT           NOT NULL DEFAULT 4 CHECK (min_equipos >= 2),
    jugadores_min         INT           NOT NULL DEFAULT 5 CHECK (jugadores_min >= 1),
    jugadores_max         INT           NOT NULL DEFAULT 10,
    precio_inscripcion    NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (precio_inscripcion >= 0),   -- por equipo, se paga al complejo
    -- Desglose de la inscripción: lo que no va al premio ni al organizador es del complejo (canchas; incluye la comisión de CanchaYa)
    fondo_premio          NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (fondo_premio >= 0),          -- por equipo
    ganancia_organizador  NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (ganancia_organizador >= 0),  -- por equipo, máx. 20 %
    organizador_pagado_en   TIMESTAMPTZ,      -- el complejo le pagó al organizador
    organizador_recibido_en TIMESTAMPTZ,      -- el organizador confirmó que lo recibió
    premio                VARCHAR(160),
    -- Horario que se aparta en el complejo: qué días (bits: 1=dom, 2=lun … 64=sáb; 0 = todos), de qué hora a qué hora y cuántas canchas
    dias_semana           INT           NOT NULL DEFAULT 0 CHECK (dias_semana BETWEEN 0 AND 127),
    hora_inicio           TIME,
    hora_fin              TIME,
    canchas_necesarias    INT           NOT NULL DEFAULT 1 CHECK (canchas_necesarias BETWEEN 1 AND 6),
    fecha_inicio          DATE          NOT NULL,
    fecha_fin             DATE          NOT NULL,
    cierre_inscripciones  TIMESTAMPTZ   NOT NULL,
    motivo_rechazo        VARCHAR(200),
    campeon_id            BIGINT,
    creado_en             TIMESTAMPTZ   NOT NULL DEFAULT now(),
    CHECK (jugadores_max >= jugadores_min),
    CHECK (min_equipos <= cupo_equipos),
    CHECK (fecha_fin >= fecha_inicio)
);
CREATE INDEX ix_torneo_estado ON torneo (estado, fecha_inicio);
CREATE INDEX ix_torneo_complejo ON torneo (complejo_id);

CREATE TABLE equipo (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    torneo_id       BIGINT       NOT NULL REFERENCES torneo(id) ON DELETE CASCADE,
    nombre          VARCHAR(40)  NOT NULL,
    capitan_id      BIGINT       NOT NULL REFERENCES usuario(id),
    codigo          CHAR(6)      NOT NULL UNIQUE,                        -- para invitar a los compañeros
    color           VARCHAR(7)   NOT NULL DEFAULT '#15803D',
    estado          VARCHAR(10)  NOT NULL DEFAULT 'inscrito' CHECK (estado IN ('inscrito', 'espera', 'retirado')),
    grupo           CHAR(1),
    -- Pago de la inscripción (NULL si el torneo es gratis o el equipo está en espera)
    pago_estado     VARCHAR(12)  CHECK (pago_estado IN ('pendiente', 'revision', 'pagado', 'reembolso', 'reembolsado')),
    pago_vence      TIMESTAMPTZ,        -- si no paga hasta aquí, pierde el cupo
    comprobante_url TEXT,
    motivo_pago     VARCHAR(200),       -- por qué se rechazó el comprobante
    pagado_en       TIMESTAMPTZ,
    creado_en       TIMESTAMPTZ  NOT NULL DEFAULT now(),
    UNIQUE (torneo_id, nombre)
);
ALTER TABLE torneo ADD CONSTRAINT fk_torneo_campeon FOREIGN KEY (campeon_id) REFERENCES equipo(id) ON DELETE SET NULL;
-- Los bloqueos que aparta un torneo (su horario y los partidos fuera de él) se liberan juntos si se cancela
ALTER TABLE bloqueo ADD COLUMN torneo_id BIGINT REFERENCES torneo(id) ON DELETE CASCADE;
CREATE INDEX ix_bloqueo_torneo ON bloqueo (torneo_id) WHERE torneo_id IS NOT NULL;

CREATE TABLE equipo_miembro (
    equipo_id       BIGINT       NOT NULL REFERENCES equipo(id) ON DELETE CASCADE,
    usuario_id      BIGINT       NOT NULL REFERENCES usuario(id) ON DELETE CASCADE,
    torneo_id       BIGINT       NOT NULL REFERENCES torneo(id) ON DELETE CASCADE,
    es_capitan      BOOLEAN      NOT NULL DEFAULT FALSE,
    unido_en        TIMESTAMPTZ  NOT NULL DEFAULT now(),
    PRIMARY KEY (equipo_id, usuario_id),
    UNIQUE (torneo_id, usuario_id)                                       -- un jugador, un equipo por torneo
);

CREATE TABLE partido (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    torneo_id       BIGINT       NOT NULL REFERENCES torneo(id) ON DELETE CASCADE,
    fase            VARCHAR(12)  NOT NULL CHECK (fase IN ('liga', 'grupo', 'eliminatoria')),
    grupo           CHAR(1),
    ronda           INT          NOT NULL CHECK (ronda >= 1),
    orden           INT          NOT NULL CHECK (orden >= 1),
    local_id        BIGINT       REFERENCES equipo(id) ON DELETE SET NULL,
    visita_id       BIGINT       REFERENCES equipo(id) ON DELETE SET NULL,
    goles_local     INT          CHECK (goles_local >= 0),
    goles_visita    INT          CHECK (goles_visita >= 0),
    penales_local   INT          CHECK (penales_local >= 0),
    penales_visita  INT          CHECK (penales_visita >= 0),
    ganador_id      BIGINT       REFERENCES equipo(id) ON DELETE SET NULL,
    estado          VARCHAR(10)  NOT NULL DEFAULT 'pendiente' CHECK (estado IN ('pendiente', 'jugado', 'walkover')),
    cancha_id       BIGINT       REFERENCES cancha(id) ON DELETE SET NULL,
    inicio          TIMESTAMPTZ,
    fin             TIMESTAMPTZ,
    bloqueo_id      BIGINT       REFERENCES bloqueo(id) ON DELETE SET NULL,  -- la cancha queda reservada para el partido
    siguiente_id    BIGINT       REFERENCES partido(id) ON DELETE SET NULL,  -- en la llave: a qué partido pasa el ganador
    siguiente_lado  VARCHAR(6)   CHECK (siguiente_lado IN ('local', 'visita'))
);
CREATE INDEX ix_partido_torneo ON partido (torneo_id, fase, ronda, orden);

-- Invitación directa: un jugador del equipo invita a otro usuario; al aceptarla entra al equipo
CREATE TABLE invitacion_equipo (
    id              BIGINT GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    equipo_id       BIGINT       NOT NULL REFERENCES equipo(id) ON DELETE CASCADE,
    torneo_id       BIGINT       NOT NULL REFERENCES torneo(id) ON DELETE CASCADE,
    usuario_id      BIGINT       NOT NULL REFERENCES usuario(id) ON DELETE CASCADE,   -- invitado
    invitado_por    BIGINT       NOT NULL REFERENCES usuario(id) ON DELETE CASCADE,
    estado          VARCHAR(10)  NOT NULL DEFAULT 'pendiente' CHECK (estado IN ('pendiente', 'aceptada', 'rechazada')),
    creado_en       TIMESTAMPTZ  NOT NULL DEFAULT now(),
    UNIQUE (equipo_id, usuario_id)
);
CREATE INDEX ix_invitacion_usuario ON invitacion_equipo (usuario_id, estado);
