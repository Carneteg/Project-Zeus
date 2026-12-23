-- Endast i isolerad testbas med driftlik 415 och 466. Inga modell- eller nätanrop.
\set ON_ERROR_STOP on
begin;
set local plpgsql.check_asserts = on;
select to_regprocedure('public.zeus_marknad_svep_504()') is null as installera \gset
\if :installera
\ir ../../supabase/migrations/504_marknadsutkast.sql
\endif
create function public.zeus_selftest_fixtur_504() returns void language plpgsql as $test$
declare
  pid constant uuid := '34892b56-244f-4bb0-b2f0-b39827af8644';
  ws uuid;
  ide uuid;
  pl uuid;
  o1 uuid;
  besok bigint;
  t uuid;
  r jsonb;
begin
  if exists(select from board_projects where id=pid or slug='elpriskollen') then
    raise exception 'Kräver tom testfixtur';
  end if;
  update zeus_installningar set varde='false' where nyckel in ('qa.automatisk','nodstopp');
  update zeus_installningar set varde='10' where nyckel='uppdrag.standardbudget_sek';
  update zeus_installningar set varde='25' where nyckel='roller.kr_per_dygn';
  select id into ws from zeus_workspaces where slug='projekt';
  insert into board_projects(id,name,slug,status,projektklass,phase,next_action,thesis)
    values(pid,'Test 504','elpriskollen','aktiv','intakt','Validering','Lokalt prov','Testprojekt');
  insert into zeus_projektbyggen(project_id,slug,status,publicerad_at)
    values(pid,'elpriskollen','klar',now());
    perform set_config('zeus.ide_fn', '1', true);
    insert into zeus_ideer (workspace_id, titel, kort, kalla, status, project_id)
    values (ws, 'Självtest 415', '{"problem":"Fixtur för självtest 415."}'::jsonb, 'tobias', 'godkand', pid) returning id into ide;
    perform set_config('zeus.ide_fn', '', true);
  insert into zeus_projektmandat(project_id,ide_id,budget_bygge_sek,budget_verktyg_sek,budget_annonser_sek,
    mandat,kalla,intakt_modell,primart_matt,mal,matkontrakt)
    values(pid,ide,0,0,0,array['publicera'],'import','abonnemang','Kundinitiativ','Mät intresse',
      '{"besok":1,"start":1,"anmalan":1,"konto":1,"aktiv":1,"utm":1,"kalla":1}');
  assert zeus_marknad_svep_504()='spärrat';
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, status, motivering, beslutad_at)
    values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Prov","klart_nar":["Prov"],"sokvagar":["index.html"],"uppskattad_sek":10,"klass":"koda-liten","gap_steg":1},{"nr":2,"titel":"Del 2","mal":"Prov","klart_nar":["Prov"],"sokvagar":["index.html"],"uppskattad_sek":10,"klass":"koda-liten","gap_steg":1}]',
            20, repeat('4', 64), 'godkand', 'Fixtur för självtest 415.', now()) returning id into pl;
    insert into zeus_byggorder (project_id, plan_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, pr_nummer, head_sha)
    values (pid, pl, 1, 'Del 1', 'Startsidan visar priser', array['Sidan visar priser', 'Sidan svarar 200'], array['index.html'], 10, 'granskas', 4121, '77420b8631bfb2bc5d948489214f0daf27e08c87')
    returning id into o1;
    update zeus_byggorder set status = 'godkand' where id in (o1);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.besok_fn', '1', true);
    insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
    values (pid, 'sidvisning', '/', '{"source":"zeus-leveranskvitto"}', repeat('c', 64)) returning id into besok;
    perform set_config('zeus.besok_fn', '', true);
    perform set_config('zeus.leveranskvitto_fn', '1', true);
    insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, last_commit, pr_nummer, head_sha, granskad_sha,
      mergad_sha, vercel_status, adress, webblasarprov, webblasarprov_at, prov_start_at, projekt_url, besok_id, korning, status, klar_at, publiceringsgrind)
    select o.id, pid, 'lk-' || substr(replace(o.id::text, '-', ''), 1, 16), o.head_sha, o.pr_nummer, o.head_sha, o.head_sha,
           o.head_sha, 'klar', 'https://zeus-selftest-415.vercel.app', '{"gick":true,"priser":24}', now(), now(),
           'https://zeus-selftest-415.vercel.app', besok, 'gick', 'klar', now(), '{"byggd":{"godkand":true},"publik":{"godkand":true}}'
      from zeus_byggorder o where o.id = o1;
  perform set_config('zeus.leveranskvitto_fn','',true);
  assert zeus_marknad_svep_504()='spärrat';
  insert into zeus_projektmandat_tillagg(project_id,mandat) values(pid,array['organiskt']);
  assert zeus_marknad_svep_504()='spärrat';
  insert into zeus_projektmandat_tillagg(project_id,mandat) values(pid,array['salja']);
  update zeus_installningar set varde='0' where nyckel='roller.kr_per_dygn';
  assert zeus_marknad_svep_504()='budget';
  update zeus_installningar set varde='25' where nyckel='roller.kr_per_dygn';
  update board_projects set sales_paused=true where id=pid;
  assert zeus_marknad_svep_504()='spärrat';
  update board_projects set sales_paused=false where id=pid;
  update zeus_installningar set varde='true' where nyckel='nodstopp';
  assert zeus_marknad_svep_504()='spärrat';
  update zeus_installningar set varde='false' where nyckel='nodstopp';
  update zeus_installningar set varde='true' where nyckel='qa.automatisk';
  r := zeus_roller_svep_415();
  assert r->>'marknad_504'='beställt',r::text;
  assert zeus_marknad_svep_504()='pågår';
  select a.id into strict t from agent_tasks a join agent_events e on e.task_id=a.id
    where e.event_type='roll_vackt' and e.data#>>'{ref,typ}'='marknadsutkast_504'
      and a.goal like '[TEXTLÄGE] [KLASS:skriva] [ROLL:marknadsforare '||pid||'] %'
      and a.workspace_id=(select id from zeus_workspaces where slug='zeus') and a.budget_sek=10;
  begin
    update agent_tasks set created_at=now()-interval '121 minutes' where id=t;
    assert zeus_marknad_svep_504()='hinder';
    assert zeus_marknad_svep_504()='avslutat';
    assert (select count(*)=1 from agent_events where event_type='marknad_svar_504' and task_id=t);
    raise sqlstate 'P0504';
  exception when sqlstate 'P0504' then null;
  end;
  update agent_tasks set status='running',started_at=now() where id=t;
  update agent_tasks set status='completed',completed_at=now(),result=$s$```json
{"hypotes":"Hushåll med timpris","utkast":"Se elpris i ditt område","kundinitiativ":"Begär bevakning","matning":"Andel externa besök under en vecka"}
```$s$ where id=t;
  begin
    update board_projects set sales_paused=true where id=pid;
    assert zeus_marknad_svep_504()='hinder';
    raise sqlstate 'P0504';
  exception when sqlstate 'P0504' then null;
  end;
  begin
    update agent_tasks set result='Ingen struktur' where id=t;
    assert zeus_marknad_svep_504()='hinder';
    assert zeus_marknad_svep_504()='avslutat';
    raise sqlstate 'P0504';
  exception when sqlstate 'P0504' then null;
  end;
  assert zeus_marknad_svep_504()='för granskning';
  assert zeus_marknad_svep_504()='avslutat';
  assert (select count(*)=2 from zeus_rollhandelse where projekt_id=pid and belagg=t::text);
  assert not exists(select from zeus_projekt_erbjudanden where project_id=pid);
  assert not exists(select from zeus_selftest_marknad_504() where not ok);
end $test$;
select zeus_selftest_fixtur_504();
\ir ../../supabase/rollback/504_marknadsutkast.sql
do $$begin
  assert (select md5(prosrc) from pg_proc where oid='public.zeus_roller_svep_415()'::regprocedure)
      = '6a7d1f0c6e54ca9bf78cda69f9419dc2';
end$$;
rollback;
