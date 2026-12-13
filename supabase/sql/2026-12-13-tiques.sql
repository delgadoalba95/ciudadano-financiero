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

-- -------------------------------------------------------------------------
-- Lo que quedó desplegado el 13/12/2026, además de la tabla de arriba:
--
--   tique_html(numero)                  el tique en HTML, con los datos del
--                                       artículo 7.1 y el desglose de IVA
--   mandar_tique(numero, a)             lo envía; con "a" se manda a Alba
--                                       para revisarlo sin que lo vea nadie
--   emitir_tique_de_compra(email,
--       nombre, cents)                  crea el siguiente y lo envía
--   alta_por_stripe(...)                llama a lo anterior en cada compra
--                                       del curso, con el importe real del
--                                       cobro (así la subida de enero no
--                                       obliga a tocar nada)
--
-- Los cinco primeros son retroactivos, con sus fechas e importes reales:
--   001 Anartz  250 €  13/10/2026      004 Jorge  250 €  19/10/2026
--   002 Gloria  250 €  13/10/2026      005 Noemí  378 €  07/12/2026
--   003 Rubén   250 €  19/10/2026
-- Eneko no lleva tique: nunca pagó por Stripe.
--
-- OJO con las pruebas: nextval() no se deshace al anular la transacción.
-- Si se ensaya una compra falsa, hay que devolver el contador con
--   select setval('public.tique_numero', (select max(numero) from public.tiques));
-- o la serie queda con un hueco, que es justo lo que no puede pasar.
--
-- Anartz estaba suscrito a la Comunidad desde antes de que existiera la
-- tabla "comunidad", así que se le añadió a mano con su cliente de Stripe
-- (cus_VgMxDqfLBItSp2): sin esa ficha, el aviso de cancelación no sabría
-- de quién es, porque Stripe solo manda el número de cliente.

-- -------------------------------------------------------------------------
-- Cuotas de la Comunidad (añadido el mismo día)
--
-- Los cobros mensuales NO llegan como checkout.session.completed: eso solo
-- es la primera compra. Llegan como invoice.paid. Por eso el tique de la
-- cuota se emite en esa rama y no en la del checkout: así el primer mes y
-- todos los siguientes pasan por el mismo sitio y no se emiten dos tiques
-- por el mismo cobro.
--
--   emitir_tique(email, nombre, cents, concepto, fecha)
--       el general; el concepto ya no está fijo
--   emitir_tique_de_compra(...)   atajo para el curso
--   cuota_de_comunidad(evento)    el de la cuota mensual
--
-- Se exige que la factura tenga "subscription" y esté "paid": así una
-- factura suelta o impagada no genera tique. Probado con los cuatro casos.
--
-- El webhook escucha ahora cuatro eventos:
--   checkout.session.completed · customer.subscription.updated
--   customer.subscription.deleted · invoice.paid
--
-- El tique nº6 es la última cuota de Anartz (22 € del 23/11/2026),
-- emitido a mano porque es anterior a esta automatización.
