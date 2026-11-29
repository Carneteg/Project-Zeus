-- 378: QA-rollen (byggplanen C13; AGARBESLUT 2026-11-28 rollagenter, "Q/A och projektledare först"; planens tabell:
-- QA "provar produkten mot kraven i drift (webbläsare, priser, besök)", väcks "efter merge och publicering" och lämnar
-- "godkänt, eller ett fel som går att återskapa").
--
-- QA mäter inte om det som leveranskvittot (376) redan mäter. Kvittot bär för varje byggorder de tio värdena: merge-
-- commiten, Vercels status på den, adressen, Chromes prov av sidan med antal priser och sidvisningen med kvittots nyckel.
-- QA läser kvittot och avgör:
--   godkänt     kvittot är klart (alla tio värden);
--   underkänt   körningen föll (Vercel fel, Chrome kunde inte köra provet), eller provet är gjort och något annat än
--               besöksraden saknas (till exempel inga priser), eller provet är gjort, bara besöksraden saknas och
--               fönstret för den (två minuter efter provet, 376) har gått ut;
--   väntar      allt annat (Vercel har inte svarat, provet är inte gjort, besöksraden kan fortfarande komma). Inget skrivs.
-- Ett underkännande är ett fel som går att återskapa: adressen med kvittots markör, merge-commiten, vad som saknas med
-- ord och stegen för att se felet själv.
--
-- 378 gör:
--   1. Uppdragstypen qa i den befintliga kön: agent_tasks.projekt_typ får värdet qa. Ett QA-uppdrag skapas bara av
--      zeus_qa_bedom (inställningen zeus.qa_fn), föds som completed (utfallet är bestämt av kvittot, inga modellanrop,
--      budget 0) och ändras aldrig. Det blir alltså aldrig pending: exekveraren (claim_next_task_ws) och molnet hämtar
--      det aldrig, och zeus_projekt_uppdrag (en aktiv uppgift per projekt) ser det inte som pågående.
--   2. Rollernas mandat i databasen, tabellen zeus_rollmandat (roll, handling). Projektledarens befogenheter enligt
--      planen (byggordrar, omläggning, specialister, publicering, återställning, och att avgöra en leverans) och QA:s
--      enda: bedom_leverans. Spärren (zeus_rollmandat_guard) nekar att en annan roll får en handling som projektledaren
--      inte har, att utvecklaren någonsin får bedom_leverans (byggaren godkänner aldrig sin egen leverans), att en
--      handling som en annan roll har tas från projektledaren, och varje ändring utanför en migration. C7 (projektledaren)
--      bygger vidare på samma tabell.
--   3. zeus_qa_bedom(p_order) (ingen API-roll): läser kvittot för ordern och, när det inte väntar, skapar QA-uppdraget med
--      hela utfallet i result och skriver rollens rad i roll-loggen med zeus_rollhandelse_skriv (375): roll qa, status
--      klar eller hinder, belägg PR, merge-commit och kvittots nyckel, nästa steg till projektledaren. Kräver qa:s mandat
--      och att QA-uppdraget inte är orderns bygguppdrag. Samma läge igen ger inget nytt (ett godkännande är slutgiltigt).
--   4. Triggern zeus_qa_efter_kvitto på zeus_projekt_leveranskvitton: varje bedömning av kvittot (376:s funktioner)
--      väcker QA. Ett fel i QA fäller aldrig kvittot: triggern fångar felet och skriver en varning (som 375).
--   5. zeus_qa_prova(p_order) (bara service_role): bedömer kvittot igen och väcker QA, för läget där besöksraden
--      uteblev och fönstret har gått ut (molnet slutar fråga efter en minut, 376).
--   6. zeus_selftest_qa_378(): 8 delar på egna fixturer, rullas tillbaka; ingen API-roll kör den.
--
-- Projekten delar QA (ägaren 2026-11-28: "Delad pool från start"): varje utfall bär orderns projekt, QA läser bara
-- den orderns kvitto, och ett fel för en order stoppar inget annat projekt.
-- Ägare postgres, security definer med search_path public, pg_temp. Inga nya inställningar, ingen cron, inga
-- modellanrop. Ersätter ingen funktion; ändrar bara agent_tasks_projekt_typ_check (qa läggs till).
-- Advisors väntas bli 26/0/163/1 från 26/0/163/1: zeus_rollmandat har RLS med en policy för ägaren, och ingen ny
-- security definer-funktion kan köras av anon eller authenticated.
-- Kräver 375 och 376 (roll-loggen och leveranskvittot) och basens agent_tasks.
-- Självtest: select * from zeus_selftest_qa_378(); Prov: tests/db/qa_roll_378.sh och tests/test_migration_378.py.
-- Återställning: supabase/rollback/378_qa_roll.sql.

-- ================================================================ kontroll överst, innan något ändras
do $kalla378$
declare
  r record;
  v_check text;
