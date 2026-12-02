\set ON_ERROR_STOP on
select current_database() ~ '^zeus_selftest_k4393_[0-9]+$'
  and current_setting('zeus.k4_test_fixture',true) = 'local-only'
  and to_regclass('supabase_migrations.schema_migrations') is null as isolerad \gset
\if :isolerad
\else
  \echo '397 kräver 393:s isolerade lokala provkopia.'
  \quit 1
\endif
select set_config('zeus.prov397.project',:'projekt',false) as s \gset

begin;
set local statement_timeout='20s';
set local zeus.moln_dispatch_av='1';
do $ko$
declare
  p uuid := current_setting('zeus.prov397.project')::uuid;
  t uuid;
  w uuid;
  fel uuid;
  claim timestamptz;
  r jsonb;
begin
  select u.task_id into strict t from public.zeus_projektslut_kravunderlag_397 u
    join public.zeus_projektslut_granskning_394 g on g.task_id=u.release_task_id
    where g.project_id=p and g.utfall='release_styrkt';
  if not exists(select from public.agent_tasks where id=t and status='pending' and source='projektslut_kravunderlag'
    and budget_sek=0 and projekt_id is null) then
    raise exception '397: saknar ett dedikerat läsuppdrag från faktisk 394-kvittens';
  end if;
  insert into public.agent_workers(name,enabled,capabilities,last_seen_at)
    values ('selftest-397-kodunderlag',true,array['projektslut_kravunderlag'],now()-interval '10 minutes') returning id into w;
  insert into public.agent_workers(name,enabled,capabilities,last_seen_at)
    values ('selftest-397-release',true,array['projektslut_granskning'],now()-interval '10 minutes') returning id into fel;
  execute 'set local role service_role';
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  perform public.zeus_exekverare_las_slapp((select id from public.agent_workers where name='selftest-394-laser'));
  r:=public.zeus_projektslut_kravunderlag_koa_397(p);
  if (r->>'code',r->>'task_id') is distinct from ('already_queued',t::text) then
    raise exception '397: omspel hittade inte samma uppgift';
  end if;
  begin
    if exists(select from public.claim_specific_task_ws(fel,array['zeus'],t)) then
      raise exception '397: en ren releasegranskare fick en uppgift utanför sin förmåga';
    end if;
    raise sqlstate 'P0397';
  exception when sqlstate 'P0397' then null;
  end;
  select claimed_at into strict claim from public.claim_specific_task_ws(w,array['zeus'],t);
  if public.zeus_projektslut_kravunderlag_hamta_397(t,fel,claim)->>'code' is distinct from 'lost'
     or public.zeus_projektslut_kravunderlag_hamta_397(t,w,claim)->>'code' is distinct from 'byggproveniens_saknas'
     or public.zeus_projektslut_kravunderlag_vanta_397(t,w,claim,'byggproveniens_saknas')->>'code' is distinct from 'waiting' then
    raise exception '397: ordinarie kö/claim eller beständigt omtag saknas';
  end if;
  perform set_config('zeus.prov397.task',t::text,false);
  perform set_config('zeus.prov397.worker',w::text,false);
  perform set_config('zeus.prov397.claim',claim::text,false);
end $ko$;
commit;

-- Kastbara historiska leverantörssignaler. Inga modell- eller molnanrop görs.
-- 376-, 392-, 393-, 394- och 397-kön ovan använder fortfarande verkliga RPC:er.
create function pg_temp.pl397_logg(p_task uuid,p_run bigint,p_ordinal integer,p_provider text)
returns void language plpgsql as $$
declare
  l uuid;
  trace text := p_task::text||':koda-liten:'||p_ordinal;
  m text := (select model from public.zeus_model_prices where provider=p_provider and aktiv order by model limit 1);
begin
  insert into public.zeus_vaxel_log(workspace_id,task_id,klass,provider,model,kostnad_sek,exekverare,
    prompt_version,trace_id,idempotency_key)
    select workspace_id,id,'koda-liten',p_provider,m,0.01,'zeus-cloud','zeus_projektbygge_v1',trace,trace||':'||p_run
      from public.agent_tasks where id=p_task returning id into l;
  update public.zeus_vaxel_log set status='klar',kostnad_sek=0.01 where id=l;
