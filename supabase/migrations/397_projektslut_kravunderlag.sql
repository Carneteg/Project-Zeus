-- C7: ett läsande uppdrag för frysta krav och kodunderlag efter styrkt 394-release.
do $forutsattning397$
begin
  if to_regclass('public.zeus_projektslut_granskning_394') is null or
     (select prosrc from pg_proc where oid='public.zeus_uppdrag_kravd_formaga(text,boolean)'::regprocedure)
     is distinct from $kalla$
  select case when p_source is not distinct from 'modellanslutning_aterprov' then 'modellanslutning_aterprov'
    when p_source = 'projektslut_granskning' then 'projektslut_granskning'
    when p_source is not distinct from 'ide_underlag' then 'ide_underlag' when coalesce(p_bygge,false) then 'bygge' end
$kalla$ then
    raise exception '397: kräver exakt förmågefunktion från 394';
  end if;
end $forutsattning397$;

create or replace function public.zeus_uppdrag_kravd_formaga(p_source text,p_bygge boolean)
returns text language sql immutable set search_path=public as $$
  select case when p_source is not distinct from 'modellanslutning_aterprov' then 'modellanslutning_aterprov'
    when p_source in ('projektslut_granskning','projektslut_kravunderlag') then p_source
    when p_source is not distinct from 'ide_underlag' then 'ide_underlag' when coalesce(p_bygge,false) then 'bygge' end
$$;

create table public.zeus_projektslut_kravunderlag_397 (
  release_task_id uuid primary key references public.zeus_projektslut_granskning_394(task_id),
  task_id uuid not null unique references public.agent_tasks(id),
  underlag_event_id bigint unique references public.agent_events(id),
  aterforsok integer not null default 0 check (aterforsok between 0 and 3)
);
alter table public.zeus_projektslut_kravunderlag_397 enable row level security;
revoke all on table public.zeus_projektslut_kravunderlag_397 from public, anon, authenticated, service_role;
create policy zeus_projektslut_kravunderlag_397_agare on public.zeus_projektslut_kravunderlag_397
  for select to authenticated using (public.is_admin());
grant select on public.zeus_projektslut_kravunderlag_397 to authenticated;

create function public.zeus_projektslut_kravunderlag_budget_397() returns trigger
language plpgsql set search_path=pg_catalog,public,pg_temp as $$
begin
  if current_setting('zeus.projektslut_kravunderlag_fn',true) is distinct from '1' then
    raise exception '397: kravunderlagsuppdrag kräver styrkt produktionsrelease';
  end if;
  new.budget_sek := 0;
  return new;
end $$;
revoke all on function public.zeus_projektslut_kravunderlag_budget_397() from public, anon, authenticated, service_role;
create trigger zeus_zz_projektslut_kravunderlag_budget_397 before insert on public.agent_tasks
  for each row when (new.source='projektslut_kravunderlag')
  execute function public.zeus_projektslut_kravunderlag_budget_397();

-- 394 tar 390/392/393:s lås i etablerad ordning. Endast aktuell positiv release duger.
create function public.zeus_projektslut_kravunderlag_grund_397(p_projekt uuid) returns jsonb
language plpgsql set search_path=pg_catalog,public,pg_temp as $$
declare
  v jsonb := public.zeus_projektslut_granskningsgrund_394(p_projekt);
  t uuid;
begin
  if v is null then return null; end if;
  select g.task_id into t from public.zeus_projektslut_granskning_394 g
    join public.agent_tasks a on a.id=g.task_id
    where g.project_id=p_projekt and g.arende_id=(v->>'arende_id')::uuid
      and g.bindning=v->>'digest' and g.prov_digest=v->>'prov_digest'
      and g.utfall='release_styrkt' and a.source='projektslut_granskning' and a.status='completed';
  if t is null then return null; end if;
  return v || jsonb_build_object('release_task_id',t);
end $$;
revoke all on function public.zeus_projektslut_kravunderlag_grund_397(uuid) from public, anon, authenticated, service_role;

create function public.zeus_projektslut_kravunderlag_koa_397(p_projekt uuid) returns jsonb
language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  v jsonb := public.zeus_projektslut_kravunderlag_grund_397(p_projekt);
  t uuid;
  ws uuid;
  r uuid;
  flag text := coalesce(current_setting('zeus.projektslut_kravunderlag_fn',true),'');
