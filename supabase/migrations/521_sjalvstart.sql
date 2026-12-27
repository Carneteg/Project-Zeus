-- 521: Zeus startar själv om en stoppad del en gång, inom godkänd plan och budget.
--
-- Tobias beslut 2026-12-26: "Zeus startar om en stoppad del en gång utan att fråga dig, inom godkänd plan och budget".
-- Före 521 krävde varje omstart hans ja (513, 515) eller hans knapp i felkön, också när svaret var givet.
--
-- En omstart kostar ungefär lika mycket som delen, och samma fel ger samma stopp. Pants plan 12 visade när den lönar sig:
--   nytt_fel: det sista försöket fick ett sakfel eller ett K1-stopp som inget tidigare försök av delen har haft. Byggaren
--             har rättat det gamla och har aldrig fått chansen att rätta det nya (del 1, fem försök).
--   rattat:   någon har rättat orsaken i Zeus sedan stoppet. Beviset är en rad i zeus_ingrepp med orderns id och PR-nummer,
--             registrerad efter stoppet. Raden ska skrivas först när rättningen gäller i drift. Det gäller också delar som
--             ligger i felkön (röda kravprov, miljöfel).
-- Allt annat väntar som förut på ägaren eller Claude: samma fel igen, en order som inte går att bygga, uppgifter som saknas.
--
-- Gränser: en gång per del i planen, oavsett väg, och aldrig efter en omstart som ägaren har sagt ja till. Aldrig när ägaren
-- har svarat på en fråga om delen eller avfärdat den, när ett planförslag väntar på ägaren, vid nödstopp, paus eller stoppat
-- kort, 03:00–03:45, i rökprovets sandlåda eller vid skyddsregler, styrflaggor och kostnadstak. Projektets byggbudget ska
-- räcka till det dyraste försöket hittills (zeus_byggplan_kvar säger alltid ja sedan 252) och månadstaket får inte vara
-- nått. Granskning och K1 är oförändrade.
--
-- Svepet hänger på 513:s (var tionde minut); ägarens kort om delen kan därför synas i upp till tio minuter och avslutas sedan.
-- En funktion byts med md5-kontroll före och efter. Sju nya funktioner utan API-roll. Inga tabeller, triggrar, policyer,
-- inställningar eller cron-jobb. Installationen startar inget; nästa svep gör det. Kör i en transaktion.
-- Återställning: supabase/rollback/521_sjalvstart.sql. Prov: tests/db/sjalvstart_521.sql.

do $sparr521$
begin
  if to_regprocedure('public.zeus_sjalvstart_svep_521()') is not null then
    raise exception '521: redan installerad';
  end if;
  if to_regprocedure('public.zeus_stoppinstallning_515(text)') is null or to_regclass('public.zeus_ingrepp') is null then
    raise exception '521 kräver 442, 513 och 515';
  end if;
end $sparr521$;

-- Det som ett stopp pekar ut: K1:s kontroller, eller filerna före kolon i granskarens fynd (" | " skiljer fynden åt).
-- Null när stoppet är av en annan sort eller när ett fynd inte namnger någon fil; då går det inte att säga om felet är nytt.
create function public.zeus_felpunkter_521(p_utfall text) returns text[]
language plpgsql immutable set search_path = public, pg_temp as $fn$
declare
  v text[] := '{}';
  f text;
  p text[];
begin
  if p_utfall like 'K1 stoppar %' then
    select array_agg(distinct 'K1 ' || btrim(x)) into v
      -- 339 kan ha lagt till en mening sist i utfallet.
      from unnest(string_to_array(regexp_replace(regexp_replace(p_utfall, '\s339: .*$', ''), '^K1 stoppar[^.:]*[.:]\s*', ''), ',')) x where btrim(x) <> '';
    return v;
  elsif coalesce(p_utfall, '') not like 'Granskaren: Sakfel: %' then
    return null;
  end if;
  foreach f in array string_to_array(substr(p_utfall, 21), ' | ') loop
    -- Byggjournalen heter olika i varje försök.
    select array_agg(distinct regexp_replace(regexp_replace(m[1], '^\./', ''), '^docs/zeus/builds/.*', 'docs/zeus/builds')) into p
      from regexp_matches(split_part(f, ': ', 1), '([][A-Za-z0-9_.@/-]*[A-Za-z0-9_\]-]\.[a-z][a-z0-9]{0,4})(?![A-Za-z0-9])', 'g') m;
    if p is null then
      return null;
    end if;
    v := v || p;
  end loop;
  return v;
end $fn$;
revoke all on function public.zeus_felpunkter_521(text) from public, anon, authenticated, service_role;

