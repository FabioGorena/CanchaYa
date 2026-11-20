-- =====================================================================
--  CanchaYa - Datos de prueba
--  Ejecutar despues de 01_esquema.sql
--  Contrasena de TODOS los usuarios de prueba: CanchaYa123
-- =====================================================================

-- ---------- Usuarios ----------
INSERT INTO usuario (nombre, email, telefono, password_hash, rol) VALUES
 ('Super Admin',       'superadmin@canchaya.bo', '70000000', '$2b$11$92jvX2FpMjcxWyFDW0S.XeDpfreQMHiJJ1XLTUuZHsSq8Hd7iGN4i', 'superadmin'),
 ('Dueno Complejo',    'admin@canchaya.bo',      '70000001', '$2b$11$92jvX2FpMjcxWyFDW0S.XeDpfreQMHiJJ1XLTUuZHsSq8Hd7iGN4i', 'admin'),
 ('Recepcionista',     'empleado@canchaya.bo',   '70000002', '$2b$11$92jvX2FpMjcxWyFDW0S.XeDpfreQMHiJJ1XLTUuZHsSq8Hd7iGN4i', 'empleado'),
 ('Cliente de Prueba', 'cliente@canchaya.bo',    '70000003', '$2b$11$92jvX2FpMjcxWyFDW0S.XeDpfreQMHiJJ1XLTUuZHsSq8Hd7iGN4i', 'cliente');

-- ---------- Deportes ----------
INSERT INTO deporte (nombre, icono, color) VALUES
 ('Futbol 5',   'sports_soccer',     '#2E7D32'),
 ('Futbol 7',   'sports_soccer',     '#388E3C'),
 ('Futbol 11',  'sports_soccer',     '#1B5E20'),
 ('Futsal',     'sports_soccer',     '#43A047'),
 ('Basquet',    'sports_basketball', '#EF6C00'),
 ('Voley',      'sports_volleyball', '#F9A825'),
 ('Tenis',      'sports_tennis',     '#C0CA33'),
 ('Raquetbol',  'sports_tennis',     '#6D4C41');

-- ---------- Complejo de ejemplo (ya aprobado) ----------
INSERT INTO complejo (propietario_id, nombre, descripcion, direccion, latitud, longitud, telefono, estado,
                      horas_limite_cancelacion, porcentaje_adelanto)
SELECT id, 'Complejo Deportivo Demo', 'Complejo de prueba con canchas divisibles y polivalentes',
       'Av. Ejemplo #123', -17.393500, -66.157000, '44000000', 'aprobado', 2, 30
FROM usuario WHERE email = 'admin@canchaya.bo';

-- Un segundo complejo pendiente de aprobacion
INSERT INTO complejo (propietario_id, nombre, direccion, latitud, longitud, estado)
SELECT id, 'Complejo Nuevo (pendiente)', 'Calle Prueba #45', -17.380000, -66.150000, 'pendiente'
FROM usuario WHERE email = 'admin@canchaya.bo';

INSERT INTO empleado_complejo (usuario_id, complejo_id, permiso)
SELECT u.id, c.id, 'recepcion'
FROM usuario u, complejo c
WHERE u.email = 'empleado@canchaya.bo' AND c.nombre = 'Complejo Deportivo Demo';

INSERT INTO plano_complejo (complejo_id, ancho, alto)
SELECT id, 1000, 600 FROM complejo WHERE nombre = 'Complejo Deportivo Demo';

-- ---------- Canchas ----------
-- Cancha grande de futbol 11 (padre) dividida en dos de futbol 7 (hijas)
INSERT INTO cancha (complejo_id, nombre, superficie, pos_x, pos_y, ancho, alto)
SELECT id, 'Cancha Grande F11', 'cesped_sintetico', 4, 3, 52, 43
FROM complejo WHERE nombre = 'Complejo Deportivo Demo';

