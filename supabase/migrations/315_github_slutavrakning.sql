-- 315: GitHub completion and price evidence before final runner accounting.
-- Requires 188, 207, 252, 262, 312
-- No prices, pilots, workers, budgets or credentials are activated here.

do $selftest315$ begin
  if (select md5(prosrc) from pg_proc where oid='public.zeus_selftest_moln_kokopplad()'::regprocedure)
    not in ('603ebc79922e52e9d2bf9fa542fd12ad','a227e275978ae0957a7d41704a6be3a6') then raise exception '315: okänd moln-självtestkälla'; end if;
end $selftest315$;
do $pre315$ begin
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_kostnad_vanta_315' and md5(p.prosrc) not in ('6faf7d4a5f6bf45de8bb461cdd5d1e8a')) then raise exception '315: okänd källa zeus_moln_kostnad_vanta_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_korningar_guard' and md5(p.prosrc) not in ('16b2108ddf105bc843ef27f0634fce35','f6b43418f98524427f10086dc788bdeb')) then raise exception '315: okänd källa zeus_moln_korningar_guard'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_manad_kostnad' and md5(p.prosrc) not in ('4e355e4dfa561d41ea408187b63f8879','4fc29be77cceb213bb2134f7543ac765')) then raise exception '315: okänd källa zeus_moln_manad_kostnad'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_github_koppla_315' and md5(p.prosrc) not in ('92d4a658d1a202050f9d031692627684')) then raise exception '315: okänd källa zeus_github_koppla_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_github_slutavrakna_315' and md5(p.prosrc) not in ('9869403e4b9ded64134dea93d4bae61b')) then raise exception '315: okänd källa zeus_github_slutavrakna_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_selftest_github_avrakning_315' and md5(p.prosrc) not in ('7b23ac41feb6065e568d71bbd25c7540')) then raise exception '315: okänd källa zeus_selftest_github_avrakning_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_klar' and md5(p.prosrc) not in ('bbed37e6016658a8e7076237306cc697','bee5adf431532ad181dfe3c5c2143e40')) then raise exception '315: okänd källa zeus_moln_klar'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_svep' and md5(p.prosrc) not in ('c21b967961487f6351adefa5bd3b1830','b175775ad983c3e67924e44db232aba5')) then raise exception '315: okänd källa zeus_moln_svep'; end if;
end $pre315$;
alter table public.zeus_moln_korningar
  add column if not exists avrakning_kravs_315 boolean not null default false,
  add column if not exists reservation_sek_315 numeric(10,2),
  add column if not exists slutavraknad_at_315 timestamptz,
  add column if not exists github_klar_at_315 timestamptz;
create unique index if not exists zeus_moln_github_run_315 on public.zeus_moln_korningar(github_run_id) where avrakning_kravs_315;
-- Existing history is left intact; every future row requires verified settlement.
alter table public.zeus_moln_korningar alter column avrakning_kravs_315 set default true;

create table if not exists public.zeus_github_priser_315 (
  id uuid primary key default gen_random_uuid(),
  runner_label text not null check (runner_label in ('ubuntu-latest','ubuntu-24.04','ubuntu-22.04')),
  giltig_fran timestamptz not null,
  giltig_till timestamptz not null check (giltig_till>giltig_fran and isfinite(giltig_till) and isfinite(giltig_fran)),
  ore_per_minut numeric(12,6) not null check (ore_per_minut between 0 and 100),
  verifierad_at timestamptz not null check (isfinite(verifierad_at)),
  kalla text not null check (kalla like 'https://%' and length(kalla)<=1000)
);
alter table public.zeus_github_priser_315 enable row level security;
revoke all on public.zeus_github_priser_315 from public,anon,authenticated,service_role;
-- Immutable evidence snapshot; no default/free/estimated price is manufactured.
create table if not exists public.zeus_github_kvitton_315 (
  korning_id uuid primary key references public.zeus_moln_korningar(id),
  github_run_id bigint not null unique,
  receipt jsonb not null,
  priser jsonb not null,
  kostnad_sek numeric(10,2) not null check (kostnad_sek>=0),
  skapad_at timestamptz not null default now()
);
alter table public.zeus_github_kvitton_315 enable row level security;
revoke all on public.zeus_github_kvitton_315 from public,anon,authenticated,service_role;

