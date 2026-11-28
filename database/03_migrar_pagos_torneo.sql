-- Migración: pagos de inscripción de torneos (sin borrar los datos que ya hay)
ALTER TABLE torneo ADD COLUMN IF NOT EXISTS fondo_premio NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (fondo_premio >= 0);
ALTER TABLE torneo ADD COLUMN IF NOT EXISTS ganancia_organizador NUMERIC(10,2) NOT NULL DEFAULT 0 CHECK (ganancia_organizador >= 0);
ALTER TABLE torneo ADD COLUMN IF NOT EXISTS organizador_pagado_en TIMESTAMPTZ;
ALTER TABLE torneo ADD COLUMN IF NOT EXISTS organizador_recibido_en TIMESTAMPTZ;
ALTER TABLE equipo ADD COLUMN IF NOT EXISTS pago_estado VARCHAR(12) CHECK (pago_estado IN ('pendiente', 'revision', 'pagado', 'reembolso', 'reembolsado'));
ALTER TABLE equipo ADD COLUMN IF NOT EXISTS pago_vence TIMESTAMPTZ;
ALTER TABLE equipo ADD COLUMN IF NOT EXISTS comprobante_url TEXT;
ALTER TABLE equipo ADD COLUMN IF NOT EXISTS motivo_pago VARCHAR(200);
ALTER TABLE equipo ADD COLUMN IF NOT EXISTS pagado_en TIMESTAMPTZ;

UPDATE complejo SET qr_pago_url = '/subidas/qr-demo.png' WHERE qr_pago_url IS NULL;
UPDATE torneo SET fondo_premio = 250 WHERE nombre = 'Copa Verano Fútbol 7';
UPDATE torneo SET fondo_premio = 100 WHERE nombre = 'Liga Nocturna de Básquet';
UPDATE torneo SET fondo_premio = 30, ganancia_organizador = 20, premio = 'Medallas y lo que se junte para el campeón' WHERE nombre = 'Relámpago de Futsal entre amigos';

-- Equipos de prueba: pagados (salvo uno en revisión y otro sin pagar)
UPDATE equipo SET pago_estado = 'pagado', pagado_en = now() - interval '1 day'
WHERE codigo IN ('TIGR7A','RCOCH7','GALA7K','FENX7P','CONDB1','HALCB2','PUMAB3','TITAB4','LLAMB5') AND estado = 'inscrito';
UPDATE equipo SET pago_estado = 'revision', comprobante_url = '/subidas/comprobante-demo.png' WHERE codigo = 'ATLT7X' AND estado = 'inscrito';
UPDATE equipo SET pago_estado = 'pendiente', pago_vence = now() + interval '20 hours' WHERE codigo = 'DQUI7Z' AND estado = 'inscrito';
-- Los equipos creados a mano (como Búfalos) quedan con el pago pendiente: 24 h para pagar
UPDATE equipo e SET pago_estado = 'pendiente', pago_vence = LEAST(now() + interval '24 hours', t.cierre_inscripciones)
FROM torneo t WHERE e.torneo_id = t.id AND t.precio_inscripcion > 0 AND t.estado = 'inscripciones'
  AND e.estado = 'inscrito' AND e.pago_estado IS NULL;
SELECT 'MIGRACION_OK';
