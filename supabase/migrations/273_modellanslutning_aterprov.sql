-- 273: beständiga anslutningskort och begränsade återprov. Ingen installation/aktivering innebär friskförklaring.
-- Modellanrop går genom befintlig Växel och dess budget-, mandat-, workspace- och idempotensgrindar.
create table zeus_modellanslutningar (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references zeus_workspaces(id),
  provider text not null, model text not null, access_path text not null default 'vaxel',
  secret_id uuid, secret_group uuid, secret_set_at timestamptz,
  klass text not null, capability text not null default 'text' check(capability in ('text','tools')),
  status text not null default 'unavailable' check(status in ('unavailable','ready_to_probe','probing','available','paused','reconcile')),
  reason text not null check(reason in ('credits','quota','temporary','unknown')),
  provider_reason text, provider_reset_at timestamptz, owner_reason text,
  owner_reset_at timestamptz, owner_balance numeric check(owner_balance >= 0), assumption text,
  detected_at timestamptz not null default now(), last_success_at timestamptz,
  next_probe_at timestamptz, signal_at timestamptz, manual_probe boolean not null default false,
  temporary_attempts integer not null default 0 check(temporary_attempts >= 0),
  last_anrop_id uuid references zeus_vaxel_log(id), active_fallback jsonb,
  affected_tasks uuid[] not null default '{}', blocked_step text,
  version bigint not null default 1, updated_at timestamptz not null default now(),
  unique(workspace_id,provider,model,access_path)
);
create table zeus_modellanslutning_prov (
  id uuid primary key default gen_random_uuid(),
  connection_id uuid not null references zeus_modellanslutningar(id),
  status text not null check(status in ('claimed','transport','success','failed','unsent','reconcile')),
  automatic boolean not null, claimed_at timestamptz not null default now(),
  lease_until timestamptz not null default now() + interval '5 minutes', finished_at timestamptz,
  anrop_id uuid unique references zeus_vaxel_log(id), capability_ok boolean,
  -- A manual edit while a probe is running invalidates recovery, not the historical receipt.
  connection_version bigint not null, reason text
);
create unique index zeus_modellanslutning_one_probe on zeus_modellanslutning_prov(connection_id)
  where status in ('claimed','transport','reconcile');
create table zeus_modellanslutning_begaran (
  request_id uuid primary key, connection_id uuid not null references zeus_modellanslutningar(id),
  args jsonb not null, result jsonb not null, created_at timestamptz not null default now()
);
alter table zeus_modellanslutningar enable row level security;
alter table zeus_modellanslutning_prov enable row level security;
alter table zeus_modellanslutning_begaran enable row level security;
revoke all on zeus_modellanslutningar,zeus_modellanslutning_prov,zeus_modellanslutning_begaran from public,anon,authenticated,service_role;

-- Deterministic scheduling. Stored attempt numbers are never reset by a scheduler tick.
create or replace function zeus_modellanslutning_nasta(p_reason text,p_provider_reset timestamptz,p_owner_reset timestamptz,
  p_attempts integer,p_now timestamptz,p_last_probe timestamptz default null)
returns timestamptz language sql immutable set search_path=public as $$
  select case
    when p_reason='credits' then null
    when p_provider_reset is not null and (p_last_probe is null or p_provider_reset + interval '1 minute'>p_last_probe)
      then greatest(p_now,p_provider_reset + interval '1 minute')
    when p_owner_reset is not null and (p_last_probe is null or p_owner_reset>p_last_probe) then greatest(p_now,p_owner_reset)
    when p_reason='temporary' and p_attempts < 3 then p_now + case p_attempts when 0 then interval '5 minutes'
      when 1 then interval '15 minutes' else interval '60 minutes' end
    when p_reason='quota' then greatest(p_now,p_last_probe + interval '1 hour') +
      case when p_last_probe is null then interval '1 hour' else interval '0' end
    else null end
$$;

create or replace function zeus_modellanslutning_service()
returns void language plpgsql set search_path=public as $$
begin
  if zeus_request_role() is distinct from 'service_role' then raise exception 'zeus_spärr: endast molnets anslutningskontroll'; end if;
end $$;

create or replace function zeus_modellanslutning_nyckel_gallande(p_id uuid)
returns boolean language sql stable security definer set search_path=public as $$
 select exists(select 1 from zeus_modellanslutningar c join lateral
   (select s.id,s.grupp_id,s.nyckel_satt_den from zeus_secrets s where s.workspace_id=c.workspace_id and s.kind=c.provider and s.aktiv
    order by s.nyckel_satt_den desc,s.id limit 1) k on k.id=c.secret_id and k.grupp_id=c.secret_group and k.nyckel_satt_den=c.secret_set_at where c.id=p_id)
$$;

-- Reconciliation uses durable terminal accounting, never an owner's credit assertion.
create or replace function zeus_modellanslutning_avstamd(p_id uuid)
returns boolean language plpgsql security definer set search_path=public as $$
declare p zeus_modellanslutning_prov;l zeus_vaxel_log;
begin
  for p in select * from zeus_modellanslutning_prov where connection_id=p_id and status='reconcile' for update loop
    select * into l from zeus_vaxel_log where idempotency_key='connection-probe:'||p.id order by created_at desc limit 1;
    if l.id is null and p.anrop_id is null and p.lease_until<=now() then
      update zeus_modellanslutning_prov set status='unsent',finished_at=now(),reason='expired_before_reservation_verified' where id=p.id;
    elsif l.id is not null and l.status in ('klar','fel') and l.kostnad_sek is not null then
      update zeus_modellanslutning_prov set status='failed',finished_at=now(),reason='terminal_accounting_reconciled' where id=p.id;
    else return false;end if;
  end loop;
  return not exists(select 1 from zeus_modellanslutningar c join zeus_vaxel_log pending_log
    on pending_log.workspace_id=c.workspace_id and pending_log.provider=c.provider and pending_log.model=c.model
    where c.id=p_id and pending_log.status in ('reserverad','osaker'));
end $$;

-- Work status is derived from the very task whose settled receipt proves the fallback.
create or replace function zeus_modellanslutning_kortarbete(p_id uuid)
returns jsonb language plpgsql stable security definer set search_path=public as $$
begin
  return (with c as (select * from zeus_modellanslutningar where id=p_id),
  affected as (select t.id,left(t.goal,240) title,t.status from c join agent_tasks t on t.id=any(c.affected_tasks)),
  receipts as (select v.*,t.status task_status from c join zeus_vaxel_log v
    on v.task_id=any(c.affected_tasks) and v.workspace_id=c.workspace_id
    join agent_tasks t on t.id=v.task_id
    where v.created_at>=c.detected_at and v.status='klar' and v.kostnad_sek is not null and v.tokens_out>0
      and (v.provider,v.model) is distinct from(c.provider,c.model)
      and (exists(select 1 from zeus_vaxel_log f where f.task_id=v.task_id and f.workspace_id=v.workspace_id
        and f.provider=c.provider and f.model=c.model and f.status='fel' and f.kostnad_sek=0
        and f.idempotency_key is not null and f.idempotency_key=v.idempotency_key
        and f.created_at>=c.detected_at and f.created_at<=v.created_at)
        or exists(select 1 from zeus_modellanslutning_byten b where b.task_id=v.task_id
          and b.previous_provider=c.provider and b.previous_model=c.model and b.provider=v.provider and b.model=v.model
          and b.created_at>=c.detected_at and b.created_at<=v.created_at))),
  latest as (select * from receipts order by created_at desc,id desc limit 1),
  pending as (select count(*) n from affected t where t.status in ('pending','claimed','running','waiting_approval')
    and not exists(select 1 from receipts r where r.task_id=t.id))
  select jsonb_build_object('affected_tasks',coalesce((select jsonb_agg(to_jsonb(t) order by t.id) from affected t),'[]'::jsonb),
    'active_fallback',(select jsonb_build_object('provider',provider,'model',model,'anrop_id',id,'task_id',task_id,'task_status',task_status) from latest),
    'fallback_work_status',(select task_status from latest),'unconfirmed_active_count',pending.n,
    'blocked_step',case when c.status='reconcile' then c.blocked_step
      when c.status='available' then null
      when pending.n>0 then pending.n||' aktiva uppdrag saknar verifierat reservövertagande'
      when c.blocked_step in ('Reservövertagande ännu inte verifierat','Ingen verifierad behörig reserv för arbetsrollen') then null
      else c.blocked_step end) from c cross join pending);
end $$;
revoke all on function zeus_modellanslutning_kortarbete(uuid) from public,anon,authenticated,service_role;

create or replace function zeus_modellanslutningar_lista()
returns jsonb language plpgsql security definer set search_path=public as $$
begin
  perform zeus_require_owner();
  if not zeus_agarens_session() then raise exception 'zeus_spärr: bara ägaren med giltig session'; end if;
  return jsonb_build_object('connections',coalesce((select jsonb_agg(jsonb_build_object(
    'id',c.id,'provider',c.provider,'model',c.model,'access_path',c.access_path,'workspace',w.slug,
    'status',c.status,'reason',c.reason,'provider_reason',c.provider_reason,'provider_reset_at',c.provider_reset_at,
    'owner_reason',c.owner_reason,'owner_reset_at',c.owner_reset_at,'owner_balance',c.owner_balance,
    'assumption',c.assumption,'last_success_at',c.last_success_at,'detected_at',c.detected_at,
    'next_probe_at',c.next_probe_at,'active_fallback',work.data->'active_fallback',
    'fallback_work_status',work.data->'fallback_work_status','affected_tasks',work.data->'affected_tasks',
    'blocked_step',work.data->'blocked_step','version',c.version) order by c.detected_at desc)
    from zeus_modellanslutningar c join zeus_workspaces w on w.id=c.workspace_id
    cross join lateral (select zeus_modellanslutning_kortarbete(c.id) data) work),'[]'::jsonb),
    'cloud_checks',jsonb_build_object(
      'configured',exists(select 1 from cron.job where jobname='zeus-modellanslutning-aterprov' and active)
        and exists(select 1 from agent_workers where name='zeus-cloud' and enabled and 'modellanslutning_aterprov'=any(capabilities)),
      'last_dispatch_at',(select max(started_at) from zeus_modellanslutning_uppdrag),
      'last_verified_run_at',(select max(k.klar_at) from zeus_modellanslutning_uppdrag b
        join agent_tasks t on t.id=b.task_id and t.status='completed'
        join zeus_moln_korningar k on k.id=b.korning_id and k.status='klar' and k.kostnad_sek is not null)));
end $$;

