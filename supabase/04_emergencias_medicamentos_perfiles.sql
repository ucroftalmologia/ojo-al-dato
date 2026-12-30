-- Ojo al dato - Residentes Oftalmología
-- Bloque 4: Emergencias (preparaciones y esquemas), guía de medicamentos, congresos y perfil de asistente.
-- Reemplaza al archivo «04 Antibioticos preparacion». Si ya lo corrió, este también se puede correr.
-- Pegar completo en el Supabase de «ojo-al-dato» (NO en el de Siamo): SQL Editor > New query > Run.
-- Se puede correr más de una vez: no borra ni pisa lo que ya se haya editado.

-- ---------- Tablas ----------
create table if not exists public.preparaciones (
  id text primary key,
  via text not null check (via in ('intravitreo','topico')),
  orden int not null default 0,
  farmaco text not null,
  presentacion text not null,
  pasos text[] not null,
  concentracion text not null default '',
  dosis text not null default '',
  avisos text[] not null default '{}',
  actualizado timestamptz not null default now()
);

create table if not exists public.preparaciones_revision (
  id text primary key,
  publicada boolean not null default false,
  revisado_por text not null default '',
  revisado_el date,
  marcado_por text not null default '',
  marcado timestamptz,
  check (not publicada or (btrim(revisado_por) <> '' and revisado_el is not null))
);

create table if not exists public.preparaciones_historial (
  id bigint generated always as identity primary key,
  cuando timestamptz not null default now(),
  quien text not null default '',
  que text not null,
  antes jsonb not null default '{}'::jsonb,
  despues jsonb not null default '{}'::jsonb
);

alter table public.preparaciones_revision drop constraint if exists preparaciones_revision_id_check;
alter table public.preparaciones_revision alter column id drop default;

create table if not exists public.esquemas (
  id text primary key default gen_random_uuid()::text,
  grupo text not null check (btrim(grupo) <> ''),
  orden int not null default 99,
  titulo text not null check (btrim(titulo) <> ''),
  tratamiento text[] not null check (array_length(tratamiento, 1) > 0),
  alertas text[] not null default '{}',
  fuentes text[] not null default '{}',
  actualizado timestamptz not null default now()
);

create table if not exists public.medicamentos (
  id text primary key default gen_random_uuid()::text,
  marca text not null check (btrim(marca) <> ''),
  principios text not null default '',
  familia text not null check (btrim(familia) <> ''),
  presentacion text not null default '',
  precio_min int check (precio_min > 0),
  precio_max int check (precio_max >= precio_min),
  precio_fecha date,
  farmacias text not null default '',
  confirmado boolean not null default false,
  actualizado timestamptz not null default now(),
  unique (marca, presentacion)
);

-- Congresos y charlas: último día (si duran más de uno) y enlace.
alter table public.agenda add column if not exists hasta text not null default '';
alter table public.agenda add column if not exists enlace text not null default '';

-- ---------- Perfil de asistente ----------
alter table public.personas drop constraint if exists personas_rol_check;
alter table public.personas add constraint personas_rol_check check (rol in ('residente','jefe','admin','asistente'));

-- Equipo: residentes, jefatura y administración. El asistente tiene acceso limitado.
create or replace function private.es_equipo()
returns boolean language sql stable security definer set search_path = ''
as $$ select private.mi_rol() in ('residente','jefe','admin'); $$;
revoke execute on function private.es_equipo() from public, anon;
grant execute on function private.es_equipo() to authenticated;

-- ---------- Está revisada y publicada ----------
create or replace function private.prep_publicada()
returns boolean language sql stable security definer set search_path = ''
as $$ select coalesce((select r.publicada from public.preparaciones_revision r where r.id = 'revision'), false); $$;
revoke execute on function private.prep_publicada() from public, anon;
grant execute on function private.prep_publicada() to authenticated;

create or replace function private.seccion_publicada(s text)
returns boolean language sql stable security definer set search_path = ''
as $$ select coalesce((select r.publicada from public.preparaciones_revision r where r.id = s), false); $$;
revoke execute on function private.seccion_publicada(text) from public, anon;
grant execute on function private.seccion_publicada(text) to authenticated;

-- Nombre de quien hace el cambio, para el historial.
create or replace function private.quien_cambia()
returns text language sql stable security definer set search_path = ''
as $$
  select coalesce((
    select coalesce(nullif(p.nombre, ''), p.correo) || ' (' || p.correo || ')' from public.personas p
    where p.correo = lower(coalesce((select auth.jwt()) ->> 'email', ''))
  ), 'SQL Editor');
