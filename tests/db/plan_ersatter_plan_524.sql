-- 524 på den driftlika basen: Zeus godkänner en plan som ersätter en godkänd plan bara när den bär alla krav som återstår av
-- ägarens förslag, och varje gräns för sig. I grundfallet är två av tre krav byggda och det tredje
-- står i planen. Varje variant ändrar en sak och rullas tillbaka. Allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
select set_config('request.jwt.claims', '', true);
select set_config('zeus.moln_dispatch_av', '1', true);
update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet');
update zeus_installningar set varde = 'true' where nyckel in ('bygge.planera_auto', 'produktforslag.aktiv');
update zeus_installningar set varde = '30' where nyckel in ('boardos.platser_max', 'boardos.platser_fran_start');
-- Startgrinden (481) kräver systemkarta och mätpunkt; tests/db/omstart_513.sql prövar den.
alter table zeus_byggorder disable trigger a001_start_481;

-- Läskvittot (383) kräver repots filer; incidentprov_907.sh:s fall 1 prövar det.
alter table zeus_byggplaner disable trigger zeus_byggplaner_z_repokvitto_383;

create temp table p524 (pid uuid, forslag uuid, analys uuid, gammal uuid, ny uuid, kort uuid, uppdrag uuid) on commit drop;
create temp table kalla_fore on commit drop as select p.oid::regprocedure::text as fn, pg_get_functiondef(p.oid) as k, p.proacl::text as acl
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('zeus_produktforslag_plan_jamfor_433',
    'zeus_teknisk_plan_jamfor_426', 'zeus_produktforslag_planmal_433', 'zeus_projekt_byggstopp_425');

create function pg_temp.del(p_nr int, p_sek numeric, p_krav text[], p_mal text default 'Sidan byggs.') returns jsonb language sql as $f$
  select jsonb_build_object('nr', p_nr, 'titel', 'Del ' || p_nr, 'mal', p_mal, 'klart_nar', to_jsonb(p_krav), 'sokvagar', '["index.html"]'::jsonb,
                            'beror_pa', '[]'::jsonb, 'gap_steg', 1, 'klass', 'koda-liten', 'uppskattad_sek', p_sek) $f$;
create function pg_temp.order524(p_plan uuid, p_nr int, p_status text, p_krav text[], p_utfall text) returns uuid language sql as $f$
  insert into zeus_byggorder (plan_id, project_id, del_nr, forsok, titel, mal, klart_nar, sokvagar, budget_sek, status, klass, utfall, kostnad_sek, created_at, uppdaterad_at)
  select p_plan, pid, p_nr, 0, 'Del ' || p_nr, 'Sidan byggs.', p_krav, array['index.html'], 10, p_status, 'koda-liten', p_utfall, 5,
         now() - interval '4 days', now() - interval '1 day' from p524 returning id $f$;

do $f$
declare
  p p524; v_ide uuid;
