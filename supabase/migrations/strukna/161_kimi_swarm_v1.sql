-- 161: versionsbunden Kimi Swarm-profil ovanpå Kain 154–156 och Zeus-dialog 160.
-- Analys-only, ägarstyrd, max 39,80 kr och exakt två claim-försök.

alter table kain_tokens
  add column if not exists agent_profiles text[];
alter table kain_tokens
  add column if not exists hard_runtime_cap_sek numeric;
do $constraint$
begin
  if not exists(
    select 1 from pg_constraint
     where conrelid='kain_tokens'::regclass
       and conname='kain_tokens_agent_profiles_check'
  ) then
    alter table kain_tokens add constraint kain_tokens_agent_profiles_check
      check (
        agent_profiles is null or (
          cardinality(agent_profiles) between 1 and 10
          and array_position(agent_profiles,null) is null
          and (not ('kimi-swarm-v1'=any(agent_profiles)) or cardinality(agent_profiles)=1)
        )
      );
  end if;
end $constraint$;

do $constraint$
begin
  if not exists(
    select 1 from pg_constraint
     where conrelid='kain_tokens'::regclass
       and conname='kain_tokens_hard_runtime_cap_check'
  ) then
    alter table kain_tokens add constraint kain_tokens_hard_runtime_cap_check
      check (hard_runtime_cap_sek is null or hard_runtime_cap_sek > 0);
  end if;
end $constraint$;

-- Profilen följer tokenens explicita allowlist. Därmed kan en dedikerad
-- swarm-instans aldrig claima kain-main och omvänt.
create or replace function kain_claim(
  p_token uuid,
  p_instance text,
  p_lease_seconds integer default 300
) returns setof kain_uppdrag
language plpgsql
security definer
set search_path=public
as $$
declare
  v_token kain_tokens;
  v_job kain_uppdrag%rowtype;
  v_event text;
begin
  v_token := kain_token_valid(p_token);
  if p_instance !~ '^[a-zA-Z0-9._-]{1,64}$' then
    raise exception 'kain_spärr: ogiltigt instansnamn';
  end if;
  if p_lease_seconds < 60 or p_lease_seconds > 3600 then
    raise exception 'kain_spärr: lease måste vara 60–3600 sekunder';
  end if;
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean,false) then
    raise exception 'kain_spärr: nödstopp';
  end if;
  perform kain_instans_puls_spara(p_token,p_instance,'claim',null);
  select t.* into v_job
    from kain_uppdrag t
    join agent_tasks a on a.id=t.task_id
    join zeus_uppdrag_reservation r on r.task_id=a.id
   where t.workspace_id=any(v_token.workspace_ids)
     and (
       (v_token.agent_profiles is null and t.agent_profile <> 'kimi-swarm-v1')
       or t.agent_profile=any(coalesce(v_token.agent_profiles,'{}'::text[]))
     )
     and (
       t.agent_profile <> 'kimi-swarm-v1'
       or (
         v_token.hard_runtime_cap_sek is not null
         and v_token.hard_runtime_cap_sek <= (t.payload ->> 'budget_cap_sek')::numeric
       )
     )
     and a.workspace_id=t.workspace_id
     and a.kostnadsvag='direkt'
     and a.status in ('claimed','running')
     and r.status='reserverad'
     and ((t.status='pending' and t.run_after<=now())
       or (t.status in ('claimed','running') and t.lease_until<now()))
   order by t.priority,t.created_at
   limit 1 for update of t skip locked;
  if not found then return; end if;
  if v_job.attempts+1>v_job.max_attempts then
    update kain_uppdrag set status='failed',error='max_attempts',completed_at=now()
     where id=v_job.id;
    update agent_tasks set status='pending',claimed_by=null,claimed_at=null
     where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','1',true);
    update agent_tasks set status='failed',cost_sek=null,i_felko=true,felko_at=now(),
      felko_orsak='Kain nådde max_attempts' where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','',true);
    perform kain_event_logga(v_job.id,'fel','{"orsak":"max_attempts"}'::jsonb);
    return;
  end if;
  if v_job.fence>=9007199254740991 then
    raise exception 'kain_spärr: fencing-räknaren är uttömd';
  end if;
  v_event:=case when v_job.status in ('claimed','running') then 'aterhamtad' else 'claimed' end;
  update kain_uppdrag set status='claimed',claimed_by=p_instance,claimed_at=now(),
    lease_until=now()+make_interval(secs=>p_lease_seconds),heartbeat_at=now(),
    attempts=attempts+1,fence=fence+1,started_at=coalesce(started_at,now()),run_after=now()
   where id=v_job.id returning * into v_job;
  perform kain_instans_puls_spara(p_token,p_instance,'claim',v_job.id);
  perform kain_event_logga(v_job.id,v_event,
    jsonb_build_object('instance',p_instance,'attempt',v_job.attempts,'fence',v_job.fence));
  return next v_job;
