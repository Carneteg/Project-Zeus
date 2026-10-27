-- 168: PostgreSQL-owned one-time delivery receipts for bounded Kain coding work.
--
-- The hash chain below is only tamper evidence. Authority comes from the
-- locked replay row, the current Kain fence/attempt and the atomic transition
-- that also completes the job. This migration starts no model or workflow and
-- is not installed in production by this change.

create or replace function public.zeus_kain_delivery_installationskrav_168()
returns void language plpgsql security definer set search_path = public as $$
begin
  if to_regclass('public.kain_uppdrag') is null
     or to_regprocedure('public.kain_minneskontroll(uuid,uuid,text,bigint)') is null
     or to_regprocedure('public.kain_slutfor(uuid,uuid,text,bigint,text,jsonb,text,integer,integer,numeric)') is null
     or not exists (
       select 1 from information_schema.columns
        where table_schema='public' and table_name='kain_uppdrag'
          and column_name='fence' and data_type='bigint'
     )
     or not exists (
       select 1 from information_schema.columns
        where table_schema='public' and table_name='kain_uppdrag'
          and column_name='task_id'
     ) then
    raise exception '168 kräver Kains fencing och centrala budgetbindning (151/154/166)';
  end if;
  if to_regclass('public.zeus_vaxel_log') is null
     or to_regprocedure('public.zeus_vaxel_update_guard()') is null
     or to_regprocedure('public.zeus_v5_dispatch_reservera(text,uuid,text,text,text,text,numeric,integer,text,text,timestamptz)') is null then
    raise exception '168 kräver den granskade kedjan 163--167';
  end if;
end $$;

select public.zeus_kain_delivery_installationskrav_168();

create table public.kain_delivery_replay (
  id uuid primary key default gen_random_uuid(),
  job_id uuid not null references public.kain_uppdrag(id) on delete restrict,
  workspace_id uuid not null references public.zeus_workspaces(id) on delete restrict,
  task_id uuid not null references public.agent_tasks(id) on delete restrict,
  token_id uuid not null references public.kain_tokens(id) on delete restrict,
  claimed_by text not null check (claimed_by ~ '^[a-zA-Z0-9._-]{1,64}$'),
  fence bigint not null check (fence between 1 and 9007199254740991),
  attempt integer not null check (attempt between 1 and 10),
  agent_profile text not null check (agent_profile ~ '^[a-z0-9][a-z0-9-]{0,39}$'),
  payload_sha256 text not null check (payload_sha256 ~ '^[0-9a-f]{64}$'),
  acceptance_sha256 text not null check (acceptance_sha256 ~ '^[0-9a-f]{64}$'),
  base_commit text not null check (base_commit ~ '^[0-9a-f]{40}$'),
  base_tree text not null check (base_tree ~ '^[0-9a-f]{40}$'),
  vaxel_log_id uuid not null unique references public.zeus_vaxel_log(id) on delete restrict,
  vaxel_binding_sha256 text not null check (vaxel_binding_sha256 ~ '^[0-9a-f]{64}$'),
  verifier_id text not null check (verifier_id ~ '^[a-z0-9][a-z0-9._-]{0,63}$'),
  verifier_sha256 text not null check (verifier_sha256 ~ '^[0-9a-f]{64}$'),
  verifier_profile text not null check (verifier_profile ~ '^[a-z0-9][a-z0-9._-]{0,63}$'),
  verifier_profile_sha256 text not null check (verifier_profile_sha256 ~ '^[0-9a-f]{64}$'),
  state text not null default 'reserved' check (state in ('reserved','completed')),
  result_manifest_sha256 text check (result_manifest_sha256 is null or result_manifest_sha256 ~ '^[0-9a-f]{64}$'),
  verifier_receipt_sha256 text check (verifier_receipt_sha256 is null or verifier_receipt_sha256 ~ '^[0-9a-f]{64}$'),
  verifier_receipt jsonb check (verifier_receipt is null or octet_length(verifier_receipt::text) <= 262144),
  reserved_at timestamptz not null default clock_timestamp(),
  completed_at timestamptz,
  unique(job_id),
  unique(job_id, fence, attempt),
  check (
    (state='reserved' and result_manifest_sha256 is null
                      and verifier_receipt_sha256 is null
                      and verifier_receipt is null and completed_at is null)
    or
    (state='completed' and result_manifest_sha256 is not null
                       and verifier_receipt_sha256 is not null
                       and verifier_receipt is not null and completed_at is not null)
  )
);

comment on table public.kain_delivery_replay is
  'Authoritative one-time Kain delivery ledger. A locked reserved row may transition to completed exactly once (168).';

create table public.kain_delivery_replay_audit (
  id bigint generated always as identity primary key,
  replay_id uuid not null references public.kain_delivery_replay(id) on delete restrict,
  event text not null check (event in ('reserved','completed')),
  evidence_sha256 text not null check (evidence_sha256 ~ '^[0-9a-f]{64}$'),
  previous_hash text not null check (previous_hash ~ '^[0-9a-f]{64}$'),
  entry_hash text not null unique check (entry_hash ~ '^[0-9a-f]{64}$'),
  created_at timestamptz not null,
  unique(replay_id, event)
);

