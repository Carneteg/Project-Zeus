\set ON_ERROR_STOP on
begin;
select set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com"}',true);
select set_config('zeus.moln_korning_fn','1',true);
-- Synthetic rollback-only fixture; never activate workers or cloud execution.
update zeus_installningar set varde='false' where nyckel='exekverare.molnet';
select set_config('request.jwt.claims','{"role":"service_role"}',true);
create function pg_temp.assert315(ok boolean,label text) returns void language plpgsql as $$
begin if ok is distinct from true then raise exception '315 FAIL: %',label; end if;
raise notice '315 PASS: %',label; end $$;
create function pg_temp.denied315(receipt jsonb) returns boolean language plpgsql as $$
begin perform zeus_github_slutavrakna_315(receipt); return false;
exception when others then return true; end $$;
create function pg_temp.denied315b(k uuid,run bigint) returns boolean language plpgsql as $$
begin perform zeus_github_koppla_315(k,run); return false;
exception when others then return true; end $$;
create function pg_temp.denied_sql315(q text) returns boolean language plpgsql as $$
begin execute q; return false;
exception when others then return true; end $$;
do $$
declare t uuid; k uuid; receipt jsonb; r jsonb; held numeric; original jsonb;
begin
  insert into agent_tasks(goal,workspace_id) select '[TEXTLÄGE] rollback-only315',id from zeus_workspaces where slug='zeus' returning id into t;
  insert into zeus_moln_korningar(task_id,forsok) values(t,0) returning id into k;
  perform zeus_github_koppla_315(k,31501);
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='startad',startad_at=now() where id=k;
  perform zeus_moln_klar(k,'klar',1,null);
  perform pg_temp.assert315((select kostnad_sek is null and status='klar' and reservation_sek_315>0 from zeus_moln_korningar where id=k),'runtime completion does not book its one-second estimate');
  held:=zeus_moln_manad_kostnad();
  receipt:=jsonb_build_object('repository','Carneteg/Project-Zeus','run_id',31501,'attempt',1,'branch','main',
    'workflow','.github/workflows/zeus-cloud-run.yml','event','workflow_dispatch','sha',repeat('a',40),
    'created_at',now()-interval '11 minutes','updated_at',now(),
    'status','completed','conclusion','success','total_count',1,'jobs',jsonb_build_array(jsonb_build_object(
      'id',1,'run_id',31501,'attempt',1,'status','completed','conclusion','success','runner_id',123,'runner_group_id',0,'runner_group_name','GitHub Actions',
      'runner_label','ubuntu-latest','started_at',now()-interval '10 minutes','completed_at',now()-interval '5 minutes 59 seconds')));
  original:=receipt;
  perform pg_temp.assert315(zeus_github_slutavrakna_315(receipt)->>'status'='pris_saknas','missing price leaves settlement pending');
  perform pg_temp.assert315((select kostnad_sek is null from zeus_moln_korningar where id=k) and zeus_moln_manad_kostnad()=held,'pending terminal run retains the budget reservation');
  insert into zeus_github_priser_315(runner_label,giltig_fran,giltig_till,ore_per_minut,verifierad_at,kalla)
    values('ubuntu-latest',now()-interval '1 day',now()+interval '1 day',8,now()-interval '2 days','https://example.invalid/verified-test-price');
  perform pg_temp.assert315(pg_temp.denied315(receipt||'{"status":"in_progress"}'),'running workflow cannot settle');
  perform pg_temp.assert315(pg_temp.denied315(receipt-'status'),'missing workflow status cannot settle');
  perform pg_temp.assert315(pg_temp.denied315(jsonb_set(receipt,'{jobs,0,status}','"in_progress"')),'running job cannot settle');
  perform pg_temp.assert315(pg_temp.denied315(receipt||'{"attempt":2}'),'rerun cannot reuse the first-attempt receipt');
  perform pg_temp.assert315(pg_temp.denied315(receipt||'{"repository":"foreign/repo"}'),'foreign repository cannot settle');
  perform pg_temp.assert315(pg_temp.denied315(receipt||'{"total_count":2}'),'partial jobs cannot settle');
  perform pg_temp.assert315(pg_temp.denied315(jsonb_set(receipt,'{jobs}',(receipt->'jobs')||(receipt->'jobs'))||'{"total_count":2}'),'duplicate job cannot charge twice');
  perform pg_temp.assert315(pg_temp.denied315(jsonb_set(receipt,'{jobs,0,completed_at}','null')),'missing job end cannot settle');
  perform pg_temp.assert315(pg_temp.denied315(receipt||'{"workflow":".github/workflows/zeus-project-build.yml"}'),'wrong workflow for the cloud run cannot settle');
  update zeus_github_priser_315 set giltig_till=now()-interval '20 minutes';
  perform pg_temp.assert315(zeus_github_slutavrakna_315(receipt)->>'status'='pris_saknas','expired price does not book');
  update zeus_github_priser_315 set giltig_till=now()+interval '1 day',verifierad_at=now();
  perform pg_temp.assert315((select kostnad_sek is null from zeus_moln_korningar where id=k),'retrospective price verification does not itself release a reservation');
  perform pg_temp.assert315(pg_temp.denied315(receipt||jsonb_build_object('updated_at',now()+interval '6 minutes')),'future completion timestamp cannot book into another month');
  r:=zeus_github_slutavrakna_315(receipt);
  perform pg_temp.assert315(r->>'status'='bokford' and (r->>'kostnad_sek')::numeric=0.40,'entire 241-second job rounds to five priced minutes');
  perform pg_temp.assert315((zeus_github_slutavrakna_315(receipt)->>'duplicate')::boolean,'identical completion replay is idempotent');
  perform pg_temp.assert315(pg_temp.denied315(jsonb_set(receipt,'{jobs,0,completed_at}',to_jsonb(now()-interval '5 minutes'))),'changed final receipt is rejected');
  perform pg_temp.assert315((select count(*)=1 from zeus_github_kvitton_315 where korning_id=k),'exactly one immutable receipt');
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into zeus_moln_korningar(task_id,forsok) values(t,1) returning id into k;
  perform zeus_github_koppla_315(k,31503);
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='startad',startad_at=now() where id=k;
  receipt:=jsonb_set(original,'{run_id}','31503');
  receipt:=jsonb_set(receipt,'{jobs,0,run_id}','31503');
  receipt:=jsonb_set(receipt,'{jobs}',(receipt->'jobs')||jsonb_build_array(jsonb_set(receipt#>'{jobs,0}','{id}','2')))||'{"total_count":2}';
  r:=zeus_github_slutavrakna_315(receipt);
  perform pg_temp.assert315((r->>'kostnad_sek')::numeric=0.80,'each parallel job rounds separately and every job is included');
  perform zeus_moln_klar(k,'misslyckad',1,'runtime_fel');
  perform pg_temp.assert315((select kostnad_sek=0.80 and sekunder=482 and status='misslyckad' from zeus_moln_korningar where id=k),'late runtime outcome cannot overwrite verified full-job accounting');
  update zeus_github_priser_315 set ore_per_minut=6.625;
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into zeus_moln_korningar(task_id,forsok) values(t,2) returning id into k;
  perform zeus_github_koppla_315(k,31504);
  receipt:=jsonb_set(original,'{run_id}','31504');
  receipt:=jsonb_set(receipt,'{jobs,0,run_id}','31504');
  r:=zeus_github_slutavrakna_315(receipt);
  perform pg_temp.assert315((r->>'kostnad_sek')::numeric=0.33
    and (select kostnad_sek=0.33 from zeus_moln_korningar where id=k),'fractional-ore price returns exactly the stored two-decimal SEK amount');
  -- Independent expected amounts: deriving the expectation from this function itself
  -- would let deletion of the pending-reservation branch survive (review S7).
  -- Finish the preceding receipt fixture before creating another control run.
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='startad',startad_at=now() where id=k;
  perform zeus_moln_klar(k,'klar',1,null);
  held:=zeus_moln_manad_kostnad();
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into zeus_moln_korningar(task_id,forsok) values(t,3) returning id into k;
  perform zeus_github_koppla_315(k,31505);
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='startad',startad_at=now(),reservation_sek_315=123.45 where id=k;
  perform zeus_moln_klar(k,'klar',1,null);
  perform pg_temp.assert315((select kostnad_sek is null and reservation_sek_315=123.45 from zeus_moln_korningar where id=k)
    and zeus_moln_manad_kostnad()=held+123.45,'pending terminal reservation is counted in the current month');
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into zeus_moln_korningar(task_id,forsok,begard_at)
    values(t,4,(date_trunc('month',now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm')-interval '2 days') returning id into k;
  perform zeus_github_koppla_315(k,31506);
  perform set_config('zeus.moln_korning_fn','1',true);
  update zeus_moln_korningar set status='startad',startad_at=begard_at,reservation_sek_315=234.56 where id=k;
  update zeus_moln_korningar set status='klar',klar_at=startad_at+interval '1 second' where id=k;
  perform pg_temp.assert315((select kostnad_sek is null and reservation_sek_315=234.56 from zeus_moln_korningar where id=k)
    and zeus_moln_manad_kostnad()=held+358.01,'pending terminal reservation survives a Stockholm month boundary');
  perform pg_temp.assert315(not has_function_privilege('authenticated','zeus_github_slutavrakna_315(jsonb)','EXECUTE')
    and not has_table_privilege('service_role','zeus_github_kvitton_315','INSERT')
    and not has_table_privilege('authenticated','zeus_github_priser_315','SELECT'),'API roles cannot write prices or receipts');
end $$;
do $$
declare t uuid; o uuid; k uuid; ore numeric:=coalesce((zeus_installning('moln.ore_per_minut')#>>'{}')::numeric,0);
begin
  -- Gemini on #843: the INSERT reservation of a build run follows the build order's time limit, not the default.
  insert into agent_tasks(goal,workspace_id) select '[TEXTLÄGE] rollback-only315 order',id from zeus_workspaces where slug='zeus' returning id into t;
  set local session_replication_role=replica; -- synthetic order without plan/project rows, rolled back
  insert into zeus_byggorder(plan_id,project_id,del_nr,titel,mal,klart_nar,sokvagar,budget_sek,godkand_min)
    values(gen_random_uuid(),gen_random_uuid(),1,'prov 315','reservation vid insert','{klart}','{a}',5,120) returning id into o;
  set local session_replication_role=origin;
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into zeus_moln_korningar(task_id,forsok,byggorder_id) values(t,0,o) returning id into k;
  if ore<=0 then raise exception '315 FAIL: moln.ore_per_minut saknas i provet'; end if;
  if zeus_moln_order_timeout_min(o)<=zeus_moln_timeout_min() then raise exception '315 FAIL: provordern har ingen längre tidsgräns'; end if;
  if (select reservation_sek_315 from zeus_moln_korningar where id=k) is distinct from zeus_moln_order_timeout_min(o)*ore/100 then
    raise exception '315 FAIL: build reservation at insert %, expected %',(select reservation_sek_315 from zeus_moln_korningar where id=k),zeus_moln_order_timeout_min(o)*ore/100; end if;
  raise notice '315 PASS: build reservation at INSERT uses the order time limit (% min, not %)',zeus_moln_order_timeout_min(o),zeus_moln_timeout_min();
end $$;
do $$
declare t uuid; k uuid; k2 uuid; k3 uuid; held numeric; cap numeric; n_arende int;
  owner text:='{"role":"authenticated","email":"tobias.carneteg@gmail.com"}';
begin
  -- P2 (review on #843): a run without a GitHub run id ends unreceipted; its per-run cap is booked in its own month.
  insert into agent_tasks(goal,workspace_id) select '[TEXTLÄGE] rollback-only315 okvitterad',id from zeus_workspaces where slug='zeus' returning id into t;
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into zeus_moln_korningar(task_id,forsok) values(t,0) returning id into k;
  cap:=(select reservation_sek_315 from zeus_moln_korningar where id=k);
  n_arende:=(select count(*) from zeus_arende where kalla='moln_okvitterad');
  update zeus_moln_korningar set status='avbruten',klar_at=now(),sekunder=0,kostnad_sek=0,orsak='start_uteblev' where id=k;
  perform pg_temp.assert315((select okvitterad_at_315 is not null and slutavraknad_at_315=okvitterad_at_315
      and kostnad_sek=cap and reservation_sek_315=cap and cap>0 from zeus_moln_korningar where id=k),
    'a finished run without run id is closed unreceipted at its per-run cap');
  perform pg_temp.assert315((select count(*) from zeus_arende where kalla='moln_okvitterad' and ansvarig='agaren'
      and status='oppen' and underlag->>'korning_id'=k::text)=1 and n_arende<=1,
    'the owner gets an incident for an unreceipted run');
  perform pg_temp.assert315(pg_temp.denied315b(k,31590),'an unreceipted run can never be bound afterwards');
  -- Not forever: an unreceipted run from an old month is not in the current month's cost.
  held:=zeus_moln_manad_kostnad();
  insert into zeus_moln_korningar(task_id,forsok,begard_at) values(t,5,now()-interval '400 days') returning id into k2;
  update zeus_moln_korningar set status='avbruten',klar_at=now()-interval '400 days'+interval '20 minutes',sekunder=0,kostnad_sek=0,orsak='start_uteblev' where id=k2;
  perform pg_temp.assert315((select okvitterad_at_315 is not null from zeus_moln_korningar where id=k2)
      and zeus_moln_manad_kostnad()=held,'an unreceipted run is counted only in its own month, not forever');
  -- A run with a bound run id is never closed unreceipted by hand.
  insert into zeus_moln_korningar(task_id,forsok) values(t,6) returning id into k3;
  perform zeus_github_koppla_315(k3,31591);
  perform set_config('zeus.moln_korning_fn','1',true);
  perform pg_temp.assert315(pg_temp.denied_sql315(format(
      'update zeus_moln_korningar set status=%L,klar_at=now(),kostnad_sek=reservation_sek_315,slutavraknad_at_315=now(),okvitterad_at_315=now() where id=%L',
      'avbruten',k3)),'a run with a run id cannot be closed unreceipted');
  update zeus_moln_korningar set status='avbruten',klar_at=now(),orsak='prov315' where id=k3;
  perform pg_temp.assert315((select okvitterad_at_315 is null and slutavraknad_at_315 is null and kostnad_sek is null from zeus_moln_korningar where id=k3),
    'a finished run with a run id keeps waiting for its receipt');
  -- Without a positive minute price the reservation is the per-run cap at 100 öre/min, never the global cap.
  perform set_config('request.jwt.claims',owner,true);
  update zeus_installningar set varde='0' where nyckel='moln.ore_per_minut';
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into zeus_moln_korningar(task_id,forsok) values(t,7) returning id into k;
  perform pg_temp.assert315((select reservation_sek_315=zeus_moln_order_timeout_min(null)*1.00
      and reservation_sek_315<zeus_budget_globalt_tak() from zeus_moln_korningar where id=k),
    'a missing minute price reserves the per-run cap, not the global cap');
end $$;
rollback;