begin
  insert into board_projects (name, thesis, status, phase, next_action) values ('Prov 524', 'Prov 524.', 'aktiv', 'Validering', 'Prov 524.') returning id into p.pid;
  perform set_config('zeus.ide_fn', '1', true);
  insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
  values ((select id from zeus_workspaces where slug = 'zeus'), 'Prov 524', '{"problem": "Prov 524."}', 'import', 'godkand', p.pid) returning id into v_ide;
  insert into zeus_projektmandat (project_id, ide_id, budget_bygge_sek, budget_verktyg_sek, budget_annonser_sek, budget_utskick_sek, mandat, kommentar, kalla, godkand_at)
  values (p.pid, v_ide, 200, 0, 0, 0, '{}', 'Prov 524.', 'import', now() - interval '9 days');
  perform set_config('zeus.ide_fn', '', true);
  perform set_config('session_replication_role', 'replica', true);
  insert into zeus_projektanalys (project_id, version, omgang, mall_version, rapport, framtid, gap, intakt_db, citat, status)
  values (p.pid, 1, 1, 5, '{}', '{}', '[]', '{}', 1, 'godkand') returning id into p.analys;
  insert into zeus_malprofil (project_id, version, profil, gap, kalla, status, analys_id, skapad_at)
  values (p.pid, 1, '{}', '[]', 'agare_proceed', 'gallande', p.analys, now() - interval '8 days');
  insert into zeus_produktforslag (project_id, version, vad, for_vem, funktioner, ingar_inte, krav, ytor, team, kostnad_sek, status, agarens_svar, besvarad_at)
  values (p.pid, 1, 'En sida som visar dagens vattenstånd.', 'Badande i Sverige', '["Vattenstånd per plats"]', '["Inloggning"]',
          '[{"text":"Sidan visar tre platser","matt":"tre värden"},{"text":"Källan står vid varje värde","matt":"text"},{"text":"Sidan fungerar i mobil","matt":"390 px"}]',
          '[]', '[]', 30, 'godkand', 'godkann', now() - interval '7 days') returning id into p.forslag;
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  values (p.pid, 1, jsonb_build_array(pg_temp.del(1, 20, array['Sidan visar tre platser', 'Källan står vid varje värde']),
                                      pg_temp.del(2, 10, array['Sidan fungerar i mobil'])),
          30, repeat('5', 64), 'godkand', '[BASELINE ' || p.analys || '] Prov 524: första planen.', now() - interval '5 days') returning id into p.gammal;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, byggplan_id, status, svar, svar_av, besvarad_at, fragat_av)
  values ('ovrigt', 'Prov 524: plan 1', 'Prov 524: ett plankort.', 'Ja.', 'Nej.', p.pid, p.gammal, 'verkstalld', 'ja', 'agaren@prov.invalid', now() - interval '5 days', 'zeus');
  insert into p524 values (p.*);
  perform pg_temp.order524(p.gammal, 1, 'godkand', array['Sidan visar tre platser', 'Källan står vid varje värde'], 'Klar.');
  perform pg_temp.order524(p.gammal, 2, 'stoppad', array['Sidan fungerar i mobil'], 'Granskaren: Sakfel: index.html: fel bredd.');
  insert into agent_tasks (goal, workspace_id, status, completed_at, styrkontrakt_version, styrkontrakt_sha256)
  select '[TEXTLÄGE] [BYGGPLAN ' || p.pid || '] Prov 524.', (select id from zeus_workspaces where slug = 'zeus'), 'completed', now(), a.version, a.sha256
    from zeus_styrkontrakt_aktiv() a returning id into p.uppdrag;
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, foreslagen_av_task)
  values (p.pid, 2, jsonb_build_array(pg_temp.del(1, 10, array['sidan fungerar i MOBIL'])), 10, repeat('6', 64), 'forslag',
          '[BASELINE ' || p.analys || '] Prov 524: andra planen.', p.uppdrag) returning id into p.ny;
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, byggplan_id, status, fragat_av, kategori, kostnad_sek)
  values ('ovrigt', 'Prov 524: plan 2', 'Prov 524: ett plankort.', 'Ja.', 'Nej.', p.pid, p.ny, 'vantar', 'zeus', 'riktning', 10) returning id into p.kort;
  update p524 set ny = p.ny, kort = p.kort, uppdrag = p.uppdrag;
  perform set_config('session_replication_role', 'origin', true);
end $f$;

do $$ begin
  if zeus_produktforslag_plan_jamfor_433((select kort from p524)) ->> 'hinder' not like 'planen ersätter en godkänd plan%' then
    raise exception '524: grundfallet stoppades inte av 433 före 524';
  end if;
end $$;

\ir ../../supabase/migrations/524_plan_ersatter_plan.sql

-- Ändrar en sak, prövar och rullar tillbaka. p_vantat är hindret, eller null när Zeus ska godkänna.
create function pg_temp.prova(p_namn text, p_andra text, p_vantat text) returns void language plpgsql as $f$
declare v text;
begin
  begin
    perform set_config('session_replication_role', 'replica', true);
    execute p_andra;
    perform set_config('session_replication_role', 'origin', true);
    v := zeus_produktforslag_plan_jamfor_433((select kort from p524)) ->> 'hinder';
    raise exception sqlstate 'P0524';
  exception when sqlstate 'P0524' then null;
  end;
  if (p_vantat is null and v is not null) or (p_vantat is not null and v is null) or v not like p_vantat then
    raise exception '524: % gav "%", väntat "%"', p_namn, v, p_vantat;
  end if;
  raise notice '524 OK: % (%)', p_namn, coalesce(v, 'godkänns');