INSERT INTO cancha (complejo_id, padre_id, nombre, superficie, pos_x, pos_y, ancho, alto)
SELECT c.complejo_id, c.id, v.nombre, 'cesped_sintetico', 4, v.y, 52, 21.5
FROM cancha c,
     (VALUES ('F7 - Mitad Norte', 3::real), ('F7 - Mitad Sur', 24.5::real)) AS v(nombre, y)
WHERE c.nombre = 'Cancha Grande F11';

-- Cancha techada polivalente (futsal, basquet y voley)
INSERT INTO cancha (complejo_id, nombre, superficie, techada, pos_x, pos_y, ancho, alto)
SELECT id, 'Coliseo Techado', 'parquet', TRUE, 60, 3, 24, 24
FROM complejo WHERE nombre = 'Complejo Deportivo Demo';

-- Cancha de tenis
INSERT INTO cancha (complejo_id, nombre, superficie, pos_x, pos_y, ancho, alto)
SELECT id, 'Tenis 1', 'arcilla', 60, 29.4, 24, 16.8
FROM complejo WHERE nombre = 'Complejo Deportivo Demo';

-- ---------- Otros complejos aprobados (para probar filtros del mapa) ----------
INSERT INTO usuario (nombre, email, telefono, password_hash, rol) VALUES
 ('Otro Dueno', 'dueno2@canchaya.bo', '70000020', '$2b$11$92jvX2FpMjcxWyFDW0S.XeDpfreQMHiJJ1XLTUuZHsSq8Hd7iGN4i', 'admin');

INSERT INTO complejo (propietario_id, nombre, descripcion, direccion, latitud, longitud, telefono, estado)
SELECT u.id, v.nombre, v.descr, v.dir, v.lat, v.lng, v.tel, 'aprobado'
FROM usuario u,
     (VALUES ('Arena Sur Fútbol 5', 'Dos canchas de fútbol 5 con césped nuevo', 'Av. Petrolera km 2', -17.4105, -66.1490, '44000011'),
             ('Polideportivo Tunari', 'Básquet y vóley techado, ideal para torneos', 'Av. Melchor Pérez #890', -17.3660, -66.1720, '44000012'),
             ('Raqueta Club', 'Tenis y raquetbol con iluminación', 'Calle Lanza #210', -17.3850, -66.1440, '44000013'))
     AS v(nombre, descr, dir, lat, lng, tel)
WHERE u.email = 'dueno2@canchaya.bo';

INSERT INTO cancha (complejo_id, nombre, superficie, techada, pos_x, pos_y, ancho, alto)
SELECT c.id, v.cancha, v.sup, v.techo, v.x, v.y, v.w, v.h
FROM complejo c
JOIN (VALUES ('Arena Sur Fútbol 5',   'Arena F5 - A',        'cesped_sintetico', FALSE, 2::real,  2::real, 40::real, 22::real),
             ('Arena Sur Fútbol 5',   'Arena F5 - B',        'cesped_sintetico', FALSE, 2::real, 27::real, 40::real, 22::real),
             ('Polideportivo Tunari', 'Tunari Coliseo',      'parquet',          TRUE,  2::real,  2::real, 32::real, 20::real),
             ('Raqueta Club',         'Raqueta Tenis Central','arcilla',         FALSE, 2::real,  2::real, 24::real, 12::real),
             ('Raqueta Club',         'Raqueta Raquetbol 1', 'cemento',          TRUE, 28::real,  2::real, 10::real, 6::real))
     AS v(complejo, cancha, sup, techo, x, y, w, h) ON v.complejo = c.nombre;