end $$;

begin;
set local statement_timeout='20s';
set local zeus.moln_dispatch_av='1';
do $byggproveniens$
declare
  p uuid := current_setting('zeus.prov397.project')::uuid;
  o public.zeus_byggorder;
  t uuid;
  k uuid;
  w uuid;
  run_id constant bigint := 39720001;
begin
  select * into strict o from public.zeus_byggorder where project_id=p and status='godkand';
  insert into public.agent_workers(name,enabled) values ('zeus-cloud',false) on conflict(name) do nothing;
  select id into strict w from public.agent_workers where name='zeus-cloud';
  perform set_config('zeus.projekt_fn','1',true);
  insert into public.agent_tasks(goal,workspace_id,source,projekt_id,projekt_typ,status)
    select '[PROJEKT] Lokal fixtur för tidigare V5-arbete.',id,'projekt',p,'bygg','completed'
    from public.zeus_workspaces where slug='projekt' returning id into t;
  perform set_config('zeus.projekt_fn','',true);
  perform set_config('zeus.byggorder_fn','1',true);
  update public.zeus_byggorder set task_id=t,klass='koda-liten' where id=o.id;
  perform set_config('zeus.byggorder_fn','',true);
  perform set_config('zeus.moln_korning_fn','1',true);
  insert into public.zeus_moln_korningar(task_id,byggorder_id,forsok,begard_at)
    values(t,o.id,0,now()-interval '2 minutes') returning id into k;
  update public.zeus_moln_korningar set status='startad',github_run_id=run_id,startad_at=now()-interval '1 minute' where id=k;
  insert into public.agent_events(task_id,worker_id,event_type,data) values(t,w,'byggorder_startad',
    jsonb_build_object('order',o.id,'korning_id',k));
  perform pg_temp.pl397_logg(t,run_id,1,'anthropic');
  perform pg_temp.pl397_logg(t,run_id,2,'gemini_aistudio');
  perform pg_temp.pl397_logg(t,run_id,3,'gemini_vertex_eu');
  -- Samma trace som det första anropet men från fel GitHub-körning.
  perform pg_temp.pl397_logg(t,run_id-1,1,'openai');
  -- Uppgivet modellval är ingen modellkörning och ska inte bestämma utfallet.
  perform public.zeus_forsok_logga(t,jsonb_build_object('resultat','godkand','leverantor','openai',
    'modell','codex','pr_nummer',o.pr_nummer,'head_sha',o.verifierad_sha,'version','abcdef123456 zeus_projektbygge_v1'));
  update public.zeus_moln_korningar set status='klar',klar_at=now() where id=k;
  perform set_config('zeus.moln_korning_fn','',true);
end $byggproveniens$;
do $spara$
declare
  p uuid := current_setting('zeus.prov397.project')::uuid;
  t uuid := current_setting('zeus.prov397.task')::uuid;
  w uuid := current_setting('zeus.prov397.worker')::uuid;
  gammal timestamptz := current_setting('zeus.prov397.claim')::timestamptz;
  claim timestamptz;
  v jsonb;
  u jsonb;
  git jsonb;
  release jsonb;
  sparat jsonb;
  replay jsonb;
  digest text;
  tidigare_byggare uuid;
  fore jsonb := (select to_jsonb(b) from public.zeus_projektbyggen b where b.project_id=p);
