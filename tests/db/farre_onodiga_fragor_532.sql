-- 532 på den driftlika basen. Före migrationen visas de tre felen, efter den rättningen. Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
select set_config('request.jwt.claims', '', true);
select set_config('zeus.moln_dispatch_av', '1', true);
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet', 'flodesprov.aktiv');
update zeus_installningar set varde = 'true' where nyckel in ('bygge.planera_auto', 'produktforslag.aktiv');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');

create temp table p532 (pid uuid, analys uuid, plan uuid) on commit drop;
create temp table kalla_fore on commit drop as select p.oid::regprocedure::text as fn, md5(pg_get_functiondef(p.oid)) as k, p.proacl::text as acl
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f';

-- Ett projekt vars godkända förslag är färdigbyggt: plan 1 klar för fyra dygn sedan, alla tre krav i godkända ordrar.
do $f$
declare p p532; v_ide uuid;
begin
  insert into board_projects (name, thesis, status, phase, next_action) values ('Prov 532', 'Prov 532.', 'aktiv', 'Validering', 'Prov 532.') returning id into p.pid;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), 'Prov 532', '{"problem": "Prov 532."}', 'import', 'godkand', p.pid) returning id into v_ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla, godkand_at)
  values (p.pid, v_ide, 200, 0, 0, 0, '{}', 'Prov 532.', 'import', now() - interval '9 days');
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('session_replication_role', 'replica', true);
  insert into zeus_projektanalys (project_id, version, omgang, mall_version, rapport, framtid, gap, intakt_db, citat, status)
  values (p.pid, 1, 1, 5, '{}', '{}', '[]', '{}', 1, 'godkand') returning id into p.analys;
  insert into zeus_malprofil (project_id, version, profil, gap, kalla, status, analys_id, skapad_at)
  values (p.pid, 1, '{}', '[]', 'agare_proceed', 'gallande', p.analys, now() - interval '8 days');
  insert into zeus_produktforslag (project_id, version, vad, for_vem, funktioner, ingar_inte, krav, ytor, team, kostnad_sek, status, agarens_svar, besvarad_at)
  values (p.pid, 1, 'En sida som visar dagens vattenstånd.', 'Badande i Sverige', '["Vattenstånd per plats"]', '["Inloggning"]',
          '[{"text":"Sidan visar tre platser","matt":"tre värden"},{"text":"Källan står vid varje värde","matt":"text"}]',
          '[]', '[]', 30, 'godkand', 'godkann', now() - interval '7 days');
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at, created_at, klar_at)
  values (p.pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Sidan byggs.","klart_nar":["Sidan visar tre platser","Källan står vid varje värde"],"sokvagar":["index.html"],"beror_pa":[],"gap_steg":1,"klass":"koda-liten","uppskattad_sek":20}]',
          20, repeat('5', 64), 'klar', '[BASELINE ' || p.analys || '] Prov 532: första planen.', now() - interval '6 days', now() - interval '6 days', now() - interval '4 days')
  returning id into p.plan;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, byggplan_id, status, svar, svar_av, besvarad_at, kommentar, fragat_av)
  values ('ovrigt', 'Prov 532: plan 1', 'Prov 532: ett plankort.', 'Ja.', 'Nej.', p.pid, p.plan, 'verkstalld', 'ja', 'agaren@prov.invalid',
          now() - interval '6 days', null, 'zeus');
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status, klass, utfall, kostnad_sek, created_at, uppdaterad_at)
  values (p.plan, p.pid, 1, 0, 'Del 1', 'Sidan byggs.', array['Sidan visar tre platser', 'Källan står vid varje värde'], array['index.html'], 10,
          'godkand', 'koda-liten', 'Klar.', 5, now() - interval '5 days', now() - interval '4 days');
  insert into p532 values (p.*);
  perform set_config('session_replication_role', 'origin', true);
end $f$;

create function pg_temp.kolla(p_namn text, p_fick text, p_vantat text) returns void language plpgsql as $f$
begin
  if p_fick is distinct from p_vantat then raise exception '532: % gav [%], väntat [%]', p_namn, p_fick, p_vantat; end if;
  raise notice '532 OK: %', p_namn;