-- ---------- Deportes por cancha (precio base por hora, Bs) ----------
INSERT INTO cancha_deporte (cancha_id, deporte_id, precio_base)
SELECT c.id, d.id, v.precio
FROM (VALUES
        ('Cancha Grande F11', 'Futbol 11', 300.00),
        ('F7 - Mitad Norte',  'Futbol 7',  150.00),
        ('F7 - Mitad Sur',    'Futbol 7',  150.00),
        ('Coliseo Techado',   'Futsal',    120.00),
        ('Coliseo Techado',   'Basquet',   100.00),
        ('Coliseo Techado',   'Voley',      90.00),
        ('Tenis 1',           'Tenis',      80.00),
        ('Arena F5 - A',      'Futbol 5',  110.00),
        ('Arena F5 - B',      'Futbol 5',  110.00),
        ('Tunari Coliseo',    'Basquet',    90.00),
        ('Tunari Coliseo',    'Voley',      80.00),
        ('Raqueta Tenis Central', 'Tenis',  60.00),
        ('Raqueta Raquetbol 1', 'Raquetbol', 50.00)
     ) AS v(cancha, deporte, precio)
JOIN cancha  c ON c.nombre = v.cancha
JOIN deporte d ON d.nombre = v.deporte;

-- ---------- Horario de atencion: todos los dias de 08:00 a 23:00 ----------
INSERT INTO horario_atencion (cancha_id, dia_semana, hora_apertura, hora_cierre)
SELECT c.id, d, '08:00', '23:00'
FROM cancha c CROSS JOIN generate_series(0, 6) AS d;

-- ---------- Tarifas nocturnas (18:00 a 23:00 cuesta mas) ----------
INSERT INTO tarifa (cancha_id, deporte_id, dia_semana, hora_inicio, hora_fin, precio_hora)
SELECT cd.cancha_id, cd.deporte_id, d, '18:00', '23:00', round(cd.precio_base * 1.25, 2)
FROM cancha_deporte cd CROSS JOIN generate_series(0, 6) AS d;

-- ---------- Feriados nacionales de Bolivia 2026 ----------
INSERT INTO feriado (fecha, descripcion) VALUES
 ('2026-01-01', 'Ano Nuevo'),
 ('2026-01-22', 'Dia del Estado Plurinacional'),
 ('2026-02-16', 'Carnaval'),
 ('2026-02-17', 'Carnaval'),
 ('2026-04-03', 'Viernes Santo'),
 ('2026-05-01', 'Dia del Trabajo'),
 ('2026-06-04', 'Corpus Christi'),
 ('2026-06-21', 'Ano Nuevo Andino Amazonico'),
 ('2026-08-06', 'Dia de la Independencia'),
 ('2026-11-02', 'Dia de Todos los Difuntos'),
 ('2026-12-25', 'Navidad');

-- ---------- Elementos del plano (no reservables) ----------
INSERT INTO elemento_plano (complejo_id, tipo, etiqueta, pos_x, pos_y, ancho, alto)
SELECT c.id, v.tipo, v.etiqueta, v.x, v.y, v.w, v.h
FROM complejo c,
     (VALUES ('graderia',  'Graderías',  4::real,  50.4::real, 30::real, 6.6::real),
             ('entrada',   'Entrada',    38::real, 50.4::real, 18::real, 6.6::real),
             ('banos',     'Baños',      60::real, 50.4::real, 10::real, 6.6::real),
             ('cafeteria', 'Cafetería',  72::real, 50.4::real, 12::real, 6.6::real),
             ('parqueo',   'Parqueo',    87::real, 3::real,    10::real, 54::real)) AS v(tipo, etiqueta, x, y, w, h)
WHERE c.nombre = 'Complejo Deportivo Demo';

-- ---------- Cobro de la plataforma ----------
INSERT INTO parametro (clave, valor, descripcion) VALUES
    ('comision_defecto', '5',  'Porcentaje de comisión para complejos nuevos'),
    ('dias_para_pagar',  '7',  'Días que tiene un complejo para pagar una liquidación'),
    ('qr_plataforma',    NULL, 'Imagen del QR donde los complejos pagan a CanchaYa');

