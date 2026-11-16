insert into board_projects(id,name,thesis,status,phase)
 values('00000000-0000-4000-8000-000000000731','Självtest 310 projekt','Syntetisk loggkoppling','aktiv','Validering');
select set_config('zeus.byggorder_fn','1',true);
insert into zeus_byggplaner(id,project_id,version,delar,total_sek,sha256,status,motivering)
 values('00000000-0000-4000-8000-000000000732','00000000-0000-4000-8000-000000000731',1,'[]',1,repeat('a',64),'forslag','Syntetisk loggkoppling310');
insert into zeus_byggorder(id,plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,status)
 values('00000000-0000-4000-8000-000000000733','00000000-0000-4000-8000-000000000732','00000000-0000-4000-8000-000000000731',1,'Prov310','Syntetisk loggkoppling310',array['test'],array['test.txt'],1,'stoppad');
select set_config('zeus.byggorder_fn','',true);
select set_config('zeus.moln_korning_fn','1',true);
insert into zeus_moln_korningar(id,task_id,byggorder_id,forsok)
 values('00000000-0000-4000-8000-000000000734','00000000-0000-4000-8000-000000000725','00000000-0000-4000-8000-000000000733',0);
select set_config('zeus.moln_korning_fn','',true);
insert into agent_events(task_id,event_type,data) values
 ('00000000-0000-4000-8000-000000000725','moln_begard','{"test310":"order","byggorder":"00000000-0000-4000-8000-000000000733","korning_id":"invalid","private":"NEVER_EXPOSE_310"}'),
 ('00000000-0000-4000-8000-000000000725','moln_begard','{"test310":"run","byggorder":true,"korning_id":"00000000-0000-4000-8000-000000000734"}'),
 ('00000000-0000-4000-8000-000000000725','moln_begaran_fel','{"test310":"next","efter":"zeus_moln_klar","sqlstate":"NEVER_EXPOSE_310"}'),
 ('00000000-0000-4000-8000-000000000725','moln_begaran_nekad','{"test310":"start-missing","orsak":"starter_uteblir"}'),
 ('00000000-0000-4000-8000-000000000725','moln_begard','{"test310":"invalid","byggorder":"not-a-uuid","korning_id":"not-a-uuid"}');
set local request.jwt.claims='{"role":"authenticated","email":"tobias.carneteg@gmail.com"}';
set local role authenticated;
select pg_temp.check725('order and run map to project',
 (select count(*) from zeus_handelselogg v join agent_events e on v.kalla_id=md5('molnbegaran725:'||e.id::text)::uuid
 where e.data->>'test310' in ('order','run') and v.project_id='00000000-0000-4000-8000-000000000731' and v.niva='projekt')=2);
select pg_temp.check725('invalid event references are safe and stay global',
 exists(select 1 from zeus_handelselogg v join agent_events e on v.kalla_id=md5('molnbegaran725:'||e.id::text)::uuid
 where e.data->>'test310'='invalid' and v.project_id is null and v.niva='zeus'));
select pg_temp.check725('completed-run failure is not labelled queued',
 exists(select 1 from zeus_handelselogg v join agent_events e on v.kalla_id=md5('molnbegaran725:'||e.id::text)::uuid
 where e.data->>'test310'='next' and v.rubrik='Nästa molnbegäran efter avslutad körning kunde inte skapas'
 and v.detalj='Körningen är avslutad; nästa molnbegäran misslyckades'));
select pg_temp.check725('starter_uteblir has an owner label',
 exists(select 1 from zeus_handelselogg v join agent_events e on v.kalla_id=md5('molnbegaran725:'||e.id::text)::uuid
 where e.data->>'test310'='start-missing' and v.detalj='Flera molnstarter har uteblivit'));
select pg_temp.check725('raw event payload is never projected',
 not exists(select 1 from zeus_handelselogg where rubrik like '%NEVER_EXPOSE_310%' or detalj like '%NEVER_EXPOSE_310%'));
reset role;
select set_config('zeus.uppdrag_fn','1',true);
update agent_tasks set board_project_id='00000000-0000-4000-8000-000000000731' where id='00000000-0000-4000-8000-000000000725';
select set_config('zeus.uppdrag_fn','',true);
select pg_temp.check725('task project fallback resolves malformed references',
 exists(select 1 from zeus_handelselogg v join agent_events e on v.kalla_id=md5('molnbegaran725:'||e.id::text)::uuid
 where e.data->>'test310'='invalid' and v.project_id='00000000-0000-4000-8000-000000000731' and v.niva='projekt'));