begin
  if public.zeus_request_role() not in ('service_role','') then
    raise exception '397: bara verifieringskedjan förbereder kravunderlaget';
  end if;
  if v is null then return jsonb_build_object('code','idle'); end if;
  r := (v->>'release_task_id')::uuid;
  select task_id into t from public.zeus_projektslut_kravunderlag_397 where release_task_id=r;
  if found then return jsonb_build_object('code','already_queued','task_id',t); end if;
  select id into ws from public.zeus_workspaces where slug='zeus' and status='aktiv';
  if ws is null then return jsonb_build_object('code','workspace_unavailable'); end if;
  perform set_config('zeus.projektslut_kravunderlag_fn','1',true);
  insert into public.agent_tasks (goal,workspace_id,source,kostnadsvag)
    values ('[TEXTLÄGE] Förbered kod- och kravunderlag för fristående projektgranskning.',ws,'projektslut_kravunderlag','vaxel')
    returning id into t;
  perform set_config('zeus.projektslut_kravunderlag_fn',flag,true);
  insert into public.zeus_projektslut_kravunderlag_397(release_task_id,task_id) values (r,t);
  insert into public.agent_events(event_type,task_id,data) values ('projektslut_kravunderlag_koat_397',t,
    jsonb_build_object('project_id',p_projekt,'arende_id',v->'arende_id','release_task_id',r));
  return jsonb_build_object('code','queued','task_id',t);
end $$;
revoke all on function public.zeus_projektslut_kravunderlag_koa_397(uuid) from public, anon, authenticated, service_role;
grant execute on function public.zeus_projektslut_kravunderlag_koa_397(uuid) to service_role;

create function public.zeus_projektslut_kravunderlag_efter_release_397() returns trigger
language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare p uuid;
begin
  select project_id into p from public.zeus_projektslut_granskning_394 where task_id=new.id and utfall='release_styrkt';
  if found then
    begin
      perform public.zeus_projektslut_kravunderlag_koa_397(p);
    exception when others then
      -- 394:s bevis är beständigt och det normala svepet kan hämta upp arbetet.
      insert into public.agent_events(event_type,task_id,data) values ('projektslut_kravunderlag_ko_fel_397',new.id,
        jsonb_build_object('project_id',p,'sqlstate',sqlstate));
    end;
  end if;
  return new;
end $$;
revoke all on function public.zeus_projektslut_kravunderlag_efter_release_397() from public, anon, authenticated, service_role;
create trigger zeus_projektslut_kravunderlag_397 after update of status on public.agent_tasks for each row
  when (new.source='projektslut_granskning' and new.status='completed' and old.status is distinct from new.status)
  execute function public.zeus_projektslut_kravunderlag_efter_release_397();