-- ---------- Historial de los últimos 30 días (para que los reportes tengan datos) ----------
INSERT INTO usuario (nombre, email, telefono, password_hash, rol) VALUES
 ('Mario Rojas',     'mario@canchaya.bo',   '70000010', '$2b$11$92jvX2FpMjcxWyFDW0S.XeDpfreQMHiJJ1XLTUuZHsSq8Hd7iGN4i', 'cliente'),
 ('Lucía Fernández', 'lucia@canchaya.bo',   '70000011', '$2b$11$92jvX2FpMjcxWyFDW0S.XeDpfreQMHiJJ1XLTUuZHsSq8Hd7iGN4i', 'cliente'),
 ('Diego Quiroga',   'diego@canchaya.bo',   '70000012', '$2b$11$92jvX2FpMjcxWyFDW0S.XeDpfreQMHiJJ1XLTUuZHsSq8Hd7iGN4i', 'cliente'),
 ('Ana Vargas',      'ana@canchaya.bo',     '70000013', '$2b$11$92jvX2FpMjcxWyFDW0S.XeDpfreQMHiJJ1XLTUuZHsSq8Hd7iGN4i', 'cliente');

SELECT setseed(0.42);
INSERT INTO reserva (codigo, usuario_id, cancha_id, deporte_id, inicio, fin, total, adelanto, estado, origen, nombre_cliente, checkin_en, creado_en)
SELECT 'H' || lpad(row_number() OVER (ORDER BY x.dia, x.hora, x.cancha_id)::text, 7, '0'),
       CASE WHEN x.r_origen < 0.7 THEN (SELECT id FROM usuario WHERE email = (ARRAY['cliente@canchaya.bo','mario@canchaya.bo','mario@canchaya.bo','lucia@canchaya.bo','diego@canchaya.bo','ana@canchaya.bo'])[1 + floor(x.r_cliente * 6)::int])
            ELSE (SELECT id FROM usuario WHERE email = 'admin@canchaya.bo') END,
       x.cancha_id, x.deporte_id,
       (x.dia + make_interval(hours => x.hora)) AT TIME ZONE 'America/La_Paz',
       (x.dia + make_interval(hours => x.hora + 1)) AT TIME ZONE 'America/La_Paz',
       x.precio, round(x.precio * 0.3, 2),
       CASE WHEN x.r_estado < 0.90 THEN 'Completada' WHEN x.r_estado < 0.95 THEN 'NoAsistio' ELSE 'Cancelada' END,
       CASE WHEN x.r_origen < 0.7 THEN 'app' ELSE 'manual' END,
       CASE WHEN x.r_origen < 0.7 THEN NULL ELSE (ARRAY['Equipo Los Tigres','Club Wilstermann Sub-17','Oficina Tigo','Amigos del barrio','Familia Gutiérrez'])[1 + floor(x.r_cliente * 5)::int] END,
       CASE WHEN x.r_estado < 0.90 THEN (x.dia + make_interval(hours => x.hora, mins => -5)) AT TIME ZONE 'America/La_Paz' END,
       (x.dia - interval '1 day') AT TIME ZONE 'America/La_Paz'
FROM (
    SELECT d::date AS dia, h AS hora, s.cancha_id,
           CASE WHEN s.cancha_id = 4 THEN (ARRAY[4, 5, 6])[1 + h % 3] ELSE s.deporte_id END AS deporte_id,
           round((CASE WHEN s.cancha_id = 4 THEN (ARRAY[120, 100, 90])[1 + h % 3] ELSE s.base END) * (CASE WHEN h >= 18 THEN 1.25 ELSE 1 END), 2) AS precio,
           random() AS r_ocupa, random() AS r_estado, random() AS r_origen, random() AS r_cliente,
           -- Más gente de noche y los fines de semana, casi nadie a media mañana
           (CASE WHEN h >= 19 THEN 0.75 WHEN h >= 17 THEN 0.5 WHEN h >= 12 THEN 0.22 ELSE 0.08 END)
             + (CASE WHEN extract(isodow FROM d) >= 6 THEN 0.15 ELSE 0 END) AS prob
    FROM generate_series(current_date - 30, current_date - 1, interval '1 day') d
    CROSS JOIN generate_series(8, 22) h
    CROSS JOIN (VALUES (2, 2, 150), (3, 2, 150), (4, 4, 120), (5, 7, 80)) AS s(cancha_id, deporte_id, base)
) x
WHERE x.r_ocupa < x.prob;