-- Runs may report their outcome before post-actions finish. That is not a cost receipt.
-- The sweep's timeout and never-started guesses follow the same pending path.
create or replace function public.zeus_moln_kostnad_vanta_315()
returns trigger language plpgsql set search_path=public,pg_temp as $$
begin
  if tg_op='INSERT' then new.avrakning_kravs_315:=true; end if;
  if tg_op='UPDATE' and old.slutavraknad_at_315 is not null then
    new.kostnad_sek:=old.kostnad_sek; new.sekunder:=old.sekunder; new.ore_per_minut:=old.ore_per_minut;
  end if;
  if new.avrakning_kravs_315 and new.slutavraknad_at_315 is null and coalesce(current_setting('zeus.github_avrakning_315',true),'')<>'1' then

    new.reservation_sek_315:=greatest(coalesce(new.reservation_sek_315,0),coalesce(new.kostnad_sek,0),
      case when coalesce((zeus_installning('moln.ore_per_minut')#>>'{}')::numeric,0)<=0 then zeus_budget_globalt_tak()
      else zeus_moln_korning_timeout_min(new.id)*(zeus_installning('moln.ore_per_minut')#>>'{}')::numeric/100 end);
    new.kostnad_sek:=null;
  end if;
  return new;
end $$;
revoke all on function public.zeus_moln_kostnad_vanta_315() from public,anon,authenticated,service_role;
drop trigger if exists a315_kostnad_vantar on public.zeus_moln_korningar;
create trigger a315_kostnad_vantar before insert or update on public.zeus_moln_korningar
  for each row execute function public.zeus_moln_kostnad_vanta_315();

create or replace function zeus_moln_korningar_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'zeus_spärr: en molnkörning tas aldrig bort';
  end if;
  if coalesce(current_setting('zeus.moln_korning_fn', true), '') <> '1' then
    raise exception 'zeus_spärr: molnkörningar skrivs bara av databasens funktioner';
  end if;
  if tg_op = 'INSERT' then
    if new.status <> 'begard' then
      raise exception 'zeus_spärr: en molnkörning börjar alltid som begärd';
    end if;
    return new;
  end if;
  if (new.id, new.task_id, new.forsok, new.begard_at, new.byggorder_id)
     is distinct from (old.id, old.task_id, old.forsok, old.begard_at, old.byggorder_id) then
    raise exception 'zeus_spärr: en molnkörnings identitet ändras aldrig';
  end if;
  if coalesce(current_setting('zeus.github_avrakning_315',true),'')='1' then
    if (to_jsonb(new)-'kostnad_sek'-'sekunder'-'ore_per_minut'-'slutavraknad_at_315'-'github_klar_at_315')
       is distinct from (to_jsonb(old)-'kostnad_sek'-'sekunder'-'ore_per_minut'-'slutavraknad_at_315'-'github_klar_at_315')
       or old.slutavraknad_at_315 is not null or not old.avrakning_kravs_315 then
      raise exception 'zeus_spärr: slutavräkning ändrar bara obokförd kostnad';
    end if;
    return new;
  end if;
  if new.avrakning_kravs_315 is distinct from old.avrakning_kravs_315
     or new.slutavraknad_at_315 is distinct from old.slutavraknad_at_315
     or new.github_klar_at_315 is distinct from old.github_klar_at_315 then
    raise exception 'zeus_spärr: avräkningsidentiteten ändras inte';
  end if;
  if old.status in ('klar', 'misslyckad', 'avbruten') then
    raise exception 'zeus_spärr: en avslutad molnkörning ändras aldrig';
  end if;
  if old.github_run_id is not null and new.github_run_id is distinct from old.github_run_id then
    raise exception 'zeus_spärr: en startad molnkörnings run_id ändras aldrig';
  end if;
  if new.status is distinct from old.status and not (
       (old.status = 'begard' and new.status in ('startad', 'avbruten'))
    or (old.status = 'startad' and new.status in ('klar', 'misslyckad', 'avbruten'))) then
    raise exception 'zeus_spärr: en molnkörning kan inte gå från % till %', old.status, new.status;
  end if;
  if new.status = 'startad' and (new.github_run_id is null or new.startad_at is null) then
    raise exception 'zeus_spärr: en startad molnkörning kräver run_id och starttid';
  end if;
  if new.status in ('klar', 'misslyckad', 'avbruten') and new.klar_at is null then
    raise exception 'zeus_spärr: en avslutad molnkörning kräver sluttid';
  end if;
  return new;
end $$;

create or replace function public.zeus_moln_manad_kostnad()
returns numeric language sql stable security definer set search_path=public,pg_temp as $$
  select coalesce(sum(case
    when avrakning_kravs_315 and slutavraknad_at_315 is null
      then greatest(coalesce(reservation_sek_315,0),coalesce(kostnad_sek,0),
        zeus_moln_korning_timeout_min(id)*coalesce((zeus_installning('moln.ore_per_minut')#>>'{}')::numeric,0)/100)
    when status in ('begard','startad') then greatest(coalesce(kostnad_sek,0),
      zeus_moln_timeout_min()*coalesce((zeus_installning('moln.ore_per_minut')#>>'{}')::numeric,0)/100)
    else coalesce(kostnad_sek,0) end),0)
  from public.zeus_moln_korningar
  where (avrakning_kravs_315 and slutavraknad_at_315 is null)
     or status in ('begard','startad')
     or date_trunc('month',coalesce(github_klar_at_315,klar_at,begard_at) at time zone 'Europe/Stockholm')
        =date_trunc('month',now() at time zone 'Europe/Stockholm');
$$;

-- Bind inside the existing credential step after its gates, before task/model work.
create or replace function public.zeus_github_koppla_315(p_korning uuid,p_run_id bigint)
returns void language plpgsql security definer set search_path=public,pg_temp as $$
declare k zeus_moln_korningar;
begin
  if public.zeus_request_role()<>'service_role' or p_run_id is null or p_run_id<=0 then
    raise exception 'zeus_spärr: bara servern kopplar GitHub-körningen'; end if;
  select * into k from public.zeus_moln_korningar where id=p_korning for update;
  if not found or not k.avrakning_kravs_315 or k.status<>'begard'
    or (k.github_run_id is not null and k.github_run_id<>p_run_id)
    or exists(select 1 from public.zeus_moln_korningar where github_run_id=p_run_id and id<>k.id) then
    raise exception 'zeus_spärr: fel körningsidentitet'; end if;
  perform set_config('zeus.moln_korning_fn','1',true);
  update public.zeus_moln_korningar set github_run_id=p_run_id where id=k.id;
  perform set_config('zeus.moln_korning_fn','',true);
end $$;
revoke all on function public.zeus_github_koppla_315(uuid,bigint) from public,anon,authenticated;
grant execute on function public.zeus_github_koppla_315(uuid,bigint) to service_role;

create or replace function public.zeus_github_slutavrakna_315(p_receipt jsonb)
returns jsonb language plpgsql security definer set search_path=public,pg_temp as $$
declare k zeus_moln_korningar; j jsonb; price zeus_github_priser_315;
  started timestamptz; ended timestamptz; total numeric:=0; seconds_total integer:=0;
  snapshots jsonb:='[]'; latest_end timestamptz; runid bigint; old zeus_github_kvitton_315;
begin
  if public.zeus_request_role()<>'service_role' then raise exception 'zeus_spärr: bara servern slutavräknar'; end if;
  if (p_receipt->>'repository'<>'Carneteg/Project-Zeus' or p_receipt->>'status'<>'completed'
    or p_receipt->>'event'<>'workflow_dispatch' or p_receipt->>'branch'<>'main'
    or (p_receipt->>'attempt')::int<>1 or p_receipt->>'conclusion' not in ('success','failure','cancelled','timed_out','neutral','skipped','startup_failure','action_required','stale')
    or p_receipt->>'sha' !~ '^[0-9a-f]{40}$'
    or p_receipt->>'workflow' not in ('.github/workflows/zeus-cloud-run.yml','.github/workflows/zeus-project-build.yml')
    or jsonb_typeof(p_receipt->'jobs')<>'array' or jsonb_array_length(p_receipt->'jobs')<1
    or jsonb_array_length(p_receipt->'jobs')<> (p_receipt->>'total_count')::int) is not false then
    raise exception 'zeus_spärr: ofullständigt GitHub-avslut'; end if;
  if (p_receipt->>'created_at')::timestamptz is null or (p_receipt->>'updated_at')::timestamptz is null
    or (p_receipt->>'updated_at')::timestamptz>now() then
    raise exception 'zeus_spärr: ogiltig körningstid'; end if;
  runid:=(p_receipt->>'run_id')::bigint;
  perform public.zeus_budget_globalt_lasa();
  lock table public.zeus_github_priser_315 in share mode; -- One stable price set for the entire receipt.
  select * into k from public.zeus_moln_korningar where github_run_id=runid and avrakning_kravs_315 for update;
  if not found then return jsonb_build_object('status','okopplad'); end if;
  if (k.byggorder_id is not null)<>(p_receipt->>'workflow'='.github/workflows/zeus-project-build.yml') then
    raise exception 'zeus_spärr: fel arbetsflöde'; end if;
  select * into old from public.zeus_github_kvitton_315 where korning_id=k.id;
  if found then
    if old.receipt<>p_receipt then raise exception 'zeus_spärr: annat slutkvitto'; end if;
    return jsonb_build_object('status','bokford','kostnad_sek',old.kostnad_sek,'duplicate',true);
  end if;
  if (select count(distinct x->>'id') from jsonb_array_elements(p_receipt->'jobs') x)
     <>jsonb_array_length(p_receipt->'jobs') then raise exception 'zeus_spärr: dubbla jobb'; end if;
  for j in select value from jsonb_array_elements(p_receipt->'jobs') loop
    if (j->>'status'<>'completed' or (j->>'run_id')::bigint<>runid or (j->>'attempt')::int<>1
      or (j->>'id')::bigint<=0 or j->>'conclusion' not in
      ('success','failure','cancelled','timed_out','neutral','skipped','startup_failure','action_required','stale')) is not false then raise exception 'zeus_spärr: jobbet är inte avslutat'; end if;
    -- Skipped jobs never acquired a runner; every other result, including cancellation, is chargeable.
    if j->>'conclusion'='skipped' and coalesce((j->>'runner_id')::bigint,0)=0 then continue; end if;
    started:=(j->>'started_at')::timestamptz; ended:=(j->>'completed_at')::timestamptz;
    if coalesce((j->>'runner_id')::bigint,0)<=0 or (j->>'runner_group_id')::integer is distinct from 0
       or j->>'runner_group_name' is distinct from 'GitHub Actions' or started is null or ended is null or ended<started or ended>now()
       or started<(p_receipt->>'created_at')::timestamptz or ended>(p_receipt->>'updated_at')::timestamptz
       or ended-started>interval '24 hours' then raise exception 'zeus_spärr: ogiltiga jobbtider'; end if;
    select * into price from public.zeus_github_priser_315
      where runner_label=j->>'runner_label' and giltig_fran<=started and giltig_till>=ended and verifierad_at<=now();
    if not found or (select count(*) from public.zeus_github_priser_315
      where runner_label=j->>'runner_label' and giltig_fran<=started and giltig_till>=ended and verifierad_at<=now())<>1 then
      return jsonb_build_object('status','pris_saknas'); end if;
    latest_end:=greatest(latest_end,ended);
    total:=total+ceil(extract(epoch from ended-started)/60)*price.ore_per_minut/100;
    seconds_total:=seconds_total+ceil(extract(epoch from ended-started))::integer;
    snapshots:=snapshots||jsonb_build_array(to_jsonb(price));
  end loop;
  if seconds_total>86400 then raise exception 'zeus_spärr: för stor jobbtid'; end if;
  total:=round(total,2); -- Match the stored SEK amount, including fractional-öre prices.
  insert into public.zeus_github_kvitton_315 values(k.id,runid,p_receipt,snapshots,total,now());
  perform set_config('zeus.moln_korning_fn','1',true);
  perform set_config('zeus.github_avrakning_315','1',true);
  update public.zeus_moln_korningar set kostnad_sek=total,sekunder=seconds_total,ore_per_minut=null,
    slutavraknad_at_315=now(),github_klar_at_315=coalesce(latest_end,(p_receipt->>'updated_at')::timestamptz) where id=k.id;
  perform set_config('zeus.github_avrakning_315','',true);
  perform set_config('zeus.moln_korning_fn','',true);
  return jsonb_build_object('status','bokford','kostnad_sek',total,'duplicate',false);
end $$;
revoke all on function public.zeus_github_slutavrakna_315(jsonb) from public,anon,authenticated;
grant execute on function public.zeus_github_slutavrakna_315(jsonb) to service_role;

create or replace function public.zeus_selftest_github_avrakning_315()
returns table(test text,ok boolean,detalj text) language plpgsql security definer set search_path=public,pg_temp as $$
declare prior text:=current_setting('request.jwt.claims',true); msg text;
begin
  test:='315 prices and receipts are private'; detalj:=null;
  ok:=not has_table_privilege('authenticated','public.zeus_github_priser_315','SELECT')
    and not has_table_privilege('service_role','public.zeus_github_kvitton_315','INSERT'); return next;
  test:='315 both evidence tables use RLS';
  ok:=(select count(*)=2 from pg_class where oid in ('public.zeus_github_priser_315'::regclass,'public.zeus_github_kvitton_315'::regclass) and relrowsecurity); return next;
  test:='315 final accounting is server only';
  ok:=has_function_privilege('service_role','public.zeus_github_slutavrakna_315(jsonb)','EXECUTE')
    and not has_function_privilege('authenticated','public.zeus_github_slutavrakna_315(jsonb)','EXECUTE')
    and not has_function_privilege('anon','public.zeus_github_koppla_315(uuid,bigint)','EXECUTE'); return next;
  perform set_config('request.jwt.claims','{"role":"authenticated"}',true); msg:=null;
  begin perform public.zeus_github_slutavrakna_315('{}'); exception when others then msg:=sqlerrm; end;
  test:='315 authenticated receipt rejected'; ok:=position('bara servern' in msg)>0; return next;
  perform set_config('request.jwt.claims','{"role":"service_role"}',true); msg:=null;
  begin perform public.zeus_github_slutavrakna_315('{}'); exception when others then msg:=sqlerrm; end;
  test:='315 missing completion evidence rejected'; ok:=position('ofullständigt GitHub-avslut' in msg)>0; return next;
  perform set_config('request.jwt.claims',coalesce(prior,''),true);
exception when others then perform set_config('request.jwt.claims',coalesce(prior,''),true); raise;
end $$;
revoke all on function public.zeus_selftest_github_avrakning_315() from public,anon,authenticated,service_role;

create or replace function zeus_moln_klar(p_korning uuid, p_utfall text, p_sekunder int, p_orsak text default null)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  k zeus_moln_korningar;
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
begin
  perform public.zeus_budget_globalt_lasa(); -- 315: global budget lock before run rows.
  if zeus_request_role() <> 'service_role' then
    raise exception 'zeus_spärr: bara molnflödet avslutar en molnkörning';
  end if;
  if p_utfall not in ('klar', 'misslyckad', 'avbruten') then
    raise exception 'zeus_spärr: okänt utfall';
  end if;
  if p_sekunder is null or p_sekunder < 0 or p_sekunder > 86400 then
    raise exception 'zeus_spärr: ogiltig tid';
  end if;
  if p_orsak is not null and p_orsak !~ '^[a-z0-9_:]{1,80}$' then
    raise exception 'zeus_spärr: orsaken ska vara en fast kod, aldrig en logg';
  end if;
  select * into k from zeus_moln_korningar where id = p_korning for update;
  if not found then
    raise exception 'zeus_spärr: okänd molnkörning';
  end if;
  if k.status = p_utfall then
    return jsonb_build_object('status', k.status, 'kostnad_sek', k.kostnad_sek);
  end if;
  if k.status <> 'startad' then
    raise exception 'zeus_spärr: molnkörningen är %', k.status;
  end if;
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar
     set status = p_utfall, klar_at = now(), sekunder = p_sekunder, ore_per_minut = v_ore,
         kostnad_sek = ceil(p_sekunder / 60.0) * v_ore / 100.0, orsak = p_orsak
   where id = p_korning
  returning * into k;
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Nästa begäran är bästa möjliga: ett fel där (till exempel i dispatch) får aldrig rulla tillbaka avslutet.
  begin
    perform zeus_moln_begar_intern();
  exception when others then
    insert into agent_events (task_id, event_type, data)
    values (k.task_id, 'moln_begaran_fel', jsonb_build_object('sqlstate', sqlstate, 'efter', 'zeus_moln_klar'));
  end;
  return jsonb_build_object('status', k.status, 'kostnad_sek', k.kostnad_sek);
end $$;

create or replace function zeus_moln_svep()
returns void language plpgsql security definer set search_path = public as $$
declare
  v_ore int := coalesce((zeus_installning('moln.ore_per_minut') #>> '{}')::int, 0);
  v_moln uuid := (select id from agent_workers where name = 'zeus-cloud' limit 1);
  h record;
begin
  perform public.zeus_budget_globalt_lasa(); -- 315: global budget lock before run rows.
  perform set_config('zeus.moln_korning_fn', '1', true);
  -- Startad längre än tidsgränsen plus 5 minuter: GitHub har stoppat jobbet. Kostnaden bokförs på
  -- tidsgränsen, och uppdraget som molnet hade tagit går den vanliga felvägen i 042 (omförsök eller
  -- felkön). recover_interrupted_tasks tar det aldrig, eftersom zeus-cloud alltid har samma worker-id.
  for h in
    update zeus_moln_korningar k
       set status = 'avbruten', klar_at = now(), sekunder = zeus_moln_korning_timeout_min(k.id) * 60, ore_per_minut = v_ore,
           kostnad_sek = zeus_moln_korning_timeout_min(k.id) * v_ore / 100.0,
           -- Hann körningen inte claima uppdraget kan det begäras igen med samma försök.
           orsak = case when exists (select 1 from agent_tasks t where t.id = k.task_id
                                        and t.status in ('claimed', 'running') and t.claimed_by is not distinct from v_moln)
                        then 'hangd' else 'hangd_fore_claim' end
     where status = 'startad' and startad_at < now() - make_interval(mins => zeus_moln_korning_timeout_min(k.id) + 5)
    returning id, task_id, zeus_moln_korning_timeout_min(id) as tmin
  loop
    update agent_tasks
       set status = 'failed', completed_at = now(),
           error = 'timeout: molnkörningen stoppades vid tidsgränsen (' || h.tmin || ' min)'
     where id = h.task_id and status in ('claimed', 'running') and claimed_by is not distinct from v_moln;
    insert into agent_events (task_id, worker_id, event_type, data)
    values (h.task_id, v_moln, 'moln_hangd', jsonb_build_object('korning_id', h.id));
  end loop;
  -- Begärd men aldrig startad inom 15 minuter: ingen runner kördes, ingen kostnad.
  update zeus_moln_korningar
     set status = 'avbruten', klar_at = now(), sekunder = 0, ore_per_minut = v_ore, kostnad_sek = 0,
         orsak = 'start_uteblev'
   where status = 'begard' and begard_at < now() - interval '15 minutes';
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Bästa möjliga, som i zeus_moln_klar: ett fel i nästa begäran får inte rulla tillbaka svepet ovan.
  begin
    perform zeus_moln_begar_intern();
  exception when others then
    insert into agent_events (event_type, data)
    values ('moln_begaran_fel', jsonb_build_object('sqlstate', sqlstate, 'efter', 'zeus_moln_svep'));
  end;
  -- 262: underlagskön (237) startar provisioneringen här, varje minut, i stället för bara GitHubs schema. Bästa
  -- möjliga: ett fel i starten får inte rulla tillbaka svepet ovan.
  begin
    perform zeus_underlag_start('svep');
  exception when others then
    insert into agent_events (event_type, data)
    values ('underlag_start_fel', jsonb_build_object('sqlstate', sqlstate, 'fel', left(sqlerrm, 300)));
  end;
end $$;

do $patch315$ declare src text; begin
  if (select md5(prosrc) from pg_proc where oid='public.zeus_selftest_moln_kokopplad()'::regprocedure)='603ebc79922e52e9d2bf9fa542fd12ad' then
    select pg_get_functiondef('public.zeus_selftest_moln_kokopplad()'::regprocedure) into src;
    src:=replace(src,'k.kostnad_sek <> 0.16','(k.kostnad_sek is not null or k.reservation_sek_315 < 0.16)');
    src:=replace(src,'k.kostnad_sek <> 2.40','(k.kostnad_sek is not null or k.reservation_sek_315 < 2.40)');
    src:=replace(src,'k.kostnad_sek <> 0 then','k.kostnad_sek is not null then');
    src:=replace(src,'select sum(kostnad_sek) from zeus_moln_korningar','select coalesce(sum(kostnad_sek),0) from zeus_moln_korningar');
    src:=replace(src,'and kostnad_sek >= 2.56','and (select sum(reservation_sek_315) from zeus_moln_korningar) >= 2.56');
    src:=replace(src,'avslut: fast orsak, ceil(sekunder/60) × öre, idempotent, nästa begärs','avslut: fast orsak, kostnad väntar, reservation kvar, idempotent, nästa begärs');
    src:=replace(src,'svepet: utebliven start utan kostnad och nytt försök, hängd körning på tidsgränsen (30 min × 8 öre)','svepet: slutkostnad väntar även vid utebliven eller hängd körning, reservation kvar');
    execute src;
  end if;
end $patch315$;
