-- Emails automáticos del curso: la bienvenida y los cuatro avisos de módulo
-- =========================================================================
-- Ejecutado en Supabase el 3 de diciembre de 2026.
--
-- Qué hace:
--   · Al dar de alta a un alumno nuevo (sin acceso_total) sale la bienvenida.
--   · Después, cada vez que se le abre un módulo nuevo (módulos II a V, a las
--     9:00 de España según su fecha de inicio), sale el aviso de ese módulo.
--   · La tabla avisos_de_modulo guarda qué se mandó ya, así que nadie recibe
--     dos veces el mismo email aunque el cron se ejecute cada diez minutos.
--
-- Los alumnos del cohorte 1 tienen acceso_total = true, así que quedan fuera
-- de todo esto y no reciben ningún email automático.
--
-- OJO con el editor SQL de Supabase: envuelve todo el script en una sola
-- transacción. Nunca mezcles un "begin ... rollback" de prueba con los
-- "create function" en el mismo script, porque el rollback se los lleva
-- también (ya pasó una vez con respuestas_de_tareas).

create table if not exists public.avisos_de_modulo (
  email      text        not null,
  modulo     integer     not null,
  enviado_en timestamptz not null default now(),
  primary key (email, modulo)
);

alter table public.avisos_de_modulo enable row level security;

drop policy if exists "avisos_admin" on public.avisos_de_modulo;
create policy "avisos_admin" on public.avisos_de_modulo
  for all to authenticated using (public.is_admin()) with check (public.is_admin());

grant select, insert, update, delete on public.avisos_de_modulo to authenticated;
grant select, insert, update, delete on public.avisos_de_modulo to service_role;

-- Envoltorio comun de los emails del curso: parrafos y un boton.
create or replace function public.email_curso(p_pre text, p_html text)
returns text
language sql
immutable
as $fn$
  select '<div style="display:none;max-height:0;overflow:hidden;opacity:0">' || p_pre || '</div>'
      || '<div style="font-family:-apple-system,system-ui,Segoe UI,Arial,sans-serif;font-size:15px;line-height:1.6;color:#1C2B42">'
      || p_html
      || '</div>';
$fn$;

create or replace function public.boton_curso(p_texto text, p_url text)
returns text
language sql
immutable
as $fn$
  select '<p style="text-align:center;margin:26px 0"><a href="' || p_url
      || '" style="display:inline-block;background:#A9832E;color:#152A47;font-weight:600;'
      || 'font-size:15px;padding:12px 24px;border-radius:3px;text-decoration:none">'
      || p_texto || '</a></p>';
$fn$;

create or replace function public.email_de_modulo(p_modulo integer, p_nombre text)
returns table (asunto text, pre text, html text)
language plpgsql
immutable
as $fn$
declare
  curso text := 'https://ciudadanofinanciero.com/alumno.html';
  hola  text;
