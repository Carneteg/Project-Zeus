-- 300: underlag kan arkiveras, och de fem gamla underlagen för Polymorphic arkiveras.
--
-- Ägarbeslut Tobias 2026-11-12 ("3. Ja", på frågan om de fem gamla underlagen ska arkiveras). De fem är misslyckade
-- uppladdningar av Polymorphic-specifikationen 30–31 oktober (status ofullstandigt, ingen idé). Den sjätte
-- uppladdningen (31 okt 12:33) blev idén och ligger kvar orörd.
--
-- Den här migrationen
--   * lägger kolumnerna arkiverad_at och arkiverad_orsak på zeus_ide_underlag,
--   * låter vakten (110/122) släppa igenom en enda ändring på ett låst underlag: att det arkiveras, en gång, av
--     databasens funktioner, och bara för ett underlag som har fått sitt utfall och inte blev en idé. Allt annat är spärrat som förut, och ett underlag tas fortfarande aldrig bort,
--   * lägger funktionen zeus_ide_underlag_arkivera(uuid, text) för ägaren,
--   * låter vyn zeus_ide_underlag_status visa bara underlag som inte är arkiverade (samma kolumner som förut),
--   * arkiverar de fem underlagen med id, och lägger ett självtest.
-- Filerna i bucketen och raderna i tabellen ligger kvar.
--
-- Återställning: supabase/rollback/300_underlag_arkiv.sql.

do $ordning300$ begin
  if to_regclass('zeus_ide_underlag') is null or to_regprocedure('zeus_ide_underlag_guard()') is null
     or to_regclass('zeus_ide_underlag_status') is null then
    raise exception '300 kräver 110, 122 och 182';
  end if;
end $ordning300$;

alter table zeus_ide_underlag add column if not exists arkiverad_at timestamptz;
alter table zeus_ide_underlag add column if not exists arkiverad_orsak text
  check (arkiverad_orsak is null or length(arkiverad_orsak) between 10 and 500);

