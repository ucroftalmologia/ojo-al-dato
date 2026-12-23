-- Ojo al dato - Residentes Oftalmología
-- Bloque 1: tablas, permisos por rol y datos iniciales.
-- Pegar completo en Supabase > SQL Editor y presionar Run. Se puede correr más de una vez sin dañar nada.

create schema if not exists private;

-- ---------- Tablas ----------
create table if not exists public.personas (
  correo text primary key check (correo = lower(correo) and position('@' in correo) > 1),
  nombre text not null default '',
  rol text not null default 'residente' check (rol in ('residente','jefe','admin')),
  activo boolean not null default true,
  creado timestamptz not null default now()
);

create table if not exists public.config (
  id text primary key,
  data jsonb not null default '{}'::jsonb,
  actualizado timestamptz not null default now()
);

create table if not exists public.turnos (
  id text primary key,
  ym text not null,
  date date not null,
  h text not null,
  n text not null default '',
  actualizado timestamptz not null default now()
);
create index if not exists turnos_ym_idx on public.turnos (ym);
create index if not exists turnos_date_idx on public.turnos (date);

create table if not exists public.cambios (
  id text primary key default gen_random_uuid()::text,
  ym text not null,
  date date not null,
  h text not null default '',
  de text not null default '',
  a text not null default '',
  por text not null default '',
  nota text not null default '',
  at bigint not null default 0,
  creado timestamptz not null default now()
);
create index if not exists cambios_ym_idx on public.cambios (ym);

create table if not exists public.agenda (
  id text primary key default gen_random_uuid()::text,
  ym text not null,
  date date not null,
  hora text not null default '',
  fin text not null default '',
  tit text not null default '',
  tipo text not null default '',
  lugar text not null default '',
  quien text not null default '',
  cat text not null default '',
  grupo text not null default '',
  correo text not null default '',
  est text not null default '' check (est in ('','dada','pend')),
  de text not null default '',
  aviso_semana timestamptz,
  aviso_drive timestamptz,
  creado_por uuid default auth.uid(),
  actualizado timestamptz not null default now()
);
create index if not exists agenda_ym_idx on public.agenda (ym);
create index if not exists agenda_date_idx on public.agenda (date);
create index if not exists agenda_grupo_idx on public.agenda (grupo) where grupo <> '';

-- ---------- Quién es quien entra ----------
-- Devuelve el rol de la persona que inició sesión, según su correo en la lista de personas.
-- Vacío si no está en la lista o está inactiva.
create or replace function private.mi_rol()
returns text
language sql
stable
security definer
set search_path = ''
as $$
  select coalesce((
    select p.rol from public.personas p
    where p.correo = lower(coalesce((select auth.jwt()) ->> 'email', ''))
      and p.activo
  ), '');
$$;
revoke execute on function private.mi_rol() from public, anon;
grant usage on schema private to authenticated;
grant execute on function private.mi_rol() to authenticated;

-- Para que el sitio sepa qué mostrar (nombre y rol de quien entró).
create or replace function public.quien_soy()
returns table (correo text, nombre text, rol text)
language sql
stable
security definer
set search_path = ''
as $$
  select p.correo, p.nombre, p.rol from public.personas p
  where p.correo = lower(coalesce((select auth.jwt()) ->> 'email', ''))
    and p.activo;
$$;
revoke execute on function public.quien_soy() from public, anon;
grant execute on function public.quien_soy() to authenticated;

-- Solo jefatura o administración pueden marcar una clase como dada o pendiente.
create or replace function private.agenda_guardia()
returns trigger
language plpgsql
security definer
set search_path = ''
as $$
begin
  new.actualizado := now();
  if tg_op = 'UPDATE' then
    new.creado_por := old.creado_por;
    if new.est is distinct from old.est
       and coalesce((select auth.jwt()) ->> 'role', '') = 'authenticated'
       and private.mi_rol() not in ('jefe', 'admin') then
      raise exception 'Solo la jefatura puede marcar si la clase se dio.';
    end if;
  elsif tg_op = 'INSERT' then
    if coalesce((select auth.jwt()) ->> 'role', '') = 'authenticated' then
      new.creado_por := (select auth.uid());
    end if;
    if new.est <> ''
       and coalesce((select auth.jwt()) ->> 'role', '') = 'authenticated'
       and private.mi_rol() not in ('jefe', 'admin') then
      new.est := '';
    end if;
  end if;
  return new;