-- Varför en omstart lönar sig: {"skal": "nytt_fel"} eller {"skal": "rattat", "pr": n}. Null när den inte gör det.
create function public.zeus_sjalvstart_skal_521(p_order uuid) returns jsonb
language plpgsql stable security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  v_stopp timestamptz;
  v_pr int;
  v_nu text[];
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.status = 'stoppad' then
    v_stopp := o.uppdaterad_at;
  elsif o.status = 'planerad' then
    select coalesce(t.felko_at, t.completed_at) into v_stopp from agent_tasks t where t.id = o.task_id and t.status = 'failed' and t.i_felko;
  end if;
  if v_stopp is null then
    return null;
  end if;
  select i.pr_nummer into v_pr from zeus_ingrepp i
   where i.order_id = o.id and i.pr_nummer is not null and lower(i.repo) = 'carneteg/project-zeus' and i.skapad_at > v_stopp order by i.skapad_at desc, i.id limit 1;
  if v_pr is not null then
    return jsonb_build_object('skal', 'rattat', 'pr', v_pr);
  end if;
  v_nu := zeus_felpunkter_521(o.utfall);
  if o.status = 'stoppad' and v_nu is not null and zeus_stoppinstallning_515(o.utfall) is null
     and exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok < o.forsok)
     and not exists (select 1 from zeus_byggorder x
                      where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok < o.forsok
                        and (x.utfall like 'K1 stoppar %' or x.utfall like 'Granskaren: Sakfel: %')
                        and coalesce(zeus_felpunkter_521(x.utfall) && v_nu, true)) then
    return jsonb_build_object('skal', 'nytt_fel');
  end if;
  return null;
end $fn$;
revoke all on function public.zeus_sjalvstart_skal_521(uuid) from public, anon, authenticated, service_role;

-- Varför Zeus inte får starta om delen själv, annars null.
create function public.zeus_sjalvstart_hinder_521(p_order uuid) returns text
language plpgsql stable security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  v_fel text;
begin
  select * into o from zeus_byggorder where id = p_order;
  if o.id is null or exists (select 1 from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr and x.forsok > o.forsok) then
    return 'Delen har ett senare försök.';
  end if;
  if zeus_sjalvstart_skal_521(o.id) is null then
    return 'En omstart skulle ge samma stopp, eller så är delen inte stoppad.';
  end if;
  if exists (select 1 from agent_events e where e.event_type in ('omstart_513', 'sjalvstart_521')
               and e.data ->> 'plan' = o.plan_id::text and e.data ->> 'del_nr' = o.del_nr::text) then
    return 'Delen har redan startats om.';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    return 'Nödstoppet är på.';
  end if;
  if zeus_felko_nattfonster_419(now()) then
    return 'Inget startas 03:00–03:45.';
  end if;
  if o.project_id = zeus_rokprov_projekt() then
    return 'Rökprovets sandlåda startas inte om.';
  end if;
  if not exists (select 1 from zeus_byggplaner pl where pl.id = o.plan_id and pl.status = 'godkand') then
    return 'Planen gäller inte längre.';
  end if;
  if exists (select 1 from zeus_byggplaner pl where pl.project_id = o.project_id and pl.status = 'forslag')
     or exists (select 1 from agent_tasks t where t.goal like '[TEXTLÄGE] [BYGGPLAN ' || o.project_id || ']%'
                  and t.status in ('pending', 'claimed', 'running', 'waiting_approval')) then
    return 'En ny plan skrivs eller väntar på ägaren.';
  end if;
  if not exists (select 1 from board_projects bp where bp.id = o.project_id and bp.status = 'aktiv'
                   and bp.phase not in ('Pausat', 'Avvecklat') and not zeus_projekt_pausar(bp.id)) then
    return 'Projektet är inte aktivt.';
  end if;
  if zeus_kanvas_blockerar(o.id) then
    return 'Ägaren har pausat eller stoppat delens kort.';
  end if;
  if exists (select 1 from zeus_agarbeslut b where b.svar is not null and b.status <> 'inaktuell'
               and b.bunt in (zeus_stopp_bunt_339(o.plan_id, o.del_nr), zeus_omstart_bunt_513(o.plan_id, o.del_nr))) then
    return 'Ägaren har svarat på frågan om delen; svaret gäller.';
  end if;
  -- Zeus skriver samma händelse när uppdraget lämnar felkön av tekniska skäl (365, 424); bara ägarens gäller här.
  if o.utfall like 'Ägaren %' or exists (select 1 from agent_events e where e.task_id = o.task_id and e.event_type = 'felko_avfarda'
                                           and e.data ->> 'aktor' like 'ägaren%') then
    return 'Ägaren har stoppat eller avfärdat delen.';
  end if;
  v_fel := concat_ws(' ', o.utfall, (select concat_ws(' ', t.error, t.felko_orsak) from agent_tasks t where t.id = o.task_id and t.status = 'failed'));
  -- Orden prövas direkt: zeus_felsignatur och zeus_felklass_472 ger bara den första av flera klasser.
  if v_fel ~* '(skyddsregeln|governance_escalation|\[GOVERNANCE_FLAG\]|stoppad vid kostnadstak|budget_sp|budget tog slut)' then
    return 'Stoppet gäller en skyddsregel, en styrflagga eller pengar; det avgör ägaren.';
  end if;
  if exists (select 1 from zeus_moln_korningar k where k.task_id = o.task_id and k.status in ('begard', 'startad')) then
    return 'En körning pågår.';
  end if;
  -- Verkliga pengar: delens budget eller det dyraste försöket hittills, det som är störst. Samma belopp dras av för varje
  -- annan order som är på väg (uppdragets budget ingår redan i zeus_projekt_reserverat), annars kan två delar startas på
  -- pengar som räcker till en.
  if coalesce(zeus_projekt_bygg_budget(o.project_id) - zeus_projekt_forbrukat(o.project_id) - zeus_projekt_reserverat(o.project_id)
              - (select coalesce(sum(greatest(y.budget_sek, (select max(x.kostnad_sek) from zeus_byggorder x
                                                              where x.plan_id = y.plan_id and x.del_nr = y.del_nr))
                                     - coalesce(t.budget_sek, 0)), 0)
                   from zeus_byggorder y left join agent_tasks t on t.id = y.task_id
                  where y.project_id = o.project_id and y.id <> o.id and y.status in ('planerad', 'byggs')
                    and (t.id is null or t.status in ('pending', 'claimed', 'running', 'waiting_approval')))
              < (select greatest(o.budget_sek, max(x.kostnad_sek)) from zeus_byggorder x where x.plan_id = o.plan_id and x.del_nr = o.del_nr), true) then
    return 'Projektets byggbudget räcker inte till ett försök till.';
  end if;
  if zeus_budget_global_total() >= zeus_budget_globalt_tak() then
    return 'Månadstaket är nått.';
  end if;
  return null;
