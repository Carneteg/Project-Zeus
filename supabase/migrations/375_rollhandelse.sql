-- 375: roll-loggen (byggplanen C11). En gemensam logg, zeus_rollhandelse, där varje roll i ett projekt (pm, em,
-- utvecklare, qa, granskare, drift, ekonomi) skriver vad den gör, varför, i vilket läge, med belägg och nästa steg.
-- Kommandobryggan (K6) läser texten ordagrant per projekt; ett tomt belägg eller nästa steg visas där som "Inget just nu".
-- Ägaren 2026-11-28 (AGARBESLUT, rollagenter): varje projekt har en egen eller delad arbetsgrupp, så varje rad bär
-- projekt_id, och en roll läser bara sitt projekts rader. Utformningen är planens (rollagenter per projekt, punkt 1).
--
-- 375 gör:
--   1. Tabellen zeus_rollhandelse: id, projekt_id (board_projects, krävs), roll, vad, varfor, status (planerad, pagar,
--      klar, hinder), belagg, nasta_steg, tid och kalla (roll, byggorder, granskning, rokprov: vem som skrev raden).
--      vad och varfor krävs; vad, varfor, belagg och nasta_steg har högst 200 tecken och är aldrig bara blanksteg.
--      Raderna läggs bara till: de ändras aldrig och tas bort bara med sitt projekt (on delete cascade). RLS: ägaren
--      (is_admin, Kommandobryggan som authenticated) och service_role läser; ingen API-roll skriver direkt.
--   2. zeus_rollhandelse_skriv(projekt, roll, vad, varfor, status, belagg, nasta_steg) returns bigint: den enda vägen
--      för en roll. Nekar (zeus_spärr: 375) en rad utan vad eller varför, ett fält över 200 tecken, en okänd roll eller
--      status och ett okänt projekt. Texten sparas ordagrant. Bara service_role (rollerna kör i molnet) får köra den.
--   3. Befintligt arbete skriver sina rader själv, med triggrar efter ändringen (inga modellanrop, ingen ny cron):
--        - zeus_byggorder, ny order och varje ny status: planerad (em, planerad), byggs (utvecklare, pagar), granskas
--          (utvecklare, klar), godkand (em, klar), underkand och stoppad (em, hinder, med orderns utfall som varför);
--        - zeus_granskningar, ny granskning: granskare, klar om godkänd annars hinder, sammanfattningen som varför;
--          projektet är orderns för uppdraget, annars uppdragets; en granskning utan projekt ger ingen rad;
--        - zeus_rokprov, nytt prov, nytt steg och avslut: qa, pagar under provet, klar eller hinder vid avslut.
--      Text ur raderna (titel, mål, utfall, sammanfattning, hinder) skrivs med blanksteg hopslagna och kortas till 200
--      tecken (med …). Ett fel i loggskrivningen fäller aldrig ändringen som utlöste den: triggern fångar felet,
--      skriver en varning och släpper ändringen (samma mönster som 189:s zeus_byggorder_ny_valj).
--      Låset på projektet: inserten tar FOR KEY SHARE på board_projects-raden via den främmande nyckeln, och 19 funktioner
--      (bland dem zeus_sjalvandring_angra) tar board_projects ... FOR UPDATE. Inne i felfångsten, före inserten, tar triggern
--      därför låset själv med NOWAIT: håller en annan session projektraden FOR UPDATE blir det en varning och ingen rad,
--      och triggern väntar aldrig (inget dödläge med en session som håller projektet och väntar på ordern).
--   Rensning: en rad i zeus_rollhandelse ändras aldrig och tas bort bara med sitt projekt. Fritext som har kommit in från
--      en granskning eller ett rökprov (sammanfattning, hinder, utfall) och som inte får stå kvar rensas inte av 375; det
--      görs för hand av postgres i en egen transaktion: spärrtriggern (zeus_rollhandelse_guard) stängs av för den raden
--      (alter table public.zeus_rollhandelse disable trigger zeus_rollhandelse_guard; delete ... where id = ...; enable
--      trigger), med ägarens beslut. Källraden i zeus_granskningar eller zeus_rokprov rensas för sig. 375 bygger ingen rensning.
--   4. zeus_selftest_rollhandelse_375(): 7 delar på egna fixturer, rullas tillbaka; ingen API-roll kör den. Det beror
--      inte på vad som redan finns i basen (egna projekt, och bara egna rader räknas). Ingen funktionskälla nämner
--      projektets namn: 071:s zeus_selftest_elpris_bort kräver att ordet inte står i någon funktion i public.
-- Ägare postgres, security definer (utom zeus_rollhandelse_kort och självtestet, som byter roll för läsprovet och därför
-- är security invoker), search_path public, pg_temp (pg_temp sist, så att en tillfällig tabell aldrig skuggar en
-- riktig). Inga nya inställningar eller cron. Inga befintliga funktioner,
-- vyer eller triggrar ersätts; nya triggrar läggs på zeus_byggorder (två), zeus_granskningar och zeus_rokprov.
-- Advisors (security): oförändrat. Tabellen har RLS och en policy (inte rls_enabled_no_policy); ingen ny security
-- definer-funktion kan köras av authenticated eller anon (inte authenticated_security_definer_function_executable);
-- alla har search_path. Se driftordningen i STATUS.json.
-- Driftordning: kräver 081, 085, 185 och 343 (i drift), och basens board_projects, agent_tasks och is_admin().
-- Oberoende av migrationer som inte är i drift.
-- Självtest: select * from zeus_selftest_rollhandelse_375(); Prov: tests/db/rollogg_375.sh och
-- tests/test_migration_375.py. Återställning: supabase/rollback/375_rollhandelse.sql.

-- ================================================================ kontroll överst, innan något ändras
do $kalla375$
declare
  r record;
