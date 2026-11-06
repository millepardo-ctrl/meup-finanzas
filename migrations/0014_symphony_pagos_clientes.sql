-- 0014 — Envío de pagos de clientes (grupo Telegram PAGOS) al webhook de Symphony:
--   POST https://meup.co/webhook/pago-compra  {"compra_id","valor","fecha","metodo_pago"}
-- Estado del envío por comprobante (lo escribe WF-01, rama "pago → Symphony"):
--   ENVIANDO        reservado justo antes del POST (antidoble envío)
--   ENVIADO         Symphony respondió 2xx
--   ERROR           Symphony respondió distinto de 2xx o no respondió (se revisa a mano, no hay reintento automático)
--   PENDIENTE_DATOS faltó valor / fecha / ID de compra / cuenta de MeUp, o el OCR no tiene confianza ALTA
--   SIMULADO        modo prueba (config SYMPHONY_PAGOS_ACTIVO = false): todo corre pero NO se llama al webhook
--   DUPLICADO       ya se envió la misma compra + valor + fecha con otro comprobante
-- Cambio aditivo: columnas nuevas nulas, no toca datos existentes.

alter table comprobantes_wa
  add column if not exists symphony_estado text,
  add column if not exists symphony_enviado_at timestamptz,
  add column if not exists symphony_http integer,
  add column if not exists symphony_respuesta text,
  add column if not exists symphony_payload jsonb;

alter table comprobantes_wa drop constraint if exists chk_comprobantes_symphony_estado;
alter table comprobantes_wa add constraint chk_comprobantes_symphony_estado
  check (symphony_estado is null
         or symphony_estado in ('ENVIANDO', 'ENVIADO', 'ERROR', 'PENDIENTE_DATOS', 'SIMULADO', 'DUPLICADO'));

create index if not exists idx_comprobantes_symphony_estado
  on comprobantes_wa (symphony_estado) where symphony_estado is not null;

-- Interruptor: arranca APAGADO. Con 'false' el flujo corre completo pero no llama al webhook.
-- Para activarlo: update config set valor = 'true', updated_at = now() where parametro = 'SYMPHONY_PAGOS_ACTIVO';
insert into config (parametro, valor, notas)
select 'SYMPHONY_PAGOS_ACTIVO', 'false',
       'true = WF-01 envía los pagos de clientes (grupo PAGOS) al webhook de Symphony; false = modo prueba (estado SIMULADO)'
where not exists (select 1 from config where parametro = 'SYMPHONY_PAGOS_ACTIVO');
