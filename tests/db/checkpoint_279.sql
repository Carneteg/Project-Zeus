-- Behavioral checkpoint/money tests, isolated transaction, actual reservation,
-- settlement, order and task guards. No provider/HTTP calls or production data.
\set ON_ERROR_STOP on
begin;
select set_config('request.jwt.claims','',true);
select set_config('zeus.moln_dispatch_av','1',true);
select set_config('zeus.modellbudget_prov','1',true);
update zeus_installningar set varde='false' where nyckel in ('nodstopp','bygge.molnet','bygge.planera_auto','exekverare.molnet');
update zeus_installningar set varde='true' where nyckel='bygge.modellval_auto';
update zeus_installningar set varde='30' where nyckel in ('boardos.platser_max','boardos.platser_fran_start');
update zeus_installningar set varde='"zeus-projekt-prov"' where nyckel='projekt.github_org';
select zeus_testhjalp_projekt_nycklar();

create temporary table checkpoint279_results(label text primary key);
create function pg_temp.check279(p_ok boolean,p_label text) returns void language plpgsql as $$begin
  if p_ok is not true then raise exception 'checkpoint279: %',p_label;end if;
  insert into pg_temp.checkpoint279_results values(p_label);
  raise notice 'checkpoint279 PASS: %',p_label;
end $$;
create function pg_temp.reject279(p_sql text,p_label text) returns void language plpgsql as $$
declare denied boolean:=false;
begin
  begin execute p_sql;exception when others then
    if position('teknisk modellväntan saknar aktuellt uppdrag' in sqlerrm)=0
      and position('checkpoint gäller inte aktuellt uppdrag och scope' in sqlerrm)=0 then raise;end if;
    denied:=true;end;
  perform pg_temp.check279(denied,p_label);
end $$;

-- Same idea→approval→plan fixture path used by227, one independent project per
-- scenario. Task binding uses the existing private fixture flags, not disabled
-- triggers or modified financial guards.
create function pg_temp.project279(p_name text,p_direct boolean default false) returns jsonb language plpgsql as $$
declare r jsonb;ide uuid;p uuid;o uuid;t uuid;w uuid;plan uuid;
  owner_claims text:='{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
begin
  perform set_config('request.jwt.claims',owner_claims,true);
  r:=zeus_ide_skapa(p_name,jsonb_build_object('problem','Team bygger interna appar långsamt.',
    'malgrupp','Tekniska team','efterfragan',jsonb_build_array(jsonb_build_object('belagg','Isolerat prov','kalla','selftest','url','https://example.invalid/279')),
    'konkurrenter','Retool','intaktsmodell','Abonnemang','kostnad','Låg','risker','Okänd efterfrågan',
    'stoppvillkor','Färre än3 av10 beskriver problemet'),null);
  ide:=(r->>'ide_id')::uuid;
  perform set_config('request.jwt.claims','',true);
  update agent_tasks set status='completed',result='KÖR (hög): rimligt.' where rad_id=(r->>'rad_id')::uuid;
  perform set_config('request.jwt.claims',owner_claims,true);
  r:=zeus_ide_godkann(ide,(select b.sha from zeus_ide_bedomningar b where b.ide_id=ide order by b.version desc limit 1),1000,0,0,array[]::text[],null,0);
  p:=(r->>'project_id')::uuid;
  perform set_config('request.jwt.claims','',true);
  r:=zeus_byggplan_foresla(p,jsonb_build_array(jsonb_build_object('nr',1,'titel','Avgränsad vy',
    'mal','Bygg en avgränsad vy i appen.','klart_nar',jsonb_build_array('Kravet verifierat'),
    'sokvagar',jsonb_build_array('web/a.js'),'beror_pa','[]'::jsonb,'uppskattad_sek',100)),'Isolerat checkpointprov279.');
  plan:=(r->>'plan_id')::uuid;
  perform set_config('request.jwt.claims',owner_claims,true);
  o:=((zeus_byggplan_godkann(plan,r->>'sha256'))->>'forsta_order')::uuid;
  perform set_config('request.jwt.claims','',true);
  update agent_tasks set status='cancelled' where status='pending' and projekt_id=p;
  select id into w from agent_workers where name='checkpoint279-worker';
  if w is null then insert into agent_workers(name) values('checkpoint279-worker') returning id into w;end if;
  perform set_config('zeus.projekt_fn','1',true);
  perform set_config('zeus.direkt_fn','1',true);
  insert into agent_tasks(goal,workspace_id,source,budget_sek,projekt_id,projekt_typ,status,kostnadsvag)
    values('[BYGGORDER '||o||'] Isolerat checkpointprov',(select id from zeus_workspaces where slug='projekt'),
      'projekt',100,p,'bygg','pending',case when p_direct then 'direkt' else 'vaxel' end) returning id into t;
  perform set_config('zeus.projekt_fn','',true);
  perform set_config('zeus.direkt_fn','',true);
  perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set task_id=t,status='byggs',budget_sek=100 where id=o;
  perform set_config('zeus.byggorder_fn','',true);
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='running',claimed_by=w,claimed_at=now(),started_at=now() where id=t;
  perform set_config('zeus.uppdrag_fn','',true);
  return jsonb_build_object('project',p,'order',o,'task',t,'worker',w,'plan',plan);