comment on table public.kain_delivery_replay_audit is
  'Append-only hash chain for tamper detection only; never an authorization source (168).';

create table public.kain_delivery_complete_context (
  replay_id uuid primary key references public.kain_delivery_replay(id) on delete cascade,
  job_id uuid not null,
  fence bigint not null,
  attempt integer not null,
  backend_pid integer not null,
  transaction_id bigint not null
);

alter table public.kain_delivery_replay enable row level security;
alter table public.kain_delivery_replay_audit enable row level security;
alter table public.kain_delivery_complete_context enable row level security;
revoke all on table public.kain_delivery_replay,
  public.kain_delivery_replay_audit,
  public.kain_delivery_complete_context
  from public, anon, authenticated, service_role;
revoke all on sequence public.kain_delivery_replay_audit_id_seq
  from public, anon, authenticated, service_role;

create or replace function public.kain_delivery_replay_guard_168()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op='TRUNCATE' or tg_op='DELETE' then
    raise exception 'kain_spärr: replayledgern raderas inte';
  end if;
  if coalesce(current_setting('zeus.kain_delivery_fn',true),'') <> '1' then
    raise exception 'kain_spärr: replayledgern ändras bara atomiskt av leveransporten';
  end if;
  if tg_op='UPDATE' then
    if old.state <> 'reserved' or new.state <> 'completed'
       or (new.id,new.job_id,new.workspace_id,new.task_id,new.token_id,new.claimed_by,
           new.fence,new.attempt,new.agent_profile,new.payload_sha256,new.acceptance_sha256,
           new.base_commit,new.base_tree,new.vaxel_log_id,new.vaxel_binding_sha256,
           new.verifier_id,new.verifier_sha256,new.verifier_profile,new.verifier_profile_sha256,
           new.reserved_at)
          is distinct from
          (old.id,old.job_id,old.workspace_id,old.task_id,old.token_id,old.claimed_by,
           old.fence,old.attempt,old.agent_profile,old.payload_sha256,old.acceptance_sha256,
           old.base_commit,old.base_tree,old.vaxel_log_id,old.vaxel_binding_sha256,
           old.verifier_id,old.verifier_sha256,old.verifier_profile,old.verifier_profile_sha256,
           old.reserved_at) then
      raise exception 'kain_spärr: replaybindningen är oföränderlig';
    end if;
  end if;
  return new;
end $$;

create trigger kain_delivery_replay_guard_168
before insert or update or delete on public.kain_delivery_replay
for each row execute function public.kain_delivery_replay_guard_168();
create trigger kain_delivery_replay_truncate_guard_168
before truncate on public.kain_delivery_replay
for each statement execute function public.kain_delivery_replay_guard_168();

create or replace function public.kain_delivery_audit_guard_168()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op <> 'INSERT' then
    raise exception 'kain_spärr: leveransaudit är append-only';
  end if;
  if coalesce(current_setting('zeus.kain_delivery_audit_fn',true),'') <> '1' then
    raise exception 'kain_spärr: leveransaudit skrivs bara av replayledgern';
  end if;
  return new;
end $$;

create trigger kain_delivery_audit_guard_168
before insert or update or delete on public.kain_delivery_replay_audit
for each row execute function public.kain_delivery_audit_guard_168();
create trigger kain_delivery_audit_truncate_guard_168
before truncate on public.kain_delivery_replay_audit
for each statement execute function public.kain_delivery_audit_guard_168();

create or replace function public.kain_delivery_audit_append_168(
  p_replay_id uuid, p_event text, p_evidence_sha256 text
) returns text language plpgsql security definer set search_path = public as $$
declare
  v_previous text;
  v_created_at timestamptz := clock_timestamp();
  v_hash text;
begin
  if p_event not in ('reserved','completed')
     or p_evidence_sha256 !~ '^[0-9a-f]{64}$' then
    raise exception 'kain_spärr: ogiltig leveransaudit';
  end if;
  perform pg_advisory_xact_lock(168, 168);
  select entry_hash into v_previous
    from public.kain_delivery_replay_audit order by id desc limit 1;
  v_previous := coalesce(v_previous, repeat('0',64));
  v_hash := encode(sha256(convert_to(
    v_previous || '|' || p_replay_id::text || '|' || p_event || '|' ||
    p_evidence_sha256 || '|' ||
    to_char(v_created_at at time zone 'UTC','YYYY-MM-DD"T"HH24:MI:SS.US'),
    'UTF8')), 'hex');
  perform set_config('zeus.kain_delivery_audit_fn','1',true);
  insert into public.kain_delivery_replay_audit
    (replay_id,event,evidence_sha256,previous_hash,entry_hash,created_at)
  values (p_replay_id,p_event,p_evidence_sha256,v_previous,v_hash,v_created_at);
  perform set_config('zeus.kain_delivery_audit_fn','',true);
  return v_hash;
end $$;

