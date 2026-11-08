-- Kör efter 261 och 253. Ny behörighet: separat läskvitto, ingen ändring av ägarspärrar.
-- C-listad. Ej i drift. service_role används bara internt av den OIDC-autentiserade läsmäklaren.
do $$ begin
  if to_regprocedure('public.zeus_agarens_session()') is null or to_regclass('public.zeus_utredning') is null then
    raise exception '267 kräver 253 och 261';
  end if;
end $$;

create or replace function public.zeus_kontrollkvitto(p_task_id uuid)
returns jsonb language plpgsql stable security definer set search_path = pg_catalog, public as $$
declare
  t public.agent_tasks;
  ws uuid;
  arende uuid;
  ids uuid[];
  n bigint;
  uncertain bigint;
  unknown_amount bigint;
  booked numeric;
  reserved numeric;
  report jsonb;
begin
  -- Ingen ägarclaim kan ge direkt SQL/MCP en ägarsession. Samma gäller mäklarens serverroll.
  if not (public.zeus_agarens_session() or
      (session_user::text = 'authenticator' and public.zeus_request_role() = 'service_role')) then
    raise insufficient_privilege using message = 'zeus_spärr: kontrollkvitto kräver verifierad identitet';
  end if;
  select id into ws from public.zeus_workspaces where slug = 'zeus';
  select * into t from public.agent_tasks where id = p_task_id and workspace_id = ws;
  if t.id is null then raise no_data_found using message = 'kontrollkvitto: uppdrag saknas'; end if;
  select arende_id into arende from public.zeus_utredning where task_id = t.id;
  select array_agg(x.id order by x.created_at, x.id) into ids from public.agent_tasks x
    where x.workspace_id = ws and (x.id = t.id or exists (
      select 1 from public.zeus_utredning u where u.arende_id = arende and u.task_id = x.id));
  -- Ingen dold trunkering: ett för stort kvitto avslås i stället för att ge en falsk slutavräkning.
  if cardinality(ids) > 20 or
      (select count(*) from public.zeus_vaxel_log where task_id = any(ids)) > 200 or
      (select count(*) from public.zeus_moln_korningar where task_id = any(ids)) > 100 then
    raise program_limit_exceeded using message = 'kontrollkvitto: rapporten är för stor';
  end if;
  select count(*), count(*) filter (where status in ('reserverad','osaker') or kostnad_sek is null
      or kostnad_sek::text in ('NaN','Infinity','-Infinity') or kostnad_sek < 0),
    count(*) filter (where kostnad_sek is null or kostnad_sek::text in ('NaN','Infinity','-Infinity') or kostnad_sek < 0),
    sum(kostnad_sek) filter (where status in ('klar','fel') and kostnad_sek >= 0
      and kostnad_sek::text not in ('NaN','Infinity','-Infinity')),
    sum(kostnad_sek) filter (where status in ('reserverad','osaker') and kostnad_sek >= 0
      and kostnad_sek::text not in ('NaN','Infinity','-Infinity'))
    into n, uncertain, unknown_amount, booked, reserved from public.zeus_vaxel_log where task_id = any(ids);
  report := jsonb_build_object('contract_version',1,'snapshot_at',statement_timestamp(),
    'source','db','workspace','zeus','task_id',t.id,'arende_id',arende,
    'arende_status',(select a.status from public.zeus_arende a where a.id = arende),
    'tasks',(select jsonb_agg(jsonb_build_object('id',x.id,'status',x.status,
      'created_at',x.created_at,'completed_at',x.completed_at) order by x.created_at,x.id)
      from public.agent_tasks x where x.id = any(ids)),
    'attempts',coalesce((select jsonb_agg(jsonb_build_object('task_id',u.task_id,'attempt',u.forsok,
      'status',u.status,'provider',u.leverantor,'model',u.modell,'action',u.atgard,'reason',u.orsak)
      order by u.forsok,u.id) from public.zeus_utredning u where u.task_id = any(ids)),'[]'),
    'calls',coalesce((select jsonb_agg(jsonb_build_object('id',l.id,'task_id',l.task_id,'status',l.status,
      'provider',l.provider,'model',l.model,'created_at',l.created_at,'updated_at',l.updated_at)
      order by l.created_at,l.id) from public.zeus_vaxel_log l where l.task_id = any(ids)),'[]'),
    'runs',coalesce((select jsonb_agg(jsonb_build_object('id',m.id,'task_id',m.task_id,
      'status',m.status,'github_run_id',m.github_run_id,'started_at',m.startad_at,'completed_at',m.klar_at)
      order by m.begard_at,m.id) from public.zeus_moln_korningar m where m.task_id = any(ids)),'[]'),
    'accounting',jsonb_build_object('booked_sek',case when n > 0 and unknown_amount = 0 then coalesce(booked,0) end,
      'reserved_sek',case when unknown_amount = 0 then coalesce(reserved,0) end,'uncertain_calls',uncertain,'call_count',n,
      'settled',n > 0 and uncertain = 0 and unknown_amount = 0 and not exists (
        select 1 from public.zeus_moln_korningar m where m.task_id = any(ids) and m.status in ('begard','startad')) and not exists (
        select 1 from public.agent_tasks x where x.id = any(ids) and x.status not in ('completed','failed','cancelled'))));
  return report;
end $$;
revoke all on function public.zeus_kontrollkvitto(uuid) from public, anon, authenticated, service_role;
grant execute on function public.zeus_kontrollkvitto(uuid) to authenticated, service_role;
comment on function public.zeus_kontrollkvitto(uuid) is
  'Fixed read-only Zeus task/incident receipt. No prompts, results, free errors, SQL input or writes. Existing driftstatus unchanged.';

create or replace function public.zeus_selftest_kontrollkvitto_267()
returns table(test text, ok boolean, detalj text) language sql stable security definer
set search_path = pg_catalog, public as $$
  select 'anon nekas',not has_function_privilege('anon','public.zeus_kontrollkvitto(uuid)','execute'),'ACL'
  union all select 'ägaren kan anropa',has_function_privilege('authenticated','public.zeus_kontrollkvitto(uuid)','execute'),'session kontrolleras i kroppen'
  union all select 'mäklaren kan anropa',has_function_privilege('service_role','public.zeus_kontrollkvitto(uuid)','execute'),'session kontrolleras i kroppen'
  union all select 'stabil läsning',provolatile = 's','ingen skrivning tillåts av STABLE' from pg_proc where oid='public.zeus_kontrollkvitto(uuid)'::regprocedure
  union all select 'fast sökväg',proconfig @> array['search_path=pg_catalog, public'],'search_path' from pg_proc where oid='public.zeus_kontrollkvitto(uuid)'::regprocedure
  union all select 'ägarkontrollen oförändrad',not has_function_privilege('service_role','public.zeus_driftstatus()','execute'),'maskinidentiteten får inte driftstatus';
$$;
revoke all on function public.zeus_selftest_kontrollkvitto_267() from public, anon, authenticated, service_role;
