-- Syntetiska projekt och källmarkörer. Kör på kastbar PG16 efter 456, 466 och 510.
\set ON_ERROR_STOP on
begin;
-- Samma databasläge inför varje anrop, även dygnsspärren. Inga produktionsfunktioner ersätts.
create function pg_temp.prova516(pid uuid, vantat text, koder jsonb) returns void language plpgsql as $$
declare
  uppdrag uuid;
  mal text;
  kvitto jsonb;
begin
  uppdrag := public.zeus_nasta_plan_lagg(pid,'planera');
  if uppdrag is null then raise exception '516: inget uppdrag (%)', zeus_nasta_plan_hinder(pid); end if;
  select t.goal, e.data->'planeringsrad_516' into strict mal, kvitto
    from agent_tasks t join agent_events e on e.task_id=t.id
   where t.id=uppdrag and e.event_type='byggplan_planering' and e.data->>'project_id'=pid::text;
  if mal is distinct from vantat or kvitto is distinct from koder or length(mal)>8000 then
    raise exception '516: fel mål eller läskvitto (väntat %, fick %, längd %/%)', koder, kvitto, length(vantat), length(mal);
  end if;
  raise exception using errcode='ZX516';
exception when sqlstate 'ZX516' then null;
end $$;
do $prov$
declare
  p uuid;
  pl uuid;
  o uuid;
  tk uuid;
  t uuid;
  k uuid;
  a uuid;
  b uuid;
  ao uuid;
  atask uuid;
  bo uuid;
  btask uuid;
  f1 bigint;
  f2 bigint;
  f3 bigint;
  okand bigint;
  test_id bigint;
  felprojekt bigint;
  annan bigint;
  annat_b bigint;
  markor text;
  ide uuid;
  grund text;
  rad text;
  c uuid;
