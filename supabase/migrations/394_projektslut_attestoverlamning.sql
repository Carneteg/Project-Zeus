-- Ett avskilt, läsande granskningsuppdrag i agent_tasks. 143 beslutar om leverans.
do $formaga394$
declare fn constant regprocedure := 'public.zeus_uppdrag_kravd_formaga(text,boolean)'::regprocedure;
begin
  if (select prosrc from pg_proc where oid = fn) is distinct from $kalla$
  select case when p_source is not distinct from 'modellanslutning_aterprov' then 'modellanslutning_aterprov'
    when p_source is not distinct from 'ide_underlag' then 'ide_underlag' when coalesce(p_bygge,false) then 'bygge' end
$kalla$ then
    raise exception '394: oväntad källa för exekverarens förmågegrind';
  end if;
end $formaga394$;
create or replace function public.zeus_uppdrag_kravd_formaga(p_source text,p_bygge boolean)
returns text language sql immutable set search_path=public as $$
  select case when p_source is not distinct from 'modellanslutning_aterprov' then 'modellanslutning_aterprov'
    when p_source = 'projektslut_granskning' then 'projektslut_granskning'
    when p_source is not distinct from 'ide_underlag' then 'ide_underlag' when coalesce(p_bygge,false) then 'bygge' end
$$;

create table public.zeus_projektslut_granskning_394 (
  arende_id uuid not null references public.zeus_arende(id),
  project_id uuid not null references public.board_projects(id),
  bindning text not null,
  prov_digest text not null,
  task_id uuid not null unique references public.agent_tasks(id),
  utfall text check (utfall in ('release_styrkt', 'release_avviker')),
  aterforsok integer not null default 0 check (aterforsok between 0 and 3),
  granskad_at timestamptz,
  granskad_av uuid references public.agent_workers(id),
  primary key (arende_id, bindning, prov_digest),
  check ((utfall is null and granskad_at is null and granskad_av is null) or
         (utfall is not null and granskad_at is not null and granskad_av is not null))
);
alter table public.zeus_projektslut_granskning_394 enable row level security;
revoke all on public.zeus_projektslut_granskning_394 from public, anon, authenticated, service_role;
create policy zeus_projektslut_granskning_394_agare on public.zeus_projektslut_granskning_394
  for select to authenticated using (public.is_admin());
grant select on public.zeus_projektslut_granskning_394 to authenticated;

-- Läs först 390:s pilot, sedan 392:s hållbara resultat och den faktiska 393-raden.
create function public.zeus_projektslut_granskningsgrund_394(p_projekt uuid)
returns jsonb language plpgsql set search_path = pg_catalog, public, pg_temp as $$
declare
  v jsonb := public.zeus_projektslut_bindning_392(p_projekt);
  w public.zeus_projektslut_prov_392;
  k public.zeus_besok_prov_393;
  v_slug text;
begin
  if v is null then return null; end if;
  select m.slug into v_slug from public.zeus_projektbyggen b
    join public.zeus_besok_prov_mal_393 m on m.slug=b.slug
    where b.project_id=p_projekt for key share of m nowait;
  if not found then return null; end if;
  select * into w from public.zeus_projektslut_prov_392
   where arende_id = (v->>'arende_id')::uuid and project_id = p_projekt for share nowait;
  if w.resultat->>'code' is distinct from 'produktprov_klart' or w.bindning is distinct from v->>'digest'
     or w.lease is not null or w.nasta_at is distinct from 'infinity'::timestamptz
     or w.rapporterad_at is null then
    return null;
  end if;
  select * into k from public.zeus_besok_prov_393
    where arende_id = w.arende_id and project_id = p_projekt and lease = w.senaste_lease
      and id::text = w.resultat->>'kvitto_id' and bindning = w.bindning and mottagna = 1
      and mottagen_at between skapad_at and forfaller_at and mottagen_at <= w.rapporterad_at
      and slug = v_slug
      for share nowait;
  if not found then return null; end if;
  return v || jsonb_build_object('rapport',w.resultat,'rapporterad_at',w.rapporterad_at,
    'prov_digest',encode(sha256(convert_to(w.resultat::text,'UTF8')),'hex'));
exception when lock_not_available then
  return null;
end $$;
revoke all on function public.zeus_projektslut_granskningsgrund_394(uuid)
  from public, anon, authenticated, service_role;