-- Inga planerade modellval räknas. Varje låst delkvitto måste ha precis ett
-- godkänt försök i sin faktiska molnkörning och minst ett fullföljt V5-bygganrop.
create function public.zeus_projektslut_byggfamiljer_397(p_projekt uuid,p_underlag jsonb) returns jsonb
language sql stable set search_path=pg_catalog,public,pg_temp as $$
  with delar as (
    select d.del_nr,d.order_id,d.pr_nummer,d.head_sha,d.mergad_sha
    from jsonb_to_recordset(p_underlag->'orderkvitton') as d(
      del_nr integer,order_id uuid,pr_nummer integer,head_sha text,mergad_sha text)
  ), accepterade as (
    select d.*, o.task_id, o.klass, t.workspace_id, f.id as forsok_id, f.skapad_at,
      k.id as korning_id, k.github_run_id, k.startad_at,
      count(*) over (partition by d.order_id) as kandidater
    from delar d
    join public.zeus_byggorder o on o.id=d.order_id and o.project_id=p_projekt
      and o.plan_id=(p_underlag->>'plan_id')::uuid and o.status='godkand'
      and (o.pr_nummer,o.verifierad_sha,o.del_nr)=(d.pr_nummer,d.head_sha,d.del_nr)
    join public.zeus_projekt_leveranskvitton c on c.order_id=o.id and c.project_id=p_projekt
      and c.status='klar' and (c.pr_nummer,c.head_sha,c.mergad_sha)=(d.pr_nummer,d.head_sha,d.mergad_sha)
    join public.agent_tasks t on t.id=o.task_id and t.projekt_id=p_projekt
      and t.source='projekt' and t.projekt_typ='bygg'
    join public.zeus_workspaces w on w.id=t.workspace_id and w.slug='projekt'
    join public.zeus_forsok f on (f.project_id,f.order_id,f.task_id)=(p_projekt,o.id,t.id)
      and (f.pr_nummer,f.head_sha)=(d.pr_nummer,d.head_sha) and f.uppgiftstyp='bygg'
      and f.resultat='godkand' and f.version ~ '^[0-9a-f]{12} zeus_projektbygge_v1$'
    join public.zeus_moln_korningar k on k.byggorder_id=o.id and k.task_id=t.id and k.status='klar'
      and k.github_run_id is not null and f.skapad_at between k.startad_at and k.klar_at
    where exists (
      select 1 from public.agent_events e join public.agent_workers worker on worker.id=e.worker_id
      where e.event_type='byggorder_startad' and e.task_id=t.id and worker.name='zeus-cloud'
        and e.data->>'order'=o.id::text and e.data->>'korning_id'=k.id::text)
  ), loggar as (
    select a.order_id,a.task_id,a.klass,a.github_run_id,l.id,l.provider,l.status,l.trace_id,
      l.idempotency_key,l.kostnad_sek,
      f.workspace_id as betal_arbetsyta,f.forsok as betal_forsok,
      a.workspace_id,
      f.request_key
    from accepterade a join public.zeus_vaxel_log l on l.task_id=a.task_id and l.workspace_id=a.workspace_id
      and l.klass=a.klass and l.exekverare='zeus-cloud' and l.prompt_version='zeus_projektbygge_v1'
      and l.created_at between a.startad_at and a.skapad_at
    left join public.zeus_vaxel_forsok_324 f on f.log_id=l.id
    where a.kandidater=1 and not (
      -- 324 och Växeln bokför överhopp innan transport som noll kronor utan betalsteg.
      l.status='hoppad' and l.kostnad_sek=0 and l.idempotency_key is null and f.log_id is null
      and coalesce(l.tokens_in,0)=0 and coalesce(l.tokens_out,0)=0
      and coalesce(l.cache_las_tokens,0)=0 and coalesce(l.cache_skriv_tokens,0)=0
      and coalesce(l.web_search_requests,0)=0)
  ), anrop as (
    select l.order_id,l.id,public.zeus_modellanslutning_familj(nullif(l.provider,'')) as familj,
      l.status,
      (l.trace_id ~ ('^'||l.task_id::text||':'||l.klass||':[1-9][0-9]*$')
        and l.request_key=l.trace_id||':'||l.github_run_id::text
        and l.betal_arbetsyta=l.workspace_id
        and (l.idempotency_key=l.request_key or l.idempotency_key=
          'v5:'||encode(sha256(convert_to(l.workspace_id::text||':'||l.request_key,'UTF8')),'hex')||':'||l.betal_forsok)) is true as styrkt,
      l.kostnad_sek
    from loggar l
    -- Samma trace kan förekomma i en tidigare körning. Bara välformade främmande run-ID:n utesluts.
    where l.request_key is null
       or l.request_key !~ ('^'||l.task_id::text||':'||l.klass||':[1-9][0-9]*:[1-9][0-9]*$')
       or split_part(l.request_key,':',4)=l.github_run_id::text
  ), verifierade as (
    select a.del_nr,a.order_id,a.head_sha,a.mergad_sha,a.forsok_id,a.korning_id,
      array_agg(distinct l.familj order by l.familj) filter (where l.status='klar') as familjer,
      array_agg(l.id order by l.id) filter (where l.status='klar') as vaxel_id
    from accepterade a join anrop l on l.order_id=a.order_id
    group by a.del_nr,a.order_id,a.head_sha,a.mergad_sha,a.forsok_id,a.korning_id
    having count(*) filter (where l.status='klar')>0
       and bool_and(l.styrkt and l.familj is not null and (l.status='klar' or (l.status='fel' and l.kostnad_sek=0)))
  )
  select case when count(*)>0 and count(*)=(select count(*) from delar) then jsonb_build_object(
    'ordrar',jsonb_agg(to_jsonb(v) order by v.del_nr),
    'familjer',(select to_jsonb(array_agg(distinct f order by f))
      from verifierade v2 cross join lateral unnest(v2.familjer) as f)) end
  from verifierade v;
