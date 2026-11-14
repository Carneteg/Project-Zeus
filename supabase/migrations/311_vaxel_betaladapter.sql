-- 311: one atomic reservation + log receipt per logical request/attempt.
-- Requires 167, 170, 247, 273
-- No pilot, worker, dispatch or production setting is activated here.
do $preflight311$
begin
  if (select md5(prosrc) from pg_proc where oid='public.zeus_v5_vaxel_guard()'::regprocedure)
     not in ('87e2d840ca810d9bced1619ba977db94','b47d017a1b5758826a641d973bf254bd') then
    raise exception '311: okänd V5-föreversion';
  end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace
    where n.nspname='public' and p.proname='zeus_vaxel_reservera_311'
      and (p.oid<>coalesce(to_regprocedure('public.zeus_vaxel_reservera_311(jsonb,text,text,integer,uuid,boolean)'),0)
        or md5(p.prosrc)<>'7c7c7dfedcb95d8e19bc253a8a35fc31')) then
    raise exception '311: okänd betaladapter-föreversion';
  end if;
  if to_regclass('public.zeus_vaxel_forsok_311') is not null
    and to_regprocedure('public.zeus_vaxel_reservera_311(jsonb,text,text,integer,uuid,boolean)') is null then
    raise exception '311: ofullständig tidigare installation';
  end if;
  if exists(select 1 from pg_proc where oid=to_regprocedure('public.zeus_selftest_betaladapter_311()')
    and md5(prosrc)<>'ea7352b948462a254a01c46ce838871f') then
    raise exception '311: okänd självtest-föreversion';
  end if;
end $preflight311$;

create table if not exists public.zeus_vaxel_forsok_311 (
  workspace_id uuid not null references public.zeus_workspaces(id),
  request_key text not null check (length(request_key) between 8 and 200),
  forsok integer not null check (forsok > 0),
  http_id uuid not null,
  http_forsok integer not null check (http_forsok between 1 and 100),
  request_sha256 text not null check (request_sha256 ~ '^[0-9a-f]{64}$'),
  rad_sha256 text not null check (rad_sha256 ~ '^[0-9a-f]{64}$'),
  log_id uuid not null unique references public.zeus_vaxel_log(id),
  primary key (workspace_id, request_key, forsok),
  unique (workspace_id, request_key, http_id, http_forsok)
);
alter table public.zeus_vaxel_forsok_311 enable row level security;
revoke all on public.zeus_vaxel_forsok_311 from public, anon, authenticated, service_role;

create or replace function public.zeus_vaxel_reservera_311(
  p_rad jsonb, p_request_key text, p_request_sha256 text, p_forsok integer,
  p_http_id uuid default null, p_v5_verified boolean default false
) returns jsonb language plpgsql security definer set search_path = public, pg_temp as $$
declare
  r public.zeus_vaxel_log%rowtype;
  l public.zeus_vaxel_log%rowtype;
  f public.zeus_vaxel_forsok_311%rowtype;
  p public.zeus_v5_piloter%rowtype;
  reservation jsonb;
  rad_hash text;
  attempt_key text;
  last_ordinal integer;
  local_ordinal integer;
  global_ordinal integer;
