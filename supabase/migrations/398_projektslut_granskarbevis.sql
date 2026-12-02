-- En egen projektuppgift läser först exakt 397-underlag. Växelns senare anrop
-- återläses med 324:s nyckel för den claim som fick underlaget.
do $$ begin
  if to_regclass('public.zeus_projektslut_kravunderlag_397') is null then
    raise exception '398 kräver installerat granskningsunderlag från 397';
  end if;
end $$;
create table public.zeus_projektslut_granskarbindning_398 (
  task_id uuid primary key references public.agent_tasks(id),
  underlag_event_id bigint not null references public.agent_events(id),
  underlag_digest text not null,
  binding_id bigint not null unique references public.agent_events(id)
);
alter table public.zeus_projektslut_granskarbindning_398 enable row level security;
revoke all on public.zeus_projektslut_granskarbindning_398 from public, anon, authenticated, service_role;

create function public.zeus_projektslut_granskarbevis_398(
  p_task uuid,p_worker uuid,p_claimed_at timestamptz,p_underlag bigint,
  p_granskning uuid default null,p_anrop uuid default null
) returns jsonb language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  t public.agent_tasks;
  g public.zeus_granskningar;
  l public.zeus_vaxel_log;
  b public.zeus_projektslut_granskarbindning_398;
  e jsonb;
  aktuellt jsonb;
  bygg jsonb;
  digest text;
  nyckel text;
  familj text;
  krav jsonb;
  svar jsonb;
  nekad constant jsonb := '{"code":"review_unconfirmed","project_requirements_verified":false}';
