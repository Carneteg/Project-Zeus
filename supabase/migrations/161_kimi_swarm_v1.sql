-- 161: versionsbunden Kimi Swarm-profil ovanpå Kain 154–156 och Zeus-dialog 160.
-- Analys-only, ägarstyrd, max 39,80 kr och exakt två claim-försök.

create or replace function kain_kimi_swarm_v1_guard()
returns trigger
language plpgsql
security invoker
set search_path=public
as $$
declare
  v_roles integer;
begin
  if new.agent_profile <> 'kimi-swarm-v1' then
    return new;
  end if;

  if new.max_attempts <> 2 then
    raise exception 'kain_spärr: kimi-swarm-v1 kräver exakt två försök';
  end if;
  if jsonb_typeof(new.payload) <> 'object'
     or new.payload - array[
       'contract_version','kind','goal','member_roles',
       'timeout_seconds','output_schema','mode'
     ]::text[] <> '{}'::jsonb
     or new.payload ->> 'contract_version' <> '1'
     or new.payload ->> 'kind' <> 'kimi_swarm'
     or new.payload ->> 'output_schema' <> 'kimi_swarm_result_v1'
     or new.payload ->> 'mode' <> 'analysis_only'
     or jsonb_typeof(new.payload -> 'goal') <> 'string'
     or char_length(btrim(new.payload ->> 'goal')) not between 10 and 12000
     or jsonb_typeof(new.payload -> 'member_roles') <> 'array'
     or jsonb_array_length(new.payload -> 'member_roles') not between 2 and 4
     or jsonb_typeof(new.payload -> 'timeout_seconds') <> 'number'
     or (new.payload ->> 'timeout_seconds') !~ '^[0-9]+$'
     or (new.payload ->> 'timeout_seconds')::integer not between 60 and 600 then
    raise exception 'kain_spärr: ogiltigt kimi-swarm-v1 payloadkontrakt';
  end if;

  if exists (
    select 1 from jsonb_array_elements(new.payload -> 'member_roles') role
    where jsonb_typeof(role) <> 'string'
       or role #>> '{}' !~ '^[a-z0-9][a-z0-9_-]{1,31}$'
  ) then
    raise exception 'kain_spärr: ogiltig swarmroll';
  end if;
  select count(distinct role #>> '{}') into v_roles
    from jsonb_array_elements(new.payload -> 'member_roles') role;
  if v_roles <> jsonb_array_length(new.payload -> 'member_roles') then
    raise exception 'kain_spärr: swarmroller måste vara unika';
  end if;

  if new.status = 'completed' then
    if jsonb_typeof(new.result) <> 'object'
       or new.result - array[
         'contract_version','kind','job_id','input_sha256','output_sha256',
         'member_reports','synthesis'
       ]::text[] <> '{}'::jsonb
       or new.result ->> 'contract_version' <> '1'
       or new.result ->> 'kind' <> 'kimi_swarm_result'
       or new.result ->> 'job_id' <> new.id::text
       or new.result ->> 'input_sha256' !~ '^[0-9a-f]{64}$'
       or new.result ->> 'output_sha256' !~ '^[0-9a-f]{64}$'
       or jsonb_typeof(new.result -> 'member_reports') <> 'array'
       or jsonb_array_length(new.result -> 'member_reports') <> v_roles
       or jsonb_typeof(new.result -> 'synthesis') <> 'string'
       or char_length(new.result ->> 'synthesis') not between 1 and 40000 then
      raise exception 'kain_spärr: ogiltigt kimi-swarm-v1 resultatkontrakt';
    end if;
    if exists (
      select 1 from jsonb_array_elements(new.result -> 'member_reports') report
      where jsonb_typeof(report) <> 'object'
         or report - array['role','report']::text[] <> '{}'::jsonb
         or jsonb_typeof(report -> 'role') <> 'string'
         or jsonb_typeof(report -> 'report') <> 'string'
         or char_length(report ->> 'report') not between 1 and 40000
         or not (new.payload -> 'member_roles' ? (report ->> 'role'))
    ) then
      raise exception 'kain_spärr: ogiltig specialistredovisning';
    end if;
    select count(distinct report ->> 'role') into v_roles
      from jsonb_array_elements(new.result -> 'member_reports') report;
    if v_roles <> jsonb_array_length(new.payload -> 'member_roles') then
      raise exception 'kain_spärr: varje swarmroll måste redovisas exakt en gång';
    end if;
  end if;
  return new;
end $$;

revoke all on function kain_kimi_swarm_v1_guard() from public,anon,authenticated,service_role;

drop trigger if exists kain_kimi_swarm_v1_guard on kain_uppdrag;
create trigger kain_kimi_swarm_v1_guard
before insert or update on kain_uppdrag
for each row execute function kain_kimi_swarm_v1_guard();

create or replace function zeus_kimi_swarm_skapa_v1(
  p_workspace_slug text,
  p_idempotency_key text,
  p_goal text,
  p_member_roles text[],
  p_budget_sek numeric,
  p_timeout_seconds integer default 300,
  p_priority integer default 100
) returns jsonb
language plpgsql
security definer
set search_path=public
as $$
declare
  v_role text;
  v_roles jsonb := '[]'::jsonb;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'kain_spärr: bara ägaren startar Kimi Swarm';
  end if;
  if p_budget_sek is null
     or p_budget_sek::text in ('NaN','Infinity','-Infinity')
     or p_budget_sek <= 0 or p_budget_sek > 39.8 then
    raise exception 'kain_spärr: Kimi Swarm-budget måste vara över 0 och högst 39,80 kr';
  end if;
  if p_goal is null or char_length(btrim(p_goal)) not between 10 and 12000
     or coalesce(array_length(p_member_roles,1),0) not between 2 and 4
     or p_timeout_seconds not between 60 and 600 then
    raise exception 'kain_spärr: ogiltigt Kimi Swarm-uppdrag';
  end if;
  if (select count(distinct role) from unnest(p_member_roles) role)
     <> array_length(p_member_roles,1) then
    raise exception 'kain_spärr: swarmroller måste vara unika';
  end if;
  foreach v_role in array p_member_roles loop
    if v_role is null or v_role !~ '^[a-z0-9][a-z0-9_-]{1,31}$' then
      raise exception 'kain_spärr: ogiltig swarmroll';
    end if;
    v_roles := v_roles || jsonb_build_array(v_role);
  end loop;
  return zeus_kain_uppdrag_skapa_v2(
    p_workspace_slug,
    p_idempotency_key,
    'kimi-swarm-v1',
    jsonb_build_object(
      'contract_version',1,
      'kind','kimi_swarm',
      'goal',btrim(p_goal),
      'member_roles',v_roles,
      'timeout_seconds',p_timeout_seconds,
      'output_schema','kimi_swarm_result_v1',
      'mode','analysis_only'
    ),
    round(p_budget_sek,4),
    2,
    p_priority
  );
end $$;

revoke all on function zeus_kimi_swarm_skapa_v1(text,text,text,text[],numeric,integer,integer)
  from public,anon,service_role;
grant execute on function zeus_kimi_swarm_skapa_v1(text,text,text,text[],numeric,integer,integer)
  to authenticated;

create or replace function zeus_kimi_swarm_status_v1(p_uppdrag_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path=public
as $$
declare
  v_job kain_uppdrag%rowtype;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'kain_spärr: bara ägaren läser Kimi Swarm';
  end if;
  select * into v_job from kain_uppdrag
   where id=p_uppdrag_id and agent_profile='kimi-swarm-v1';
  if not found then raise exception 'kain_spärr: swarmuppdraget finns inte'; end if;
  return jsonb_build_object(
    'id',v_job.id,'status',v_job.status,'attempts',v_job.attempts,
    'max_attempts',v_job.max_attempts,'created_at',v_job.created_at,
    'started_at',v_job.started_at,'completed_at',v_job.completed_at,
    'result',v_job.result,'error',v_job.error,'task_id',v_job.task_id
  );
end $$;

revoke all on function zeus_kimi_swarm_status_v1(uuid) from public,anon,service_role;
grant execute on function zeus_kimi_swarm_status_v1(uuid) to authenticated;

create or replace function zeus_selftest_kimi_swarm_v1()
returns table(test text,ok boolean,detalj text)
language plpgsql
security definer
set search_path=public
as $$
declare
  v_key text := 'selftest-swarm-'||substr(replace(gen_random_uuid()::text,'-',''),1,16);
  v_first jsonb; v_dup jsonb; v_job kain_uppdrag%rowtype; v_msg text;
begin
  begin
    v_first := zeus_kimi_swarm_skapa_v1(
      'zeus',v_key,'Granska arkitekturen och redovisa riskerna.',
      array['arkitekt','sakerhet'],0.01,60,100
    );
    v_dup := zeus_kimi_swarm_skapa_v1(
      'zeus',v_key,'Granska arkitekturen och redovisa riskerna.',
      array['arkitekt','sakerhet'],0.01,60,100
    );
    select * into v_job from kain_uppdrag where id=(v_first->>'id')::uuid;
    if v_job.agent_profile <> 'kimi-swarm-v1' or v_job.max_attempts <> 2
       or not (v_dup->>'duplicate')::boolean
       or v_dup->>'id' <> v_first->>'id' then
      v_msg := 'profil, tvåförsöksregel eller idempotens fel';
    elsif not exists(
      select 1 from zeus_uppdrag_reservation
       where task_id=v_job.task_id and status='reserverad' and belopp_sek=0.01
    ) then
      v_msg := 'central budgetreservation saknas';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then v_msg:=coalesce(v_msg,sqlerrm); end if;
  end;
  test:='giltig swarm är budgetbunden, idempotent och har exakt två försök';
  ok:=v_msg is null; detalj:=coalesce(v_msg,'ok'); return next;

  v_msg:=null;
  begin
    perform zeus_kimi_swarm_skapa_v1(
      'zeus',v_key||'-dyr','Detta uppdrag skall nekas av budgettaket.',
      array['arkitekt','sakerhet'],39.81,60,100
    );
    v_msg:='budget över 39,80 accepterades';
  exception when others then
    if sqlerrm not like 'kain_spärr:%39,80%' then v_msg:=sqlerrm; end if;
  end;
  test:='pilotbudgeten stoppar allt över 39,80 kr';
  ok:=v_msg is null; detalj:=coalesce(v_msg,'ok'); return next;

  v_msg:=null;
  begin
    insert into kain_uppdrag(
      workspace_id,idempotency_key,agent_profile,payload,max_attempts
    ) values (
      (select id from zeus_workspaces where slug='zeus'),
      v_key||'-bad','kimi-swarm-v1','{"goal":"för kort"}'::jsonb,2
    );
    v_msg:='ogiltigt payload accepterades';
  exception when others then
    if sqlerrm not like 'kain_spärr:%payloadkontrakt%' then v_msg:=sqlerrm; end if;
  end;
  test:='profiltriggern nekar fritt eller ofullständigt payload';
  ok:=v_msg is null; detalj:=coalesce(v_msg,'ok'); return next;

  test:='ACL: endast authenticated kan anropa ägar-RPC';
  ok:=has_function_privilege(
      'authenticated',
      'zeus_kimi_swarm_skapa_v1(text,text,text,text[],numeric,integer,integer)',
      'execute'
    )
    and not has_function_privilege(
      'anon',
      'zeus_kimi_swarm_skapa_v1(text,text,text,text[],numeric,integer,integer)',
      'execute'
    )
    and not has_function_privilege(
      'service_role',
      'zeus_kimi_swarm_skapa_v1(text,text,text,text[],numeric,integer,integer)',
      'execute'
    );
  detalj:=case when ok then 'ok' else 'fel rättighet' end; return next;
end $$;

revoke all on function zeus_selftest_kimi_swarm_v1() from public,anon,service_role;
grant execute on function zeus_selftest_kimi_swarm_v1() to authenticated;

comment on function zeus_kimi_swarm_skapa_v1(text,text,text,text[],numeric,integer,integer)
is 'Owner-only Kimi Swarm v1: analysis_only, 2–4 roller, max 39,80 kr, exakt två försök.';
