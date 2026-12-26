-- 515: ägaren kan låta Zeus försöka igen också med en del som publiceringskontrollen (K1) har stoppat.
--
-- Felet: 513 gäller bara granskarens sakfel. Pants del 9 klarade granskningen men stoppades av K1 ("målytor", för små länkar)
-- tills Zeus egna försök var slut 2026-12-26. Då beställde 367 en helt ny plan i stället för att låta ägaren avgöra, och
-- den nya planen saknade två av delarna som ägaren hade godkänt.
--
-- 515 låter 508 och 513 behandla "K1 stoppar ..." som ett sakfel: ägaren får frågan om ett nytt försök, 367 planerar inte om
-- delen så länge frågan finns, och byggaren får felet i uppdraget. Gränsen på två nya försök per del, spärren på
-- zeus_byggorder och granskningen är oförändrade. "K1 kunde inte verifiera" är inget fel på sidorna: ensamt omfattas det
-- inte, men efter ett "K1 stoppar" är det första felet kvar. Saknar K1 uppgifter om projektet kan byggaren inte rätta det;
-- då får Claude ett ärende i stället för ägaren en fråga, och 367 planerar inte om (508).
-- Rökprovets sandlåda omfattas inte: där ska inget kort läggas hos ägaren.
--
-- Sex funktioner från 508 och 513 byts, med md5-kontroll före och efter. Tre nya hjälpfunktioner utan API-roll. En del som
-- redan står stoppad av K1 i en gällande plan, utan fråga hos ägaren, får frågan när 515 installeras. Inget startas.
-- Inga tabeller, triggrar, policyer, inställningar eller cron-jobb. Kör i en transaktion. Kräver inte 514.
-- Återställning: supabase/rollback/515_omstart_efter_k1.sql. Prov: tests/db/omstart_k1_515.sql.

do $sparr515$
begin
  if to_regprocedure('public.zeus_stoppfel_515(text)') is not null then
    raise exception '515: redan installerad';
  end if;
end $sparr515$;
do $fore515$
declare
  r record;
begin
  for r in select * from (values
    ('public.zeus_sakfel_kvar_508(uuid)', '81aac15363a85aed901e09cfcc4a1105'),
    ('public.zeus_sakfel_till_agaren_508()', '7557a3da9de466355843e1ef66554e09'),
    ('public.zeus_omstart_hinder_513(uuid)', '184310a061f4a33554442ab4b7c78e0a'),
    ('public.zeus_omstart_mal_513(text,text,text,text)', '5f7e6398e156f5f4174d06efbbedccc8'),
    ('public.zeus_omstart_senast_513(text)', '8cf7dd78438b6366ba167c046ca8ff3d'),
    ('public.zeus_omstart_text_513(uuid)', '22a800d3713c13b5c6ededea75d96216')) v(fn, summa) loop
    if to_regprocedure(r.fn) is null or md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.summa then
      raise exception '515: oväntad version av %', r.fn;
    end if;
  end loop;
end $fore515$;

-- Stopp som ett nytt försök inte kan rätta: uppgifter om projektet som Zeus saknar (scripts/publiceringsgrind.py). Annars null.
create function public.zeus_stoppinstallning_515(p_fel text) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select 'Publiceringskontrollen saknar uppgifter om projektet, och det rättas inte av ett nytt försök: ' || string_agg(x.klartext, ', ' order by x.nr) || '.'
    from (values (1, 'DPIA', 'dataskyddsbedömningen (DPIA)'), (2, 'S11', 'säkerhetskraven (S11)'),
                 (3, 'projektklass eller skuggläge', 'projektklassen eller skuggläget')) x(nr, ord, klartext)
   where p_fel like 'K1 %' and p_fel ~ ('(^|[ ,])' || x.ord || '(,|$)')
$fn$;
revoke all on function public.zeus_stoppinstallning_515(text) from public, anon, authenticated, service_role;

-- Vem som fann felet, i början av en mening.
create function public.zeus_stoppkalla_515(p_fel text) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select case when p_fel like 'K1 %' then 'Publiceringskontrollen' else 'Granskaren' end
$fn$;
revoke all on function public.zeus_stoppkalla_515(text) from public, anon, authenticated, service_role;

