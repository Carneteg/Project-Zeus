-- 524 på den driftlika basen: planerarens mål listar de krav i ägarens förslag som återstår och rätt belopp. Vem som godkänner en
-- ersättningsplan är oförändrat. I grundfallet är två av tre krav byggda. Allt rullas tillbaka.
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
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('zeus_produktforslag_planmal_433', 'zeus_projekt_byggstopp_425');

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

create temp table svar_fore on commit drop as
  select zeus_produktforslag_plan_jamfor_433(kort) as j433, zeus_teknisk_plan_jamfor_426(kort) as j426, zeus_produktforslag_planmal_433(pid) as mal from p524;
-- Målet före 524 när den gamla planen är klar i stället, beslutad före förslaget (433 räknar den då inte alls).
create temp table klar_fore (mal text) on commit drop;
do $$
declare v text;
begin
  begin
    perform set_config('session_replication_role', 'replica', true);
    update zeus_byggplaner set status = 'klar', beslutad_at = now() - interval '8 days' where id = (select gammal from p524);
    perform set_config('session_replication_role', 'origin', true);
    v := zeus_produktforslag_planmal_433((select pid from p524));
    raise exception sqlstate 'P0524';
  exception when sqlstate 'P0524' then null;
  end;
  insert into klar_fore values (v);
end $$;

\ir ../../supabase/migrations/524_planerarens_krav.sql

-- Samma svar som före 524: ersättningsplanen går till ägaren, också när den bär alla krav.
do $$
declare p p524; k svar_fore;
begin
  select * into p from p524;
  select * into k from svar_fore;
  if zeus_produktforslag_plan_jamfor_433(p.kort) is distinct from k.j433 or zeus_teknisk_plan_jamfor_426(p.kort) is distinct from k.j426
     or k.j433 ->> 'hinder' not like 'planen ersätter en godkänd plan%' then
    raise exception '524: vem som godkänner har ändrats: %', zeus_produktforslag_plan_jamfor_433(p.kort);
  end if;
  if zeus_produktforslag_plan_prova_433(p.kort, 'prov') is not distinct from 'godkand'
     or (select status from zeus_agarbeslut where id = p.kort) <> 'vantar' then
    raise exception '524: 433 svarade på ägarens kort';
  end if;
  raise notice '524 OK: ersättningsplanen väntar på ägaren som förut';
end $$;

-- Ändrar en sak, läser kraven som återstår och rullar tillbaka.
create function pg_temp.prova(p_namn text, p_andra text, p_krav text[], p_ram numeric) returns void language plpgsql as $f$
declare v text[]; r numeric;
begin
  begin
    perform set_config('session_replication_role', 'replica', true);
    execute p_andra;
    perform set_config('session_replication_role', 'origin', true);
    select coalesce(array_agg(k ->> 'text'), '{}') into v from jsonb_array_elements(zeus_forslag_kvarkrav_524((select pid from p524))) k;
    r := zeus_forslag_ram_524((select pid from p524));
    raise exception sqlstate 'P0524';
  exception when sqlstate 'P0524' then null;
  end;
  if v is distinct from p_krav or r is distinct from p_ram then
    raise exception '524: % gav % och % kr, väntat % och % kr', p_namn, v, r, p_krav, p_ram;
  end if;
  raise notice '524 OK: %', p_namn;
end $f$;

-- 30 kr minus de byggda 20 kr ger 10 kr kvar.
select pg_temp.prova('ett krav återstår', 'select 1', array['Sidan fungerar i mobil'], 10);
select pg_temp.prova('ett krav vars ena del inte är byggd återstår', $$update zeus_byggplaner set delar = jsonb_build_array(delar -> 0,
  pg_temp.del(2, 10, array['Sidan fungerar i mobil', 'Källan står vid varje värde'])) where id = (select gammal from p524)$$,
  array['Källan står vid varje värde', 'Sidan fungerar i mobil'], 10);
select pg_temp.prova('en order från före förslaget bygger inget krav', $$update zeus_byggorder set created_at = now() - interval '8 days'
  where plan_id = (select gammal from p524) and del_nr = 1$$, array['Sidan visar tre platser', 'Källan står vid varje värde', 'Sidan fungerar i mobil'], 30);
select pg_temp.prova('alla krav är byggda', $$update zeus_byggorder set status = 'godkand' where plan_id = (select gammal from p524)$$, '{}', 0);
select pg_temp.prova('en spärrad plan med ett krav i två delar', $$update zeus_byggplaner set status = 'sparrad', delar = jsonb_build_array(delar -> 0,
  pg_temp.del(2, 10, array['Sidan fungerar i mobil', 'Källan står vid varje värde'])) where id = (select gammal from p524)$$,
  array['Källan står vid varje värde', 'Sidan fungerar i mobil'], 10);
select pg_temp.prova('en gammal spärrad plan bredvid den godkända räknas inte', $$insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  select pid, 3, jsonb_build_array(pg_temp.del(1, 5, array['Sidan visar tre platser'])), 5, repeat('7', 64), 'sparrad', 'Prov 524: spärrad.', now() - interval '6 days' from p524$$,
  array['Sidan fungerar i mobil'], 10);
select pg_temp.prova('en gammal spärrad plan före en klar plan gäller inte', $$update zeus_byggplaner set status = 'klar' where id = (select gammal from p524);
  insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
  select pid, 0, jsonb_build_array(pg_temp.del(9, 5, array['Sidan visar tre platser'])), 5, repeat('7', 64), 'sparrad', 'Prov 524: spärrad.', now() - interval '9 days' from p524$$,
  array['Sidan fungerar i mobil'], 0);