end $f$;
-- Kör en ändring utan triggrar, läser ett uttryck med triggrar och rullar tillbaka båda.
create function pg_temp.med(p_andra text, p_las text) returns text language plpgsql as $f$
declare v text;
begin
  begin
    perform set_config('session_replication_role', 'replica', true);
    if p_andra <> '' then execute p_andra; end if;
    perform set_config('session_replication_role', 'origin', true);
    execute p_las into v;
    raise exception sqlstate 'P0532';
  exception when sqlstate 'P0532' then null;
  end;
  return v;
end $f$;
create function pg_temp.plan(p_version int, p_status text, p_kommentar text, p_timmar int) returns text language sql as $f$
  select format($q$with n as (insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at, created_at)
      select pid, %s, '[{"nr":1}]', 1, repeat('6', 64), %L, 'Prov 532: en senare plan.', now() - interval '%s hours', now() - interval '%s hours 30 minutes' from p532 returning id, project_id)
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, byggplan_id, status, svar, svar_av, besvarad_at, kommentar, fragat_av)
      select 'ovrigt', 'Prov 532: plan', 'Prov 532: ett plankort.', 'Ja.', 'Nej.', project_id, id, 'verkstalld', 'nej', 'agaren@prov.invalid',
             now() - interval '%s hours', %L, 'zeus' from n;$q$, p_version, p_status, p_timmar, p_timmar, p_timmar, p_kommentar) $f$;
-- Lägger ett planeringsuppdrag den riktiga vägen. Svaret är kommentaren i målet, "utan kommentar" eller "inget uppdrag".
create function pg_temp.lagg(p_via text) returns text language plpgsql as $f$
declare t uuid; v text;
begin
  t := zeus_nasta_plan_lagg((select pid from p532), p_via);
  if t is null then return 'inget uppdrag'; end if;
  select goal into v from agent_tasks where id = t;
  if v not like '%Svara med en kort motivering och sist ett enda JSON-block%' or v not like '%Produktförslag v1%' then return 'fel mål'; end if;
  return coalesce(substring(v from E'Ägarens kommentar till förra förslaget: ([^\n]*)'), 'utan kommentar');
end $f$;
-- Ett ärende och dess fråga, sedan städningen. Svaret är frågans status.
create function pg_temp.fraga(p_bunt text, p_arende text, p_svar text) returns text language plpgsql as $f$
declare a uuid := gen_random_uuid(); k uuid; v text;
begin
  begin
    perform set_config('session_replication_role', 'replica', true);
    insert into zeus_arende (id, klass, kalla, signatur, rubrik, beskrivning, ansvarig, status, stangd_at, nasta_atgard)
    values (a, 'arbete', 'overlamning', 'prov532:' || a, 'Prov 532', 'Prov 532.', 'claude', p_arende, case when p_arende = 'lost' then now() end, 'Prov 532');
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, bunt, status, svar, fragat_av)
    values ('ovrigt', 'Tre granskningar utan godkännande: PR #1', 'Prov 532: en fråga.', 'Ja.', 'Nej.', p_bunt || a,
            case when p_svar is null then 'vantar' else p_svar end, p_svar, 'zeus') returning id into k;
    perform set_config('session_replication_role', 'origin', true);
    perform zeus_fraga_stada(500);
    select status into v from zeus_agarbeslut where id = k;
    raise exception sqlstate 'P0532';
  exception when sqlstate 'P0532' then null;
  end;
  return v;
end $f$;

-- Kör stoppvakten och räknar dess frågor om projektet.
create function pg_temp.vakt() returns text language plpgsql as $f$
begin
  perform zeus_stoppvakt();
  return (select count(*) from zeus_agarbeslut where project_id = (select pid from p532) and rubrik like 'Projektet har inget nästa steg:%');
end $f$;

-- Felen före 532.
select pg_temp.kolla('före: frågan om en inlagd ändring ligger kvar', pg_temp.fraga('overlamning476:', 'lost', null), 'vantar');
select pg_temp.kolla('före: en färdig produkt får en ny plan', pg_temp.med('', $$select pg_temp.lagg('planera')$$), 'utan kommentar');
select pg_temp.kolla('före: planeraren får kommentaren till en äldre plan',
  pg_temp.med($$update zeus_agarbeslut set kommentar = 'Kommentar till plan ett.' where byggplan_id = (select plan from p532);$$
  || pg_temp.plan(2, 'klar', null, 48), $$select pg_temp.lagg('planera')$$), 'Kommentar till plan ett.');

