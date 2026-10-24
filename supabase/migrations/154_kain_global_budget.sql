-- 154: Bind every new Kain job to Zeus's existing direct-task reservation.
-- No second budget engine is introduced. Legacy unbound rows remain auditable
-- but are never claimable.

alter table kain_uppdrag
  add column task_id uuid references agent_tasks (id);

create unique index kain_uppdrag_task_unik
  on kain_uppdrag (task_id) where task_id is not null;

comment on column kain_uppdrag.task_id is
  'Direct agent_tasks parent whose existing reservation enforces the shared monthly budget.';

insert into agent_workers (name, version, capabilities)
select 'kain-gateway', '154', array['kain']::text[]
where not exists (select 1 from agent_workers where name = 'kain-gateway');

-- Extend the existing task-budget guard with one narrowly scoped internal
-- creator flag. The Kain RPC validates owner + amount before setting it.
create or replace function zeus_uppdrag_budget_guard()
returns trigger language plpgsql set search_path=public as $$
declare
  standard numeric := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
begin
  if tg_op='UPDATE' then
    if new.budget_sek is distinct from old.budget_sek and not public.is_admin() then
      raise exception 'zeus_spärr: bara ägaren ändrar ett uppdrags budget';
    end if;
    return new;
  end if;
  if new.budget_sek is null then
    new.budget_sek := standard;
  elsif new.budget_sek <> standard and not public.is_admin()
        and not (new.bygg_godkannande_id is not null
                 and coalesce(current_setting('zeus.bygg_fn',true),'')='1')
        and not (new.projekt_id is not null
                 and coalesce(current_setting('zeus.projekt_fn',true),'')='1')
        and coalesce(current_setting('zeus.kain_fn',true),'') <> '1' then
    raise exception 'zeus_spärr: bara ägaren sätter en egen budget för ett uppdrag';
  end if;
  return new;
end $$;

-- The old creator could enqueue an unreserved paid effect. Keep the RPC name
-- for a clear fail-closed error, but require callers to move to v2.
create or replace function zeus_kain_uppdrag_skapa(
  p_workspace_slug text,
  p_idempotency_key text,
  p_agent_profile text,
  p_payload jsonb,
  p_max_attempts integer default 3,
  p_priority integer default 100
) returns jsonb language plpgsql security definer set search_path = public as $$
begin
  raise exception 'kain_spärr: budgetreservation krävs; använd zeus_kain_uppdrag_skapa_v2';
end $$;

