-- DEMO: la base de datos impide reservas que se cruzan (no deja datos guardados)
BEGIN;
\echo '>> Reserva 1: Cancha Grande F11, 20:00 a 21:00 (ocupa la F11 y sus dos mitades F7)'
INSERT INTO reserva (codigo, usuario_id, cancha_id, deporte_id, inicio, fin, total)
SELECT 'DEMO1', u.id, c.id, d.id, '2026-12-05 20:00-04', '2026-12-05 21:00-04', 500
FROM usuario u, cancha c, deporte d
WHERE u.email = 'cliente@canchaya.bo' AND c.nombre = 'Cancha Grande F11' AND d.nombre = 'Futbol 11';
INSERT INTO ocupacion (cancha_id, reserva_id, rango)
SELECT c.id, r.id, tstzrange(r.inicio, r.fin)
FROM reserva r, cancha c
WHERE r.codigo = 'DEMO1' AND c.nombre IN ('Cancha Grande F11', 'F7 - Mitad Norte', 'F7 - Mitad Sur');
SELECT c.nombre AS cancha_ocupada, o.rango FROM ocupacion o JOIN cancha c ON c.id = o.cancha_id;
\echo '>> Reserva 2: F7 - Mitad Norte, 20:30 a 21:30 (se cruza) -> debe fallar'
INSERT INTO reserva (codigo, usuario_id, cancha_id, deporte_id, inicio, fin, total)
SELECT 'DEMO2', u.id, c.id, d.id, '2026-12-05 20:30-04', '2026-12-05 21:30-04', 250
FROM usuario u, cancha c, deporte d
WHERE u.email = 'cliente@canchaya.bo' AND c.nombre = 'F7 - Mitad Norte' AND d.nombre = 'Futbol 7';
INSERT INTO ocupacion (cancha_id, reserva_id, rango)
SELECT c.id, r.id, tstzrange(r.inicio, r.fin)
FROM reserva r, cancha c
WHERE r.codigo = 'DEMO2' AND c.nombre IN ('F7 - Mitad Norte', 'Cancha Grande F11');
ROLLBACK;
