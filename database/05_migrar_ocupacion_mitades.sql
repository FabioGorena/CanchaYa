-- Migración: las ocupaciones se guardan solo en la cancha reservada y en sus partes (sin borrar datos).
-- Antes, reservar una mitad (F7 Norte) también escribía una ocupación en la cancha grande (F11), y como
-- la otra mitad (F7 Sur) hacía lo mismo, las dos mitades no se podían reservar a la vez.
-- Se borran las ocupaciones que quedaron escritas en una cancha "madre" de la reservada o bloqueada.
WITH RECURSIVE ancestros AS (
    SELECT c.id AS cancha_id, c.padre_id AS ancestro_id FROM cancha c WHERE c.padre_id IS NOT NULL
    UNION
    SELECT a.cancha_id, p.padre_id FROM ancestros a JOIN cancha p ON p.id = a.ancestro_id WHERE p.padre_id IS NOT NULL
)
DELETE FROM ocupacion o
USING (
    SELECT o2.id
    FROM ocupacion o2
    LEFT JOIN reserva r ON r.id = o2.reserva_id
    LEFT JOIN bloqueo b ON b.id = o2.bloqueo_id
    JOIN ancestros a ON a.cancha_id = COALESCE(r.cancha_id, b.cancha_id) AND a.ancestro_id = o2.cancha_id
) x
WHERE o.id = x.id;
SELECT 'MIGRACION_OK';