-- Atomically creates the dashboard task, claims it through the existing
-- direct-cost path (which creates zeus_uppdrag_reservation), and only then
-- exposes the Kain job. The advisory transaction lock makes idempotency stable
-- even for simultaneous retries.
create or replace function zeus_kain_uppdrag_skapa_v2(
  p_workspace_slug text,
  p_idempotency_key text,
  p_agent_profile text,
  p_payload jsonb,
  p_budget_sek numeric,
  p_max_attempts integer default 3,
  p_priority integer default 100
) returns jsonb language plpgsql security definer set search_path = public as $$
declare
  v_ws zeus_workspaces%rowtype;
  v_job kain_uppdrag%rowtype;
  v_task agent_tasks%rowtype;
  v_worker uuid;
  v_goal text;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'kain_spärr: bara ägaren skapar Kain-uppdrag';
  end if;
  if p_payload is null or jsonb_typeof(p_payload) <> 'object' then
    raise exception 'kain_spärr: payload måste vara ett objekt';
  end if;
  if octet_length(p_payload::text) > 65536 then
    raise exception 'kain_spärr: payload överstiger 64 KiB';
  end if;
  if p_budget_sek is null or p_budget_sek <= 0 or p_budget_sek > 500 then
    raise exception 'kain_spärr: budget måste vara över 0 och högst 500 kr';
  end if;
  if p_idempotency_key !~ '^[a-zA-Z0-9._-]{8,128}$'
     or p_agent_profile !~ '^[a-z0-9][a-z0-9-]{0,39}$'
     or p_max_attempts not between 1 and 10
     or p_priority not between 1 and 1000 then
    raise exception 'kain_spärr: ogiltiga uppdragsparametrar';
  end if;

  select * into v_ws from zeus_workspaces where slug = p_workspace_slug;
  if not found or v_ws.status <> 'aktiv' then
    raise exception 'kain_spärr: okänd eller inaktiv arbetsyta';
  end if;

  perform pg_advisory_xact_lock(hashtextextended(v_ws.id::text || ':' || p_idempotency_key, 154));
  select * into v_job from kain_uppdrag
   where workspace_id = v_ws.id and idempotency_key = p_idempotency_key;
  if found then
    if v_job.task_id is null then
      raise exception 'kain_spärr: idempotensnyckeln tillhör ett äldre uppdrag utan budgetbindning';
    end if;
    return jsonb_build_object(
      'id', v_job.id, 'task_id', v_job.task_id,
      'status', v_job.status, 'duplicate', true
    );
  end if;

  select id into v_worker from agent_workers
   where name = 'kain-gateway' and enabled order by created_at limit 1;
  if v_worker is null then
    raise exception 'kain_spärr: budgetarbetaren är inte aktiv';
  end if;

  v_goal := left(coalesce(nullif(btrim(p_payload ->> 'goal'), ''),
                          p_agent_profile || ' / ' || p_idempotency_key), 950);
  perform set_config('zeus.direkt_fn', '1', true);
  perform set_config('zeus.kain_fn', '1', true);
  insert into agent_tasks (
    goal, status, approval_required, claimed_by, claimed_at,
    source, workspace_id, budget_sek, kostnadsvag
  ) values (
    '[KAIN] ' || v_goal, 'pending', false, null, null,
    'kain', v_ws.id, round(p_budget_sek, 4), 'direkt'
  ) returning * into v_task;
  perform set_config('zeus.direkt_fn', '', true);
  perform set_config('zeus.kain_fn', '', true);

  -- Existing trigger zeus_uppdrag_reservation_claim performs the shared,
  -- serialised global-budget check and creates exactly one reservation.
  update agent_tasks
     set status = 'claimed', claimed_by = v_worker, claimed_at = now()
   where id = v_task.id;

  if not exists (
    select 1 from zeus_uppdrag_reservation r
     where r.task_id = v_task.id and r.status = 'reserverad'
  ) then
    raise exception 'kain_spärr: budgetreservation saknas efter claim';
  end if;

  insert into kain_uppdrag (
    workspace_id, idempotency_key, agent_profile, payload,
    max_attempts, priority, task_id
  ) values (
    v_ws.id, p_idempotency_key, p_agent_profile, p_payload,
    p_max_attempts, p_priority, v_task.id
  ) returning * into v_job;

  insert into kain_uppdrag_events (uppdrag_id, event, data)
  values (v_job.id, 'skapad', jsonb_build_object(
    'agent_profile', p_agent_profile,
    'task_id', v_task.id,
    'budget_sek', round(p_budget_sek, 4)
  ));
  return jsonb_build_object(
    'id', v_job.id, 'task_id', v_task.id,
    'status', v_job.status, 'duplicate', false
  );
end $$;

revoke all on function zeus_kain_uppdrag_skapa_v2(text, text, text, jsonb, numeric, integer, integer)
  from public, anon, service_role;
grant execute on function zeus_kain_uppdrag_skapa_v2(text, text, text, jsonb, numeric, integer, integer)
  to authenticated;

-- Claim only jobs whose central reservation and direct task are still live.
create or replace function kain_claim(
  p_token uuid,
  p_instance text,
  p_lease_seconds integer default 300
) returns setof kain_uppdrag language plpgsql security definer set search_path = public as $$
declare
  v_token kain_tokens;
  v_job kain_uppdrag%rowtype;
  v_event text;
