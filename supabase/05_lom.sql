-- Datos de la LOM en esquemas y preparaciones (solo estructura; el contenido vive en la base).
alter table public.esquemas add column if not exists lom text[] not null default '{}';
alter table public.esquemas add column if not exists fuera text[] not null default '{}';
alter table public.preparaciones add column if not exists lom text not null default '';
grant update (lom) on public.preparaciones to authenticated;

-- El dato de la LOM también queda en el historial cuando la jefatura lo cambia.
create or replace function private.prep_cambio()
returns trigger language plpgsql security definer set search_path = ''
as $$
declare t text; a jsonb; d jsonb;
begin
  new.id := old.id; new.via := old.via; new.orden := old.orden; new.farmaco := old.farmaco;
  a := jsonb_build_object('presentacion', old.presentacion, 'pasos', to_jsonb(old.pasos), 'concentracion', old.concentracion, 'dosis', old.dosis, 'avisos', to_jsonb(old.avisos), 'lom', old.lom);
  d := jsonb_build_object('presentacion', new.presentacion, 'pasos', to_jsonb(new.pasos), 'concentracion', new.concentracion, 'dosis', new.dosis, 'avisos', to_jsonb(new.avisos), 'lom', new.lom);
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
