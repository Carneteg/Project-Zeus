-- 315: GitHub completion and price evidence before final runner accounting.
-- Requires 188, 207, 252, 262, 312
-- No prices, pilots, workers, budgets or credentials are activated here.

do $selftest315$ begin
  if (select md5(prosrc) from pg_proc where oid='public.zeus_selftest_moln_kokopplad()'::regprocedure)
    not in ('603ebc79922e52e9d2bf9fa542fd12ad','df44bd212a36db21c07b5b91b9ca042d') then raise exception '315: okänd moln-självtestkälla'; end if;
  if (select md5(prosrc) from pg_proc where oid='public.zeus_prov174_misslyckad(uuid,timestamptz)'::regprocedure)
    not in ('c1c1e8e183f13f86fb1b845cc3cc3ab5','bb57d74c7c0be5d6945ef91de77204db') then raise exception '315: okänd källa zeus_prov174_misslyckad'; end if;
end $selftest315$;
do $pre315$ begin
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_kostnad_vanta_315' and md5(p.prosrc) not in ('5ccddbaf17f178e22fdaee935f0c2486')) then raise exception '315: okänd källa zeus_moln_kostnad_vanta_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_korningar_guard' and md5(p.prosrc) not in ('c32a893bca10b6d4fb38f0f89434a75c','f6b43418f98524427f10086dc788bdeb')) then raise exception '315: okänd källa zeus_moln_korningar_guard'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_manad_kostnad' and md5(p.prosrc) not in ('4e355e4dfa561d41ea408187b63f8879','4fc29be77cceb213bb2134f7543ac765')) then raise exception '315: okänd källa zeus_moln_manad_kostnad'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_github_koppla_315' and md5(p.prosrc) not in ('92d4a658d1a202050f9d031692627684')) then raise exception '315: okänd källa zeus_github_koppla_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_github_slutavrakna_315' and md5(p.prosrc) not in ('e36f7bf382c543b82a45ddc69af39093')) then raise exception '315: okänd källa zeus_github_slutavrakna_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_selftest_github_avrakning_315' and md5(p.prosrc) not in ('7b23ac41feb6065e568d71bbd25c7540')) then raise exception '315: okänd källa zeus_selftest_github_avrakning_315'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_klar' and md5(p.prosrc) not in ('bbed37e6016658a8e7076237306cc697','bee5adf431532ad181dfe3c5c2143e40')) then raise exception '315: okänd källa zeus_moln_klar'; end if;
  if exists(select 1 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public' and p.proname='zeus_moln_svep' and md5(p.prosrc) not in ('c21b967961487f6351adefa5bd3b1830','b175775ad983c3e67924e44db232aba5')) then raise exception '315: okänd källa zeus_moln_svep'; end if;
end $pre315$;
alter table public.zeus_moln_korningar
  add column if not exists avrakning_kravs_315 boolean not null default false,
  add column if not exists reservation_sek_315 numeric(10,2),
  add column if not exists slutavraknad_at_315 timestamptz,
  add column if not exists github_klar_at_315 timestamptz,
  add column if not exists okvitterad_at_315 timestamptz;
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
    new.okvitterad_at_315:=old.okvitterad_at_315;
  end if;
  if new.avrakning_kravs_315 and new.slutavraknad_at_315 is null and coalesce(current_setting('zeus.github_avrakning_315',true),'')<>'1' then
    -- Per-run cap: the run's time limit at the setting's price; without a positive price, at 100 öre/min (the highest
    -- price zeus_github_priser_315 accepts). Never the global cap: one run must not lock the cloud for good.
    new.reservation_sek_315:=greatest(coalesce(new.reservation_sek_315,0),coalesce(new.kostnad_sek,0),
      zeus_moln_order_timeout_min(new.byggorder_id)*case when coalesce((zeus_installning('moln.ore_per_minut')#>>'{}')::numeric,0)<=0
        then 100 else (zeus_installning('moln.ore_per_minut')#>>'{}')::numeric end/100);
    new.kostnad_sek:=null;
    -- A finished run without a GitHub run id can never be bound (zeus_github_koppla_315 needs status begard) and
    -- never gets a receipt. It is closed as unreceipted: its per-run cap is booked in its own month, the
    -- reservation ends, and the owner gets an incident.
    if new.github_run_id is null and new.status in ('klar','misslyckad','avbruten') then
      new.kostnad_sek:=new.reservation_sek_315; new.slutavraknad_at_315:=now(); new.okvitterad_at_315:=now();
      perform public.zeus_arende_oppna(jsonb_build_object('klass','incident','kalla','moln_okvitterad',
        'signatur','moln_okvitterad_315','rubrik','Molnkörning utan GitHub-kvitto bokförd på sitt tak',
        'beskrivning','En molnkörning avslutades utan bundet GitHub-körnings-id ('||coalesce(new.orsak,new.status)
          ||') och kan inte få något slutkvitto. Taket per körning, '||new.reservation_sek_315
          ||' kr, är bokfört som kostnad i körningens månad.',
        'ansvarig','agaren','task_id',new.task_id,
        'nasta_atgard','Kontrollera i GitHub Actions om körningen startade och vad den kostade.',
        'underlag',jsonb_build_object('korning_id',new.id,'kostnad_sek',new.reservation_sek_315,'orsak',new.orsak)));
    end if;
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
     or new.github_klar_at_315 is distinct from old.github_klar_at_315
     or ((new.slutavraknad_at_315, new.okvitterad_at_315) is distinct from (old.slutavraknad_at_315, old.okvitterad_at_315)
         -- Only a315's unreceipted close: a run without run id reaches its end, its cap is booked once.
         and not (old.slutavraknad_at_315 is null and old.okvitterad_at_315 is null and old.avrakning_kravs_315
                  and new.okvitterad_at_315 is not null and new.slutavraknad_at_315 = new.okvitterad_at_315
                  and new.github_run_id is null and new.status in ('klar', 'misslyckad', 'avbruten')
                  and old.status not in ('klar', 'misslyckad', 'avbruten')
                  and new.kostnad_sek is not distinct from new.reservation_sek_315)) then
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
    or (p_receipt->>'updated_at')::timestamptz>now()+interval '5 minutes' then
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
       or j->>'runner_group_name' is distinct from 'GitHub Actions' or started is null or ended is null or ended<started or ended>now()+interval '5 minutes'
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
  insert into public.zeus_github_kvitton_315(korning_id,github_run_id,receipt,priser,kostnad_sek,skapad_at)
    values(k.id,runid,p_receipt,snapshots,total,now());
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

-- 315: zeus_selftest_moln_kokopplad med reservation i stället för runtimekostnad. Statisk kropp (ingen dynamisk SQL);
-- källan är kontrollerad före DDL ovan ($selftest315$: 603ebc79… eller 315:s df44bd21…). Ger md5(prosrc) df44bd212a36db21c07b5b91b9ca042d.
CREATE OR REPLACE FUNCTION public.zeus_selftest_moln_kokopplad()
 RETURNS TABLE(test text, ok boolean, detalj text)
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  other_claims text := '{"role":"authenticated","email":"nagon.annan@example.com","sub":"11111111-1111-1111-1111-111111111111"}';
  agent_claims text := '{"role":"service_role"}';
  v_ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  v_moln uuid;
  v_pc uuid;
  v_task uuid;
  v_task2 uuid;
  v_task3 uuid;
  v_task4 uuid;
  v_k uuid;
  v_k2 uuid;
  k zeus_moln_korningar;
  v_svar jsonb;
  v_ut uuid;
  msg text;
  n int;
begin
  perform set_config('zeus.smatak_prov', '1', true);  -- 252: provet prövar de gamla taken
  -- Utgångsläge: alla exekverare av, molnexekveraren på, ett äldsta uppdrag i arbetsytan zeus.
  -- Inget riktigt anrop till GitHub från provet, även när tokenen finns i Vault (nattens körning).
  perform set_config('zeus.moln_dispatch_av', '1', true);
  perform set_config('request.jwt.claims', '', true);
  update agent_workers set enabled = false where enabled;
  select id into v_moln from agent_workers where name = 'zeus-cloud';
  if v_moln is null then
    insert into agent_workers (name, enabled, capabilities) values ('zeus-cloud', true, array['board', 'cloud'])
    returning id into v_moln;
  else
    update agent_workers set enabled = true where id = v_moln;
  end if;
  insert into agent_workers (name, enabled, capabilities) values ('selftest-172-pc', false, array['board'])
  returning id into v_pc;
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.via_vaxel';
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
  update zeus_installningar set varde = '8' where nyckel = 'moln.ore_per_minut';
  update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
  -- 252 (drift): en verklig molnkörning som pågår när testet körs i drift (zeus-cloud på) hindrar provets begäran
  -- (korning_pagar). Den avbryts här, inom testets rollback, som i 237:s självtest (PR #606).
  perform set_config('zeus.moln_korning_fn', '1', true);
  update zeus_moln_korningar set status = 'avbruten', klar_at = now() where status in ('begard', 'startad');
  perform set_config('zeus.moln_korning_fn', '', true);
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172', v_ws, '2000-01-01')
  returning id into v_task;

  -- 1. Av från start: ett väntande uppdrag ger ingen begäran.
  test := 'molnet av: ett väntande uppdrag ger ingen körning';
  ok := zeus_moln_begar() is null and not exists (select 1 from zeus_moln_korningar where task_id = v_task)
        and zeus_moln_hinder() = 'molnet_av'
        and (select varde from zeus_installningar where nyckel = 'exekverare.molnet') = 'false'::jsonb;
  detalj := null; return next;

  -- 2. På: det äldsta uppdraget får en begäran; utan dispatch står den kvar som begärd.
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
  v_k := zeus_moln_begar();
  select * into k from zeus_moln_korningar where id = v_k;
  test := 'molnet på: äldsta uppdraget begärs, utan dispatch står begäran kvar';
  ok := k.task_id = v_task and k.status = 'begard' and k.forsok = 0 and k.dispatchad_at is null
        and exists (select 1 from agent_events where task_id = v_task and event_type = 'moln_begard');
  detalj := case when ok then null else 'fick ' || coalesce(k.task_id::text, 'ingen rad') || ' ' || coalesce(k.status, '') end;
  return next;

  -- 3. Högst en aktiv körning: ett nytt uppdrag (även via triggern) ger ingen andra rad.
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 b', v_ws, '2000-01-02')
  returning id into v_task2;
  test := 'högst en aktiv körning åt gången';
  ok := zeus_moln_begar() is null and (select count(*) from zeus_moln_korningar where status in ('begard', 'startad')) = 1
        and zeus_moln_hinder() = 'korning_pagar';
  detalj := null; return next;

  -- 4. Tabellen skrivs bara av funktionerna.
  msg := null;
  begin
    insert into zeus_moln_korningar (task_id, forsok) values (v_task2, 0);
    msg := 'en direkt insert gick igenom';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
  end;
  begin
    update zeus_moln_korningar set status = 'startad', github_run_id = 1, startad_at = now() where id = v_k;
    msg := coalesce(msg || '; ', '') || 'en direkt update gick igenom';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  begin
    delete from zeus_moln_korningar where id = v_k;
    msg := coalesce(msg || '; ', '') || 'en delete gick igenom';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  test := 'körningar skrivs bara av databasens funktioner och tas aldrig bort'; ok := msg is null; detalj := msg; return next;

  -- 5. Start: bara molnflödet, en gång, med ett run_id.
  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_moln_start(v_k, 1001);
    msg := 'ägaren kunde starta';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
  end;
  perform set_config('request.jwt.claims', agent_claims, true);
  v_ut := zeus_moln_start(v_k, 1001);
  if v_ut is distinct from v_task then msg := coalesce(msg || '; ', '') || 'start gav fel uppdrag'; end if;
  if zeus_moln_start(v_k, 1001) is distinct from v_task then msg := coalesce(msg || '; ', '') || 'samma start två gånger nekades'; end if;
  begin
    perform zeus_moln_start(v_k, 2002);
    msg := coalesce(msg || '; ', '') || 'ett annat run_id kunde starta samma körning';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  select * into k from zeus_moln_korningar where id = v_k;
  if k.status <> 'startad' or k.github_run_id <> 1001 or k.startad_at is null then
    msg := coalesce(msg || '; ', '') || 'körningen blev inte startad med run_id 1001';
  end if;
  test := 'start: bara molnflödet, idempotent för samma run_id, nekad för ett annat'; ok := msg is null; detalj := msg; return next;

  -- 6. Avslut: fast orsak, kostnad per påbörjad minut, och nästa uppdrag begärs direkt.
  msg := null;
  begin
    perform zeus_moln_klar(v_k, 'misslyckad', 61, 'Traceback: hemlig logg');
    msg := 'en fri text som orsak godtogs';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := 'fel orsak: ' || sqlerrm; end if;
  end;
  v_svar := zeus_moln_klar(v_k, 'klar', 61);
  select * into k from zeus_moln_korningar where id = v_k;
  if k.status <> 'klar' or k.sekunder <> 61 or k.ore_per_minut <> 8 or (k.kostnad_sek is not null or k.reservation_sek_315 < 0.16) then
    msg := coalesce(msg || '; ', '') || 'kostnaden blev ' || coalesce(k.kostnad_sek::text, 'null') || ' (väntat 0.16)';
  end if;
  if zeus_moln_klar(v_k, 'klar', 61) ->> 'status' <> 'klar' then
    msg := coalesce(msg || '; ', '') || 'samma avslut två gånger nekades';
  end if;
  select id into v_k2 from zeus_moln_korningar where task_id = v_task2 and status = 'begard';
  if v_k2 is null then msg := coalesce(msg || '; ', '') || 'nästa uppdrag begärdes inte efter avslutet'; end if;
  begin
    perform zeus_moln_klar(v_k, 'misslyckad', 10);
    msg := coalesce(msg || '; ', '') || 'en avslutad körning kunde avslutas igen med annat utfall';
  exception when others then
    if sqlerrm not like 'zeus_spärr:%' then msg := coalesce(msg || '; ', '') || 'fel orsak: ' || sqlerrm; end if;
  end;
  test := 'avslut: fast orsak, kostnad väntar, reservation kvar, idempotent, nästa begärs'; ok := msg is null; detalj := msg; return next;

  -- 7. Svepet: en begäran som aldrig startade avslutas utan kostnad; en hängd körning bokförs på tidsgränsen.
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set begard_at = now() - interval '16 minutes' where id = v_k2;
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
  perform zeus_moln_svep();
  select * into k from zeus_moln_korningar where id = v_k2;
  msg := null;
  if k.status <> 'avbruten' or k.orsak <> 'start_uteblev' or k.okvitterad_at_315 is null or k.kostnad_sek is distinct from k.reservation_sek_315 then
    msg := 'en utebliven start blev ' || k.status || '/' || coalesce(k.orsak, '');
  end if;
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
  -- Ett uppdrag vars start uteblev begärs igen med samma försök (ingen runner tog det). Uppdraget med
  -- en klar körning för samma försök (v_task) begärs inte igen, fast det är äldre.
  v_k2 := zeus_moln_begar();
  if (select task_id from zeus_moln_korningar where id = v_k2) is distinct from v_task2 then
    msg := coalesce(msg || '; ', '') || 'uppdraget med utebliven start begärdes inte igen (eller ett klart begärdes)';
  end if;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(v_k2, 3003);
  perform set_config('request.jwt.claims', '', true);
  -- Molnet tar uppdraget (som claim_specific_task_ws) och hänger sedan.
  update agent_tasks set status = 'claimed', claimed_by = v_moln, claimed_at = now() where id = v_task2;
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set startad_at = now() - interval '40 minutes' where id = v_k2;
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  update zeus_installningar set varde = 'false' where nyckel = 'exekverare.molnet';
  perform zeus_moln_svep();
  select * into k from zeus_moln_korningar where id = v_k2;
  if k.status <> 'avbruten' or k.orsak <> 'hangd' or k.sekunder <> 1800 or (k.kostnad_sek is not null or k.reservation_sek_315 < 2.40) then
    msg := coalesce(msg || '; ', '') || 'en hängd körning blev ' || k.status || '/' || coalesce(k.orsak, '') || ' ' || coalesce(k.kostnad_sek::text, '');
  end if;
  -- Det hängda uppdraget är inte längre claimat: omförsök (pending, försök 1) eller felkön.
  if not exists (select 1 from agent_tasks where id = v_task2 and claimed_by is null and forsok = 1
                   and ((status = 'pending' and nasta_forsok_at is not null) or i_felko)) then
    msg := coalesce(msg || '; ', '') || 'det hängda uppdraget blev kvar som '
           || (select status || ' forsok ' || forsok from agent_tasks where id = v_task2);
  end if;
  test := 'svepet: utebliven start utan run_id bokförs okvitterad på taket, hängd körning väntar med reservation'; ok := msg is null; detalj := msg; return next;

  -- 8. Villkoren: en annan exekverare, nödstoppet och månadstaket stoppar en ny begäran.
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 d', v_ws, '2000-01-04');
  update zeus_installningar set varde = 'true' where nyckel = 'exekverare.molnet';
  msg := null;
  update agent_workers set enabled = true where id = v_pc;
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'annan_exekverare_pa' then msg := 'PC-workern stoppade inte'; end if;
  update agent_workers set enabled = false where id = v_pc;
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'nodstopp' then msg := coalesce(msg || '; ', '') || 'nödstoppet stoppade inte'; end if;
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  update zeus_installningar set varde = '2' where nyckel = 'moln.tak_sek_per_manad';
  -- Månaden har 0,16 + 2,40 kr; en körning till på tidsgränsen (2,40 kr) ryms inte i 2 kr.
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'manadstak' then msg := coalesce(msg || '; ', '') || 'månadstaket stoppade inte'; end if;
  update zeus_installningar set varde = '100' where nyckel = 'moln.tak_sek_per_manad';
  update agent_workers set enabled = false where id = v_moln;
  if zeus_moln_begar() is not null or zeus_moln_hinder() <> 'molnexekveraren_avstangd' then msg := coalesce(msg || '; ', '') || 'avstängd molnexekverare stoppade inte'; end if;
  update agent_workers set enabled = true where id = v_moln;
  select count(*) into n from agent_events where event_type = 'moln_begaran_nekad' and created_at >= now();
  if n < 3 then msg := coalesce(msg || '; ', '') || 'orsakerna loggades inte (' || n || ')'; end if;
  test := 'en annan exekverare, nödstoppet, månadstaket och avstängt moln stoppar och loggas'; ok := msg is null; detalj := msg; return next;

  -- 8b. Triggern begär även när en inloggad ägare skapar uppdraget, och starten prövar villkoren igen:
  -- nödstopp efter begäran ger ingen start, och uppdraget begärs igen när nödstoppet är av.
  msg := null;
  perform set_config('request.jwt.claims', owner_claims, true);
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 e', v_ws, '2000-01-05')
  returning id into v_task3;
  perform set_config('request.jwt.claims', '', true);
  select * into k from zeus_moln_korningar where status = 'begard';
  if k.id is null then msg := 'triggern begärde ingen körning när en inloggad skapade uppdraget'; end if;
  if exists (select 1 from agent_events where event_type = 'moln_begaran_fel' and task_id = v_task3) then
    msg := coalesce(msg || '; ', '') || 'triggern loggade moln_begaran_fel för en inloggad ägare';
  end if;
  v_k := k.id;
  v_ut := k.task_id;
  update zeus_installningar set varde = 'true' where nyckel = 'nodstopp';
  perform set_config('request.jwt.claims', agent_claims, true);
  if zeus_moln_start(v_k, 4004) is not null then msg := coalesce(msg || '; ', '') || 'start gick igenom trots nödstopp'; end if;
  perform set_config('request.jwt.claims', '', true);
  select * into k from zeus_moln_korningar where id = v_k;
  if k.status is distinct from 'avbruten' or k.orsak is distinct from 'stoppad_fore_start:nodstopp' or k.okvitterad_at_315 is null or k.kostnad_sek is distinct from k.reservation_sek_315 then
    msg := coalesce(msg || '; ', '') || 'körningen stoppad före start blev ' || coalesce(k.status, '') || '/' || coalesce(k.orsak, '');
  end if;
  update zeus_installningar set varde = 'false' where nyckel = 'nodstopp';
  v_k2 := zeus_moln_begar();
  if (select task_id from zeus_moln_korningar where id = v_k2) is distinct from v_ut then
    msg := coalesce(msg || '; ', '') || 'uppdraget som stoppades före start begärdes inte igen';
  end if;
  test := 'triggern fungerar för en inloggad ägare; start prövar nödstoppet igen och uppdraget begärs om'; ok := msg is null; detalj := msg; return next;

  -- 8c. Ett uppdrag som parkerades för ägarens godkännande och nu är besvarat får en ny körning för
  -- samma försök (zeus_parkerat_klart), fast dess förra körning är klar.
  msg := null;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(v_k2, 5005);
  perform zeus_moln_klar(v_k2, 'klar', 30);           -- uppdraget v_ut (d) har nu en klar körning
  perform set_config('request.jwt.claims', '', true);
  select * into k from zeus_moln_korningar where status = 'begard';
  if k.task_id is distinct from v_task3 then msg := 'nästa begäran gällde inte uppdrag e'; end if;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(k.id, 6006);
  perform set_config('request.jwt.claims', '', true);
  -- Workern parkerar uppdraget (095): waiting_approval utan claimed_by, inget obesvarat godkännande.
  update agent_tasks set status = 'waiting_approval', claimed_by = null, claimed_at = null where id = v_task3;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_klar(k.id, 'klar', 30);
  perform set_config('request.jwt.claims', '', true);
  if not exists (select 1 from zeus_moln_korningar where task_id = v_task3 and status = 'begard' and id <> k.id) then
    msg := coalesce(msg || '; ', '') || 'det besvarade parkerade uppdraget begärdes inte igen';
  end if;
  if exists (select 1 from zeus_moln_korningar where task_id = v_ut and status = 'begard') then
    msg := coalesce(msg || '; ', '') || 'ett uppdrag med en klar körning begärdes igen';
  end if;
  test := 'ett besvarat parkerat uppdrag får en ny körning; ett klart gör det inte'; ok := msg is null; detalj := msg; return next;

  -- 8d. En körning som hänger innan den hann claima uppdraget (uppdraget står kvar som pending) blir
  -- hangd_fore_claim, och uppdraget begärs igen. Tidigare omförsök i testet flyttas bakåt så att
  -- spärren starter_uteblir inte slår till, och pågående körningar avslutas.
  msg := null;
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set klar_at = now() - interval '61 minutes' where zeus_moln_omforsokbar(orsak);
  update zeus_moln_korningar set status = 'avbruten', klar_at = now() - interval '61 minutes', orsak = 'test'
   where status in ('begard', 'startad');
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  -- Ett nytt pending-uppdrag som är äldst i kön, så att det är det som begärs (inte ett parkerat).
  insert into agent_tasks (goal, workspace_id, created_at) values ('[TEXTLÄGE] självtest 172 f', v_ws, '1999-01-01')
  returning id into v_task4;
  select * into k from zeus_moln_korningar where status = 'begard' and task_id = v_task4;
  if k.id is null then
    msg := 'inget uppdrag begärdes (hinder ' || coalesce(zeus_moln_hinder(), 'inget') || ')';
    test := 'en körning som hänger före claim låser inte uppdraget'; ok := false; detalj := msg; return next;
    raise exception 'zeus_selftest_rollback';
  end if;
  perform set_config('request.jwt.claims', agent_claims, true);
  perform zeus_moln_start(k.id, 7007);
  perform set_config('request.jwt.claims', '', true);
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set startad_at = now() - interval '40 minutes' where id = k.id;
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  perform zeus_moln_svep();
  if (select orsak from zeus_moln_korningar where id = k.id) is distinct from 'hangd_fore_claim' then
    msg := coalesce(msg || '; ', '') || 'en körning som hängde före claim fick orsak '
           || coalesce((select orsak from zeus_moln_korningar where id = k.id), 'null');
  end if;
  if not exists (select 1 from zeus_moln_korningar where task_id = v_task4 and status = 'begard') then
    msg := coalesce(msg || '; ', '') || 'uppdraget begärdes inte igen efter en hängning före claim (hinder '
           || coalesce(zeus_moln_hinder(), 'inget') || ')';
  end if;
  test := 'en körning som hänger före claim låser inte uppdraget'; ok := msg is null; detalj := msg; return next;

  -- 9. Kostnadsvyn och RLS: bara ägaren ser körningarna.
  msg := null;
  begin
    perform set_config('request.jwt.claims', other_claims, true);
    execute 'set local role authenticated';
    select count(*) into n from zeus_moln_korningar;
    execute 'reset role';
    if n <> 0 then msg := 'en annan användare såg ' || n || ' körningar'; end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    execute 'set local role authenticated';
    select count(*) into n from zeus_moln_korningar where task_id in (v_task, v_task2);
    execute 'reset role';
    if n <> 3 then msg := coalesce(msg || '; ', '') || 'ägaren såg ' || n || ' av 3 körningar'; end if;
  exception when others then
    execute 'reset role';
    msg := 'oväntat fel: ' || sqlerrm;
  end;
  perform set_config('request.jwt.claims', '', true);
  -- En körning begärd förra månaden men avslutad nu räknas till den här månaden.
  perform set_config('zeus.moln_korning_fn', '1', true);
  alter table zeus_moln_korningar disable trigger zeus_moln_korningar_guard;
  update zeus_moln_korningar set begard_at = now() - interval '40 days'
   where id = (select id from zeus_moln_korningar where task_id = v_task and status = 'klar' limit 1);
  alter table zeus_moln_korningar enable trigger zeus_moln_korningar_guard;
  perform set_config('zeus.moln_korning_fn', '', true);
  if not exists (select 1 from zeus_moln_kostnad_manad
                  where manad = to_char(now() at time zone 'Europe/Stockholm', 'YYYY-MM')
                    and kostnad_sek = (select coalesce(sum(kostnad_sek),0) from zeus_moln_korningar
                                       where date_trunc('month', coalesce(klar_at, begard_at) at time zone 'Europe/Stockholm')
                                           = date_trunc('month', now() at time zone 'Europe/Stockholm'))
                    and (select sum(reservation_sek_315) from zeus_moln_korningar) >= 2.56
                    and uteblivna_starter >= 1 and tak_sek = 100) then
    msg := coalesce(msg || '; ', '') || 'kostnadsvyn visar inte månadens körningar';
  end if;
  test := 'bara ägaren ser körningarna; kostnadsvyn summerar per Stockholmsmånad'; ok := msg is null; detalj := msg; return next;

  test := 'rättigheter: bara service_role begär, startar och avslutar; ingen API-roll når de interna';
  ok := has_function_privilege('service_role', 'zeus_moln_start(uuid, bigint)', 'execute')
    and has_function_privilege('service_role', 'zeus_moln_klar(uuid, text, int, text)', 'execute')
    and has_function_privilege('service_role', 'zeus_moln_begar()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_start(uuid, bigint)', 'execute')
    and not has_function_privilege('anon', 'zeus_moln_klar(uuid, text, int, text)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_begar()', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_dispatch(uuid)', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_svep()', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_hinder(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_moln_begar_intern()', 'execute')
    and not has_function_privilege('service_role', 'zeus_moln_begar_intern()', 'execute')
    and not has_table_privilege('anon', 'zeus_moln_korningar', 'select')
    and not has_table_privilege('service_role', 'zeus_moln_korningar', 'insert')
    and not has_table_privilege('authenticated', 'zeus_moln_korningar', 'update')
    and not has_table_privilege('anon', 'zeus_moln_kostnad_manad', 'select');
  detalj := null; return next;

  perform set_config('request.jwt.claims', '', true);
  raise exception 'zeus_selftest_rollback';
exception when others then
  if sqlerrm <> 'zeus_selftest_rollback' then
    test := 'självtestet avbröts'; ok := false; detalj := sqlerrm; return next;
  end if;
  perform set_config('zeus.smatak_prov', '', true);  -- 252
end $function$;

-- 315: 174:s självtesthjälp får ett eget github_run_id per körning; 315:s unika index (zeus_moln_github_run_315) nekar
-- annars två körningar med run_id 1 i zeus_selftest_moln_kor_igen. Statisk kropp; källan är kontrollerad före DDL ovan.
CREATE OR REPLACE FUNCTION public.zeus_prov174_misslyckad(p_task uuid, p_begard timestamp with time zone)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_k uuid;
begin
  perform set_config('zeus.moln_korning_fn', '1', true);
  insert into zeus_moln_korningar (task_id, forsok, begard_at)
  values (p_task, (select forsok from agent_tasks where id = p_task), p_begard) returning id into v_k;
  update zeus_moln_korningar set status = 'startad', github_run_id = (select coalesce(max(k.github_run_id), 0) + 1 from zeus_moln_korningar k), startad_at = p_begard where id = v_k;
  update zeus_moln_korningar set status = 'misslyckad', klar_at = p_begard, sekunder = 60, ore_per_minut = 8,
                                 kostnad_sek = 0.08, orsak = 'runtime_fel' where id = v_k;
  perform set_config('zeus.moln_korning_fn', '', true);
  return v_k;
end $function$;
