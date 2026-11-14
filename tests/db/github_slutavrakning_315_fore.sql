\set ON_ERROR_STOP on
-- Identical behavioral probe before and after 315. A runtime finally is not GitHub completion.
begin;
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
update zeus_installningar set varde='false' where nyckel='exekverare.molnet';
select set_config('request.jwt.claims','{"role":"service_role"}',true);
select set_config('zeus.moln_korning_fn','1',true);
do $$ declare t uuid; k uuid; begin
  insert into agent_tasks(goal,workspace_id) select '[TEXTLÄGE] early cost regression315',id from zeus_workspaces where slug='zeus' returning id into t;
  insert into zeus_moln_korningar(task_id,forsok) values(t,0) returning id into k;
  update zeus_moln_korningar set status='startad',github_run_id=31509,startad_at=now() where id=k;
  perform zeus_moln_klar(k,'klar',1,null);
  if (select kostnad_sek is not null from zeus_moln_korningar where id=k) then
    raise exception '315 regression: runtime-end already booked a cost';
  end if;
  raise notice '315 PASS: runtime-end awaits complete GitHub receipt and price';
end $$;
rollback;