-- Felet utan inledning. Publiceringskontrollens ord för små länkar och knappar skrivs ut i klartext.
create function public.zeus_stoppfel_515(p_fel text) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select case when p_fel like 'K1 %'
              then replace(regexp_replace(p_fel, '^K1 stoppar[^.:]*[.:] ', ''), 'målytor', 'länkar eller knappar är för små att trycka på (målytor)')
              else regexp_replace(p_fel, '^Granskaren: Sakfel: ', '') end
$fn$;
revoke all on function public.zeus_stoppfel_515(text) from public, anon, authenticated, service_role;

create or replace function public.zeus_sakfel_kvar_508(p_order uuid) returns text
language sql stable security definer set search_path = public, pg_temp as $fn$
  -- 515: publiceringskontrollens "K1 stoppar" är ett fel på samma sätt, utom i rökprovets sandlåda. "K1 kunde inte verifiera"
  -- visar att granskaren har godkänt koden, men inte att ett fel som K1 redan har funnit är rättat.
  select case when x.utfall like 'K1 stoppar %' then case when x.project_id is distinct from zeus_rokprov_projekt() then x.utfall end
              when x.utfall like 'Granskaren: Sakfel: %'
                and not exists (select 1 from zeus_byggorder y where y.plan_id = x.plan_id and y.del_nr = x.del_nr
                                  and y.forsok > x.forsok and y.forsok <= o.forsok and y.utfall like 'K1 kunde inte %') then x.utfall end
    from zeus_byggorder o join zeus_byggorder x on x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok <= o.forsok
   where o.id = p_order
     and (x.utfall like 'Granskaren: Sakfel: %' or (x.utfall like 'K1 %' and x.utfall not like 'K1 kunde inte %') or x.utfall like 'Godkänd men %')
   order by x.forsok desc limit 1
$fn$;

create or replace function public.zeus_sakfel_till_agaren_508() returns trigger
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  v_sakfel text;
  v_fraga uuid;
  v_arende uuid;
  v_hinder text;
begin
  select * into o from zeus_byggorder x where x.id::text = new.data ->> 'order' and x.status = 'stoppad';
  v_sakfel := zeus_sakfel_kvar_508(o.id);
  -- Hämtas ordern igen drar 339 tillbaka frågan (inaktuell); stoppas den sedan på nytt ska ägaren få den igen.
  if v_sakfel is null or exists (
       select 1 from agent_events e
        where e.event_type = 'sakfel_till_agaren_508' and e.data ->> 'order' = o.id::text
          and (exists (select 1 from zeus_agarbeslut b where b.id::text = e.data ->> 'fraga' and b.status <> 'inaktuell')
               or exists (select 1 from zeus_arende a where a.id::text = e.data ->> 'arende' and a.status in ('oppen', 'pagar')))) then
    return null;
  end if;
  -- Utan 424:s händelse skulle 339 dra tillbaka frågan och bygga om delen med en annan modellfamilj. Den här triggern
  -- ställer frågan när händelsen loggas.
  if new.event_type <> 'byggorder_tekniskt_stopp_424' then
    insert into agent_events (task_id, event_type, data)
    values (o.task_id, 'byggorder_tekniskt_stopp_424', jsonb_build_object('order', o.id, 'project_id', o.project_id,
            'plan_id', o.plan_id, 'del_nr', o.del_nr, 'forsok', o.forsok, 'via', 'sakfel508', 'skal', left(v_sakfel, 1000)));
    return null;
  end if;
  begin
    if zeus_stoppinstallning_515(v_sakfel) is not null then
      raise exception '%', zeus_stoppinstallning_515(v_sakfel);
    end if;
    v_fraga := zeus_stopp_fraga_339(o.id, zeus_stoppkalla_515(v_sakfel) || ' fann ett fel som inte är rättat, och Zeus kan inte rätta det själv. '
      || 'Inget är mergat; du avgör hur delen går vidare.'
      || case when o.utfall is distinct from v_sakfel then ' Felet: ' || zeus_stoppfel_515(v_sakfel) else '' end);
    if v_fraga is not null and not exists (select 1 from zeus_agarbeslut b where b.id = v_fraga and b.status = 'vantar') then
      v_hinder := 'ägaren har redan svarat på en tidigare fråga om delen (' || v_fraga || ').';
      v_fraga := null;
    end if;
  exception when others then
    v_hinder := left(sqlerrm, 500);
  end;
  if v_fraga is null then
    v_arende := zeus_arende_oppna(jsonb_build_object(
      'klass', 'arbete', 'kalla', 'stoppad_del', 'ansvarig', 'claude', 'project_id', o.project_id, 'order_id', o.id,
      'signatur', zeus_stopp_bunt_339(o.plan_id, o.del_nr) || ':' || o.id::text,
      'rubrik', left(case when v_sakfel like 'K1 %' then 'Publiceringskontrollen' else 'Sakfel' end || ' stoppar del ' || o.del_nr || ' ' || o.titel, 200),
      'beskrivning', left(zeus_stoppkalla_515(v_sakfel) || ' fann ett fel som inte är rättat, och Zeus kan inte rätta det själv. ' || v_sakfel
                          || E'\n' || 'Ägaren har inte fått frågan: ' || coalesce(v_hinder, 'den blev ett ärende i stället för ett kort.'), 4000),
      'nasta_atgard', 'Claude: häv hindret och låt ägaren avgöra hur delen går vidare. Zeus gör inget eget försök och planerar inte om delen (508).',
      'underlag', jsonb_build_object('migration', '508', 'typ', 'sakfel', 'plan', o.plan_id, 'del_nr', o.del_nr, 'order', o.id,
                                     'hinder', v_hinder)));
  end if;
  insert into agent_events (task_id, event_type, data)
  values (o.task_id, 'sakfel_till_agaren_508', jsonb_build_object('order', o.id, 'project_id', o.project_id,
          'fraga', v_fraga, 'arende', v_arende, 'hinder', v_hinder));
  return null;