$$;
revoke execute on function private.quien_cambia() from public, anon, authenticated;

-- ---------- Frenos e historial ----------
create or replace function private.prep_cambio()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare t text; a jsonb; d jsonb;
begin
  new.id := old.id; new.via := old.via; new.orden := old.orden; new.farmaco := old.farmaco;
  a := jsonb_build_object('presentacion', old.presentacion, 'pasos', to_jsonb(old.pasos), 'concentracion', old.concentracion, 'dosis', old.dosis, 'avisos', to_jsonb(old.avisos));
  d := jsonb_build_object('presentacion', new.presentacion, 'pasos', to_jsonb(new.pasos), 'concentracion', new.concentracion, 'dosis', new.dosis, 'avisos', to_jsonb(new.avisos));
  if a = d then return old; end if;
  t := concat_ws(' ', new.presentacion, array_to_string(new.pasos, ' '), new.concentracion, new.dosis);
  if btrim(new.presentacion) = '' or coalesce(array_length(new.pasos, 1), 0) = 0 or btrim(new.concentracion) = '' then
    raise exception 'Faltan la presentación, los pasos o la concentración.';
  end if;
  if new.via = 'intravitreo' and btrim(new.dosis) = '' then raise exception 'Falta la dosis.'; end if;
  if t ~* '(^|[^a-z])cc([^a-z]|$)|mcg|mg/dl' then raise exception 'Use ml, µg y mg/ml: no se admiten cc, mcg ni mg/dl.'; end if;
  if t ~ '[0-9]\.[0-9]' then raise exception 'Use coma decimal, no punto.'; end if;
  if t ~ '(^|[^0-9]),[0-9]' then raise exception 'Escriba el cero antes de la coma: 0,1.'; end if;
  if new.farmaco ~* 'anfotericina' and array_to_string(new.pasos, ' ') ~* 'nacl|salin|fisiol' then
    raise exception 'La anfotericina B no lleva NaCl: puede precipitar.';
  end if;
  if new.farmaco ~* 'anfotericina' and new.via = 'intravitreo' and array_to_string(new.pasos, ' ') ~* '(^|[^0-9])0,9 ?ml' then
    raise exception 'En la anfotericina intravítrea son 9,9 ml, no 0,9 ml.';
  end if;
  new.actualizado := now();
  insert into public.preparaciones_historial (quien, que, antes, despues)
  values (private.quien_cambia(), new.farmaco || case new.via when 'intravitreo' then ', intravítreo' else ', tópico' end, a, d);
  return new;
end;
$$;
revoke execute on function private.prep_cambio() from public, anon, authenticated;
drop trigger if exists prep_cambio on public.preparaciones;
create trigger prep_cambio before update on public.preparaciones
  for each row execute function private.prep_cambio();

create or replace function private.prep_revision_cambio()
returns trigger language plpgsql security definer set search_path = ''
as $$
begin
  new.marcado := now();
  new.marcado_por := private.quien_cambia();
  insert into public.preparaciones_historial (quien, que, antes, despues)
  values (new.marcado_por, case when new.publicada then 'Revisión confirmada' else 'Sección ocultada' end || case new.id when 'esquemas' then ': esquemas' when 'medicamentos' then ': medicamentos' else ': preparaciones' end,
    jsonb_build_object('publicada', old.publicada, 'revisado_por', old.revisado_por, 'revisado_el', old.revisado_el),
    jsonb_build_object('publicada', new.publicada, 'revisado_por', new.revisado_por, 'revisado_el', new.revisado_el));
  return new;
end;
$$;
revoke execute on function private.prep_revision_cambio() from public, anon, authenticated;
drop trigger if exists prep_revision_cambio on public.preparaciones_revision;
create trigger prep_revision_cambio before update on public.preparaciones_revision
  for each row execute function private.prep_revision_cambio();

create or replace function private.guia_cambio()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare a jsonb := '{}'; d jsonb := '{}'; n text;
begin
  if tg_op <> 'INSERT' then a := to_jsonb(old) - 'actualizado' - 'id' - 'orden'; end if;
  if tg_op <> 'DELETE' then d := to_jsonb(new) - 'actualizado' - 'id' - 'orden'; end if;
  if tg_op = 'UPDATE' and a = d then return old; end if;
  n := case when tg_table_name = 'esquemas' then coalesce(d ->> 'titulo', a ->> 'titulo') else coalesce(d ->> 'marca', a ->> 'marca') end;
  if coalesce((select auth.jwt()) ->> 'email', '') <> '' then
    insert into public.preparaciones_historial (quien, que, antes, despues)
    values (private.quien_cambia(), case tg_op when 'INSERT' then 'Agregó: ' when 'DELETE' then 'Eliminó: ' else '' end || n, a, d);
  end if;
  if tg_op = 'DELETE' then return old; end if;
  new.actualizado := now();
  return new;
