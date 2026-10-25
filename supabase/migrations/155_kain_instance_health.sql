-- 155: Central Kain instance heartbeat and owner-only operational status.
-- The queue and its central reservation remain authoritative. This migration
-- adds observability only; it does not create jobs, tokens or a second budget.

create table kain_instans_puls (
  token_id uuid not null references kain_tokens (id) on delete cascade,
  instance text not null check (instance ~ '^[a-zA-Z0-9._-]{1,64}$'),
  first_seen_at timestamptz not null default clock_timestamp(),
  last_seen_at timestamptz not null default clock_timestamp(),
  last_action text not null check (last_action in ('claim', 'heartbeat')),
  last_job_id uuid references kain_uppdrag (id) on delete set null,
  primary key (token_id, instance)
);

create index kain_instans_puls_last_job
  on kain_instans_puls (last_job_id)
  where last_job_id is not null;

alter table kain_instans_puls enable row level security;
revoke all on table kain_instans_puls from public, anon, authenticated, service_role;

comment on table kain_instans_puls is
  'Server-written Kain liveness signal. Owner reads only through zeus_kain_driftstatus; token ids are never returned.';

create or replace function kain_instans_puls_spara(
  p_token uuid,
  p_instance text,
  p_action text,
  p_job_id uuid default null
) returns void language plpgsql security definer set search_path=public as $$
begin
  if p_instance !~ '^[a-zA-Z0-9._-]{1,64}$'
     or p_action not in ('claim', 'heartbeat') then
    raise exception 'kain_spärr: ogiltig instanspuls';
  end if;

  insert into kain_instans_puls (
    token_id, instance, last_seen_at, last_action, last_job_id
  ) values (
    p_token, p_instance, clock_timestamp(), p_action, p_job_id
  )
  on conflict (token_id, instance) do update set
    last_seen_at = excluded.last_seen_at,
    last_action = excluded.last_action,
    last_job_id = excluded.last_job_id;
end $$;

revoke all on function kain_instans_puls_spara(uuid,text,text,uuid)
  from public, anon, authenticated, service_role;