exception when others then
  insert into agent_events (event_type, data)
  values ('sakfel508_fel', jsonb_build_object('order', new.data ->> 'order', 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
  return null;
end $fn$;

create or replace function public.zeus_omstart_hinder_513(p_order uuid) returns text
language plpgsql stable security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or o.status <> 'stoppad'
     or exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok > o.forsok) then
    return 'Delen är inte stoppad.';
  end if;
  if not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
    return 'Planen gäller inte längre.';
  end if;
  if not exists (select 1 from board_projects bp where bp.id = o.project_id and bp.status = 'aktiv'
                   and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)) then
    return 'Projektet är inte aktivt.';
  end if;
  if zeus_sakfel_kvar_508(o.id) is null then
    return 'Delen stoppades inte av ett fel från granskaren eller publiceringskontrollen.';
  end if;
  if zeus_stoppinstallning_515(zeus_sakfel_kvar_508(o.id)) is not null then
    return zeus_stoppinstallning_515(zeus_sakfel_kvar_508(o.id));
  end if;
  if (select count(*) from agent_events e where e.event_type = 'omstart_513'
        and e.data ->> 'plan' = o.plan_id::text and e.data ->> 'del_nr' = o.del_nr::text) >= 2 then
    return 'Delen har redan fått två nya försök.';
  end if;
  if o.budget_sek > zeus_byggplan_kvar(o.project_id) then
    return 'Byggbudgeten räcker inte till ett nytt försök.';
  end if;
  return null;
end $fn$;

create or replace function public.zeus_omstart_mal_513(p_mal text, p_sakfel text, p_senast text, p_kommentar text) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select left(case when length(p_mal) + length(t.x) > 4000 then split_part(p_mal, E'\n\nNytt försök efter ägarens ja.', 1) else p_mal end,
              4000 - length(t.x)) || t.x
    from (select E'\n\nNytt försök efter ägarens ja. ' || case when p_sakfel like 'K1 %' then 'Publiceringskontrollens fel: ' else 'Granskarens fel i koden: ' end
                 || left(regexp_replace(p_sakfel, '^Granskaren: Sakfel: ', ''), 1500)
                 || coalesce(E'\nDet senaste försöket stoppades av: ' || left(p_senast, 400), '')
                 || E'\nRätta det och lägg till prov som visar att felet är borta. Allt annat i delen gäller som förut.'
                 || coalesce(E'\nÄgarens kommentar: ' || left(nullif(btrim(p_kommentar), ''), 1000), '') as x) t
$fn$;

