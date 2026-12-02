\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest_k4393_[0-9]+$'
  and current_setting('zeus.k4_test_fixture',true) = 'local-only'
  and to_regclass('supabase_migrations.schema_migrations') is null as isolerad \gset
\if :isolerad
\else
  \echo '394 kräver 393:s isolerade lokala provkopia.'
  \quit 1
\endif
select set_config('zeus.prov394_projekt',:'projekt',false) as satt \gset

begin;
set local statement_timeout='20s';
set local zeus.moln_dispatch_av='1';
do $forsta$
declare
  p uuid := current_setting('zeus.prov394_projekt')::uuid;
  t uuid;
  w uuid;
  fel uuid;
  svar jsonb;
  forsta timestamptz;
begin
  select task_id into strict t from public.zeus_projektslut_granskning_394 where project_id=p;
  if not exists (select 1 from public.agent_tasks where id=t and status='pending' and
       source='projektslut_granskning' and budget_sek=0 and projekt_id is null) then
    raise exception '394: lyckat faktiskt 393-prov gav inte ett betal- och skrivfritt uppdrag i ordinarie kö';
  end if;
  insert into public.agent_workers(name,enabled,capabilities,last_seen_at)
    values ('selftest-394-laser',true,array['projektslut_granskning'],now()-interval '10 minutes')
    returning id into w;
  insert into public.agent_workers(name,enabled,capabilities,last_seen_at)
    values ('selftest-394-saknar-formaga',true,array['board'],now()-interval '10 minutes')
    returning id into fel;
  execute 'set local role service_role';
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  svar:=public.zeus_projektslut_granskning_koa_394(p);
  if (svar->>'code',svar->>'task_id') is distinct from ('already_queued',t::text) then
    raise exception '394: återspel återfann inte samma arbete';
  end if;
  begin
    if exists (select 1 from public.claim_specific_task_ws(fel,array['zeus'],t)) then
      raise exception '394: gammal worker utan förmåga fick granskningsarbetet';
    end if;
    raise sqlstate 'P0394';
  exception when sqlstate 'P0394' then null;
  end;
  select claimed_at into strict forsta from public.claim_specific_task_ws(w,array['zeus'],t);
  if public.zeus_projektslut_granskning_hamta_394(t,fel,forsta)->>'code' is distinct from 'lost'
     or public.zeus_projektslut_granskning_hamta_394(t,w,forsta)->>'code' is distinct from 'ready' then
    raise exception '394: vanligt anspråk band inte aktuell mottagare';
  end if;
  if public.zeus_projektslut_granskning_vanta_394(t,w,forsta,'release_tillfalligt_otillganglig')->>'code'
       is distinct from 'waiting' then
    raise exception '394: tillfälligt läshinder gick inte tillbaka till ordinarie kö';
  end if;
  execute 'reset role';
  if not exists (select 1 from public.agent_tasks where id=t and status='pending'
    and nasta_forsok_at > clock_timestamp()) then
    raise exception '394: vanliga uppdragsvakten bevarade inte nästa omtagstid';
  end if;
  perform set_config('zeus.prov394_task',t::text,false);
  perform set_config('zeus.prov394_worker',w::text,false);
  perform set_config('zeus.prov394_forsta',forsta::text,false);
end $forsta$;
commit;

begin;
set local statement_timeout='20s';
set local zeus.moln_dispatch_av='1';
do $andra$
declare
  p uuid := current_setting('zeus.prov394_projekt')::uuid;
  t uuid := current_setting('zeus.prov394_task')::uuid;
  w uuid := current_setting('zeus.prov394_worker')::uuid;
  forsta timestamptz := current_setting('zeus.prov394_forsta')::timestamptz;
  andra timestamptz;
  a uuid;
  svar jsonb;
  observation jsonb;
  bygg_fore jsonb := (select to_jsonb(b) from public.zeus_projektbyggen b where b.project_id=p);