create or replace function zeus_modellanslutning_atgard(p_id uuid,p_action text,p_version bigint,p_request_id uuid,
  p_reason text default null,p_reset_at timestamptz default null,p_balance numeric default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare c zeus_modellanslutningar; a jsonb; old_req zeus_modellanslutning_begaran; result jsonb;k record;
begin
  perform zeus_require_owner();
  if not zeus_agarens_session() then raise exception 'zeus_spärr: bara ägaren med giltig session'; end if;
  if p_request_id is null or p_version is null or p_action is null or
    p_action not in ('reason','refilled','reset_at','reset_unknown','probe_now','pause','resume') or
    p_reason is not null and p_reason not in ('credits','quota','temporary','unknown') or
    p_balance is not null and (p_balance < 0 or p_balance::text in ('NaN','Infinity','-Infinity')) or
    p_id is null or p_action='reason' and p_reason is null or p_action='reset_at' and p_reset_at is null then
    return jsonb_build_object('id',p_id,'request_id',p_request_id,'accepted',false,'reason','invalid');
  end if;
  a:=jsonb_build_object('id',p_id,'action',p_action,'version',p_version,'reason',p_reason,'reset_at',p_reset_at,'balance',p_balance);
  -- Global request-id serialization also prevents concurrent reuse on another connection.
  perform pg_advisory_xact_lock(hashtextextended(p_request_id::text,273));
  select * into old_req from zeus_modellanslutning_begaran where request_id=p_request_id;
  if found then
    if old_req.args is distinct from a then raise exception 'zeus_spärr: begäran återanvänd med annat innehåll'; end if;
    return old_req.result;
  end if;
  if p_action='reset_at' and p_reset_at<=now() then
    return jsonb_build_object('id',p_id,'request_id',p_request_id,'accepted',false,'reason','reset_in_past');end if;
  select * into c from zeus_modellanslutningar where id=p_id for update;
  if not found or c.version<>p_version then
    return jsonb_build_object('id',p_id,'request_id',p_request_id,'accepted',false,'reason','stale_version');end if;
  if c.status='reconcile' and p_action not in ('pause','reason','reset_at','reset_unknown') then
    if not zeus_modellanslutning_avstamd(c.id) then
      return jsonb_build_object('id',p_id,'request_id',p_request_id,'accepted',false,'reason','reconciliation_required');end if;
    c.status:='unavailable';
  end if;
  if c.status='paused' and p_action in ('refilled','probe_now','reset_at','reset_unknown') then
    return jsonb_build_object('id',p_id,'request_id',p_request_id,'accepted',false,'reason','paused');
  end if;
  if p_action in ('refilled','probe_now','resume') then
    if exists(select 1 from zeus_modellanslutning_prov where connection_id=c.id and status in ('claimed','transport','reconcile')) then
      return jsonb_build_object('id',p_id,'request_id',p_request_id,'accepted',false,'reason','reconciliation_required');end if;
    select id,grupp_id,nyckel_satt_den into k from zeus_secrets where workspace_id=c.workspace_id and kind=c.provider and aktiv
      order by nyckel_satt_den desc,id limit 1;
    if k.id is null then return jsonb_build_object('id',p_id,'request_id',p_request_id,'accepted',false,'reason','missing_connection');end if;
    -- Explicit readiness may bind a rotated credential, never reuse its old availability proof.
    c.secret_id:=k.id;c.secret_group:=k.grupp_id;c.secret_set_at:=k.nyckel_satt_den;
  end if;
  if p_action='pause' then c.status:='paused';c.next_probe_at:=null;c.manual_probe:=false;
  elsif p_action='reason' then
    c.owner_reason:=p_reason;c.reason:=p_reason;
    if c.status not in ('paused','reconcile','probing') then c.status:='unavailable';
      c.next_probe_at:=zeus_modellanslutning_nasta(c.reason,c.provider_reset_at,c.owner_reset_at,c.temporary_attempts,now());end if;
  elsif p_action='reset_at' then
    c.owner_reset_at:=p_reset_at;c.signal_at:=now();
    if c.status not in ('reconcile','probing') then c.status:='unavailable';c.next_probe_at:=case when c.reason='credits' then null else p_reset_at end;end if;
  elsif p_action='reset_unknown' then
    c.owner_reset_at:=null;c.signal_at:=now();
    if c.status not in ('reconcile','probing') then c.status:='unavailable';
      c.next_probe_at:=zeus_modellanslutning_nasta(c.reason,c.provider_reset_at,null,c.temporary_attempts,now());end if;
  else
    -- Refill/resume/manual request is readiness to probe, never evidence of availability.
    if p_action='refilled' then c.owner_balance:=p_balance;end if;
    c.signal_at:=now();c.manual_probe:=true;
    if c.status<>'probing' then c.status:='ready_to_probe';c.next_probe_at:=now();end if;
  end if;
  update zeus_modellanslutningar set status=c.status,reason=c.reason,owner_reason=c.owner_reason,
    secret_id=c.secret_id,secret_group=c.secret_group,secret_set_at=c.secret_set_at,
    owner_reset_at=c.owner_reset_at,owner_balance=c.owner_balance,next_probe_at=c.next_probe_at,
    signal_at=c.signal_at,manual_probe=c.manual_probe,version=version+1,updated_at=now() where id=c.id returning version into c.version;
  -- Credits are shared by credential group. A refill is a signal for sibling capabilities,
  -- never proof that those models work; paused/uncertain/in-flight siblings remain untouched.
  if p_action='refilled' then
    update zeus_modellanslutningar set status='ready_to_probe',signal_at=now(),manual_probe=true,
      next_probe_at=now(),version=version+1,updated_at=now()
      where id<>c.id and secret_group=c.secret_group and access_path=c.access_path and reason='credits'
        and status in ('unavailable','ready_to_probe') and zeus_modellanslutning_nyckel_gallande(id);
  end if;
  result:=jsonb_build_object('id',c.id,'request_id',p_request_id,'accepted',true,'version',c.version);
  insert into zeus_modellanslutning_begaran(request_id,connection_id,args,result) values(p_request_id,c.id,a,result);
  return result;
end $$;

create or replace function zeus_modellanslutning_rapport(p_anrop_id uuid,p_reason text,p_reset_at timestamptz default null,p_capability text default 'text')
returns jsonb language plpgsql security definer set search_path=public as $$
declare l zeus_vaxel_log; c zeus_modellanslutningar; s record; st text; last_ok timestamptz;provider_evidence text;assessment text;
begin
  perform zeus_modellanslutning_service();
  if p_reason is null or p_reason not in ('credits','quota','temporary','unknown') or p_capability not in ('text','tools') then
    raise exception 'zeus_spärr: okänd orsak eller förmåga';end if;
  select * into l from zeus_vaxel_log where id=p_anrop_id;
  if not found or l.status not in ('fel','reserverad','osaker') then raise exception 'zeus_spärr: felkvittot saknas';end if;
  st:=case when l.status in ('reserverad','osaker') or l.kostnad_sek is null then 'reconcile' else 'unavailable' end;
  provider_evidence:=coalesce(substring(l.fel from 'HTTP [0-9]{3}'),'Inget säkert leverantörsbesked');
  assessment:=case p_reason when 'credits' then 'Zeus bedömer att krediterna kan vara slut'
    when 'quota' then 'Zeus bedömer att användningskvoten kan vara slut'
    when 'temporary' then 'Zeus bedömer felet som tillfälligt' else 'Zeus kan inte fastställa orsaken' end;
  select id,grupp_id,nyckel_satt_den into s from zeus_secrets where workspace_id=l.workspace_id and kind=l.provider and aktiv
    order by nyckel_satt_den desc,id limit 1;
  select max(created_at) into last_ok from zeus_vaxel_log where workspace_id=l.workspace_id and provider=l.provider
    and model=l.model and status='klar' and kostnad_sek is not null and tokens_out>0;
  insert into zeus_modellanslutningar(workspace_id,provider,model,klass,capability,status,reason,provider_reason,assumption,
    provider_reset_at,secret_id,secret_group,secret_set_at,last_anrop_id,last_success_at,affected_tasks,next_probe_at,blocked_step)
  values(l.workspace_id,l.provider,l.model,l.klass,p_capability,st,p_reason,provider_evidence,assessment,p_reset_at,s.id,s.grupp_id,s.nyckel_satt_den,l.id,last_ok,
    case when l.task_id is null then '{}'::uuid[] else array[l.task_id] end,
    case when st='reconcile' then null else zeus_modellanslutning_nasta(p_reason,p_reset_at,null,0,now()) end,
    case when st='reconcile' then 'Avstämning av möjlig verkställighet eller kostnad' else 'Reservövertagande ännu inte verifierat' end)
  on conflict(workspace_id,provider,model,access_path) do nothing;
  select * into c from zeus_modellanslutningar where workspace_id=l.workspace_id and provider=l.provider and model=l.model and access_path='vaxel' for update;
  -- Repeated delivery of the same failure does not reset deadlines or counters.
  if c.last_anrop_id is distinct from l.id then
    update zeus_modellanslutningar set provider_reason=provider_evidence,assumption=assessment,provider_reset_at=p_reset_at,
      reason=case when status='available' then p_reason else coalesce(nullif(p_reason,'unknown'),owner_reason,'unknown') end,capability=case when capability='tools' then 'tools' else p_capability end,
      status=case when status in ('paused','probing','reconcile') then status else st end,
      next_probe_at=case when status in ('paused','probing','reconcile') or st='reconcile' then null
        else zeus_modellanslutning_nasta(case when status='available' then p_reason else coalesce(nullif(p_reason,'unknown'),owner_reason,'unknown') end,
          p_reset_at,case when status='available' then null else owner_reset_at end,
          case when status='available' then 0 else temporary_attempts end,now()) end,
      temporary_attempts=case when status='available' then 0 else temporary_attempts end,
      detected_at=case when status='available' then now() else detected_at end,
      owner_reset_at=case when status='available' then null else owner_reset_at end,
      owner_reason=case when status='available' then null else owner_reason end,
      signal_at=case when status='available' then null else signal_at end,
      manual_probe=case when status='available' then false else manual_probe end,
      blocked_step=case when status='available' then case when st='reconcile' then 'Avstämning av möjlig verkställighet eller kostnad'
        else 'Reservövertagande ännu inte verifierat' end else blocked_step end,
      last_anrop_id=l.id,secret_id=s.id,secret_group=s.grupp_id,secret_set_at=s.nyckel_satt_den,
      affected_tasks=case when status='available' then case when l.task_id is null then '{}'::uuid[] else array[l.task_id] end
        when l.task_id is null or l.task_id=any(affected_tasks) then affected_tasks else array_append(affected_tasks,l.task_id) end,
      version=version+case when status='probing' and l.idempotency_key like 'connection-probe:%' then 0 else 1 end,
      updated_at=now() where id=c.id;
  end if;
  return jsonb_build_object('id',c.id,'recorded',true);
end $$;

create or replace function zeus_modellanslutning_opgate(p_workspace uuid,p_task uuid default null,p_idempotency_key text default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare allowed boolean;k text:=nullif(btrim(p_idempotency_key),'');
begin
  perform zeus_modellanslutning_service();
  if p_workspace is null or p_task is not null and not exists(select 1 from agent_tasks where id=p_task and workspace_id=p_workspace) then
    return jsonb_build_object('allowed',false);end if;
  select not exists(select 1 from zeus_vaxel_log pending where pending.workspace_id=p_workspace
    and (pending.status in ('reserverad','osaker') or pending.status in ('klar','fel') and pending.kostnad_sek is null)
    and (p_task is null and k is null or p_task is not null and pending.task_id=p_task or k is not null and pending.idempotency_key=k)) into allowed;
  return jsonb_build_object('allowed',allowed);
end $$;
revoke all on function zeus_modellanslutning_opgate(uuid,uuid,text) from public,anon,authenticated;
grant execute on function zeus_modellanslutning_opgate(uuid,uuid,text) to service_role;

create or replace function zeus_modellanslutning_prov_tillaten(p_id uuid)
returns boolean language sql stable security definer set search_path=public as $$
 select coalesce((zeus_installning('vaxel.connection_recovery.v1')#>>'{}')::boolean,false)
   and exists(select 1 from zeus_modellanslutningar connection join zeus_routing route
     on (route.klass,route.provider,route.model)=(connection.klass,connection.provider,connection.model) where connection.id=p_id)
$$;
revoke all on function zeus_modellanslutning_prov_tillaten(uuid) from public,anon,authenticated,service_role;

create or replace function zeus_modellanslutning_gate(p_workspace uuid,p_provider text,p_model text,p_probe uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare c zeus_modellanslutningar; p zeus_modellanslutning_prov; allowed boolean;
begin
  perform zeus_modellanslutning_service();
  select * into c from zeus_modellanslutningar where workspace_id=p_workspace and provider=p_provider and model=p_model and access_path='vaxel';
  if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
    where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel' and x.status='reconcile') then
    return jsonb_build_object('allowed',false,'status','reconcile','id',c.id,'last_anrop_id',c.last_anrop_id);end if;
  if not found then
    if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
      where s.workspace_id=p_workspace and s.kind=p_provider and s.aktiv and x.access_path='vaxel'
      and (x.status in ('paused','reconcile') or x.status<>'available' and x.reason='credits')) then
      return jsonb_build_object('allowed',false,'status','shared_connection_blocked','id',null,'last_anrop_id',null);end if;
    return jsonb_build_object('allowed',p_probe is null,'status','untracked','id',null,'last_anrop_id',null);end if;
  allowed:=c.status='available' and zeus_modellanslutning_nyckel_gallande(c.id);
  if p_probe is not null then
    select * into p from zeus_modellanslutning_prov where id=p_probe and connection_id=c.id;
    allowed:=p.id is not null and p.status in ('claimed','transport') and p.lease_until>now()
      and c.status='probing' and p.connection_version=c.version and zeus_modellanslutning_nyckel_gallande(c.id)
      and zeus_modellanslutning_prov_tillaten(c.id);
  end if;
  if exists(select 1 from zeus_modellanslutningar x where x.secret_group=c.secret_group and x.access_path=c.access_path
    and x.id<>c.id and (x.status in ('paused','reconcile') or p_probe is null and x.status<>'available' and x.reason='credits')) then allowed:=false;end if;
  return jsonb_build_object('allowed',coalesce(allowed,false),'status',c.status,'id',c.id,'last_anrop_id',c.last_anrop_id);
end $$;

create or replace function zeus_modellanslutning_prov_las(p_probe uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare p zeus_modellanslutning_prov;c zeus_modellanslutningar;
begin
  perform zeus_modellanslutning_service();
  select * into p from zeus_modellanslutning_prov where id=p_probe;
  select * into c from zeus_modellanslutningar where id=p.connection_id;
  if p.id is null or p.status<>'claimed' or p.lease_until<=now() or c.status<>'probing' or c.version<>p.connection_version
    or not zeus_modellanslutning_nyckel_gallande(c.id) or not zeus_modellanslutning_prov_tillaten(c.id) then
    raise exception 'zeus_spärr: kontrollprovet är inte aktivt';end if;
  return jsonb_build_object('probe_id',p.id,'connection_id',c.id,'workspace_id',c.workspace_id,
    'workspace',(select slug from zeus_workspaces where id=c.workspace_id),'provider',c.provider,'model',c.model,
    'klass',c.klass,'capability',c.capability,'idempotency_key','connection-probe:'||p.id);
end $$;

-- A scheduler tick can surface lost execution without purchasing another cloud run.
create or replace function zeus_modellanslutning_utgangna()
returns void language plpgsql security definer set search_path=public as $$
begin
  -- Expired ownership is uncertainty, never permission to spend twice.
  update zeus_modellanslutningar c set status=case when c.status='paused' then 'paused' else 'reconcile' end,
    next_probe_at=null,blocked_step='Utgånget kontrollprov måste stämmas av',version=c.version+1
    where exists(select 1 from zeus_modellanslutning_prov p where p.connection_id=c.id and p.status in ('claimed','transport') and p.lease_until<=now());
  update zeus_modellanslutning_prov set status='reconcile',reason='lease_expired'
    where status in ('claimed','transport') and lease_until<=now();
end $$;
revoke all on function zeus_modellanslutning_utgangna() from public,anon,authenticated,service_role;

create or replace function zeus_modellanslutning_claim(p_id uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare c zeus_modellanslutningar;p uuid;n integer;last_probe timestamptz;
begin
  perform zeus_modellanslutning_service();
  if coalesce((zeus_installning('nodstopp')#>>'{}')::boolean,false) then return null;end if;
  perform zeus_modellanslutning_utgangna();
  if not coalesce((zeus_installning('vaxel.connection_recovery.v1')#>>'{}')::boolean,false) then return null;end if;
  for c in select x.* from zeus_modellanslutningar x where (p_id is null or x.id=p_id)
    and x.status in ('unavailable','ready_to_probe') and x.next_probe_at<=now()
    order by x.next_probe_at,x.id for update skip locked limit 20 loop
    if not zeus_modellanslutning_prov_tillaten(c.id) then continue;end if;
    perform pg_advisory_xact_lock(hashtextextended(coalesce(c.secret_group::text,c.id::text),273));
    if not zeus_modellanslutning_nyckel_gallande(c.id) then
      update zeus_modellanslutningar set next_probe_at=null,blocked_step='Anslutningens nyckel har ändrats; nytt verifieringsunderlag krävs',version=version+1 where id=c.id;continue;end if;
    if exists(select 1 from zeus_modellanslutning_prov active_probe join zeus_modellanslutningar x on x.id=active_probe.connection_id
      where (x.id=c.id or x.secret_group=c.secret_group) and active_probe.status in ('claimed','transport','reconcile')) then continue;end if;
    if exists(select 1 from zeus_modellanslutningar x where x.secret_group=c.secret_group and x.id<>c.id and x.status in ('paused','reconcile')) then continue;end if;
    if exists(select 1 from zeus_vaxel_log l where l.workspace_id=c.workspace_id and l.provider=c.provider and l.model=c.model
      and l.status in ('reserverad','osaker')) then
      update zeus_modellanslutningar set status='reconcile',next_probe_at=null,blocked_step='Osäker kostnad eller pågående anrop',version=version+1 where id=c.id;
      continue;
    end if;
    if not exists(select 1 from zeus_workspaces w where w.id=c.workspace_id and w.status='aktiv' and w.vaxel_pa and c.provider=any(w.tillatna_leverantorer))
      or not exists(select 1 from zeus_providers where id=c.provider and aktiv)
      or not exists(select 1 from zeus_model_prices where provider=c.provider and model=c.model and aktiv) then continue;end if;
    select count(*),max(claimed_at) into n,last_probe from zeus_modellanslutning_prov
      where connection_id=c.id and automatic and claimed_at>now()-interval '24 hours';
    if c.reason='quota' and not c.manual_probe and (n>=3 or last_probe>now()-interval '1 hour') then
      update zeus_modellanslutningar set next_probe_at=greatest(coalesce(last_probe+interval '1 hour',now()),
        case when n>=3 then (select min(claimed_at)+interval '24 hours' from zeus_modellanslutning_prov
          where connection_id=c.id and automatic and claimed_at>now()-interval '24 hours') else now() end) where id=c.id;
      continue;
    end if;
    update zeus_modellanslutningar set status='probing',next_probe_at=null,version=version+1,
      temporary_attempts=temporary_attempts+case when reason='temporary' and not manual_probe then 1 else 0 end,
      updated_at=now() where id=c.id returning version into c.version;
    insert into zeus_modellanslutning_prov(connection_id,status,automatic,connection_version)
      values(c.id,'claimed',not c.manual_probe,c.version) returning id into p;
    update zeus_modellanslutningar set manual_probe=false where id=c.id;
    return zeus_modellanslutning_prov_las(p);
  end loop;
  return null;
end $$;

create or replace function zeus_modellanslutning_prov_starta(p_probe uuid,p_anrop_id uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare p zeus_modellanslutning_prov;c zeus_modellanslutningar;l zeus_vaxel_log;
begin
  perform zeus_modellanslutning_service();
  select * into p from zeus_modellanslutning_prov where id=p_probe;
  select * into c from zeus_modellanslutningar where id=p.connection_id for update;
  select * into p from zeus_modellanslutning_prov where id=p_probe for update;
  select * into l from zeus_vaxel_log where id=p_anrop_id;
  if p.id is null or p.status<>'claimed' or p.lease_until<=now() or c.status<>'probing' or c.version<>p.connection_version or
    not zeus_modellanslutning_nyckel_gallande(c.id) or not zeus_modellanslutning_prov_tillaten(c.id) or l.id is null or l.status<>'reserverad' or (l.workspace_id,l.provider,l.model,l.klass,l.idempotency_key)
      is distinct from(c.workspace_id,c.provider,c.model,c.klass,'connection-probe:'||p.id) then
    raise exception 'zeus_spärr: kontrollprovet saknar unik bunden reservation';end if;
  if exists(select 1 from zeus_modellanslutningar x where x.secret_group=c.secret_group and x.id<>c.id
    and x.status in ('paused','reconcile')) then raise exception 'zeus_spärr: delad anslutning kräver paus eller avstämning';end if;
  update zeus_modellanslutning_prov set status='transport',anrop_id=l.id where id=p.id;
  return jsonb_build_object('accepted',true);
end $$;

create or replace function zeus_modellanslutning_slutfor(p_probe uuid,p_anrop_id uuid,p_capability_ok boolean default false)
returns jsonb language plpgsql security definer set search_path=public as $$
declare p zeus_modellanslutning_prov;c zeus_modellanslutningar;l zeus_vaxel_log;good boolean;uncertain boolean;
begin
  perform zeus_modellanslutning_service();
  select * into p from zeus_modellanslutning_prov where id=p_probe;
  select * into c from zeus_modellanslutningar where id=p.connection_id for update;
  select * into p from zeus_modellanslutning_prov where id=p_probe for update;
  select * into l from zeus_vaxel_log where id=p_anrop_id;
  if p.id is null or p.status not in ('transport','reconcile') or p.anrop_id is distinct from p_anrop_id or l.id is null
    or (l.workspace_id,l.provider,l.model,l.klass,l.idempotency_key)
      is distinct from(c.workspace_id,c.provider,c.model,c.klass,'connection-probe:'||p.id) then
    raise exception 'zeus_spärr: kontrollprovets kvitto matchar inte';end if;
  uncertain:=l.status in ('reserverad','osaker') or l.kostnad_sek is null;
  good:=l.status='klar' and l.kostnad_sek>=0 and l.tokens_out>0 and p_capability_ok is true
    and c.status='probing' and c.version=p.connection_version and p.lease_until>now()
    and zeus_modellanslutning_nyckel_gallande(c.id);
  update zeus_modellanslutning_prov set status=case when uncertain then 'reconcile' when good then 'success' else 'failed' end,
    capability_ok=p_capability_ok,finished_at=case when uncertain then null else now() end where id=p.id;
  update zeus_modellanslutningar set
    status=case when status='paused' then 'paused' when uncertain then 'reconcile' when good then 'available' else 'unavailable' end,
    next_probe_at=case when status='paused' or uncertain or good then null else
      zeus_modellanslutning_nasta(reason,provider_reset_at,owner_reset_at,temporary_attempts,now(),p.claimed_at) end,
    last_success_at=case when good then l.created_at else last_success_at end,
    blocked_step=case when uncertain then 'Avstämning av möjlig verkställighet eller kostnad'
      when good then null when status='paused' then 'Anslutningen är pausad av ägaren'
      else 'Kontrollprovet verifierade inte förmågan' end,
    version=version+1,updated_at=now() where id=c.id;
  return jsonb_build_object('available',coalesce(good,false),'reconcile',uncertain);
end $$;

create or replace function zeus_modellanslutning_avbryt(p_probe uuid,p_reason text)
returns jsonb language plpgsql security definer set search_path=public as $$
declare p zeus_modellanslutning_prov;c zeus_modellanslutningar;unsent boolean;
begin
  perform zeus_modellanslutning_service();
  select * into p from zeus_modellanslutning_prov where id=p_probe;
  select * into c from zeus_modellanslutningar where id=p.connection_id for update;
  select * into p from zeus_modellanslutning_prov where id=p_probe for update;
  if p.id is null or p.status not in ('claimed','transport','reconcile') then raise exception 'zeus_spärr: inget aktivt kontrollprov';end if;
  unsent:=p.status='claimed' and p.anrop_id is null and not exists(select 1 from zeus_vaxel_log receipt
    where receipt.idempotency_key='connection-probe:'||p.id and (
      receipt.status='fel' and receipt.kostnad_sek=0 and receipt.fel='availability_stopped_before_transport'
      and (receipt.workspace_id,receipt.provider,receipt.model,receipt.klass)=(c.workspace_id,c.provider,c.model,c.klass)) is not true);
  update zeus_modellanslutning_prov set status=case when unsent then 'unsent' else 'reconcile' end,
    finished_at=case when unsent then now() else null end,reason=left(p_reason,120) where id=p.id;
  update zeus_modellanslutningar set status=case when status='paused' then 'paused' when unsent then 'unavailable' else 'reconcile' end,
    next_probe_at=null,blocked_step=case when unsent then 'Kontrollprov stoppat före anrop; ny signal krävs' else 'Osäker verkställighet måste stämmas av' end,
    version=version+1,updated_at=now() where id=c.id;
  return jsonb_build_object('unsent',unsent);
end $$;

-- Public defaults are revoked explicitly. No browser receives worker RPCs or direct table access.
revoke all on function zeus_modellanslutning_nasta(text,timestamptz,timestamptz,integer,timestamptz,timestamptz) from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_service() from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_nyckel_gallande(uuid) from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_avstamd(uuid) from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutningar_lista() from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_atgard(uuid,text,bigint,uuid,text,timestamptz,numeric) from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_rapport(uuid,text,timestamptz,text) from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_gate(uuid,text,text,uuid) from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_prov_las(uuid) from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_claim(uuid) from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_prov_starta(uuid,uuid) from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_slutfor(uuid,uuid,boolean) from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_avbryt(uuid,text) from public,anon,authenticated,service_role;
grant execute on function zeus_modellanslutningar_lista() to authenticated;
grant execute on function zeus_modellanslutning_atgard(uuid,text,bigint,uuid,text,timestamptz,numeric) to authenticated;
grant execute on function zeus_modellanslutning_rapport(uuid,text,timestamptz,text) to service_role;
grant execute on function zeus_modellanslutning_gate(uuid,text,text,uuid) to service_role;
grant execute on function zeus_modellanslutning_prov_las(uuid) to service_role;
grant execute on function zeus_modellanslutning_claim(uuid) to service_role;
grant execute on function zeus_modellanslutning_prov_starta(uuid,uuid) to service_role;
grant execute on function zeus_modellanslutning_slutfor(uuid,uuid,boolean) to service_role;
grant execute on function zeus_modellanslutning_avbryt(uuid,text) to service_role;

-- A forced workspace model remains an owner-selected constraint. A task's failed role choice may
-- be changed atomically after a definite refusal; no task/order/head/findings/reservation is replaced.
create table zeus_modellanslutning_byten (
  failed_anrop_id uuid not null references zeus_vaxel_log(id),task_id uuid not null references agent_tasks(id),
  provider text not null,model text not null,klass text not null,head_sha text,
  previous_provider text not null,previous_model text not null,created_at timestamptz not null default now(),
  primary key(task_id,failed_anrop_id)
);
alter table zeus_modellanslutning_byten enable row level security;
revoke all on zeus_modellanslutning_byten from public,anon,authenticated,service_role;

create or replace function zeus_modellanslutning_familj(p_provider text)
returns text language sql immutable set search_path=public as $$
 select case when p_provider in ('gemini_aistudio','gemini_vertex_eu') then 'google' else p_provider end
$$;

create or replace function zeus_modellanslutning_reserv(p_task uuid,p_klass text,p_failed_anrop uuid)
returns jsonb language plpgsql security definer set search_path=public as $$
declare l zeus_vaxel_log;o zeus_byggorder;u zeus_utredning;c zeus_modellanslutningar;r record;
  b zeus_modellanslutning_byten;t agent_tasks; v_head text; v_old_flag text;v_cause text;
begin
  perform zeus_modellanslutning_service();
  if p_task is null or p_klass not in ('koda-liten','koda-stor','granska','skriva','sammanfatta','klassa') then return null;end if;
  if coalesce((zeus_installning('nodstopp')#>>'{}')::boolean,false) then return null;end if;
  select * into t from agent_tasks where id=p_task for update;
  if t.id is null or t.status not in ('claimed','running') then return null;end if;
  select * into l from zeus_vaxel_log where id=p_failed_anrop;
  if l.id is null or l.workspace_id is distinct from t.workspace_id or not (
      l.status='fel' and l.kostnad_sek=0 and coalesce(l.fel,'') ~ 'HTTP (400|401|402|403|404|422|429)( |$)'
      or (l.status in ('reserverad','osaker') or l.status='fel' and l.kostnad_sek is null)
        and l.task_id is distinct from p_task and (l.task_id is not null or nullif(l.idempotency_key,'') is not null)) then
    raise exception 'zeus_spärr: reservövertagande kräver ett säkert avvisat, avstämt anrop';end if;
  if not (zeus_modellanslutning_opgate(t.workspace_id,p_task)->>'allowed')::boolean then return null;end if;
  -- The outage belongs to a connection, not the task that happened to discover it.
  -- An unrelated operation may switch routes while the original reservation remains unresolved.
  select * into c from zeus_modellanslutningar where last_anrop_id=l.id and access_path='vaxel'
    and workspace_id=t.workspace_id and provider=l.provider and model=l.model for update;
  if c.id is null or c.status='available' or not zeus_modellanslutning_nyckel_gallande(c.id) then return null;end if;
  select * into o from zeus_byggorder where task_id=p_task and status in ('byggs','granskas') for update;
  select * into u from zeus_utredning where task_id=p_task and status='pagar' for update;
  if o.id is null and u.id is null then return null;end if;
  if u.id is null and p_klass<>'granska' and p_klass is distinct from o.klass then return null;end if;
  if p_klass='granska' then
    if o.id is null or o.status<>'granskas' or o.head_sha is null or o.bygg_leverantor is null then return null;end if;
    v_head:=o.head_sha;
  end if;
  select * into b from zeus_modellanslutning_byten where failed_anrop_id=l.id and task_id=p_task;
  if found then
    if (u.id is not null and (u.leverantor,u.modell) is distinct from(b.provider,b.model)) or
      (u.id is null and p_klass='granska' and (o.granskare_leverantor,o.granskare_modell,o.head_sha) is distinct from(b.provider,b.model,b.head_sha)) or
      (u.id is null and p_klass<>'granska' and (o.bygg_leverantor,o.bygg_modell) is distinct from(b.provider,b.model)) then
      raise exception 'zeus_spärr: äldre reservbeslut gäller inte nuvarande uppdragsläge';end if;
    return jsonb_build_object('provider',b.provider,'model',b.model,'ordning',1,'head_sha',b.head_sha);
  end if;
  if u.id is not null and (u.leverantor,u.modell) is distinct from(l.provider,l.model) then return null;end if;
  if u.id is null and ((p_klass='granska' and (o.granskare_leverantor,o.granskare_modell) is distinct from(l.provider,l.model)) or
    (p_klass<>'granska' and (o.status<>'byggs' or (o.bygg_leverantor,o.bygg_modell) is distinct from(l.provider,l.model)))) then return null;end if;
  select q.provider,q.model,q.ordning into r from zeus_routing q
    join zeus_providers pr on pr.id=q.provider and pr.aktiv
    join zeus_model_prices_idag mp on mp.provider=q.provider and mp.model=q.model and mp.aktiv
    join zeus_modell_godkannande g on g.klass=q.klass and g.provider=q.provider and g.model=q.model and g.godkand
    join zeus_workspaces w on w.id=l.workspace_id and w.status='aktiv' and w.vaxel_pa and q.provider=any(w.tillatna_leverantorer)
    where q.klass=p_klass and (q.provider,q.model) is distinct from(l.provider,l.model)
    and q.provider=any(zeus_vaxel_implementerade())
    and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
    and (coalesce(c.capability,'text')<>'tools' or zeus_utredning_verktygskompatibel(q.provider,q.model))
    and (p_klass<>'granska' or zeus_modellanslutning_familj(q.provider)<>zeus_modellanslutning_familj(o.bygg_leverantor))
    and (u.id is null or not exists(select 1 from unnest(u.uteslutna) ex where zeus_modellanslutning_familj(ex)=zeus_modellanslutning_familj(q.provider)))
    and not exists(select 1 from zeus_model_locks k where k.workspace_id=l.workspace_id and k.giltig_till>now()
      and (k.klass is null or k.klass=p_klass) and (k.provider,k.model) is distinct from(q.provider,q.model))
    and not exists(select 1 from zeus_modellanslutningar x where x.workspace_id=l.workspace_id and x.provider=q.provider
      and x.model=q.model and x.access_path='vaxel' and x.status<>'available')
    and coalesce((zeus_modellanslutning_gate(l.workspace_id,q.provider,q.model)->>'allowed')::boolean,false)
    and exists(select 1 from (select s.status from zeus_secrets s where s.workspace_id=l.workspace_id
      and s.kind=q.provider and s.aktiv order by s.nyckel_satt_den desc,s.id limit 1) key_now
      where key_now.status not in ('fel_nyckel','saldo_slut') or exists(select 1 from zeus_modellanslutningar x
        where x.workspace_id=l.workspace_id and x.provider=q.provider and x.model=q.model and x.status='available'
          and zeus_modellanslutning_nyckel_gallande(x.id)))
    and exists(select 1 from zeus_vaxel_log v where v.provider=q.provider and v.model=q.model
      and v.klass=p_klass and v.status='klar' and v.kostnad_sek is not null and v.tokens_out>0)
    order by q.ordning,q.provider,q.model limit 1;
  if r.provider is null then
    if c.id is not null then update zeus_modellanslutningar set blocked_step='Ingen verifierad behörig reserv för arbetsrollen',active_fallback=null where id=c.id;end if;
    return null;
  end if;
  if u.id is not null then update zeus_utredning set leverantor=r.provider,modell=r.model where id=u.id;
  else
    v_old_flag:=coalesce(current_setting('zeus.byggorder_fn',true),'');perform set_config('zeus.byggorder_fn','1',true);
    if p_klass='granska' then update zeus_byggorder set granskare_leverantor=r.provider,granskare_modell=r.model,uppdaterad_at=now() where id=o.id;
    else update zeus_byggorder set bygg_leverantor=r.provider,bygg_modell=r.model,uppdaterad_at=now() where id=o.id;end if;
    perform set_config('zeus.byggorder_fn',v_old_flag,true);
  end if;
  insert into zeus_modellanslutning_byten(failed_anrop_id,task_id,provider,model,klass,head_sha,previous_provider,previous_model)
    values(l.id,p_task,r.provider,r.model,p_klass,v_head,l.provider,l.model);
  update zeus_modellanslutningar set affected_tasks=case when p_task=any(affected_tasks) then affected_tasks else array_append(affected_tasks,p_task) end where id=c.id;
  insert into agent_events(task_id,event_type,data) values(p_task,'modellanslutning_reserv',
    jsonb_build_object('failed_anrop_id',l.id,'provider',r.provider,'model',r.model,'klass',p_klass,'head_sha',v_head));
  return jsonb_build_object('provider',r.provider,'model',r.model,'ordning',r.ordning,'head_sha',v_head);
end $$;
revoke all on function zeus_modellanslutning_familj(text) from public,anon,authenticated,service_role;
revoke all on function zeus_modellanslutning_reserv(uuid,text,uuid) from public,anon,authenticated,service_role;
grant execute on function zeus_modellanslutning_reserv(uuid,text,uuid) to service_role;

-- Reserve gate closes older callers' timed key-reopening route, too. Only the claimed probe may reserve
-- against a tracked unavailable connection; all pre-existing reservation guards still run afterwards.
create or replace function zeus_modellanslutning_reserve_guard()
returns trigger language plpgsql security definer set search_path=public as $$
declare c zeus_modellanslutningar;p zeus_modellanslutning_prov;
begin
  if new.status is distinct from 'reserverad' then return new;end if;
  select * into c from zeus_modellanslutningar where workspace_id=new.workspace_id and provider=new.provider and model=new.model and access_path='vaxel';
  if c.id is null then
    if exists(select 1 from zeus_modellanslutningar x join zeus_secrets s on s.grupp_id=x.secret_group
      where s.workspace_id=new.workspace_id and s.kind=new.provider and s.aktiv and x.access_path='vaxel'
      and (x.status in ('paused','reconcile') or x.status<>'available' and x.reason='credits')) then
      raise exception 'zeus_spärr: delad anslutning är pausad eller saknar krediter';end if;
    return new;
  end if;
  if c.status='available' and zeus_modellanslutning_nyckel_gallande(c.id) and not exists(
    select 1 from zeus_modellanslutningar x where x.secret_group=c.secret_group and x.access_path=c.access_path
      and (x.status in ('paused','reconcile') or x.status<>'available' and x.reason='credits')) then return new;end if;
  select * into p from zeus_modellanslutning_prov where connection_id=c.id and status='claimed'
    and lease_until>now() and connection_version=c.version and new.idempotency_key='connection-probe:'||id for update;
  if c.status<>'probing' or p.id is null or new.task_id is not null or new.klass<>c.klass or not zeus_modellanslutning_nyckel_gallande(c.id) or exists(
    select 1 from zeus_modellanslutningar x where x.secret_group=c.secret_group and x.id<>c.id and x.status in ('paused','reconcile')) then
    raise exception 'zeus_spärr: anslutningen väntar på verifierat kontrollprov';end if;
  return new;
end $$;
revoke all on function zeus_modellanslutning_reserve_guard() from public,anon,authenticated,service_role;
create trigger zeus_modellanslutning_reserve_guard before insert on zeus_vaxel_log
  for each row execute function zeus_modellanslutning_reserve_guard();

insert into zeus_installningar(nyckel,varde,standard,typ,beskrivning)
  values('vaxel.connection_recovery.v1','true','true','bool','Beständiga anslutningskort och verifierade kontrollprov (273).')
  on conflict(nyckel) do nothing;

create or replace function zeus_selftest_modellanslutning_273()
returns table(test text,ok boolean,detalj text) language plpgsql security definer set search_path=public as $$
declare t timestamptz:='2026-11-08T12:00:00Z';w uuid;s record;m text;c uuid;p uuid;l uuid;r jsonb;n integer;msg text;error_context text;ws_slug text;f uuid;tt uuid;ar uuid;target_ids uuid[]:='{}';m2 text;idx integer;gv record;w2 uuid;route_fixture jsonb;m3 text;uncertain_log uuid;origin_task uuid;
begin
  return query select v.name,v.pass,case when v.pass then 'ok' else 'fel' end from (values
    ('kreditstopp väntar även när en återställningstid finns',zeus_modellanslutning_nasta('credits',t+interval '1 hour',t+interval '2 hours',0,t) is null),
    ('leverantörens återställning får en minuts marginal',zeus_modellanslutning_nasta('quota',t+interval '1 hour',null,0,t)=t+interval '61 minutes'),
    ('ägarens återställning används exakt',zeus_modellanslutning_nasta('quota',null,t+interval '1 hour',0,t)=t+interval '1 hour'),
    ('tillfälligt fel första prov efter fem minuter',zeus_modellanslutning_nasta('temporary',null,null,0,t)=t+interval '5 minutes'),
    ('tillfälligt fel andra prov efter femton minuter',zeus_modellanslutning_nasta('temporary',null,null,1,t)=t+interval '15 minutes'),
    ('tillfälligt fel tredje prov efter sextio minuter',zeus_modellanslutning_nasta('temporary',null,null,2,t)=t+interval '60 minutes'),
    ('tre tillfälliga prov kräver ny signal',zeus_modellanslutning_nasta('temporary',null,null,3,t) is null),
    ('okänd kvot väntar en timme',zeus_modellanslutning_nasta('quota',null,null,0,t)=t+interval '1 hour'),
    ('förbrukad återställningstid startar inte en tät loop',zeus_modellanslutning_nasta('quota',t-interval '2 hours',null,1,t,t-interval '1 minute')=t+interval '59 minutes'),
    ('Googles åtkomstvägar är samma leverantör',zeus_modellanslutning_familj('gemini_aistudio')=zeus_modellanslutning_familj('gemini_vertex_eu')),
    ('webbläsare saknar skrivrätt och workeranrop',not has_table_privilege('authenticated','zeus_modellanslutningar','UPDATE')
      and not has_function_privilege('authenticated','zeus_modellanslutning_claim(uuid)','execute')
      and not has_function_privilege('anon','zeus_modellanslutningar_lista()','execute'))
  ) v(name,pass);
  begin
    select version,sha256 into gv from zeus_styrkontrakt_aktiv();
    perform set_config('zeus.moln_dispatch_av','1',true);
    perform zeus_testhjalp_projekt_nycklar();
    perform set_config('request.jwt.claims','',true);
    update zeus_installningar set varde='false' where nyckel='nodstopp';
    ws_slug:='selftest-273-'||left(gen_random_uuid()::text,20);
    insert into zeus_workspaces(slug,name,mandate,monthly_budget_sek,status,is_test,vaxel_pa,tillatna_leverantorer)
      values(ws_slug,'273 isolerad testyta','autonom',100,'aktiv',true,true,array['anthropic']) returning id into w;
    insert into zeus_workspaces(slug,name,mandate,monthly_budget_sek,status,is_test,vaxel_pa,tillatna_leverantorer)
      values(ws_slug||'-b','273 isolerad bevistest','autonom',100,'aktiv',true,true,array['anthropic']) returning id into w2;
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
    perform zeus_secret_save('anthropic','273 test','synthetic-never-used-273',array[ws_slug]);
    perform set_config('request.jwt.claims','',true);
    select id,grupp_id,nyckel_satt_den into s from zeus_secrets where workspace_id=w and kind='anthropic' and aktiv order by nyckel_satt_den desc,id limit 1;
    select q.model into m from zeus_routing q join zeus_model_prices_idag pr on pr.provider=q.provider and pr.model=q.model
      where q.klass='klassa' and q.provider='anthropic' and pr.aktiv order by q.ordning limit 1;
    if w is null or s.id is null or m is null then raise exception '273 fixture saknar arbetsyta, nyckel eller modell';end if;
    insert into zeus_modellanslutningar(workspace_id,provider,model,klass,reason,secret_id,secret_group,secret_set_at,next_probe_at)
      values(w,'anthropic',m,'klassa','temporary',s.id,s.grupp_id,s.nyckel_satt_den,now()-interval '1 second') returning id into c;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    r:=zeus_modellanslutning_claim(c);p:=(r->>'probe_id')::uuid;
    if p is null or zeus_modellanslutning_claim(c) is not null or
      (select temporary_attempts from zeus_modellanslutningar where id=c)<>1 then raise exception '273 dubbelclaim eller återställd räknare';end if;
    if (zeus_modellanslutning_gate(w,'anthropic',m)->>'allowed')::boolean or
      not (zeus_modellanslutning_gate(w,'anthropic',m,p)->>'allowed')::boolean then raise exception '273 fel probegrind';end if;
    insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256)
      values(w,'klassa','anthropic',m,'reserverad',0.01,'connection-probe:'||p,'selftest',gv.version,gv.sha256) returning id into l;
    perform set_config('request.jwt.claims','',true);
    update zeus_installningar set varde='false' where nyckel='vaxel.connection_recovery.v1';
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    if (zeus_modellanslutning_gate(w,'anthropic',m,p)->>'allowed')::boolean or zeus_modellanslutning_claim(c) is not null then
      raise exception '273 avstängd återkontroll släppte prov';end if;
    begin perform zeus_modellanslutning_prov_starta(p,l);raise exception '273 avstängning släppte transport';
    exception when others then if sqlerrm='273 avstängning släppte transport' or sqlerrm not like '%unik bunden reservation%' then raise;end if;end;
    perform set_config('request.jwt.claims','',true);
    update zeus_installningar set varde='true' where nyckel='vaxel.connection_recovery.v1';
    select jsonb_agg(to_jsonb(q)) into route_fixture from zeus_routing q where klass='klassa' and provider='anthropic' and model=m;
    delete from zeus_routing where klass='klassa' and provider='anthropic' and model=m;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    if (zeus_modellanslutning_gate(w,'anthropic',m,p)->>'allowed')::boolean then raise exception '273 borttagen rutt godtogs av provgrinden';end if;
    begin perform zeus_modellanslutning_prov_starta(p,l);raise exception '273 borttagen rutt släppte transport';
    exception when others then if sqlerrm='273 borttagen rutt släppte transport' or sqlerrm not like '%unik bunden reservation%' then raise;end if;end;
    perform set_config('request.jwt.claims','',true);
    insert into zeus_routing select * from jsonb_populate_recordset(null::zeus_routing,route_fixture);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    perform zeus_modellanslutning_prov_starta(p,l);
    begin
      perform zeus_modellanslutning_prov_starta(p,l);raise exception '273 dubbelt transporttillstånd';
    exception when others then if sqlerrm='273 dubbelt transporttillstånd' or sqlerrm not like '%unik bunden reservation%' then raise;end if;end;
    update zeus_vaxel_log set status='fel',kostnad_sek=0,fel='selftest: HTTP 429' where id=l;
    perform zeus_modellanslutning_rapport(l,'temporary');
    if (select provider_reason from zeus_modellanslutningar where id=c)<>'HTTP 429'
      or (select assumption from zeus_modellanslutningar where id=c)<>'Zeus bedömer felet som tillfälligt' then
      raise exception '273 Zeus antagande tillskrevs leverantören';end if;
    perform zeus_modellanslutning_slutfor(p,l,false);
    if (select status from zeus_modellanslutningar where id=c)<>'unavailable' or
      (select next_probe_at from zeus_modellanslutningar where id=c)<>now()+interval '15 minutes' or
      zeus_modellanslutning_claim(c) is not null then raise exception '273 fortsatt fel eller för tidigt prov';end if;
    update zeus_modellanslutningar set next_probe_at=now()-interval '1 second' where id=c;
    r:=zeus_modellanslutning_claim(c);p:=(r->>'probe_id')::uuid;
    insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256)
      values(w,'klassa','anthropic',m,'reserverad',0.01,'connection-probe:'||p,'selftest',gv.version,gv.sha256) returning id into l;
    perform zeus_modellanslutning_prov_starta(p,l);
    update zeus_vaxel_log set status='klar',kostnad_sek=0.001,tokens_in=2,tokens_out=2 where id=l;
    perform zeus_modellanslutning_slutfor(p,l,false);
    if (select status from zeus_modellanslutningar where id=c)='available' then raise exception '273 frisk utan förmågebevis';end if;
    update zeus_modellanslutningar set next_probe_at=now()-interval '1 second' where id=c;
    r:=zeus_modellanslutning_claim(c);p:=(r->>'probe_id')::uuid;
    insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256)
      values(w,'klassa','anthropic',m,'reserverad',0.01,'connection-probe:'||p,'selftest',gv.version,gv.sha256) returning id into l;
    perform zeus_modellanslutning_prov_starta(p,l);
    update zeus_vaxel_log set status='klar',kostnad_sek=0.001,tokens_in=2,tokens_out=2 where id=l;
    perform zeus_modellanslutning_slutfor(p,l,true);
    if (select status from zeus_modellanslutningar where id=c)<>'available' or
      not (zeus_modellanslutning_gate(w,'anthropic',m)->>'allowed')::boolean then raise exception '273 giltigt kvitto återställde inte';end if;
    update zeus_modellanslutningar set status='unavailable',reason='quota',next_probe_at=now()-interval '1 second' where id=c;
    n:=(select count(*) from zeus_modellanslutning_prov where connection_id=c);
    if zeus_modellanslutning_claim(c) is not null or (select count(*) from zeus_modellanslutning_prov where connection_id=c)<>n then
      raise exception '273 fler än tre automatiska prov per 24 timmar';end if;
    update zeus_modellanslutningar set manual_probe=true,next_probe_at=now()-interval '1 second' where id=c;
    r:=zeus_modellanslutning_claim(c);p:=(r->>'probe_id')::uuid;
    if p is null then raise exception '273 manuell begäran gick inte';end if;
    update zeus_modellanslutning_prov set lease_until=now()-interval '1 second' where id=p;
    perform zeus_modellanslutning_koa();
    if (select status from zeus_modellanslutningar where id=c)<>'reconcile' then raise exception '273 schemat missade utgånget prov utan nytt anrop';end if;
    if zeus_modellanslutning_claim(c) is not null or (select status from zeus_modellanslutningar where id=c)<>'reconcile' then
      raise exception '273 utgånget prov återtogs';end if;
    if not zeus_modellanslutning_avstamd(c) then raise exception '273 bevisat osänt prov gick inte att stämma av';end if;
    if zeus_modellanslutning_gate(w,'anthropic','untracked-sibling-model')->>'status'<>'reconcile' then
      raise exception '273 delad osäker anslutning doldes för reservvägen';end if;
    begin
      perform zeus_modellanslutning_uppdrag_starta(gen_random_uuid(),gen_random_uuid(),gen_random_uuid(),123);
      raise exception '273 obundet molnuppdrag släpptes';
    exception when others then
      if sqlerrm='273 obundet molnuppdrag släpptes' or sqlerrm not like '%unik reserverad molnkörning%' then raise;end if;
    end;
    -- One safe connection incident can authorize several active tasks, never another workspace.
    select last_anrop_id into f from zeus_modellanslutningar where id=c;
    update zeus_modellanslutningar set status='unavailable',reason='quota' where id=c;
    perform set_config('request.jwt.claims','',true);
    m2:='selftest-273-'||gen_random_uuid()::text;
    insert into zeus_model_prices select (jsonb_populate_record(null::zeus_model_prices,
      to_jsonb(mp)||jsonb_build_object('model',m2))).* from zeus_model_prices mp where provider='anthropic' and model=m;
    insert into zeus_routing(klass,ordning,provider,model)
      select 'klassa',max(ordning)+1,'anthropic',m2 from zeus_routing where klass='klassa';
    insert into zeus_modell_godkannande(klass,provider,model,godkand,klarade,totalt)
      values('klassa','anthropic',m2,true,1,1);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256)
      values(w,'klassa','anthropic',m2,'reserverad',0.01,gen_random_uuid()::text,'selftest',gv.version,gv.sha256) returning id into l;
    update zeus_vaxel_log set status='klar',kostnad_sek=0.001,tokens_in=2,tokens_out=2 where id=l;
    if not (zeus_modellanslutning_kandidat(w2,'anthropic',m2,'klassa')->>'allowed')::boolean then
      raise exception '273 verifierad rollförmåga kunde inte användas i ny behörig arbetsyta';end if;
    for idx in 1..2 loop
      insert into agent_tasks(goal,workspace_id,status,styrkontrakt_version,styrkontrakt_sha256) values('[TEXTLÄGE] 273 isolerat reservprov',w,'running',gv.version,gv.sha256) returning id into tt;
      target_ids:=array_append(target_ids,tt);
      insert into zeus_arende(klass,kalla,signatur,rubrik,beskrivning,nasta_atgard)
        values('incident','selftest',gen_random_uuid()::text,'273 prov','273 prov utan externa anrop','Kontrollera reserv') returning id into ar;
      insert into zeus_utredning(arende_id,forsok,task_id,leverantor,modell,tak_sek)
        values(ar,1,tt,'anthropic',m,1);
      r:=zeus_modellanslutning_reserv(tt,'klassa',f);
      if r->>'model' is distinct from m2 then raise exception '273 separat uppdrag fick inte verifierad reserv: %',r;end if;
      if zeus_modellanslutning_reserv(tt,'klassa',f)->>'model' is distinct from m2 then raise exception '273 reservreplay ändrade beslut';end if;
    end loop;
    if (select count(*) from zeus_modellanslutning_byten where failed_anrop_id=f)<>2 then raise exception '273 incident kunde inte delas mellan uppdrag';end if;
    update zeus_modellanslutningar set blocked_step='Reservövertagande ännu inte verifierat' where id=c;
    r:=zeus_modellanslutning_kortarbete(c);
    if (r->>'unconfirmed_active_count')::int<>2 or r->>'fallback_work_status' is not null then
      raise exception '273 modellval presenterades som fortsatt arbete';end if;
    for idx in 1..2 loop
      insert into zeus_vaxel_log(workspace_id,task_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256)
        values(w,target_ids[idx],'klassa','anthropic',m2,'reserverad',0.01,gen_random_uuid()::text,'selftest',gv.version,gv.sha256) returning id into l;
      update zeus_vaxel_log set status='klar',kostnad_sek=0.001,tokens_in=2,tokens_out=2 where id=l;
      r:=zeus_modellanslutning_kortarbete(c);
      if (r->>'unconfirmed_active_count')::int<>2-idx or r->>'fallback_work_status'<>'running'
        or (idx=1 and r->>'blocked_step' is null) or (idx=2 and r->>'blocked_step' is not null) then
        raise exception '273 kortet räknade inte verkligt reservövertagande: %',r;end if;
    end loop;

    insert into agent_tasks(goal,workspace_id,status,styrkontrakt_version,styrkontrakt_sha256)
      select '[TEXTLÄGE] 273 annan arbetsyta',id,'running',gv.version,gv.sha256 from zeus_workspaces where slug='zeus' returning id into tt;
    begin
      perform zeus_modellanslutning_reserv(tt,'klassa',f);raise exception '273 annan arbetsyta tilläts';
    exception when others then
      if sqlerrm='273 annan arbetsyta tilläts' or sqlerrm not like '%säkert avvisat%' then raise;end if;
    end;
    insert into zeus_vaxel_log(workspace_id,task_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256)
      values(w,target_ids[1],'klassa','anthropic',m2,'reserverad',0.01,gen_random_uuid()::text,'selftest',gv.version,gv.sha256) returning id into l;
    if zeus_modellanslutning_reserv(target_ids[1],'klassa',f) is not null then raise exception '273 aktiv reservation tillät nytt reservbeslut';end if;
    if (zeus_modellanslutning_opgate(w,target_ids[1],null)->>'allowed')::boolean
      or (zeus_modellanslutning_opgate(w,null,(select idempotency_key from zeus_vaxel_log where id=l))->>'allowed')::boolean
      or (zeus_modellanslutning_opgate(w,null,null)->>'allowed')::boolean
      or not (zeus_modellanslutning_opgate(w,target_ids[2],gen_random_uuid()::text)->>'allowed')::boolean then
      raise exception '273 osäkerhet följde inte samma logiska operation';end if;
    update zeus_vaxel_log set status='fel',kostnad_sek=0,fel='selftest: HTTP 429' where id=l;
    -- An unrelated task can use another verified connection without releasing the old reservation.
    perform set_config('request.jwt.claims','',true);
    update zeus_workspaces set tillatna_leverantorer=array['anthropic','moonshot'] where id=w;
    update zeus_providers set aktiv=true where id='moonshot';
    m3:='selftest-273-'||gen_random_uuid()::text;
    insert into zeus_model_prices select (jsonb_populate_record(null::zeus_model_prices,
      to_jsonb(mp)||jsonb_build_object('provider','moonshot','model',m3))).* from zeus_model_prices mp where provider='anthropic' and model=m;
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
    perform zeus_secret_save('moonshot','273 test','synthetic-never-used-273',array[ws_slug]);
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    insert into agent_tasks(goal,workspace_id,status,styrkontrakt_version,styrkontrakt_sha256)
      values('[TEXTLÄGE] 273 pågående ursprungsoperation',w,'running',gv.version,gv.sha256) returning id into origin_task;
    insert into zeus_vaxel_log(workspace_id,task_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256)
      values(w,origin_task,'klassa','moonshot',m3,'reserverad',0.01,gen_random_uuid()::text,'selftest',gv.version,gv.sha256) returning id into uncertain_log;
    update zeus_vaxel_log set status='osaker' where id=uncertain_log;
    perform zeus_modellanslutning_rapport(uncertain_log,'unknown');
    insert into agent_tasks(goal,workspace_id,status,styrkontrakt_version,styrkontrakt_sha256)
      values('[TEXTLÄGE] 273 oberoende ny operation',w,'running',gv.version,gv.sha256) returning id into tt;
    insert into zeus_arende(klass,kalla,signatur,rubrik,beskrivning,nasta_atgard)
      values('incident','selftest',gen_random_uuid()::text,'273 prov','273 prov utan externa anrop','Kontrollera reserv') returning id into ar;
    insert into zeus_utredning(arende_id,forsok,task_id,leverantor,modell,tak_sek) values(ar,1,tt,'moonshot',m3,1);
    r:=zeus_modellanslutning_reserv(tt,'klassa',uncertain_log);
    if r->>'model' is distinct from m2 or (zeus_modellanslutning_opgate(w,origin_task)->>'allowed')::boolean
      or (select status from zeus_vaxel_log where id=uncertain_log)<>'osaker'
      or (select kostnad_sek from zeus_vaxel_log where id=uncertain_log)<>0.01 then
      raise exception '273 annan operation stoppades eller dess gamla reservation ändrades';end if;
    update agent_tasks set status='completed' where id=any(target_ids);
    r:=zeus_modellanslutning_kortarbete(c);
    if r->>'fallback_work_status'<>'completed' or r->'affected_tasks'->0->>'status'<>'completed' then
      raise exception '273 avslutat reservuppdrag presenterades som pågående';end if;
    update zeus_modellanslutningar set status='ready_to_probe',manual_probe=true,next_probe_at=now() where id=c;
    r:=zeus_modellanslutning_claim(c);p:=(r->>'probe_id')::uuid;
    insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256)
      values(w,'klassa','anthropic',m,'reserverad',0.01,'connection-probe:'||p,'selftest',gv.version,gv.sha256) returning id into l;
    update zeus_vaxel_log set status='fel',kostnad_sek=0,fel='availability_stopped_before_transport' where id=l;
    if not (zeus_modellanslutning_avbryt(p,'route_removed')->>'unsent')::boolean then
      raise exception '273 bevisat stopp före transport lämnades osäkert';end if;
    -- A lost runner after reservation is not inferred unsent and cannot spend again.
    update zeus_modellanslutningar set status='ready_to_probe',manual_probe=true,next_probe_at=now() where id=c;
    r:=zeus_modellanslutning_claim(c);p:=(r->>'probe_id')::uuid;
    insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256)
      values(w,'klassa','anthropic',m,'reserverad',0.01,'connection-probe:'||p,'selftest',gv.version,gv.sha256) returning id into l;
    perform zeus_modellanslutning_prov_starta(p,l);
    update zeus_modellanslutning_prov set lease_until=now()-interval '1 second' where id=p;
    perform zeus_modellanslutning_koa();
    if (select status from zeus_modellanslutningar where id=c)<>'reconcile' or zeus_modellanslutning_avstamd(c)
      or zeus_modellanslutning_claim(c) is not null then raise exception '273 förlorad verkställighet blev återanropbar';end if;
    update zeus_vaxel_log set status='fel',kostnad_sek=0,fel='selftest: HTTP 429' where id=l;
    if not zeus_modellanslutning_avstamd(c) then raise exception '273 avstämt transportprov förblev låst';end if;
    -- A new incident after proven recovery starts a new temporary sequence, not a new daily quota.
    n:=(select count(*) from zeus_modellanslutning_prov where connection_id=c);
    update zeus_modellanslutningar set status='available',temporary_attempts=3,detected_at=now()-interval '1 day',
      owner_reset_at=now()+interval '2 days',owner_reason='credits' where id=c;
    insert into zeus_vaxel_log(workspace_id,klass,provider,model,status,kostnad_sek,idempotency_key,exekverare,styrkontrakt_version,styrkontrakt_sha256)
      values(w,'klassa','anthropic',m,'reserverad',0.01,gen_random_uuid()::text,'selftest',gv.version,gv.sha256) returning id into l;
    update zeus_vaxel_log set status='fel',kostnad_sek=0,fel='selftest: HTTP 503' where id=l;
    perform zeus_modellanslutning_rapport(l,'temporary');
    if exists(select 1 from zeus_modellanslutningar where id=c and (temporary_attempts<>0 or detected_at<>now()
      or owner_reset_at is not null or owner_reason is not null or next_probe_at<>now()+interval '5 minutes'))
      or (select count(*) from zeus_modellanslutning_prov where connection_id=c)<>n then
      raise exception '273 nytt fel återanvände gammal återställning eller raderade dygnshistorik';end if;
    update zeus_modellanslutningar set temporary_attempts=2 where id=c;
    perform zeus_modellanslutning_rapport(l,'temporary');
    if (select temporary_attempts from zeus_modellanslutningar where id=c)<>2 then raise exception '273 samma incident nollställde försöken';end if;
    -- Rotation changes the value in place: id/group alone cannot identify the credential version.
    update zeus_modellanslutningar set status='ready_to_probe',manual_probe=true,next_probe_at=now() where id=c;
    r:=zeus_modellanslutning_claim(c);p:=(r->>'probe_id')::uuid;
    perform set_config('zeus.secret_fn','1',true);
    update zeus_secrets set nyckel_satt_den=nyckel_satt_den+interval '1 second' where id=s.id;
    perform set_config('zeus.secret_fn','',true);
    if zeus_modellanslutning_nyckel_gallande(c) or (zeus_modellanslutning_gate(w,'anthropic',m,p)->>'allowed')::boolean then
      raise exception '273 nyckelrotation med samma id återanvände gammalt bevis';end if;
    begin perform zeus_modellanslutning_prov_las(p);raise exception '273 gammalt prov överlevde nyckelrotation';
    exception when others then if sqlerrm='273 gammalt prov överlevde nyckelrotation' or sqlerrm not like '%inte aktivt%' then raise;end if;end;
    update zeus_modellanslutning_prov set lease_until=now()-interval '1 second' where id=p;
    perform zeus_modellanslutning_koa();
    if not zeus_modellanslutning_avstamd(c) then raise exception '273 osänt gammalt nyckelprov gick inte att stämma av';end if;
    update zeus_modellanslutningar set status='available',secret_id=gen_random_uuid() where id=c;
    if (zeus_modellanslutning_gate(w,'anthropic',m)->>'allowed')::boolean then raise exception '273 nyckelbyte återanvände gammalt bevis';end if;
    perform set_config('request.jwt.claims','{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
    if session_user::text='authenticator' then
      update zeus_modellanslutningar set status='unavailable',reason='credits',secret_id=s.id where id=c;
      n:=(select version from zeus_modellanslutningar where id=c);
      if zeus_modellanslutning_atgard(c,'reset_at',n,gen_random_uuid(),null,now()-interval '1 second')->>'reason'<>'reset_in_past'
        or zeus_modellanslutning_atgard(c,'reason',n,gen_random_uuid(),'invalid')->>'reason'<>'invalid'
        or (select version from zeus_modellanslutningar where id=c)<>n then
        raise exception '273 ogiltig ägaråtgärd saknade entydigt oförändrat kvitto';end if;
      p:=gen_random_uuid();r:=zeus_modellanslutning_atgard(c,'refilled',n,p,null,null,123);
      if r->>'accepted'<>'true' or zeus_modellanslutning_atgard(c,'refilled',n,p,null,null,123) is distinct from r or
        (select status from zeus_modellanslutningar where id=c)<>'ready_to_probe' or not zeus_modellanslutning_nyckel_gallande(c) then raise exception '273 påfyllning, ny nyckelbindning eller idempotens';end if;
      if zeus_modellanslutning_atgard(c,'probe_now',n,gen_random_uuid())->>'reason'<>'stale_version' then raise exception '273 gammal version släpptes';end if;
      n:=(select version from zeus_modellanslutningar where id=c);
      perform zeus_modellanslutning_atgard(c,'pause',n,gen_random_uuid());
      n:=(select version from zeus_modellanslutningar where id=c);
      if zeus_modellanslutning_atgard(c,'probe_now',n,gen_random_uuid())->>'reason'<>'paused' then raise exception '273 paus kringgicks';end if;
    else
      begin perform zeus_modellanslutningar_lista();raise exception '273 falsk ägarsession';
      exception when others then if sqlerrm='273 falsk ägarsession' or sqlerrm not like '%bara ägaren%' then raise;end if;end;
    end if;
    raise exception '273_test_rollback';
  exception when others then
    if sqlerrm<>'273_test_rollback' then
      get stacked diagnostics error_context=PG_EXCEPTION_CONTEXT;
      msg:=sqlerrm||E'\n'||left(error_context,12000);
    end if;
  end;
  test:='atomisk claim, kvot, slutkvitto, idempotens, paus, nyckelbyte och osäkerhet';ok:=msg is null;detalj:=coalesce(msg,'ok');return next;
end $$;
revoke all on function zeus_selftest_modellanslutning_273() from public,anon,authenticated;
grant execute on function zeus_selftest_modellanslutning_273() to service_role;

-- Used for an unlocked cascade as well: the second model is not merely a catalog entry.
create or replace function zeus_modellanslutning_kandidat(p_workspace uuid,p_provider text,p_model text,p_klass text,p_task uuid default null)
returns jsonb language plpgsql security definer set search_path=public as $$
declare eligible boolean;o zeus_byggorder;
begin
  perform zeus_modellanslutning_service();
  select exists(select 1 from zeus_modell_godkannande g
    join zeus_model_prices_idag mp on mp.provider=g.provider and mp.model=g.model and mp.aktiv
    join zeus_providers p on p.id=g.provider and p.aktiv
    join zeus_workspaces w on w.id=p_workspace and w.status='aktiv' and w.vaxel_pa and g.provider=any(w.tillatna_leverantorer)
    where g.klass=p_klass and g.provider=p_provider and g.model=p_model and g.godkand
      and p_provider=any(zeus_vaxel_implementerade()) and mp.sek_per_mtok_in is not null and mp.sek_per_mtok_out is not null
      and exists(select 1 from zeus_routing where klass=p_klass and provider=p_provider and model=p_model)
      and exists(select 1 from zeus_vaxel_log l where l.klass=p_klass and l.provider=p_provider
        and l.model=p_model and l.status='klar' and l.kostnad_sek is not null and l.tokens_out>0)) into eligible;
  if p_klass='granska' then
    select * into o from zeus_byggorder where task_id=p_task and status='granskas';
    eligible:=eligible and o.id is not null and o.head_sha is not null and o.bygg_leverantor is not null
      and zeus_modellanslutning_familj(o.bygg_leverantor)<>zeus_modellanslutning_familj(p_provider);
  end if;
  if p_task is not null and not exists(select 1 from agent_tasks where id=p_task and workspace_id=p_workspace) then eligible:=false;end if;
  return jsonb_build_object('allowed',coalesce(eligible,false));
end $$;
revoke all on function zeus_modellanslutning_kandidat(uuid,text,text,text,uuid) from public,anon,authenticated;
grant execute on function zeus_modellanslutning_kandidat(uuid,text,text,text,uuid) to service_role;

-- The existing cloud queue owns runner reservations and final accounting. No separate paid cron runner.
create table zeus_modellanslutning_uppdrag (
  task_id uuid primary key references agent_tasks(id),created_at timestamptz not null default now(),
  korning_id uuid unique,worker_id uuid,github_run_id bigint,started_at timestamptz
);
alter table zeus_modellanslutning_uppdrag enable row level security;
revoke all on zeus_modellanslutning_uppdrag from public,anon,authenticated,service_role;

create or replace function zeus_uppdrag_kravd_formaga(p_source text,p_bygge boolean)
returns text language sql immutable set search_path=public as $$
  select case when p_source is not distinct from 'modellanslutning_aterprov' then 'modellanslutning_aterprov'
    when p_source is not distinct from 'ide_underlag' then 'ide_underlag' when coalesce(p_bygge,false) then 'bygge' end
$$;

create or replace function zeus_modellanslutning_task_guard()
returns trigger language plpgsql security definer set search_path=public as $$
begin
  if tg_op='INSERT' and new.source='modellanslutning_aterprov' and coalesce(current_setting('zeus.modellanslutning_fn',true),'')<>'1' then
    raise exception 'zeus_spärr: kontrolluppdrag skapas bara av molnschemat';end if;
  if tg_op='UPDATE' and (old.source='modellanslutning_aterprov' or new.source='modellanslutning_aterprov') and
    (new.id,new.source,new.goal,new.workspace_id) is distinct from(old.id,old.source,old.goal,old.workspace_id) then
    raise exception 'zeus_spärr: kontrolluppdragets identitet och innehåll är fasta';end if;
  return new;
end $$;
revoke all on function zeus_modellanslutning_task_guard() from public,anon,authenticated,service_role;
create trigger zeus_modellanslutning_task_guard before insert or update on agent_tasks
  for each row execute function zeus_modellanslutning_task_guard();

create or replace function zeus_modellanslutning_koa()
returns uuid language plpgsql security definer set search_path=public as $$
declare t uuid;ws uuid;old_flag text;
begin
  if not pg_try_advisory_xact_lock(273,273) then return null;end if;
  perform zeus_modellanslutning_utgangna();
  if not coalesce((zeus_installning('vaxel.connection_recovery.v1')#>>'{}')::boolean,false) then return null;end if;
  if coalesce((zeus_installning('nodstopp')#>>'{}')::boolean,false) then return null;end if;
  if not exists(select 1 from agent_workers where name='zeus-cloud' and enabled and 'modellanslutning_aterprov'=any(capabilities)) then return null;end if;
  if exists(select 1 from zeus_modellanslutning_uppdrag b join agent_tasks queued_task on queued_task.id=b.task_id
    where queued_task.status in ('pending','claimed','running','waiting_approval') or b.created_at>now()-interval '5 minutes') then return null;end if;
  if not exists(select 1 from zeus_modellanslutningar c join zeus_workspaces w on w.id=c.workspace_id and w.status='aktiv' and w.vaxel_pa
    join zeus_providers pr on pr.id=c.provider and pr.aktiv
    join zeus_model_prices mp on mp.provider=c.provider and mp.model=c.model and mp.aktiv
    where c.status in ('unavailable','ready_to_probe') and c.next_probe_at<=now() and c.provider=any(w.tillatna_leverantorer)
      and zeus_modellanslutning_nyckel_gallande(c.id) and zeus_modellanslutning_prov_tillaten(c.id)
      and not exists(select 1 from zeus_modellanslutning_prov p where p.connection_id=c.id and p.status in ('claimed','transport','reconcile'))
      and not exists(select 1 from zeus_modellanslutningar x where x.secret_group=c.secret_group and x.status in ('paused','reconcile'))) then return null;end if;
  select id into ws from zeus_workspaces where slug='zeus' and status='aktiv' and vaxel_pa;
  if ws is null then return null;end if;
  old_flag:=coalesce(current_setting('zeus.modellanslutning_fn',true),'');perform set_config('zeus.modellanslutning_fn','1',true);
  insert into agent_tasks(goal,workspace_id,source)
    values('[TEXTLÄGE] Begränsad deterministisk kontroll av anslutningar som är redo att provas. Inga kunduppdrag körs om.',ws,'modellanslutning_aterprov') returning id into t;
  insert into zeus_modellanslutning_uppdrag(task_id) values(t);
  perform set_config('zeus.modellanslutning_fn',old_flag,true);
  return t;
end $$;
revoke all on function zeus_modellanslutning_koa() from public,anon,authenticated,service_role;

create or replace function zeus_modellanslutning_uppdrag_starta(p_task uuid,p_worker uuid,p_korning uuid,p_github_run_id bigint)
returns boolean language plpgsql security definer set search_path=public as $$
declare b zeus_modellanslutning_uppdrag;
begin
  perform zeus_modellanslutning_service();
  select * into b from zeus_modellanslutning_uppdrag where task_id=p_task for update;
  if b.task_id is null or b.started_at is not null or p_github_run_id is null or p_github_run_id<=0 or
    not exists(select 1 from agent_tasks t join agent_workers w on w.id=t.claimed_by
      where t.id=p_task and t.source='modellanslutning_aterprov' and t.status in ('claimed','running')
      and w.id=p_worker and w.name='zeus-cloud' and w.enabled and 'modellanslutning_aterprov'=any(w.capabilities)) or
    not exists(select 1 from zeus_moln_korningar k where k.id=p_korning and k.task_id=p_task
      and k.status='startad' and k.github_run_id=p_github_run_id) then
    raise exception 'zeus_spärr: kontrolluppdraget saknar unik reserverad molnkörning';end if;
  update zeus_modellanslutning_uppdrag set started_at=now(),worker_id=p_worker,korning_id=p_korning,github_run_id=p_github_run_id where task_id=p_task;
  return true;
end $$;
revoke all on function zeus_modellanslutning_uppdrag_starta(uuid,uuid,uuid,bigint) from public,anon,authenticated;
grant execute on function zeus_modellanslutning_uppdrag_starta(uuid,uuid,uuid,bigint) to service_role;
select cron.schedule('zeus-modellanslutning-aterprov','* * * * *','select public.zeus_modellanslutning_koa()');