begin
  if public.zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara servern reserverar betalsteg';
  end if;
  if p_rad is null or jsonb_typeof(p_rad) <> 'object'
     or p_request_key is null or length(p_request_key) not between 8 and 200
     or p_request_sha256 is null or p_request_sha256 !~ '^[0-9a-f]{64}$'
     or p_http_id is null or p_forsok is null or p_forsok not between 1 and 100 then
    raise exception 'zeus_spärr: ogiltig betalstegsidentitet';
  end if;
  if exists (select 1 from jsonb_object_keys(p_rad) k where k <> all(array[
    'workspace_id','task_id','klass','provider','model','steg','kritisk','topp',
    'exekverare','prompt_version','trace_id','kostnad_sek','idempotency_key',
    'styrkontrakt_version','styrkontrakt_sha256','styrkontrakt_undantag',
    'beslutsschema_sha256','max_tokens','max_uses'])) then
    raise exception 'zeus_spärr: oväntat fält i betalsteget';
  end if;
  r := jsonb_populate_record(null::public.zeus_vaxel_log, p_rad);
  if r.workspace_id is null then raise exception 'zeus_spärr: arbetsyta saknas'; end if;
  if r.idempotency_key is not null and r.idempotency_key<>p_request_key then
    raise exception 'zeus_spärr: olika logisk requestnyckel och loggnyckel';
  end if;
  -- Same budget-before-pilot order as the INSERT guards.
  perform public.zeus_budget_globalt_lasa();
  -- The same identity is serialized even after a lost response or across workers.
  perform pg_advisory_xact_lock(hashtextextended(r.workspace_id::text || ':' || p_request_key, 311));
  rad_hash := encode(sha256(convert_to((p_rad - 'trace_id' - 'exekverare')::text, 'UTF8')), 'hex');
  select * into f from public.zeus_vaxel_forsok_311
   where workspace_id=r.workspace_id and request_key=p_request_key and http_id=p_http_id and http_forsok=p_forsok;
  if found then
    if (f.request_sha256,f.rad_sha256) is distinct from (p_request_sha256,rad_hash) then
      raise exception 'zeus_redan_kort: idempotensnyckeln har annat innehåll';
    end if;
    return jsonb_build_object('duplicate',true,'request_key',p_request_key,
      'request_sha256',p_request_sha256,'forsok',p_forsok,'http_id',p_http_id,'ordinal',f.forsok);
  end if;
  if exists (select 1 from public.zeus_vaxel_forsok_311 x
      join public.zeus_vaxel_log v on v.id=x.log_id
      where x.workspace_id=r.workspace_id and x.request_key=p_request_key
        and (x.request_sha256<>p_request_sha256 or v.status<>'fel' or v.kostnad_sek<>0)) then
    raise exception 'zeus_redan_kort: tidigare betalsteg måste stämmas av före nytt anrop';
  end if;
  select coalesce(max(x.forsok),0) into last_ordinal from public.zeus_vaxel_forsok_311 x
    where x.workspace_id=r.workspace_id and x.request_key=p_request_key;
  select coalesce(max(x.http_forsok),0) into local_ordinal from public.zeus_vaxel_forsok_311 x
    where x.workspace_id=r.workspace_id and x.request_key=p_request_key and x.http_id=p_http_id;
  if p_forsok<>local_ordinal+1 then raise exception 'zeus_spärr: fel försöksordinal'; end if;
  global_ordinal:=last_ordinal+1;
  -- Preserve existing recovery/research log keys; V5 needs a distinct key per attempt.
  if (select count(*) from public.zeus_v5_piloter p0 where p0.bygg_task_id=r.task_id
      or exists(select 1 from public.agent_tasks t where t.id=r.task_id and t.rad_id=p0.rad_id))>1 then
    raise exception 'zeus_spärr: uppdraget matchar flera piloter';
  end if;
  select p0.* into p from public.zeus_v5_piloter p0
   where p0.bygg_task_id=r.task_id or exists
     (select 1 from public.agent_tasks t where t.id=r.task_id and t.rad_id=p0.rad_id)
   order by p0.id limit 1 for update;
  if found then
    if p_v5_verified is distinct from true then
      raise exception 'zeus_v5_prisbevis_saknas: piloten kräver verifierat live- och prisbevis';
    end if;
    if r.idempotency_key is null then
      raise exception 'zeus_spärr: V5 kräver anroparens stabila idempotensnyckel';
    end if;
    if r.klass='research' or r.klass='typat_beslut' then
      raise exception 'zeus_spärr: V5 kräver en vanlig verifierad prisreservation';
    end if;
    attempt_key := 'v5:' || encode(sha256(convert_to(r.workspace_id::text||':'||p_request_key,'UTF8')),'hex') || ':' || global_ordinal;
    reservation := public.zeus_v5_betalsteg_reservera(p.markor,r.task_id,
      case when p.bygg_task_id=r.task_id then 'bygge' else 'rad' end,
      attempt_key,r.provider,r.model,r.kostnad_sek);
    if reservation->>'duplicate' is distinct from 'false' then
      raise exception 'zeus_spärr: betalsteget är redan reserverat';
    end if;
    r.idempotency_key:=attempt_key;
  end if;
  -- Both existing BEFORE guards and the V5 AFTER guard run in this transaction.
  insert into public.zeus_vaxel_log (workspace_id,task_id,klass,provider,model,steg,kritisk,topp,
    exekverare,prompt_version,trace_id,kostnad_sek,idempotency_key,styrkontrakt_version,
    styrkontrakt_sha256,styrkontrakt_undantag,beslutsschema_sha256,max_tokens,max_uses)
  values (r.workspace_id,r.task_id,r.klass,r.provider,r.model,coalesce(r.steg,1),coalesce(r.kritisk,false),coalesce(r.topp,false),
    r.exekverare,r.prompt_version,r.trace_id,r.kostnad_sek,r.idempotency_key,r.styrkontrakt_version,
    r.styrkontrakt_sha256,r.styrkontrakt_undantag,r.beslutsschema_sha256,r.max_tokens,r.max_uses)
  returning * into l;
  insert into public.zeus_vaxel_forsok_311 values
    (r.workspace_id,p_request_key,global_ordinal,p_http_id,p_forsok,p_request_sha256,rad_hash,l.id);
  return jsonb_build_object('duplicate',false,'request_key',p_request_key,
    'request_sha256',p_request_sha256,'forsok',p_forsok,'http_id',p_http_id,'ordinal',global_ordinal,'v5',p.id is not null,'rad',to_jsonb(l));