end $f$;
create function pg_temp.nya_delar(variadic p jsonb[]) returns void language sql as $f$
  update zeus_byggplaner set delar = to_jsonb(p) where id = (select ny from p524) $f$;
create function pg_temp.zeusja(p_nr int, p_av text) returns void language sql as $f$
  with y as (insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
             select pid, p_nr, '[]', 1, repeat('8', 64), 'ersatt', 'Prov 524: Zeus sa ja.', now() - interval '1 day' from p524 returning id, project_id)
  insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, byggplan_id, status, svar, svar_av, besvarad_at, fragat_av)
  select 'ovrigt', 'Prov 524: Zeus ja', 'Prov 524: ett plankort.', 'Ja.', 'Nej.', project_id, id, 'verkstalld', 'ja', p_av, now() - interval '1 day', 'zeus' from y $f$;

select pg_temp.prova('grundfallet: det enda krav som återstår finns i planen', 'select 1', null);
select pg_temp.prova('ett återstående krav saknas', $$select pg_temp.nya_delar(pg_temp.del(1, 10, array['npm test är grönt']))$$,
  'planen bär inte förslagets krav i klart_nar: Sidan fungerar i mobil');
select pg_temp.prova('ett krav vars ena del inte är byggd återstår', $$update zeus_byggplaner set delar = jsonb_build_array(delar -> 0,
  pg_temp.del(2, 10, array['Sidan fungerar i mobil', 'Källan står vid varje värde'])) where id = (select gammal from p524)$$,
  'planen bär inte förslagets krav i klart_nar: Källan står vid varje värde');
select pg_temp.prova('en order från före förslaget bygger inget krav', $$update zeus_byggorder set created_at = now() - interval '8 days'
  where plan_id = (select gammal from p524) and del_nr = 1$$, 'planen bär inte förslagets krav i klart_nar: Sidan visar tre platser%');
select pg_temp.prova('alla krav är byggda', $$update zeus_byggorder set status = 'godkand' where plan_id = (select gammal from p524)$$,
  'förslagets krav är redan byggda%');
-- 30 kr minus de byggda 20 kr ger 10 kr kvar.
select pg_temp.prova('planen kostar mer än det som återstår', $y$do $x$ begin update zeus_byggplaner set total_sek = 11 where id = (select ny from p524);
  update zeus_agarbeslut set kostnad_sek = 11 where id = (select kort from p524); end $x$ $y$, 'planen kostar 11.00 kr, mer än de 10.00 kr%');
select pg_temp.prova('inloggning, som förslaget säger inte ingår', $$select pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], 'Lägg till inloggning.'))$$,
  'planen nämner kanaler%inlogg%');
select pg_temp.prova('betalning', $$select pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], 'Ta betalt med Stripe.'))$$, 'planen nämner kanaler%stripe%');
select pg_temp.prova('ny extern tjänst', $$select pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], 'Hämta från api.nykalla.se.'))$$,
  'planen nämner värdar%api.nykalla.se');
select pg_temp.prova('samma tjänst i en plan som ägaren själv sa ja till', $y$do $x$ begin
  perform pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], 'Hämta från api.nykalla.se.'));
  update zeus_byggplaner set delar = jsonb_set(delar, '{0,mal}', '"Hämta från api.nykalla.se."') where id = (select gammal from p524); end $x$ $y$, null);
select pg_temp.prova('samma tjänst i en plan som bara Zeus sa ja till', $y$do $x$ begin
  perform pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], 'Hämta från api.nykalla.se.'));
  update zeus_byggplaner set delar = jsonb_set(delar, '{0,mal}', '"Hämta från api.nykalla.se."') where id = (select gammal from p524);
  update zeus_agarbeslut set svar_av = 'agarkort_408: prov' where byggplan_id = (select gammal from p524); end $x$ $y$, 'planen nämner värdar%');