begin
  if current_database() !~ '^zeus_selftest_' then raise exception '510 kräver testdatabas'; end if;
  if exists (select from public.zeus_lardom_belagg_510) then raise exception '510: inte tom provbank'; end if;
  update zeus_installningar set varde=to_jsonb(nyckel='bygge.planera_auto')
    where nyckel in ('bygge.planera_auto','nodstopp','flodesprov.aktiv','produktforslag.aktiv');
  perform set_config('zeus.byggorder_fn','1',true);
  foreach markor in array array['privat-510-alfa-https://example.invalid','privat-510-beta-kundnamn','privat-516-gamma'] loop
    insert into board_projects (name, thesis, status, phase)
      values ('Prov 510 ' || gen_random_uuid(), markor, 'aktiv', 'Validering') returning id into p;
    -- Samma startunderlag som i 456:s tvåprojektsprov, även om 481 är installerad.
    if to_regclass('public.zeus_kartbeslut_481') is not null then
      insert into agent_tasks(goal,status,workspace_id) select 'Prov karta 510','completed',id
        from zeus_workspaces where slug='zeus' returning id into strict t;
      perform set_config('zeus.systemkarta_fn','1',true);
      insert into zeus_systemkartor(project_id,task_id,version,karta) values(p,t,1,
        '{"sammanfattning":"Prov av systemkarta","komponenter":[{"id":"sida","namn":"Startsida","lager":"gransnitt","status":"finns","kalla":"plattform.publicering","utforande":"automatiskt"}]}')
        returning id into k;
      perform set_config('zeus.systemkarta_fn','',true);
      insert into zeus_kartbeslut_481(karta_id) values(k);
      perform set_config('zeus.forstaelse_fn','1',true);
      insert into zeus_projektanalys(project_id,version,omgang,mall_version,status,rapport,framtid,gap,intakt_db,citat)
        values(p,1,1,1,'godkand','{}','{}','[]','{}',1);
      perform set_config('zeus.forstaelse_fn','',true);
      update board_projects set goal_target=5,goal_unit='besokare',goal_source='besok' where id=p;
    end if;
    insert into zeus_ideer(workspace_id,titel,kort,kalla,status,project_id)
      select id,'Prov 516','{}','tobias','godkand',p from zeus_workspaces where slug='zeus' returning id into strict ide;
    insert into zeus_projektmandat(project_id,ide_id,budget_bygge_sek,budget_verktyg_sek,budget_annonser_sek,mandat,kommentar,kalla)
      values(p,ide,600,0,0,'{}','Prov 516','import');
    insert into zeus_byggplaner(project_id,version,delar,total_sek,sha256,status,motivering,beslutad_at,klar_at)
      values(p,1,'[{"nr":1}]',10,encode(sha256(convert_to(p::text,'UTF8')),'hex'),'klar','Prov av generell lärdom 510.',now()-interval '31 days',now()-interval '30 days')
      returning id into pl;
    insert into zeus_byggorder(plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status,utfall)
      values(pl,p,1,'Del 1','Prov av generell lärdom 510.',array['klart'],array['test.txt'],10,'underkand',markor)
      returning id into o;
    perform set_config('zeus.projekt_fn','1',true);
    insert into agent_tasks(goal,workspace_id,source,budget_sek,projekt_id,projekt_typ,status)
      values ('[BYGGORDER ' || o || '] ' || markor,
        (select id from zeus_workspaces where slug='projekt'),'projekt',10,p,'bygg','pending') returning id into tk;
    perform set_config('zeus.projekt_fn','',true);
    update zeus_byggorder set task_id=tk where id=o;
    if a is null then a:=p; ao:=o; atask:=tk; elsif b is null then b:=p; bo:=o; btask:=tk; else c:=p; end if;
  end loop;
  perform set_config('zeus.byggorder_fn','',true);

  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,sammanfattning,testfall)
    values(a,ao,atask,'bygg','bygg','underkand','ci_rod','privat-510-alfa hemlig sökväg',false) returning id into f1;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,sammanfattning,testfall)
    values(a,ao,atask,'bygg','bygg','underkand','ci_rod','privat-510-alfa igen',false) returning id into f2;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,sammanfattning,testfall)
    values(b,bo,btask,'bygg','bygg','fel','ci_rod','privat-510-beta hemlig URL',false) returning id into f3;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,sammanfattning,testfall)
    values(b,bo,btask,'bygg','bygg','fel','ci_rod privat-510-beta','privat-510-beta',false) returning id into okand;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,testfall)
    values(b,bo,btask,'bygg','bygg','fel','ci_rod',true) returning id into test_id;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,testfall)
    values(b,ao,atask,'bygg','bygg','fel','ci_rod',false) returning id into felprojekt;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,testfall)
    values(a,ao,atask,'bygg','bygg','fel','avklippt',false) returning id into annan;
  insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,testfall)
    values(b,bo,btask,'bygg','bygg','fel','ingen_klar',false) returning id into annat_b;

  grund := zeus_byggplan_planeringsmal(a);
  rad := E'\n\nBekräftade tekniska råd för planen:\n- Verifiera obligatorisk CI på den exakta kodversionen före leverans.';
  perform pg_temp.prova516(a,grund,null);
  -- Varken fria texter, fel projekt eller prov får ändra målet.
  if zeus_lardom_registrera_510(okand) or zeus_lardom_registrera_510(felprojekt)
    or zeus_lardom_registrera_510(test_id) then raise exception '516: osäker källa'; end if;
  -- Framgång och oklart utfall ger ingen härledd framgångsfaktor i 510.
  foreach markor in array array['godkand','stoppad'] loop
    insert into zeus_forsok(project_id,order_id,task_id,uppgiftstyp,roll,resultat,felsignatur,testfall)
      values(b,bo,btask,'bygg','bygg',markor,'ci_rod',false) returning id into test_id;
    if zeus_lardom_registrera_510(test_id) then raise exception '516: falskt belägg'; end if;
  end loop;
  perform zeus_lardom_registrera_510(f1);
  perform zeus_lardom_registrera_510(f2);
  perform zeus_lardom_registrera_510(annan);
  perform pg_temp.prova516(a,grund,null);
  perform zeus_lardom_registrera_510(f3);
  perform pg_temp.prova516(a,grund || rad,'["ci_verifiering"]');
  perform pg_temp.prova516(c,zeus_byggplan_planeringsmal(c),null);
  begin
    update board_projects set projektklass='test' where id=b;
    perform pg_temp.prova516(a,grund,null);
    raise exception using errcode='ZX517';
  exception when sqlstate 'ZX517' then null;
  end;
  begin
    update board_projects set name=repeat('x',8000) where id=a;
    if length(zeus_byggplan_planeringsmal(a)) <> 8000 then raise exception '516: långt mål saknas'; end if;
    perform pg_temp.prova516(a,zeus_byggplan_planeringsmal(a),null);
    raise exception using errcode='ZX517';
  exception when sqlstate 'ZX517' then null;
  end;
  begin
    perform set_config('zeus.byggorder_fn','1',true);
    insert into zeus_byggplaner(project_id,version,delar,total_sek,sha256,status,motivering,beslutad_at,klar_at)
      values(a,2,'[{"nr":1}]',10,encode(sha256(convert_to(a::text||'2','UTF8')),'hex'),'klar','Ny plan utan egna belägg för 516.',now()-interval '29 days',now()-interval '28 days');
    perform set_config('zeus.byggorder_fn','',true);
    perform pg_temp.prova516(a,zeus_byggplan_planeringsmal(a),null);
    raise exception using errcode='ZX517';
  exception when sqlstate 'ZX517' then null;
  end;
  perform zeus_lardom_registrera_510(annat_b);
  perform pg_temp.prova516(a,grund || rad || E'\n- Avgränsa arbetet och verifiera ett fullständigt slutkvitto innan bygget räknas som klart.',
    '["ci_verifiering","slutkvitto"]');
  perform zeus_lardom_aterkalla_510(annat_b);
  perform zeus_lardom_aterkalla_510(f3);
  perform pg_temp.prova516(a,grund,null);
end $prov$;
rollback;