begin
  execute 'set local role service_role';
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  if exists (select 1 from public.claim_specific_task_ws(w,array['zeus'],t)) then
    raise exception '394: ordinarie kö lämnade ut arbetet före omtagstiden';
  end if;
  execute 'reset role';
  -- Isolerad tidsfixtur. Ordinarie 042-vakt skyddar det riktiga tidsfältet.
  perform set_config('zeus.uppdrag_fn','1',true);
  update public.agent_tasks set nasta_forsok_at=clock_timestamp()-interval '1 second' where id=t and status='pending';
  perform set_config('zeus.uppdrag_fn','',true);
  execute 'set local role service_role';
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  select claimed_at into strict andra from public.claim_specific_task_ws(w,array['zeus'],t);
  if andra = forsta or public.zeus_projektslut_granskning_hamta_394(t,w,forsta)->>'code' is distinct from 'lost' then
    raise exception '394: omtagets nya ordinarie claim stängde inte ute gammal workerprocess';
  end if;
  svar := public.zeus_projektslut_granskning_hamta_394(t,w,andra);
  if svar->>'code' is distinct from 'ready' then
    raise exception '394: giltig förnyad claim fick inget granskningsunderlag';
  end if;
  a := (svar->>'arende_id')::uuid;
  observation := (svar->'release') - array['before_at','after_at'];
  if public.zeus_projektslut_granskning_spara_394(t,w,andra,observation||jsonb_build_object('repo_id','123'))->>'code'
     is distinct from 'invalid_observation' then
    raise exception '394: observation från fel repo godtogs';
  end if;
  execute 'reset role';
  begin
    -- Databasägaren ändrar endast den kastbara fixturen. Återställ också JWT
    -- från de tidigare RPC-proven, eftersom RESET ROLE inte ändrar den.
    perform set_config('request.jwt.claims','',true);
    update public.zeus_installningar set varde='true' where nyckel='nodstopp';
    execute 'set local role service_role';
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    if public.zeus_projektslut_granskning_spara_394(t,w,andra,observation)->>'code' is distinct from 'stale' then
      raise exception '394: stoppet lät en redan tagen claim fortsätta';
    end if;
    raise sqlstate 'P0394';
  exception when sqlstate 'P0394' then null;
  end;
  begin
    delete from public.zeus_besok_prov_mal_393 where slug='elpriskollen';
    execute 'set local role service_role';
    if public.zeus_projektslut_granskning_spara_394(t,w,andra,observation)->>'code' is distinct from 'stale' then
      raise exception '394: en avregistrerad produkt kunde få nytt verifieringskvitto';
    end if;
    raise sqlstate 'P0394';
  exception when sqlstate 'P0394' then null;
  end;
  execute 'set local role service_role';
  begin
    svar := public.zeus_projektslut_granskning_spara_394(t,w,andra,
      observation||jsonb_build_object('deployment_id','dpl_WrongDeploymentFixture'));
    if (svar->>'code',svar->>'utfall') is distinct from ('reviewed','release_avviker') then
      raise exception '394: en annan driftsättning kunde ge en positiv releasegranskning';
    end if;
    raise sqlstate 'P0394';
  exception when sqlstate 'P0394' then null;
  end;
  execute 'reset role';
  begin
    update public.zeus_projektslut_granskning_394 set aterforsok=2 where task_id=t;
    execute 'set local role service_role';
    if public.zeus_projektslut_granskning_vanta_394(t,w,andra,'release_tillfalligt_otillganglig')->>'code'
       is distinct from 'blocked' then
      raise exception '394: omtagstaket skapade ännu ett arbete';
    end if;
    execute 'reset role';
    if not exists (select 1 from public.agent_tasks where id=t and status='failed' and i_felko) then
      raise exception '394: omtagstaket stannade inte i den ordinarie felkön';
    end if;
    raise sqlstate 'P0394';
  exception when sqlstate 'P0394' then null;
  end;
  execute 'set local role service_role';
  svar := public.zeus_projektslut_granskning_spara_394(t,w,andra,observation);
  if (svar->>'code',svar->>'utfall') is distinct from ('reviewed','release_styrkt')
     or public.zeus_projektslut_granskning_spara_394(t,w,andra,observation)->>'code' is distinct from 'already_reviewed' then
    raise exception '394: verklig claim tog inte emot exakt en färsk releasegranskning';
  end if;
  execute 'reset role';
  if not exists (select 1 from public.agent_tasks where id=t and status='completed')
     or not exists (select 1 from public.zeus_arende where id=a and status='oppen' and utfall='produktprov_klart')
     or (select to_jsonb(b) from public.zeus_projektbyggen b where b.project_id=p) is distinct from bygg_fore
     or exists (select 1 from public.zeus_granskningar where task_id=t) then
    raise exception '394: arbetskvittot avslutade projekt/ärende eller skapade en 143-attest';
  end if;
  raise notice '394: 393 skapade ett riktigt köuppdrag. Ordinarie kö, fel worker, omtag, stopp, annan release och idempotent mottagning prövade. Ingen leveransattest.';
end $andra$;
\if :{?test397_samtidigt}
-- Endast 397:s rollbackprov håller det riktigt köade arbetet ocommittat.
select pg_sleep(5) as samtidighet \gset
\endif
commit;