end $$;
revoke all on function public.zeus_vaxel_reservera_311(jsonb,text,text,integer,uuid,boolean) from public,anon,authenticated;
grant execute on function public.zeus_vaxel_reservera_311(jsonb,text,text,integer,uuid,boolean) to service_role;



-- Preserve 167 settlement and pilot guards; add only free skip handling.
create or replace function public.zeus_v5_vaxel_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  p public.zeus_v5_piloter%rowtype;
  s public.zeus_v5_betalsteg%rowtype;
  v_modell numeric;
  v_over boolean;
  v_osaker boolean;
begin
  -- No provider is called for a skip. A free log never consumes a paid step.
  if new.status = 'hoppad' then
    if tg_op='UPDATE' and old.status<>'hoppad' then
      raise exception 'zeus_spärr: ett betalt steg blir inte ett obetalt överhopp';
    end if;
    if new.kostnad_sek is distinct from 0 or coalesce(new.tokens_in,0)<>0
       or coalesce(new.tokens_out,0)<>0 or coalesce(new.cache_las_tokens,0)<>0
       or coalesce(new.cache_skriv_tokens,0)<>0 or coalesce(new.web_search_requests,0)<>0 then
      raise exception 'zeus_spärr: ett obetalt överhopp har ingen förbrukning';
    end if;
    return new;
  end if;
  select p0.* into p from public.zeus_v5_piloter p0
  where p0.bygg_task_id = new.task_id
     or exists (select 1 from public.agent_tasks t where t.id = new.task_id and t.rad_id = p0.rad_id)
  order by p0.id limit 1 for update;
  if not found then return new; end if;
  if new.idempotency_key is null then
    raise exception 'zeus_spärr: pilotbundet modellanrop saknar aktiv reservation/idempotens';
  end if;
  select * into s from public.zeus_v5_betalsteg
   where pilot_id = p.id and task_id = new.task_id
     and idempotency_key = new.idempotency_key
   for update;
  if not found or (s.provider, s.model) is distinct from (new.provider, new.model) then
    raise exception 'zeus_spärr: pilotens betalsteg saknas eller gäller annan modell';
  end if;
  if tg_op = 'INSERT' then
    if p.reservationslage <> 'aktiv' or s.status <> 'reserverad'
       or s.kostnadstak_sek < new.kostnad_sek
       or s.pris_kontrollerad_at < now() - interval '6 hours' then
      raise exception 'zeus_spärr: pilotens reservation är stängd, förbrukad, gammal eller för liten';
    end if;
    perform set_config('zeus.v5_fn', '1', true);
    update public.zeus_v5_betalsteg
       set status = 'forbrukad', vaxel_log_id = new.id where id = s.id;
    perform set_config('zeus.v5_fn', '', true);
  elsif s.status <> 'forbrukad' or s.vaxel_log_id is distinct from new.id then
    raise exception 'zeus_spärr: settlement saknar exakt förbrukad v5-reservation';
  end if;

  select coalesce(sum(case
           when x.status = 'reserverad' then x.kostnadstak_sek
           when v.status in ('reserverad', 'osaker') then greatest(x.kostnadstak_sek, v.kostnad_sek)
           else v.kostnad_sek end), 0),
         coalesce(bool_or(x.status = 'forbrukad' and v.status not in ('reserverad', 'osaker')
                          and v.kostnad_sek > x.kostnadstak_sek), false),
         coalesce(bool_or(v.status = 'osaker'), false)
    into v_modell, v_over, v_osaker
    from public.zeus_v5_betalsteg x
    left join public.zeus_vaxel_log v on v.id = x.vaxel_log_id
    where x.pilot_id = p.id;
  -- En enda okänd leverantörseffekt stänger hela kedjan även om den bevarade
  -- reservationen fortfarande ryms under 39,80. Inga fler betalsteg eller
  -- dispatch får då passera de aktiva reservationsgrindarna.
  if v_osaker or v_over or v_modell + p.runner_reserv_sek > p.max_total_sek then
    perform set_config('zeus.v5_fn', '1', true);
    update public.zeus_v5_piloter
       set reservationslage = 'okand_kostnad', lage = 'okand_kostnad'
     where id = p.id and reservationslage <> 'frislappt';
    perform set_config('zeus.v5_fn', '', true);
  end if;
  return new;