select pg_temp.kolla('före: en slut budget ger en fråga om ett färdigt projekt', pg_temp.med($$update zeus_projektmandat set budget_bygge_sek = 0 where project_id = (select pid from p532);
  update board_projects set created_at = now() - interval '9 days' where id = (select pid from p532)$$,
  'select pg_temp.vakt()'), '1');

\ir ../../supabase/migrations/532_farre_onodiga_fragor.sql

-- 1. Frågorna.
select pg_temp.kolla('en fråga om en inlagd ändring stängs', pg_temp.fraga('overlamning476:', 'lost', null), 'inaktuell');
select pg_temp.kolla('en fråga om att lägga in en ändring stängs när den är inlagd', pg_temp.fraga('overlamning476:merge:', 'lost', null), 'inaktuell');
select pg_temp.kolla('en fråga om ett öppet ärende ligger kvar', pg_temp.fraga('overlamning476:', 'oppen', null), 'vantar');
select pg_temp.kolla('en fråga om ett pågående ärende ligger kvar', pg_temp.fraga('overlamning476:merge:', 'pagar', null), 'vantar');
select pg_temp.kolla('en besvarad fråga rörs inte', pg_temp.fraga('overlamning476:', 'lost', 'ja'), 'ja');
select pg_temp.kolla('en fråga från en annan källa rörs inte', pg_temp.fraga('prov532:', 'lost', null), 'vantar');

-- 2. Läget färdig, och vad som häver det.
create temp table sag532 on commit drop as select $$select coalesce(zeus_nasta_plan_hinder((select pid from p532)), 'planerar')$$::text as q,
  'vantar: produkten är färdig: alla krav i det godkända förslaget är byggda, och nästa plan beställs när ägaren ber om den (532)'::text as fardig;
select pg_temp.kolla('en färdig produkt får ingen ny plan', pg_temp.med('', q), fardig) from sag532;
select pg_temp.kolla('inget uppdrag läggs', pg_temp.med('', $$select pg_temp.lagg('planera')$$), 'inget uppdrag');
select pg_temp.kolla('timplaneringen lägger inget', pg_temp.med('', $$select count(*)::text from (select zeus_byggplan_planera()) x
  join agent_tasks t on t.goal like '[TEXTLÄGE] [BYGGPLAN ' || (select pid from p532) || ']%'$$), '0');
select pg_temp.kolla('ett krav som inte är byggt', pg_temp.med($$update zeus_byggorder set status = 'stoppad' where plan_id = (select plan from p532)$$, q), 'planerar') from sag532;
select pg_temp.kolla('en plan som väntar på ägaren', pg_temp.med(pg_temp.plan(2, 'forslag', null, 2), q), 'vantar: en plan väntar på ja eller byggs') from sag532;
select pg_temp.kolla('ett nej utan kommentar', pg_temp.med(pg_temp.plan(2, 'avslagen', null, 48), q), fardig) from sag532;
select pg_temp.kolla('ett gammalt nej utan kommentar ger ingen ny plan efter sju dygn',
  pg_temp.med(pg_temp.plan(2, 'avslagen', null, 180), q), fardig) from sag532;
select pg_temp.kolla('ett nej med kommentar är en begäran', pg_temp.med(pg_temp.plan(2, 'avslagen', 'Bygg en karta i stället.', 48), q), 'planerar') from sag532;
select pg_temp.kolla('ett senare nej utan kommentar avslutar begäran', pg_temp.med(pg_temp.plan(2, 'avslagen', 'Bygg en karta i stället.', 60)
  || pg_temp.plan(3, 'avslagen', null, 48), q), fardig) from sag532;
select pg_temp.kolla('en kommentar på en fråga som inte gäller en plan är ingen begäran', pg_temp.med($$insert into zeus_agarbeslut
  (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, status, svar, besvarad_at, kommentar, fragat_av, bunt)
  select 'ovrigt', 'Byggbudgeten räcker inte', 'Prov 532: en fråga.', 'Ja.', 'Nej.', pid, 'verkstalld', 'nej', now(), 'Budgeten höjs inte.', 'zeus', 'budget400:prov' from p532$$, q), fardig) from sag532;