begin
  v_token := kain_token_valid(p_token);
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'kain_spärr: nödstopp';
  end if;
  if p_instance !~ '^[a-zA-Z0-9._-]{1,64}$' then
    raise exception 'kain_spärr: ogiltigt instansnamn';
  end if;
  if p_lease_seconds < 60 or p_lease_seconds > 3600 then
    raise exception 'kain_spärr: lease måste vara 60–3600 sekunder';
  end if;

  select t.* into v_job
    from kain_uppdrag t
    join agent_tasks a on a.id = t.task_id
    join zeus_uppdrag_reservation r on r.task_id = a.id
   where t.workspace_id = any (v_token.workspace_ids)
     and a.workspace_id = t.workspace_id
     and a.kostnadsvag = 'direkt'
     and a.status in ('claimed', 'running')
     and r.status = 'reserverad'
     and ((t.status = 'pending' and t.run_after <= now())
       or (t.status in ('claimed', 'running') and t.lease_until < now()))
   order by t.priority asc, t.created_at asc
   limit 1 for update of t skip locked;
  if not found then return; end if;

  if v_job.attempts + 1 > v_job.max_attempts then
    update kain_uppdrag set status='failed', error='max_attempts', completed_at=now()
     where id=v_job.id;
    -- A prior attempt may already have crossed the provider boundary. Move
    -- through pending so the normal worker retry trigger does not reschedule,
    -- then terminal-fail with NULL cost: reservation becomes okand_kostnad.
    update agent_tasks set status='pending', claimed_by=null, claimed_at=null
     where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','1',true);
    update agent_tasks set status='failed', cost_sek=null, i_felko=true, felko_at=now(),
           felko_orsak='Kain nådde max_attempts' where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','',true);
    perform kain_event_logga(v_job.id, 'fel', '{"orsak":"max_attempts"}'::jsonb);
    return;
  end if;
  if v_job.fence >= 9007199254740991 then
    raise exception 'kain_spärr: fencing-räknaren är uttömd';
  end if;
  v_event := case when v_job.status in ('claimed','running') then 'aterhamtad' else 'claimed' end;
  update kain_uppdrag set status='claimed', claimed_by=p_instance, claimed_at=now(),
    lease_until=now()+make_interval(secs=>p_lease_seconds), heartbeat_at=now(),
    attempts=attempts+1, fence=fence+1, started_at=coalesce(started_at,now()), run_after=now()
   where id=v_job.id returning * into v_job;
  perform kain_event_logga(v_job.id, v_event,
    jsonb_build_object('instance',p_instance,'attempt',v_job.attempts,'fence',v_job.fence));
  return next v_job;
end $$;

create or replace function kain_kor(
  p_token uuid, p_uppdrag_id uuid, p_instance text, p_fence bigint
) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_job kain_uppdrag%rowtype;
begin
  v_job := kain_minneskontroll(p_token,p_uppdrag_id,p_instance,p_fence);
  if v_job.status <> 'claimed' then raise exception 'kain_spärr: uppdraget är inte claimat'; end if;
  if v_job.task_id is null or not exists (
    select 1 from zeus_uppdrag_reservation where task_id=v_job.task_id and status='reserverad'
  ) then raise exception 'kain_spärr: aktiv budgetreservation saknas'; end if;
  update kain_uppdrag set status='running' where id=v_job.id and fence=p_fence;
  update agent_tasks set status='running', started_at=coalesce(started_at,now()) where id=v_job.task_id;
  perform kain_event_logga(v_job.id,'running',jsonb_build_object('instance',p_instance,'fence',p_fence));
  return jsonb_build_object('id',v_job.id,'status','running','fence',p_fence);
end $$;

create or replace function kain_slutfor(
  p_token uuid, p_uppdrag_id uuid, p_instance text, p_fence bigint,
  p_status text, p_result jsonb default null, p_error text default null,
  p_tokens_in integer default 0, p_tokens_out integer default 0,
  p_cost_sek numeric default null
) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_job kain_uppdrag%rowtype;
begin
  if p_status not in ('completed','failed') then raise exception 'kain_spärr: status måste vara completed eller failed'; end if;
  if p_result is not null and octet_length(p_result::text)>262144 then raise exception 'kain_spärr: resultat överstiger 256 KiB'; end if;
  if p_error is not null and char_length(p_error)>2000 then raise exception 'kain_spärr: feltext överstiger 2000 tecken'; end if;
  if coalesce(p_tokens_in,0)<0 or coalesce(p_tokens_out,0)<0 or coalesce(p_cost_sek,0)<0 then
    raise exception 'kain_spärr: räknare får inte vara negativa';
  end if;
  v_job := kain_minneskontroll(p_token,p_uppdrag_id,p_instance,p_fence);
  if v_job.task_id is null then raise exception 'kain_spärr: uppdraget saknar budgetbindning'; end if;

  update kain_uppdrag set status=p_status,
    result=case when p_status='completed' then p_result end,
    error=case when p_status='failed' then p_error end,
    tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=coalesce(p_cost_sek,0),
    completed_at=clock_timestamp()
   where id=v_job.id and fence=p_fence;

  if p_status='completed' then
    update agent_tasks set status='completed',result=coalesce(p_result,'{}'::jsonb)::text,
      error=null,tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=p_cost_sek,
      completed_at=clock_timestamp() where id=v_job.task_id;
  elsif p_cost_sek is not null then
    -- cancelled releases the reservation; actual cost remains counted on the
    -- direct task. The second update records the truthful terminal failure
    -- without entering the normal worker's retry loop (Kain owns its retries).
    update agent_tasks set status='cancelled',error='kain_terminal: '||coalesce(p_error,'okänt fel'),
      tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=p_cost_sek,
      completed_at=clock_timestamp() where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','1',true);
    update agent_tasks set status='failed',i_felko=true,felko_at=now(),
      felko_orsak='Kain avslutade uppdraget som failed' where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','',true);
  else
    -- Runner/provider failure after kain_kor with no trusted cost receipt.
    -- Never convert missing evidence to zero: keep the full reservation in
    -- okand_kostnad until an owner reconciliation supplies the actual cost.
    update agent_tasks set status='pending',claimed_by=null,claimed_at=null
      where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','1',true);
    update agent_tasks set status='failed',error='kain_terminal: '||coalesce(p_error,'okänt fel'),
      tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=null,
      i_felko=true,felko_at=now(),
      felko_orsak='Kain saknar tillförlitligt kostnadskvitto; kostnaden måste stämmas av'
      where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','',true);
  end if;
  perform kain_event_logga(v_job.id,case when p_status='completed' then 'slutford' else 'fel' end,
    jsonb_build_object('instance',p_instance,'attempt',v_job.attempts,'fence',p_fence,
      'error',case when p_status='failed' then p_error end),p_cost_sek);
  return jsonb_build_object('id',v_job.id,'task_id',v_job.task_id,'status',p_status,'fence',p_fence);