select pg_temp.prova('ett ersatt förslag som aldrig byggdes tar inte över en spärrad plan', $$update zeus_byggplaner set status = 'sparrad',
  delar = jsonb_build_array(delar -> 0, pg_temp.del(2, 10, array['Sidan fungerar i mobil', 'Källan står vid varje värde'])) where id = (select gammal from p524);
  update zeus_byggplaner set status = 'ersatt' where id = (select ny from p524)$$,
  array['Källan står vid varje värde', 'Sidan fungerar i mobil'], 10);
select pg_temp.prova('gällande plan från före förslaget, delar byggda under det',
  $$update zeus_byggplaner set beslutad_at = now() - interval '8 days' where id = (select gammal from p524)$$, array['Sidan fungerar i mobil'], 10);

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
    raise exception '524: målet säger fel belopp: %', m;
  end if;
  -- En spärrad plan ger samma mål som en godkänd.
  v := m;
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggplaner set status = 'sparrad' where id = p.gammal;
  if zeus_produktforslag_planmal_433(p.pid) is distinct from v then
    raise exception '524: målet efter en spärrad plan: %', zeus_produktforslag_planmal_433(p.pid);
  end if;
  -- Utan gällande plan är hela målet som före 524.
  update zeus_byggplaner set status = 'klar', beslutad_at = now() - interval '8 days' where id = p.gammal;
  m := zeus_produktforslag_planmal_433(p.pid);
  if m is distinct from (select mal from klar_fore) or m not like '%högre än 30.00 kr%' then
    raise exception '524: målet utan gällande plan har ändrats: %', m;
  end if;
  update zeus_byggplaner set status = 'godkand', beslutad_at = now() - interval '5 days' where id = p.gammal;
  perform set_config('session_replication_role', 'origin', true);
  v := zeus_projekt_byggstopp_425(p.pid, true);
  if v is null or v like '%(524%' then
    raise exception '524: kraven står i målet utanför 367: %', v;
  end if;
  perform set_config('zeus.omplanering_367', p.pid::text, true);
  if zeus_projekt_byggstopp_425(p.pid, true) is distinct from v || zeus_forslag_kravstycke_524(p.pid)
     or zeus_forslag_kravstycke_524(p.pid) not like '%["Sidan fungerar i mobil"]%' or length(zeus_byggplan_planeringsmal(p.pid)) > 8000 then
    raise exception '524: 367:s mål: %', zeus_projekt_byggstopp_425(p.pid, true);
  end if;
  -- Många stora delar: kraven tränger inte undan dem. 426 jämför planen med delarna.
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggplaner set delar = (select jsonb_agg(pg_temp.del(i, 1, array[repeat('k', 1100) || i])) from generate_series(1, 8) i) where id = p.gammal;
  update board_projects set thesis = repeat('t', 600), goal_metric = repeat('m', 300), stop_criteria = repeat('s', 300) where id = p.pid;
  update zeus_produktforslag set krav = (select jsonb_agg(jsonb_build_object('text', repeat('å', 1500) || i, 'matt', 'm')) from generate_series(1, 5) i) where id = p.forslag;
  perform set_config('session_replication_role', 'origin', true);
  v := zeus_projekt_byggstopp_425(p.pid, true);
  if v like '%(524; JSON%' or v not like '%inte ryms här (524): 5.%' or v not like '%"nr": 2,%' or length(zeus_byggplan_planeringsmal(p.pid)) > 8000 then
    raise exception '524: kraven trängde undan delarna eller antalet saknas: %', v;
  end if;
  -- Ryms bara markeringen står antalet där i stället.
  perform set_config('session_replication_role', 'replica', true);
  update zeus_byggplaner set delar = (select jsonb_agg(jsonb_set(pg_temp.del(i, 1, array['k']), '{nr}', to_jsonb(1000000 + i))) from generate_series(1, 700) i) where id = p.gammal;
  perform set_config('session_replication_role', 'origin', true);
  v := zeus_projekt_byggstopp_425(p.pid, true);
  if v not like '(Byggstoppen och den godkända planens delar ryms inte%inte ryms här (524): 5.' or length(zeus_byggplan_planeringsmal(p.pid)) > 8000 then
    raise exception '524: markeringen saknar antalet krav: %', v;
  end if;
  perform set_config('zeus.omplanering_367', '', true);
  raise notice '524 OK: kraven når planeraren i båda målen, och målet är högst 8000 tecken';
  raise exception sqlstate 'P0524';
exception when sqlstate 'P0524' then null;
end $$;

\ir ../../supabase/rollback/524_planerarens_krav.sql
\ir ../../supabase/rollback/524_planerarens_krav.sql
do $$ begin
  if exists (select 1 from kalla_fore f join pg_proc p on p.oid = f.fn::regprocedure where pg_get_functiondef(p.oid) <> f.k or p.proacl::text <> f.acl)
     or (select count(*) from kalla_fore) <> 2 or exists (select 1 from pg_proc where pronamespace = 'public'::regnamespace and proname ~ '_524$') then
    raise exception '524: återställningen är inte exakt';
  end if;
end $$;
\ir ../../supabase/migrations/524_planerarens_krav.sql
rollback;
\echo '524 OK: kraven som återstår, beloppet, planerarens mål, oförändrat godkännande och återställning'