end;
$$;
revoke execute on function private.guia_cambio() from public, anon, authenticated;
drop trigger if exists esquemas_cambio on public.esquemas;
create trigger esquemas_cambio before insert or update or delete on public.esquemas for each row execute function private.guia_cambio();
drop trigger if exists medicamentos_cambio on public.medicamentos;
create trigger medicamentos_cambio before insert or update or delete on public.medicamentos for each row execute function private.guia_cambio();

-- ---------- Permisos ----------
alter table public.preparaciones enable row level security;
alter table public.preparaciones_revision enable row level security;
alter table public.preparaciones_historial enable row level security;
revoke all on public.preparaciones, public.preparaciones_revision, public.preparaciones_historial from anon, authenticated;
grant select on public.preparaciones, public.preparaciones_revision, public.preparaciones_historial to authenticated;
grant update (presentacion, pasos, concentracion, dosis, avisos) on public.preparaciones to authenticated;
grant update (publicada, revisado_por, revisado_el) on public.preparaciones_revision to authenticated;

-- Antes de la revisión solo la ve administración. Después, todos los de la lista.
drop policy if exists prep_ver on public.preparaciones;
create policy prep_ver on public.preparaciones for select to authenticated
  using ((select private.mi_rol()) = 'admin' or ((select private.es_equipo()) and (select private.prep_publicada())));
-- Editan solo jefatura y administración.
drop policy if exists prep_cambiar on public.preparaciones;
create policy prep_cambiar on public.preparaciones for update to authenticated
  using ((select private.mi_rol()) in ('jefe','admin')) with check ((select private.mi_rol()) in ('jefe','admin'));
-- La revisión la confirma solo administración.
drop policy if exists prep_rev_ver on public.preparaciones_revision;
create policy prep_rev_ver on public.preparaciones_revision for select to authenticated
  using ((select private.mi_rol()) <> '');
drop policy if exists prep_rev_cambiar on public.preparaciones_revision;
create policy prep_rev_cambiar on public.preparaciones_revision for update to authenticated
  using ((select private.mi_rol()) = 'admin') with check ((select private.mi_rol()) = 'admin');
-- El historial lo leen jefatura (ya publicada) y administración; nadie lo edita ni lo borra desde el app.
drop policy if exists prep_hist_ver on public.preparaciones_historial;
create policy prep_hist_ver on public.preparaciones_historial for select to authenticated
  using ((select private.mi_rol()) = 'admin' or ((select private.mi_rol()) = 'jefe' and (select private.prep_publicada())));


alter table public.esquemas enable row level security;
alter table public.medicamentos enable row level security;
revoke all on public.esquemas, public.medicamentos from anon, authenticated;
grant select, insert, update, delete on public.esquemas, public.medicamentos to authenticated;

-- Esquemas: solo el equipo de residentes y ya revisados. Edita la jefatura.
drop policy if exists esq_ver on public.esquemas;
create policy esq_ver on public.esquemas for select to authenticated
  using ((select private.mi_rol()) = 'admin' or ((select private.es_equipo()) and (select private.seccion_publicada('esquemas'))));
drop policy if exists esq_crear on public.esquemas;
create policy esq_crear on public.esquemas for insert to authenticated with check ((select private.mi_rol()) in ('jefe','admin'));
drop policy if exists esq_cambiar on public.esquemas;
create policy esq_cambiar on public.esquemas for update to authenticated
  using ((select private.mi_rol()) in ('jefe','admin')) with check ((select private.mi_rol()) in ('jefe','admin'));
drop policy if exists esq_borrar on public.esquemas;
create policy esq_borrar on public.esquemas for delete to authenticated using ((select private.mi_rol()) in ('jefe','admin'));

-- Medicamentos: residentes y asistentes, ya revisados. Edita la jefatura.
drop policy if exists med_ver on public.medicamentos;
create policy med_ver on public.medicamentos for select to authenticated
  using ((select private.mi_rol()) = 'admin' or ((select private.mi_rol()) <> '' and (select private.seccion_publicada('medicamentos'))));
drop policy if exists med_crear on public.medicamentos;
create policy med_crear on public.medicamentos for insert to authenticated with check ((select private.mi_rol()) in ('jefe','admin'));
drop policy if exists med_cambiar on public.medicamentos;
create policy med_cambiar on public.medicamentos for update to authenticated
  using ((select private.mi_rol()) in ('jefe','admin')) with check ((select private.mi_rol()) in ('jefe','admin'));