end $$;

-- Historiska 149 gjorde jobbraden till 0 även när det verifierade
-- leverantörsbeloppet saknades. NULL betyder okänd även här.
alter table kain_uppdrag alter column cost_sek drop not null;

create or replace function kain_slutfor(
  p_token uuid,p_uppdrag_id uuid,p_instance text,p_fence bigint,
  p_status text,p_result jsonb default null,p_error text default null,
  p_tokens_in integer default 0,p_tokens_out integer default 0,
  p_cost_sek numeric default null
) returns jsonb
language plpgsql
security definer
set search_path=public
as $$
declare v_job kain_uppdrag%rowtype;
begin
  if p_status not in ('completed','failed') then raise exception 'kain_spärr: status måste vara completed eller failed'; end if;
  if p_result is not null and octet_length(p_result::text)>262144 then raise exception 'kain_spärr: resultat överstiger 256 KiB'; end if;
  if p_error is not null and char_length(p_error)>2000 then raise exception 'kain_spärr: feltext överstiger 2000 tecken'; end if;
  if coalesce(p_tokens_in,0)<0 or coalesce(p_tokens_out,0)<0 or coalesce(p_cost_sek,0)<0 then
    raise exception 'kain_spärr: räknare får inte vara negativa';
  end if;
  v_job:=kain_minneskontroll(p_token,p_uppdrag_id,p_instance,p_fence);
  if v_job.task_id is null then raise exception 'kain_spärr: uppdraget saknar budgetbindning'; end if;
  update kain_uppdrag set status=p_status,
    result=case when p_status='completed' then p_result end,
    error=case when p_status='failed' then p_error end,
    tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=p_cost_sek,
    completed_at=clock_timestamp()
   where id=v_job.id and fence=p_fence;
  if p_status='completed' then
    update agent_tasks set status='completed',result=coalesce(p_result,'{}'::jsonb)::text,
      error=null,tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=p_cost_sek,
      completed_at=clock_timestamp() where id=v_job.task_id;
  elsif p_cost_sek is not null then
    update agent_tasks set status='cancelled',error='kain_terminal: '||coalesce(p_error,'okänt fel'),
      tokens_in=p_tokens_in,tokens_out=p_tokens_out,cost_sek=p_cost_sek,
      completed_at=clock_timestamp() where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','1',true);
    update agent_tasks set status='failed',i_felko=true,felko_at=now(),
      felko_orsak='Kain avslutade uppdraget som failed' where id=v_job.task_id;
    perform set_config('zeus.uppdrag_fn','',true);
  else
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
       'timeout_seconds','output_schema','mode','budget_cap_sek',
       'model','max_output_tokens'
     ]::text[] <> '{}'::jsonb
     or new.payload ->> 'contract_version' <> '1'
     or new.payload ->> 'kind' <> 'kimi_swarm'
     or new.payload ->> 'output_schema' <> 'kimi_swarm_result_v1'
     or new.payload ->> 'mode' <> 'analysis_only'
     or jsonb_typeof(new.payload -> 'goal') <> 'string'
     or char_length(btrim(new.payload ->> 'goal')) not between 10 and 8000
     or jsonb_typeof(new.payload -> 'member_roles') <> 'array'
     or jsonb_array_length(new.payload -> 'member_roles') not between 2 and 3
     or jsonb_typeof(new.payload -> 'timeout_seconds') <> 'number'
     or (new.payload ->> 'timeout_seconds') !~ '^[0-9]+$'
     or (new.payload ->> 'timeout_seconds')::integer not between 60 and 600
     or new.payload ->> 'model' <> 'moonshot/kimi-k3'
     or new.payload ->> 'max_output_tokens' <> '2048'
     or jsonb_typeof(new.payload -> 'budget_cap_sek') <> 'number'
     or (new.payload ->> 'budget_cap_sek')::numeric <= 0
     or (new.payload ->> 'budget_cap_sek')::numeric > 39.8 then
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
         'member_reports','synthesis','usage_evidence','passes'
       ]::text[] <> '{}'::jsonb
       or new.result ->> 'contract_version' <> '1'
       or new.result ->> 'kind' <> 'kimi_swarm_result'
       or new.result ->> 'job_id' <> new.id::text
       or jsonb_typeof(new.result -> 'member_reports') <> 'array'
       or jsonb_array_length(new.result -> 'member_reports') <> v_roles
       or jsonb_typeof(new.result -> 'passes') <> 'array'
       or jsonb_array_length(new.result -> 'passes') <> v_roles + 1
       or jsonb_typeof(new.result -> 'synthesis') <> 'string'
       or char_length(new.result ->> 'synthesis') not between 1 and 6000
       or jsonb_typeof(new.result -> 'usage_evidence') <> 'object'
       or new.result -> 'usage_evidence' - array[
         'observed_cost_usd','sek_per_usd_ceiling','budget_cap_sek'
       ]::text[] <> '{}'::jsonb
       or jsonb_typeof(new.result -> 'usage_evidence' -> 'observed_cost_usd') <> 'number'
       or jsonb_typeof(new.result -> 'usage_evidence' -> 'sek_per_usd_ceiling') <> 'number'
       or jsonb_typeof(new.result -> 'usage_evidence' -> 'budget_cap_sek') <> 'number'
       or (new.result #>> '{usage_evidence,observed_cost_usd}')::numeric < 0
       or new.result #>> '{usage_evidence,sek_per_usd_ceiling}' <> '15.0'
       or (new.result #>> '{usage_evidence,budget_cap_sek}')::numeric
          <> (new.payload ->> 'budget_cap_sek')::numeric
       or (new.result #>> '{usage_evidence,observed_cost_usd}')::numeric * 15
          > (new.payload ->> 'budget_cap_sek')::numeric then
      raise exception 'kain_spärr: ogiltigt kimi-swarm-v1 resultatkontrakt';
    end if;
    if exists (
      select 1 from jsonb_array_elements(new.result -> 'member_reports') with ordinality r(report,n)
      where jsonb_typeof(report) <> 'object'
         or report - array['role','report']::text[] <> '{}'::jsonb
         or jsonb_typeof(report -> 'role') <> 'string'
         or jsonb_typeof(report -> 'report') <> 'string'
         or char_length(report ->> 'report') not between 1 and 40000
         or not (new.payload -> 'member_roles' ? (report ->> 'role'))
         or report ->> 'role' <> new.payload -> 'member_roles' ->> (n::integer-1)
    ) then
      raise exception 'kain_spärr: ogiltig specialistredovisning';
    end if;
    select count(distinct report ->> 'role') into v_roles
      from jsonb_array_elements(new.result -> 'member_reports') report;
    if v_roles <> jsonb_array_length(new.payload -> 'member_roles') then
      raise exception 'kain_spärr: varje swarmroll måste redovisas exakt en gång';
    end if;
    if exists (
      select 1 from jsonb_array_elements(new.result -> 'passes') with ordinality p(pass,n)
      where jsonb_typeof(pass) <> 'object'
         or pass - array[
           'index','phase','role','external_id','observed_cost_usd','response_sha256'
         ]::text[] <> '{}'::jsonb
         or jsonb_typeof(pass -> 'index') <> 'number'
         or pass ->> 'index' <> n::text
         or jsonb_typeof(pass -> 'phase') <> 'string'
         or pass ->> 'phase' not in ('member','synthesis')
         or jsonb_typeof(pass -> 'external_id') <> 'string'
         or char_length(pass ->> 'external_id') not between 1 and 200
         or jsonb_typeof(pass -> 'observed_cost_usd') <> 'number'
         or (pass ->> 'observed_cost_usd')::numeric < 0
         or jsonb_typeof(pass -> 'response_sha256') <> 'string'
         or pass ->> 'response_sha256' !~ '^[0-9a-f]{64}$'
         or (n <= v_roles and (
           pass ->> 'phase' <> 'member'
           or jsonb_typeof(pass -> 'role') <> 'string'
           or pass ->> 'role' <> new.payload -> 'member_roles' ->> (n::integer-1)
         ))
         or (n = v_roles + 1 and (
           pass ->> 'phase' <> 'synthesis'
           or jsonb_typeof(pass -> 'role') <> 'null'
         ))
    ) then
      raise exception 'kain_spärr: ogiltig pass-evidens';
    end if;
    if (select round(sum((pass ->> 'observed_cost_usd')::numeric),8)
          from jsonb_array_elements(new.result -> 'passes') pass)
       <> (new.result #>> '{usage_evidence,observed_cost_usd}')::numeric then
      raise exception 'kain_spärr: passkostnad matchar inte kostnadstelemetrin';
    end if;
    if (select count(distinct pass ->> 'external_id')
          from jsonb_array_elements(new.result -> 'passes') pass) <> v_roles + 1 then
      raise exception 'kain_spärr: varje modellpass måste ha ett unikt externt id';
    end if;
    if exists (
      select 1
        from jsonb_array_elements(new.result -> 'passes') with ordinality p(pass,n)
       where encode(extensions.digest(
         case when n <= v_roles
           then new.result -> 'member_reports' -> (n::integer-1) ->> 'report'
           else new.result ->> 'synthesis'
         end,
         'sha256'
       ),'hex') <> pass ->> 'response_sha256'
    ) then
      raise exception 'kain_spärr: passets svarshash matchar inte redovisningen';
    end if;
    -- Hasharna är serverberäknade, inte självattesterade av runnern.
    new.result:=jsonb_set(
      jsonb_set(
        new.result,
        '{input_sha256}',
        to_jsonb(encode(extensions.digest(new.payload::text,'sha256'),'hex')),
        true
      ),
      '{output_sha256}',
      to_jsonb(encode(extensions.digest(
        jsonb_build_object(
          'member_reports',new.result->'member_reports',
          'synthesis',new.result->'synthesis',
          'passes',new.result->'passes'
        )::text,
        'sha256'
      ),'hex')),
      true
    );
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
  v_workspace uuid;
  v_roles jsonb := '[]'::jsonb;
  v_payload jsonb;
  v_ret jsonb;
  v_job kain_uppdrag%rowtype;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'kain_spärr: bara ägaren startar Kimi Swarm';
  end if;
  select id into v_workspace from zeus_workspaces where slug=p_workspace_slug;
  if v_workspace is null then
    raise exception 'kain_spärr: okänd workspace';
  end if;
  if not exists(
    select 1 from kain_tokens
     where enabled and revoked_at is null
       and (expires_at is null or expires_at>now())
       and 'kimi-swarm-v1'=any(agent_profiles)
       and v_workspace=any(workspace_ids)
       and hard_runtime_cap_sek is not null
       and hard_runtime_cap_sek<=p_budget_sek
  ) then
    raise exception 'kain_spärr: ingen workspace-bunden Kimi-instans med verifierat runtime-tak';
  end if;
  if p_budget_sek is null
     or p_budget_sek::text in ('NaN','Infinity','-Infinity')
     or p_budget_sek <= 0 or p_budget_sek > 39.8 then
    raise exception 'kain_spärr: Kimi Swarm-budget måste vara över 0 och högst 39,80 kr';
  end if;
  if p_goal is null or char_length(btrim(p_goal)) not between 10 and 8000
     or coalesce(array_length(p_member_roles,1),0) not between 2 and 3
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
  v_payload:=jsonb_build_object(
    'contract_version',1,
    'kind','kimi_swarm',
    'goal',btrim(p_goal),
    'member_roles',v_roles,
    'timeout_seconds',p_timeout_seconds,
    'output_schema','kimi_swarm_result_v1',
    'mode','analysis_only',
    'budget_cap_sek',round(p_budget_sek,4),
    'model','moonshot/kimi-k3',
    'max_output_tokens',2048
  );
  v_ret:=zeus_kain_uppdrag_skapa_v2(
    p_workspace_slug,
    p_idempotency_key,
    'kimi-swarm-v1',
    v_payload,
    round(p_budget_sek,4),
    2,
    p_priority
  );
  select * into v_job from kain_uppdrag where id=(v_ret->>'id')::uuid;
  if v_job.payload<>v_payload or v_job.max_attempts<>2
     or not exists(
       select 1 from zeus_uppdrag_reservation
        where task_id=v_job.task_id
          and belopp_sek=round(p_budget_sek,4)
     ) then
    raise exception 'kain_spärr: idempotensnyckeln är bunden till ett annat swarmunderlag';
  end if;
  return v_ret;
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
    'result',v_job.result,'error',v_job.error,'task_id',v_job.task_id,
    'budget_cap_sek',v_job.payload->'budget_cap_sek'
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
    insert into kain_tokens(name,token_sha256,workspace_ids,agent_profiles,hard_runtime_cap_sek)
    values(
      'selftest-swarm-'||substr(v_key,16,12),
      encode(extensions.digest(v_key,'sha256'),'hex'),
      array[(select id from zeus_workspaces where slug='zeus')],
      array['kimi-swarm-v1'],0.01
    );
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
    insert into kain_tokens(name,token_sha256,workspace_ids,agent_profiles,hard_runtime_cap_sek)
    values(
      'selftest-swarm-'||substr(v_key,16,12),
      encode(extensions.digest(v_key,'sha256'),'hex'),
      array[(select id from zeus_workspaces where slug='zeus')],
      array['kimi-swarm-v1'],0.01
    );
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
revoke all on function zeus_selftest_kimi_swarm_v1() from authenticated;

comment on function zeus_kimi_swarm_skapa_v1(text,text,text,text[],numeric,integer,integer)
is 'Owner-only Kimi Swarm v1: analysis_only, 2–3 roller, reservationsgräns 39,80 kr, verifierat externt runtime-tak krävs och exakt två säkra claim-försök.';