select pg_temp.kolla('en ny riktning är en begäran', pg_temp.med($$insert into zeus_overstyrningar (project_id, kontroll, kalla, orsak, skapad_av)
  select pid, 'riktning', 'byggplan', 'Bygg vidare med en karta.', 'agaren' from p532$$, q), 'planerar') from sag532;
select pg_temp.kolla('ett tillägg är en begäran', pg_temp.med($$insert into zeus_projekt_tillagg (project_id, request_id, text, bas_version, kravversion)
  select pid, gen_random_uuid(), 'Lägg till en karta.', 0, 1 from p532$$, q), 'planerar') from sag532;
select pg_temp.kolla('ett tillägg medan planen byggdes är en begäran', pg_temp.med($$insert into zeus_projekt_tillagg (project_id, request_id, text, bas_version, kravversion, created_at)
  select pid, gen_random_uuid(), 'Lägg till en karta.', 0, 1, now() - interval '5 days' from p532$$, q), 'planerar') from sag532;
select pg_temp.kolla('ett tillägg som en senare plan har besvarat', pg_temp.med($$insert into zeus_projekt_tillagg (project_id, request_id, text, bas_version, kravversion, created_at)
  select pid, gen_random_uuid(), 'Lägg till en karta.', 0, 1, now() - interval '5 days' from p532;$$ || pg_temp.plan(2, 'avslagen', null, 48), q), fardig) from sag532;
select pg_temp.kolla('ett tillägg efter att nästa plan skrevs är en begäran', pg_temp.med($$insert into zeus_projekt_tillagg (project_id, request_id, text, bas_version, kravversion, created_at)
  select pid, gen_random_uuid(), 'Lägg till en karta.', 0, 1, now() - interval '40 hours' from p532;$$
  || pg_temp.plan(2, 'avslagen', null, 48) || $$update zeus_byggplaner set beslutad_at = now() - interval '8 days' where version = 2 and project_id = (select pid from p532)$$, q), 'planerar') from sag532;
select pg_temp.kolla('en kommentar till ett ja är en begäran', pg_temp.med($$update zeus_agarbeslut set kommentar = 'Lägg till en karta sedan.',
  besvarad_at = now() - interval '5 days' where byggplan_id = (select plan from p532)$$, q), 'planerar') from sag532;
select pg_temp.kolla('ett ja på en ny baslinje är en begäran', pg_temp.med($$update zeus_malprofil set skapad_at = now() where project_id = (select pid from p532)$$, q), 'planerar') from sag532;
select pg_temp.kolla('ett nekat planformat prövas om', pg_temp.med($$with t as (insert into agent_tasks (goal, workspace_id, status, completed_at, error, styrkontrakt_version, styrkontrakt_sha256)
  select '[TEXTLÄGE] [BYGGPLAN ' || pid || '] Prov 532.', (select id from zeus_workspaces where slug = 'zeus'), 'failed', now(),
         'zeus_spärr: svaret saknar ett JSON-block med planen', a.version, a.sha256 from p532, zeus_styrkontrakt_aktiv() a returning id),
    e as (insert into agent_events (task_id, event_type, data) select id, 'byggplan_forslag_nekat', '{}' from t)
  insert into zeus_vaxel_log (task_id, workspace_id, klass, status, provider, model, kostnad_sek)
    select id, (select id from zeus_workspaces where slug = 'zeus'), 'skriva', 'klar', 'prov', 'prov', 0 from t$$,
  $$select coalesce(zeus_projekt_fardigt_532((select pid from p532)), 'inte färdig') || (zeus_plan_omforsok_356((select pid from p532)) ->> 'nekad')$$), 'inte färdigtrue');