begin
  execute 'set local role service_role';
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  if exists(select from public.claim_specific_task_ws(w,array['zeus'],t)) then
    raise exception '397: kön hoppade över omtagstiden';
  end if;
  execute 'reset role';
  -- Flytta enbart den kastbara fixturens klocka, ordinarie claim används nedanför.
  perform set_config('zeus.uppdrag_fn','1',true);
  update public.agent_tasks set nasta_forsok_at=clock_timestamp()-interval '1 second' where id=t;
  perform set_config('zeus.uppdrag_fn','',true);
  execute 'set local role service_role';
  select claimed_at into strict claim from public.claim_specific_task_ws(w,array['zeus'],t);
  if claim=gammal or public.zeus_projektslut_kravunderlag_hamta_397(t,w,gammal)->>'code' is distinct from 'lost' then
    raise exception '397: den nya claimen stängde inte ute den tidigare processen';
  end if;
  v := public.zeus_projektslut_kravunderlag_hamta_397(t,w,claim);
  u:=v->'underlag';
  digest:=v->>'byggproveniens_digest';
  if v->>'code' is distinct from 'ready' or u->>'projekt_id' is distinct from p::text
     or u->'kravversion' is distinct from '0'::jsonb or jsonb_array_length(u->'mandat_acceptanskriterier') is distinct from 5
     or v#>'{release,sha}' is distinct from u->'slutlig_mergad_sha'
     or v#>'{byggproveniens,familjer}' is distinct from '["anthropic","google"]'::jsonb
     or jsonb_array_length(v#>'{byggproveniens,ordrar,0,vaxel_id}') is distinct from 3
     or coalesce(digest,'') !~ '^[0-9a-f]{64}$' then
    raise exception '397: riktig claim gav inte låsta krav och endast de faktiska familjerna i rätt körning';
  end if;
  release:=(v->'release')-array['before_at','after_at'];
  -- Kastbar Git/API-signal. Git-trädet och transporten testas separat i Python.
  select jsonb_build_object('repo',u->'repo','repo_id',u->>'repo_id','released_sha',u->'slutlig_mergad_sha',
    'base_sha',(select first_order->'last_commit' from jsonb_array_elements(u->'orderkvitton') as first_order
      where not exists(select from jsonb_array_elements(u->'orderkvitton') as other_order
        where other_order->'mergad_sha'=first_order->'last_commit')),
    'base_tree_sha',repeat('a',40),'release_tree_sha',repeat('b',40),
    'net_changes','[]'::jsonb,'changed_paths','[]'::jsonb,'intermediate_only_paths','[]'::jsonb,
    'order_merges',jsonb_agg(jsonb_build_object('order_id',x->'order_id','head',x->'head_sha','parent',x->'last_commit',
        'merge',x->'mergad_sha','pr',x->'pr_nummer')),
    'order_changes',jsonb_agg(jsonb_build_object('order_id',x->'order_id','merge_sha',x->'mergad_sha','changes','[]'::jsonb)))
    into git from jsonb_array_elements(u->'orderkvitton') as x;
  if public.zeus_projektslut_kravunderlag_spara_397(t,w,gammal,release,git,digest)->>'code' is distinct from 'lost'
     or public.zeus_projektslut_kravunderlag_spara_397(t,w,claim,release||'{"deployment_id":"dpl_other"}',git,digest)->>'code' is distinct from 'invalid_release'
     or public.zeus_projektslut_kravunderlag_spara_397(t,w,claim,release,git||'{"order_merges":[]}',digest)->>'code' is distinct from 'invalid_git'
     or public.zeus_projektslut_kravunderlag_spara_397(t,w,claim,release,git||'{"repo_id":"999"}',digest)->>'code' is distinct from 'invalid_git'
     or public.zeus_projektslut_kravunderlag_spara_397(t,w,claim,release,git,repeat('c',64))->>'code' is distinct from 'byggproveniens_andrad' then
    raise exception '397: fel claim, alias, orderkedja eller repo nekades inte';
  end if;
  execute 'reset role';
  select task_id into strict tidigare_byggare from public.zeus_byggorder
    where id=(u#>>'{orderkvitton,0,order_id}')::uuid;
  -- En fullständig första del får aldrig dölja en okänd del eller ett annat projekt.
  if public.zeus_projektslut_byggfamiljer_397(p,jsonb_set(u,'{orderkvitton}',u->'orderkvitton' ||
      jsonb_build_array((u#>'{orderkvitton,0}')||jsonb_build_object('order_id',gen_random_uuid(),'del_nr',2)))) is not null
     or public.zeus_projektslut_byggfamiljer_397(gen_random_uuid(),u) is not null then
    raise exception '397: en del utan styrkt byggfamilj eller fel projekt blev fullständigt';
  end if;
  begin
    perform set_config('request.jwt.claims','',true);
    perform pg_temp.pl397_logg(tidigare_byggare,39720001,4,'openai');
    execute 'set local role service_role';
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    if public.zeus_projektslut_kravunderlag_spara_397(t,w,claim,release,git,digest)->>'code'
      is distinct from 'byggproveniens_andrad' then
      raise exception '397: en tillkommen riktig loggrad gick att spara under fredad gammal familjemängd';
    end if;
    raise sqlstate 'P0397';
  exception when sqlstate 'P0397' then null;
  end;
  begin
    perform set_config('request.jwt.claims','',true);
    perform pg_temp.pl397_logg(tidigare_byggare,0,4,'openai');
    execute 'set local role service_role';
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    if public.zeus_projektslut_kravunderlag_spara_397(t,w,claim,release,git,digest)->>'code'
      is distinct from 'byggproveniens_saknas' then
      raise exception '397: en potentiellt delaktig loggrad utan säker run-bindning försvann ur kontrollen';
    end if;
    raise sqlstate 'P0397';
  exception when sqlstate 'P0397' then null;
  end;
  begin
    delete from public.zeus_besok_prov_mal_393 where slug='elpriskollen';
    execute 'set local role service_role';
    if public.zeus_projektslut_kravunderlag_spara_397(t,w,claim,release,git,digest)->>'code' is distinct from 'stale' then
      raise exception '397: avregistrerad release fick spara underlaget';
    end if;
    raise sqlstate 'P0397';
  exception when sqlstate 'P0397' then null;
  end;
  begin
    update public.zeus_projektslut_kravunderlag_397 set aterforsok=2 where task_id=t;
    execute 'set local role service_role';
    if public.zeus_projektslut_kravunderlag_vanta_397(t,w,claim,'git_unavailable')->>'code' is distinct from 'blocked' then
      raise exception '397: tredje funktionsfelet avslutades inte';
    end if;
    execute 'reset role';
    if not exists(select from public.agent_tasks where id=t and status='cancelled' and not i_felko)
        or exists(select from public.agent_events where task_id=t and event_type='task_to_felko')
        or not exists(select from public.zeus_arende where id=(v->>'arende_id')::uuid and status='oppen'
                      and nasta_atgard like 'Tekniskt hinder vid kravunderlaget (git_unavailable)%') then
      raise exception '397: terminalt läsfel gav generiskt felspår eller saknar fortsatt tekniskt ansvar';
    end if;
    raise sqlstate 'P0397';
  exception when sqlstate 'P0397' then null;
  end;
  execute 'set local role service_role';
  sparat:=public.zeus_projektslut_kravunderlag_spara_397(t,w,claim,release,git,digest);
  replay:=public.zeus_projektslut_kravunderlag_spara_397(t,w,claim,release,git,digest);
  if sparat->>'code' is distinct from 'prepared' or sparat->'project_requirements_verified' is distinct from 'false'::jsonb
     or sparat->'evidence_id' is null or replay is distinct from sparat||'{"code":"already_prepared"}' then
    raise exception '397: sparande/omspel gav %',sparat;
  end if;
  execute 'reset role';
  select data into strict sparat from public.agent_events where task_id=t and event_type='projektslut_kravunderlag_sparat_397';
  if sparat->'git' is distinct from git or sparat->'release' is distinct from release
     or sparat#>'{krav,mandat_acceptanskriterier}' is distinct from u->'mandat_acceptanskriterier'
     or sparat->'byggproveniens' is distinct from v->'byggproveniens'
     or sparat->>'byggproveniens_digest' is distinct from digest
     or sparat#>'{krav,plan_sha}' is distinct from u->'plan_sha' or sparat->'project_requirements_verified' is distinct from 'false'::jsonb
     or exists(select from public.zeus_granskningar where task_id=t)
     or (select to_jsonb(b) from public.zeus_projektbyggen b where b.project_id=p) is distinct from fore
     or not exists(select from public.zeus_arende where id=(v->>'arende_id')::uuid and status='oppen' and utfall='produktprov_klart') then
    raise exception '397: underlaget tappade kraven eller påverkade projektets attest';
  end if;
  raise notice '397: faktisk kö och omtag prövade. Aktiv run gav familjerna anthropic/google, fel run/projekt/del och ändrat eller obundet byggbevis nekades. 143 orörd.';
end $spara$;
commit;
