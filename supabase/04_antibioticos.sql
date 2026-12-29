-- Ojo al dato - Residentes Oftalmología
-- Bloque 4: sección «Antibióticos: preparación».
-- Pegar completo en el Supabase de «ojo-al-dato» (NO en el de Siamo): SQL Editor > New query > Run.
-- Se puede correr más de una vez: no borra ni pisa lo que la jefatura haya editado.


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
  id text primary key default 'revision' check (id = 'revision'),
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

-- ---------- Está revisada y publicada ----------
create or replace function private.prep_publicada()
returns boolean language sql stable security definer set search_path = ''
as $$ select coalesce((select r.publicada from public.preparaciones_revision r where r.id = 'revision'), false); $$;
revoke execute on function private.prep_publicada() from public, anon;
grant execute on function private.prep_publicada() to authenticated;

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
  values (new.marcado_por, case when new.publicada then 'Revisión confirmada' else 'Sección ocultada' end,
    jsonb_build_object('publicada', old.publicada, 'revisado_por', old.revisado_por, 'revisado_el', old.revisado_el),
    jsonb_build_object('publicada', new.publicada, 'revisado_por', new.revisado_por, 'revisado_el', new.revisado_el));
  return new;
end;
$$;
revoke execute on function private.prep_revision_cambio() from public, anon, authenticated;
drop trigger if exists prep_revision_cambio on public.preparaciones_revision;
create trigger prep_revision_cambio before update on public.preparaciones_revision
  for each row execute function private.prep_revision_cambio();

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
  using ((select private.mi_rol()) = 'admin' or ((select private.mi_rol()) <> '' and (select private.prep_publicada())));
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

insert into public.preparaciones_revision (id) values ('revision') on conflict (id) do nothing;
-- Las preparaciones no están en este repositorio público: se cargan aparte, en Supabase.