begin
  if to_regclass('public.board_projects') is null or to_regclass('public.agent_tasks') is null
     or to_regclass('public.zeus_byggorder') is null or to_regclass('public.zeus_granskningar') is null
     or to_regclass('public.zeus_rokprov') is null or to_regprocedure('public.is_admin()') is null then
    raise exception 'zeus_spärr: 375 kräver 081, 085, 185 och 343 och basens board_projects, agent_tasks och is_admin(). Ingenting ändrat.';
  end if;
  -- Kolumnerna som triggrarna läser.
  if (select count(*) from pg_attribute a where not a.attisdropped and a.attnum > 0
        and (a.attrelid::regclass::text, a.attname, format_type(a.atttypid, a.atttypmod)) in (
          ('zeus_byggorder', 'id', 'uuid'), ('zeus_byggorder', 'project_id', 'uuid'), ('zeus_byggorder', 'del_nr', 'integer'),
          ('zeus_byggorder', 'titel', 'text'), ('zeus_byggorder', 'mal', 'text'), ('zeus_byggorder', 'status', 'text'),
          ('zeus_byggorder', 'utfall', 'text'), ('zeus_byggorder', 'task_id', 'uuid'), ('zeus_byggorder', 'pr_nummer', 'integer'),
          ('zeus_byggorder', 'head_sha', 'text'), ('zeus_byggorder', 'created_at', 'timestamp with time zone'),
          ('zeus_granskningar', 'id', 'uuid'), ('zeus_granskningar', 'task_id', 'uuid'), ('zeus_granskningar', 'typ', 'text'),
          ('zeus_granskningar', 'commit_sha', 'text'), ('zeus_granskningar', 'utlatande', 'text'),
          ('zeus_granskningar', 'sammanfattning', 'text'), ('zeus_granskningar', 'godkand', 'boolean'),
          ('zeus_rokprov', 'natt', 'date'), ('zeus_rokprov', 'project_id', 'uuid'), ('zeus_rokprov', 'order_id', 'uuid'),
          ('zeus_rokprov', 'steg', 'text'), ('zeus_rokprov', 'avslut', 'text'), ('zeus_rokprov', 'hinder', 'text'),
          ('agent_tasks', 'id', 'uuid'), ('agent_tasks', 'projekt_id', 'uuid'), ('agent_tasks', 'board_project_id', 'uuid'))) <> 27 then
    raise exception 'zeus_spärr: 375: zeus_byggorder, zeus_granskningar, zeus_rokprov eller agent_tasks har inte väntad form. Ingenting ändrat.';
  end if;
  -- En befintlig zeus_rollhandelse godtas bara i 375:s form, så att filen kan köras igen.
  if to_regclass('public.zeus_rollhandelse') is not null
     and (select string_agg(a.attname || ' ' || format_type(a.atttypid, a.atttypmod) || case when a.attnotnull then ' nn' else '' end,
                            ',' order by a.attnum)
            from pg_attribute a where a.attrelid = to_regclass('public.zeus_rollhandelse') and a.attnum > 0 and not a.attisdropped)
        is distinct from 'id bigint nn,projekt_id uuid nn,roll text nn,vad text nn,varfor text nn,status text nn,belagg text,nasta_steg text,tid timestamp with time zone nn,kalla text nn' then
    raise exception 'zeus_spärr: 375: zeus_rollhandelse finns redan med en annan form. Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_rollhandelse_kort(text)', '7c8f2ef624f38f05a575dd1d32f44af6'),
      ('public.zeus_rollhandelse_lagg(uuid,text,text,text,text,text,text,text)', 'a7408f5710ea4f18cb210b21741f4656'),
      ('public.zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)', '86cf6bc66c518ba1a5fc8fa995437fdc'),
      ('public.zeus_rollhandelse_guard()', '05dff56e2c16c1366e4bf9d1b048f17a'),
      ('public.zeus_rollhandelse_fran_byggorder()', '5f7aeb2487e53db62a6c6f9646853a5b'),
      ('public.zeus_rollhandelse_fran_granskning()', 'd7471023401daba92597e37e2411c65c'),
      ('public.zeus_rollhandelse_fran_rokprov()', '0acf330033614a34e6ce8be20ee76c82'),
      ('public.zeus_selftest_rollhandelse_375()', '69734f541e95de73e388fbc3e551c8e1')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: 375: % finns redan med en annan källa. Ingenting ändrat.', r.fn;
    end if;
  end loop;
  for r in select t.tgname, t.tgrelid::regclass::text as tabell from pg_trigger t
            where not t.tgisinternal and t.tgname like 'zeus_rollhandelse%'
              and (t.tgrelid::regclass::text, t.tgname) not in (('zeus_rollhandelse', 'zeus_rollhandelse_guard'),
                ('zeus_rollhandelse', 'zeus_rollhandelse_guard_truncate'), ('zeus_byggorder', 'zeus_rollhandelse_byggorder_ny'),
                ('zeus_byggorder', 'zeus_rollhandelse_byggorder_status'), ('zeus_granskningar', 'zeus_rollhandelse_granskning'),
                ('zeus_rokprov', 'zeus_rollhandelse_rokprov')) loop
    raise exception 'zeus_spärr: 375: en okänd trigger % på % finns redan. Ingenting ändrat.', r.tgname, r.tabell;
  end loop;
end $kalla375$;

-- ================================================================ 1. tabellen
create table if not exists public.zeus_rollhandelse (
  id bigint generated always as identity primary key,
  projekt_id uuid not null references public.board_projects(id) on delete cascade,
  roll text not null check (roll in ('pm', 'em', 'utvecklare', 'qa', 'granskare', 'drift', 'ekonomi')),
  vad text not null check (char_length(vad) <= 200 and btrim(vad) <> ''),
  varfor text not null check (char_length(varfor) <= 200 and btrim(varfor) <> ''),
  status text not null check (status in ('planerad', 'pagar', 'klar', 'hinder')),
  belagg text check (belagg is null or (char_length(belagg) <= 200 and btrim(belagg) <> '')),
  nasta_steg text check (nasta_steg is null or (char_length(nasta_steg) <= 200 and btrim(nasta_steg) <> '')),
  tid timestamptz not null default now(),
  kalla text not null check (kalla in ('roll', 'byggorder', 'granskning', 'rokprov'))
);
comment on table public.zeus_rollhandelse is
  '375: roll-loggen. En rad per händelse för en roll i ett projekt: vad, varför, status, belägg och nästa steg (högst 200 tecken per fält). Skrivs bara med zeus_rollhandelse_skriv eller av triggrarna på byggorder, granskningar och rökprov; ändras aldrig.';
create index if not exists zeus_rollhandelse_projekt_tid on public.zeus_rollhandelse (projekt_id, tid desc, id desc);
alter table public.zeus_rollhandelse enable row level security;
revoke all on table public.zeus_rollhandelse from public, anon, authenticated, service_role;
grant select on table public.zeus_rollhandelse to authenticated, service_role;
do $pol375$
begin
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'zeus_rollhandelse'
                   and policyname = 'zeus_rollhandelse_agare') then
    create policy zeus_rollhandelse_agare on public.zeus_rollhandelse for select to authenticated using (public.is_admin());
  end if;