create or replace function public.zeus_omstart_senast_513(p_utfall text) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select case when p_utfall !~ '^(Granskaren: Sakfel|K1 stoppar[^.:]*)[.:] ' then nullif(btrim(regexp_replace(p_utfall, '\s+', ' ', 'g')), '') end
$fn$;

create or replace function public.zeus_omstart_text_513(p_order uuid) returns jsonb
language sql stable security definer set search_path = public, pg_temp as $fn$
  select jsonb_build_object(
           'rubrik', left('Ska Zeus försöka igen med del ' || o.del_nr || ' i ' || split_part(bp.name, ':', 1) || ': ' || o.titel, 200),
           'forklaring', zeus_stoppkalla_515(f.fel) || ' hittade ett fel' || case when f.fel like 'K1 %' then ' på sidorna' else ' i koden' end
             || ', och Zeus egna försök är slut. Inget av koden är inlagt.' || E'\n'
             || 'Felet: ' || left(regexp_replace(zeus_stoppfel_515(f.fel), '\s+', ' ', 'g'), 700)
             || coalesce(E'\nDet senaste försöket stoppades av något annat: ' || left(zeus_omstart_senast_513(o.utfall), 300), ''),
           'rekommendation', 'Ja – ett nytt försök med samma del. Byggaren får veta vad felet är.',
           'risk', 'Kontrollerna kan hitta ett nytt fel. Då står delen still igen och du får en ny fråga.'
             || coalesce(' Förra försöket kostade ' || replace(round(o.kostnad_sek, 2)::text, '.', ',') || ' kr.', '')
             || case when exists (select 1 from zeus_byggplaner y join zeus_byggplaner pl on pl.id = o.plan_id
                                   where y.project_id = o.project_id and y.version > pl.version and y.status = 'forslag')
                     then ' En ny plan väntar också på ditt svar. Godkänner du den avbryts det nya försöket.' else '' end,
           'alternativ', jsonb_build_array('Ja: försök igen med samma del', 'Nej: delen står kvar stoppad'),
           'vid_ja', 'Zeus bygger delen en gång till med felet i uppdraget. Koden granskas igen innan något läggs in.',
           'vid_nej', 'Delen står kvar stoppad och Zeus frågar inte igen om den. Att hoppa över delen eller stoppa planen gör du i Styrning.')
    from zeus_byggorder o join board_projects bp on bp.id = o.project_id
         cross join lateral (select zeus_sakfel_kvar_508(o.id) as fel) f
   where o.id = p_order
$fn$;