-- 229:s mönster: den specialiserade budgettriggen ligger efter 055.
-- Nollbudget och avgränsad exekverare även med den vanliga kostnadsvägen.
create function public.zeus_projektslut_granskning_budget_394()
returns trigger language plpgsql set search_path = pg_catalog, public, pg_temp as $$
begin
  if current_setting('zeus.projektslut_granskning_fn',true) is distinct from '1' then
    raise exception '394: granskningsuppdrag skapas från ett styrkt produktprov';
  end if;
  new.budget_sek := 0;
  return new;
end $$;
revoke all on function public.zeus_projektslut_granskning_budget_394() from public, anon, authenticated, service_role;
create trigger zeus_zz_projektslut_granskning_budget_394 before insert on public.agent_tasks
  for each row when (new.source='projektslut_granskning')
  execute function public.zeus_projektslut_granskning_budget_394();

-- Samma kö som andra uppdrag. Gamla exekverare saknar den uttryckliga förmågan.
create function public.zeus_projektslut_granskning_koa_394(p_projekt uuid)
returns jsonb language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v jsonb;
  ws uuid;
  t uuid;
  aid uuid;
  flag text := coalesce(current_setting('zeus.projektslut_granskning_fn',true),'');
begin
  if public.zeus_request_role() not in ('service_role','') then
    raise exception '394: bara verifieringskedjan förbereder granskningen';
  end if;
  v := public.zeus_projektslut_granskningsgrund_394(p_projekt);
  if v is null then return jsonb_build_object('code','idle'); end if;
  aid := (v->>'arende_id')::uuid;
  select task_id into t from public.zeus_projektslut_granskning_394
    where arende_id=aid and bindning=v->>'digest' and prov_digest=v->>'prov_digest';
  if found then return jsonb_build_object('code','already_queued','task_id',t); end if;
  select id into ws from public.zeus_workspaces where slug='zeus' and status='aktiv';
  if ws is null then return jsonb_build_object('code','workspace_unavailable'); end if;
  perform set_config('zeus.projektslut_granskning_fn','1',true);
  insert into public.agent_tasks (goal,workspace_id,source,kostnadsvag)
    values ('[TEXTLÄGE] Granska det låsta produktprovets releasebevis i ett separat uppdrag.',ws,'projektslut_granskning','vaxel')
    returning id into t;
  perform set_config('zeus.projektslut_granskning_fn',flag,true);
  insert into public.zeus_projektslut_granskning_394(arende_id,project_id,bindning,prov_digest,task_id)
    values (aid,p_projekt,v->>'digest',v->>'prov_digest',t);
  insert into public.agent_events(event_type,task_id,data) values ('projektslut_granskning_koad_394',t,
    jsonb_build_object('arende_id',aid,'project_id',p_projekt,'fall_digest',v->>'digest','prov_digest',v->>'prov_digest'));
  perform public.zeus_arende_uppdatera(aid,'oppen','produktprov_klart',
    'Fristående arbetsuppdrag för releasebeviset: '||t::text||'. Slutlig leveransattest återstår.',null);
  return jsonb_build_object('code','queued','task_id',t);
end $$;
revoke all on function public.zeus_projektslut_granskning_koa_394(uuid) from public, anon, authenticated, service_role;
grant execute on function public.zeus_projektslut_granskning_koa_394(uuid) to service_role;

create function public.zeus_projektslut_granskning_efter_prov_394()
returns trigger language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
begin
  begin
    perform public.zeus_projektslut_granskning_koa_394((new.data->>'project_id')::uuid);
  exception when others then
    -- Själva produktprovet ska gå att återläsa även om den separata kön
    -- för stunden inte går att skriva. Ordinarie verifierare kan hämta upp det.
    insert into public.agent_events(event_type,data) values ('projektslut_granskning_ko_fel_394',
      jsonb_build_object('project_id',new.data->'project_id','sqlstate',sqlstate));
  end;
  return new;
end $$;
revoke all on function public.zeus_projektslut_granskning_efter_prov_394()
  from public, anon, authenticated, service_role;