select pg_temp.prova('ägarens senaste ja hade en kommentar', $$update zeus_agarbeslut set kommentar = 'Lägg till en karta.' where byggplan_id = (select gammal from p524)$$,
  'ägarens senaste ja hade en kommentar');
select pg_temp.prova('ägaren har sagt nej efter sitt senaste ja', $$insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  select pid, 3, '[]', 5, repeat('7', 64), 'avslagen', 'Prov 524: nekad.', now() - interval '1 day' from p524$$, 'ägaren har sagt nej%');
select pg_temp.prova('ett nej före ägarens senaste ja', $$insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  select pid, 3, '[]', 5, repeat('7', 64), 'avslagen', 'Prov 524: nekad.', now() - interval '6 days' from p524$$, null);
select pg_temp.prova('den gällande planen är spärrad', $$update zeus_byggplaner set status = 'sparrad' where id = (select gammal from p524)$$, 'planen ersätter en spärrad plan');
select pg_temp.prova('stopp av pengar', $$update zeus_byggorder set utfall = 'Stoppad vid kostnadstak: 10 kr.' where plan_id = (select gammal from p524) and del_nr = 2$$,
  'den gällande planen stoppades av pengar%');
select pg_temp.prova('stopp av en skyddsregel bakom ett annat fel', $$update zeus_byggorder set utfall = 'CI är röd. Skyddsregeln stoppade ändringen.'
  where plan_id = (select gammal from p524) and del_nr = 2$$, 'den gällande planen stoppades av pengar%');
select pg_temp.prova('ett ja från Zeus före', $$select pg_temp.zeusja(11, 'zeus_teknisk_omplanering_426: prov')$$, null);
select pg_temp.prova('två ja från Zeus i rad', $y$do $x$ begin perform pg_temp.zeusja(11, 'zeus_teknisk_omplanering_426: prov'); perform pg_temp.zeusja(12, 'produktforslag_433: prov'); end $x$ $y$,
  'Zeus har redan godkänt två planer i rad%');
-- Granskningens motprov (runda 1).
select pg_temp.prova('målet ändrat efter ägarens senaste ja', $$update zeus_malprofil set skapad_at = now() - interval '1 day' where project_id = (select pid from p524)$$,
  'projektets mål har ändrats%');
select pg_temp.prova('gällande plan från före förslaget, delar byggda under det', $y$do $x$ begin
  update zeus_byggplaner set beslutad_at = now() - interval '8 days' where id = (select gammal from p524);
  update zeus_byggplaner set total_sek = 11 where id = (select ny from p524); update zeus_agarbeslut set kostnad_sek = 11 where id = (select kort from p524); end $x$ $y$,
  'planen kostar 11.00 kr, mer än de 10.00 kr%');
select pg_temp.prova('en gammal plan som ägaren sa ja till före förslaget', $y$do $x$ begin
  perform pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], 'Lägg till inloggning.'));
  perform pg_temp.zeusja(11, 'agaren@prov.invalid');
  update zeus_byggplaner set delar = jsonb_build_array(pg_temp.del(1, 1, array['x'], 'Inloggning.')) where project_id = (select pid from p524) and version = 11;
  update zeus_agarbeslut set besvarad_at = now() - interval '20 days' where byggplan_id = (select id from zeus_byggplaner where project_id = (select pid from p524) and version = 11); end $x$ $y$,
  'planen nämner kanaler%inlogg%');
select pg_temp.prova('förslaget säger utan inloggning', $y$do $x$ begin perform pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], 'Lägg till inloggning.'));
  update zeus_produktforslag set vad = 'En sida utan inloggning. Inga personuppgifter sparas.' where id = (select forslag from p524); end $x$ $y$, 'planen nämner kanaler%inlogg%');
select pg_temp.prova('förslaget räknar upp det som inte ingår', $y$do $x$ begin perform pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], 'Lägg till betalning.'));
  update zeus_produktforslag set vad = 'En sida. Inga externa tjänster, t.ex. betalning eller inloggning.' where id = (select forslag from p524); end $x$ $y$, 'planen nämner kanaler%betal%');
select pg_temp.prova('betalning efter en radbrytning', $$select pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], E'Sidan byggs.\nBetalning med kort.'))$$,
  'planen nämner kanaler%betal%');