end $fn$;
revoke all on function public.zeus_sjalvstart_hinder_521(uuid) from public, anon, authenticated, service_role;

-- Uppdraget för det nya försöket. Felet klipps aldrig bort av ett långt mål. "K1 stoppar" står kvar ordagrant, så att
-- byggaren får K1:s mått (cloud/projektbygge.py).
create function public.zeus_sjalvstart_mal_521(p_mal text, p_utfall text, p_sakfel text, p_pr integer) returns text
language sql immutable set search_path = public, pg_temp as $fn$
  select left(p_mal, 4000 - length(t.x)) || t.x
    from (select E'\n\nNytt försök som Zeus startar själv. Det förra försöket stoppades av: ' || left(btrim(p_utfall), 1500)
                 || coalesce(E'\nEtt tidigare fel som inte är bekräftat rättat: ' || left(case when p_sakfel is distinct from p_utfall then p_sakfel end, 800), '')
                 || case when p_pr is null then E'\nRätta det och lägg till prov som visar att felet är borta.'
                         else E'\nOrsaken i Zeus är rättad sedan dess (PR ' || p_pr || '). Finns ett av felen kvar i delens kod, rätta det och lägg till prov.' end
                 || ' Allt annat i delen gäller som förut.' as x) t
$fn$;
revoke all on function public.zeus_sjalvstart_mal_521(text, text, text, integer) from public, anon, authenticated, service_role;

-- Startar om delen: en stoppad order får ett nytt försök, ett uppdrag i felkön körs igen. Falskt om det inte får ske.
create function public.zeus_sjalvstart_521(p_order uuid) returns boolean
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  o zeus_byggorder;
  s jsonb;
  v_ny uuid;
  v_kort uuid;
