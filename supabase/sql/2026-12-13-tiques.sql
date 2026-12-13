-- Tiques de compra (facturas simplificadas)
-- =========================================================================
-- Preparado el 13 de diciembre de 2026.
--
-- Por qué "factura simplificada" y no factura completa: el Real Decreto
-- 1619/2012 permite emitirla cuando el importe no pasa de 400 € con IVA
-- incluido. El curso son 420 € (378 € con el código) y la Comunidad 44 €.
--
-- Lo que el artículo 7.1 obliga a poner, y que lleva el tique:
--   a) número y serie, correlativo
--   b) fecha de expedición
--   c) fecha de la operación, si es distinta de la de expedición
--   d) NIF y nombre del expedidor
--   e) qué se ha vendido
--   f) TIPO IMPOSITIVO aplicado — es obligatorio; poner solo "IVA incluido"
--      no basta. "IVA incluido" es un añadido opcional, no un sustituto.
--   g) contraprestación total
--
-- El desglose en base y cuota NO es obligatorio (solo si lo exige un
-- cliente empresario, artículo 7.2), pero se incluye: si algún alumno es
-- autónomo y lo pide, ya lo tiene y no hay que rehacer el tique.
--
-- DATOS FISCALES: los dio Alba el 13/12/2026. El 21 % lo confirmó ella.
-- Si su gestor dijera que la formación va exenta, habría que rehacer los
-- tiques ya emitidos.

create table if not exists public.tiques (
  numero          integer primary key,
  serie           text    not null default 'CF-2026',
  email           text    not null,
  nombre          text,
  concepto        text    not null,
  total_cents     integer not null,
  fecha_operacion date    not null,
  expedido_en     timestamptz not null default now(),
  enviado_en      timestamptz
);

create index if not exists tiques_email on public.tiques (lower(email));

alter table public.tiques enable row level security;
drop policy if exists "tiques_admin" on public.tiques;
create policy "tiques_admin" on public.tiques
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant select, insert, update, delete on public.tiques to authenticated;
grant select, insert, update, delete on public.tiques to service_role;

-- La numeración va por secuencia para que no haya dos tiques con el mismo
-- número si entran dos compras a la vez.
create sequence if not exists public.tique_numero as integer start with 1;