select pg_temp.prova('ordet står bara i ägarens kommentar på förslaget', $y$do $x$ begin perform pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], 'Lägg till inloggning.'));
  update zeus_produktforslag set agarens_kommentar = 'Ta bort inloggningen.' where id = (select forslag from p524); end $x$ $y$, 'planen nämner kanaler%inlogg%');
select pg_temp.prova('en del byggs just nu', $y$do $x$ begin perform pg_temp.order524((select gammal from p524), 3, 'byggs', array['x'], null); end $x$ $y$, 'en del byggs just nu%');
select pg_temp.prova('ägarens ja utan e-postadress, med kommentar', $$update zeus_agarbeslut set svar_av = 'agaren', kommentar = 'Byt riktning.' where byggplan_id = (select gammal from p524)$$,
  'ägarens senaste ja hade en kommentar');
select pg_temp.prova('planeringen började före ägarens senaste ja', $$update agent_tasks set created_at = now() - interval '6 days' where id = (select uppdrag from p524)$$,
  'planeringen började före ägarens senaste ja');
select pg_temp.prova('ett krav som säger utan inloggning får stå i planen', $y$do $x$ begin
  update zeus_produktforslag set krav = jsonb_set(krav, '{2,text}', '"Sidan fungerar \"direkt\" utan inloggning"') where id = (select forslag from p524);
  perform pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar "direkt" utan inloggning'])); end $x$ $y$, null);
select pg_temp.prova('ett nej på en stoppad del', $$insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, bunt, status, svar, svar_av, besvarad_at, fragat_av)
  select 'ovrigt', 'Prov 524: stoppad del', 'Prov 524: en stoppad del.', 'Ja.', 'Nej.', pid, 'stopp339:prov', 'verkstalld', 'nej', 'agaren@prov.invalid', now() - interval '1 day', 'zeus' from p524$$,
  'ägaren har sagt nej eller skrivit%');
select pg_temp.prova('ett ja med kommentar på en stoppad del', $$insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, bunt, status, svar, svar_av, kommentar, besvarad_at, fragat_av)
  select 'ovrigt', 'Prov 524: stoppad del', 'Prov 524: en stoppad del.', 'Ja.', 'Nej.', pid, 'stopp339:prov', 'verkstalld', 'ja', 'agaren@prov.invalid', 'Gör en karta i stället.', now() - interval '1 day', 'zeus' from p524$$,
  'ägaren har sagt nej eller skrivit%');
select pg_temp.prova('ett ja utan kommentar på en stoppad del', $$insert into zeus_agarbeslut (typ, rubrik, forklaring, vid_ja, vid_nej, project_id, bunt, status, svar, svar_av, besvarad_at, fragat_av)
  select 'ovrigt', 'Prov 524: stoppad del', 'Prov 524: en stoppad del.', 'Ja.', 'Nej.', pid, 'stopp339:prov', 'verkstalld', 'ja', 'agaren@prov.invalid', now() - interval '1 day', 'zeus' from p524$$, null);
select pg_temp.prova('logga in i vanliga ord', $$select pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], 'Användaren kan logga in med BankID.'))$$, 'planen nämner kanaler%');
select pg_temp.prova('ett nej på en nyare version av förslaget', $$insert into zeus_produktforslag (project_id, version, vad, for_vem, funktioner, krav, status, agarens_svar, besvarad_at)
  select pid, 2, 'En annan sida helt.', 'Badande', '["a"]', '[{"text":"abc","matt":"x"}]', 'avslagen', 'nej', now() - interval '1 day' from p524$$, 'ägaren har sagt nej eller skrivit%');
select pg_temp.prova('förslagets ja hade en kommentar', $y$do $x$ begin update zeus_agarbeslut set svar_av = 'agarkort_408: prov' where byggplan_id = (select gammal from p524);
  update zeus_produktforslag set agarens_kommentar = 'Visa också vågor.' where id = (select forslag from p524); end $x$ $y$, 'ägarens senaste ja hade en kommentar');