$$;
revoke all on function public.zeus_projektslut_byggfamiljer_397(uuid,jsonb) from public, anon, authenticated, service_role;

create function public.zeus_projektslut_kravunderlag_hamta_397(p_task uuid,p_worker uuid,p_claimed_at timestamptz) returns jsonb
language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  g public.zeus_projektslut_granskning_394;
  v jsonb;
  s text;
  sparat bigint;
  byggproveniens jsonb;
begin
  if public.zeus_request_role() is distinct from 'service_role' then
    raise exception '397: bara exekveraren läser kravunderlaget';
  end if;
  select r.* into g from public.zeus_projektslut_kravunderlag_397 u
    join public.zeus_projektslut_granskning_394 r on r.task_id=u.release_task_id where u.task_id=p_task;
  if not found or p_worker is null or p_claimed_at is null then return jsonb_build_object('code','lost'); end if;
  v := public.zeus_projektslut_kravunderlag_grund_397(g.project_id);
  select t.status into s from public.agent_tasks t join public.agent_workers w on w.id=t.claimed_by
    where t.id=p_task and t.source='projektslut_kravunderlag' and t.status in ('claimed','running','completed')
      and t.claimed_at=p_claimed_at and w.id=p_worker and w.enabled and 'projektslut_kravunderlag'=any(w.capabilities)
    for update of t nowait;
  if not found then return jsonb_build_object('code','lost'); end if;
  if v->>'release_task_id' is distinct from g.task_id::text then return jsonb_build_object('code','stale'); end if;
  if s='completed' then
    select underlag_event_id into sparat from public.zeus_projektslut_kravunderlag_397 where task_id=p_task;
    if sparat is not null then
      return jsonb_build_object('code','already_prepared','evidence_id',sparat,'project_requirements_verified',false);
    end if;
    return jsonb_build_object('code','lost');
  end if;
  byggproveniens := public.zeus_projektslut_byggfamiljer_397(g.project_id,v->'underlag');
  if byggproveniens is null then return jsonb_build_object('code','byggproveniens_saknas'); end if;
  update public.agent_tasks set status='running',started_at=coalesce(started_at,clock_timestamp())
    where id=p_task and status='claimed';
  return jsonb_build_object('code','ready','project_id',g.project_id,'arende_id',g.arende_id,'release_task_id',g.task_id,
    'binding',g.bindning,'proof_digest',g.prov_digest,'underlag',v->'underlag','release',v#>'{rapport,release}',
    'byggproveniens',byggproveniens,
    'byggproveniens_digest',encode(sha256(convert_to(byggproveniens::text,'UTF8')),'hex'));
exception when lock_not_available then
  return jsonb_build_object('code','busy');
end $$;

create function public.zeus_projektslut_kravunderlag_spara_397(
  p_task uuid,p_worker uuid,p_claimed_at timestamptz,p_release jsonb,p_git jsonb,p_byggproveniens_digest text) returns jsonb
language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  v jsonb := public.zeus_projektslut_kravunderlag_hamta_397(p_task,p_worker,p_claimed_at);
  r jsonb := (v->'release') - array['before_at','after_at'];
  u jsonb := v->'underlag';
  f constant text[] := array['alias','team_id','project_id','repo_id','sha','deployment_id','deployment_url'];
  akt jsonb;
  event_id bigint;