select pg_temp.kolla('en plan som Zeus ersatte skrivs om', pg_temp.med(pg_temp.plan(2, 'ersatt', null, 48), q), 'planerar') from sag532;
-- Ägarens ja till plan 2 och nej till en högre budget, genom 400:s trigger.
create function pg_temp.budgetnej() returns text language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('role', 'authenticated', 'email',
    (select substring(prosrc from '= ''([^'']+)''') from pg_proc where oid = 'public.is_admin()'::regprocedure))::text, true);
  update zeus_agarbeslut set status = 'nej', besvarad_at = now() where bunt = 'budget400' and project_id = (select pid from p532);
  perform set_config('request.jwt.claims', '', true);
  if (select status from zeus_byggplaner where version = 2 and project_id = (select pid from p532)) is distinct from 'avslagen' then
    return '400 avslog inte planen';
  end if;
  return coalesce(zeus_nasta_plan_hinder((select pid from p532)), 'planerar');
end $f$;
select pg_temp.kolla('ett ja till planen och nej till en högre budget ger en ny plan', pg_temp.med(pg_temp.plan(2, 'forslag', null, 48)
  || $$update zeus_agarbeslut set svar = 'ja', status = 'ja', resultat = '400: väntar på budgeten. Prov 532.'
      where byggplan_id = (select id from zeus_byggplaner where version = 2 and project_id = (select pid from p532));
    insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, status, fragat_av, bunt, detaljer)
      select 'ovrigt', 'Byggbudgeten räcker inte', 'Prov 532: en budgetfråga.', 'Ja.', 'Nej.', pid, 'vantar', 'zeus', 'budget400',
             jsonb_build_object('plan_id', (select id from zeus_byggplaner where version = 2 and project_id = pid), 'brist_sek', 10)::text from p532$$,
  'select pg_temp.budgetnej()'), 'planerar');
select pg_temp.kolla('ett nej på ett nytt förslag är ingen begäran', pg_temp.med($$insert into zeus_produktforslag (project_id, version, vad, for_vem, funktioner, ingar_inte, krav, ytor, team, kostnad_sek, status, agarens_svar, besvarad_at)
  select project_id, 2, vad, for_vem, funktioner, ingar_inte, krav, ytor, team, kostnad_sek, 'avslagen', 'nej', now() from zeus_produktforslag where project_id = (select pid from p532)$$, q), fardig) from sag532;
select pg_temp.kolla('ägarens planera i arbetsrummet gäller tills en plan finns', pg_temp.med($$with t as (insert into zeus_tradar (project_id, titel)
    select pid, 'Prov 532' from p532 returning id, project_id)
  insert into zeus_meddelanden (trad_id, project_id, request_id, roll, lage, text) select id, project_id, gen_random_uuid(), 'agaren', 'planera', 'Planera en karta.' from t$$, q), 'planerar') from sag532;
select pg_temp.kolla('ett nytt mål är en begäran', pg_temp.med($$update zeus_malprofil set kalla = 'agare', skapad_at = now() where project_id = (select pid from p532)$$, q), 'planerar') from sag532;
select pg_temp.kolla('ett nytt godkänt förslag ger en plan', pg_temp.med($$update zeus_produktforslag set besvarad_at = now() where project_id = (select pid from p532)$$, q), 'planerar') from sag532;
select pg_temp.kolla('utan godkänt förslag är inget färdigt', pg_temp.med($$update zeus_produktforslag set status = 'avslagen' where project_id = (select pid from p532)$$, q), 'planerar') from sag532;
select pg_temp.kolla('en slut budget ger inget budgethinder', pg_temp.med($$update zeus_projektmandat set budget_bygge_sek = 0 where project_id = (select pid from p532)$$, q), fardig) from sag532;
select pg_temp.kolla('projektets läge är klart', pg_temp.med($$update board_projects set goal_target = 1, goal_metric = 'första kronan', goal_unit = 'betalda_kop', goal_source = 'stripe', goal_deadline = current_date + 30 where id = (select pid from p532)$$,
  $$select x ->> 'lage' || '|' || (x ->> 'vem') || '|' || (x ->> 'nasta_steg') from jsonb_array_elements(zeus_projektens_lage()) x
     where x ->> 'project_id' = (select pid::text from p532)$$), 'klar|ingen|Produkten är färdig. Zeus planerar inget nytt förrän du ber om det');
