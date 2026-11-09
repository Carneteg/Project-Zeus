\set ON_ERROR_STOP on
begin;
create function pg_temp.check_it(v boolean, label text) returns void language plpgsql as $$ begin
 if not coalesce(v,false) then raise exception '267 FAIL: %',label; end if;
 raise notice '267 PASS: %',label;
end $$;
-- Deterministic fixture, real triggers. It never contacts providers.
insert into public.agent_tasks(id,goal,status,workspace_id)
values ('a7000000-0000-4000-8000-000000000001','[TEXTLÄGE] kvitto fixture secret-do-not-export','pending',
 (select id from zeus_workspaces where slug='zeus'));
update public.agent_tasks set status='completed',completed_at=now(),result='secret-do-not-export'
 where id='a7000000-0000-4000-8000-000000000001';
-- Cross-workspace task is indistinguishable from missing, even to broker.
insert into public.agent_tasks(id,goal,status,workspace_id)
values ('a7000000-0000-4000-8000-000000000002','[TEXTLÄGE] project private','pending',
 (select id from zeus_workspaces where slug='projekt'));
-- Direct SQL claims, including admin email, never authenticate this API.
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
do $$ begin
 perform public.zeus_kontrollkvitto('a7000000-0000-4000-8000-000000000001');
 raise exception 'direct SQL accepted';
exception when insufficient_privilege then null; end $$;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
do $$ begin
 perform public.zeus_kontrollkvitto('a7000000-0000-4000-8000-000000000001');
 raise exception 'direct service claims accepted';
exception when insufficient_privilege then null; end $$;
set session authorization authenticator;
set local role authenticated;
select set_config('request.jwt.claims','{"role":"authenticated","email":"other@example.invalid"}',true);
do $$ begin
 perform public.zeus_kontrollkvitto('a7000000-0000-4000-8000-000000000001');
 raise exception 'non-owner accepted';
exception when insufficient_privilege then null; end $$;
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
do $$ declare j jsonb; begin
 j:=public.zeus_kontrollkvitto('a7000000-0000-4000-8000-000000000001');
 if not (j ? 'arende_status') or j->>'workspace'<>'zeus' or j->'tasks'->0->>'status'<>'completed' or j::text like '%secret-do-not-export%' then
   raise exception 'owner receipt invalid or leaked'; end if;
 if (j->'accounting'->>'settled')::boolean or j->'accounting'->>'booked_sek' is not null then
   raise exception 'missing calls must remain unknown'; end if;
end $$;
reset role;
set local role service_role;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
do $$ declare j jsonb; begin
 j:=public.zeus_kontrollkvitto('a7000000-0000-4000-8000-000000000001');
 if j->>'source'<>'db' then raise exception 'broker receipt invalid'; end if;
 begin
   perform public.zeus_kontrollkvitto('a7000000-0000-4000-8000-000000000099');
   raise exception 'absent task accepted';
 exception when no_data_found then null; end;
 begin
   perform public.zeus_kontrollkvitto('a7000000-0000-4000-8000-000000000002');
   raise exception 'foreign workspace accepted';
 exception when no_data_found then null; end;
end $$;
reset role;
reset session authorization;
select pg_temp.check_it(not has_function_privilege('anon','public.zeus_kontrollkvitto(uuid)','execute'),'anon denied');
select pg_temp.check_it(not has_function_privilege('service_role','public.zeus_driftstatus()','execute'),'driftstatus still denied');
select pg_temp.check_it(not exists (select 1 from public.zeus_selftest_kontrollkvitto_267() where not ok),'catalog tests');
rollback;

-- Real reservation -> normal final accounting; no mocked sums or disabled triggers.
begin;
update public.zeus_workspaces set status='aktiv',vaxel_pa=true,
 monthly_budget_sek=greatest(monthly_budget_sek,500) where slug='zeus';
insert into public.agent_tasks(id,goal,workspace_id)
values ('a7000000-0000-4000-8000-000000000003','[TEXTLÄGE] selftest267 accounting',
 (select id from public.zeus_workspaces where slug='zeus'));
insert into public.zeus_vaxel_log(id,workspace_id,task_id,klass,provider,model,steg,status,kostnad_sek,
 exekverare,prompt_version,trace_id,styrkontrakt_version,styrkontrakt_sha256)