begin
  if v->>'code' <> 'ready' then return v; end if;
  if p_byggproveniens_digest is distinct from v->>'byggproveniens_digest' then
    return jsonb_build_object('code','byggproveniens_andrad');
  end if;
  if p_release is null or (select jsonb_object_agg(k,r->k) from unnest(f) as k) is distinct from p_release then
    return jsonb_build_object('code','invalid_release');
  end if;
  if jsonb_typeof(p_git) is distinct from 'object' or octet_length(p_git::text)>1000000
     or (p_git-array['repo','repo_id','released_sha','base_sha','base_tree_sha','release_tree_sha',
                      'order_merges','order_changes','net_changes','changed_paths','intermediate_only_paths']) <> '{}'::jsonb
     or lower(p_git->>'repo') is distinct from lower(u->>'repo') or p_git->>'repo_id' is distinct from u->>'repo_id'
     or p_git->>'released_sha' is distinct from u->>'slutlig_mergad_sha'
     or coalesce(p_git->>'base_sha','') !~ '^[0-9a-f]{40}$'
     or coalesce(p_git->>'base_tree_sha','') !~ '^[0-9a-f]{40}$'
     or coalesce(p_git->>'release_tree_sha','') !~ '^[0-9a-f]{40}$'
     or jsonb_typeof(p_git->'order_merges') is distinct from 'array'
     or jsonb_typeof(p_git->'order_changes') is distinct from 'array'
     or jsonb_typeof(p_git->'net_changes') is distinct from 'array'
     or jsonb_typeof(p_git->'changed_paths') is distinct from 'array'
     or jsonb_typeof(p_git->'intermediate_only_paths') is distinct from 'array' then
    return jsonb_build_object('code','invalid_git');
  end if;
  select jsonb_agg(jsonb_build_object('order_id',x->'order_id','head',x->'head_sha',
    'parent',x->'last_commit','merge',x->'mergad_sha','pr',x->'pr_nummer') order by x->>'order_id') into akt
    from jsonb_array_elements(u->'orderkvitton') as x;
  if akt is distinct from (select jsonb_agg(x order by x->>'order_id') from jsonb_array_elements(p_git->'order_merges') as x)
     or not exists(select from jsonb_array_elements(akt) as x where x->>'parent'=p_git->>'base_sha')
     or exists(select from jsonb_array_elements(akt) as x where x->>'merge'=p_git->>'base_sha')
     or (select jsonb_agg(jsonb_build_array(x->'order_id',x->'merge') order by x->>'order_id') from jsonb_array_elements(akt) as x)
        is distinct from (select jsonb_agg(jsonb_build_array(x->'order_id',x->'merge_sha') order by x->>'order_id')
                         from jsonb_array_elements(p_git->'order_changes') as x where jsonb_typeof(x->'changes')='array') then
    return jsonb_build_object('code','invalid_git');
  end if;
  insert into public.agent_events(event_type,task_id,worker_id,data) values ('projektslut_kravunderlag_sparat_397',p_task,p_worker,
    (v - array['code','underlag','release']) || jsonb_build_object('release',p_release,'git',p_git,
      'krav',jsonb_build_object('plan_id',u->'plan_id','plan_sha',u->'plan_sha','version',u->'kravversion',
        'hash',u->'kravhash','mandat_kriteriehash',u->'mandat_kriteriehash',
        'mandat_acceptanskriterier',u->'mandat_acceptanskriterier','produktkrav',u->'produktkrav'),
      'project_requirements_verified',false)) returning id into event_id;
  update public.zeus_projektslut_kravunderlag_397 set underlag_event_id=event_id where task_id=p_task;
  update public.agent_tasks set status='completed',completed_at=clock_timestamp(),error=null,
    result='Krav och kodunderlag bundna till observerad release. Fristående sakgranskning återstår.'
    where id=p_task and status='running';
  perform public.zeus_arende_uppdatera((v->>'arende_id')::uuid,'oppen',null,
    'Krav- och kodunderlag sparat (bevis '||event_id::text||'). Fristående sakgranskning och leveransattest återstår.',null);
  return jsonb_build_object('code','prepared','evidence_id',event_id,'project_requirements_verified',false);
end $$;

create function public.zeus_projektslut_kravunderlag_vanta_397(
  p_task uuid,p_worker uuid,p_claimed_at timestamptz,p_reason text) returns jsonb
language plpgsql security definer set search_path=pg_catalog,public,pg_temp as $$
declare
  antal integer;
  kor_om boolean;
  g public.zeus_projektslut_granskning_394;
  v jsonb;
  flag text := coalesce(current_setting('zeus.uppdrag_fn',true),'');