-- Vakten från 122, med ett tillägg: ett underlag får arkiveras (arkiverad_at från null till ett värde, med orsak)
-- och inget annat ändras samtidigt. Ett arkiverat underlag ändras aldrig mer.
create or replace function zeus_ide_underlag_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    if coalesce(current_setting('zeus.ide_radera', true), '') = '1' then
      return old;
    end if;
    raise exception 'zeus_spärr: ett underlag tas aldrig bort';
  end if;
  if zeus_request_role() <> '' and coalesce(current_setting('zeus.ideunderlag_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: underlag ändras bara av databasens funktioner';
  end if;
  if tg_op = 'UPDATE' then
    if old.arkiverad_at is not null then
      raise exception 'zeus_spärr: ett arkiverat underlag ändras aldrig';
    end if;
    if new.arkiverad_at is not null then
      if old.status = 'vantar' or old.ide_id is not null then
        raise exception 'zeus_spärr: bara ett underlag som har fått sitt utfall och inte blev en idé arkiveras';
      end if;
      if new.arkiverad_orsak is null
         or (new.sokvag, new.filnamn, new.typ, new.storlek, new.workspace_id, new.created_at, new.anteckning,
             new.status, new.saknas, new.task_id, new.ide_id, new.utkast)
            is distinct from
            (old.sokvag, old.filnamn, old.typ, old.storlek, old.workspace_id, old.created_at, old.anteckning,
             old.status, old.saknas, old.task_id, old.ide_id, old.utkast) then
        raise exception 'zeus_spärr: ett underlag arkiveras med orsak och utan andra ändringar';
      end if;
      new.updated_at := now();
      return new;
    end if;
    if new.arkiverad_orsak is not null then
      raise exception 'zeus_spärr: en arkivorsak sätts bara när underlaget arkiveras';
    end if;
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
revoke execute on function zeus_ide_underlag_guard() from public, anon, authenticated;

-- Ägaren arkiverar ett underlag som har fått sitt utfall och inte blev en idé.
create or replace function zeus_ide_underlag_arkivera(p_underlag uuid, p_orsak text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  u zeus_ide_underlag;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren arkiverar ett underlag';
  end if;
  if length(coalesce(btrim(p_orsak), '')) not between 10 and 500 then
    raise exception 'zeus_spärr: orsaken är 10–500 tecken';
  end if;
  select * into u from zeus_ide_underlag where id = p_underlag for update;
  if u.id is null then
    raise exception 'zeus_spärr: underlaget finns inte';
  end if;
  if u.arkiverad_at is not null then
    return jsonb_build_object('underlag_id', u.id, 'arkiverad', true, 'redan', true);
  end if;
  if u.status = 'vantar' or u.ide_id is not null then
    raise exception 'zeus_spärr: bara ett underlag som har fått sitt utfall och inte blev en idé arkiveras';
  end if;
  perform set_config('zeus.ideunderlag_fn', '1', true);
  update zeus_ide_underlag set arkiverad_at = now(), arkiverad_orsak = btrim(p_orsak) where id = u.id;
  perform set_config('zeus.ideunderlag_fn', '', true);
  return jsonb_build_object('underlag_id', u.id, 'arkiverad', true, 'redan', false);
end $$;
revoke all on function zeus_ide_underlag_arkivera(uuid, text) from public, anon, service_role;
grant execute on function zeus_ide_underlag_arkivera(uuid, text) to authenticated;

-- Vyn från 182, med samma kolumner; arkiverade underlag visas inte.
create or replace view zeus_ide_underlag_status with (security_invoker = true) as
select u.id as underlag_id, u.filnamn, u.typ, u.storlek, u.status, u.saknas, u.ide_id,
       t.status as uppdrag_status,
       case when u.status <> 'vantar' then u.status
            when t.status in ('failed', 'cancelled') then 'misslyckad'
            when t.status = 'completed' then 'utan_ide'
            else 'analyseras' end as lage,
       u.created_at, u.updated_at, u.utkast
  from zeus_ide_underlag u
  left join agent_tasks t on t.id = u.task_id
 where u.arkiverad_at is null;
revoke all on zeus_ide_underlag_status from anon;
grant select on zeus_ide_underlag_status to authenticated;

-- De fem underlagen (ägarbeslut). Bara de som finns, har utfallet ofullstandigt och ingen idé; idempotent.
do $arkiv300$
declare
  n int;
  v_fem uuid[] := array['a19eb85d-8170-4f25-a560-76c0c8b3dd12', '33cdebd8-feaa-4584-9b2d-3c06092179a7',
                        '07b9a511-52b9-4551-869d-c28e5121ac45', '7f1fe1d6-c2e4-4451-adc1-41a631a02778',
                        '734956ec-27c4-4cf0-afd7-649d06863ce8']::uuid[];
begin
  perform set_config('zeus.ideunderlag_fn', '1', true);
  update zeus_ide_underlag
     set arkiverad_at = now(),
         arkiverad_orsak = 'Ägarbeslut Tobias 2026-11-12: misslyckad uppladdning av Polymorphic-specifikationen; den sjätte uppladdningen blev idén (300).'
   where id = any (v_fem)
     and arkiverad_at is null and status = 'ofullstandigt' and ide_id is null;
  get diagnostics n = row_count;
  perform set_config('zeus.ideunderlag_fn', '', true);
  -- Finns underlagen (drift) ska alla fem vara arkiverade efteråt, annars stannar migrationen. En tom databas
  -- (testkedjan) har inga av dem.
  if exists (select 1 from zeus_ide_underlag where id = any (v_fem))
     and (select count(*) from zeus_ide_underlag where id = any (v_fem) and arkiverad_at is not null) <> 5 then
    raise exception '300: alla fem underlag kunde inte arkiveras (ett saknas eller matchar inte längre villkoren)';
  end if;
  raise notice '300: % underlag arkiverade', n;
end $arkiv300$;

-- ================================================================ självtest
-- Fyra delar. Del 1–3 lägger ett eget underlag i en subtransaktion som rullas tillbaka.
create or replace function zeus_selftest_underlag_arkiv_300()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  namn text[] := array[
    '1. ett ofullständigt underlag arkiveras en gång och syns inte i vyn',
    '2. ett arkiverat underlag ändras aldrig och tas aldrig bort',
    '3. arkivering med andra ändringar, utan orsak eller av ett väntande underlag nekas',
    '4. rättigheterna: ägarfunktionen bara för authenticated'];
  utfall boolean[] := array[false, false, false, false];
  fel text[] := array['ej körd', 'ej körd', 'ej körd', 'ej körd'];
  w uuid := (select id from zeus_workspaces where slug = 'zeus');
  u uuid := gen_random_uuid();
  v uuid := gen_random_uuid();
  msg text;
  n int;
begin
  begin
    perform set_config('zeus.ideunderlag_fn', '1', true);
    insert into zeus_ide_underlag (id, workspace_id, sokvag, filnamn, typ, storlek, status)
    values (u, w, gen_random_uuid() || '/sjalvtest300.md', 'sjalvtest300.md', 'md', 10, 'vantar'),
           (v, w, gen_random_uuid() || '/sjalvtest300b.md', 'sjalvtest300b.md', 'md', 10, 'vantar');
    update zeus_ide_underlag set status = 'ofullstandigt', saknas = array['kostnad'] where id = u;
    -- 3: väntande underlag, andra ändringar, utan orsak
    n := 0;
    begin
      update zeus_ide_underlag set arkiverad_at = now(), arkiverad_orsak = 'självtest 300 väntande' where id = v;
    exception when others then
      if sqlerrm like 'zeus_spärr: bara ett underlag som har fått sitt utfall%' then n := n + 1; end if;
    end;
    begin
      update zeus_ide_underlag set arkiverad_at = now(), arkiverad_orsak = 'självtest 300 ändrar', saknas = null where id = u;
    exception when others then
      if sqlerrm like 'zeus_spärr: ett underlag arkiveras med orsak%' then n := n + 1; end if;
    end;
    begin
      update zeus_ide_underlag set arkiverad_at = now() where id = u;
    exception when others then
      if sqlerrm like 'zeus_spärr: ett underlag arkiveras med orsak%' then n := n + 1; end if;
    end;
    begin
      update zeus_ide_underlag set arkiverad_orsak = 'självtest 300 bara orsak' where id = u;
    exception when others then
      if sqlerrm like 'zeus_spärr: en arkivorsak%' then n := n + 1; end if;
    end;
    utfall[3] := n = 4;
    fel[3] := case when n = 4 then 'ok' else n || ' av 4 nekades' end;
    -- 1: arkivera
    update zeus_ide_underlag set arkiverad_at = now(), arkiverad_orsak = 'självtest 300 arkiverar' where id = u;
    utfall[1] := (select arkiverad_at is not null from zeus_ide_underlag where id = u)
                 and not exists (select 1 from zeus_ide_underlag_status where underlag_id = u)
                 and exists (select 1 from zeus_ide_underlag_status where underlag_id = v);
    fel[1] := case when utfall[1] then 'ok' else 'arkiveringen syns inte rätt' end;
    -- 2: låst efter arkivering
    n := 0;
    begin
      update zeus_ide_underlag set arkiverad_at = null, arkiverad_orsak = null where id = u;
    exception when others then
      if sqlerrm like 'zeus_spärr: ett arkiverat underlag%' then n := n + 1; end if;
    end;
    begin
      delete from zeus_ide_underlag where id = u;
    exception when others then
      if sqlerrm like 'zeus_spärr: ett underlag tas aldrig bort%' then n := n + 1; end if;
    end;
    utfall[2] := n = 2;
    fel[2] := case when n = 2 then 'ok' else n || ' av 2 nekades' end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then
      fel[1] := 'avbrutet: ' || sqlerrm;
    end if;
  end;
  perform set_config('zeus.ideunderlag_fn', '', true);
  utfall[4] := has_function_privilege('authenticated', 'zeus_ide_underlag_arkivera(uuid,text)', 'execute')
               and not has_function_privilege('anon', 'zeus_ide_underlag_arkivera(uuid,text)', 'execute')
               and not has_function_privilege('service_role', 'zeus_ide_underlag_arkivera(uuid,text)', 'execute');
  fel[4] := case when utfall[4] then 'ok' else 'rättigheterna stämmer inte' end;
  for i in 1..4 loop
    test := namn[i]; ok := utfall[i]; detalj := fel[i];
    return next;
  end loop;
end $$;
revoke all on function zeus_selftest_underlag_arkiv_300() from public, anon, authenticated, service_role;