begin
  perform zeus_byggorder_budget_las(p_order);
  select * into o from zeus_byggorder where id = p_order for update;
  -- Ett svar från ägaren i samma stund går före. Svaret låser kortet först och budgeten sedan, här är det tvärtom; därför
  -- väntar Zeus aldrig på kortet utan avstår till nästa svep.
  select b.id into v_kort from zeus_agarbeslut b where b.status = 'vantar'
     and b.bunt in (zeus_stopp_bunt_339(o.plan_id, o.del_nr), zeus_omstart_bunt_513(o.plan_id, o.del_nr)) limit 1;
  if v_kort is not null then
    perform 1 from zeus_agarbeslut b where b.id = v_kort and b.status = 'vantar' for update skip locked;
    if not found then
      return false;
    end if;
  end if;
  -- Detsamma gäller uppdraget: ägarens "avfärda" låser det före ordern.
  if o.task_id is not null then
    perform 1 from agent_tasks t where t.id = o.task_id for update skip locked;
    if not found then
      return false;
    end if;
  end if;
  if zeus_sjalvstart_hinder_521(o.id) is not null then
    return false;
  end if;
  s := zeus_sjalvstart_skal_521(o.id);
  if o.status = 'stoppad' then
    perform set_config('zeus.byggorder_fn', '1', true);
    update zeus_byggorder set status = 'underkand', uppdaterad_at = now() where id = o.id;
    insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, foregaende, titel, mal, klart_nar, sokvagar, budget_sek)
    values (o.plan_id, o.project_id, o.del_nr, o.forsok + 1, o.id, o.titel,
            zeus_sjalvstart_mal_521(o.mal, coalesce(o.utfall, 'okänd orsak'), zeus_sakfel_kvar_508(o.id), (s ->> 'pr')::int),
            o.klart_nar, o.sokvagar, o.budget_sek)
    returning id into v_ny;
    perform set_config('zeus.byggorder_fn', '', true);
    -- Räknas mot 513:s gräns på två nya försök per del.
    insert into agent_events (task_id, event_type, data)
    values (o.task_id, 'omstart_513', jsonb_build_object('order', o.id, 'ny', v_ny, 'fraga', null, 'project_id', o.project_id,
            'plan', o.plan_id, 'del_nr', o.del_nr, 'budget_sek', o.budget_sek, 'via', '521'));
  else
    -- Samma omkörning som zeus_byggorder_kor_igen, med rätt orsak. Händelsen är gränsen för molnets urval av körningar.
    perform set_config('zeus.uppdrag_fn', '1', true);
    update agent_tasks
       set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
           claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
           tidigare_kostnad_sek = coalesce(cost_sek, 0), tidigare_tokens_in = coalesce(tokens_in, 0),
           tidigare_tokens_out = coalesce(tokens_out, 0),
           felko_orsak = left(coalesce(felko_orsak, '') || ' Körs igen av Zeus: orsaken är rättad (521, PR ' || (s ->> 'pr') || ').', 2000)
     where id = o.task_id and status = 'failed' and i_felko;
    if not found then
      raise exception 'uppdraget ligger inte i felkön';
    end if;
    perform set_config('zeus.uppdrag_fn', '', true);
    insert into agent_events (task_id, event_type, data)
    values (o.task_id, 'felko_kor_igen', jsonb_build_object('aktor', 'zeus', 'via', 'sjalvstart_521', 'order', o.id));
  end if;
  update zeus_agarbeslut b set status = 'inaktuell', verkstalld_at = now(),
         resultat = 'Klart: Zeus startade om delen själv, en gång. Frågan är avslutad.'
   where b.id = v_kort and b.status = 'vantar';
  insert into agent_events (task_id, event_type, data)
  values (o.task_id, 'sjalvstart_521', s || jsonb_build_object('order', o.id, 'ny', v_ny, 'project_id', o.project_id,
          'plan', o.plan_id, 'del_nr', o.del_nr, 'budget_sek', o.budget_sek));
  return true;
end $fn$;
revoke all on function public.zeus_sjalvstart_521(uuid) from public, anon, authenticated, service_role;

-- Prövar varje stoppad del i en gällande plan. Ett fel lämnar delen och ägarens kort orörda, och efter tre fel på samma order
-- försöker Zeus inte mer. Ett fel på en del stoppar inte de andra.
create function public.zeus_sjalvstart_svep_521() returns integer
language plpgsql security definer set search_path = public, pg_temp as $fn$
declare
  r record;
  n int := 0;
begin
  perform pg_advisory_xact_lock(339339);  -- samma lås som 339 och 513
  for r in
    select o.id from zeus_byggorder o
      join zeus_byggplaner pl on pl.id = o.plan_id and pl.status = 'godkand'
     where (o.status = 'stoppad'
            or (o.status = 'planerad' and exists (select 1 from agent_tasks t where t.id = o.task_id and t.status = 'failed' and t.i_felko)))
       and (select count(*) from agent_events e where e.event_type = 'sjalvstart_fel_521' and e.data ->> 'order' = o.id::text) < 3
     order by o.uppdaterad_at, o.id
  loop
    begin
      if zeus_sjalvstart_hinder_521(r.id) is null and zeus_sjalvstart_521(r.id) then
        n := n + 1;
      end if;
    exception when others then
      insert into agent_events (event_type, data)
      values ('sjalvstart_fel_521', jsonb_build_object('order', r.id, 'kod', sqlstate, 'fel', left(sqlerrm, 300)));
    end;
  end loop;
  return n;
