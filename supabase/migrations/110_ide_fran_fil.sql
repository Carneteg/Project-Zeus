-- 110: Egen idé från en fil. Tobias laddar upp ett underlag (txt, md, pdf
-- eller docx) och Zeus agent fyller idékortet; sedan går idén samma väg som
-- alla andra: rådets skills, Domaren, The board och Tobias beslut.
--
--   zeus-ideunderlag           privat bucket; bara ägaren laddar upp och läser
--   zeus_ide_underlag          ett underlag: bara metadata (sökväg, filnamn,
--                              storlek, typ, status); innehållet ligger i bucketen
--   zeus_ide_underlag_status   vyn för Kommandobryggan (bara ägaren)
--   zeus_ide_underlag_skicka   ägarens knapp: underlaget och ett [IDÉUNDERLAG]-uppdrag
--   zeus_ide_underlag_ofullstandigt   agenten hittade inte belägg: bara fältnamn sparas
--   zeus_ide_skapa             073/075 plus ett pågående [IDÉUNDERLAG]-uppdrag som källa
--
-- Kortkravet (zeus_ide_kort_fel) är oförändrat: utan belagd efterfrågan med
-- url blir det ingen idé. Uppdragets mål bär bara underlagets id, aldrig
-- filens innehåll. Inget tas bort och inget skrivs över.

-- ================================================================ bucketen

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('zeus-ideunderlag', 'zeus-ideunderlag', false, 10485760,
        array['text/plain', 'text/markdown', 'application/pdf',
              'application/vnd.openxmlformats-officedocument.wordprocessingml.document'])
on conflict (id) do nothing;

-- Bara ägaren laddar upp och läser. Ingen ändrar eller tar bort via API:t;
-- workern läser med sin egen nyckel.
create policy zeus_ideunderlag_agare_laddar_upp on storage.objects for insert to authenticated
  with check (bucket_id = 'zeus-ideunderlag' and public.is_admin());
create policy zeus_ideunderlag_agare_laser on storage.objects for select to authenticated
  using (bucket_id = 'zeus-ideunderlag' and public.is_admin());

-- ================================================================ underlaget