create or replace function public.kain_delivery_vaxel_binding_168(p_log public.zeus_vaxel_log)
returns text language sql immutable set search_path = public as $$
  select encode(sha256(convert_to(
    p_log.id::text || '|' || p_log.workspace_id::text || '|' || coalesce(p_log.task_id::text,'') || '|' ||
    p_log.provider || '|' || p_log.model || '|' || p_log.steg::text || '|' ||
    coalesce(p_log.idempotency_key,'') || '|' || coalesce(p_log.styrkontrakt_version,'') || '|' ||
    coalesce(p_log.styrkontrakt_sha256,''), 'UTF8')), 'hex')
$$;

create or replace function public.kain_delivery_reservera_168(
  p_token uuid, p_job_id uuid, p_instance text, p_fence bigint, p_attempt integer,
  p_base_commit text, p_base_tree text, p_acceptance_sha256 text,
  p_vaxel_log_id uuid, p_verifier_id text, p_verifier_sha256 text,
  p_verifier_profile text, p_verifier_profile_sha256 text
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_job public.kain_uppdrag;
  v_task public.agent_tasks;
  v_reservation public.zeus_uppdrag_reservation;
  v_log public.zeus_vaxel_log;
  v_row public.kain_delivery_replay;
  v_payload_sha text;
  v_vaxel_sha text;
begin
  if public.zeus_request_role() not in ('service_role','') then
    raise exception 'kain_spärr: bara den betrodda Kain-porten reserverar leveranser';
  end if;
  v_job := public.kain_minneskontroll(p_token,p_job_id,p_instance,p_fence);
  if v_job.status not in ('claimed','running') or v_job.attempts is distinct from p_attempt then
    raise exception 'kain_spärr: leveransbindningen gäller fel försök';
  end if;
  if v_job.task_id is null then
    raise exception 'kain_spärr: leveransen saknar central task-bindning';
  end if;
  -- Lock the complete central lifecycle before the replay row becomes visible.
  -- NOWAIT keeps an inverted or unexpected external lock order fail-closed
  -- instead of allowing an unbounded coordination wait.
  select * into v_task from public.agent_tasks
   where id=v_job.task_id for update nowait;
  if not found or v_task.workspace_id is distinct from v_job.workspace_id
     or v_task.status not in ('claimed','running')
     or v_task.kostnadsvag is distinct from 'direkt' then
    raise exception 'kain_spärr: centralt uppdrag är inte aktivt eller korrekt bundet';
  end if;
  select * into v_reservation from public.zeus_uppdrag_reservation
   where task_id=v_job.task_id for update nowait;
  if not found or v_reservation.status <> 'reserverad' then
    raise exception 'kain_spärr: central budgetreservation är inte aktiv';
  end if;
  if p_base_commit !~ '^[0-9a-f]{40}$' or p_base_tree !~ '^[0-9a-f]{40}$'
     or p_acceptance_sha256 !~ '^[0-9a-f]{64}$'
     or p_verifier_id !~ '^[a-z0-9][a-z0-9._-]{0,63}$'
     or p_verifier_sha256 !~ '^[0-9a-f]{64}$'
     or p_verifier_profile !~ '^[a-z0-9][a-z0-9._-]{0,63}$'
     or p_verifier_profile_sha256 !~ '^[0-9a-f]{64}$' then
    raise exception 'kain_spärr: leveransens bas, acceptans eller verifierarprofil är ogiltig';
  end if;
  select * into v_log from public.zeus_vaxel_log where id=p_vaxel_log_id for update;
  if not found or v_log.status <> 'reserverad' or v_log.task_id is not null
     or v_log.workspace_id is distinct from v_job.workspace_id
     or v_log.idempotency_key is distinct from
        ('kain-delivery:'||v_job.id::text||':'||p_fence::text||':'||p_attempt::text) then
    raise exception 'kain_spärr: Växelreservationen saknas eller har fel jobb/fence/attempt';
  end if;
  if (v_task.styrkontrakt_version,v_task.styrkontrakt_sha256)
     is distinct from (v_log.styrkontrakt_version,v_log.styrkontrakt_sha256) then
    raise exception 'kain_spärr: Växelkvitto och uppdrag har olika styrkontrakt';
  end if;
  v_payload_sha := encode(sha256(convert_to(v_job.payload::text,'UTF8')),'hex');
  v_vaxel_sha := public.kain_delivery_vaxel_binding_168(v_log);
  -- A delivery effect is sticky for the whole job, not only for one lease.
  -- Serialize reservation by job so a reclaim can never open a second effect.
  perform pg_advisory_xact_lock(hashtextextended(p_job_id::text,168));
  select * into v_row from public.kain_delivery_replay
   where job_id=p_job_id for update;
  if found then
    if (v_row.fence,v_row.attempt,
        v_row.workspace_id,v_row.task_id,v_row.token_id,v_row.claimed_by,
        v_row.agent_profile,v_row.payload_sha256,v_row.acceptance_sha256,
        v_row.base_commit,v_row.base_tree,v_row.vaxel_log_id,v_row.vaxel_binding_sha256,
        v_row.verifier_id,v_row.verifier_sha256,v_row.verifier_profile,v_row.verifier_profile_sha256)
       is distinct from
       (p_fence,p_attempt,
        v_job.workspace_id,v_job.task_id,p_token,p_instance,
        v_job.agent_profile,v_payload_sha,p_acceptance_sha256,
        p_base_commit,p_base_tree,p_vaxel_log_id,v_vaxel_sha,
        p_verifier_id,p_verifier_sha256,p_verifier_profile,p_verifier_profile_sha256) then
      raise exception 'kain_spärr: leveransreservationen återanvänds med annat innehåll';
    end if;
    return jsonb_build_object('replay_id',v_row.id,'duplicate',true,'state',v_row.state,
      'payload_sha256',v_row.payload_sha256,'attempt',v_row.attempt,'fence',v_row.fence);
  end if;
  perform set_config('zeus.kain_delivery_fn','1',true);
  insert into public.kain_delivery_replay
    (job_id,workspace_id,task_id,token_id,claimed_by,fence,attempt,agent_profile,
     payload_sha256,acceptance_sha256,base_commit,base_tree,vaxel_log_id,vaxel_binding_sha256,
     verifier_id,verifier_sha256,verifier_profile,verifier_profile_sha256)
  values
    (v_job.id,v_job.workspace_id,v_job.task_id,p_token,p_instance,p_fence,p_attempt,v_job.agent_profile,
     v_payload_sha,p_acceptance_sha256,p_base_commit,p_base_tree,p_vaxel_log_id,v_vaxel_sha,
     p_verifier_id,p_verifier_sha256,p_verifier_profile,p_verifier_profile_sha256)
  returning * into v_row;
  perform set_config('zeus.kain_delivery_fn','',true);
  perform public.kain_delivery_audit_append_168(v_row.id,'reserved',
    encode(sha256(convert_to(v_row::text,'UTF8')),'hex'));
  return jsonb_build_object('replay_id',v_row.id,'duplicate',false,'state',v_row.state,
    'payload_sha256',v_row.payload_sha256,'attempt',v_row.attempt,'fence',v_row.fence);
end $$;

-- Once a replay row exists, its delivery boundary remains sticky across lease
-- expiry, release and reclaim. Heartbeats and claimed -> running remain legal;
-- every terminal/reclaim transition requires the private atomic capability.
create or replace function public.kain_delivery_completion_guard_168()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_context public.kain_delivery_complete_context;
begin
  if not exists (select 1 from public.kain_delivery_replay r where r.job_id=new.id) then
    return new;
  end if;
  if (new.fence,new.attempts,new.task_id,new.workspace_id,new.claimed_by,
      new.agent_profile,new.payload)
     is distinct from
     (old.fence,old.attempts,old.task_id,old.workspace_id,old.claimed_by,
      old.agent_profile,old.payload) then
    raise exception 'kain_spärr: en reserverad leverans får inte byta lease, försök eller bindning';
  end if;
  if new.status is not distinct from old.status then
    return new;
  end if;
  if old.status='claimed' and new.status='running' then
    return new;
  end if;
  if new.status='completed' then
    select * into v_context from public.kain_delivery_complete_context c
     where c.job_id=new.id and c.fence=new.fence and c.attempt=new.attempts
       and c.backend_pid=pg_catalog.pg_backend_pid()
       and c.transaction_id=pg_catalog.txid_current();
    if v_context.replay_id is null or not exists (
      select 1 from public.kain_delivery_replay r
       where r.id=v_context.replay_id and r.state='completed'
         and (r.job_id,r.fence,r.attempt)=(new.id,new.fence,new.attempts)
    ) then
      raise exception 'kain_spärr: leveransen måste konsumera replaykvittot atomiskt';
    end if;
    return new;
  end if;
  raise exception 'kain_spärr: reserverad leverans måste stämmas av före release, reclaim eller terminal status';
end $$;

create trigger zz_kain_delivery_completion_guard_168
before update on public.kain_uppdrag
for each row execute function public.kain_delivery_completion_guard_168();

-- Protect the centrally bound task as well. The completion capability is
-- transaction- and backend-bound and is consumed here, after the Kain row has
-- accepted the same atomic completion but before central accounting changes.
create or replace function public.kain_delivery_task_guard_168()
returns trigger language plpgsql security definer set search_path = public as $$
declare v_context public.kain_delivery_complete_context;
begin
  if not exists (select 1 from public.kain_delivery_replay r where r.task_id=old.id) then
    return new;
  end if;
  if (new.status,new.cost_sek,new.tokens_in,new.tokens_out,new.result,new.error,new.completed_at)
     is not distinct from
     (old.status,old.cost_sek,old.tokens_in,old.tokens_out,old.result,old.error,old.completed_at) then
    return new;
  end if;
  if old.status='claimed' and new.status='running'
     and (new.cost_sek,new.tokens_in,new.tokens_out,new.result,new.error,new.completed_at)
         is not distinct from
         (old.cost_sek,old.tokens_in,old.tokens_out,old.result,old.error,old.completed_at) then
    return new;
  end if;
  delete from public.kain_delivery_complete_context c
   using public.kain_delivery_replay r
   where c.replay_id=r.id and r.task_id=old.id and r.state='completed'
     and c.backend_pid=pg_catalog.pg_backend_pid()
     and c.transaction_id=pg_catalog.txid_current()
     and new.status='completed' and new.cost_sek=0
   returning c.* into v_context;
  if v_context.replay_id is null then
    raise exception 'kain_spärr: leveransens centrala uppdrag ändras bara av atomisk kvittokonsumtion';
  end if;
  return new;
end $$;

create trigger zz_kain_delivery_task_guard_168
before update on public.agent_tasks
for each row execute function public.kain_delivery_task_guard_168();

-- A direct reservation is part of the same control boundary. It may move only
-- after the replay row has completed; unknown/reserved delivery keeps the hold.
create or replace function public.kain_delivery_reservation_guard_168()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if tg_op='DELETE' then
    if exists (select 1 from public.kain_delivery_replay r
                where r.task_id=old.task_id and r.state='reserved') then
      raise exception 'kain_spärr: leveransens budgetreservation får inte tas bort';
    end if;
    return old;
  end if;
  if exists (select 1 from public.kain_delivery_replay r
              where r.task_id=new.task_id and r.state='reserved')
     and (new.status,new.belopp_sek,new.avvikelse_sek)
         is distinct from (old.status,old.belopp_sek,old.avvikelse_sek) then
    raise exception 'kain_spärr: leveransens budgetreservation hålls tills kvittot är konsumerat';
  end if;
  return new;
end $$;

create trigger zz_kain_delivery_reservation_guard_168
before update or delete on public.zeus_uppdrag_reservation
for each row execute function public.kain_delivery_reservation_guard_168();

create or replace function public.kain_delivery_slutfor_168(
  p_token uuid, p_replay_id uuid, p_job_id uuid, p_instance text,
  p_fence bigint, p_attempt integer, p_receipt jsonb, p_receipt_preimage text,
  p_result jsonb default '{}'::jsonb
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_job public.kain_uppdrag;
  v_row public.kain_delivery_replay;
  v_log public.zeus_vaxel_log;
  v_preimage jsonb;
  v_receipt_sha text;
  v_manifest_sha text;
  v_answer jsonb;
begin
  if public.zeus_request_role() not in ('service_role','') then
    raise exception 'kain_spärr: bara den betrodda Kain-porten konsumerar leveranskvitton';
  end if;
  if p_receipt is null or jsonb_typeof(p_receipt)<>'object'
     or p_receipt_preimage is null or octet_length(p_receipt_preimage)>262144
     or p_result is null or octet_length(p_result::text)>262144 then
    raise exception 'kain_spärr: verifierarkvittot eller resultatet är ogiltigt';
  end if;
  begin
    v_preimage := p_receipt_preimage::jsonb;
  exception when others then
    raise exception 'kain_spärr: verifierarkvittots preimage är inte JSON';
  end;
  v_job := public.kain_minneskontroll(p_token,p_job_id,p_instance,p_fence);
  if v_job.attempts is distinct from p_attempt then
    raise exception 'kain_spärr: verifierarkvittot gäller fel försök';
  end if;
  select * into v_row from public.kain_delivery_replay where id=p_replay_id for update;
  if not found or (v_row.job_id,v_row.fence,v_row.attempt,v_row.token_id,v_row.claimed_by)
                  is distinct from (p_job_id,p_fence,p_attempt,p_token,p_instance) then
    raise exception 'kain_spärr: replaykvittot gäller annat jobb, fence eller försök';
  end if;
  if v_row.state <> 'reserved' then
    raise exception 'kain_spärr: replaykvittot är redan konsumerat';
  end if;
  select * into v_log from public.zeus_vaxel_log where id=v_row.vaxel_log_id for update;
  if not found or v_log.status <> 'klar' or v_log.tokens_in is null or v_log.tokens_out is null
     or v_log.kostnad_sek is null or v_log.kostnad_sek::text in ('NaN','Infinity','-Infinity')
     or public.kain_delivery_vaxel_binding_168(v_log) <> v_row.vaxel_binding_sha256 then
    raise exception 'kain_spärr: Växelns effekt är okänd eller kvittot har ändrats';
  end if;
  if (select count(*) from jsonb_object_keys(p_receipt)) <> 22
     or not (p_receipt ?& array[
       'schema_version','kind','outcome','job_id','workspace_id','fence','attempt','agent_profile',
       'payload_sha256','acceptance_sha256','base_commit','base_tree','result_manifest_sha256',
       'changed_files','verifier_id','verifier_sha256','verifier_profile','verifier_profile_sha256',
       'tests','verified_at','nonce','receipt_sha256']) then
    raise exception 'kain_spärr: verifierarkvittots fält matchar inte v1';
  end if;
  v_receipt_sha := p_receipt->>'receipt_sha256';
  v_manifest_sha := p_receipt->>'result_manifest_sha256';
  if v_receipt_sha !~ '^[0-9a-f]{64}$' or v_manifest_sha !~ '^[0-9a-f]{64}$'
     or encode(sha256(convert_to(p_receipt_preimage,'UTF8')),'hex') <> v_receipt_sha
     or v_preimage is distinct from (p_receipt-'receipt_sha256') then
    raise exception 'kain_spärr: verifierarkvittots hash eller preimage är fel';
  end if;
  if (p_receipt->>'schema_version',p_receipt->>'kind',p_receipt->>'outcome',
      p_receipt->>'job_id',p_receipt->>'workspace_id',p_receipt->>'fence',p_receipt->>'attempt',
      p_receipt->>'agent_profile',p_receipt->>'payload_sha256',p_receipt->>'acceptance_sha256',
      p_receipt->>'base_commit',p_receipt->>'base_tree',p_receipt->>'verifier_id',
      p_receipt->>'verifier_sha256',p_receipt->>'verifier_profile',p_receipt->>'verifier_profile_sha256')
     is distinct from
     ('1','kain_delivery_receipt_v1','verified',v_row.job_id::text,v_row.workspace_id::text,
      v_row.fence::text,v_row.attempt::text,v_row.agent_profile,v_row.payload_sha256,
      v_row.acceptance_sha256,v_row.base_commit,v_row.base_tree,v_row.verifier_id,
      v_row.verifier_sha256,v_row.verifier_profile,v_row.verifier_profile_sha256) then
    raise exception 'kain_spärr: verifierarkvittots jobb, profil, payload eller bas matchar inte';
  end if;
  if jsonb_typeof(p_receipt->'changed_files')<>'array'
     or jsonb_array_length(p_receipt->'changed_files')=0
     or jsonb_typeof(p_receipt->'tests')<>'array' then
    raise exception 'kain_spärr: verifierarkvittot saknar kandidatmanifest eller testresultat';
  end if;
  perform set_config('zeus.kain_delivery_fn','1',true);
  update public.kain_delivery_replay set
    state='completed', result_manifest_sha256=v_manifest_sha,
    verifier_receipt_sha256=v_receipt_sha, verifier_receipt=p_receipt,
    completed_at=clock_timestamp()
   where id=v_row.id;
  perform set_config('zeus.kain_delivery_fn','',true);
  perform public.kain_delivery_audit_append_168(v_row.id,'completed',v_receipt_sha);
  insert into public.kain_delivery_complete_context
    (replay_id,job_id,fence,attempt,backend_pid,transaction_id)
  values (v_row.id,v_row.job_id,v_row.fence,v_row.attempt,
          pg_catalog.pg_backend_pid(),pg_catalog.txid_current());
  -- Kain's direct reservation is only the pre-flight hold for this delivery.
  -- The known actual cost now lives in the immutable Växel receipt; write zero
  -- to the direct task so zeus_manad_kostnad never counts the same effect twice.
  v_answer := public.kain_slutfor(p_token,p_job_id,p_instance,p_fence,'completed',
    p_result||jsonb_build_object('vaxel_log_id',v_log.id,'actual_cost_source','zeus_vaxel_log'),
    null,v_log.tokens_in::integer,v_log.tokens_out::integer,0);
  if exists (select 1 from public.kain_delivery_complete_context where replay_id=v_row.id) then
    raise exception 'kain_spärr: slutförandet konsumerade inte den transaktionsbundna markören';
  end if;
  return v_answer || jsonb_build_object('replay_id',v_row.id,
    'receipt_sha256',v_receipt_sha,'result_manifest_sha256',v_manifest_sha);
end $$;

create or replace function public.kain_delivery_status_168(
  p_token uuid, p_replay_id uuid
) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare v_token public.kain_tokens; v_row public.kain_delivery_replay;
begin
  if public.zeus_request_role() not in ('service_role','') then
    raise exception 'kain_spärr: bara den betrodda Kain-porten läser leveransstatus';
  end if;
  v_token := public.kain_token_valid(p_token);
  select * into v_row from public.kain_delivery_replay where id=p_replay_id;
  if not found or v_row.token_id<>p_token or not (v_row.workspace_id=any(v_token.workspace_ids)) then
    raise exception 'kain_spärr: replaykvittot finns inte för denna token';
  end if;
  return jsonb_build_object('replay_id',v_row.id,'job_id',v_row.job_id,
    'fence',v_row.fence,'attempt',v_row.attempt,'state',v_row.state,
    'receipt_sha256',v_row.verifier_receipt_sha256,
    'result_manifest_sha256',v_row.result_manifest_sha256,
    'completed_at',v_row.completed_at);
end $$;

-- Private test helpers build real Kain/Växel rows in the isolated CI database.
-- They have no API grants and do not form part of the runtime interface.
create or replace function public.kain_delivery_test_fixture_168(
  p_suffix text, p_vaxel_status text default 'klar', p_create_replay boolean default true
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_ws uuid; v_token uuid; v_created jsonb; v_claim public.kain_uppdrag;
  v_log uuid; v_reserved jsonb; v_price public.zeus_model_prices;
  v_key text := 'selftest-168-'||p_suffix||'-'||left(replace(gen_random_uuid()::text,'-',''),12);
begin
  if p_vaxel_status not in ('reserverad','klar','osaker') then raise exception 'bad fixture status'; end if;
  select id into v_ws from public.zeus_workspaces where slug='zeus';
  update public.zeus_workspaces set monthly_budget_sek=greatest(monthly_budget_sek,500) where id=v_ws;
  perform set_config('request.jwt.claims',
    '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}',true);
  v_created := public.zeus_kain_uppdrag_skapa_v2('zeus',v_key,'zeus-pilot-agent',
    jsonb_build_object('goal','selftest 168','suffix',p_suffix),0.10,3,1);
  insert into public.kain_tokens(name,token_sha256,workspace_ids)
  values ('selftest-168-'||left(replace(gen_random_uuid()::text,'-',''),20),
          encode(sha256(convert_to(gen_random_uuid()::text,'UTF8')),'hex'),array[v_ws])
  returning id into v_token;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  select * into v_claim from public.kain_claim(v_token,'selftest-168',300);
  select * into v_price from public.zeus_model_prices where aktiv order by provider,model limit 1;
  insert into public.zeus_vaxel_log
    (workspace_id,task_id,klass,provider,model,steg,status,kostnad_sek,exekverare,
     idempotency_key,max_tokens,styrkontrakt_version,styrkontrakt_sha256)
  select v_ws,null,'koda-liten',v_price.provider,v_price.model,1,'reserverad',0.0100,
         'selftest-168',
         'kain-delivery:'||v_claim.id::text||':'||v_claim.fence::text||':'||v_claim.attempts::text,
         1000,t.styrkontrakt_version,t.styrkontrakt_sha256
    from public.agent_tasks t where t.id=v_claim.task_id
  returning id into v_log;
  if p_create_replay then
    v_reserved := public.kain_delivery_reservera_168(v_token,v_claim.id,'selftest-168',
      v_claim.fence,v_claim.attempts,repeat('a',40),repeat('b',40),repeat('c',64),v_log,
      'kain-delivery-verifier-v1',repeat('d',64),'zeus-code-v1',repeat('e',64));
  end if;
  perform public.kain_kor(v_token,v_claim.id,'selftest-168',v_claim.fence);
  if p_vaxel_status <> 'reserverad' then
    update public.zeus_vaxel_log set status=p_vaxel_status,
      tokens_in=10,tokens_out=20,
      kostnad_sek=case when p_vaxel_status='osaker' then 0.0100 else 0.0080 end,
      fel=case when p_vaxel_status='osaker' then 'provider_outcome_unknown' end
     where id=v_log;
  end if;
  return jsonb_build_object('replay_id',v_reserved->>'replay_id','job_id',v_claim.id,
    'task_id',v_claim.task_id,'token_id',v_token,'vaxel_log_id',v_log,
    'fence',v_claim.fence,'attempt',v_claim.attempts);
end $$;

create or replace function public.kain_delivery_test_complete_168(
  p_replay_id uuid, p_mode text default 'valid', p_job_override uuid default null
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r public.kain_delivery_replay; v_pre jsonb; v_pre_text text; v_sha text; v_receipt jsonb;
begin
  select * into r from public.kain_delivery_replay where id=p_replay_id;
  if not found then raise exception 'missing fixture'; end if;
  v_pre := jsonb_build_object(
    'schema_version',1,'kind','kain_delivery_receipt_v1','outcome','verified',
    'job_id',r.job_id,'workspace_id',r.workspace_id,'fence',r.fence,'attempt',r.attempt,
    'agent_profile',r.agent_profile,'payload_sha256',r.payload_sha256,
    'acceptance_sha256',r.acceptance_sha256,'base_commit',r.base_commit,'base_tree',r.base_tree,
    'result_manifest_sha256',repeat('f',64),
    'changed_files',jsonb_build_array(jsonb_build_object('path','src/value.ts','operation','modify','mode',420,'size',1,'sha256',repeat('1',64))),
    'verifier_id',r.verifier_id,'verifier_sha256',r.verifier_sha256,
    'verifier_profile',r.verifier_profile,'verifier_profile_sha256',r.verifier_profile_sha256,
    'tests','[]'::jsonb,'verified_at','2026-10-27T00:00:00Z','nonce',repeat('2',32));
  if p_mode='bad_profile' then v_pre:=jsonb_set(v_pre,'{verifier_profile}','"wrong-profile"'); end if;
  if p_mode='bad_base' then v_pre:=jsonb_set(v_pre,'{base_commit}',to_jsonb(repeat('9',40))); end if;
  v_pre_text:=v_pre::text;
  v_sha:=encode(sha256(convert_to(v_pre_text,'UTF8')),'hex');
  if p_mode='bad_hash' then v_sha:=repeat('0',64); end if;
  v_receipt:=v_pre||jsonb_build_object('receipt_sha256',v_sha);
  perform set_config('request.jwt.claims','{"role":"service_role"}',true);
  return public.kain_delivery_slutfor_168(r.token_id,r.id,coalesce(p_job_override,r.job_id),
    r.claimed_by,r.fence,case when p_mode='wrong_attempt' then r.attempt+1 else r.attempt end,
    v_receipt,v_pre_text,jsonb_build_object('ok',true));
end $$;

create or replace function public.kain_delivery_test_reserve_again_168(p_replay_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r public.kain_delivery_replay;
begin
  select * into r from public.kain_delivery_replay where id=p_replay_id;
  if not found then raise exception 'missing fixture'; end if;
  return public.kain_delivery_reservera_168(
    r.token_id,r.job_id,r.claimed_by,r.fence,r.attempt,
    r.base_commit,r.base_tree,r.acceptance_sha256,r.vaxel_log_id,
    r.verifier_id,r.verifier_sha256,r.verifier_profile,r.verifier_profile_sha256);
end $$;

create or replace function public.zeus_selftest_kain_delivery_replay_168()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path = public as $$
begin
  test:='replayledger: RLS, ACL och privata hjälpare';
  ok := (select relrowsecurity from pg_class where oid='public.kain_delivery_replay'::regclass)
    and (select relrowsecurity from pg_class where oid='public.kain_delivery_replay_audit'::regclass)
    and not has_table_privilege('service_role','public.kain_delivery_replay','select')
    and not has_table_privilege('authenticated','public.kain_delivery_replay_audit','insert')
    and has_function_privilege('service_role',
      'public.kain_delivery_reservera_168(uuid,uuid,text,bigint,integer,text,text,text,uuid,text,text,text,text)','execute')
    and has_function_privilege('service_role',
      'public.kain_delivery_slutfor_168(uuid,uuid,uuid,text,bigint,integer,jsonb,text,jsonb)','execute')
    and has_function_privilege('service_role',
      'public.kain_delivery_status_168(uuid,uuid)','execute')
    and not has_function_privilege('service_role','public.kain_delivery_audit_append_168(uuid,text,text)','execute')
    and not has_function_privilege('service_role','public.kain_delivery_test_fixture_168(text,text,boolean)','execute');
  detalj:=case when ok then 'ok' else 'RLS/ACL-avvikelse' end; return next;

  test:='replayledger: SECURITY DEFINER har låst search_path';
  ok := not exists (
    select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
     where n.nspname='public' and p.proname like '%delivery%168'
       and p.prosecdef and not ('search_path=public'=any(coalesce(p.proconfig,'{}'::text[])))
  );
  detalj:=case when ok then 'ok' else 'osäker search_path' end; return next;
end $$;

revoke all on function public.zeus_kain_delivery_installationskrav_168()
  from public,anon,authenticated,service_role;
revoke all on function public.kain_delivery_replay_guard_168()
  from public,anon,authenticated,service_role;
revoke all on function public.kain_delivery_audit_guard_168()
  from public,anon,authenticated,service_role;
revoke all on function public.kain_delivery_audit_append_168(uuid,text,text)
  from public,anon,authenticated,service_role;
revoke all on function public.kain_delivery_vaxel_binding_168(public.zeus_vaxel_log)
  from public,anon,authenticated,service_role;
revoke all on function public.kain_delivery_completion_guard_168()
  from public,anon,authenticated,service_role;
revoke all on function public.kain_delivery_task_guard_168()
  from public,anon,authenticated,service_role;
revoke all on function public.kain_delivery_reservation_guard_168()
  from public,anon,authenticated,service_role;
revoke all on function public.kain_delivery_test_fixture_168(text,text,boolean)
  from public,anon,authenticated,service_role;
revoke all on function public.kain_delivery_test_complete_168(uuid,text,uuid)
  from public,anon,authenticated,service_role;
revoke all on function public.kain_delivery_test_reserve_again_168(uuid)
  from public,anon,authenticated,service_role;
revoke all on function public.zeus_selftest_kain_delivery_replay_168()
  from public,anon,authenticated,service_role;

revoke all on function public.kain_delivery_reservera_168(uuid,uuid,text,bigint,integer,text,text,text,uuid,text,text,text,text)
  from public,anon,authenticated;
grant execute on function public.kain_delivery_reservera_168(uuid,uuid,text,bigint,integer,text,text,text,uuid,text,text,text,text)
  to service_role;
revoke all on function public.kain_delivery_slutfor_168(uuid,uuid,uuid,text,bigint,integer,jsonb,text,jsonb)
  from public,anon,authenticated;
grant execute on function public.kain_delivery_slutfor_168(uuid,uuid,uuid,text,bigint,integer,jsonb,text,jsonb)
  to service_role;
revoke all on function public.kain_delivery_status_168(uuid,uuid)
  from public,anon,authenticated;
grant execute on function public.kain_delivery_status_168(uuid,uuid) to service_role;

comment on function public.kain_delivery_reservera_168(uuid,uuid,text,bigint,integer,text,text,text,uuid,text,text,text,text) is
  'Reserves one immutable delivery binding before the external effect; exact retries are read-idempotent (168).';
comment on function public.kain_delivery_slutfor_168(uuid,uuid,uuid,text,bigint,integer,jsonb,text,jsonb) is
  'Consumes one verified delivery receipt and completes Kain in the same transaction; replay is denied (168).';
comment on function public.kain_delivery_status_168(uuid,uuid) is
  'Read-only lost-ACK recovery. It never consumes or repeats an effect (168).';