select 'b7000000-0000-4000-8000-000000000003',w.id,'a7000000-0000-4000-8000-000000000003',
 'klassa',p.provider,p.model,1,'reserverad',0.1234,'selftest','selftest-267','selftest-267-accounting',
 'zeus-governance-v2','9e4ee2938c4b8564d9061d69059dc6619863bfde98c56d1101ceee6d33709fdd'
from public.zeus_workspaces w cross join lateral (select provider,model from public.zeus_model_prices
 where aktiv and provider='anthropic' and tier<>'abonnemang' order by model limit 1) p where w.slug='zeus';
update public.agent_tasks set status='completed',completed_at=now() where id='a7000000-0000-4000-8000-000000000003';
set session authorization authenticator;
set local role service_role;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
do $$ declare r jsonb; begin
 r:=public.zeus_kontrollkvitto('a7000000-0000-4000-8000-000000000003');
 if r->'accounting'->>'reserved_sek'<>'0.1234' or (r->'accounting'->>'settled')::boolean then
  raise exception '267: reservation lost or prematurely settled'; end if;
end $$;
update public.zeus_vaxel_log set status='klar',kostnad_sek=0.0896,tokens_in=10,tokens_out=2
 where id='b7000000-0000-4000-8000-000000000003';
do $$ declare r jsonb; begin
 r:=public.zeus_kontrollkvitto('a7000000-0000-4000-8000-000000000003');
 if (r->'accounting'->>'booked_sek')::numeric<>0.0896 or
    (r->'accounting'->>'reserved_sek')::numeric<>0 or not (r->'accounting'->>'settled')::boolean then
  raise exception '267: final accounting receipt incorrect'; end if;
end $$;
reset role;
reset session authorization;
rollback;

-- A provider switch keeps both Zeus attempts in one receipt; even an incident
-- association must not pull a task from a different workspace into that receipt.
begin;
insert into public.agent_tasks(id,goal,workspace_id)
select v.id::uuid,'[TEXTLÄGE] selftest267 related attempts',w.id
from (values
 ('a7000000-0000-4000-8000-000000000004','zeus'),
 ('a7000000-0000-4000-8000-000000000005','zeus'),
 ('a7000000-0000-4000-8000-000000000006','projekt')) v(id,slug)
join public.zeus_workspaces w on w.slug=v.slug;
update public.agent_tasks set status='completed',completed_at=now()
where id in ('a7000000-0000-4000-8000-000000000004','a7000000-0000-4000-8000-000000000005','a7000000-0000-4000-8000-000000000006');
insert into public.zeus_arende(id,klass,kalla,signatur,rubrik,beskrivning,nasta_atgard,status,stangd_at)
values ('c7000000-0000-4000-8000-000000000004','incident','selftest','selftest267-switch',
 'selftest267 switch','secret-do-not-export','secret-do-not-export','stangd',now());
insert into public.zeus_utredning(arende_id,forsok,task_id,leverantor,modell,tak_sek,status,atgard,orsak,avslutad_at)
select 'c7000000-0000-4000-8000-000000000004',v.attempt,v.id::uuid,v.provider,v.model,1,'klar','stang','teknisk',now()
from (values
 (1,'a7000000-0000-4000-8000-000000000004','mistral','synthetic-first'),
 (2,'a7000000-0000-4000-8000-000000000005','google','synthetic-fallback'),
 (3,'a7000000-0000-4000-8000-000000000006','other','private-model')) v(attempt,id,provider,model);
set session authorization authenticator;
set local role service_role;
select set_config('request.jwt.claims','{"role":"service_role"}',true);
do $$ declare r jsonb; r2 jsonb; begin
 r:=public.zeus_kontrollkvitto('a7000000-0000-4000-8000-000000000004');
 r2:=public.zeus_kontrollkvitto('a7000000-0000-4000-8000-000000000005');
 if r->>'arende_status'<>'stangd' or jsonb_array_length(r->'tasks')<>2 or
    jsonb_array_length(r->'attempts')<>2 or r->'attempts'->0->>'provider'<>'mistral' or
    r->'attempts'->1->>'provider'<>'google' or r->'tasks'<>r2->'tasks' or
    r->'accounting'<>r2->'accounting' or r::text like '%private-model%' or
    r::text like '%secret-do-not-export%' then
  raise exception '267: provider-switch receipt missing attempts or leaking workspace/incident text'; end if;
end $$;
reset role;
reset session authorization;
rollback;