end $$;

create or replace function zeus_kain_uppdrag_stoppa(
  p_uppdrag_id uuid, p_motivering text default null
) returns jsonb language plpgsql security definer set search_path = public as $$
declare v_job kain_uppdrag%rowtype;
begin
  if not zeus_is_owner_or_sql() then raise exception 'kain_spärr: bara ägaren stoppar Kain-uppdrag'; end if;
  select * into v_job from kain_uppdrag where id=p_uppdrag_id for update;
  if not found then raise exception 'kain_spärr: uppdraget finns inte'; end if;
  if v_job.status in ('completed','failed','cancelled') then
    return jsonb_build_object('id',v_job.id,'status',v_job.status,'andrad',false);
  end if;
  update kain_uppdrag set status='cancelled',completed_at=now(),
    error=coalesce(p_motivering,'stoppad av ägaren') where id=v_job.id;
  if v_job.task_id is not null and v_job.attempts=0 then
    update agent_tasks set status='cancelled',error=coalesce(p_motivering,'stoppad av ägaren'),
      cost_sek=0,completed_at=now() where id=v_job.task_id;
  elsif v_job.task_id is not null then
    -- After any claim the provider boundary may have been crossed. Preserve
    -- the reservation as unknown cost until the owner reconciles it.
    update agent_tasks set status='pending',claimed_by=null,claimed_at=null
      where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','1',true);
    update agent_tasks set status='failed',error=coalesce(p_motivering,'stoppad av ägaren'),
      cost_sek=null,i_felko=true,felko_at=now(),
      felko_orsak='Kain stoppades efter minst en claim; kostnaden måste stämmas av'
      where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','',true);
  end if;
  insert into kain_uppdrag_events(uppdrag_id,event,data)
  values(v_job.id,'stoppad',jsonb_build_object('motivering',p_motivering));
  return jsonb_build_object('id',v_job.id,'task_id',v_job.task_id,'status','cancelled','andrad',true);
end $$;

-- Ensure only the intended roles retain callable service/owner surfaces.
revoke all on function kain_claim(uuid,text,integer) from public,anon,authenticated;
revoke all on function kain_kor(uuid,uuid,text,bigint) from public,anon,authenticated;
revoke all on function kain_slutfor(uuid,uuid,text,bigint,text,jsonb,text,integer,integer,numeric) from public,anon,authenticated;
grant execute on function kain_claim(uuid,text,integer) to service_role;
grant execute on function kain_kor(uuid,uuid,text,bigint) to service_role;
grant execute on function kain_slutfor(uuid,uuid,text,bigint,text,jsonb,text,integer,integer,numeric) to service_role;

create or replace function zeus_selftest_kain_budget()
returns table(test text, ok boolean, detalj text)
language plpgsql security definer set search_path=public as $$
declare
  v_key text := 'selftest-154-'||substr(replace(gen_random_uuid()::text,'-',''),1,16);
  v_first jsonb; v_dup jsonb; v_second jsonb; v_third jsonb;
  v_task uuid; v_token uuid; v_claim kain_uppdrag%rowtype; v_msg text;