end $fn$;
revoke all on function public.zeus_sjalvstart_svep_521() from public, anon, authenticated, service_role;

do $byt521$
declare
  k text := pg_get_functiondef('public.zeus_omstart_svep_513()'::regprocedure);
begin
  if md5(k) <> 'f6776c66e90043c376d28f702e2bd05c' then
    raise exception '521: oväntad version av zeus_omstart_svep_513';
  end if;
  execute replace(k, E'  end loop;\n  return n;\nend', $b$  end loop;
  begin
    n := n + zeus_sjalvstart_svep_521();
  exception when others then
    raise warning '521: svepet avbröts (SQLSTATE %)', sqlstate;
  end;
  return n;
end$b$);
  if md5(pg_get_functiondef('public.zeus_omstart_svep_513()'::regprocedure)) <> '038fad561bc3b09a63aedf770a917172' then
    raise exception '521: fick inte den förväntade versionen av zeus_omstart_svep_513';
  end if;
end $byt521$;
revoke all on function public.zeus_omstart_svep_513() from public, anon, authenticated, service_role;

create function public.zeus_selftest_sjalvstart_521() returns table(test text, ok boolean, detalj text)
language plpgsql set search_path = public, pg_temp as $prov521$
declare
  x text;
begin
  return query select '1. Ingen API-roll får funktionerna, och 513:s svep kör dem',
    (select count(*) = 7 from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname ~ '_521$')
      and not exists (select 1 from pg_proc p cross join unnest(array['anon', 'authenticated', 'service_role']) r
                       where p.pronamespace = 'public'::regnamespace and p.proname ~ '_521$' and has_function_privilege(r, p.oid, 'execute'))
      and (select prosrc like '%zeus_sjalvstart_svep_521()%' from pg_proc where oid = 'public.zeus_omstart_svep_513()'::regprocedure), null::text;
  return query select '2. Stoppets filer och kontroller läses ut, och ett oläsbart fynd ger inget svar',
    zeus_felpunkter_521('Granskaren: Sakfel: api/a.js, index.html och de tre sidorna: fel i b.js | robots.txt: fel') = array['api/a.js', 'index.html', 'robots.txt']
      and zeus_felpunkter_521('K1 stoppar publicering. målytor, avsändare /om') = array['K1 avsändare /om', 'K1 målytor']
      and zeus_felpunkter_521('Granskaren: Sakfel: api/a.js: fel | summan stämmer inte') is null
      and zeus_felpunkter_521('CI är röd') is null and zeus_felpunkter_521(null) is null,
    zeus_felpunkter_521('Granskaren: Sakfel: api/a.js, index.html och de tre sidorna: fel i b.js | robots.txt: fel')::text;
  x := zeus_sjalvstart_mal_521(repeat('m', 4000), 'K1 stoppar publicering. målytor', 'Granskaren: Sakfel: ' || repeat('s', 1900), 7);
  return query select '3. Felet får alltid plats i uppdraget',
    length(x) = 4000 and x like '%K1 stoppar publicering. målytor%' and strpos(x, repeat('s', 700)) > 0 and x like '%(PR 7)%'
      and zeus_sjalvstart_mal_521('Bygg.', 'fel', 'fel', null) like E'Bygg.\n\nNytt försök som Zeus startar själv.%: fel\nRätta det%', length(x)::text;
  return query select '4. En okänd order startas aldrig',
    zeus_sjalvstart_skal_521(gen_random_uuid()) is null and zeus_sjalvstart_hinder_521(gen_random_uuid()) is not null
      and not zeus_sjalvstart_521(gen_random_uuid()), null::text;
end $prov521$;
revoke all on function public.zeus_selftest_sjalvstart_521() from public, anon, authenticated, service_role;

do $slut521$
declare r record;
begin
  for r in select * from public.zeus_selftest_sjalvstart_521() union all select * from public.zeus_selftest_omstart_513()
           union all select * from public.zeus_selftest_omstart_k1_515() loop
    if r.ok is not true then
      raise exception '521: självtestet faller: % (%)', r.test, coalesce(r.detalj, '');
    end if;
  end loop;
end $slut521$;
