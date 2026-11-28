-- Migración: horario apartado de los torneos (sin borrar datos)
ALTER TABLE torneo ADD COLUMN IF NOT EXISTS dias_semana INT NOT NULL DEFAULT 0 CHECK (dias_semana BETWEEN 0 AND 127);
ALTER TABLE torneo ADD COLUMN IF NOT EXISTS hora_inicio TIME;
ALTER TABLE torneo ADD COLUMN IF NOT EXISTS hora_fin TIME;
ALTER TABLE torneo ADD COLUMN IF NOT EXISTS canchas_necesarias INT NOT NULL DEFAULT 1 CHECK (canchas_necesarias BETWEEN 1 AND 6);
ALTER TABLE bloqueo ADD COLUMN IF NOT EXISTS torneo_id BIGINT REFERENCES torneo(id) ON DELETE CASCADE;
CREATE INDEX IF NOT EXISTS ix_bloqueo_torneo ON bloqueo (torneo_id) WHERE torneo_id IS NOT NULL;

UPDATE torneo SET dias_semana = 65, hora_inicio = '09:00', hora_fin = '14:00', canchas_necesarias = 2 WHERE nombre = 'Copa Verano Fútbol 7' AND hora_inicio IS NULL;
UPDATE torneo SET dias_semana = 16, hora_inicio = '20:00', hora_fin = '22:00', canchas_necesarias = 1 WHERE nombre = 'Liga Nocturna de Básquet' AND hora_inicio IS NULL;
UPDATE torneo SET dias_semana = 0, hora_inicio = '09:00', hora_fin = '14:00', canchas_necesarias = 1 WHERE hora_inicio IS NULL;
SELECT 'MIGRACION_OK';