begin
  begin
    v_first := zeus_kain_uppdrag_skapa_v2('zeus',v_key,'zeus-pilot-agent',
      jsonb_build_object('goal','selftest 154'),0.01,1,100);
    v_dup := zeus_kain_uppdrag_skapa_v2('zeus',v_key,'zeus-pilot-agent',
      jsonb_build_object('goal','selftest 154'),0.01,1,100);
    v_task := (v_first->>'task_id')::uuid;
    if (v_first->>'duplicate')::boolean
       or not (v_dup->>'duplicate')::boolean
       or v_first->>'id' <> v_dup->>'id'
       or v_first->>'task_id' <> v_dup->>'task_id' then
      v_msg := 'idempotens eller task-bindning fel';
    elsif not exists(select 1 from zeus_uppdrag_reservation where task_id=v_task and status='reserverad' and belopp_sek=0.01) then
      v_msg := 'central reservation saknas';
    elsif not exists(select 1 from kain_uppdrag where id=(v_first->>'id')::uuid and task_id=v_task) then
      v_msg := 'Kain-raden saknar task_id';
    end if;

    update kain_uppdrag set status='running',attempts=1,claimed_by='selftest',
      lease_until=now()+interval '5 minutes' where id=(v_first->>'id')::uuid;
    perform zeus_kain_uppdrag_stoppa((v_first->>'id')::uuid,'selftest running stop');
    if v_msg is null and not exists(select 1 from zeus_uppdrag_reservation
      where task_id=v_task and status='okand_kostnad') then
      v_msg := 'running-stop frisläppte en okänd kostnad';
    end if;

    v_second := zeus_kain_uppdrag_skapa_v2('zeus',v_key||'-max','zeus-pilot-agent',
      jsonb_build_object('goal','selftest 154 max'),0.01,1,100);
    insert into kain_tokens(name,token_sha256,workspace_ids)
    values('selftest-154-'||substr(v_key,14,12),repeat('d',64),
      array[(select id from zeus_workspaces where slug='zeus')])
    returning id into v_token;
    update kain_uppdrag set status='running',attempts=1,claimed_by='selftest',
      lease_until=now()-interval '1 second' where id=(v_second->>'id')::uuid;
    perform count(*) from kain_claim(v_token,'selftest',300);
    if v_msg is null and not exists(select 1 from zeus_uppdrag_reservation
      where task_id=(v_second->>'task_id')::uuid and status='okand_kostnad') then
      v_msg := 'max_attempts frisläppte en okänd kostnad';
    end if;

    -- Full state transition: claim -> run -> terminal failure without a
    -- trusted cost receipt must retain the reservation as unknown.
    v_third := zeus_kain_uppdrag_skapa_v2('zeus',v_key||'-runner','zeus-pilot-agent',
      jsonb_build_object('goal','selftest 154 runner'),0.01,1,100);
    select * into v_claim from kain_claim(v_token,'selftest',300);
    perform kain_kor(v_token,(v_third->>'id')::uuid,'selftest',v_claim.fence);
    perform kain_slutfor(v_token,(v_third->>'id')::uuid,'selftest',v_claim.fence,
      'failed',null,'runnerfel',0,0,null);
    if v_msg is null and not exists(select 1 from zeus_uppdrag_reservation
      where task_id=(v_third->>'task_id')::uuid and status='okand_kostnad') then
      v_msg := 'runnerfel utan kostnadskvitto bokfördes som noll';
    end if;
    begin
      perform zeus_kain_uppdrag_skapa('zeus',v_key||'-legacy','zeus-pilot-agent','{}'::jsonb,1,100);
      if v_msg is null then v_msg := 'äldre skapare släppte igenom ett jobb'; end if;
    exception when others then
      if sqlerrm not like '%budgetreservation krävs%' and v_msg is null then v_msg := sqlerrm; end if;
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := coalesce(v_msg,sqlerrm); end if;
  end;
  test := 'Kain v2: central reservation, atomisk idempotens, legacy fail-closed';
  ok := v_msg is null; detalj := coalesce(v_msg,'ok'); return next;
end $$;

revoke all on function zeus_selftest_kain_budget() from public,anon,service_role;
grant execute on function zeus_selftest_kain_budget() to authenticated;

-- Preserve the full 151 regression suite, adapted to v2 budget binding.
create or replace function zeus_selftest_kain_gateway()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v_ws_1 uuid;
  v_ws_2 uuid;
  v_token_1 uuid;
  v_token_2 uuid;
  v_job uuid;
  v_ret jsonb;
  v_rad kain_uppdrag%rowtype;
  v_antal integer;
  v_tasks_fore bigint;
  v_gammal_fence bigint;
  v_msg text;