-- Stoppvakten frågar inte om ett färdigt projekt, inte ens när budgeten är slut.
select pg_temp.kolla('ingen fråga om nästa steg', pg_temp.med($$update zeus_projektmandat set budget_bygge_sek = 0 where project_id = (select pid from p532);
  update board_projects set created_at = now() - interval '9 days' where id = (select pid from p532)$$,
  'select pg_temp.vakt()'), '0');
-- En kundrapporterad bugg får sin rättningsplan.
select pg_temp.kolla('en kundrapporterad bugg planeras', pg_temp.med($$insert into zeus_support_arende
  (id, project_id, testperson, kund_ref, fraga, status, klass) select '53200000-0000-4000-8000-000000000532', pid, true, 'prov-532',
  'Knappen gör ingenting.', 'bugg', 'bugg' from p532$$,
  $$select (x ->> 'lagt') || coalesce(x ->> 'hinder', '') from zeus_support_rattning_planera_423('53200000-0000-4000-8000-000000000532') x$$), 'true');

-- 3. Kommentaren.
select pg_temp.kolla('kommentaren till den senaste planen följer med', pg_temp.med(pg_temp.plan(2, 'avslagen', 'Bygg en karta i stället.', 48),
  $$select pg_temp.lagg('planera')$$), 'Bygg en karta i stället.');
select pg_temp.kolla('en kommentar till en äldre plan följer inte med', pg_temp.med($$update zeus_byggorder set status = 'stoppad' where plan_id = (select plan from p532);
  update zeus_agarbeslut set kommentar = 'Kommentar till plan ett.' where byggplan_id = (select plan from p532);$$
  || pg_temp.plan(2, 'klar', null, 48), $$select pg_temp.lagg('planera')$$), 'utan kommentar');
select pg_temp.kolla('en plan som Zeus ersatte tappar inte kommentaren före', pg_temp.med(pg_temp.plan(2, 'avslagen', 'Bygg en karta i stället.', 60)
  || pg_temp.plan(3, 'ersatt', null, 48), $$select pg_temp.lagg('planera')$$), 'Bygg en karta i stället.');
select pg_temp.kolla('ett ja utan budget tappar inte kommentaren före', pg_temp.med(pg_temp.plan(2, 'avslagen', 'Bygg en karta i stället.', 200)
  || pg_temp.plan(3, 'avslagen', null, 180) || $$update zeus_agarbeslut set svar = 'ja' where byggplan_id = (select id from zeus_byggplaner
     where version = 3 and project_id = (select pid from p532))$$, $$select pg_temp.lagg('planera')$$), 'Bygg en karta i stället.');
select pg_temp.kolla('en ersatt plan som har börjat byggas besvarar kommentaren före', pg_temp.med($$update zeus_agarbeslut set kommentar = 'Kommentar till plan ett.' where byggplan_id = (select plan from p532);$$
  || pg_temp.plan(2, 'ersatt', null, 48) || $$update zeus_byggorder set plan_id = (select id from zeus_byggplaner where version = 2
     and project_id = (select pid from p532)), status = 'stoppad' where plan_id = (select plan from p532)$$, $$select pg_temp.lagg('planera')$$), 'utan kommentar');
select pg_temp.kolla('en ersatt plan med egen kommentar', pg_temp.med($$update zeus_agarbeslut set kommentar = 'Kommentar till plan ett.' where byggplan_id = (select plan from p532);$$
  || pg_temp.plan(2, 'ersatt', 'Bygg en karta i stället.', 48), $$select pg_temp.lagg('planera')$$), 'Bygg en karta i stället.');

-- 4. Återställningen ger exakt källorna före, och 532 går att lägga in igen.
select pg_temp.kolla('självtestet', (select count(*) filter (where ok) || '/' || count(*) from zeus_selftest_farre_fragor_532()), '4/4');
\ir ../../supabase/rollback/532_farre_onodiga_fragor.sql
select pg_temp.kolla('återställningen', (select count(*)::text from (
  (select fn, k, acl from kalla_fore except select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)), p.proacl::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f')
  union all
  (select p.oid::regprocedure::text, md5(pg_get_functiondef(p.oid)), p.proacl::text from pg_proc p where p.pronamespace = 'public'::regnamespace and p.prokind = 'f' except select fn, k, acl from kalla_fore)) x), '0');
\ir ../../supabase/migrations/532_farre_onodiga_fragor.sql
rollback;