select pg_temp.prova('ägaren har styrt om', $$insert into zeus_overstyrningar (project_id, kontroll, kalla, orsak, skapad_at, skapad_av)
  select pid, 'riktning', 'prov', 'Prov 524: ny riktning.', now() - interval '1 day', 'agaren' from p524$$,
  'ägaren har styrt om%');
select pg_temp.prova('kostnadstak i ett avbrutet uppdrag', $y$do $x$ begin update agent_tasks set status = 'cancelled', error = 'Stoppad vid kostnadstak' where id = (select uppdrag from p524);
  update zeus_byggorder set task_id = (select uppdrag from p524) where plan_id = (select gammal from p524) and del_nr = 2; end $x$ $y$, 'den gällande planen stoppades av pengar%');

select pg_temp.prova('planeringsuppdraget bär ägarens riktning', $$update agent_tasks set goal = goal || ' ÄGARENS RIKTNING' where id = (select uppdrag from p524)$$, '%ägarens riktning');
select pg_temp.prova('kraven har ändrats efter förslaget', $$update zeus_projektmandat set godkand_at = now() where project_id = (select pid from p524)$$, 'mandatet har ändrats%');

-- 426 räknar 433:s ja i samma kedja; före 524 nollade de den.
do $$
declare p p524; v text;
begin
  select * into p from p524;
  insert into agent_events (task_id, event_type, data)
  select p.uppdrag, 'stopp367_omplanering', jsonb_build_object('plan', p.gammal, 'ordrar', jsonb_build_array(o.id))
    from zeus_byggorder o where o.plan_id = p.gammal and o.status = 'stoppad';
  v := zeus_teknisk_plan_jamfor_426(p.kort) ->> 'hinder';
  if v is not null then
    raise exception '524: 426 godkänner inte grundfallet: %', v;
  end if;
  perform set_config('session_replication_role', 'replica', true);
  perform pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil'], E'Sidan byggs.\nBetalning med kort.'));
  v := zeus_teknisk_plan_jamfor_426(p.kort) ->> 'hinder';
  if v is null or v not like 'planen nämner nya kanaler%betal%' then
    raise exception '524: 426 ser inte betalning efter en radbrytning: %', v;
  end if;
  -- Samma ord i båda planerna är inte nytt.
  update zeus_byggplaner set delar = jsonb_set(delar, '{1,mal}', to_jsonb(E'Sidan byggs.\nBetalning med kort.'::text)) where id = p.gammal;
  v := zeus_teknisk_plan_jamfor_426(p.kort) ->> 'hinder';
  if v is not null then
    raise exception '524: 426 stoppar ett ord som fanns i den gamla planen: %', v;
  end if;
  perform pg_temp.nya_delar(pg_temp.del(1, 10, array['Sidan fungerar i mobil']));
  perform pg_temp.zeusja(11, 'produktforslag_433: prov');
  perform pg_temp.zeusja(12, 'zeus_teknisk_omplanering_426: prov');
  perform set_config('session_replication_role', 'origin', true);
  v := zeus_teknisk_plan_jamfor_426(p.kort) ->> 'hinder';
  if v is null or v not like 'Zeus har redan godkänt två planer i rad%' then
    raise exception '524: 426 räknar inte 433:s ja: %', v;
  end if;
  raise notice '524 OK: 426 och 433 räknar samma kedja';
  raise exception sqlstate 'P0524';
exception when sqlstate 'P0524' then null;
end $$;