begin
  select id into v_ws_1 from zeus_workspaces where slug = 'zeus';

  -- 1. Allowlist-triggern stoppar okända arbetsytor.
  v_msg := null;
  begin
    insert into zeus_workspaces (slug, name, mandate, is_test)
    values ('kain-sjalvtest', 'Kain självtest', 'autonom', true)
    returning id into v_ws_2;
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-o', '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
            array['00000000-0000-0000-0000-000000000000'::uuid]);
    v_msg := 'okänd arbetsyva accepterades i allowlist';
  exception when others then
    if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
  end;
  test := 'allowlist spärrar okänd arbetsyta';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 2. Skapa + idempotens.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-1', 'kain-main',
              '{"uppgift": "testa"}'::jsonb, 0.01);
    v_job := (v_ret ->> 'id')::uuid;
    if (v_ret ->> 'duplicate')::boolean then v_msg := 'första skapa sågs som dubblett'; end if;
    if v_msg is null then
      v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-1', 'kain-main',
                '{"annan": "payload"}'::jsonb, 0.01);
      if not (v_ret ->> 'duplicate')::boolean or (v_ret ->> 'id')::uuid <> v_job then
        v_msg := 'idempotens gav nytt id';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'skapa är idempotent per arbetsyta och nyckel';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 3. Icke-ägare kan inte skapa eller stoppa.
  v_msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"authenticated"}', true);
    begin
      perform zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-2', 'kain-main', '{}'::jsonb, 0.01);
      v_msg := 'icke-ägare skapade uppdrag';
    exception when others then
      if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if v_msg is null then
      begin
        perform zeus_kain_uppdrag_stoppa(v_job, 'test');
        v_msg := 'icke-ägare stoppade uppdrag';
      exception when others then
        if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
      end;
    end if;
    perform set_config('request.jwt.claims', '', true);
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'ägar-RPC:er spärrar icke-ägare';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 4. Ogiltig token stoppas; token utan allowlist hittar inget i zeus.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    insert into zeus_workspaces (slug, name, mandate, is_test)
    values ('kain-sjalvtest', 'Kain självtest', 'autonom', true)
    returning id into v_ws_2;
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-b',
            encode(extensions.digest('kain-sjalvtest-token-b', 'sha256'), 'hex'),
            array[v_ws_2])
    returning id into v_token_2;
    v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-3', 'kain-main', '{}'::jsonb, 0.01);
    v_job := (v_ret ->> 'id')::uuid;

    begin
      select count(*) into v_antal from kain_claim('00000000-0000-0000-0000-000000000000'::uuid, 'kain-a', 300);
      v_msg := 'ogiltig token claimade';
    exception when others then
      if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if v_msg is null then
      select count(*) into v_antal from kain_claim(v_token_2, 'kain-b', 300);
      if v_antal <> 0 then v_msg := 'token utan allowlist claimade zeus-jobb'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'fel token nekas; allowlist begränsar scope';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 5. Claim leasar; dubbel claim ger inget; heartbeat förlänger.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-4', 'kain-main', '{}'::jsonb, 0.01);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    if v_rad.id <> v_job or v_rad.status <> 'claimed' or v_rad.attempts <> 1 then
      v_msg := 'claim fel: ' || v_rad::text;
    end if;
    if v_msg is null then
      update zeus_installningar set varde = 'true'::jsonb where nyckel = 'nodstopp';
      begin
        perform kain_claim(v_token_1, 'kain-a', 300);
        v_msg := 'nödstopp tillät claim';
      exception when others then
        if sqlerrm not like 'kain_spärr: nödstopp%' then v_msg := 'fel claim-spärr: ' || sqlerrm; end if;
      end;
      if v_msg is null then
        begin
          perform kain_heartbeat(v_token_1, v_job, 'kain-a', v_rad.fence, 300);
          v_msg := 'nödstopp tillät heartbeat';
        exception when others then
          if sqlerrm not like 'kain_spärr: nödstopp%' then v_msg := 'fel skrivspärr: ' || sqlerrm; end if;
        end;
      end if;
      update zeus_installningar set varde = 'false'::jsonb where nyckel = 'nodstopp';
    end if;
    if v_msg is null then
      select count(*) into v_antal from kain_claim(v_token_1, 'kain-b', 300);
      if v_antal <> 0 then v_msg := 'dubbel claim fick ett jobb'; end if;
    end if;
    if v_msg is null then
      v_ret := kain_heartbeat(v_token_1, v_job, 'kain-a', v_rad.fence, 600);
      if (v_ret ->> 'id')::uuid <> v_job then v_msg := 'heartbeat svarade fel id'; end if;
    end if;
    if v_msg is null then
      begin
        perform kain_heartbeat(v_token_1, v_job, 'kain-b', v_rad.fence, 300);
        v_msg := 'annan instans heartbeata';
      exception when others then
        if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'claim leasar; dubblett nekas; heartbeat ägs av claimande instans';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 6. Utgången lease återtas av nästa claim.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-5', 'kain-main', '{}'::jsonb, 0.01);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    v_gammal_fence := v_rad.fence;
    update kain_uppdrag set lease_until = now() - interval '1 second' where id = v_job;
    begin
      perform kain_heartbeat(v_token_1, v_job, 'kain-a', v_gammal_fence, 300);
      v_msg := 'utgången lease tillät skrivning';
    exception when others then
      if sqlerrm not like 'kain_spärr: leasen har gått ut%' then v_msg := 'fel lease-spärr: ' || sqlerrm; end if;
    end;
    if v_msg is null then
      select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
      if v_rad.id <> v_job or v_rad.claimed_by <> 'kain-a' or v_rad.attempts <> 2
         or v_rad.fence <> v_gammal_fence + 1 then
        v_msg := 'återtag/fence fel: ' || v_rad::text;
      end if;
    end if;
    if v_msg is null then
      begin
        perform kain_slutfor(v_token_1, v_job, 'kain-a', v_gammal_fence, 'completed', '{}'::jsonb, 0.01);
        v_msg := 'föråldrad fence accepterades efter återtag med samma instans';
      exception when others then
        if sqlerrm not like 'kain_spärr: föråldrad fencing-token%' then v_msg := 'fel fence-spärr: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'utgången lease återtas';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 7. Terminal failed återclaimas inte; complete kräver rätt ägare.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-6', 'kain-main', '{}'::jsonb, 0.01);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    v_ret := kain_slutfor(v_token_1, v_job, 'kain-a', v_rad.fence, 'failed', null, 'sönder', 0, 0, 0);
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    if found then v_msg := 'failed-jobb återclaimades'; end if;
    if v_msg is null then
      begin
        perform kain_heartbeat(v_token_1, v_job, 'kain-a', v_rad.fence, 300);
        v_msg := 'heartbeat på terminalt uppdrag';
      exception when others then
        if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'failed är terminal och blockerar heartbeat';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 8. Backoff: frigjort jobb claimas inte förrän run_after passerat.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-7', 'kain-main', '{}'::jsonb, 0.01);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    v_ret := kain_frigor(v_token_1, v_job, 'kain-a', v_rad.fence, 'backoff-test', 600);
    select count(*) into v_antal from kain_claim(v_token_1, 'kain-a', 300);
    if v_antal <> 0 then v_msg := 'jobb inom backoff claimades'; end if;
    if v_msg is null then
      update kain_uppdrag set run_after = now() - interval '1 second' where id = v_job;
      select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
      if v_rad.id <> v_job then v_msg := 'jobb släpptes inte efter backoff'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'frigör sätter backoff; claim väntar ut den';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 9. Uttömda försök ger failed direkt vid claim.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-8', 'kain-main', '{}'::jsonb, 0.01, 1);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    update kain_uppdrag set lease_until = now() - interval '1 second' where id = v_job;
    select count(*) into v_antal from kain_claim(v_token_1, 'kain-a', 300);
    select * into v_rad from kain_uppdrag where id = v_job;
    if v_antal <> 0 or v_rad.status <> 'failed' or v_rad.error <> 'max_attempts' then
      v_msg := 'max attempts fel: ' || v_rad::text;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'max_attempts sätter failed utan ny claim';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 10. Storlekar: payload/resultat-spärrar håller.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    begin
      perform zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-9', 'kain-main',
              jsonb_build_object('data', repeat('x', 70000)), 0.01);
      v_msg := '70 KiB payload accepterades';
    exception when others then
      if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
    end;
    if v_msg is null then
      v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-a', 'kain-main', '{}'::jsonb, 0.01);
      v_job := (v_ret ->> 'id')::uuid;
      select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
      begin
        perform kain_slutfor(v_token_1, v_job, 'kain-a', v_rad.fence, 'completed',
                jsonb_build_object('data', repeat('y', 262150)));
        v_msg := 'överstort resultat accepterades';
      exception when others then
        if sqlerrm not like 'kain_spärr%' then v_msg := 'fel spärr: ' || sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'payload 64 KiB och resultat 256 KiB spärrar';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 11. Slutför med kostnadsspårning.
  v_msg := null;
  begin
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-b', 'kain-main', '{}'::jsonb, 0.01);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    perform kain_framsteg(v_token_1, v_job, 'kain-a', v_rad.fence, '{"steg": 1}'::jsonb, 0.1);
    v_ret := kain_slutfor(v_token_1, v_job, 'kain-a', v_rad.fence, 'completed',
              '{"svar": "klart"}'::jsonb, null, 10, 20, 0.5);
    select * into v_rad from kain_uppdrag where id = v_job;
    if v_rad.status <> 'completed' or v_rad.tokens_in <> 10 or v_rad.tokens_out <> 20
       or v_rad.cost_sek <> 0.5 or v_rad.result ->> 'svar' <> 'klart' then
      v_msg := 'kostnadsspårning fel: ' || v_rad::text;
    end if;
    if v_msg is null then
      select count(*) into v_antal from kain_uppdrag_events where uppdrag_id = v_job;
      if v_antal < 4 then v_msg := 'händelser saknas (skapad/claimed/framsteg/slutford)'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'complete sparar resultat, tokens, kostnad och händelser';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 12. Events är append-only även för service_role (katalogrättigheter).
  v_msg := null;
  begin
    if has_table_privilege('service_role', 'kain_uppdrag_events', 'UPDATE')
       or has_table_privilege('service_role', 'kain_uppdrag_events', 'DELETE') then
      v_msg := 'service_role kan ändra events';
    end if;
    if v_msg is null then
      if has_table_privilege('anon', 'kain_uppdrag', 'SELECT') then
        v_msg := 'anon kan läsa uppdragskön';
      end if;
    end if;
    if v_msg is null and not exists (
      select 1
        from pg_class c
       where c.oid = 'kain_lage'::regclass
         and 'security_invoker=true' = any(coalesce(c.reloptions, array[]::text[]))
    ) then
      v_msg := 'kain_lage saknar security_invoker=true';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'events append-only; anon utan läsrättigheter';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 13. Ägaren stoppar; terminalt uppdrag rörs inte.
  v_msg := null;
  begin
    v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-c', 'kain-main', '{}'::jsonb, 0.01);
    v_job := (v_ret ->> 'id')::uuid;
    v_ret := zeus_kain_uppdrag_stoppa(v_job, 'teststopp');
    if (v_ret ->> 'status') <> 'cancelled' or not (v_ret ->> 'andrad')::boolean then
      v_msg := 'stopp svarade fel: ' || v_ret::text;
    end if;
    if v_msg is null then
      v_ret := zeus_kain_uppdrag_stoppa(v_job, 'igen');
      if (v_ret ->> 'andrad')::boolean then v_msg := 'terminalt uppdrag ändrades'; end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'ägaren stoppar; terminalt uppdrag är orört';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  -- 14. Kain-flödet skapar exakt ett budgetbundet agent_tasks-uppdrag.
  v_msg := null;
  begin
    select count(*) into v_tasks_fore from agent_tasks;
    insert into kain_tokens (name, token_sha256, workspace_ids)
    values ('kain-sjalvtest-a',
            encode(extensions.digest('kain-sjalvtest-token-a', 'sha256'), 'hex'),
            array[v_ws_1])
    returning id into v_token_1;
    v_ret := zeus_kain_uppdrag_skapa_v2('zeus', 'sjalvtest-nyckel-d', 'kain-main', '{}'::jsonb, 0.01);
    v_job := (v_ret ->> 'id')::uuid;
    select * into v_rad from kain_claim(v_token_1, 'kain-a', 300);
    perform kain_heartbeat(v_token_1, v_job, 'kain-a', v_rad.fence, 300);
    perform kain_framsteg(v_token_1, v_job, 'kain-a', v_rad.fence, '{}'::jsonb, 0);
    v_ret := kain_slutfor(v_token_1, v_job, 'kain-a', v_rad.fence, 'completed', '{}'::jsonb, 0.01);
    if (select count(*) from agent_tasks) <> v_tasks_fore + 1 then
      v_msg := 'Kain-flödet skapade inte exakt ett budgetbundet dashboarduppdrag';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg := sqlerrm; end if;
  end;
  test := 'Kain-flödet har exakt ett budgetbundet dashboarduppdrag';
  ok := v_msg is null; detalj := coalesce(v_msg, 'ok'); return next;

  return;
end $$;

revoke all on function zeus_selftest_kain_gateway() from public, anon, authenticated, service_role;

comment on function zeus_selftest_kain_gateway() is
  'Självtest 154: 151:s 14 fenced-fall anpassade till central budgetbindning och dashboarduppdrag. Varje fall rullas tillbaka.';