drop policy if exists med_borrar on public.medicamentos;
create policy med_borrar on public.medicamentos for delete to authenticated using ((select private.mi_rol()) in ('jefe','admin'));

-- ---------- Fotos y avatares ----------
create table if not exists public.fotos (
  nombre text primary key check (btrim(nombre) <> ''),
  foto text not null default '' check (foto = '' or (length(foto) < 150000 and left(foto, 11) = 'data:image/')),
  avatar jsonb not null default '{}'::jsonb check (length(avatar::text) < 400),
  actualizado timestamptz not null default now()
);
create or replace function private.mi_nombre()
returns text language sql stable security definer set search_path = ''
as $$ select coalesce((select p.nombre from public.personas p where p.correo = lower(coalesce((select auth.jwt()) ->> 'email', '')) and p.activo), ''); $$;
revoke execute on function private.mi_nombre() from public, anon;
grant execute on function private.mi_nombre() to authenticated;
alter table public.fotos enable row level security;
revoke all on public.fotos from anon, authenticated;
grant select, insert, update, delete on public.fotos to authenticated;
-- Todos los de la lista las ven. Cada quien cambia la suya; la jefatura, cualquiera.
drop policy if exists fotos_ver on public.fotos;
create policy fotos_ver on public.fotos for select to authenticated using ((select private.mi_rol()) <> '');
drop policy if exists fotos_crear on public.fotos;
create policy fotos_crear on public.fotos for insert to authenticated
  with check ((select private.mi_rol()) in ('jefe','admin') or nombre = (select private.mi_nombre()));
drop policy if exists fotos_cambiar on public.fotos;
create policy fotos_cambiar on public.fotos for update to authenticated
  using ((select private.mi_rol()) in ('jefe','admin') or nombre = (select private.mi_nombre()))
  with check ((select private.mi_rol()) in ('jefe','admin') or nombre = (select private.mi_nombre()));
drop policy if exists fotos_borrar on public.fotos;
create policy fotos_borrar on public.fotos for delete to authenticated
  using ((select private.mi_rol()) in ('jefe','admin') or nombre = (select private.mi_nombre()));

-- El asistente ve el rol de guardias (sin poder cambiarlo) y, de la agenda, únicamente congresos y charlas.
-- Lo demás queda solo para el equipo.
drop policy if exists personas_ver on public.personas;
create policy personas_ver on public.personas for select to authenticated using ((select private.es_equipo()));
drop policy if exists config_ver on public.config;
create policy config_ver on public.config for select to authenticated using ((select private.es_equipo()));
drop policy if exists turnos_ver on public.turnos;
create policy turnos_ver on public.turnos for select to authenticated using ((select private.mi_rol()) <> '');
drop policy if exists turnos_crear on public.turnos;
create policy turnos_crear on public.turnos for insert to authenticated with check ((select private.es_equipo()));
drop policy if exists turnos_cambiar on public.turnos;
create policy turnos_cambiar on public.turnos for update to authenticated using ((select private.es_equipo())) with check ((select private.es_equipo()));
drop policy if exists turnos_borrar on public.turnos;
create policy turnos_borrar on public.turnos for delete to authenticated using ((select private.es_equipo()));
drop policy if exists cambios_ver on public.cambios;
create policy cambios_ver on public.cambios for select to authenticated using ((select private.es_equipo()));
drop policy if exists cambios_crear on public.cambios;
create policy cambios_crear on public.cambios for insert to authenticated with check ((select private.es_equipo()));
drop policy if exists agenda_ver on public.agenda;
create policy agenda_ver on public.agenda for select to authenticated
  using ((select private.es_equipo()) or ((select private.mi_rol()) = 'asistente' and tipo in ('Congreso','Charla')));
drop policy if exists agenda_crear on public.agenda;
create policy agenda_crear on public.agenda for insert to authenticated with check ((select private.es_equipo()));
drop policy if exists agenda_cambiar on public.agenda;
create policy agenda_cambiar on public.agenda for update to authenticated using ((select private.es_equipo())) with check ((select private.es_equipo()));
drop policy if exists agenda_borrar on public.agenda;
create policy agenda_borrar on public.agenda for delete to authenticated
  using ((select private.mi_rol()) in ('jefe','admin') or ((select private.es_equipo()) and creado_por = (select auth.uid())));

insert into public.preparaciones_revision (id) values ('revision'),('esquemas'),('medicamentos') on conflict (id) do nothing;
-- El contenido clínico y los precios no están en este repositorio público: se cargan aparte, en Supabase.