begin
  hola := '<p>Hola ' || coalesce(nullif(btrim(p_nombre), ''), 'hola') || ',</p>';

  if p_modulo = 1 then
    asunto := 'Ya estás dentro de Ciudadano Financiero';
    pre    := 'El módulo I ya te espera. Te cuento cómo funciona el curso.';
    html   := hola
      || '<p>Enhorabuena. Acabas de hacer algo que la mayoría de la gente va posponiendo toda la vida: ponerte en serio con tu dinero.</p>'
      || '<p><strong>Ya puedes entrar.</strong> El módulo I está disponible desde ahora mismo. Aquí vas a descubrir qué tipo de relación tienes con el dinero, las 3 habilidades del dinero a fondo que hay que ejecutar de forma excelente, y por qué el interés compuesto te ayuda a avanzar en tus finanzas.</p>'
      || public.boton_curso('Entrar al curso', curso)
      || '<p>Una cosa importante sobre cómo funciona: <strong>se desbloquea un módulo cada semana</strong>, hasta completar los cinco. No es para hacerte esperar. Es porque esto no va de ver vídeos, va de aplicarlos. Una semana es el tiempo que necesitas para hacer los ejercicios de cada módulo y ver cómo encajan en tu vida antes de pasar al siguiente.</p>'
      || '<p>Si te atascas con algo, tienes el buzón de dudas dentro del curso.</p>'
      || '<p>Un abrazo,<br>Alba</p>';

  elsif p_modulo = 2 then
    asunto := 'Módulo II desbloqueado: gestión de tus finanzas';
    pre    := 'Tu flujo de caja y tu balance personal, con tus números reales.';
    html   := hola
      || '<p>Ya tienes disponible el <strong>módulo II</strong>.</p>'
      || '<p>Aquí entramos en lo práctico: activos y pasivos en tus finanzas personales (y no como te lo enseñan a nivel empresarial), tu flujo de caja personal y tu balance personal. Y se te abren dos herramientas nuevas en el menú, <strong>Flujo de caja</strong> y <strong>Balance</strong>, para que metas tus propios números y pongas en práctica todo lo que aprendas en este módulo.</p>'
      || '<p>Que sepas que yo no tengo acceso a los números que escribas en estos apartados, por tu privacidad. Solo veo lo que escribas en la Tarea de cada módulo, que te animo a completar.</p>'
      || public.boton_curso('Ir al módulo II', curso)
      || '<p>Tienes una semana antes de que se abra el siguiente. Aprovéchala, ya que es el último módulo sobre gestión financiera. La semana que viene empezamos con inversión.</p>'
      || '<p>Un abrazo,<br>Alba</p>';

  elsif p_modulo = 3 then
    asunto := 'Módulo III desbloqueado: empezamos a invertir';
    pre    := 'Inmuebles, vehículos, ETCs y ETFs. Y la calculadora de rentabilidad.';
    html   := hola
      || '<p>Ya tienes el <strong>módulo III</strong>. Empezamos con el temario de inversión.</p>'
      || '<p>Aquí entramos a ver los productos financieros que dan alta rentabilidad, y veremos los tres primeros: inmuebles y vehículos, ETCs y ETFs. También entenderás cómo hacer un análisis fundamental.</p>'
      || '<p>Además, se abre la herramienta de <strong>Inmuebles</strong>, para calcular si una inversión concreta te sale a cuenta o no.</p>'
      || public.boton_curso('Ir al módulo III', curso)
      || '<p>Una semana para verlo e integrarlo antes del siguiente.</p>'
      || '<p>Un abrazo,<br>Alba</p>';

  elsif p_modulo = 4 then
    asunto := 'Módulo IV desbloqueado: análisis técnico';
    pre    := 'Cuándo entrar y cuándo no. El módulo más largo del curso.';
    html   := hola
      || '<p>Ya tienes el <strong>módulo IV</strong>.</p>'
      || '<p>Aquí veremos el análisis técnico: cuándo entrar y cuándo no, tendencias, estructura de mercado, y los últimos dos productos financieros, que son criptomonedas y acciones. Además te contaré las herramientas con las que yo analizo y las opciones gratuitas que hay en el mercado.</p>'
      || '<p>Es el módulo más largo e intenso, así que ve con calma.</p>'
      || public.boton_curso('Ir al módulo IV', curso)
      || '<p>Un abrazo,<br>Alba</p>';

  else
    asunto := 'Último módulo: crea tu cartera';
    pre    := 'Casos reales de principio a fin. Y qué pasa cuando termines.';
    html   := hola
      || '<p>Último módulo. Ya tienes el <strong>módulo V</strong>.</p>'
      || '<p>Aquí juntamos todo: contexto de mercado, casos reales de principio a fin y cómo montar tu propia cartera según tu perfil.</p>'
      || public.boton_curso('Ir al módulo V', curso)
      || '<p>Cuando lo termines habrás recorrido el curso entero. <strong>Tu acceso sigue abierto dos semanas más</strong>, para que puedas acabar de afianzar conceptos y repasar lo que necesites.</p>'
      || '<p>Si quieres conservar el acceso más tiempo, únete a la Comunidad de Ciudadano Financiero: mientras estés dentro, el curso sigue siendo tuyo.</p>'
      || '<p>Además, en la comunidad hablamos de: (1) las empresas en las que invierto yo, con el momento exacto de la inversión y el porqué; (2) las dudas que tengáis sobre productos financieros, con mi análisis de si son buenos o no; y (3) un breve análisis de mercado y sectorial.</p>'
      || '<p>Un abrazo,<br>Alba</p>';
  end if;

  return next;