-- Claim continues to use the queue lock and reservation filter from 154.
-- The pulse is written in the same transaction, including an empty claim.
create or replace function kain_claim(
  p_token uuid,
  p_instance text,
  p_lease_seconds integer default 300
) returns setof kain_uppdrag language plpgsql security definer set search_path=public as $$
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
  if coalesce((zeus_installning('nodstopp') #>> '{}')::boolean, false) then
    raise exception 'kain_spärr: nödstopp';
  end if;

  perform kain_instans_puls_spara(p_token, p_instance, 'claim', null);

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
  perform kain_instans_puls_spara(p_token, p_instance, 'claim', v_job.id);
  perform kain_event_logga(v_job.id, v_event,
    jsonb_build_object('instance',p_instance,'attempt',v_job.attempts,'fence',v_job.fence));
  return next v_job;
end $$;

revoke all on function kain_claim(uuid,text,integer) from public,anon,authenticated;
grant execute on function kain_claim(uuid,text,integer) to service_role;

create or replace function kain_heartbeat(
  p_token uuid,
  p_uppdrag_id uuid,
  p_instance text,
  p_fence bigint,
  p_lease_seconds integer default 300
) returns jsonb language plpgsql security definer set search_path=public as $$
declare
  v_job kain_uppdrag%rowtype;
  v_lease_until timestamptz;
begin
  if p_lease_seconds < 60 or p_lease_seconds > 3600 then
    raise exception 'kain_spärr: lease måste vara 60–3600 sekunder';
  end if;

  v_job := kain_minneskontroll(p_token, p_uppdrag_id, p_instance, p_fence);
  if v_job.status not in ('claimed', 'running') then
    raise exception 'kain_spärr: uppdraget är inte claimat';
  end if;

  v_lease_until := clock_timestamp() + make_interval(secs => p_lease_seconds);
  update kain_uppdrag
     set heartbeat_at = clock_timestamp(),
         lease_until = v_lease_until
   where id = v_job.id
     and fence = p_fence;
  perform kain_instans_puls_spara(p_token, p_instance, 'heartbeat', v_job.id);

  perform kain_event_logga(
    v_job.id,
    'heartbeat',
    jsonb_build_object(
      'instance', p_instance,
      'fence', p_fence,
      'lease_seconds', p_lease_seconds
    )
  );

  return jsonb_build_object(
    'id', v_job.id,
    'fence', p_fence,
    'lease_until', v_lease_until::text
  );
end $$;

revoke all on function kain_heartbeat(uuid,uuid,text,bigint,integer)
  from public,anon,authenticated;
grant execute on function kain_heartbeat(uuid,uuid,text,bigint,integer)
  to service_role;

create or replace function zeus_kain_driftstatus()
returns jsonb language plpgsql stable security definer set search_path=public as $$
declare
  v_instances jsonb;
  v_total integer;
  v_online integer;
  v_stale integer;
  v_offline integer;
  v_pending integer;
  v_active integer;
  v_unknown integer;
  v_unknown_sek numeric;
  v_emergency boolean;
  v_alarms jsonb := '[]'::jsonb;
begin
  if not zeus_is_owner_or_sql() then
    raise exception 'zeus_spärr: bara ägaren ser Kain-driftstatus';
  end if;

  with pulse as (
    select p.instance, p.first_seen_at, p.last_seen_at, p.last_action,
           extract(epoch from (clock_timestamp()-p.last_seen_at))::integer as age_s,
           t.enabled as token_enabled,
           j.id as active_job_id, j.status as active_job_status,
           j.lease_until
      from kain_instans_puls p
      join kain_tokens t on t.id=p.token_id
      left join lateral (
        select k.id,k.status,k.lease_until
          from kain_uppdrag k
         where k.claimed_by=p.instance and k.status in ('claimed','running')
         order by k.heartbeat_at desc nulls last,k.claimed_at desc nulls last
         limit 1
      ) j on true
  ), classified as (
    select *, case
      when not token_enabled then 'offline'
      when age_s <= 120 then 'online'
      when age_s <= 600 then 'stale'
      else 'offline' end as health
    from pulse
  )
  select count(*),
         count(*) filter (where health='online'),
         count(*) filter (where health='stale'),
         count(*) filter (where health='offline'),
         coalesce(jsonb_agg(jsonb_build_object(
           'instance',instance,'health',health,'last_seen_at',last_seen_at,
           'age_s',age_s,'last_action',last_action,
           'active_job_id',active_job_id,'active_job_status',active_job_status,
           'lease_until',lease_until
         ) order by last_seen_at desc),'[]'::jsonb)
    into v_total,v_online,v_stale,v_offline,v_instances
    from classified;

  select count(*) filter (where status='pending'),
         count(*) filter (where status in ('claimed','running'))
    into v_pending,v_active from kain_uppdrag;

  select count(*),coalesce(sum(r.belopp_sek),0)
    into v_unknown,v_unknown_sek
    from zeus_uppdrag_reservation r
    join agent_tasks a on a.id=r.task_id
   where a.source='kain' and r.status='okand_kostnad';

  v_emergency := coalesce((zeus_installning('nodstopp') #>> '{}')::boolean,false);
  if v_emergency then v_alarms:=v_alarms||'"emergency_stop"'::jsonb; end if;
  if v_total=0 then v_alarms:=v_alarms||'"no_instances"'::jsonb; end if;
  if v_total>0 and v_online=0 then v_alarms:=v_alarms||'"no_online_instances"'::jsonb; end if;
  if v_stale>0 then v_alarms:=v_alarms||'"stale_instances"'::jsonb; end if;
  if v_offline>0 then v_alarms:=v_alarms||'"offline_instances"'::jsonb; end if;
  if v_unknown>0 then v_alarms:=v_alarms||'"unknown_cost"'::jsonb; end if;

  return jsonb_build_object(
    'version',1,'generated_at',clock_timestamp(),
    'thresholds',jsonb_build_object('online_s',120,'offline_s',600),
    'emergency_stop',v_emergency,
    'summary',jsonb_build_object(
      'instances',v_total,'online',v_online,'stale',v_stale,'offline',v_offline,
      'redundancy',case when v_online>=2 then 'redundant' when v_online=1 then 'single' else 'none' end,
      'pending_jobs',v_pending,'active_jobs',v_active,
      'unknown_cost_count',v_unknown,'unknown_cost_reserved_sek',v_unknown_sek
    ),
    'alarms',v_alarms,'instances',v_instances
  );
end $$;

revoke all on function zeus_kain_driftstatus() from public,anon,service_role;
grant execute on function zeus_kain_driftstatus() to authenticated;

create or replace function zeus_selftest_kain_instans_puls()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path=public as $$
declare
  v_token uuid;
  v_ws uuid;
  v_status jsonb;
  v_msg text;
begin
  test:='pulstabellen är RLS-låst för externa roller';
  ok := (select relrowsecurity from pg_class where oid='kain_instans_puls'::regclass)
    and not has_table_privilege('anon','kain_instans_puls','SELECT')
    and not has_table_privilege('authenticated','kain_instans_puls','SELECT')
    and not has_table_privilege('service_role','kain_instans_puls','INSERT');
  detalj:=case when ok then 'ok' else 'RLS eller tabell-ACL är för bred' end; return next;

  test:='pulshelpern är endast intern och ägarstatusen är avgränsad';
  ok := not has_function_privilege('public','kain_instans_puls_spara(uuid,text,text,uuid)','EXECUTE')
    and not has_function_privilege('anon','kain_instans_puls_spara(uuid,text,text,uuid)','EXECUTE')
    and not has_function_privilege('authenticated','kain_instans_puls_spara(uuid,text,text,uuid)','EXECUTE')
    and not has_function_privilege('service_role','kain_instans_puls_spara(uuid,text,text,uuid)','EXECUTE')
    and has_function_privilege('authenticated','zeus_kain_driftstatus()','EXECUTE')
    and not has_function_privilege('anon','zeus_kain_driftstatus()','EXECUTE');
  detalj:=case when ok then 'ok' else 'funktions-ACL är fel' end; return next;

  v_msg:=null;
  begin
    select id into v_ws from zeus_workspaces order by created_at limit 1;
    insert into kain_tokens(name,token_sha256,workspace_ids)
    values ('puls-'||substr(replace(gen_random_uuid()::text,'-',''),1,24),
            encode(extensions.digest(gen_random_uuid()::text,'sha256'),'hex'),array[v_ws])
    returning id into v_token;
    perform kain_instans_puls_spara(v_token,'kain-selftest','claim',null);
    perform kain_instans_puls_spara(v_token,'kain-selftest','heartbeat',null);
    if (select count(*) from kain_instans_puls where token_id=v_token and instance='kain-selftest')<>1 then
      v_msg:='upprepad puls skapade flera rader';
    elsif (select last_action from kain_instans_puls where token_id=v_token and instance='kain-selftest')<>'heartbeat' then
      v_msg:='senaste pulsen ersatte inte statusen';
    end if;
    if v_msg is null then
      update kain_instans_puls set last_seen_at=clock_timestamp()-interval '11 minutes'
       where token_id=v_token and instance='kain-selftest';
      v_status:=zeus_kain_driftstatus();
      if v_status->>'version'<>'1'
         or not (v_status->'alarms' ? 'offline_instances')
         or exists (select 1 from jsonb_array_elements(v_status->'instances') x where x ? 'token_id') then
        v_msg:='statuskontrakt, offline-larm eller tokenredigering fel';
      end if;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm<>'zeus_selftest_rollback' then v_msg:=sqlerrm; end if;
  end;
  test:='puls är idempotent; offline larmas utan token-id';
  ok:=v_msg is null;detalj:=coalesce(v_msg,'ok');return next;
  return;
end $$;

revoke all on function zeus_selftest_kain_instans_puls()
  from public,anon,authenticated,service_role;

comment on function zeus_selftest_kain_instans_puls() is
  'Självtest 155: RLS/ACL, idempotent instanspuls och redigerad ägarstatus. Testfixturer rullas tillbaka.';