begin
  if to_regclass('public.agent_tasks') is null or to_regclass('public.zeus_byggorder') is null
     or to_regclass('public.zeus_projekt_leveranskvitton') is null or to_regclass('public.zeus_rollhandelse') is null
     or to_regprocedure('public.zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)') is null
     or to_regprocedure('public.zeus_rollhandelse_kort(text)') is null
     or to_regprocedure('public.zeus_projekt_leveranskvitto_bedom(uuid)') is null
     or to_regprocedure('public.zeus_request_role()') is null or to_regprocedure('public.is_admin()') is null then
    raise exception 'zeus_spärr: 378 kräver 375 och 376 (roll-loggen och leveranskvittot). Ingenting ändrat.';
  end if;
  if (select count(*) from information_schema.columns where table_schema = 'public' and table_name = 'zeus_projekt_leveranskvitton'
        and column_name in ('order_id', 'project_id', 'nyckel', 'mergad_sha', 'adress', 'vercel_status', 'webblasarprov',
                            'webblasarprov_at', 'korning', 'status', 'saknas', 'pr_nummer')) <> 12 then
    raise exception 'zeus_spärr: 378: zeus_projekt_leveranskvitton har inte 376:s form. Ingenting ändrat.';
  end if;
  v_check := (select pg_get_constraintdef(c.oid) from pg_constraint c
               where c.conrelid = 'public.agent_tasks'::regclass and c.conname = 'agent_tasks_projekt_typ_check');
  if v_check is distinct from 'CHECK (((projekt_typ IS NULL) OR (projekt_typ = ANY (ARRAY[''bygg''::text, ''marknad''::text, ''komponent''::text]))))'
     and v_check is distinct from 'CHECK (((projekt_typ IS NULL) OR (projekt_typ = ANY (ARRAY[''bygg''::text, ''marknad''::text, ''komponent''::text, ''qa''::text]))))' then
    raise exception 'zeus_spärr: 378: agent_tasks_projekt_typ_check har en okänd form (%). Ingenting ändrat.', coalesce(v_check, 'saknas');
  end if;
  if to_regclass('public.zeus_rollmandat') is not null
     and (select string_agg(a.attname || ' ' || format_type(a.atttypid, a.atttypmod), ',' order by a.attnum)
            from pg_attribute a where a.attrelid = to_regclass('public.zeus_rollmandat') and a.attnum > 0 and not a.attisdropped)
        is distinct from 'roll text,handling text' then
    raise exception 'zeus_spärr: 378: zeus_rollmandat finns redan med en annan form. Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_rollmandat_guard()', '9ce113013a0fcf9d7064fbc89799c2c6'),
      ('public.zeus_rollmandat_tillater(text,text)', '38fa66ba235d9b9d14e3ba26805a7825'),
      ('public.zeus_uppdrag_qa_guard()', 'a9bb165d1293219691eb2102690e5625'),
      ('public.zeus_qa_bedom(uuid)', '609f3f12f97b8683573ad1e298af9eae'),
      ('public.zeus_qa_efter_kvitto()', '031f647693ed354f0aafe516ab14ce98'),
      ('public.zeus_qa_prova(uuid)', '318bc6ed0232200360493679d2acee68'),
      ('public.zeus_selftest_qa_378()', 'cea8dcf1f541139c4fe79a36a5c39de3')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: 378: % finns redan med en annan källa. Ingenting ändrat.', r.fn;
    end if;
  end loop;
end $kalla378$;

-- ================================================================ 1. uppdragstypen qa i kön
alter table public.agent_tasks drop constraint agent_tasks_projekt_typ_check;
alter table public.agent_tasks add constraint agent_tasks_projekt_typ_check
  check (projekt_typ is null or projekt_typ in ('bygg', 'marknad', 'komponent', 'qa'));

-- Ett QA-uppdrag föds klart av zeus_qa_bedom och ändras aldrig.
create or replace function public.zeus_uppdrag_qa_guard()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if tg_op = 'INSERT' then
    if coalesce(current_setting('zeus.qa_fn', true), '') <> '1' then
      raise exception 'zeus_spärr: 378: ett QA-uppdrag skapas bara av zeus_qa_bedom';
    end if;
    if new.status <> 'completed' or new.claimed_by is not null or new.bygg_godkannande_id is not null
       or new.result is null or coalesce(new.budget_sek, 0) <> 0 then
      raise exception 'zeus_spärr: 378: ett QA-uppdrag föds klart, med utfall, utan hämtning, bygge eller budget';
    end if;
    return new;
  end if;
  if (new.status, new.result, new.goal, new.claimed_by, new.completed_at, new.cost_sek, new.error)
     is distinct from (old.status, old.result, old.goal, old.claimed_by, old.completed_at, old.cost_sek, old.error) then
    raise exception 'zeus_spärr: 378: ett QA-uppdrag och dess utfall ändras aldrig';
  end if;
  return new;
end $$;
revoke all on function public.zeus_uppdrag_qa_guard() from public, anon, authenticated, service_role;
create or replace trigger zeus_uppdrag_qa_guard before insert on public.agent_tasks
  for each row when (new.projekt_typ = 'qa') execute function public.zeus_uppdrag_qa_guard();
create or replace trigger zeus_uppdrag_qa_guard_andra before update on public.agent_tasks
  for each row when (old.projekt_typ = 'qa') execute function public.zeus_uppdrag_qa_guard();

-- ================================================================ 2. rollernas mandat
create table if not exists public.zeus_rollmandat (
  roll text not null check (roll in ('projektledare', 'pm', 'em', 'utvecklare', 'qa', 'granskare', 'drift', 'ekonomi')),
  handling text not null check (handling ~ '^[a-z][a-z_]{2,39}$'),
  primary key (roll, handling)
);
comment on table public.zeus_rollmandat is
  '378: vad varje roll får göra. Ingen roll får en handling som projektledaren inte har, och utvecklaren avgör aldrig en leverans. Ändras bara av en migration.';
alter table public.zeus_rollmandat enable row level security;
revoke all on table public.zeus_rollmandat from public, anon, authenticated, service_role;
grant select on table public.zeus_rollmandat to authenticated;
do $pol378$
begin
  if not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'zeus_rollmandat'
                   and policyname = 'zeus_rollmandat_agare') then
    create policy zeus_rollmandat_agare on public.zeus_rollmandat for select to authenticated using (public.is_admin());
  end if;
end $pol378$;

