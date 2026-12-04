-- Alta automática cuando alguien paga en Stripe
-- =========================================================================
-- Ejecutado en Supabase el 4 de diciembre de 2026.
--
-- La función de borde "stripe-webhook" comprueba la firma de Stripe y
-- llama aquí con el evento entero. Toda la decisión se toma en SQL.
--
-- Importante: no hace falta ninguna clave secreta de Stripe. El evento
-- checkout.session.completed ya trae el enlace de pago, el email, el
-- nombre y el importe, así que no hay que llamar a la API de Stripe.
--
-- OJO con el editor SQL de Supabase: envuelve todo el script en una sola
-- transacción. Nunca mezcles un "begin ... rollback" de prueba con los
-- "create function" del mismo script.

-- Eventos ya procesados. Stripe reintenta, así que esto evita dar de alta
-- dos veces a la misma persona (y mandarle dos bienvenidas).
create table if not exists public.stripe_eventos (
  id          text primary key,
  tipo        text not null,
  resultado   text,
  recibido_en timestamptz not null default now(),
  payload     jsonb
);

alter table public.stripe_eventos enable row level security;
drop policy if exists "stripe_eventos_admin" on public.stripe_eventos;
create policy "stripe_eventos_admin" on public.stripe_eventos
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant select, insert, update, delete on public.stripe_eventos to authenticated;
grant select, insert, update, delete on public.stripe_eventos to service_role;

-- Quién está en la Comunidad.
create table if not exists public.comunidad (
  email           text primary key,
  nombre          text,
  stripe_customer text,
  precio_cents    integer,
  alta            timestamptz not null default now(),
  baja            timestamptz
);

alter table public.comunidad enable row level security;
drop policy if exists "comunidad_admin" on public.comunidad;
create policy "comunidad_admin" on public.comunidad
  for all to authenticated using (public.is_admin()) with check (public.is_admin());
grant select, insert, update, delete on public.comunidad to authenticated;
grant select, insert, update, delete on public.comunidad to service_role;

create or replace function public.alta_por_stripe(p_evento jsonb)
returns text
language plpgsql
security definer
set search_path = public
as $fn$
declare
  ev_id   text  := p_evento->>'id';
  ev_tipo text  := p_evento->>'type';
  s       jsonb := p_evento#>'{data,object}';
  correo  text;
  nombre  text;
  plink   text;
  importe integer;
  cliente text;
  que     text;
begin
  if ev_id is null then
    return 'sin id';
  end if;

  -- Stripe reintenta los eventos que no contesta un 200. Si ya lo vimos,
  -- no se vuelve a hacer nada.
  if exists (select 1 from public.stripe_eventos where id = ev_id) then
    return 'repetido';
  end if;

  if ev_tipo is distinct from 'checkout.session.completed' then
    insert into public.stripe_eventos (id, tipo, resultado, payload)
    values (ev_id, coalesce(ev_tipo, '?'), 'ignorado', p_evento);
    return 'ignorado';
  end if;

  -- Solo si el dinero ha entrado de verdad.
  if coalesce(s->>'payment_status', '') <> 'paid' then
    insert into public.stripe_eventos (id, tipo, resultado, payload)
    values (ev_id, ev_tipo, 'sin pagar', p_evento);
    return 'sin pagar';
  end if;

  correo  := lower(nullif(btrim(coalesce(s#>>'{customer_details,email}',
                                         s->>'customer_email', '')), ''));
  nombre  := nullif(btrim(coalesce(s#>>'{customer_details,name}', '')), '');
  plink   := s->>'payment_link';
  importe := nullif(s->>'amount_total', '')::integer;
  cliente := s->>'customer';

  if correo is null then
    insert into public.stripe_eventos (id, tipo, resultado, payload)
    values (ev_id, ev_tipo, 'sin email', p_evento);
    return 'sin email';
  end if;

  -- Qué ha comprado, por el enlace de pago que viene en el evento.
  que := case plink
           when 'plink_1UiZfYLC76uLVBkMdyRUZWxl' then 'curso'      -- 420 EUR
           when 'plink_1UiZhkLC76uLVBkMr4XjrBqY' then 'comunidad'  -- 44 EUR/mes
           when 'plink_1UefteLC76uLVBkMFy3en5pW' then 'comunidad'  -- 22 EUR/mes
           else null
         end;

  -- Si algún día se crea otro enlace y se olvida apuntarlo aquí, el modo y
  -- el importe salvan la situación en vez de perder la venta.
  if que is null then
    que := case
             when s->>'mode' = 'subscription' then 'comunidad'
             when importe >= 20000            then 'curso'
             else null
           end;
  end if;

  if que is null then
    insert into public.stripe_eventos (id, tipo, resultado, payload)
    values (ev_id, ev_tipo, 'no reconocido', p_evento);
    return 'no reconocido';
  end if;

  if que = 'comunidad' then
    insert into public.comunidad (email, nombre, stripe_customer, precio_cents)
    values (correo, nombre, cliente, importe)
    on conflict (email) do update
      set nombre          = coalesce(excluded.nombre, public.comunidad.nombre),
          stripe_customer = coalesce(excluded.stripe_customer, public.comunidad.stripe_customer),
          precio_cents    = excluded.precio_cents,
          baja            = null;
  else
    insert into public.contacts (name, email, consent, is_waitlist, is_test, cohorte, alumno)
    values (coalesce(nombre, correo), correo, false, false, false, 2, true)
    on conflict (email) do update
      set cohorte = 2,
          alumno  = true,
          name    = coalesce(public.contacts.name, excluded.name);

    -- Este insert es el que dispara la bienvenida y arranca el goteo de
    -- cinco semanas. Si la persona ya estaba dada de alta, no se repite.
    insert into public.alumnos_autorizados (email, nombre, inicio, acceso_total)
    values (correo, coalesce(nombre, 'hola'), now(), false)
    on conflict (email) do nothing;
  end if;

  insert into public.stripe_eventos (id, tipo, resultado, payload)
  values (ev_id, ev_tipo, que, p_evento);
  return que;
end;
$fn$;

-- Solo la función de borde, que entra como service_role, puede llamarla.
revoke all on function public.alta_por_stripe(jsonb) from public, anon, authenticated;
grant execute on function public.alta_por_stripe(jsonb) to service_role;