end;
$fn$;

-- Manda un email del curso a una persona y lo deja apuntado para no repetirlo.
create or replace function public.mandar_email_de_modulo(p_email text, p_nombre text, p_modulo integer)
returns void
language plpgsql
security definer
set search_path = public
as $fn$
declare
  k text;
  interna text;
  e record;
begin
  select valor into k       from public.ajustes where clave = 'clave_publicable';
  select valor into interna from public.ajustes where clave = 'clave_interna_email';

  select * into e from public.email_de_modulo(p_modulo, p_nombre);

  perform net.http_post(
    url := 'https://srhopldaiqdyybomnhsh.supabase.co/functions/v1/enviar-email',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'apikey', k,
      'Authorization', 'Bearer ' || k,
      'x-cf-clave', interna
    ),
    body := jsonb_build_object(
      'contacts', jsonb_build_array(jsonb_build_object('email', p_email, 'name', p_nombre)),
      'subject',  e.asunto,
      'template', 'curso_modulo_' || p_modulo,
      'grupo',    'Curso · módulo ' || p_modulo,
      'html',     public.email_curso(e.pre, e.html)
    )
  );

  insert into public.avisos_de_modulo (email, modulo)
  values (lower(p_email), p_modulo)
  on conflict do nothing;
end;
$fn$;

revoke all on function public.mandar_email_de_modulo(text, text, integer) from public, anon, authenticated;

-- La bienvenida, en cuanto se da de alta a un alumno nuevo.
create or replace function public.trigger_bienvenida_alumno()
returns trigger
language plpgsql
security definer
set search_path = public
as $fn$
begin
  if NEW.acceso_total then return NEW; end if;
  if exists (select 1 from public.avisos_de_modulo
              where email = lower(NEW.email) and modulo = 1) then
    return NEW;
  end if;
  perform public.mandar_email_de_modulo(NEW.email, NEW.nombre, 1);
  return NEW;
end;
$fn$;

drop trigger if exists al_dar_de_alta_un_alumno on public.alumnos_autorizados;
create trigger al_dar_de_alta_un_alumno
  after insert on public.alumnos_autorizados
  for each row execute function public.trigger_bienvenida_alumno();

-- Quien tiene un modulo recien abierto y todavia no ha recibido su aviso.
-- Se consulta cada diez minutos, asi que el email sale justo despues de las
-- 9:00 de Espana, sin depender de husos ni de cambios de hora.
create or replace function public.avisos_de_modulo_pendientes()
returns table (email text, nombre text, modulo integer, se_abrio timestamptz)
language sql
security definer
set search_path = public
as $fn$
  select a.email, a.nombre, m.modulo, public.apertura_modulo(a.inicio, m.modulo)
  from public.alumnos_autorizados a
  cross join generate_series(2, 5) as m(modulo)
  where not a.acceso_total
    and now() >= public.apertura_modulo(a.inicio, m.modulo)
    and now() <= public.fin_de_acceso(a.inicio, a.acceso_hasta)
    and not exists (
      select 1 from public.avisos_de_modulo v
      where v.email = lower(a.email) and v.modulo = m.modulo
    )
  order by a.email, m.modulo;
$fn$;

revoke all on function public.avisos_de_modulo_pendientes() from public, anon;
grant execute on function public.avisos_de_modulo_pendientes() to authenticated;

create or replace function public.enviar_avisos_de_modulo()
returns integer
language plpgsql
security definer
set search_path = public
as $fn$
declare
  fila record;
  cuantos integer := 0;
begin
  for fila in select * from public.avisos_de_modulo_pendientes() limit 50 loop
    perform public.mandar_email_de_modulo(fila.email, fila.nombre, fila.modulo);
    cuantos := cuantos + 1;
  end loop;
  return cuantos;
end;
$fn$;

revoke all on function public.enviar_avisos_de_modulo() from public, anon, authenticated;

select cron.unschedule('avisos-de-modulo')
  where exists (select 1 from cron.job where jobname = 'avisos-de-modulo');

select cron.schedule('avisos-de-modulo', '*/10 * * * *',
  $$select public.enviar_avisos_de_modulo();$$);