-- Planerarens mål.
do $$
declare p p524; m text; v text;
begin
  select * into p from p524;
  m := zeus_produktforslag_planmal_433(p.pid);
  if m not like E'%Krav som planen måste bära (433)%klart_nar för minst en del.\n- Sidan fungerar i mobil (mäts: 390 px)\nRedan byggda krav (524%\n- Sidan visar tre platser\n- Källan står vid varje värde\n%' then
    raise exception '524: 433:s mål: %', m;
  end if;
  if m not like '%Summan av delarna får inte vara högre än 10.00 kr (förslagets kostnad 30.00 kr%' then
    raise exception '524: målet säger en annan ram än jämförelsen: %', m;
  end if;
  v := zeus_projekt_byggstopp_425(p.pid, true);
  if v is null or v like '%(524%' then
    raise exception '524: kraven står i målet utanför 367: %', v;
  end if;
  perform set_config('zeus.omplanering_367', p.pid::text, true);
  if zeus_projekt_byggstopp_425(p.pid, true) is distinct from v || zeus_forslag_kravstycke_524(p.pid)
     or zeus_forslag_kravstycke_524(p.pid) not like '%["Sidan fungerar i mobil"]%' or length(zeus_byggplan_planeringsmal(p.pid)) > 8000 then
    raise exception '524: 367:s mål: %', zeus_projekt_byggstopp_425(p.pid, true);
  end if;
  -- Många stora delar: alla får inte plats, och då får kraven platsen före delarna.
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggplaner set delar = (select jsonb_agg(pg_temp.del(i, 1, array[repeat('k', 1100) || i])) from generate_series(1, 8) i) where id = p.gammal;
  update board_projects set thesis = repeat('t', 600), goal_metric = repeat('m', 300), stop_criteria = repeat('s', 300) where id = p.pid;
  update zeus_produktforslag set krav = (select jsonb_agg(jsonb_build_object('text', repeat('å', 280) || i, 'matt', 'm')) from generate_series(1, 5) i) where id = p.forslag;
  perform set_config('session_replication_role', 'origin', true);
  v := zeus_projekt_byggstopp_425(p.pid, true);
  m := zeus_byggplan_planeringsmal(p.pid);
  if v not like '%' || zeus_forslag_kravstycke_524(p.pid) || '%' or length(m) > 8000 or right(m, 3) <> '}]}' then
    raise exception '524: kraven fick inte plats (% och % tecken): %', length(v), length(m), v;
  end if;
  -- Får kraven inte plats ens utan delarna står delarna kvar som före 524.
  perform set_config('session_replication_role', 'replica', true);
  update zeus_produktforslag set krav = (select jsonb_agg(jsonb_build_object('text', repeat('å', 1500) || i, 'matt', 'm')) from generate_series(1, 5) i) where id = p.forslag;
  perform set_config('session_replication_role', 'origin', true);
  v := zeus_projekt_byggstopp_425(p.pid, true);
  if v like '%(524%' or v not like '%"nr": 2,%' then
    raise exception '524: delarna försvann utan att kraven fick plats: %', v;
  end if;
  perform set_config('zeus.omplanering_367', '', true);
  raise notice '524 OK: kraven når planeraren i båda målen, och målet är högst 8000 tecken';
  raise exception sqlstate 'P0524';
exception when sqlstate 'P0524' then null;
end $$;

-- Hela vägen: 433 svarar på kortet, plan 2 gäller och plan 1 är ersatt. Utan de återstående kraven händer inget.
do $$
declare p p524; v text;
begin
  select * into p from p524;
  v := zeus_produktforslag_plan_prova_433(p.kort, 'prov');
  if v is distinct from 'godkand' or (select status from zeus_byggplaner where id = p.ny) <> 'godkand'
     or (select status from zeus_byggplaner where id = p.gammal) <> 'ersatt'
     or not exists (select 1 from zeus_byggorder where plan_id = p.ny) then
    raise exception '524: hela vägen: % %', v, (select data from agent_events where event_type = 'plan_produktforslag_433' and data ->> 'agarbeslut_id' = p.kort::text order by id desc limit 1);
  end if;
  raise notice '524 OK: Zeus godkände planen, den gamla är ersatt och första ordern finns';
end $$;

\ir ../../supabase/rollback/524_plan_ersatter_plan.sql
\ir ../../supabase/rollback/524_plan_ersatter_plan.sql
do $$ begin
  if exists (select 1 from kalla_fore f join pg_proc p on p.oid = f.fn::regprocedure where pg_get_functiondef(p.oid) <> f.k or p.proacl::text <> f.acl)
     or (select count(*) from kalla_fore) <> 4 or exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname ~ '_524$') then
    raise exception '524: återställningen är inte exakt';
  end if;
end $$;
\ir ../../supabase/migrations/524_plan_ersatter_plan.sql
rollback;
\echo '524 OK: bara planer med alla återstående krav, varje gräns, planerarens mål, hela vägen och återställning'