end $pol375$;

-- Raderna läggs bara till, med flaggan som zeus_rollhandelse_lagg sätter; de ändras aldrig och tas bort bara när
-- projektet tas bort (on delete cascade: då finns projektraden inte längre).
create or replace function public.zeus_rollhandelse_guard()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_op = 'INSERT' then
    if coalesce(current_setting('zeus.rollhandelse_fn', true), '') <> '1' then
      raise exception 'zeus_spärr: 375: roll-loggen skrivs bara med zeus_rollhandelse_skriv';
    end if;
    return new;
  end if;
  if tg_op = 'DELETE' and not exists (select 1 from board_projects p where p.id = old.projekt_id) then
    return old;
  end if;
  raise exception 'zeus_spärr: 375: en rad i roll-loggen ändras eller tas aldrig bort';
end $$;
revoke all on function public.zeus_rollhandelse_guard() from public, anon, authenticated, service_role;
create or replace trigger zeus_rollhandelse_guard before insert or update or delete on public.zeus_rollhandelse
  for each row execute function public.zeus_rollhandelse_guard();
create or replace trigger zeus_rollhandelse_guard_truncate before truncate on public.zeus_rollhandelse
  for each statement execute function public.zeus_rollhandelse_guard();

-- ================================================================ 2. skrivvägarna
-- Text ur en rad: blanksteg hopslagna, högst 200 tecken (199 och …); tomt blir null.
create or replace function public.zeus_rollhandelse_kort(p text)
returns text language sql immutable set search_path = public, pg_temp as $$
  select case when t is null or t = '' then null when char_length(t) <= 200 then t else left(t, 199) || '…' end
    from (select btrim(regexp_replace(p, '\s+', ' ', 'g')) as t) x
$$;
revoke all on function public.zeus_rollhandelse_kort(text) from public, anon, authenticated, service_role;

-- Den enda inserten. Ingen API-roll kör den; skriv och triggrarna anropar den.
create or replace function public.zeus_rollhandelse_lagg(p_projekt_id uuid, p_roll text, p_vad text, p_varfor text,
  p_status text, p_belagg text, p_nasta_steg text, p_kalla text)
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_id bigint;
begin
  perform set_config('zeus.rollhandelse_fn', '1', true);
  insert into zeus_rollhandelse (projekt_id, roll, vad, varfor, status, belagg, nasta_steg, kalla)
  values (p_projekt_id, p_roll, p_vad, p_varfor, p_status, p_belagg, p_nasta_steg, p_kalla)
  returning id into v_id;
  perform set_config('zeus.rollhandelse_fn', '', true);
  return v_id;
exception when others then
  perform set_config('zeus.rollhandelse_fn', '', true);
  raise;
end $$;
revoke all on function public.zeus_rollhandelse_lagg(uuid, text, text, text, text, text, text, text)
  from public, anon, authenticated, service_role;

-- Rollernas väg: kräver vad och varför, högst 200 tecken per fält; sparar texten ordagrant.
create or replace function public.zeus_rollhandelse_skriv(p_projekt_id uuid, p_roll text, p_vad text, p_varfor text,
  p_status text, p_belagg text default null, p_nasta_steg text default null)
returns bigint language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if p_vad is null or btrim(p_vad) = '' then
    raise exception 'zeus_spärr: 375: raden saknar vad';
  end if;
  if p_varfor is null or btrim(p_varfor) = '' then
    raise exception 'zeus_spärr: 375: raden saknar varför';
  end if;
  if char_length(p_vad) > 200 then raise exception 'zeus_spärr: 375: vad har mer än 200 tecken (%)', char_length(p_vad); end if;
  if char_length(p_varfor) > 200 then raise exception 'zeus_spärr: 375: varför har mer än 200 tecken (%)', char_length(p_varfor); end if;
  if char_length(p_belagg) > 200 then raise exception 'zeus_spärr: 375: belägg har mer än 200 tecken (%)', char_length(p_belagg); end if;
  if char_length(p_nasta_steg) > 200 then
    raise exception 'zeus_spärr: 375: nästa steg har mer än 200 tecken (%)', char_length(p_nasta_steg);
  end if;
  if p_belagg is not null and btrim(p_belagg) = '' or p_nasta_steg is not null and btrim(p_nasta_steg) = '' then
    raise exception 'zeus_spärr: 375: belägg och nästa steg är text eller tomma (null), aldrig bara blanksteg';
  end if;
  if p_roll is null or p_roll not in ('pm', 'em', 'utvecklare', 'qa', 'granskare', 'drift', 'ekonomi') then
    raise exception 'zeus_spärr: 375: okänd roll %', coalesce(p_roll, 'null');
  end if;
  if p_status is null or p_status not in ('planerad', 'pagar', 'klar', 'hinder') then
    raise exception 'zeus_spärr: 375: okänd status % (planerad, pagar, klar eller hinder)', coalesce(p_status, 'null');
  end if;
  if p_projekt_id is null or not exists (select 1 from board_projects p where p.id = p_projekt_id) then
    raise exception 'zeus_spärr: 375: okänt projekt %', coalesce(p_projekt_id::text, 'null');
  end if;
  return zeus_rollhandelse_lagg(p_projekt_id, p_roll, p_vad, p_varfor, p_status, p_belagg, p_nasta_steg, 'roll');
end $$;
revoke all on function public.zeus_rollhandelse_skriv(uuid, text, text, text, text, text, text)
  from public, anon, authenticated, service_role;
grant execute on function public.zeus_rollhandelse_skriv(uuid, text, text, text, text, text, text) to service_role;