-- ---------- Reseñas: solo de clientes que de verdad jugaron (llegaron y la reserva se completó) ----------
SELECT setseed(0.17);
INSERT INTO resena (reserva_id, usuario_id, complejo_id, puntuacion, comentario, fecha)
SELECT r.id, r.usuario_id, ca.complejo_id,
       (ARRAY[5,5,5,4,4,4,3,5,4,2])[1 + floor(random() * 10)::int],
       (ARRAY['El césped está impecable y la iluminación de noche es muy buena.',
              'Buena atención, el pago por QR fue rápido.',
              'Los vestuarios podrían estar más limpios, pero la cancha bien.',
              'Siempre jugamos aquí con el equipo, recomendado.',
              'Puntuales con la hora y buen ambiente.',
              NULL, NULL,
              'Un poco caro de noche, pero vale la pena.'])[1 + floor(random() * 8)::int],
       r.fin + interval '2 hours'
FROM reserva r
JOIN cancha ca ON ca.id = r.cancha_id
JOIN usuario u ON u.id = r.usuario_id AND u.rol = 'cliente'
WHERE r.codigo LIKE 'H%' AND r.estado = 'Completada' AND r.checkin_en IS NOT NULL AND r.origen = 'app'
  AND random() < 0.14;

-- ---------- Torneos ----------
-- Jugadores extra para armar equipos (misma contraseña de prueba: CanchaYa123)
INSERT INTO usuario (nombre, email, telefono, password_hash, rol)
SELECT v.nombre, v.email, v.tel, u.password_hash, 'cliente'
FROM usuario u,
     (VALUES ('Carlos Pérez', 'carlos@canchaya.bo', '70000101'), ('Sofía Mendoza', 'sofia@canchaya.bo', '70000102'),
             ('Jorge Vargas', 'jorge@canchaya.bo', '70000103'), ('Valeria Rojas', 'valeria@canchaya.bo', '70000104'),
             ('Luis Fernández', 'luis@canchaya.bo', '70000105'), ('Camila Ortiz', 'camila@canchaya.bo', '70000106'),
             ('Andrés Quispe', 'andres@canchaya.bo', '70000107'), ('Daniela Mamani', 'daniela@canchaya.bo', '70000108'),
             ('Rodrigo Flores', 'rodrigo@canchaya.bo', '70000109'), ('Paola Gutiérrez', 'paola@canchaya.bo', '70000110'),
             ('Bruno Salazar', 'bruno@canchaya.bo', '70000111'), ('Nicolás Arce', 'nicolas@canchaya.bo', '70000112'),
             ('Gabriela Soria', 'gabriela@canchaya.bo', '70000113'))
     AS v(nombre, email, tel)
WHERE u.email = 'cliente@canchaya.bo';

-- 1) Copa del complejo demo, con inscripciones abiertas (6 de 8 equipos)
INSERT INTO torneo (complejo_id, organizador_id, deporte_id, nombre, descripcion, formato, estado, cupo_equipos, min_equipos,
                    jugadores_min, jugadores_max, precio_inscripcion, fondo_premio, ganancia_organizador, premio, dias_semana, hora_inicio, hora_fin, canchas_necesarias, fecha_inicio, fecha_fin, cierre_inscripciones)
SELECT c.id, c.propietario_id, d.id, 'Copa Verano Fútbol 7',
       'Eliminación directa, partidos de 50 minutos. Árbitro y balón incluidos.',
       'eliminacion', 'inscripciones', 8, 4, 7, 12, 350, 250, 0, 'Bs 2.000 + trofeo y medallas', 65, '09:00', '14:00', 2,
       (now() AT TIME ZONE 'America/La_Paz')::date + 6, (now() AT TIME ZONE 'America/La_Paz')::date + 14,
       now() + interval '5 days'