create trigger zeus_projektslut_granskning_394 after insert on public.agent_events for each row
when (new.event_type = 'projektslut_provat_392' and new.data#>>'{rapport,code}' = 'produktprov_klart')
execute function public.zeus_projektslut_granskning_efter_prov_394();

-- Samma timestamp som från den ordinarie claimen gör att en gammal process
-- inte kan skriva efter omstart, även om samma worker-id tar uppdraget igen.
create function public.zeus_projektslut_granskning_hamta_394(p_task uuid,p_worker uuid,p_claimed_at timestamptz)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  g public.zeus_projektslut_granskning_394;
  v jsonb;
begin
  if public.zeus_request_role() is distinct from 'service_role' then
    raise exception '394: bara exekveraren läser granskningsarbetet';
  end if;
  select * into g from public.zeus_projektslut_granskning_394 where task_id=p_task;
  if not found or p_worker is null or p_claimed_at is null then return jsonb_build_object('code','lost'); end if;
  v := public.zeus_projektslut_granskningsgrund_394(g.project_id);
  perform 1 from public.agent_tasks t join public.agent_workers w on w.id=t.claimed_by
    where t.id=p_task and t.source='projektslut_granskning' and (t.status in ('claimed','running') or (t.status='completed' and g.utfall is not null))
      and t.claimed_at=p_claimed_at and w.id=p_worker and w.enabled and 'projektslut_granskning'=any(w.capabilities)
    for update of t nowait;
  if not found then return jsonb_build_object('code','lost'); end if;
  if v->>'arende_id' is distinct from g.arende_id::text or v->>'digest' is distinct from g.bindning
     or v->>'prov_digest' is distinct from g.prov_digest then
    return jsonb_build_object('code','stale');
  end if;
  select * into g from public.zeus_projektslut_granskning_394 where task_id=p_task;
  if g.utfall is not null then return jsonb_build_object('code','already_reviewed','utfall',g.utfall); end if;
  update public.agent_tasks set status='running',started_at=coalesce(started_at,clock_timestamp())
    where id=p_task and status='claimed';
  return jsonb_build_object('code','ready','project_id',g.project_id,'arende_id',g.arende_id,
    'team_id',v->>'team_id','release',v#>'{rapport,release}','rapporterad_at',v->'rapporterad_at');
exception when lock_not_available then
  return jsonb_build_object('code','busy');
end $$;

create function public.zeus_projektslut_granskning_spara_394(
  p_task uuid,p_worker uuid,p_claimed_at timestamptz,p_observation jsonb)
returns jsonb language plpgsql security definer set search_path = pg_catalog, public, pg_temp as $$
declare
  v jsonb := public.zeus_projektslut_granskning_hamta_394(p_task,p_worker,p_claimed_at);
  r jsonb := v->'release';
  nytt text;
begin
  if v->>'code' <> 'ready' then return v; end if;
  if jsonb_typeof(p_observation) is distinct from 'object'
     or (p_observation-array['alias','team_id','project_id','repo_id','sha','deployment_id','deployment_url']) <> '{}'::jsonb
     or p_observation->>'alias' is distinct from r->>'alias'
     or p_observation->>'team_id' is distinct from r->>'team_id'
     or p_observation->>'project_id' is distinct from r->>'project_id'
     or p_observation->>'repo_id' is distinct from r->>'repo_id'
     or p_observation->>'sha' is distinct from r->>'sha'
     or length(coalesce(p_observation->>'deployment_id','')) not between 5 and 128
     or length(coalesce(p_observation->>'deployment_url','')) not between 10 and 253 then
    return jsonb_build_object('code','invalid_observation');
  end if;
  nytt := case when p_observation->>'deployment_id'=r->>'deployment_id'
                    and p_observation->>'deployment_url'=r->>'deployment_url'
               then 'release_styrkt' else 'release_avviker' end;
  update public.zeus_projektslut_granskning_394 set utfall=nytt,granskad_at=clock_timestamp(),granskad_av=p_worker
    where task_id=p_task and utfall is null;
  insert into public.agent_events(event_type,task_id,worker_id,data) values
    ('projektslut_granskat_394',p_task,p_worker,jsonb_build_object('arende_id',v->'arende_id',
      'project_id',v->'project_id','utfall',nytt,'release',p_observation,'project_requirements_verified',false));
  update public.agent_tasks set status='completed',completed_at=clock_timestamp(),error=null,
    result=case nytt when 'release_styrkt' then 'Releasebeviset styrktes vid separat avläsning. Leveransattesten återstår.'
      else 'Releasebeviset avviker. Granskningen stängde ingen leverans.' end
    where id=p_task and status='running';
  return jsonb_build_object('code','reviewed','utfall',nytt);
end $$;
revoke all on function public.zeus_projektslut_granskning_hamta_394(uuid,uuid,timestamptz),
  public.zeus_projektslut_granskning_spara_394(uuid,uuid,timestamptz,jsonb)
  from public, anon, authenticated, service_role;
grant execute on function public.zeus_projektslut_granskning_hamta_394(uuid,uuid,timestamptz),
  public.zeus_projektslut_granskning_spara_394(uuid,uuid,timestamptz,jsonb) to service_role;

create function public.zeus_projektslut_granskning_vanta_394(
  p_task uuid,p_worker uuid,p_claimed_at timestamptz,p_reason text)
returns jsonb language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  t uuid;
  antal int;
  kor_om boolean;
  flag text := coalesce(current_setting('zeus.uppdrag_fn',true),'');
begin
  if public.zeus_request_role() is distinct from 'service_role' then
    raise exception '394: bara exekveraren pausar aktuellt arbete';
  end if;
  if p_reason is null or p_reason not in ('bindning_inaktuell','bindning_upptagen','release_ej_styrkt',
      'release_tillfalligt_otillganglig','osakert_svar') then
    raise exception '394: okänd orsak för uppföljning';
  end if;
  select a.id into t from public.agent_tasks a join public.agent_workers w on w.id=a.claimed_by
    where a.id=p_task and a.source='projektslut_granskning' and a.status in ('claimed','running')
      and a.claimed_at=p_claimed_at and w.id=p_worker and w.enabled and 'projektslut_granskning'=any(w.capabilities)
    for update of a nowait;
  if not found then return jsonb_build_object('code','lost'); end if;
  update public.zeus_projektslut_granskning_394 set aterforsok=least(aterforsok+1,3)
    where task_id=t and utfall is null returning aterforsok into antal;
  if not found then return jsonb_build_object('code','lost'); end if;
  kor_om := p_reason <> 'release_ej_styrkt' and antal < 3;
  if kor_om then
    perform set_config('zeus.uppdrag_fn','1',true);
    update public.agent_tasks set status='pending',claimed_at=null,claimed_by=null,started_at=null,
      nasta_forsok_at=clock_timestamp()+antal*interval '5 minutes',error='394: '||p_reason
      where id=t;
    perform set_config('zeus.uppdrag_fn',flag,true);
  else
    -- 042 behandlar explicit spärr som terminal även med egen felregex.
    update public.agent_tasks set status='failed',completed_at=clock_timestamp(),error='zeus_spärr: 394 '||p_reason
      where id=t;
  end if;
  insert into public.agent_events(event_type,task_id,worker_id,data) values
    ('projektslut_granskning_hinder_394',t,p_worker,jsonb_build_object('orsak',p_reason,'aterforsok',antal,'kor_om',kor_om));
  return jsonb_build_object('code',case when kor_om then 'waiting' else 'blocked' end);
exception when lock_not_available then
  return jsonb_build_object('code','busy');
end $$;
revoke all on function public.zeus_projektslut_granskning_vanta_394(uuid,uuid,timestamptz,text)
  from public, anon, authenticated, service_role;
grant execute on function public.zeus_projektslut_granskning_vanta_394(uuid,uuid,timestamptz,text) to service_role;

create function public.zeus_selftest_projektslut_granskning_394()
returns table(test text,ok boolean,detalj text) language sql stable set search_path=pg_catalog,public,pg_temp as $$
  select 'Ordinarie uppdragsförmåga', public.zeus_uppdrag_kravd_formaga('projektslut_granskning',false) = 'projektslut_granskning', null::text
  union all select 'Registrerad privat uppdragsbindning',
    not has_table_privilege('service_role','public.zeus_projektslut_granskning_394','insert,update,delete'), null::text
  union all select 'Mottagarskrivning enbart från exekveraren',
    has_function_privilege('service_role','public.zeus_projektslut_granskning_spara_394(uuid,uuid,timestamptz,jsonb)','execute')
    and not has_function_privilege('authenticated','public.zeus_projektslut_granskning_spara_394(uuid,uuid,timestamptz,jsonb)','execute')
    and not has_function_privilege('anon','public.zeus_projektslut_granskning_spara_394(uuid,uuid,timestamptz,jsonb)','execute'), null::text;
$$;
revoke all on function public.zeus_selftest_projektslut_granskning_394() from public, anon, authenticated, service_role;