-- ================================================================ 3. triggrarna (fel i loggen fäller aldrig ändringen)
create or replace function public.zeus_rollhandelse_fran_byggorder()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  s text := new.status;
begin
  if tg_op = 'UPDATE' and old.status is not distinct from new.status then
    return null;
  end if;
  begin
    perform 1 from board_projects where id = new.project_id for key share nowait;
    perform zeus_rollhandelse_lagg(new.project_id,
      case when s in ('byggs', 'granskas') then 'utvecklare' else 'em' end,
      zeus_rollhandelse_kort(case s
        when 'planerad' then 'Planerade del ' || new.del_nr || ': ' || new.titel
        when 'byggs' then 'Bygger del ' || new.del_nr || ': ' || new.titel
        when 'granskas' then 'Lämnade del ' || new.del_nr || ' till granskning: ' || new.titel
        when 'godkand' then 'Del ' || new.del_nr || ' är godkänd: ' || new.titel
        when 'underkand' then 'Del ' || new.del_nr || ' underkändes: ' || new.titel
        when 'stoppad' then 'Del ' || new.del_nr || ' stoppades: ' || new.titel
        else 'Del ' || new.del_nr || ' har status ' || coalesce(s, 'okänd') || ': ' || new.titel end),
      coalesce(zeus_rollhandelse_kort(case s
        when 'planerad' then 'Byggplanens del ' || new.del_nr || ' ska uppfylla: ' || new.mal
        when 'byggs' then 'Ordern är nästa del i projektets byggplan.'
        when 'granskas' then 'Ändringen ska bedömas innan den mergas.'
        when 'godkand' then coalesce(new.utfall, 'Granskningen godkände ändringen.')
        when 'underkand' then coalesce(new.utfall, 'Granskningen underkände ändringen.')
        when 'stoppad' then coalesce(new.utfall, 'Ordern stoppades.')
        else coalesce(new.utfall, 'Orderns status ändrades.') end), 'Orderns status ändrades.'),
      case s when 'planerad' then 'planerad' when 'byggs' then 'pagar' when 'granskas' then 'klar' when 'godkand' then 'klar'
             when 'underkand' then 'hinder' when 'stoppad' then 'hinder' else 'pagar' end,
      zeus_rollhandelse_kort(case when new.pr_nummer is not null
        then 'PR #' || new.pr_nummer || coalesce(', commit ' || new.head_sha, '') || ', byggorder ' || new.id
        else 'byggorder ' || new.id end),
      case s when 'planerad' then 'Utvecklaren bygger del ' || new.del_nr || '.'
             when 'byggs' then 'Lämna en PR för granskning.'
             when 'granskas' then 'Granskaren bedömer ändringen.'
             when 'godkand' then 'Nästa del i byggplanen.'
             when 'underkand' then 'Ett nytt försök planeras.'
             when 'stoppad' then 'Projektledaren planerar om.'
             else null end,
      'byggorder');
  exception when others then
    raise warning 'zeus_rollhandelse (375): ingen rad för byggorder %: %', new.id, sqlerrm;
  end;
  return null;
end $$;
revoke all on function public.zeus_rollhandelse_fran_byggorder() from public, anon, authenticated, service_role;
create or replace trigger zeus_rollhandelse_byggorder_ny after insert on public.zeus_byggorder
  for each row execute function public.zeus_rollhandelse_fran_byggorder();
create or replace trigger zeus_rollhandelse_byggorder_status after update of status on public.zeus_byggorder
  for each row when (old.status is distinct from new.status) execute function public.zeus_rollhandelse_fran_byggorder();

create or replace function public.zeus_rollhandelse_fran_granskning()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  v_projekt uuid;
  v_pr int;
begin
  begin
    select b.project_id, b.pr_nummer into v_projekt, v_pr from zeus_byggorder b
     where new.task_id is not null and b.task_id = new.task_id order by b.created_at desc, b.id limit 1;
    if v_projekt is null then
      select coalesce(t.projekt_id, t.board_project_id) into v_projekt from agent_tasks t where t.id = new.task_id;
    end if;
    if v_projekt is null then
      return null;
    end if;
    perform 1 from board_projects where id = v_projekt for key share nowait;
    perform zeus_rollhandelse_lagg(v_projekt, 'granskare',
      zeus_rollhandelse_kort('Granskade ' || case new.typ when 'bygge' then 'bygget' else 'projektet' end
        || ' vid commit ' || left(new.commit_sha, 12) || ': '
        || case new.utlatande when 'godkann' then 'godkänd' when 'andra' then 'ändra' when 'avsla' then 'avslå'
                else coalesce(new.utlatande, 'okänt') end || '.'),
      coalesce(zeus_rollhandelse_kort(new.sammanfattning), 'Granskningen sparades utan sammanfattning.'),
      case when new.godkand then 'klar' else 'hinder' end,
      zeus_rollhandelse_kort(coalesce('PR #' || v_pr || ', ', '') || 'commit ' || new.commit_sha || ', granskning ' || new.id),
      case when new.godkand then 'Ändringen kan mergas när kontrollerna är gröna.'
           else 'Utvecklaren rättar det som granskningen tog upp.' end,
      'granskning');
  exception when others then
    raise warning 'zeus_rollhandelse (375): ingen rad för granskning %: %', new.id, sqlerrm;
  end;
  return null;
end $$;
revoke all on function public.zeus_rollhandelse_fran_granskning() from public, anon, authenticated, service_role;
create or replace trigger zeus_rollhandelse_granskning after insert on public.zeus_granskningar
  for each row execute function public.zeus_rollhandelse_fran_granskning();

create or replace function public.zeus_rollhandelse_fran_rokprov()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
declare
  slut boolean := new.avslut is not null and (tg_op = 'INSERT' or old.avslut is null);
begin
  if tg_op = 'UPDATE' and not slut and old.steg is not distinct from new.steg then
    return null;
  end if;
  if tg_op = 'UPDATE' and old.avslut is not null then
    return null;
  end if;
  begin
    perform 1 from board_projects where id = new.project_id for key share nowait;
    perform zeus_rollhandelse_lagg(new.project_id, 'qa',
      zeus_rollhandelse_kort(case
        when slut then 'Rökprovet för natten ' || new.natt || ' avslutades i steget ' || new.steg || ' (' || new.avslut || ').'
        when tg_op = 'INSERT' then 'Rökprovet för natten ' || new.natt || ' startade i steget ' || new.steg || '.'
        else 'Rökprovet för natten ' || new.natt || ' nådde steget ' || new.steg || '.' end),
      coalesce(zeus_rollhandelse_kort(case when slut then coalesce(new.hinder, case new.avslut
          when 'klar' then 'Kedjan gick hela vägen till en mergad PR.'
          when 'sluttid' then 'Rökprovet nådde sin sluttid.'
          when 'tak' then 'Rökprovet nådde sitt kostnadstak.'
          when 'avgjord' then 'Rökprovet avgjordes.'
          when 'fel' then 'Rökprovet föll på ett fel.'
          else 'Rökprovet stoppades av ett hinder.' end)
        else 'Nattens rökprov prövar kedjan från plan till mergad PR utan ägaren.' end),
        'Nattens rökprov prövar kedjan.'),
      case when not slut then 'pagar' when new.avslut = 'klar' then 'klar' else 'hinder' end,
      zeus_rollhandelse_kort('rökprov ' || new.natt || coalesce(', byggorder ' || new.order_id, '')),
      case when not slut then 'Rökprovet går vidare till nästa steg.'
           when new.avslut = 'klar' then 'Nästa natts rökprov.'
           else 'Hindret utreds före nästa natts rökprov.' end,
      'rokprov');
  exception when others then
    raise warning 'zeus_rollhandelse (375): ingen rad för rökprovet % %: %', new.natt, new.project_id, sqlerrm;
  end;
  return null;