revoke all on function public.zeus_sakfel_kvar_508(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_sakfel_till_agaren_508() from public, anon, authenticated, service_role;
revoke all on function public.zeus_omstart_hinder_513(uuid) from public, anon, authenticated, service_role;
revoke all on function public.zeus_omstart_mal_513(text, text, text, text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_omstart_senast_513(text) from public, anon, authenticated, service_role;
revoke all on function public.zeus_omstart_text_513(uuid) from public, anon, authenticated, service_role;

do $efter515$
declare
  r record;
begin
  for r in select * from (values
    ('public.zeus_sakfel_kvar_508(uuid)', '61ea95cd986ebe4530dca7860de4b62c'),
    ('public.zeus_sakfel_till_agaren_508()', '3f8ecf23fbfaf8f1b40c6112d0773b58'),
    ('public.zeus_omstart_hinder_513(uuid)', '4c3cad21a9a023a98b466701b37940d3'),
    ('public.zeus_omstart_mal_513(text,text,text,text)', 'a12f28a0d843ee79d9fbf606f758cfdf'),
    ('public.zeus_omstart_senast_513(text)', '11bb55d0344a236c78be069883a3ead5'),
    ('public.zeus_omstart_text_513(uuid)', 'c6770458e0c358d9bf28db8b8ff7a312')) v(fn, summa) loop
    if to_regprocedure(r.fn) is null or md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.summa then
      raise exception '515: fick inte den förväntade versionen av %', r.fn;
    end if;
  end loop;
end $efter515$;

-- Delar som redan står stoppade av K1: samma fråga och samma händelse som 508 ger vid ett nytt stopp. 513:s trigger gör
-- frågan till ett kort om ett nytt försök. Ett fel på en del stoppar inte de andra.
do $kort515$
declare
  r record;
  v_fraga uuid;
begin
  for r in
    select o.id, o.task_id, o.project_id from zeus_byggorder o
     where o.status = 'stoppad' and o.utfall like 'K1 stoppar %' and zeus_omstart_hinder_513(o.id) is null
       and zeus_stopp_forsok_hinder_339(o.id) is not null  -- annars gör 339 ett eget försök
       and not exists (select 1 from zeus_agarbeslut b where b.status <> 'inaktuell'
                         and b.bunt in (zeus_stopp_bunt_339(o.plan_id, o.del_nr), zeus_omstart_bunt_513(o.plan_id, o.del_nr)))
     order by o.uppdaterad_at, o.id
  loop
    begin
      v_fraga := zeus_stopp_fraga_339(r.id, 'Publiceringskontrollen fann ett fel som inte är rättat, och Zeus kan inte rätta det själv.');
      insert into agent_events (task_id, event_type, data)
      values (r.task_id, 'sakfel_till_agaren_508', jsonb_build_object('order', r.id, 'project_id', r.project_id,
              'fraga', v_fraga, 'arende', null, 'hinder', null, 'via', '515'));
    exception when others then
      insert into agent_events (event_type, data)
      values ('omstart_fel_513', jsonb_build_object('order', r.id, 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
end $kort515$;

create function public.zeus_selftest_omstart_k1_515() returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $prov515$
declare
  k text := 'K1 stoppar publicering. målytor';
  s text := 'Granskaren: Sakfel: fel summa.';
begin
  return query select '1. Ingen API-roll får funktionerna',
    (select count(*) = 4 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '_515$')
      and not exists (select 1 from pg_proc p cross join unnest(array['anon', 'authenticated', 'service_role']) r
                       where p.pronamespace = 'public'::regnamespace and (p.proname ~ '_(513|515)$' or p.proname in ('zeus_sakfel_kvar_508', 'zeus_sakfel_till_agaren_508'))
                         and has_function_privilege(r, p.oid, 'execute')), null::text;
  return query select '2. K1:s fel når uppdraget, med ordet som ger byggaren måtten',
    zeus_omstart_mal_513('Bygg sidan.', k, null, null) like E'Bygg sidan.\n\n%Publiceringskontrollens fel: K1 stoppar publicering. målytor\nRätta det%'
      and zeus_omstart_mal_513('Bygg sidan.', s, null, null) like '%Granskarens fel i koden: fel summa.%', null::text;
  return query select '3. Felet upprepas inte som något annat, och andra stopp syns',
    zeus_omstart_senast_513(k) is null and zeus_omstart_senast_513(s) is null
      and zeus_omstart_senast_513('K1 kunde inte verifiera bygget. APIError') is not null and zeus_omstart_senast_513('CI är röd') = 'CI är röd', null::text;
  return query select '4. Ägaren får felet i klartext',
    zeus_stoppkalla_515(k) = 'Publiceringskontrollen' and zeus_stoppkalla_515(s) = 'Granskaren' and zeus_stoppfel_515(s) = 'fel summa.'
      and zeus_stoppfel_515(k) = 'länkar eller knappar är för små att trycka på (målytor)', null::text;
  return query select '5. Saknade uppgifter om projektet är inget som byggaren kan rätta',
    zeus_stoppinstallning_515(k) is null and zeus_stoppinstallning_515(s || ' DPIA') is null
      and zeus_stoppinstallning_515('K1 stoppar publicering. DPIA, S11, målytor') like '%(DPIA), säkerhetskraven (S11).'
      and zeus_stoppinstallning_515('K1 stoppar publicering. projektklass eller skuggläge') like '%skuggläget.', null::text;
end $prov515$;
revoke all on function public.zeus_selftest_omstart_k1_515() from public, anon, authenticated, service_role;

do $slut515$
declare r record;
begin
  for r in select * from public.zeus_selftest_omstart_k1_515() union all select * from public.zeus_selftest_omstart_513()
           union all select * from public.zeus_selftest_granskningens_utfall_508() loop
    if r.ok is not true then
      raise exception '515: självtestet faller: % (%)', r.test, coalesce(r.detalj, '');
    end if;
  end loop;
end $slut515$;