create table zeus_ide_underlag (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references zeus_workspaces (id),
  sokvag text not null unique
    check (sokvag ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[A-Za-z0-9][A-Za-z0-9._-]{0,199}$'),
  filnamn text not null check (length(filnamn) between 1 and 200),
  typ text not null check (typ in ('txt', 'md', 'pdf', 'docx')),
  storlek bigint not null check (storlek between 1 and 10485760),
  anteckning text check (length(anteckning) <= 500),
  status text not null default 'vantar' check (status in ('vantar', 'ide_skapad', 'ofullstandigt')),
  saknas text[] check (saknas <@ array['titel', 'problem', 'malgrupp', 'efterfragan', 'konkurrenter',
                                       'intaktsmodell', 'kostnad', 'risker', 'stoppvillkor']),
  task_id uuid unique references agent_tasks (id),
  ide_id uuid unique references zeus_ideer (id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index zeus_ide_underlag_tid on zeus_ide_underlag (created_at desc);

comment on table zeus_ide_underlag is
  'Ett underlag för en egen idé (110). Bara metadata; filen ligger i bucketen zeus-ideunderlag. Skapas och ändras bara av databasens funktioner.';

create or replace function zeus_ide_underlag_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: ett underlag tas aldrig bort';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.ideunderlag_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: underlag ändras bara av databasens funktioner';
  end if;
  if tg_op = 'UPDATE' then
    if (new.sokvag, new.filnamn, new.typ, new.storlek, new.workspace_id, new.created_at)
       is distinct from (old.sokvag, old.filnamn, old.typ, old.storlek, old.workspace_id, old.created_at)
       or (old.task_id is not null and new.task_id is distinct from old.task_id)
       or (old.ide_id is not null and new.ide_id is distinct from old.ide_id) then
      raise exception 'zeus_spärr: ett underlags fil, uppdrag och idé ändras aldrig';
    end if;
    if old.status <> 'vantar' then
      raise exception 'zeus_spärr: ett underlag är låst när det har fått sitt utfall';
    end if;
    new.updated_at := now();
  end if;
  return coalesce(new, old);
end $$;

create trigger zeus_ide_underlag_guard before insert or update or delete on zeus_ide_underlag
  for each row execute function zeus_ide_underlag_guard();

-- Märkningen [IDÉUNDERLAG] används bara av uppdrag som databasen skapar.
create or replace function zeus_uppdrag_ideunderlag_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if new.goal !~ '\[IDÉUNDERLAG\]' then
    return new;
  end if;
  if tg_op = 'UPDATE' then
    if old.goal !~ '\[IDÉUNDERLAG\]' then
      raise exception 'zeus_spärr: märkningen [IDÉUNDERLAG] används bara av uppdrag för ett underlag';
    end if;
    return new;
  end if;
  if coalesce(current_setting('zeus.ideunderlag_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: märkningen [IDÉUNDERLAG] används bara av uppdrag för ett underlag';
  end if;
  return new;
end $$;

create trigger zeus_uppdrag_ideunderlag_guard before insert or update on agent_tasks
  for each row execute function zeus_uppdrag_ideunderlag_guard();

alter table zeus_ide_underlag enable row level security;
create policy zeus_ide_underlag_agare on zeus_ide_underlag for select to authenticated using (public.is_admin());
revoke all on zeus_ide_underlag from anon;
revoke insert, update, delete, truncate on zeus_ide_underlag from authenticated, service_role;
grant select on zeus_ide_underlag to authenticated, service_role;

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('ide.underlag_per_dygn', '5', '5', 'heltal', 0, 20, null, 'underlag',
   'Högst så här många uppladdade idéunderlag per dygn (110). 0 stänger uppladdningen. Varje underlag blir ett uppdrag för agenten.');

-- ================================================================ vyn

create view zeus_ide_underlag_status with (security_invoker = true) as
select u.id as underlag_id, u.filnamn, u.typ, u.storlek, u.status, u.saknas, u.ide_id,
       t.status as uppdrag_status,
       case
         when u.status <> 'vantar' then u.status
         when t.status in ('failed', 'cancelled') then 'misslyckad'
         when t.status = 'completed' then 'utan_ide'
         else 'analyseras'
       end as lage,
       u.created_at, u.updated_at
from zeus_ide_underlag u
left join agent_tasks t on t.id = u.task_id;

revoke all on zeus_ide_underlag_status from anon;
grant select on zeus_ide_underlag_status to authenticated;

-- ================================================================ ägarens knapp

create or replace function zeus_ide_underlag_skicka(p_sokvag text, p_anteckning text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  o record;
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_filnamn text;
  v_typ text;
  v_mime text;
  v_vantad text;
  v_storlek bigint;
  v_id uuid;
  v_task uuid;
  per_dygn int := (zeus_installning('ide.underlag_per_dygn') #>> '{}')::int;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren lämnar ett underlag';
  end if;
  if (zeus_installning('nodstopp') #>> '{}')::boolean is true then
    raise exception 'zeus_spärr: nödstoppet är på; inga nya uppdrag';
  end if;
  if coalesce(p_sokvag, '') !~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[A-Za-z0-9][A-Za-z0-9._-]{0,199}$' then
    raise exception 'zeus_spärr: sökvägen ska vara <uuid>/<filnamn> med bara a–z, 0–9, punkt, bindestreck och understreck';
  end if;
  if length(coalesce(p_anteckning, '')) > 500 then
    raise exception 'zeus_spärr: anteckningen är högst 500 tecken';
  end if;
  select name, metadata into o from storage.objects where bucket_id = 'zeus-ideunderlag' and name = p_sokvag;
  if not found then
    raise exception 'zeus_spärr: filen finns inte i zeus-ideunderlag';
  end if;
  v_filnamn := split_part(p_sokvag, '/', 2);
  v_typ := lower(substring(v_filnamn from '\.([A-Za-z]+)$'));
  v_mime := lower(split_part(coalesce(o.metadata ->> 'mimetype', ''), ';', 1));
  v_storlek := coalesce((o.metadata ->> 'size')::bigint, 0);
  if v_typ is null or v_typ not in ('txt', 'md', 'pdf', 'docx') then
    raise exception 'zeus_spärr: bara txt, md, pdf och docx';
  end if;
  v_vantad := case v_typ when 'txt' then 'text/plain' when 'md' then 'text/markdown'
                         when 'pdf' then 'application/pdf'
                         else 'application/vnd.openxmlformats-officedocument.wordprocessingml.document' end;
  if v_mime <> v_vantad and not (v_typ = 'md' and v_mime = 'text/plain') then
    raise exception 'zeus_spärr: filtypen stämmer inte med filändelsen';
  end if;
  if v_storlek < 1 or v_storlek > 10485760 then
    raise exception 'zeus_spärr: filen ska vara 1 byte till 10 MB';
  end if;
  if exists (select 1 from zeus_ide_underlag where sokvag = p_sokvag) then
    raise exception 'zeus_spärr: filen är redan lämnad';
  end if;
  if (select count(*) from zeus_ide_underlag where created_at > now() - interval '24 hours') >= per_dygn then
    raise exception 'zeus_spärr: dygnets tak för underlag (%) är nått (ide.underlag_per_dygn)', per_dygn;
  end if;
  perform set_config('zeus.ideunderlag_fn', '1', true);
  insert into zeus_ide_underlag (workspace_id, sokvag, filnamn, typ, storlek, anteckning)
  values (v_ws, p_sokvag, v_filnamn, v_typ, v_storlek, nullif(btrim(p_anteckning), ''))
  returning id into v_id;
  insert into agent_tasks (goal, workspace_id, source)
  values ('[TEXTLÄGE] [IDÉUNDERLAG] ' || v_id || ' Tobias har lämnat ett underlag för en egen affärsidé. '
          || 'Underlaget står efter målet. Fyll idékortet och lämna in det med idea_submit. Ta varje fält ur underlaget '
          || 'eller ur egen sökning på webben; hitta aldrig på efterfrågan, kunder eller siffror. Belagd efterfrågan kräver '
          || 'källor som du faktiskt har sett, med url. Hittar du inte belägg för ett fält: anropa idea_incomplete med de '
          || 'fält som saknas i stället. Inget byggs, publiceras eller skickas.',
          v_ws, 'ide_underlag')
  returning id into v_task;
  update zeus_ide_underlag set task_id = v_task where id = v_id;
  perform set_config('zeus.ideunderlag_fn', '', true);
  return jsonb_build_object('underlag_id', v_id, 'task_id', v_task, 'status', 'vantar');
end $$;

-- ================================================================ agenten hittade inte belägg

create or replace function zeus_ide_underlag_ofullstandigt(p_task uuid, p_saknas text[])
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  t agent_tasks;
  v_id uuid;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara exekveraren rapporterar ett ofullständigt underlag';
  end if;
  select * into t from agent_tasks where id = p_task;
  if not found or t.status not in ('claimed', 'running') or t.goal !~ '\[IDÉUNDERLAG\]' then
    raise exception 'zeus_spärr: bara ett pågående uppdrag för ett underlag';
  end if;
  if coalesce(cardinality(p_saknas), 0) = 0
     or not (p_saknas <@ array['titel', 'problem', 'malgrupp', 'efterfragan', 'konkurrenter',
                               'intaktsmodell', 'kostnad', 'risker', 'stoppvillkor']) then
    raise exception 'zeus_spärr: ange de fält som saknas, bara fältnamn';
  end if;
  select id into v_id from zeus_ide_underlag where task_id = p_task and status = 'vantar';
  if v_id is null then
    raise exception 'zeus_spärr: underlaget har redan sitt utfall';
  end if;
  perform set_config('zeus.ideunderlag_fn', '1', true);
  update zeus_ide_underlag set status = 'ofullstandigt',
         saknas = (select array_agg(distinct s order by s) from unnest(p_saknas) s)
   where id = v_id;
  perform set_config('zeus.ideunderlag_fn', '', true);
  return jsonb_build_object('underlag_id', v_id, 'status', 'ofullstandigt');
end $$;

-- ================================================================ zeus_ide_skapa

-- 075 med en källa till: ett pågående [IDÉUNDERLAG]-uppdrag. Idén blir
-- Tobias (kalla tobias), räknas inte mot veckans tak och kopplas till underlaget.
create or replace function zeus_ide_skapa(p_titel text, p_kort jsonb, p_bevakning_task uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_titel text := btrim(coalesce(p_titel, ''));
  fel text := zeus_ide_kort_fel(p_kort);
  t agent_tasks;
  v_ws uuid;
  v_kalla text;
  v_id uuid;
  v_rad uuid;
  v_underlag uuid;
  per_vecka int := (zeus_installning('ide.per_vecka') #>> '{}')::int;
  per_dag int := (zeus_installning('ide.github_per_dag') #>> '{}')::int;
  idag date := (now() at time zone 'Europe/Stockholm')::date;
begin
  if p_bevakning_task is null then
    if not public.is_admin() then
      raise exception 'zeus_spärr: bara ägaren eller veckobevakningen lägger en idé';
    end if;
    v_kalla := 'tobias';
    v_ws := (select id from zeus_workspaces where slug = 'zeus');
  else
    if zeus_request_role() not in ('service_role', '') then
      raise exception 'zeus_spärr: bara exekveraren rapporterar bevakningens idéer';
    end if;
    select * into t from agent_tasks where id = p_bevakning_task;
    if found and t.status in ('claimed', 'running') and t.goal ~ '\[IDÉUNDERLAG\]' then
      select id into v_underlag from zeus_ide_underlag where task_id = t.id and status = 'vantar';
      if v_underlag is null then
        raise exception 'zeus_spärr: underlaget har redan sitt utfall';
      end if;
      v_kalla := 'tobias';
      v_ws := t.workspace_id;
    elsif not found or t.status not in ('claimed', 'running') or t.goal !~ '\[IDÉBEVAKNING\]' or t.schedule_id is null then
      raise exception 'zeus_spärr: idéer från bevakningen kommer bara från ett pågående bevakningsuppdrag';
    else
      v_ws := t.workspace_id;
      if t.goal ~ '\[GITHUB\]' then
        v_kalla := 'github';
        if fel is null then fel := zeus_ide_github_fel(p_kort); end if;
        if (select count(*) from zeus_ideer where kalla = 'github'
              and (created_at at time zone 'Europe/Stockholm')::date = idag) >= per_dag then
          raise exception 'zeus_spärr: dagens tak för GitHub-idéer (%) är nått (ide.github_per_dag)', per_dag;
        end if;
        if fel is null and exists (select 1 from zeus_ideer where kalla = 'github'
              and lower(rtrim(kort #>> '{github,repo}', '/')) = lower(rtrim(p_kort #>> '{github,repo}', '/'))
              and created_at > now() - interval '90 days') then
          raise exception 'zeus_spärr: repot föreslogs redan de senaste 90 dagarna';
        end if;
      else
        v_kalla := 'bevakning';
        if (select count(*) from zeus_ideer where kalla = 'bevakning'
              and created_at > now() - interval '7 days') >= per_vecka then
          raise exception 'zeus_spärr: veckans tak för idéer (%) är nått (ide.per_vecka)', per_vecka;
        end if;
      end if;
    end if;
  end if;
  if length(v_titel) < 3 or length(v_titel) > 200 then
    raise exception 'zeus_spärr: titeln ska vara 3–200 tecken';
  end if;
  if fel is not null then
    raise exception 'zeus_spärr: %', fel;
  end if;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, bevakning_task_id)
  values (v_ws, v_titel, p_kort, v_kalla, p_bevakning_task)
  returning id into v_id;
  perform set_config('zeus.ide_fn', '', true);
  if v_underlag is not null then
    perform set_config('zeus.ideunderlag_fn', '1', true);
    update zeus_ide_underlag set status = 'ide_skapad', ide_id = v_id where id = v_underlag;
    perform set_config('zeus.ideunderlag_fn', '', true);
  end if;
  v_rad := zeus_ide_rad_starta(v_id);
  return jsonb_build_object('ide_id', v_id, 'rad_id', v_rad, 'status', 'analys');
end $$;

-- ================================================================ rättigheter

revoke execute on function zeus_ide_underlag_guard() from public, anon, authenticated;
revoke execute on function zeus_uppdrag_ideunderlag_guard() from public, anon, authenticated;
revoke execute on function zeus_ide_underlag_skicka(text, text) from public, anon, service_role;
grant execute on function zeus_ide_underlag_skicka(text, text) to authenticated;
revoke execute on function zeus_ide_underlag_ofullstandigt(uuid, text[]) from public, anon, authenticated;
grant execute on function zeus_ide_underlag_ofullstandigt(uuid, text[]) to service_role;
revoke execute on function zeus_ide_skapa(text, jsonb, uuid) from public, anon;
grant execute on function zeus_ide_skapa(text, jsonb, uuid) to authenticated, service_role;