end $$;
revoke all on function public.zeus_rollhandelse_fran_rokprov() from public, anon, authenticated, service_role;
create or replace trigger zeus_rollhandelse_rokprov after insert or update of steg, avslut on public.zeus_rokprov
  for each row execute function public.zeus_rollhandelse_fran_rokprov();

-- ================================================================ 4. självtest
create or replace function public.zeus_selftest_rollhandelse_375()
returns table (test text, ok boolean, detalj text)
language plpgsql security invoker set search_path = public, pg_temp as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  annan constant text := '{"role":"authenticated","email":"annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  namn text[] := array[
    '1. form och rättigheter: tabellen har RLS och ägarens läspolicy; ingen API-roll skriver i tabellen; skriv körs bara av service_role; övriga funktioner av ingen API-roll; alla security definer med search_path public, pg_temp; triggrarna finns och är på; varje triggerfunktion tar projektets lås med nowait och skriver inne i felfångsten',
    '2. skriv: en rad med vad och varför sparas ordagrant (200 tecken går); utan vad eller varför, över 200 tecken i något fält, okänd roll, status eller projekt nekas och inget skrivs',
    '3. bara tillägg: en insert utan skriv, en ändring och en borttagning av en rad nekas; raden tas bort med sitt projekt',
    '4. byggorder: ny order och varje status ger en rad för projektet (em planerad, utvecklare pagar och klar med PR som belägg, em klar; underkänd em hinder med utfallet), utan modellanrop',
    '5. granskning: en godkänd ger granskare klar, en underkänd granskare hinder med sammanfattningen; en granskning utan projekt ger ingen rad',
    '6. rökprov: start, nytt steg och avslut ger qa pagar, pagar och hinder med hindret som varför; lång text kortas till 200 tecken',
    '7. läsning: ägaren ser projektets rader som authenticated; en annan inloggad ser inga; anon nekas'];
  fel text[] := array_fill(null::text, array[7]);
  rulla constant text := 'zeus_selftest_375_rulla';
  ws uuid; p1 uuid; p2 uuid; plan uuid; o1 uuid; o2 uuid; tk uuid; tk2 uuid; v_id bigint; n int; j int;
  vaxel_fore bigint; rad zeus_rollhandelse; lang text := repeat('ord ', 100);
  fn text;