end;
$$;
revoke execute on function private.agenda_guardia() from public, anon, authenticated;
drop trigger if exists agenda_guardia on public.agenda;
create trigger agenda_guardia before insert or update on public.agenda
  for each row execute function private.agenda_guardia();

-- ---------- Permisos ----------
alter table public.personas enable row level security;
alter table public.config   enable row level security;
alter table public.turnos   enable row level security;
alter table public.cambios  enable row level security;
alter table public.agenda   enable row level security;

revoke all on public.personas, public.config, public.turnos, public.cambios, public.agenda from anon;
grant select, insert, update, delete on public.personas, public.config, public.turnos, public.cambios, public.agenda to authenticated;

-- personas: todos los de la lista la ven; solo administración la cambia.
drop policy if exists personas_ver on public.personas;
create policy personas_ver on public.personas for select to authenticated
  using ((select private.mi_rol()) <> '');
drop policy if exists personas_crear on public.personas;
create policy personas_crear on public.personas for insert to authenticated
  with check ((select private.mi_rol()) = 'admin');
drop policy if exists personas_cambiar on public.personas;
create policy personas_cambiar on public.personas for update to authenticated
  using ((select private.mi_rol()) = 'admin') with check ((select private.mi_rol()) = 'admin');
drop policy if exists personas_borrar on public.personas;
create policy personas_borrar on public.personas for delete to authenticated
  using ((select private.mi_rol()) = 'admin');

-- config (listas, Zoom, Drive, cumpleaños): todos la ven; jefatura y administración la cambian.
drop policy if exists config_ver on public.config;
create policy config_ver on public.config for select to authenticated
  using ((select private.mi_rol()) <> '');
drop policy if exists config_crear on public.config;
create policy config_crear on public.config for insert to authenticated
  with check ((select private.mi_rol()) in ('jefe', 'admin'));
drop policy if exists config_cambiar on public.config;
create policy config_cambiar on public.config for update to authenticated
  using ((select private.mi_rol()) in ('jefe', 'admin')) with check ((select private.mi_rol()) in ('jefe', 'admin'));

-- turnos (rol de guardias): todos los de la lista ven y registran cambios.
drop policy if exists turnos_ver on public.turnos;
create policy turnos_ver on public.turnos for select to authenticated
  using ((select private.mi_rol()) <> '');
drop policy if exists turnos_crear on public.turnos;
create policy turnos_crear on public.turnos for insert to authenticated
  with check ((select private.mi_rol()) <> '');
drop policy if exists turnos_cambiar on public.turnos;
create policy turnos_cambiar on public.turnos for update to authenticated
  using ((select private.mi_rol()) <> '') with check ((select private.mi_rol()) <> '');
drop policy if exists turnos_borrar on public.turnos;
create policy turnos_borrar on public.turnos for delete to authenticated
  using ((select private.mi_rol()) <> '');

-- cambios (bitácora): todos ven y agregan; nadie la edita; solo jefatura o administración borra.
drop policy if exists cambios_ver on public.cambios;
create policy cambios_ver on public.cambios for select to authenticated
  using ((select private.mi_rol()) <> '');
drop policy if exists cambios_crear on public.cambios;
create policy cambios_crear on public.cambios for insert to authenticated
  with check ((select private.mi_rol()) <> '');
drop policy if exists cambios_borrar on public.cambios;
create policy cambios_borrar on public.cambios for delete to authenticated
  using ((select private.mi_rol()) in ('jefe', 'admin'));

-- agenda: todos ven, agregan y editan; borra quien la creó, jefatura o administración.
drop policy if exists agenda_ver on public.agenda;
create policy agenda_ver on public.agenda for select to authenticated
  using ((select private.mi_rol()) <> '');
drop policy if exists agenda_crear on public.agenda;
create policy agenda_crear on public.agenda for insert to authenticated
  with check ((select private.mi_rol()) <> '');
drop policy if exists agenda_cambiar on public.agenda;
create policy agenda_cambiar on public.agenda for update to authenticated
  using ((select private.mi_rol()) <> '') with check ((select private.mi_rol()) <> '');
drop policy if exists agenda_borrar on public.agenda;
create policy agenda_borrar on public.agenda for delete to authenticated
  using ((select private.mi_rol()) in ('jefe', 'admin') or creado_por = (select auth.uid()));