begin
  if public.zeus_request_role() is distinct from 'service_role' then
    raise exception '397: bara exekveraren pausar aktuellt arbete';
  end if;
  if p_reason is null or p_reason not in ('stale','busy','release_unavailable','release_changed','git_unavailable','invalid_git','osakert_svar',
      'byggproveniens_saknas','byggproveniens_andrad') then
    raise exception '397: okänd uppföljningsorsak';
  end if;
  select r.* into g from public.zeus_projektslut_kravunderlag_397 u
    join public.zeus_projektslut_granskning_394 r on r.task_id=u.release_task_id where u.task_id=p_task;
  if not found then return jsonb_build_object('code','lost'); end if;
  v := public.zeus_projektslut_kravunderlag_grund_397(g.project_id);
  perform 1 from public.agent_tasks t join public.agent_workers w on w.id=t.claimed_by
    where t.id=p_task and t.source='projektslut_kravunderlag' and t.status in ('claimed','running')
      and t.claimed_at=p_claimed_at and w.id=p_worker and w.enabled and 'projektslut_kravunderlag'=any(w.capabilities)
    for update of t nowait;
  if not found then return jsonb_build_object('code','lost'); end if;
  update public.zeus_projektslut_kravunderlag_397 set aterforsok=least(aterforsok+1,3)
    where task_id=p_task returning aterforsok into antal;
  if not found then return jsonb_build_object('code','lost'); end if;
  kor_om := p_reason not in ('release_changed','invalid_git') and antal<3;
  if kor_om then
    perform set_config('zeus.uppdrag_fn','1',true);
    update public.agent_tasks set status='pending',claimed_at=null,claimed_by=null,started_at=null,
      nasta_forsok_at=clock_timestamp()+antal*interval '5 minutes',error='397: '||p_reason where id=p_task;
    perform set_config('zeus.uppdrag_fn',flag,true);
  else
    -- Behåll det redan öppna tekniska 390-ärendet. En terminal kvittens i den
    -- vanliga felkön kan annars starta en annan uppgift med modellbudget.
    update public.agent_tasks set status='cancelled',completed_at=clock_timestamp(),error='397: '||p_reason where id=p_task;
    if v->>'release_task_id'=g.task_id::text then
      perform public.zeus_arende_uppdatera(g.arende_id,'oppen',null,
        'Tekniskt hinder vid kravunderlaget ('||p_reason||'). Styrk aktuell release och byggproveniens före granskning.',null);
    end if;
  end if;
  insert into public.agent_events(event_type,task_id,worker_id,data) values ('projektslut_kravunderlag_hinder_397',p_task,p_worker,
    jsonb_build_object('project_id',g.project_id,'arende_id',g.arende_id,
      'orsak',p_reason,'aterforsok',antal,'kor_om',kor_om));
  return jsonb_build_object('code',case when kor_om then 'waiting' else 'blocked' end);
exception when lock_not_available then
  return jsonb_build_object('code','busy');
end $$;
revoke all on function public.zeus_projektslut_kravunderlag_hamta_397(uuid,uuid,timestamptz),
  public.zeus_projektslut_kravunderlag_spara_397(uuid,uuid,timestamptz,jsonb,jsonb,text),
  public.zeus_projektslut_kravunderlag_vanta_397(uuid,uuid,timestamptz,text) from public, anon, authenticated, service_role;
grant execute on function public.zeus_projektslut_kravunderlag_hamta_397(uuid,uuid,timestamptz),
  public.zeus_projektslut_kravunderlag_spara_397(uuid,uuid,timestamptz,jsonb,jsonb,text),
  public.zeus_projektslut_kravunderlag_vanta_397(uuid,uuid,timestamptz,text) to service_role;

create function public.zeus_selftest_projektslut_kravunderlag_397()
returns table(test text,ok boolean,detalj text) language sql stable set search_path=pg_catalog,public,pg_temp as $$
  select 'Specialiserad uppdragsförmåga', public.zeus_uppdrag_kravd_formaga('projektslut_kravunderlag',false) = 'projektslut_kravunderlag', null::text
  union all select 'Privat köbindning', not has_table_privilege('service_role','public.zeus_projektslut_kravunderlag_397','insert,update,delete'), null::text
  union all select 'Bara exekverare får spara', has_function_privilege('service_role',
    'public.zeus_projektslut_kravunderlag_spara_397(uuid,uuid,timestamptz,jsonb,jsonb,text)','execute') and not has_function_privilege('authenticated',
    'public.zeus_projektslut_kravunderlag_spara_397(uuid,uuid,timestamptz,jsonb,jsonb,text)','execute'), null::text
$$;
revoke all on function public.zeus_selftest_projektslut_kravunderlag_397() from public, anon, authenticated, service_role;