begin
  -- 1
  begin
    if not (select c.relrowsecurity from pg_class c where c.oid = 'public.zeus_rollhandelse'::regclass)
       or not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'zeus_rollhandelse'
                        and policyname = 'zeus_rollhandelse_agare' and cmd = 'SELECT' and roles = '{authenticated}'
                        and qual = 'is_admin()')
       or (select count(*) from pg_policies where schemaname = 'public' and tablename = 'zeus_rollhandelse') <> 1 then
      fel[1] := 'RLS eller ägarens läspolicy saknas';
    end if;
    foreach fn in array array['anon', 'authenticated', 'service_role'] loop
      if has_table_privilege(fn, 'public.zeus_rollhandelse', 'insert') or has_table_privilege(fn, 'public.zeus_rollhandelse', 'update')
         or has_table_privilege(fn, 'public.zeus_rollhandelse', 'delete') or has_table_privilege(fn, 'public.zeus_rollhandelse', 'truncate')
         or has_table_privilege(fn, 'public.zeus_rollhandelse', 'select') is distinct from (fn <> 'anon') then
        fel[1] := coalesce(fel[1] || '; ', '') || fn || ' har fel rättigheter på tabellen';
      end if;
    end loop;
    if has_function_privilege('anon', 'public.zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)', 'execute')
       or has_function_privilege('authenticated', 'public.zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)', 'execute')
       or not has_function_privilege('service_role', 'public.zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)', 'execute') then
      fel[1] := coalesce(fel[1] || '; ', '') || 'skriv har fel rättigheter';
    end if;
    foreach fn in array array['public.zeus_rollhandelse_kort(text)', 'public.zeus_rollhandelse_lagg(uuid,text,text,text,text,text,text,text)',
                              'public.zeus_rollhandelse_guard()', 'public.zeus_rollhandelse_fran_byggorder()',
                              'public.zeus_rollhandelse_fran_granskning()', 'public.zeus_rollhandelse_fran_rokprov()',
                              'public.zeus_selftest_rollhandelse_375()'] loop
      if has_function_privilege('anon', fn, 'execute') or has_function_privilege('authenticated', fn, 'execute')
         or has_function_privilege('service_role', fn, 'execute') then
        fel[1] := coalesce(fel[1] || '; ', '') || fn || ' kan köras av en API-roll';
      end if;
    end loop;
    if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
                 and (p.proname like 'zeus_rollhandelse%' or p.proname = 'zeus_selftest_rollhandelse_375')
                 and (pg_get_userbyid(p.proowner) <> 'postgres' or p.proconfig is distinct from array['search_path=public, pg_temp']
                      or p.prosecdef is distinct from (p.proname not in ('zeus_rollhandelse_kort', 'zeus_selftest_rollhandelse_375'))))
       or (select count(*) from pg_proc p where p.pronamespace = 'public'::regnamespace
             and (p.proname like 'zeus_rollhandelse%' or p.proname = 'zeus_selftest_rollhandelse_375')) <> 8 then
      fel[1] := coalesce(fel[1] || '; ', '') || 'en funktion har fel ägare, security eller search_path';
    end if;
    if (select count(*) from pg_trigger t where not t.tgisinternal and t.tgenabled = 'O' and (t.tgrelid::regclass::text, t.tgname) in (
          ('zeus_rollhandelse', 'zeus_rollhandelse_guard'), ('zeus_rollhandelse', 'zeus_rollhandelse_guard_truncate'),
          ('zeus_byggorder', 'zeus_rollhandelse_byggorder_ny'), ('zeus_byggorder', 'zeus_rollhandelse_byggorder_status'),
          ('zeus_granskningar', 'zeus_rollhandelse_granskning'), ('zeus_rokprov', 'zeus_rollhandelse_rokprov'))) <> 6 then
      fel[1] := coalesce(fel[1] || '; ', '') || 'en trigger saknas eller är avstängd';
    end if;
    -- Felfångsten och låset utan väntan: låset före inserten, båda före exception when others.
    foreach fn in array array['public.zeus_rollhandelse_fran_byggorder()', 'public.zeus_rollhandelse_fran_granskning()',
                              'public.zeus_rollhandelse_fran_rokprov()'] loop
      if not (select position('for key share nowait;' in d) > 0
                     and position('perform zeus_rollhandelse_lagg(' in d) > position('for key share nowait;' in d)
                     and position('exception when others then' in d) > position('perform zeus_rollhandelse_lagg(' in d)
                     and position('raise warning ''zeus_rollhandelse (375): ingen rad för' in d)
                         > position('exception when others then' in d)
                from (select pg_get_functiondef(to_regprocedure(fn)) as d) x) then
        fel[1] := coalesce(fel[1] || '; ', '') || fn || ' saknar felfångsten eller låset med nowait';
      end if;
    end loop;
  exception when others then
    fel[1] := coalesce(fel[1] || '; ', '') || sqlerrm;
  end;

  -- 2-7: egna fixturer i ett block som alltid rullas tillbaka.
  begin
    ws := (select id from zeus_workspaces where slug = 'zeus');
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action)
    values ('Självtest 375 Kollen', 'Fixtur för självtest 375. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 375.')
    returning id into p1;
    insert into board_projects (name, thesis, status, phase, next_action)
    values ('Självtest 375 annat', 'Fixtur för självtest 375. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 375.')
    returning id into p2;
    perform set_config('request.jwt.claims', '', true);

    -- 2
    begin
      v_id := zeus_rollhandelse_skriv(p1, 'pm', 'Väljer nästa kundproblem: priset per timme.',
                                      'Tre kunder frågade efter timpris i veckan.', 'pagar', 'https://example.com/pr/1', null);
      select * into rad from zeus_rollhandelse where id = v_id;
      if rad.projekt_id is distinct from p1 or rad.roll <> 'pm' or rad.vad <> 'Väljer nästa kundproblem: priset per timme.'
         or rad.varfor <> 'Tre kunder frågade efter timpris i veckan.' or rad.status <> 'pagar'
         or rad.belagg is distinct from 'https://example.com/pr/1' or rad.nasta_steg is not null or rad.kalla <> 'roll' then
        fel[2] := 'raden sparades inte ordagrant';
      end if;
      perform zeus_rollhandelse_skriv(p1, 'ekonomi', repeat('v', 200), repeat('w', 200), 'klar', repeat('b', 200), repeat('n', 200));
      for j in 1 .. 12 loop
        begin
          case j
            when 1 then perform zeus_rollhandelse_skriv(p1, 'pm', null, 'Varför.', 'klar');
            when 2 then perform zeus_rollhandelse_skriv(p1, 'pm', '   ', 'Varför.', 'klar');
            when 3 then perform zeus_rollhandelse_skriv(p1, 'pm', 'Vad.', null, 'klar');
            when 4 then perform zeus_rollhandelse_skriv(p1, 'pm', 'Vad.', '', 'klar');
            when 5 then perform zeus_rollhandelse_skriv(p1, 'pm', repeat('v', 201), 'Varför.', 'klar');
            when 6 then perform zeus_rollhandelse_skriv(p1, 'pm', 'Vad.', repeat('w', 201), 'klar');
            when 7 then perform zeus_rollhandelse_skriv(p1, 'pm', 'Vad.', 'Varför.', 'klar', repeat('b', 201));
            when 8 then perform zeus_rollhandelse_skriv(p1, 'pm', 'Vad.', 'Varför.', 'klar', null, repeat('n', 201));
            when 9 then perform zeus_rollhandelse_skriv(p1, 'vd', 'Vad.', 'Varför.', 'klar');
            when 10 then perform zeus_rollhandelse_skriv(p1, 'pm', 'Vad.', 'Varför.', 'pågår');
            when 11 then perform zeus_rollhandelse_skriv(gen_random_uuid(), 'pm', 'Vad.', 'Varför.', 'klar');
            else perform zeus_rollhandelse_skriv(p1, 'pm', 'Vad.', 'Varför.', 'klar', ' ', null);
          end case;
          fel[2] := coalesce(fel[2] || '; ', '') || 'fall ' || j || ' nekades inte';
        exception when others then
          if sqlerrm not like 'zeus_spärr: 375:%' then
            fel[2] := coalesce(fel[2] || '; ', '') || 'fall ' || j || ' nekades av annat skäl: ' || sqlerrm;
          end if;
        end;
      end loop;
      if (select count(*) from zeus_rollhandelse where projekt_id = p1) <> 2 then
        fel[2] := coalesce(fel[2] || '; ', '') || 'ett nekat fall skrev en rad';
      end if;
    exception when others then
      fel[2] := coalesce(fel[2] || '; ', '') || sqlerrm;
    end;

    -- 3
    begin
      for j in 1 .. 4 loop
        begin
          case j
            when 1 then insert into zeus_rollhandelse (projekt_id, roll, vad, varfor, status, kalla)
                        values (p1, 'pm', 'Vad.', 'Varför.', 'klar', 'roll');
            when 2 then update zeus_rollhandelse set vad = 'Ändrad.' where projekt_id = p1;
            when 3 then delete from zeus_rollhandelse where projekt_id = p1;
            else
              perform set_config('zeus.rollhandelse_fn', '1', true);
              update zeus_rollhandelse set vad = 'Ändrad.' where projekt_id = p1;
          end case;
          fel[3] := coalesce(fel[3] || '; ', '') || 'fall ' || j || ' nekades inte';
        exception when others then
          if sqlerrm not like 'zeus_spärr: 375:%' then
            fel[3] := coalesce(fel[3] || '; ', '') || 'fall ' || j || ' nekades av annat skäl: ' || sqlerrm;
          end if;
        end;
      end loop;
      perform set_config('zeus.rollhandelse_fn', '', true);
      perform zeus_rollhandelse_skriv(p2, 'drift', 'Bevakar sidan.', 'Projektet är publicerat.', 'pagar');
      delete from board_projects where id = p2;
      if exists (select 1 from zeus_rollhandelse where projekt_id = p2) then
        fel[3] := coalesce(fel[3] || '; ', '') || 'raden stod kvar när projektet togs bort';
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[3] := coalesce(fel[3] || '; ', '') || sqlerrm; end if;
    end;

    -- 4
    begin
      vaxel_fore := (select count(*) from zeus_vaxel_log);
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
      values (p1, 1, '[{"nr": 1, "titel": "Timpris", "mal": "Visa priset per timme.", "klart_nar": ["Sidan visar timpris"], "sokvagar": ["src/a"], "budget_sek": 10}]'::jsonb,
              10, repeat('d', 64), 'godkand', 'Prov för 375.', now())
      returning id into plan;
      perform set_config('zeus.projekt_fn', '1', true);
      insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ)
      values ('[TEXTLÄGE] Självtest 375: bygg del 1.', ws, p1, 'bygg') returning id into tk;
      perform set_config('zeus.projekt_fn', '', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, klass)
      values (plan, p1, 1, 'Timpris', 'Visa priset per timme.', array['Sidan visar timpris'], array['src/a'], 10, 'planerad', 'koda-liten')
      returning id into o1;
      if o1 is null then raise exception 'byggordern skrevs inte (baslinjen)'; end if;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'byggs', task_id = tk where id = o1;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'granskas', pr_nummer = 12, head_sha = repeat('a', 40) where id = o1;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set utfall = 'Inget nytt.' where id = o1;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'godkand' where id = o1;
      perform set_config('zeus.byggorder_fn', '1', true);
      insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek, status, klass)
      values (plan, p1, 1, 1, o1, 'Timpris igen', 'Visa priset per timme.', array['Sidan visar timpris'], array['src/a'], 10, 'planerad', 'koda-liten')
      returning id into o2;
      perform set_config('zeus.byggorder_fn', '1', true);
      update zeus_byggorder set status = 'underkand', utfall = 'Underkänd: CI är röd i projektets repo.' where id = o2;
      perform set_config('zeus.byggorder_fn', '', true);
      if (select string_agg(r.roll || '/' || r.status, ' ' order by r.id) from zeus_rollhandelse r
           where r.projekt_id = p1 and r.kalla = 'byggorder')
         is distinct from 'em/planerad utvecklare/pagar utvecklare/klar em/klar em/planerad em/hinder' then
        fel[4] := 'raderna: ' || coalesce((select string_agg(r.roll || '/' || r.status, ' ' order by r.id) from zeus_rollhandelse r
                                            where r.projekt_id = p1 and r.kalla = 'byggorder'), 'inga');
      end if;
      if not exists (select 1 from zeus_rollhandelse r where r.projekt_id = p1 and r.kalla = 'byggorder' and r.status = 'klar'
                       and r.roll = 'utvecklare' and r.vad = 'Lämnade del 1 till granskning: Timpris'
                       and r.belagg = 'PR #12, commit ' || repeat('a', 40) || ', byggorder ' || o1
                       and r.nasta_steg = 'Granskaren bedömer ändringen.')
         or not exists (select 1 from zeus_rollhandelse r where r.projekt_id = p1 and r.kalla = 'byggorder' and r.status = 'planerad'
                          and r.vad = 'Planerade del 1: Timpris' and r.varfor = 'Byggplanens del 1 ska uppfylla: Visa priset per timme.')
         or not exists (select 1 from zeus_rollhandelse r where r.projekt_id = p1 and r.kalla = 'byggorder' and r.status = 'hinder'
                          and r.vad = 'Del 1 underkändes: Timpris igen' and r.varfor = 'Underkänd: CI är röd i projektets repo.') then
        fel[4] := coalesce(fel[4] || '; ', '') || 'en rad har fel text eller belägg';
      end if;
      if (select count(*) from zeus_vaxel_log) <> vaxel_fore then
        fel[4] := coalesce(fel[4] || '; ', '') || 'ett modellanrop loggades';
      end if;
    exception when others then
      fel[4] := coalesce(fel[4] || '; ', '') || sqlerrm;
    end;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.projekt_fn', '', true);

    -- 5
    begin
      perform set_config('zeus.granskning_fn', '1', true);
      if tk is null then raise exception 'del 4 skapade inget uppdrag'; end if;
      insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, forslag, sammanfattning,
                                     granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand, kravversion)
      values (tk, 'bygge', repeat('b', 40), 'godkann', '[]', '[]', '[]', E'Ändringen visar timpriset.\nInga fel.', 'openai', 'gpt-x', array['anthropic'], true, true, 1);
      insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, forslag, sammanfattning,
                                     granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand, kravversion)
      values (tk, 'bygge', repeat('c', 40), 'andra', '[]', '[{"text": "CI röd"}]', '[]', 'CI är röd.', 'openai', 'gpt-x', array['anthropic'], true, false, 2);
      insert into agent_tasks (goal, workspace_id) values ('[TEXTLÄGE] Självtest 375: utan projekt.', ws) returning id into tk2;
      n := (select count(*) from zeus_rollhandelse);
      insert into zeus_granskningar (task_id, typ, commit_sha, utlatande, kriterier, blockerande, forslag, sammanfattning,
                                     granskare_leverantor, granskare_modell, bygg_leverantorer, oberoende, godkand, kravversion)
      values (tk2, 'projekt', repeat('d', 40), 'godkann', '[]', '[]', '[]', 'Utan projekt.', 'openai', 'gpt-x', array['anthropic'], true, true, 1);
      perform set_config('zeus.granskning_fn', '', true);
      if (select count(*) from zeus_rollhandelse) <> n then
        fel[5] := 'en granskning utan projekt gav en rad';
      end if;
      if (select string_agg(r.roll || '/' || r.status || '/' || r.varfor, ' | ' order by r.id) from zeus_rollhandelse r
           where r.projekt_id = p1 and r.kalla = 'granskning')
         is distinct from 'granskare/klar/Ändringen visar timpriset. Inga fel. | granskare/hinder/CI är röd.' then
        fel[5] := coalesce(fel[5] || '; ', '') || 'raderna: ' || coalesce((select string_agg(r.roll || '/' || r.status || '/' || r.varfor,
          ' | ' order by r.id) from zeus_rollhandelse r where r.projekt_id = p1 and r.kalla = 'granskning'), 'inga');
      end if;
      if not exists (select 1 from zeus_rollhandelse r where r.projekt_id = p1 and r.kalla = 'granskning'
                       and r.vad = 'Granskade bygget vid commit bbbbbbbbbbbb: godkänd.' and r.belagg like 'PR #12, commit ' || repeat('b', 40) || ', granskning %') then
        fel[5] := coalesce(fel[5] || '; ', '') || 'en rad har fel text eller belägg';
      end if;
    exception when others then
      fel[5] := coalesce(fel[5] || '; ', '') || sqlerrm;
    end;
    perform set_config('zeus.granskning_fn', '', true);

    -- 6
    begin
      insert into zeus_rokprov (natt, project_id, plan_id, steg) values (date '2001-01-01', p1, plan, 'start');
      update zeus_rokprov set steg = 'plan' where natt = date '2001-01-01' and project_id = p1;
      update zeus_rokprov set kostnad_sek = 1 where natt = date '2001-01-01' and project_id = p1;
      update zeus_rokprov set avslut = 'hinder', hinder = lang, avslutad_at = now() where natt = date '2001-01-01' and project_id = p1;
      update zeus_rokprov set steg = 'order' where natt = date '2001-01-01' and project_id = p1;
      if (select string_agg(r.roll || '/' || r.status, ' ' order by r.id) from zeus_rollhandelse r
           where r.projekt_id = p1 and r.kalla = 'rokprov') is distinct from 'qa/pagar qa/pagar qa/hinder' then
        fel[6] := 'raderna: ' || coalesce((select string_agg(r.roll || '/' || r.status, ' ' order by r.id) from zeus_rollhandelse r
                                            where r.projekt_id = p1 and r.kalla = 'rokprov'), 'inga');
      end if;
      if not exists (select 1 from zeus_rollhandelse r where r.projekt_id = p1 and r.kalla = 'rokprov' and r.status = 'hinder'
                       and char_length(r.varfor) = 200 and r.varfor = left(btrim(lang), 199) || '…'
                       and r.vad = 'Rökprovet för natten 2001-01-01 avslutades i steget plan (hinder).') then
        fel[6] := coalesce(fel[6] || '; ', '') || 'hindret kortades inte rätt';
      end if;
    exception when others then
      fel[6] := coalesce(fel[6] || '; ', '') || sqlerrm;
    end;

    -- 7
    begin
      n := (select count(*) from zeus_rollhandelse where projekt_id = p1);
      perform set_config('request.jwt.claims', agare, true);
      set local role authenticated;
      j := (select count(*) from zeus_rollhandelse where projekt_id = p1);
      reset role;
      if j <> n or n = 0 then fel[7] := 'ägaren ser ' || j || ' av ' || n || ' rader'; end if;
      perform set_config('request.jwt.claims', annan, true);
      set local role authenticated;
      j := (select count(*) from zeus_rollhandelse);
      reset role;
      if j <> 0 then fel[7] := coalesce(fel[7] || '; ', '') || 'en annan inloggad ser ' || j || ' rader'; end if;
      perform set_config('request.jwt.claims', '{"role":"anon"}', true);
      begin
        set local role anon;
        j := (select count(*) from zeus_rollhandelse);
        reset role;
        fel[7] := coalesce(fel[7] || '; ', '') || 'anon fick läsa';
      exception when insufficient_privilege then
        reset role;
      end;
      perform set_config('request.jwt.claims', '', true);
    exception when others then
      reset role;
      fel[7] := coalesce(fel[7] || '; ', '') || sqlerrm;
    end;
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for j in 2 .. 7 loop fel[j] := coalesce(fel[j], 'fixturen: ' || sqlerrm); end loop;
    end if;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.granskning_fn', '', true);
  perform set_config('zeus.rollhandelse_fn', '', true);
  perform set_config('zeus.projekt_fn', '', true);
  for j in 1 .. 7 loop
    test := namn[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_rollhandelse_375() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt: källor, rättigheter och självtestet
do $efter375$
declare
  r record;
  st record;
begin
  for r in select * from (values
      ('public.zeus_rollhandelse_kort(text)', '7c8f2ef624f38f05a575dd1d32f44af6', '{postgres=X/postgres}', false),
      ('public.zeus_rollhandelse_lagg(uuid,text,text,text,text,text,text,text)', 'a7408f5710ea4f18cb210b21741f4656', '{postgres=X/postgres}', true),
      ('public.zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)', '86cf6bc66c518ba1a5fc8fa995437fdc', '{postgres=X/postgres,service_role=X/postgres}', true),
      ('public.zeus_rollhandelse_guard()', '05dff56e2c16c1366e4bf9d1b048f17a', '{postgres=X/postgres}', true),
      ('public.zeus_rollhandelse_fran_byggorder()', '5f7aeb2487e53db62a6c6f9646853a5b', '{postgres=X/postgres}', true),
      ('public.zeus_rollhandelse_fran_granskning()', 'd7471023401daba92597e37e2411c65c', '{postgres=X/postgres}', true),
      ('public.zeus_rollhandelse_fran_rokprov()', '0acf330033614a34e6ce8be20ee76c82', '{postgres=X/postgres}', true),
      ('public.zeus_selftest_rollhandelse_375()', '69734f541e95de73e388fbc3e551c8e1', '{postgres=X/postgres}', false)) x(fn, efter, acl, secdef) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.efter and p.prosecdef = r.secdef
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = r.acl
                     and p.proconfig = array['search_path=public, pg_temp']) then
      raise exception 'zeus_spärr: 375: % har inte 375:s källa, ägare, ACL och search_path (md5 %)', r.fn,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.fn))), 'saknas');
    end if;
  end loop;
  -- Ägarens egen rad skiljer sig mellan PostgreSQL-versioner (m för MAINTAIN från 17); bara de andra rollernas jämförs.
  if (select array_agg(a::text order by a::text) from pg_class c, unnest(c.relacl) a
       where c.oid = 'public.zeus_rollhandelse'::regclass and a::text not like 'postgres=%')
       is distinct from array['authenticated=r/postgres', 'service_role=r/postgres']
     or not (select c.relrowsecurity from pg_class c where c.oid = 'public.zeus_rollhandelse'::regclass)
     or (select pg_get_userbyid(c.relowner) from pg_class c where c.oid = 'public.zeus_rollhandelse'::regclass) <> 'postgres' then
    raise exception 'zeus_spärr: 375: zeus_rollhandelse har inte 375:s rättigheter och RLS (%)',
      (select c.relacl::text from pg_class c where c.oid = 'public.zeus_rollhandelse'::regclass);
  end if;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_rollhandelse_375() s;
  if st.alla <> 7 or st.gron <> 7 then
    raise exception 'zeus_spärr: 375: självtestet är inte 7/7 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter375$;
