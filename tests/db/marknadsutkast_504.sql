-- Endast i isolerad testbas med driftlik 415 och 466. Inga modell- eller nätanrop.
\set ON_ERROR_STOP on
begin;
set local plpgsql.check_asserts = on;
do $$begin
  assert to_regprocedure('public.zeus_selftest_nytt_forslag_505()') is not null, '505 ska vara installerad';
  assert to_regprocedure('public.zeus_selftest_natt_506()') is not null, '506 ska vara installerad';
  assert to_regprocedure('public.zeus_marknad_svep_504()') is null, '504 installeras sist';
  assert (select md5(prosrc) from pg_proc where oid='public.zeus_roller_svep_415()'::regprocedure)
      = '6a7d1f0c6e54ca9bf78cda69f9419dc2';
end$$;
\ir ../../supabase/migrations/504_marknadsutkast.sql
create function public.zeus_selftest_fixtur_504() returns void language plpgsql as $test$
declare
  pid constant uuid := '34892b56-244f-4bb0-b2f0-b39827af8644';
  ws uuid;
  ide uuid;
  pl uuid;
  o1 uuid;
  o2 uuid;
  o3 uuid;
  o4 uuid;
  fremmande uuid;
  ref jsonb;
  annan_pid constant uuid := '50400000-0000-4000-8000-000000000001';
  adress constant text := 'https://zeus-selftest-415.vercel.app';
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
  insert into zeus_projektbyggen(project_id,slug,status,publicerad_at,url)
    values(pid,'elpriskollen','klar',now(),adress||'/');
  insert into board_projects(id,name,slug,status,projektklass,phase,next_action,thesis)
    values(annan_pid,'Annat test','annan-504','aktiv','intakt','Validering','Lokalt prov','Testprojekt');
  insert into agent_tasks(goal,workspace_id)
    values('[TEXTLÄGE] [KLASS:skriva] [ROLL:marknadsforare '||annan_pid||'] Främmande uppdrag i test',
      (select id from zeus_workspaces where slug='zeus')) returning id into fremmande;
  insert into agent_events(task_id,event_type,data) values(fremmande,'roll_vackt',
    jsonb_build_object('project_id',pid,'roll','marknadsforare',
      'ref',jsonb_build_object('typ','marknadsutkast_504','project_id',pid)));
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
    values (pid, 1, '[{"nr":1,"titel":"Del 1","mal":"Prov","klart_nar":["Prov"],"sokvagar":["index.html"],"uppskattad_sek":10,"klass":"koda-liten","gap_steg":1},{"nr":2,"titel":"Del 2","mal":"Prov","klart_nar":["Prov"],"sokvagar":["index.html"],"uppskattad_sek":10,"klass":"koda-liten","gap_steg":1},{"nr":3,"titel":"Del 3","mal":"Prov","klart_nar":["Prov"],"sokvagar":["index.html"],"uppskattad_sek":10,"klass":"koda-liten","gap_steg":1},{"nr":4,"titel":"Del 4","mal":"Prov","klart_nar":["Prov"],"sokvagar":["index.html"],"uppskattad_sek":10,"klass":"koda-liten","gap_steg":1}]',
            40, repeat('4', 64), 'godkand', 'Fixtur för självtest 415.', now()) returning id into pl;
    insert into zeus_byggorder (project_id, plan_id, del_nr, titel, mal, klart_nar, sokvagar, budget_sek, status, pr_nummer, head_sha)
    select pid, pl, nr, 'Del '||nr, 'Startsidan visar priser', array['Sidan visar priser', 'Sidan svarar 200'], array['index.html'],
      10, 'granskas', pr, repeat(nr::text,40) from (values (1,31),(2,34),(3,35),(4,36)) v(nr,pr);
    select id into strict o1 from zeus_byggorder where plan_id=pl and del_nr=1;
    select id into strict o2 from zeus_byggorder where plan_id=pl and del_nr=2;
    select id into strict o3 from zeus_byggorder where plan_id=pl and del_nr=3;
    select id into strict o4 from zeus_byggorder where plan_id=pl and del_nr=4;
    update zeus_byggorder set status = 'godkand' where id in (o1,o2,o3,o4);
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('zeus.besok_fn', '1', true);
    insert into zeus_projekt_besok (project_id, typ, sokvag, utm, besokare)
    values (pid, 'sidvisning', '/', '{"source":"zeus-leveranskvitto"}', repeat('c', 64)) returning id into besok;
    perform set_config('zeus.besok_fn', '', true);
    perform set_config('zeus.leveranskvitto_fn', '1', true);
    insert into zeus_projekt_leveranskvitton (order_id, project_id, nyckel, last_commit, pr_nummer, head_sha, granskad_sha,
      mergad_sha, vercel_status, adress, webblasarprov, webblasarprov_at, prov_start_at, projekt_url, besok_id, korning,
      status, klar_at, publiceringsgrind, created_at)
    select o.id, case when o.id=o4 then annan_pid else pid end,
      'lk-' || substr(replace(o.id::text, '-', ''), 1, 16), o.head_sha, o.pr_nummer, o.head_sha, o.head_sha, o.head_sha,
      'klar', a.url, '{"gick":true,"priser":24}', now(), now(), a.url, besok, 'gick',
      case when o.id=o2 then 'ofullstandig' else 'klar' end, case when o.id<>o2 then now() end,
      '{"byggd":{"godkand":true},"publik":{"godkand":true}}',now()+o.del_nr*interval '1 minute'
      from zeus_byggorder o
      cross join lateral (select case when o.id=o3 then 'https://zeus-annan-504.vercel.app' else adress end as url) a
      where o.id in (o1,o2,o3,o4);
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
  -- Om den enda kompletta produktleveransen inte är den auktoriserade adressen ska inget beställas.
  begin
    update zeus_projektbyggen set url='https://zeus-ny-504.vercel.app' where project_id=pid;
    assert zeus_marknad_svep_504()='spärrat';
    raise sqlstate 'P0504';
  exception when sqlstate 'P0504' then null;
  end;
  -- Om 34 hinner bli komplett innan beställning väljs 34 (inte ett hårdkodat nummer/SHA).
  begin
    perform set_config('zeus.leveranskvitto_fn','1',true);
    update zeus_projekt_leveranskvitton set status='klar', klar_at=now() where order_id=o2;
    perform set_config('zeus.leveranskvitto_fn','',true);
    assert zeus_marknad_svep_504()='beställt';
    assert exists(select from agent_events where event_type='roll_vackt'
      and data#>>'{ref,typ}'='marknadsutkast_504' and data#>>'{ref,order_id}'=o2::text);
    raise sqlstate 'P0504';
  exception when sqlstate 'P0504' then null;
  end;
  update zeus_installningar set varde='true' where nyckel='qa.automatisk';
  r := zeus_roller_svep_415();
  assert r->>'marknad_504'='beställt',r::text;
  assert zeus_marknad_svep_504()='pågår';
  select a.id into strict t from agent_tasks a join agent_events e on e.task_id=a.id
    where e.event_type='roll_vackt' and e.data#>>'{ref,typ}'='marknadsutkast_504'
      and a.goal like '[TEXTLÄGE] [KLASS:skriva] [ROLL:marknadsforare '||pid||'] %'
      and a.workspace_id=(select id from zeus_workspaces where slug='zeus') and a.budget_sek=10;
  assert (select projekt_id is null from agent_tasks where id=t), '415 använder inte det äldre projektfältet';
  select data->'ref' into strict ref from agent_events where task_id=t and event_type='roll_vackt';
  assert ref=jsonb_build_object('typ','marknadsutkast_504','project_id',pid,'order_id',o1,
      'kvitto_nyckel',(select nyckel from zeus_projekt_leveranskvitton where order_id=o1),
      'mergad_sha',repeat('1',40),'pr_nummer',31),ref::text;
  assert (select goal like '%Leveranskvitto för PR 31 är klart.%' from agent_tasks where id=t);
  -- PR34 blir komplett efter beställning: den får inte ersätta PR31 i uppdrag eller svar.
  perform set_config('zeus.leveranskvitto_fn','1',true);
  update zeus_projekt_leveranskvitton set status='klar',klar_at=now() where order_id=o2;
  perform set_config('zeus.leveranskvitto_fn','',true);
  assert zeus_marknad_svep_504()='pågår';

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
  begin
    update agent_events set data=jsonb_set(data,'{ref,mergad_sha}',to_jsonb(repeat('e',40)))
      where task_id=t and event_type='roll_vackt';
    assert zeus_marknad_svep_504()='hinder';
    raise sqlstate 'P0504';
  exception when sqlstate 'P0504' then null;
  end;
  assert zeus_marknad_svep_504()='för granskning';
  assert zeus_marknad_svep_504()='avslutat';
  assert (select count(*)=1 from agent_events where task_id=t and event_type='marknad_svar_504'
      and data->'ref'=ref and data->>'utfall'='för granskning');
  assert (select count(*)=1 from agent_events e join agent_tasks a on a.id=e.task_id
      where e.event_type='roll_vackt' and a.goal like '[TEXTLÄGE] [KLASS:skriva] [ROLL:marknadsforare '||pid||'] %'
      and e.data#>>'{ref,typ}'='marknadsutkast_504');
  assert (select count(*)=2 from zeus_rollhandelse where projekt_id=pid and belagg=t::text);
  assert not exists(select from zeus_projekt_erbjudanden where project_id=pid);
  assert not exists(select from zeus_selftest_marknad_504() where not ok);
end $test$;
select zeus_selftest_fixtur_504();
\ir ../../supabase/rollback/504_marknadsutkast.sql
do $$begin
  assert (select md5(prosrc) from pg_proc where oid='public.zeus_roller_svep_415()'::regprocedure)
      = '6a7d1f0c6e54ca9bf78cda69f9419dc2';
  assert to_regprocedure('public.zeus_marknad_svep_504()') is null;
  assert to_regprocedure('public.zeus_selftest_nytt_forslag_505()') is not null;
  assert to_regprocedure('public.zeus_selftest_natt_506()') is not null;
end$$;
\ir ../../supabase/migrations/504_marknadsutkast.sql
do $$begin
  assert (select count(*)=2 and bool_and(ok) from public.zeus_selftest_marknad_504());
end$$;
\ir ../../supabase/rollback/504_marknadsutkast.sql
rollback;