create or replace function public.zeus_rollmandat_guard()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if coalesce(current_setting('zeus.rollmandat_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: 378: rollernas mandat ändras bara av en migration';
  end if;
  if tg_op = 'TRUNCATE' then
    raise exception 'zeus_spärr: 378: rollernas mandat töms aldrig';
  end if;
  if tg_op = 'UPDATE' then
    raise exception 'zeus_spärr: 378: en rad i rollernas mandat ändras inte; ta bort och lägg till';
  end if;
  if tg_op = 'INSERT' then
    if new.roll = 'utvecklare' and new.handling = 'bedom_leverans' then
      raise exception 'zeus_spärr: 378: utvecklaren avgör aldrig en leverans (byggaren godkänner aldrig sin egen)';
    end if;
    if new.roll <> 'projektledare' and not exists (select 1 from zeus_rollmandat m
                                                     where m.roll = 'projektledare' and m.handling = new.handling) then
      raise exception 'zeus_spärr: 378: % får inte % när projektledaren inte har det', new.roll, new.handling;
    end if;
    return new;
  end if;
  if old.roll = 'projektledare' and exists (select 1 from zeus_rollmandat m
                                              where m.roll <> 'projektledare' and m.handling = old.handling) then
    raise exception 'zeus_spärr: 378: projektledaren behåller % så länge en annan roll har det', old.handling;
  end if;
  return old;
end $$;
revoke all on function public.zeus_rollmandat_guard() from public, anon, authenticated, service_role;
create or replace trigger zeus_rollmandat_guard before insert or update or delete on public.zeus_rollmandat
  for each row execute function public.zeus_rollmandat_guard();
create or replace trigger zeus_rollmandat_guard_truncate before truncate on public.zeus_rollmandat
  for each statement execute function public.zeus_rollmandat_guard();

create or replace function public.zeus_rollmandat_tillater(p_roll text, p_handling text)
returns boolean language sql stable security definer set search_path = public, pg_temp as $$
  select exists (select 1 from zeus_rollmandat m where m.roll = p_roll and m.handling = p_handling)
$$;
revoke all on function public.zeus_rollmandat_tillater(text, text) from public, anon, authenticated, service_role;

-- Projektledarens befogenheter enligt planen (rollagenter, punkt 2) och QA:s enda.
do $mandat378$
begin
  perform set_config('zeus.rollmandat_fn', '1', true);
  insert into public.zeus_rollmandat (roll, handling) values
    ('projektledare', 'bestall_bygge'), ('projektledare', 'planera_om'), ('projektledare', 'bestall_specialist'),
    ('projektledare', 'publicera'), ('projektledare', 'aterstall'), ('projektledare', 'bedom_leverans')
  on conflict do nothing;
  insert into public.zeus_rollmandat (roll, handling) values ('qa', 'bedom_leverans') on conflict do nothing;
  perform set_config('zeus.rollmandat_fn', '', true);
end $mandat378$;

-- ================================================================ 3. QA:s bedömning
create or replace function public.zeus_qa_bedom(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  k zeus_projekt_leveranskvitton;
  o zeus_byggorder;
  v_utfall text;
  v_skal text[] := '{}';
  v_s text;
  v_markor text;
  v_steg text[];
  v_sista jsonb;
  v_ws uuid;
  v_task uuid;
  v_rad bigint;
  v_result jsonb;
  v_priser int;
  v_bed text[];
begin
  select * into k from zeus_projekt_leveranskvitton where order_id = p_order;
  if k.order_id is null then
    return jsonb_build_object('order_id', p_order, 'utfall', 'vantar', 'skal', 'ordern har inget leveranskvitto');
  end if;
  v_priser := coalesce((k.webblasarprov ->> 'priser')::int, 0);
  -- Besöksraden räknas som fel först när fönstret efter provet (två minuter, 376) har gått ut.
  v_bed := case when k.webblasarprov_at is not null and now() > k.webblasarprov_at + interval '2 minutes' then k.saknas
                else array_remove(k.saknas, 'besoksrad') end;
  if k.status = 'klar' then
    v_utfall := 'godkant';
  elsif k.korning = 'fel'
     or (k.korning = 'gick' and cardinality(v_bed) > 0) then
    v_utfall := 'underkant';
  else
    return jsonb_build_object('order_id', p_order, 'project_id', k.project_id, 'utfall', 'vantar', 'nyckel', k.nyckel,
                              'korning', k.korning, 'saknas', to_jsonb(k.saknas));
  end if;

  -- Samma läge igen ger inget nytt; ett godkännande är slutgiltigt.
  select t.result::jsonb into v_sista from agent_tasks t
   where t.projekt_id = k.project_id and t.projekt_typ = 'qa' and t.result::jsonb ->> 'order_id' = p_order::text
   order by t.created_at desc, t.id desc limit 1;
  if v_sista is not null and (v_sista ->> 'utfall' = 'godkant'
       or (v_sista ->> 'utfall', v_sista ->> 'mergad_sha', v_sista -> 'saknas', v_sista ->> 'korning',
           v_sista ->> 'prov_at')
          is not distinct from (v_utfall, k.mergad_sha, to_jsonb(v_bed), k.korning, k.webblasarprov_at::text)) then
    return v_sista || jsonb_build_object('upprepad', true);
  end if;

  if not zeus_rollmandat_tillater('qa', 'bedom_leverans') then
    raise exception 'zeus_spärr: 378: QA saknar mandatet bedom_leverans';
  end if;
  select * into o from zeus_byggorder where id = p_order;

  -- Vad som saknas, med ord, och hur felet återskapas.
  v_markor := k.adress || '/?utm_source=zeus-leveranskvitto&utm_content=' || k.nyckel;
  foreach v_s in array v_bed loop
    v_skal := v_skal || case v_s
      when 'last_commit' then 'molnet lämnade inte vilken commit bygget läste'
      when 'pr_nummer' then 'ordern saknar PR'
      when 'head_sha' then 'ordern saknar head'
      when 'granskad_sha' then 'ordern är inte godkänd för merge på sin head'
      when 'vercel_status' then 'Vercel har inte publicerat merge-commiten (status ' || coalesce(k.vercel_status, 'saknas') || ')'
      when 'webblasarprov' then case when (k.webblasarprov ->> 'gick') = 'false' then 'Chrome kunde inte köra provet av sidan'
                                     when k.webblasarprov is null then 'sidan provades inte i Chrome'
                                     else 'sidan visade inga priser i Chrome' end
      when 'projekt_url' then 'projektets adress i zeus_projektbyggen är inte kvittots adress'
      when 'besoksrad' then 'ingen sidvisning med kvittots nyckel kom under provet'
      else v_s end;
  end loop;
  v_steg := case when v_utfall = 'godkant' then '{}'::text[] else array[
    'Öppna ' || v_markor || ' i Chrome.',
    case when k.vercel_status is distinct from 'klar'
         then 'Se Vercels status för merge-commiten ' || k.mergad_sha || ' i projektet ' || replace(replace(k.adress, 'https://', ''), '.vercel.app', '') || '.'
         else 'Räkna priserna på sidan och se att sidvisningen med nyckeln ' || k.nyckel || ' sparas i zeus_projekt_besok.' end,
    'Läs kvittot: select * from zeus_projekt_leveranskvitton where order_id = ''' || p_order || ''';'] end;

  v_ws := coalesce((select t.workspace_id from agent_tasks t where t.id = o.task_id),
                   (select w.id from zeus_workspaces w where w.slug = 'projekt'));
  v_result := jsonb_build_object(
    'roll', 'qa', 'utfall', v_utfall, 'order_id', p_order, 'project_id', k.project_id, 'del_nr', o.del_nr,
    'bygg_task_id', o.task_id, 'nyckel', k.nyckel, 'pr_nummer', k.pr_nummer, 'mergad_sha', k.mergad_sha,
    'adress', k.adress, 'markor', v_markor, 'korning', k.korning, 'kvitto_status', k.status,
    'saknas', to_jsonb(v_bed), 'kvitto_saknas', to_jsonb(k.saknas), 'fel', to_jsonb(v_skal), 'priser', v_priser, 'prov_at', k.webblasarprov_at::text,
    'aterskapa', to_jsonb(v_steg), 'underlag', 'leveranskvittot (376); QA mäter inte om');

  perform set_config('zeus.qa_fn', '1', true);
  perform set_config('zeus.projekt_fn', '1', true);
  insert into agent_tasks (goal, workspace_id, source, budget_sek, projekt_id, projekt_typ, status, started_at,
                           completed_at, result)
  values ('[QA] Leveransen av del ' || coalesce(o.del_nr::text, '?') || ' (PR #' || coalesce(k.pr_nummer::text, '?')
            || ', merge ' || left(k.mergad_sha, 12) || '): '
            || case v_utfall when 'godkant' then 'godkänd' else 'underkänd' end || '.',
          v_ws, 'projekt', 0, k.project_id, 'qa', 'completed', now(), now(), v_result::text)
  returning id into v_task;
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.qa_fn', '', true);
  if v_task is null or v_task = o.task_id then
    raise exception 'zeus_spärr: 378: QA bedömer aldrig i orderns eget bygguppdrag';
  end if;

  v_rad := zeus_rollhandelse_skriv(k.project_id, 'qa',
    zeus_rollhandelse_kort(case v_utfall when 'godkant' then 'Godkände leveransen av del ' else 'Underkände leveransen av del ' end
      || coalesce(o.del_nr::text, '?') || ': ' || coalesce(o.titel, 'okänd titel')),
    zeus_rollhandelse_kort(case when v_utfall = 'godkant'
      then 'Leveranskvittot har alla tio värden: Vercel klar på merge-commiten, ' || v_priser
           || ' priser i Chrome och en sidvisning under provet.'
      else 'Leveranskvittot: ' || array_to_string(v_skal, '; ') || '.' end),
    case v_utfall when 'godkant' then 'klar' else 'hinder' end,
    zeus_rollhandelse_kort('PR #' || coalesce(k.pr_nummer::text, '?') || ', merge ' || k.mergad_sha || ', kvitto ' || k.nyckel
      || ', uppdrag ' || v_task),
    zeus_rollhandelse_kort(case when v_utfall = 'godkant' then 'Projektledaren tar emot godkännandet.'
      else 'Återskapa: öppna ' || v_markor || '. Projektledaren beställer rättning eller släpper leveransen.' end));
  return v_result || jsonb_build_object('qa_task_id', v_task, 'rollhandelse_id', v_rad);
end $$;
revoke all on function public.zeus_qa_bedom(uuid) from public, anon, authenticated, service_role;

-- ================================================================ 4. väckningen: varje bedömning av kvittot
create or replace function public.zeus_qa_efter_kvitto()
returns trigger language plpgsql security definer set search_path = public, pg_temp as $$
begin
  begin
    perform zeus_qa_bedom(new.order_id);
  exception when others then
    raise warning 'zeus_qa (378): inget QA-utfall för order %: %', new.order_id, sqlerrm;
  end;
  return null;
end $$;
revoke all on function public.zeus_qa_efter_kvitto() from public, anon, authenticated, service_role;
create or replace trigger zeus_qa_efter_kvitto after update of status, korning, saknas on public.zeus_projekt_leveranskvitton
  for each row execute function public.zeus_qa_efter_kvitto();

-- ================================================================ 5. molnets väg när besöksraden uteblev
create or replace function public.zeus_qa_prova(p_order uuid)
returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: 378: bara molnet väcker QA';
  end if;
  if exists (select 1 from zeus_projekt_leveranskvitton where order_id = p_order) then
    perform zeus_projekt_leveranskvitto_bedom(p_order);
  end if;
  return zeus_qa_bedom(p_order);
end $$;
revoke all on function public.zeus_qa_prova(uuid) from public, anon, authenticated, service_role;
grant execute on function public.zeus_qa_prova(uuid) to service_role;

-- ================================================================ 6. självtest
create or replace function public.zeus_selftest_qa_378()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public, pg_temp as $$
declare
  agare constant text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  inloggad constant text := '{"role":"authenticated","email":"annan@example.com","sub":"00000000-0000-0000-0000-000000000001"}';
  tjanst constant text := '{"role":"service_role"}';
  namn text[] := array[
    '1. rättigheter: zeus_qa_prova kör bara service_role; bedömningen, spärrarna, mandatprovet och självtestet ingen API-roll; zeus_rollmandat har RLS med ägarens policy; kön har typen qa; triggrarna finns',
    '2. mandat: QA har bara bedom_leverans och inget som projektledaren saknar; en handling utanför projektledarens, bedom_leverans för utvecklaren, en ändring utan migration och att ta projektledarens handling nekas',
    '3. kön: ett QA-uppdrag skapas inte utanför zeus_qa_bedom eller som pending, och dess status och utfall ändras aldrig; anon, en inloggad och ägaren nekas zeus_qa_prova',
    '4. godkänt: ett klart kvitto ger ett QA-uppdrag (completed, eget, inte bygguppdraget) och en rad qa klar med PR, merge och nyckel som belägg; samma läge igen ger inget nytt',
    '5. underkänt utan priser: ett prov utan priser ger qa hinder med felet i ord och stegen att återskapa (adressen med kvittots nyckel); samma läge igen ger inget nytt',
    '6. besöksraden: utan sidvisning väntar QA inom fönstret och skriver inget; när fönstret har gått ut underkänner zeus_qa_prova med besöksraden som fel',
    '7. Vercel fel: korning fel ger underkänt direkt, med Vercels status och merge-commiten i stegen',
    '8. fel i QA fäller aldrig kvittot: utan QA:s mandat skrivs kvittot ändå, inget QA-uppdrag och ingen rad; QA skriver bara för orderns projekt'];
  fel text[] := array_fill(null::text, array[8]);
  rulla constant text := 'zeus_selftest_378_del';
  ws uuid; wsp uuid; pid uuid; pid2 uuid; ide uuid; plan uuid; o1 uuid; tk uuid; v_slug text; v_adress text;
  sha_head constant text := repeat('a1', 20);
  sha_last constant text := repeat('b2', 20);
  sha_merge constant text := repeat('c3', 20);
  r jsonb; nyckel text; j int; n int; v text; rad zeus_rollhandelse; t agent_tasks;
begin
  -- 1
  begin
    if (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = 'public.zeus_qa_prova(uuid)'::regprocedure)
       is distinct from '{postgres=X/postgres,service_role=X/postgres}'
       or has_function_privilege('anon', 'public.zeus_qa_prova(uuid)', 'execute')
       or has_function_privilege('authenticated', 'public.zeus_qa_prova(uuid)', 'execute') then
      fel[1] := 'zeus_qa_prova har fel rättigheter';
    end if;
    foreach v in array array['public.zeus_qa_bedom(uuid)', 'public.zeus_qa_efter_kvitto()', 'public.zeus_uppdrag_qa_guard()',
                             'public.zeus_rollmandat_guard()', 'public.zeus_rollmandat_tillater(text,text)',
                             'public.zeus_selftest_qa_378()'] loop
      if (select coalesce(p.proacl::text, '') from pg_proc p where p.oid = to_regprocedure(v)) is distinct from '{postgres=X/postgres}' then
        fel[1] := coalesce(fel[1] || '; ', '') || v || ' kan köras av en API-roll';
      end if;
    end loop;
    if exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
                 and p.proname in ('zeus_qa_bedom', 'zeus_qa_efter_kvitto', 'zeus_qa_prova', 'zeus_uppdrag_qa_guard',
                                   'zeus_rollmandat_guard', 'zeus_rollmandat_tillater', 'zeus_selftest_qa_378')
                 and (pg_get_userbyid(p.proowner) <> 'postgres' or not p.prosecdef
                      or p.proconfig is distinct from array['search_path=public, pg_temp'])) then
      fel[1] := coalesce(fel[1] || '; ', '') || 'en funktion har fel ägare, security eller search_path';
    end if;
    if not (select c.relrowsecurity from pg_class c where c.oid = 'public.zeus_rollmandat'::regclass)
       or (select count(*) from pg_policies where schemaname = 'public' and tablename = 'zeus_rollmandat') <> 1
       or not exists (select 1 from pg_policies where schemaname = 'public' and tablename = 'zeus_rollmandat'
                        and cmd = 'SELECT' and roles = '{authenticated}' and qual = 'is_admin()')
       or has_table_privilege('anon', 'public.zeus_rollmandat', 'select')
       or has_table_privilege('authenticated', 'public.zeus_rollmandat', 'insert,update,delete,truncate')
       or has_table_privilege('service_role', 'public.zeus_rollmandat', 'select,insert,update,delete,truncate') then
      fel[1] := coalesce(fel[1] || '; ', '') || 'zeus_rollmandat har fel RLS, policy eller rättigheter';
    end if;
    if (select pg_get_constraintdef(c.oid) from pg_constraint c where c.conrelid = 'public.agent_tasks'::regclass
          and c.conname = 'agent_tasks_projekt_typ_check') not like '%''qa''::text%' then
      fel[1] := coalesce(fel[1] || '; ', '') || 'kön saknar typen qa';
    end if;
    if (select count(*) from pg_trigger g where not g.tgisinternal and g.tgenabled = 'O' and (g.tgrelid::regclass::text, g.tgname) in (
          ('agent_tasks', 'zeus_uppdrag_qa_guard'), ('agent_tasks', 'zeus_uppdrag_qa_guard_andra'),
          ('zeus_rollmandat', 'zeus_rollmandat_guard'), ('zeus_rollmandat', 'zeus_rollmandat_guard_truncate'),
          ('zeus_projekt_leveranskvitton', 'zeus_qa_efter_kvitto'))) <> 5 then
      fel[1] := coalesce(fel[1] || '; ', '') || 'en trigger saknas eller är avstängd';
    end if;
  exception when others then fel[1] := coalesce(fel[1] || '; ', '') || sqlerrm;
  end;

  -- 2
  begin
    if (select array_agg(m.handling order by m.handling) from zeus_rollmandat m where m.roll = 'qa') is distinct from array['bedom_leverans']
       or exists (select 1 from zeus_rollmandat m where m.roll <> 'projektledare'
                    and not exists (select 1 from zeus_rollmandat p where p.roll = 'projektledare' and p.handling = m.handling))
       or exists (select 1 from zeus_rollmandat m where m.roll = 'utvecklare' and m.handling = 'bedom_leverans') then
      fel[2] := 'mandaten är fel: ' || coalesce((select string_agg(m.roll || ':' || m.handling, ' ' order by m.roll, m.handling)
                                                 from zeus_rollmandat m), 'inga');
    end if;
    for j in 1 .. 6 loop
      begin
        perform set_config('zeus.rollmandat_fn', case when j = 1 then '' else '1' end, true);
        case j
          when 1 then insert into zeus_rollmandat values ('qa', 'publicera');
          when 2 then insert into zeus_rollmandat values ('qa', 'merga');
          when 3 then
            insert into zeus_rollmandat values ('utvecklare', 'bedom_leverans');
          when 4 then delete from zeus_rollmandat where roll = 'projektledare' and handling = 'bedom_leverans';
          when 5 then update zeus_rollmandat set handling = 'publicera' where roll = 'qa';
          else truncate zeus_rollmandat;
        end case;
        fel[2] := coalesce(fel[2] || '; ', '') || 'fall ' || j || ' nekades inte';
      exception when others then
        if sqlerrm not like 'zeus_spärr: 378:%' then fel[2] := coalesce(fel[2] || '; ', '') || 'fall ' || j || ': ' || sqlerrm; end if;
      end;
    end loop;
    perform set_config('zeus.rollmandat_fn', '', true);
  exception when others then fel[2] := coalesce(fel[2] || '; ', '') || sqlerrm;
  end;
  perform set_config('zeus.rollmandat_fn', '', true);

  -- 3-8: ett eget fixturprojekt (som 376:s självtest) med en godkänd order och ett eget bygguppdrag.
  begin
    perform set_config('request.jwt.claims', '', true);
    select id into ws from zeus_workspaces where slug = 'zeus';
    select id into wsp from zeus_workspaces where slug = 'projekt';
    v_slug := 'selftest-qa378-' || left(md5(clock_timestamp()::text || random()::text), 6);
    v_adress := 'https://zeus-' || v_slug || '.vercel.app';
    perform set_config('request.jwt.claims', agare, true);
    insert into board_projects (name, thesis, status, phase, next_action, slug)
    values ('Självtest 378', 'Fixtur för självtest 378. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 378.', v_slug)
    returning id into pid;
    insert into board_projects (name, thesis, status, phase, next_action)
    values ('Självtest 378 b', 'Andra fixturen för självtest 378. Rullas tillbaka.', 'aktiv', 'Validering', 'Prov för 378.')
    returning id into pid2;
    perform set_config('request.jwt.claims', '', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 378', '{"sammanfattning":"Fixtur för självtest 378."}'::jsonb, 'tobias', 'godkand', pid)
    returning id into ide;
    insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, mandat, kommentar, kalla)
    values (pid, ide, 0, 0, 0, '{publicera}', 'Fixtur för självtest 378.', 'import');
    insert into zeus_projektbyggen (project_id, slug) values (pid, v_slug);
    perform set_config('zeus.projekt_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ)
    values ('[TEXTLÄGE] Självtest 378: bygg del 1.', coalesce(wsp, ws), pid, 'bygg') returning id into tk;
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering)
    values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Fixtur för 378","klart_nar":["x"],"sokvagar":["index.html"],"budget_sek":10}]'::jsonb,
            10, repeat('d', 64), 'forslag', 'Fixtur för självtest 378.') returning id into plan;
    insert into zeus_byggorder (plan_id, project_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, head_sha, pr_nummer, task_id)
    values (plan, pid, 1, 'Priser per timme', 'Fixtur för självtest 378.', array['x'], array['index.html'], 10, 'granskas', sha_head, 7, tk)
    returning id into o1;
    update zeus_byggorder set status = 'godkand', uppdaterad_at = now() where id = o1;
    perform set_config('zeus.byggorder_fn', '', true);
    if (select (status, verifierad_sha) is distinct from ('godkand'::text, sha_head) from zeus_byggorder where id = o1) then
      raise exception 'fixturens order är inte godkänd med verifierad_sha = head';
    end if;

    -- 3
    begin
      for j in 1 .. 2 loop
        begin
          perform set_config('zeus.projekt_fn', '1', true);
          if j = 2 then perform set_config('zeus.qa_fn', '1', true); end if;
          insert into agent_tasks (goal, workspace_id, projekt_id, projekt_typ, budget_sek, result)
          values ('[QA] Självtest 378.', coalesce(wsp, ws), pid, 'qa', 0, '{}');
          fel[3] := coalesce(fel[3] || '; ', '') || 'ett QA-uppdrag skapades (fall ' || j || ')';
        exception when others then
          if sqlerrm not like 'zeus_spärr: 378:%' then fel[3] := coalesce(fel[3] || '; ', '') || 'fall ' || j || ': ' || sqlerrm; end if;
        end;
      end loop;
      perform set_config('zeus.projekt_fn', '', true);
      perform set_config('zeus.qa_fn', '', true);
      foreach v in array array['{"role":"anon"}', inloggad, agare] loop
        begin
          perform set_config('request.jwt.claims', v, true);
          perform zeus_qa_prova(o1);
          fel[3] := coalesce(fel[3] || '; ', '') || 'zeus_qa_prova godtogs för ' || v;
        exception when others then
          if sqlerrm not like 'zeus_spärr: 378: bara molnet%' then fel[3] := coalesce(fel[3] || '; ', '') || sqlerrm; end if;
        end;
      end loop;
      perform set_config('request.jwt.claims', '', true);
    exception when others then fel[3] := coalesce(fel[3] || '; ', '') || sqlerrm;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.projekt_fn', '', true);
    perform set_config('zeus.qa_fn', '', true);

    -- 4 (och 3:s sista del: ett befintligt QA-uppdrag ändras aldrig)
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress);
      nyckel := r ->> 'nyckel';
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 24, array['31,5 öre']);
      perform set_config('request.jwt.claims', '', true);
      if exists (select 1 from agent_tasks where projekt_id = pid and projekt_typ = 'qa') then
        fel[4] := 'QA bedömde innan besöksraden kunde komma';
      end if;
      perform set_config('zeus.besok_fn', '1', true);
      insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
      values (pid, 'sidvisning', '/', jsonb_build_object('source', 'zeus-leveranskvitto', 'content', nyckel), repeat('6', 64));
      perform set_config('zeus.besok_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_leveranskvitto_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'status' <> 'klar' then raise exception 'fixturens kvitto blev inte klart: %', r; end if;
      select * into t from agent_tasks where projekt_id = pid and projekt_typ = 'qa';
      select * into rad from zeus_rollhandelse where projekt_id = pid and roll = 'qa' order by id desc limit 1;
      if (select count(*) from agent_tasks where projekt_id = pid and projekt_typ = 'qa') <> 1
         or t.status <> 'completed' or t.id = tk or t.result::jsonb ->> 'utfall' <> 'godkant'
         or t.result::jsonb ->> 'bygg_task_id' <> tk::text or t.result::jsonb ->> 'nyckel' <> nyckel
         or coalesce(t.budget_sek, -1) <> 0 or t.claimed_by is not null then
        fel[4] := coalesce(fel[4] || '; ', '') || 'QA-uppdraget blev ' || coalesce(t.status || ' ' || t.result, 'inget');
      end if;
      if rad.id is null or rad.status <> 'klar' or rad.kalla <> 'roll' or rad.vad <> 'Godkände leveransen av del 1: Priser per timme'
         or rad.belagg not like 'PR #7, merge ' || sha_merge || ', kvitto ' || nyckel || ', uppdrag %'
         or rad.varfor not like '%24 priser%' or rad.nasta_steg <> 'Projektledaren tar emot godkännandet.' then
        fel[4] := coalesce(fel[4] || '; ', '') || 'roll-loggen fick ' || coalesce(rad.status || ' / ' || rad.vad || ' / ' || rad.varfor || ' / ' || rad.belagg, 'ingen rad');
      end if;
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_qa_prova(o1);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress);
      perform set_config('request.jwt.claims', '', true);
      if (select count(*) from agent_tasks where projekt_id = pid and projekt_typ = 'qa') <> 1
         or (select count(*) from zeus_rollhandelse where projekt_id = pid and roll = 'qa' and kalla = 'roll') <> 1 then
        fel[4] := coalesce(fel[4] || '; ', '') || 'samma läge igen gav ett nytt utfall';
      end if;
      begin
        update agent_tasks set result = '{"utfall":"underkant"}' where id = t.id;
        fel[3] := coalesce(fel[3] || '; ', '') || 'QA-uppdragets utfall ändrades';
      exception when others then
        if sqlerrm not like 'zeus_spärr: 378:%' then fel[3] := coalesce(fel[3] || '; ', '') || sqlerrm; end if;
      end;
      begin
        update agent_tasks set status = 'pending' where id = t.id;
        fel[3] := coalesce(fel[3] || '; ', '') || 'QA-uppdraget blev pending';
      exception when others then
        if sqlerrm not like 'zeus_spärr: 378:%' and sqlerrm not like 'zeus_spärr: ett historiskt%' then
          fel[3] := coalesce(fel[3] || '; ', '') || sqlerrm;
        end if;
      end;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[4] := coalesce(fel[4] || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.besok_fn', '', true);

    -- 5
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress);
      nyckel := r ->> 'nyckel';
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 0, '{}');
      r := zeus_projekt_leveranskvitto_prova(o1);
      r := zeus_qa_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      select * into t from agent_tasks where projekt_id = pid and projekt_typ = 'qa';
      select * into rad from zeus_rollhandelse where projekt_id = pid and roll = 'qa' order by id desc limit 1;
      if (select count(*) from agent_tasks where projekt_id = pid and projekt_typ = 'qa') <> 1
         or t.result::jsonb ->> 'utfall' <> 'underkant' or t.result::jsonb -> 'saknas' <> '["webblasarprov"]'::jsonb
         or t.result::jsonb #>> '{aterskapa,0}' <> 'Öppna ' || v_adress || '/?utm_source=zeus-leveranskvitto&utm_content=' || nyckel || ' i Chrome.'
         or t.result::jsonb -> 'fel' ->> 0 <> 'sidan visade inga priser i Chrome' then
        fel[5] := 'QA-uppdraget blev ' || coalesce(t.result, 'inget');
      end if;
      if rad.id is null or rad.status <> 'hinder' or rad.vad <> 'Underkände leveransen av del 1: Priser per timme'
         or rad.varfor <> 'Leveranskvittot: sidan visade inga priser i Chrome.'
         or rad.nasta_steg <> 'Återskapa: öppna ' || v_adress || '/?utm_source=zeus-leveranskvitto&utm_content=' || nyckel
                              || '. Projektledaren beställer rättning eller släpper leveransen.' then
        fel[5] := coalesce(fel[5] || '; ', '') || 'roll-loggen fick ' || coalesce(rad.status || ' / ' || rad.varfor || ' / ' || rad.nasta_steg, 'ingen rad');
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[5] := coalesce(fel[5] || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 6
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'klar', v_adress);
      r := zeus_projekt_webblasarprov_moln(o1, v_adress, true, 12, array['30 öre']);
      r := zeus_projekt_leveranskvitto_prova(o1);
      r := zeus_qa_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'utfall' <> 'vantar' or exists (select 1 from agent_tasks where projekt_id = pid and projekt_typ = 'qa')
         or exists (select 1 from zeus_rollhandelse where projekt_id = pid and roll = 'qa' and kalla = 'roll') then
        fel[6] := 'QA väntade inte inom fönstret: ' || r::text;
      end if;
      -- Fönstret har gått ut: provet flyttas tre minuter bakåt.
      perform set_config('zeus.leveranskvitto_fn', '1', true);
      update zeus_projekt_leveranskvitton set webblasarprov_at = now() - interval '3 minutes',
             prov_start_at = now() - interval '4 minutes' where order_id = o1;
      perform set_config('zeus.leveranskvitto_fn', '', true);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_qa_prova(o1);
      perform set_config('request.jwt.claims', '', true);
      select * into rad from zeus_rollhandelse where projekt_id = pid and roll = 'qa' order by id desc limit 1;
      if r ->> 'utfall' <> 'underkant' or r -> 'saknas' <> '["besoksrad"]'::jsonb
         or rad.varfor <> 'Leveranskvittot: ingen sidvisning med kvittots nyckel kom under provet.' or rad.status <> 'hinder' then
        fel[6] := coalesce(fel[6] || '; ', '') || 'efter fönstret: ' || r::text;
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[6] := coalesce(fel[6] || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.leveranskvitto_fn', '', true);

    -- 7
    begin
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'fel', v_adress);
      perform set_config('request.jwt.claims', '', true);
      select * into t from agent_tasks where projekt_id = pid and projekt_typ = 'qa';
      if t.id is null or t.result::jsonb ->> 'utfall' <> 'underkant' or t.result::jsonb ->> 'korning' <> 'fel'
         or t.result::jsonb #>> '{aterskapa,1}' not like '%' || sha_merge || '%'
         or t.result::jsonb -> 'fel' ? 'Vercel har inte publicerat merge-commiten (status fel)' is not true then
        fel[7] := 'Vercels fel gav ' || coalesce(t.result, 'inget QA-uppdrag');
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[7] := coalesce(fel[7] || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);

    -- 8
    begin
      perform set_config('zeus.rollmandat_fn', '1', true);
      delete from zeus_rollmandat where roll = 'qa' and handling = 'bedom_leverans';
      perform set_config('zeus.rollmandat_fn', '', true);
      n := (select count(*) from zeus_rollhandelse where projekt_id = pid2);
      perform set_config('request.jwt.claims', tjanst, true);
      r := zeus_projekt_publicerad_moln(o1, sha_last, sha_merge, 'fel', v_adress);
      perform set_config('request.jwt.claims', '', true);
      if r ->> 'korning' <> 'fel' or not exists (select 1 from zeus_projekt_leveranskvitton where order_id = o1) then
        fel[8] := 'kvittot skrevs inte: ' || r::text;
      end if;
      if exists (select 1 from agent_tasks where projekt_id = pid and projekt_typ = 'qa')
         or exists (select 1 from zeus_rollhandelse where projekt_id = pid and roll = 'qa' and kalla = 'roll') then
        fel[8] := coalesce(fel[8] || '; ', '') || 'QA bedömde utan mandat';
      end if;
      perform set_config('request.jwt.claims', tjanst, true);
      begin
        perform zeus_qa_prova(o1);
        fel[8] := coalesce(fel[8] || '; ', '') || 'zeus_qa_prova bedömde utan mandat';
      exception when others then
        if sqlerrm not like 'zeus_spärr: 378: QA saknar mandatet%' then fel[8] := coalesce(fel[8] || '; ', '') || sqlerrm; end if;
      end;
      perform set_config('request.jwt.claims', '', true);
      if (select count(*) from zeus_rollhandelse where projekt_id = pid2) <> n
         or exists (select 1 from agent_tasks where projekt_id = pid2 and projekt_typ = 'qa') then
        fel[8] := coalesce(fel[8] || '; ', '') || 'QA skrev i ett annat projekt';
      end if;
      raise exception '%', rulla;
    exception when others then
      if sqlerrm <> rulla then fel[8] := coalesce(fel[8] || '; ', '') || sqlerrm; end if;
    end;
    perform set_config('request.jwt.claims', '', true);
    perform set_config('zeus.rollmandat_fn', '', true);
    raise exception '%', rulla;
  exception when others then
    if sqlerrm <> rulla then
      for j in 3 .. 8 loop fel[j] := coalesce(fel[j], 'fixturen: ' || sqlerrm); end loop;
    end if;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.byggorder_fn', '', true);
  perform set_config('zeus.projekt_fn', '', true);
  perform set_config('zeus.besok_fn', '', true);
  perform set_config('zeus.leveranskvitto_fn', '', true);
  perform set_config('zeus.rollmandat_fn', '', true);
  perform set_config('zeus.qa_fn', '', true);
  for j in 1 .. 8 loop
    test := namn[j]; ok := fel[j] is null; detalj := coalesce(fel[j], 'ok'); return next;
  end loop;
end $$;
revoke all on function public.zeus_selftest_qa_378() from public, anon, authenticated, service_role;

-- ================================================================ kontroll efteråt: källor, rättigheter och självtestet
do $efter378$
declare
  r record;
  st record;
begin
  for r in select * from (values
      ('public.zeus_rollmandat_guard()', '9ce113013a0fcf9d7064fbc89799c2c6', '{postgres=X/postgres}'),
      ('public.zeus_rollmandat_tillater(text,text)', '38fa66ba235d9b9d14e3ba26805a7825', '{postgres=X/postgres}'),
      ('public.zeus_uppdrag_qa_guard()', 'a9bb165d1293219691eb2102690e5625', '{postgres=X/postgres}'),
      ('public.zeus_qa_bedom(uuid)', '609f3f12f97b8683573ad1e298af9eae', '{postgres=X/postgres}'),
      ('public.zeus_qa_efter_kvitto()', '031f647693ed354f0aafe516ab14ce98', '{postgres=X/postgres}'),
      ('public.zeus_qa_prova(uuid)', '318bc6ed0232200360493679d2acee68', '{postgres=X/postgres,service_role=X/postgres}'),
      ('public.zeus_selftest_qa_378()', 'cea8dcf1f541139c4fe79a36a5c39de3', '{postgres=X/postgres}')) x(fn, efter, acl) loop
    if not exists (select 1 from pg_proc p where p.oid = to_regprocedure(r.fn)
                     and md5(pg_get_functiondef(p.oid)) = r.efter and p.prosecdef
                     and pg_get_userbyid(p.proowner) = 'postgres' and p.proacl::text = r.acl
                     and p.proconfig = array['search_path=public, pg_temp']) then
      raise exception 'zeus_spärr: 378: % har inte 378:s källa, ägare, ACL och search_path (md5 %)', r.fn,
        coalesce(md5(pg_get_functiondef(to_regprocedure(r.fn))), 'saknas');
    end if;
  end loop;
  if (select array_agg(a::text order by a::text) from pg_class c, unnest(c.relacl) a
       where c.oid = 'public.zeus_rollmandat'::regclass and a::text not like 'postgres=%')
       is distinct from array['authenticated=r/postgres']
     or not (select c.relrowsecurity from pg_class c where c.oid = 'public.zeus_rollmandat'::regclass) then
    raise exception 'zeus_spärr: 378: zeus_rollmandat har inte 378:s rättigheter och RLS';
  end if;
  select count(*) filter (where s.ok is true) as gron, count(*) as alla,
         string_agg(s.test || ': ' || s.detalj, '; ') filter (where s.ok is not true) as roda
    into st from public.zeus_selftest_qa_378() s;
  if st.alla <> 8 or st.gron <> 8 then
    raise exception 'zeus_spärr: 378: självtestet är inte 8/8 (%/%): %', st.gron, st.alla, coalesce(st.roda, '');
  end if;
end $efter378$;
