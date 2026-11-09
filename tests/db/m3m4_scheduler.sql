-- M4-A: endast isolerad testdatabas; riktiga kö-/bygggrindar, ingen extern dispatch.
\set ON_ERROR_STOP on
begin;
select set_config('zeus.moln_dispatch_av','1',true);
-- Only project-fixture construction needs five council records, no models.
create temporary table m4_saved_settings as select nyckel,varde from zeus_installningar where nyckel='rad.per_dygn';
update zeus_installningar set varde='20' where nyckel='rad.per_dygn';
create function pg_temp.m4_fixture() returns uuid language plpgsql set search_path=public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  old_claims text := current_setting('request.jwt.claims', true);
  v_moln uuid;
  v_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
  r jsonb;
  ide uuid;
  p uuid;
  o uuid;
  v_task uuid;
  v_k uuid;
  v_k2 uuid;
  k zeus_moln_korningar;
  st jsonb;
  msg text;
  bl text; bm text; gl text; gm text;
  delar jsonb := jsonb_build_array(
    jsonb_build_object('nr', 1, 'titel', 'Skelett', 'mal', 'Minsta sida med CI och förhandsvisning.',
                       'klart_nar', jsonb_build_array('CI grön'), 'sokvagar', jsonb_build_array('index.html'), 'uppskattad_sek', 5));
