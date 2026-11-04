-- Actual caller roles; this fixture is never installed in production.
begin;
select set_config('request.jwt.claims','',true);
insert into agent_tasks(id,goal,workspace_id,status)
values('00000000-0000-4000-8000-000000000218','selftest-acl-218',
       (select id from zeus_workspaces where slug='zeus'),'cancelled');
select set_config('zeus.moln_korning_fn','1',true);
insert into zeus_moln_korningar(id,task_id,forsok)
values('00000000-0000-4000-8000-000000000219','00000000-0000-4000-8000-000000000218',0);
update zeus_moln_korningar set status='avbruten',klar_at=now() where id='00000000-0000-4000-8000-000000000219';
select zeus_moln_halsa_rapportera(8200000000000000,1,repeat('a',40),'00000000-0000-4000-8000-000000000219');

select set_config('request.jwt.claims','{"role":"authenticated","email":"outsider@example.invalid"}',true);
set local role authenticated;
do $$ begin
  if exists(select 1 from public.zeus_moln_halsa_kvitton) then raise exception 'non-owner read evidence';end if;
  begin
    perform public.zeus_moln_halsa_rapportera(8200000000000001,1,repeat('a',40),'00000000-0000-4000-8000-000000000219');
    raise exception 'authenticated wrote evidence';
  exception when insufficient_privilege then null;end;
end $$;
reset role;

select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
set local role authenticated;
do $$ begin
  if not exists(select 1 from public.zeus_moln_halsa_kvitton where run_id=8200000000000000) then
    raise exception 'owner cannot read evidence';end if;
end $$;
reset role;

select set_config('request.jwt.claims','{"role":"service_role"}',true);
set local role service_role;
select public.zeus_moln_halsa_rapportera(8200000000000002,1,repeat('a',40),'00000000-0000-4000-8000-000000000219');
do $$ begin
  begin
    insert into public.zeus_moln_halsa_kvitton(korning_id,run_id,attempt,commit_sha,mottagen_at,timme)
    values('00000000-0000-4000-8000-000000000219',8200000000000003,1,repeat('a',40),now(),date_trunc('hour',now()));
    raise exception 'service role bypassed receipt RPC';
  exception when insufficient_privilege then null;end;
end $$;
reset role;

set local role anon;
do $$ begin
  begin
    perform count(*) from public.zeus_moln_halsa_kvitton;
    raise exception 'anon read evidence';
  exception when insufficient_privilege then null;end;
end $$;
reset role;
rollback;