end $$;

-- Production-safe boundary checks; full transaction/race cases run in tests/db.
create or replace function public.zeus_selftest_betaladapter_311()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path = public,pg_temp as $$
declare message text;
begin
  begin
    test:='311 ledger is RLS and inaccessible to API roles';
    ok:=(select relrowsecurity from pg_class where oid='public.zeus_vaxel_forsok_311'::regclass)
      and not has_table_privilege('anon','public.zeus_vaxel_forsok_311','SELECT')
      and not has_table_privilege('authenticated','public.zeus_vaxel_forsok_311','INSERT')
      and not has_table_privilege('service_role','public.zeus_vaxel_forsok_311','UPDATE');
    detalj:=null; return next;
    test:='311 RPC is server only';
    ok:=not has_function_privilege('anon','public.zeus_vaxel_reservera_311(jsonb,text,text,integer,uuid,boolean)','EXECUTE')
      and not has_function_privilege('authenticated','public.zeus_vaxel_reservera_311(jsonb,text,text,integer,uuid,boolean)','EXECUTE')
      and has_function_privilege('service_role','public.zeus_vaxel_reservera_311(jsonb,text,text,integer,uuid,boolean)','EXECUTE');
    return next;
    perform set_config('request.jwt.claims','{"role":"authenticated"}',true);
    message:=null;
    begin perform public.zeus_vaxel_reservera_311('{}','boundary311',repeat('a',64),1,'00000000-0000-4000-8000-000000000311',false);
    exception when others then message:=sqlerrm; end;
    test:='311 authenticated request denied'; ok:=position('bara servern' in message)>0; return next;
    perform set_config('request.jwt.claims','{"role":"service_role"}',true);
    message:=null;
    begin perform public.zeus_vaxel_reservera_311(null,'boundary311',repeat('a',64),1,'00000000-0000-4000-8000-000000000311',false);
    exception when others then message:=sqlerrm; end;
    test:='311 missing row denied'; ok:=position('ogiltig betalstegsidentitet' in message)>0; return next;
    message:=null;
    begin perform public.zeus_vaxel_reservera_311('{}','boundary311',repeat('a',64),0,'00000000-0000-4000-8000-000000000311',false);
    exception when others then message:=sqlerrm; end;
    test:='311 zero ordinal denied'; ok:=position('ogiltig betalstegsidentitet' in message)>0; return next;
    message:=null;
    begin perform public.zeus_vaxel_reservera_311('{"status":"klar"}','boundary311',repeat('a',64),1,'00000000-0000-4000-8000-000000000311',false);
    exception when others then message:=sqlerrm; end;
    test:='311 terminal status injection denied'; ok:=position('oväntat fält' in message)>0; return next;
    raise exception 'zeus_selftest_rollback';
  exception when raise_exception then
    if sqlerrm<>'zeus_selftest_rollback' then raise; end if;
  end;
end $$;
revoke all on function public.zeus_selftest_betaladapter_311() from public,anon,authenticated,service_role;