FROM complejo c, deporte d WHERE c.nombre = 'Complejo Deportivo Demo' AND d.nombre = 'Futbol 7';

-- 2) Liga de básquet del Polideportivo Tunari (5 equipos, se arranca desde la app)
INSERT INTO torneo (complejo_id, organizador_id, deporte_id, nombre, descripcion, formato, estado, cupo_equipos, min_equipos,
                    jugadores_min, jugadores_max, precio_inscripcion, fondo_premio, ganancia_organizador, premio, dias_semana, hora_inicio, hora_fin, canchas_necesarias, fecha_inicio, fecha_fin, cierre_inscripciones)
SELECT c.id, c.propietario_id, d.id, 'Liga Nocturna de Básquet',
       'Todos contra todos, un partido por semana a las 20:00. Victoria 3 puntos, empate 1.',
       'liga', 'inscripciones', 6, 4, 5, 10, 200, 100, 0, 'Bs 1.200 al campeón', 16, '20:00', '22:00', 1,
       (now() AT TIME ZONE 'America/La_Paz')::date + 2, (now() AT TIME ZONE 'America/La_Paz')::date + 40,
       now() + interval '1 day'
FROM complejo c, deporte d WHERE c.nombre = 'Polideportivo Tunari' AND d.nombre = 'Basquet';

-- 3) Un cliente propone un torneo al complejo demo: queda esperando que lo acepten
INSERT INTO torneo (complejo_id, organizador_id, deporte_id, nombre, descripcion, formato, estado, cupo_equipos, min_equipos,
                    jugadores_min, jugadores_max, precio_inscripcion, fondo_premio, ganancia_organizador, premio, dias_semana, hora_inicio, hora_fin, canchas_necesarias, fecha_inicio, fecha_fin, cierre_inscripciones)
SELECT c.id, u.id, d.id, 'Relámpago de Futsal entre amigos',
       'Un sábado, grupos y llave final. Queremos el coliseo de 9:00 a 14:00.',
       'grupos', 'solicitado', 8, 6, 5, 8, 100, 30, 20, 'Medallas y lo que se junte para el campeón', 0, '09:00', '14:00', 1,
       (now() AT TIME ZONE 'America/La_Paz')::date + 9, (now() AT TIME ZONE 'America/La_Paz')::date + 9,
       now() + interval '7 days'
FROM complejo c, deporte d, usuario u
WHERE c.nombre = 'Complejo Deportivo Demo' AND d.nombre = 'Futsal' AND u.email = 'cliente@canchaya.bo';

-- Equipos: (torneo, nombre, capitán, código, color, compañeros)
INSERT INTO equipo (torneo_id, nombre, capitan_id, codigo, color)
SELECT t.id, v.nombre, u.id, v.codigo, v.color
FROM (VALUES ('Copa Verano Fútbol 7', 'Los Tigres del Valle', 'mario@canchaya.bo',   'TIGR7A', '#EA580C'),
             ('Copa Verano Fútbol 7', 'Real Cochala',         'carlos@canchaya.bo',  'RCOCH7', '#2563EB'),
             ('Copa Verano Fútbol 7', 'Atlético Tunari',      'jorge@canchaya.bo',   'ATLT7X', '#DC2626'),
             ('Copa Verano Fútbol 7', 'Deportivo Quillacollo','luis@canchaya.bo',    'DQUI7Z', '#7C3AED'),
             ('Copa Verano Fútbol 7', 'Los Galácticos',       'andres@canchaya.bo',  'GALA7K', '#0891B2'),
             ('Copa Verano Fútbol 7', 'Fénix FC',             'rodrigo@canchaya.bo', 'FENX7P', '#CA8A04'),
             ('Liga Nocturna de Básquet', 'Cóndores',         'diego@canchaya.bo',   'CONDB1', '#0F766E'),
             ('Liga Nocturna de Básquet', 'Halcones Rojos',   'sofia@canchaya.bo',   'HALCB2', '#DC2626'),
             ('Liga Nocturna de Básquet', 'Los Pumas',        'valeria@canchaya.bo', 'PUMAB3', '#EA580C'),
             ('Liga Nocturna de Básquet', 'Titanes',          'camila@canchaya.bo',  'TITAB4', '#4F46E5'),
             ('Liga Nocturna de Básquet', 'Llamas Bravas',    'daniela@canchaya.bo', 'LLAMB5', '#BE185D'))
     AS v(torneo, nombre, capitan, codigo, color)