begin
    perform zeus_testhjalp_projekt_nycklar();  -- 190
    -- Utgångsläge som i 172: bara zeus-cloud påslagen, molnet på, inget riktigt anrop till GitHub.
    perform set_config('zeus.moln_dispatch_av', '1', true);
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where enabled;
    select id into v_moln from agent_workers where name = 'zeus-cloud';
    if v_moln is null then
      insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud'])
      returning id into v_moln;
    else
      update agent_workers set enabled = true where id = v_moln;
    end if;
    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.via_vaxel';
    update zeus_installningar set varde = 'false' where nyckel in ('nodstopp', 'bygge.molnet', 'exekverare.molnet');
    update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
    update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
    update zeus_installningar set varde = '"zeus-projekt-prov"' where nyckel = 'projekt.github_org';
    -- 190: bara modeller som växeln kan anropa; granskaren från en annan leverantör.
    select kand ->> 'leverantor', kand ->> 'modell' into bl, bm
      from jsonb_array_elements(zeus_modell_forslag('koda-liten') -> 'kandidater') kand limit 1;
    select kand ->> 'leverantor', kand ->> 'modell' into gl, gm
      from jsonb_array_elements(zeus_granskare_kandidater()) kand where kand ->> 'leverantor' <> bl limit 1;

    -- Ett privat projekt med godkänd plan, modellval och ett eget repo som provisioneringen har gjort klart.
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_skapa('M4-A isolerat ' || gen_random_uuid()::text, jsonb_build_object(
      'problem', 'Team bygger interna appar långsamt.', 'malgrupp', 'Tekniska team',
      'efterfragan', jsonb_build_array(jsonb_build_object('belagg', 'Selftest', 'kalla', 'selftest', 'url', 'https://example.com/188')),
      'konkurrenter', 'Retool', 'intaktsmodell', 'Abonnemang', 'kostnad', 'Låg', 'risker', 'Okänd efterfrågan',
      'stoppvillkor', 'Färre än 3 av 10 beskriver problemet'), null);
    ide := (r ->> 'ide_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'completed', result = 'KÖR (hög): rimligt.' where rad_id = (r ->> 'rad_id')::uuid;
    perform set_config('request.jwt.claims', owner_claims, true);
    r := zeus_ide_godkann(ide, (select x.sha from zeus_ide_bedomningar x where x.ide_id = ide order by x.version desc limit 1),
                          100, 0, 0, array[]::text[], null, 0);
    p := (r ->> 'project_id')::uuid;
    perform set_config('request.jwt.claims', '', true);
    r := zeus_byggplan_foresla(p, delar, 'Selftest 188: en del.');
    perform set_config('request.jwt.claims', owner_claims, true);
    o := ((zeus_byggplan_godkann((r ->> 'plan_id')::uuid, r ->> 'sha256')) ->> 'forsta_order')::uuid;
    perform set_config('request.jwt.claims', '', true);
    perform zeus_byggorder_valj_modell(o, 'koda-liten', bl, bm, gl, gm, 'Selftest 188: modellval.');
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id = p;
    update zeus_projekt_infra set status = 'klar', lease = null, lease_until = null where project_id = p;
    -- Inga andra väntande uppdrag i zeus eller öppna körningar stör provet.
    perform set_config('zeus.moln_korning_fn', '1', true);
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov188'
     where status = 'startad';
    update zeus_moln_korningar set status = 'avbruten', klar_at = now(), sekunder = 0, kostnad_sek = 0, orsak = 'prov188'
     where status = 'begard';
    perform set_config('zeus.moln_korning_fn', '', true);
    update agent_tasks set status = 'cancelled' where status = 'pending' and projekt_id is null;

    update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';

    update zeus_installningar set varde='true' where nyckel='bygge.molnet';
    return o;
end $$;
create temporary table m4_orders(n int primary key, id uuid not null);
insert into m4_orders select n, pg_temp.m4_fixture() from generate_series(1,5) n;
update zeus_installningar s set varde=x.varde from m4_saved_settings x where x.nyckel=s.nyckel;
-- Fixture-only flags must not mask the real global budget in the target cases.
select set_config('zeus.smatak_prov','',true);
select set_config('zeus.modellbudget_prov','',true);
update zeus_installningar set varde='5000' where nyckel='budget.manadstak_totalt_sek';
update zeus_installningar set varde='4' where nyckel='bygge.max_parallel_globalt';
update zeus_installningar set varde='2' where nyckel='bygge.max_parallel_per_project';
-- Suppress only the insert's automatic scheduling; the cases call the real scheduler.
select set_config('zeus.moln_bygge_uppdrag','1',true);
insert into agent_tasks(goal,workspace_id,created_at)
values('[TEXTLÄGE] M4-A väntande kontrolluppgift',
       (select id from zeus_workspaces where slug='zeus'),'2000-01-01');
select set_config('zeus.moln_bygge_uppdrag','',true);

create function pg_temp.m4_check(p_ok boolean, p_label text) returns void language plpgsql as $$
begin
  if p_ok is distinct from true then raise exception 'M4-A FAILED: %',p_label;end if;
  raise notice 'M4-A OK: %',p_label;
end $$;

-- Optional committed setup is only used in a disposable local clone for real
-- multi-session tests. Normal invocation rolls every fixture and change back.
\if :{?M4_SETUP_ONLY}
select jsonb_build_object('orders',(select jsonb_agg(id order by n) from m4_orders),
 'control',(select id from agent_tasks where goal='[TEXTLÄGE] M4-A väntande kontrolluppgift'));
commit;
\else
do $cases$
declare a uuid; b uuid; c uuid; k uuid; t uuid; old_total numeric; reason text;
begin
  -- Core regression: a live build leaves a control task queued; three further
  -- independent projects can fill four slots through the ORIGINAL build gate.
  begin
    a:=zeus_moln_begar_bygge_intern();
    perform pg_temp.m4_check(a is not null,'first independent build');
    perform pg_temp.m4_check(zeus_moln_nasta_uppdrag() is not null
      and zeus_moln_hinder()='korning_pagar','control head is blocked');
    b:=zeus_moln_begar_intern();
    perform pg_temp.m4_check(b is not null and b<>a,'blocked control does not starve second build');
    c:=zeus_moln_begar_intern();
    perform pg_temp.m4_check(c is not null and c<>b,'third independent build');
    k:=zeus_moln_begar_intern();
    perform pg_temp.m4_check(k is not null,'fourth slot is usable');
    perform pg_temp.m4_check(zeus_moln_begar_intern() is null,'global capacity remains four');
    perform pg_temp.m4_check((select count(*)=4 and count(distinct task_id)=4
      and count(distinct byggorder_id)=4 from zeus_moln_korningar
      where status in('begard','startad')),'separate orders/tasks, no control run or duplicate');
    raise exception 'M4_ROLLBACK';
  exception when raise_exception then if sqlerrm<>'M4_ROLLBACK' then raise;end if;end;

  -- Normal control priority and its exclusive execution remain unchanged.
  begin
    a:=zeus_moln_begar_intern();
    perform pg_temp.m4_check((select byggorder_id is null from zeus_moln_korningar where id=a),
      'unblocked control keeps priority');
    perform pg_temp.m4_check(zeus_moln_begar_intern() is null,'active control excludes all builds');
    perform pg_temp.m4_check((select count(*)=1 from zeus_moln_korningar
      where status in('begard','startad')),'only one control run');
    raise exception 'M4_ROLLBACK';
  exception when raise_exception then if sqlerrm<>'M4_ROLLBACK' then raise;end if;end;

  -- Every hard stop is tested with the original head-of-line situation.
  foreach reason in array array['nodstopp','exekverare.molnet','exekverare.via_vaxel','bygge.molnet'] loop
    begin
      a:=zeus_moln_begar_bygge_intern();
      update zeus_installningar set varde=case when reason='nodstopp' then 'true'::jsonb else 'false'::jsonb end
       where nyckel=reason;
      perform pg_temp.m4_check(zeus_moln_begar_intern() is null,'hard stop: '||reason);
      perform pg_temp.m4_check((select count(*)=1 from zeus_moln_korningar
        where status in('begard','startad')),'no extra effect: '||reason);
      raise exception 'M4_ROLLBACK';
    exception when raise_exception then if sqlerrm<>'M4_ROLLBACK' then raise;end if;end;
  end loop;

  begin
    a:=zeus_moln_begar_bygge_intern();
    update agent_workers set enabled=false where name='zeus-cloud';
    perform pg_temp.m4_check(zeus_moln_begar_intern() is null,'disabled worker blocks fallback');
    raise exception 'M4_ROLLBACK';
  exception when raise_exception then if sqlerrm<>'M4_ROLLBACK' then raise;end if;end;

  -- Keep the real global budget implementation and its actual 5000 limit.
  -- Raising booked runner costs is a fixture, not a bypass of the budget gate.
  begin
    a:=zeus_moln_begar_bygge_intern();
    old_total:=zeus_budget_global_total();
    perform set_config('zeus.moln_korning_fn','1',true);
    update zeus_moln_korningar set status='startad',startad_at=now(),github_run_id=278001 where id=a;
    update zeus_moln_korningar set status='klar',klar_at=now(),sekunder=1,
      kostnad_sek=5000,orsak=null where id=a;
    perform set_config('zeus.moln_korning_fn','',true);
    perform pg_temp.m4_check(zeus_moln_begar_intern() is null,'global budget stops control and build');
    raise exception 'M4_ROLLBACK';
  exception when raise_exception then if sqlerrm<>'M4_ROLLBACK' then raise;end if;end;

  -- Exercise the unchanged atomic per-project guard with synthetic sibling
  -- orders. These rows are test fixtures, not a delivered project plan.
  begin
    select id into a from m4_orders where n=1;
    perform set_config('zeus.byggorder_fn','1',true);
    insert into zeus_byggorder select (jsonb_populate_record(null::zeus_byggorder,
      to_jsonb(o)||jsonb_build_object('id',gen_random_uuid(),'del_nr',2,'sokvagar',array['part2/']))).* 
      from zeus_byggorder o where o.id=a returning id into b;
    perform set_config('zeus.byggorder_fn','1',true);
    insert into zeus_byggorder select (jsonb_populate_record(null::zeus_byggorder,
      to_jsonb(o)||jsonb_build_object('id',gen_random_uuid(),'del_nr',3,'sokvagar',array['part3/']))).* 
      from zeus_byggorder o where o.id=a returning id into c;
    perform set_config('zeus.byggorder_fn','',true);
    foreach k in array array[a,b] loop
      t:=zeus_byggorder_uppdrag(k);
      perform set_config('zeus.moln_korning_fn','1',true);
      insert into zeus_moln_korningar(task_id,forsok,byggorder_id)
        values(t,(select forsok from agent_tasks where id=t),k);
      perform set_config('zeus.moln_korning_fn','',true);
    end loop;
    reason:=null;
    begin
      t:=zeus_byggorder_uppdrag(c);
      perform set_config('zeus.moln_korning_fn','1',true);
      insert into zeus_moln_korningar(task_id,forsok,byggorder_id)
        values(t,(select forsok from agent_tasks where id=t),c);
    exception when others then reason:=sqlerrm;end;
    perform set_config('zeus.moln_korning_fn','',true);
    perform pg_temp.m4_check(reason like '%högst 2 samtidiga byggkörningar per projekt%',
      'atomic per-project capacity remains two');
    perform pg_temp.m4_check(zeus_moln_begar_intern() is not null,
      'another project continues when project slots are full');
    raise exception 'M4_ROLLBACK';
  exception when raise_exception then if sqlerrm<>'M4_ROLLBACK' then raise;end if;end;

  foreach reason in array array['anon','authenticated','service_role'] loop
    perform pg_temp.m4_check(not has_function_privilege(reason,'zeus_moln_begar_intern()','execute'),
      'scheduler stays private: '||reason);
  end loop;
  perform pg_temp.m4_check(not zeus_byggsokvagar_krock(array['a/'],array['b/'])
    and zeus_byggsokvagar_krock(array['a/'],array['a/x.py']),'existing path conflict guard');
end $cases$;
rollback;
\endif