begin
  if public.zeus_request_role() is distinct from 'service_role' then
    raise exception '398: bara exekveraren får läsa granskarbevis';
  end if;
  select a.* into t from public.agent_tasks a
    join public.agent_workers w on w.id=a.claimed_by and w.enabled
    join public.zeus_exekverare_las lease on lease.worker_id=w.id and lease.giltig_till>clock_timestamp()
    join public.zeus_workspaces ws on ws.id=a.workspace_id and ws.slug='projekt' and ws.status='aktiv'
    where a.id=p_task and w.id=p_worker and a.claimed_at=p_claimed_at and a.status in ('claimed','running')
      and a.source='projekt' and a.projekt_id is not null and a.projekt_typ in ('komponent','bygg')
      and not exists (select from public.zeus_byggorder o where o.task_id=a.id)
    for update of a nowait for share of w,lease nowait;
  if not found then return '{"code":"lost","project_requirements_verified":false}'; end if;
  if to_regprocedure('public.zeus_projektslut_kravunderlag_grund_397(uuid)') is null then
    return '{"code":"dependency_unavailable","project_requirements_verified":false}';
  end if;
  aktuellt := public.zeus_projektslut_kravunderlag_grund_397(t.projekt_id);
  select h.data into e from public.zeus_projektslut_kravunderlag_397 u
    join public.agent_events h on h.id=u.underlag_event_id and h.task_id=u.task_id
    join public.agent_tasks forberedd on forberedd.id=u.task_id and forberedd.status='completed'
    join public.zeus_projektslut_granskning_394 r on r.task_id=u.release_task_id
    join public.agent_events o on o.task_id=r.task_id and o.event_type='projektslut_granskat_394'
      and o.data->>'utfall'='release_styrkt' and o.data->>'project_id'=t.projekt_id::text
      and o.data->>'arende_id'=r.arende_id::text and o.data->'release'=h.data->'release'
    where h.id=p_underlag and h.event_type='projektslut_kravunderlag_sparat_397'
      and r.project_id=t.projekt_id and h.data->>'project_id'=r.project_id::text
      and r.task_id::text=aktuellt->>'release_task_id' and h.data->>'release_task_id'=r.task_id::text
      and h.data->>'arende_id'=r.arende_id::text and h.data->>'binding'=r.bindning
      and h.data->>'proof_digest'=r.prov_digest;
  if not found or e->'project_requirements_verified' is distinct from 'false'::jsonb
     or (e#>>'{krav,version}',e#>>'{krav,hash}') is distinct from (t.kravversion::text,t.kravhash)
     or e#>>'{git,released_sha}' is distinct from aktuellt#>>'{underlag,slutlig_mergad_sha}'
     or e#>>'{release,sha}' is distinct from e#>>'{git,released_sha}'
     or e#>>'{git,repo_id}' is distinct from aktuellt#>>'{underlag,repo_id}'
     or e->'release' is distinct from ((aktuellt#>'{rapport,release}') - array['before_at','after_at'])
     or e->'krav' is distinct from jsonb_build_object(
       'plan_id',aktuellt#>'{underlag,plan_id}','plan_sha',aktuellt#>'{underlag,plan_sha}',
       'version',aktuellt#>'{underlag,kravversion}','hash',aktuellt#>'{underlag,kravhash}',
       'mandat_kriteriehash',aktuellt#>'{underlag,mandat_kriteriehash}',
       'mandat_acceptanskriterier',aktuellt#>'{underlag,mandat_acceptanskriterier}',
       'produktkrav',aktuellt#>'{underlag,produktkrav}') then
    return '{"code":"stale","project_requirements_verified":false}';
  end if;
  krav := (e#>'{krav,mandat_acceptanskriterier}')||coalesce(e#>'{krav,produktkrav,bestallda}','[]')
         ||coalesce(e#>'{krav,produktkrav,acceptans}','[]');
  -- 143 kan lagra högst 30 kriterier i ett omdöme.
  if jsonb_array_length(krav)=0 or (select count(distinct k) from jsonb_array_elements_text(krav) k)>30 then
    return '{"code":"criteria_out_of_range","project_requirements_verified":false}';
  end if;
  bygg := public.zeus_projektslut_byggfamiljer_397(t.projekt_id,aktuellt->'underlag');
  if bygg is null or bygg is distinct from e->'byggproveniens'
     or e->>'byggproveniens_digest' is distinct from encode(sha256(convert_to(bygg::text,'UTF8')),'hex') then
    return '{"code":"stale","project_requirements_verified":false}';
  end if;
  digest := encode(sha256(convert_to(e::text,'UTF8')),'hex');
  select * into b from public.zeus_projektslut_granskarbindning_398 where task_id=t.id;
  if not found then
    if p_granskning is not null or p_anrop is not null
       or exists (select from public.zeus_granskningar where task_id=t.id) then return nekad; end if;
    insert into public.agent_events(task_id,worker_id,event_type,data) values
      (t.id,p_worker,'projektslut_granskarbindning_398',jsonb_build_object('underlag_event_id',p_underlag,
       'underlag_digest',digest,'project_id',t.projekt_id,'release_sha',e#>>'{release,sha}'))
      returning id into b.binding_id;
    insert into public.zeus_projektslut_granskarbindning_398 values (t.id,p_underlag,digest,b.binding_id);
  elsif (b.underlag_event_id,b.underlag_digest) is distinct from (p_underlag,digest) then
    return '{"code":"stale","project_requirements_verified":false}';
  end if;
  nyckel := 'c7-398:'||encode(sha256(convert_to(jsonb_build_array(b.binding_id,digest,t.id,
    p_worker,extract(epoch from p_claimed_at))::text,'UTF8')),'hex');
  svar := jsonb_build_object('binding_id',b.binding_id,'evidence_id',p_underlag,
                             'project_requirements_verified',false);
  if p_granskning is null and p_anrop is null then
    select * into g from public.zeus_granskningar where task_id=t.id and kravversion=t.kravversion;
    if found then
      -- Återfinn ID:n efter tappat transportsvar, utan en ny modellbegäran.
      select case when count(*)=1 then min(v.id::text)::uuid end into l.id
        from public.zeus_vaxel_log v join public.zeus_vaxel_forsok_324 f on f.log_id=v.id
        where v.task_id=t.id and v.klass='granska' and v.status='klar' and f.workspace_id=t.workspace_id
          and f.request_key=nyckel and (v.provider,v.model)=(g.granskare_leverantor,g.granskare_modell);
      return svar||jsonb_strip_nulls(jsonb_build_object('code','review_exists','granskning_id',g.id,'anrop_id',l.id));
    end if;
    return svar||jsonb_build_object('code','ready','request_key',nyckel,'underlag',e);
  end if;
  select * into g from public.zeus_granskningar where id=p_granskning and task_id=t.id and typ='projekt'
    and commit_sha=e#>>'{release,sha}' and godkand and oberoende and utlatande='godkann'
    and kravversion=t.kravversion and kravhash is not distinct from t.kravhash and blockerande='[]';
  if not found then return nekad; end if;
  select v.* into l from public.zeus_vaxel_log v join public.zeus_vaxel_forsok_324 f on f.log_id=v.id
    where v.id=p_anrop and v.task_id=t.id and v.workspace_id=t.workspace_id and v.status='klar'
      and v.klass='granska' and v.prompt_version='zeus_projektslut_sakgranskning_v1'
      and (v.provider,v.model)=(g.granskare_leverantor,g.granskare_modell)
      and f.workspace_id=v.workspace_id and f.request_key=nyckel and v.created_at<=g.created_at
      and v.idempotency_key in (nyckel,'v5:'||encode(sha256(convert_to(v.workspace_id::text||':'||nyckel,'UTF8')),'hex')||':'||f.forsok);
  if not found then return nekad; end if;
  -- 143 lagrar modell och leverantör men inget logg-id. Vid flera möjliga
  -- anrop går det inte att bevisa vilket som lämnade det sparade omdömet.
  if exists(select from public.zeus_vaxel_log x where x.task_id=t.id and x.klass='granska'
      and x.id<>l.id and x.created_at>=l.created_at and (x.provider,x.model)=(l.provider,l.model)) then return nekad; end if;
  familj := public.zeus_modellanslutning_familj(nullif(l.provider,''));
  if familj is null or (bygg->'familjer') ? familj then return nekad; end if;
  if exists (select from jsonb_array_elements(g.kriterier) k where k->'uppfyllt' is distinct from 'true'::jsonb
       or nullif(btrim(k->>'belagg'),'') is null or not (krav ? (k->>'kriterium')))
     or exists (select from jsonb_array_elements_text(krav) k where
       (select count(*) from jsonb_array_elements(g.kriterier) x where x->>'kriterium'=k)=0)
     or exists (select from jsonb_array_elements(g.kriterier) x group by x->>'kriterium' having count(*)>1)
     or exists (select from jsonb_array_elements(coalesce(e#>'{krav,produktkrav,tillagg}','[]')) a
                where not (coalesce(g.verifierade_tillagg,'{}') @> array[(a->>'tillagg_id')::bigint])) then return nekad; end if;
  return svar||jsonb_build_object('code','review_observed','granskning_id',g.id,'anrop_id',l.id,
    'granskarfamilj',familj,'project_id',t.projekt_id,'release_sha',g.commit_sha);
exception when lock_not_available then return '{"code":"busy","project_requirements_verified":false}';
end $$;
revoke all on function public.zeus_projektslut_granskarbevis_398(uuid,uuid,timestamptz,bigint,uuid,uuid)
  from public, anon, authenticated, service_role;
grant execute on function public.zeus_projektslut_granskarbevis_398(uuid,uuid,timestamptz,bigint,uuid,uuid) to service_role;

create function public.zeus_selftest_projektslut_granskarbevis_398()
returns table(test text,ok boolean,detalj text) language sql set search_path=pg_catalog,public,pg_temp as $$
  select 'Endast exekveraren får anropa 398',
    has_function_privilege('service_role','public.zeus_projektslut_granskarbevis_398(uuid,uuid,timestamptz,bigint,uuid,uuid)','execute')
    and not has_function_privilege('authenticated','public.zeus_projektslut_granskarbevis_398(uuid,uuid,timestamptz,bigint,uuid,uuid)','execute')
    and not has_function_privilege('anon','public.zeus_projektslut_granskarbevis_398(uuid,uuid,timestamptz,bigint,uuid,uuid)','execute'),null::text
  union all select 'Bindningen skrivs endast av RPC',
    not has_table_privilege('service_role','public.zeus_projektslut_granskarbindning_398','insert')
    and not has_table_privilege('authenticated','public.zeus_projektslut_granskarbindning_398','select')
    and (select relrowsecurity from pg_class where oid='public.zeus_projektslut_granskarbindning_398'::regclass),null::text;
$$;
revoke all on function public.zeus_selftest_projektslut_granskarbevis_398() from public,anon,authenticated,service_role;