JOIN torneo t ON t.nombre = v.torneo
JOIN usuario u ON u.email = v.capitan;

-- Capitanes como miembros
INSERT INTO equipo_miembro (equipo_id, usuario_id, torneo_id, es_capitan)
SELECT e.id, e.capitan_id, e.torneo_id, TRUE FROM equipo e;

-- Compañeros
INSERT INTO equipo_miembro (equipo_id, usuario_id, torneo_id)
SELECT e.id, u.id, e.torneo_id
FROM (VALUES ('TIGR7A', 'lucia@canchaya.bo'), ('TIGR7A', 'ana@canchaya.bo'), ('TIGR7A', 'sofia@canchaya.bo'),
             ('RCOCH7', 'valeria@canchaya.bo'), ('RCOCH7', 'paola@canchaya.bo'),
             ('ATLT7X', 'camila@canchaya.bo'), ('ATLT7X', 'daniela@canchaya.bo'),
             ('DQUI7Z', 'diego@canchaya.bo'),
             ('GALA7K', 'cliente@canchaya.bo'),
             ('CONDB1', 'carlos@canchaya.bo'), ('CONDB1', 'mario@canchaya.bo'),
             ('HALCB2', 'jorge@canchaya.bo'), ('PUMAB3', 'luis@canchaya.bo'),
             ('TITAB4', 'andres@canchaya.bo'), ('LLAMB5', 'rodrigo@canchaya.bo'), ('LLAMB5', 'paola@canchaya.bo'))
     AS v(codigo, email)
JOIN equipo e ON e.codigo = v.codigo
JOIN usuario u ON u.email = v.email;

-- Una invitación directa pendiente: Diego invita al cliente de prueba a Cóndores (liga de básquet)
INSERT INTO invitacion_equipo (equipo_id, torneo_id, usuario_id, invitado_por)
SELECT e.id, e.torneo_id, u.id, d.id
FROM equipo e, usuario u, usuario d
WHERE e.codigo = 'CONDB1' AND u.email = 'cliente@canchaya.bo' AND d.email = 'diego@canchaya.bo';
INSERT INTO notificacion (usuario_id, titulo, mensaje)
SELECT u.id, 'Te invitaron a un equipo', 'Diego Quiroga te invita a jugar con Cóndores en "Liga Nocturna de Básquet". Ábrelo en Torneos para aceptar.'
FROM usuario u WHERE u.email = 'cliente@canchaya.bo';

-- QR de cobro de prueba en todos los complejos (cada dueño sube el de su banco en Configuración)
UPDATE complejo SET qr_pago_url = '/subidas/qr-demo.png';

-- Pagos de inscripción de ejemplo: casi todos pagaron, uno mandó comprobante y otro todavía no paga
UPDATE equipo SET pago_estado = 'pagado', pagado_en = now() - interval '1 day'
WHERE torneo_id IN (SELECT id FROM torneo WHERE precio_inscripcion > 0 AND estado = 'inscripciones') AND estado = 'inscrito';
UPDATE equipo SET pago_estado = 'revision', pagado_en = NULL, comprobante_url = '/subidas/comprobante-demo.png' WHERE codigo = 'ATLT7X';
UPDATE equipo SET pago_estado = 'pendiente', pagado_en = NULL, pago_vence = now() + interval '20 hours' WHERE codigo = 'DQUI7Z';