end $$;

create temporary table checkpoint279_fixture as select pg_temp.project279('Checkpoint279 kostnad') a,
  pg_temp.project279('Checkpoint279 direkt',true) b,pg_temp.project279('Checkpoint279 oberoende') c;
create temporary table checkpoint279_provider_state as select id,aktiv from zeus_providers;

do $cases$
declare f record; a uuid;ta uuid;b uuid;tb uuid;tc uuid;oc uuid;pl uuid;ws uuid;v jsonb;cp jsonb;u jsonb;
  bed jsonb:='{"typ":"kod","svarighet":"lag","min_niva":1,"tokens_in":1000,"tokens_out":100,"minuter":5,"risk_tid":"lag","dela":false,"motivering":"Ett avgränsat isolerat checkpointprov.","delningsforslag":[]}'::jsonb;
  settled uuid;unknown_receipt uuid;gv record;run_id uuid;attempt_before int;cost_before numeric;n1 int;n2 int;i int;lastid bigint;blocked_order uuid;candidate record;terminal_replay_denied boolean:=false;task_state text;active_replay jsonb;
begin
  select * into f from pg_temp.checkpoint279_fixture;
  a:=(f.a->>'order')::uuid;ta:=(f.a->>'task')::uuid;b:=(f.b->>'order')::uuid;tb:=(f.b->>'task')::uuid;
  oc:=(f.c->>'order')::uuid;tc:=(f.c->>'task')::uuid;pl:=(f.a->>'plan')::uuid;
  select workspace_id,forsok into ws,attempt_before from agent_tasks where id=ta;
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set cost_sek=null,tidigare_kostnad_sek=0.25,tokens_in=null,tidigare_tokens_in=123 where id=ta;
  perform set_config('zeus.uppdrag_fn','',true);
  select version,sha256 into gv from zeus_styrkontrakt_aktiv();
  -- A prior settled charge and a later unknown charge, tied to this exact task.
  insert into zeus_vaxel_log(workspace_id,task_id,klass,provider,model,kostnad_sek,exekverare,idempotency_key,styrkontrakt_version,styrkontrakt_sha256)
    values(ws,ta,'koda-liten','anthropic','claude-sonnet-5-5',0.5,'checkpoint279',gen_random_uuid()::text,gv.version,gv.sha256) returning id into settled;
  update zeus_vaxel_log set status='klar',kostnad_sek=0.25,tokens_in=2,tokens_out=2 where id=settled;
  insert into zeus_vaxel_log(workspace_id,task_id,klass,provider,model,kostnad_sek,exekverare,idempotency_key,styrkontrakt_version,styrkontrakt_sha256)
    values(ws,ta,'koda-liten','anthropic','claude-sonnet-5-5',0.5,'checkpoint279',gen_random_uuid()::text,gv.version,gv.sha256) returning id into unknown_receipt;
  update zeus_vaxel_log set status='osaker',fel='isolated_unknown_effect' where id=unknown_receipt;
  update zeus_providers set aktiv=false;
  v:=zeus_byggorder_formaga_vanta_279(a,ta,bed);
  cp:=v->'checkpoint';
  perform pg_temp.check279(v->>'reconcile_required'='true' and exists(select 1 from agent_tasks where id=ta and cost_sek is null
    and tidigare_kostnad_sek=0.25 and tidigare_tokens_in=123),'NULL current cost and prior history survive technical wait');
  perform pg_temp.check279(exists(select 1 from agent_tasks where id=ta and status='pending' and claimed_by is null
    and claimed_at is null and started_at is null and nasta_forsok_at='infinity'::timestamptz and forsok=attempt_before)
    and exists(select 1 from zeus_byggorder where id=a and status='planerad' and bygg_modell is null),
    'unknown effects release task claim without resetting attempts or assigning a model');
  perform pg_temp.check279((select kostnad_sek=0.5 and status='osaker' from zeus_vaxel_log where id=unknown_receipt),
    'technical wait never releases uncertain reservation');
  n1:=(zeus_byggorder_vantan(a)->>'antal')::int;
  perform zeus_byggorder_formaga_vanta_279(a,ta,bed);
  n2:=(zeus_byggorder_vantan(a)->>'antal')::int;
  perform pg_temp.check279(n2>n1,'repeated technical wait advances persistent backoff counter');
  cp:=zeus_byggorder_forbedomning_underlag(ta)->'checkpoint';
  perform pg_temp.check279(cp->>'task_id'=ta::text and cp->>'order_id'=a::text
    and cp->>'order_revision' ~ '^[0-9a-f]{64}$' and cp->'bedomning'=bed,'checkpoint bound to exact task order scope and assessment');
  update zeus_providers p set aktiv=s.aktiv from pg_temp.checkpoint279_provider_state s where p.id=s.id;
  perform zeus_byggorder_omval();
  perform pg_temp.check279((select nasta_forsok_at='infinity'::timestamptz and cost_sek is null from agent_tasks where id=ta),
    'available model cannot wake unresolved payment or external effect');
  perform zeus_vaxel_avstam(unknown_receipt,0.4);
  -- The real runner finally path closes its own slot after checkpointing.
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into zeus_moln_korningar(task_id,forsok) values(ta,attempt_before) returning id into run_id;
  update zeus_moln_korningar set status='startad',github_run_id=279001,startad_at=now() where id=run_id;
  perform set_config('zeus.moln_korning_fn','',true);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform zeus_moln_klar(run_id,'klar',0,'checkpoint_wait');
  perform set_config('request.jwt.claims','',true);
  perform pg_temp.check279(not exists(select 1 from zeus_moln_korningar where task_id=ta and status in ('begard','startad')),
    'existing runner finally releases the completed checkpoint slot');
  perform zeus_byggorder_omval();
  perform pg_temp.check279(exists(select 1 from agent_tasks where id=ta and status='pending' and forsok=attempt_before
    and nasta_forsok_at<'infinity'::timestamptz and cost_sek=0.65 and tidigare_kostnad_sek=0.65)
    and exists(select 1 from zeus_byggorder where id=a and bygg_modell is not null),'finite complete reconciliation wakes existing task with exact cumulative charge');
  perform pg_temp.check279(zeus_byggorder_forbedomning_underlag(ta)->'checkpoint'=cp,
    'reconciliation retains saved checkpoint without a new assessment');
  -- Prove the saved assessment is replayable by the active owner of the
  -- task; then reject non-running states with the exact same order/scope/body.
  begin
    perform set_config('zeus.uppdrag_fn','1',true);
    update agent_tasks set status='running',claimed_by=(f.a->>'worker')::uuid,
      claimed_at=now(),started_at=now(),completed_at=null where id=ta;
    perform set_config('zeus.uppdrag_fn','',true);
    active_replay:=zeus_byggorder_forbedomning_spara(ta,bed||jsonb_build_object('_checkpoint_binding',cp-'bedomning'));
    raise exception using errcode='Z0279',message='rollback active replay fixture';
  exception when sqlstate 'Z0279' then null;
  end;
  perform pg_temp.check279(active_replay->>'bygg'='true','valid active task reuses the saved model assessment');
  foreach task_state in array array['completed','cancelled','pending'] loop
    terminal_replay_denied:=false;
    begin
      perform set_config('zeus.uppdrag_fn','1',true);
      update agent_tasks set status=task_state,claimed_by=null,claimed_at=null,started_at=null,
        completed_at=case when task_state='pending' then null else now() end where id=ta;
      perform set_config('zeus.uppdrag_fn','',true);
      perform set_config('zeus.byggorder_fn','1',true);
      update zeus_byggorder set status='planerad' where id=a;
      perform set_config('zeus.byggorder_fn','',true);
      begin
        perform zeus_byggorder_forbedomning_spara(ta,bed||jsonb_build_object('_checkpoint_binding',cp-'bedomning'));
      exception when others then
        if position('zeus_spärr:' in sqlerrm)=0 then raise;end if;
        terminal_replay_denied:=true;
      end;
      raise exception using errcode='Z0279',message='rollback inactive replay fixture';
    exception when sqlstate 'Z0279' then null;
    end;
    perform pg_temp.check279(terminal_replay_denied,'valid saved checkpoint cannot resume task state '||task_state);
  end loop;
  -- The invalid-binding probes must reach binding validation from an active
  -- claim, rather than passing because an unrelated pending-state guard fired.
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='running',claimed_by=(f.a->>'worker')::uuid,
    claimed_at=now(),started_at=now(),completed_at=null where id=ta;
  perform set_config('zeus.uppdrag_fn','',true);
  -- Both task mismatch and changed scope fail before writing another assessment.
  select max(id) into lastid from zeus_byggorder_forbedomning where order_id=a;
  perform pg_temp.reject279(format('select zeus_byggorder_formaga_vanta_279(%L,%L,%L::jsonb)',a,tb,bed),'wrong task cannot mutate another order checkpoint');
  perform pg_temp.reject279(format('select zeus_byggorder_forbedomning_spara(%L,%L::jsonb)',ta,
    bed||jsonb_build_object('_checkpoint_binding',jsonb_build_object('order_id',a,'task_id',tb,'order_revision',cp->>'order_revision'))),
    'changed task binding rejected');
  perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set mal=mal||' Changed scope.' where id=a;
  perform set_config('zeus.byggorder_fn','',true);
  perform pg_temp.reject279(format('select zeus_byggorder_forbedomning_spara(%L,%L::jsonb)',ta,
    bed||jsonb_build_object('_checkpoint_binding',cp-'bedomning')),'changed order scope rejects stale checkpoint');
  perform pg_temp.check279(lastid=(select max(id) from zeus_byggorder_forbedomning where order_id=a),
    'rejected bindings preserve assessment history');
  -- A later successful assessment consumes the old waiting checkpoint.
  insert into zeus_byggorder_forbedomning(order_id,task_id,typ,svarighet,risk,min_niva,steg,tokens_in,tokens_out,
    minuter,risk_tid,dela,delningsforslag,motivering,kostnad_per_niva,bygg,val)
    values(a,ta,'kod','lag',zeus_byggorder_risk(a),1,1,1000,100,5,'lag',false,'[]','Isolerat senare lyckat bedömningskvitto.','{}',true,'{"bygg":true}');
  perform pg_temp.check279((zeus_byggorder_forbedomning_underlag(ta)->'checkpoint')='null'::jsonb,
    'later successful assessment invalidates old waiting checkpoint');
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='cancelled' where id=ta;
  perform set_config('zeus.uppdrag_fn','',true);
  perform pg_temp.reject279(format('select zeus_byggorder_formaga_vanta_279(%L,%L,%L::jsonb)',a,ta,bed),
    'terminal task cannot be returned to queue by stale helper call');
  -- Direct-cost history must never be replaced with a gateway-only sum.
  v:=zeus_byggorder_formaga_vanta_279(b,tb,bed);
  perform set_config('zeus.direkt_fn','1',true);perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set cost_sek=7.5,tidigare_kostnad_sek=7.5,nasta_forsok_at='infinity'::timestamptz where id=tb;
  perform set_config('zeus.direkt_fn','',true);perform set_config('zeus.uppdrag_fn','',true);
  -- Deliberately mark a legacy direct-cost checkpoint as reconciliation-needed;
  -- the wake path must reject this inconsistent input rather than overwriting it.
  update zeus_byggorder_forbedomning set val=val||'{"reconcile_required":true}'::jsonb where order_id=b and task_id=tb;
  perform zeus_byggorder_omval();
  perform pg_temp.check279((select cost_sek=7.5 and tidigare_kostnad_sek=7.5 and nasta_forsok_at='infinity'::timestamptz from agent_tasks where id=tb),
    'gateway reconciliation never overwrites direct cost history');
  -- More than20 blocked old assignments cannot monopolize the existing scan.
  perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set status='stoppad' where id in (a,b);
  update zeus_installningar set varde='false' where nyckel='bygge.modellval_auto';
  for i in 1..21 loop
    perform set_config('zeus.byggorder_fn','1',true);
    insert into zeus_byggorder(plan_id,project_id,del_nr,forsok,titel,mal,klart_nar,sokvagar,budget_sek,created_at,uppdaterad_at)
      select plan_id,project_id,1,100+i,'Blocked old fixture','Every previously attempted model is exhausted.',klart_nar,
        array['blocked/'||i||'.js'],100,now()-interval'2 days',now()-interval'2 days' from zeus_byggorder where id=a
      returning id into blocked_order;
    insert into zeus_byggorder_modellfel(order_id,klass,leverantor,modell,fel)
      select blocked_order,klass,provider,model,'isolated exhausted candidate' from zeus_routing
      where klass in ('koda-liten','koda-stor');
  end loop;
  update zeus_installningar set varde='true' where nyckel='bygge.modellval_auto';
  perform set_config('zeus.byggorder_fn','1',true);
  update zeus_byggorder set status='planerad',klass='koda-liten',bygg_leverantor=null,bygg_modell=null,
    created_at=now()-interval'1 day',uppdaterad_at=now()-interval'1 day' where id=oc;
  perform set_config('zeus.byggorder_fn','',true);
  perform set_config('zeus.uppdrag_fn','1',true);
  update agent_tasks set status='pending',claimed_by=null,claimed_at=null,started_at=null where id=tc;
  perform set_config('zeus.uppdrag_fn','',true);
  perform zeus_byggorder_omval();
  perform pg_temp.check279((select bygg_modell is null from zeus_byggorder where id=oc),
    'first bounded scan respects the20 candidate batch');
  perform zeus_byggorder_omval();
  perform pg_temp.check279((select bygg_modell is not null from zeus_byggorder where id=oc),
    'old blocked scan rotates to later independent eligible order beyond20');
end $cases$;
select count(*) as checkpoint279_cases from checkpoint279_results;
rollback;
select count(*) as checkpoint279_persisted_synthetic_receipts from zeus_vaxel_log where exekverare in ('checkpoint279','selftest279');
