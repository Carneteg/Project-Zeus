-- 218: verkliga molnhälsobevis, separat från uppdragens lease/puls (#470).
-- Byggd av Codex. Installera inte utan Tobias ja till just 218.
-- Hälsosteget i befintliga budgeterade jobb är av tills ägaren aktiverar det efter drift.
-- Ingen köclaim, modelltrafik, budgetändring eller påhittad historisk puls.

create table if not exists zeus_moln_halsa_meta (
  id boolean primary key default true check (id),
  startad_at timestamptz not null default clock_timestamp()
);
create table if not exists zeus_moln_halsa_kvitton (
  korning_id uuid not null references zeus_moln_korningar(id),
  run_id bigint not null check (run_id between 1 and 9007199254740991),
  attempt integer not null check (attempt > 0),
  commit_sha text not null check (commit_sha ~ '^[0-9a-f]{40}$'),
  mottagen_at timestamptz not null,
  timme timestamptz not null,
  primary key (run_id, attempt),
  check (timme = date_trunc('hour', mottagen_at at time zone 'UTC') at time zone 'UTC')
);
create index if not exists zeus_moln_halsa_korning on zeus_moln_halsa_kvitton(korning_id);
create index if not exists zeus_moln_halsa_timme on zeus_moln_halsa_kvitton (timme);
create table if not exists zeus_drift_historik_218 (
  dag date primary key,
  sjalvtester_ok boolean, exekverare_ok boolean, vaxel_ok boolean,
  budget_ok boolean, felko_ok boolean, stabil boolean
);
alter table zeus_moln_halsa_meta enable row level security;
alter table zeus_moln_halsa_kvitton enable row level security;
alter table zeus_drift_historik_218 enable row level security;
drop policy if exists agaren_laser on zeus_moln_halsa_meta;
create policy agaren_laser on zeus_moln_halsa_meta for select to authenticated using (public.is_admin());
drop policy if exists agaren_laser on zeus_moln_halsa_kvitton;
create policy agaren_laser on zeus_moln_halsa_kvitton for select to authenticated using (public.is_admin());
drop policy if exists agaren_laser on zeus_drift_historik_218;
create policy agaren_laser on zeus_drift_historik_218 for select to authenticated using (public.is_admin());
revoke all on zeus_moln_halsa_meta, zeus_moln_halsa_kvitton, zeus_drift_historik_218 from public, anon, authenticated, service_role;
grant select on zeus_moln_halsa_meta, zeus_moln_halsa_kvitton, zeus_drift_historik_218 to authenticated, service_role;

-- First installation date never moves on replay. No old day can become green.
insert into zeus_moln_halsa_meta(id) values (true) on conflict do nothing;
insert into zeus_drift_historik_218
select * from zeus_drift_dygn
where dag < (select (startad_at at time zone 'Europe/Stockholm')::date from zeus_moln_halsa_meta)
on conflict do nothing;

create or replace function zeus_moln_halsa_rapportera(p_run_id bigint, p_attempt integer, p_commit text, p_korning uuid)
returns jsonb language plpgsql security definer set search_path = public as $$
declare r zeus_moln_halsa_kvitton; v_now timestamptz := clock_timestamp();
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara det betrodda hälsoprovet rapporterar';
  end if;
  if p_run_id is null or p_run_id < 1 or p_run_id > 9007199254740991
     or p_korning is null or not exists(select 1 from zeus_moln_korningar where id=p_korning)
     or p_attempt is null or p_attempt < 1 or p_commit is null or p_commit !~ '^[0-9a-f]{40}$' then
    raise exception 'zeus_spärr: ogiltigt hälsokvitto';
  end if;
  insert into zeus_moln_halsa_kvitton(korning_id, run_id, attempt, commit_sha, mottagen_at, timme)
  values (p_korning, p_run_id, p_attempt, p_commit, v_now, date_trunc('hour', v_now at time zone 'UTC') at time zone 'UTC')
  on conflict (run_id, attempt) do nothing;
  select * into strict r from zeus_moln_halsa_kvitton where run_id = p_run_id and attempt = p_attempt;
  if r.commit_sha <> p_commit or r.korning_id<>p_korning then
    raise exception 'zeus_spärr: kvittots identitet har redan annat innehåll';
  end if;
  -- Replay returns the original timestamp; it cannot attest another hour.
  return jsonb_build_object('run_id',r.run_id,'attempt',r.attempt,'korning',r.korning_id,'commit',r.commit_sha,'recorded_at',r.mottagen_at);
end $$;
revoke all on function zeus_moln_halsa_rapportera(bigint,integer,text,uuid) from public, anon, authenticated, service_role;
grant execute on function zeus_moln_halsa_rapportera(bigint,integer,text,uuid) to service_role;

-- On-demand execution: an idle day never counts as verified stable. Every
-- requested run needs a prompt start, a successful terminal result, and a
-- matching current-main receipt recorded before execution. No extra runners.
create or replace function zeus_moln_halsa_tackning(p_dag date,p_nu timestamptz default now())
returns boolean language sql stable security invoker set search_path=public as $$
  with bounds as (
    select p_dag::timestamp at time zone 'Europe/Stockholm' as a,
           (p_dag+1)::timestamp at time zone 'Europe/Stockholm' as b),
  runs as (
    select k.* from zeus_moln_korningar k,bounds b
    where k.begard_at>=b.a and k.begard_at<b.b and k.begard_at<=p_nu)
  select exists(select 1 from runs)
    and not exists(select 1 from runs r where
      r.status<>'klar' or r.startad_at is null or r.klar_at is null
      or r.startad_at<r.begard_at or r.klar_at<r.startad_at or r.klar_at>p_nu
      or r.startad_at>r.begard_at+interval '10 minutes'
      or not exists(select 1 from zeus_moln_halsa_kvitton q
        where q.korning_id=r.id and q.run_id=r.github_run_id
          and q.mottagen_at>=r.begard_at and q.mottagen_at<=r.startad_at))
    and not exists(select 1 from agent_tasks t,bounds b
      where t.status in ('pending','queued') and t.created_at<b.b
        and t.created_at<=p_nu-interval '10 minutes'
        and not exists(select 1 from zeus_moln_korningar k
          where k.task_id=t.id and k.startad_at is not null and k.startad_at<=p_nu));
$$;
revoke all on function zeus_moln_halsa_tackning(date,timestamptz) from public,anon,authenticated,service_role;
grant execute on function zeus_moln_halsa_tackning(date,timestamptz) to authenticated,service_role;

create or replace view zeus_drift_dygn with (security_invoker = true) as
with aktuell as (
with dagar as (
  select d::date as dag
  from generate_series((now() at time zone 'Europe/Stockholm')::date - 59,
                       (now() at time zone 'Europe/Stockholm')::date, interval '1 day') d),
st as (
  select (kord_at at time zone 'Europe/Stockholm')::date as dag, bool_and(ok = totalt) as ok
  from zeus_selftest_logg group by 1),
puls as (
  select (timme at time zone 'Europe/Stockholm')::date as dag, count(distinct timme) as timmar
  from zeus_exekverare_puls group by 1),
vax as (
  select (l.created_at at time zone 'Europe/Stockholm')::date as dag,
         count(*) filter (where l.status = 'klar') as klara,
         count(*) filter (where l.status = 'fel') as fel
  from zeus_vaxel_log l join zeus_workspaces w on w.id = l.workspace_id and w.slug = 'zeus'
  group by 1),
budget as (
  select d.dag, bool_and(coalesce(s.kostnad, 0) <= w.monthly_budget_sek) as ok
  from dagar d cross join zeus_workspaces w
  left join lateral (
    select sum(l.kostnad_sek) as kostnad from zeus_vaxel_log l
    where l.workspace_id = w.id
      and (l.created_at at time zone 'Europe/Stockholm')::date between date_trunc('month', d.dag)::date and d.dag) s on true
  group by d.dag),
felko as (
  select (felko_at at time zone 'Europe/Stockholm')::date as dag, count(*) as n
  from agent_tasks where felko_at is not null group by 1)
select d.dag,
       coalesce(st.ok, false) as sjalvtester_ok,
       (zeus_moln_halsa_tackning(d.dag, now())
         and not exists (select 1 from zeus_moln_korningar k
           where k.begard_at >= d.dag::timestamp at time zone 'Europe/Stockholm'
             and k.begard_at < (d.dag + 1)::timestamp at time zone 'Europe/Stockholm'
             and (k.status = 'misslyckad'
               or (k.status = 'begard' and k.begard_at < now() - interval '10 minutes')
               or (k.status = 'startad' and k.startad_at < now() - make_interval(mins => zeus_moln_korning_timeout_min(k.id)))))) as exekverare_ok,
       coalesce(vax.klara, 0) >= 1 and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05 as vaxel_ok,
       budget.ok as budget_ok,
       coalesce(felko.n, 0) = 0 as felko_ok,
       coalesce(st.ok, false)
         and (zeus_moln_halsa_tackning(d.dag, now())
         and not exists (select 1 from zeus_moln_korningar k
           where k.begard_at >= d.dag::timestamp at time zone 'Europe/Stockholm'
             and k.begard_at < (d.dag + 1)::timestamp at time zone 'Europe/Stockholm'
             and (k.status = 'misslyckad'
               or (k.status = 'begard' and k.begard_at < now() - interval '10 minutes')
               or (k.status = 'startad' and k.startad_at < now() - make_interval(mins => zeus_moln_korning_timeout_min(k.id))))))
         and coalesce(vax.klara, 0) >= 1
         and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05
         and coalesce(budget.ok, false)
         and coalesce(felko.n, 0) = 0 as stabil
from dagar d
left join st on st.dag = d.dag
left join puls on puls.dag = d.dag
left join vax on vax.dag = d.dag
left join budget on budget.dag = d.dag
left join felko on felko.dag = d.dag
)
select h.* from zeus_drift_historik_218 h
where h.dag between (now() at time zone 'Europe/Stockholm')::date - 59
                  and (now() at time zone 'Europe/Stockholm')::date
  and h.dag < (select (startad_at at time zone 'Europe/Stockholm')::date from zeus_moln_halsa_meta)
union all
select a.* from aktuell a
where a.dag >= (select (startad_at at time zone 'Europe/Stockholm')::date from zeus_moln_halsa_meta);
revoke all on zeus_drift_dygn from anon;

-- Do not log the lease-release sentinel as a heartbeat. Historical rows stay.
create or replace function zeus_exekverare_puls_logga()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.last_seen_at >= '2000-01-01'::timestamptz and new.last_seen_at is distinct from old.last_seen_at then
    insert into zeus_exekverare_puls(worker_id,timme)
    values(new.id,date_trunc('hour',new.last_seen_at)) on conflict do nothing;
  end if;
  return null;
end $$;
revoke all on function zeus_exekverare_puls_logga() from public, anon, authenticated, service_role;

create or replace function zeus_driftstatus()
returns jsonb language plpgsql stable security definer set search_path = public as $$
declare
  g jsonb := zeus_drift_granser();
  delar jsonb := '[]';
  w record;
  r zeus_drift_rapporter;
  b record;
  u record;
  a zeus_aterstallningar;
  v_korda text[];
  v_saknas text[];
  v_max timestamptz;
  v_rod int;
  v_tot int;
  v_lage text;
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren ser driftstatusen';
  end if;

  -- Worker och commit, per worker som är på eller hörts av senaste dygnet.
  for w in select * from agent_workers
            where enabled or last_seen_at > now() - interval '1 day'
            order by last_seen_at desc nulls last limit 10 loop
    v_lage := case
      when w.last_seen_at is null then 'konfigurerad'
      when not w.enabled and exists (select 1 from agent_tasks t where t.claimed_by = w.id and t.status in ('claimed', 'running')) then 'fel'
      when w.last_seen_at > now() - make_interval(secs => (g ->> 'puls_s')::int) then 'ok'
      else 'inaktuell' end;
    if w.name = 'zeus-cloud' and v_lage <> 'fel' and not exists (
      select 1 from zeus_moln_korningar k where k.status in ('begard','startad')) then
      v_lage := 'konfigurerad';
    end if;
    delar := delar || zeus_drift_del('worker', v_lage,
      jsonb_build_object('namn', w.name, 'version', to_jsonb(w) ->> 'version', 'på', w.enabled, 'puls', w.last_seen_at),
      w.last_seen_at, 'agent_workers',
      case v_lage when 'fel' then 'workern är avstängd men har ett pågående uppdrag'
                  when 'inaktuell' then 'ingen puls inom ' || (g ->> 'puls_s') || ' s'
                  when 'konfigurerad' then case when w.name='zeus-cloud' then 'Vilar; separat hälsobevis krävs för stabil drift' else 'registrerad, aldrig hörd av' end else 'puls' end);

    select * into r from zeus_drift_rapporter where worker_id = w.id;
    if not found then
      delar := delar || zeus_drift_del('commit', 'konfigurerad', jsonb_build_object('namn', w.name,
        'faktisk', to_jsonb(w) ->> 'version'), null, 'agent_workers', 'workern har inte rapporterat önskad commit');
    else
      v_lage := case
        when r.fel is not null then 'fel'
        when r.kontrollerad_at < now() - make_interval(mins => (g ->> 'rapport_min')::int) then 'inaktuell'
        when r.olika_sedan is not null and r.olika_sedan < now() - make_interval(mins => (g ->> 'commit_olika_min')::int) then 'inaktuell'
        else 'ok' end;
      if w.name='zeus-cloud' and v_lage='inaktuell' and not exists (
        select 1 from zeus_moln_korningar k where k.status in ('begard','startad')) then
        v_lage := 'konfigurerad';
      end if;
      delar := delar || zeus_drift_del('commit', v_lage,
        jsonb_build_object('namn', w.name, 'onskad', r.onskad_commit, 'faktisk', r.faktisk_commit, 'olika_sedan', r.olika_sedan),
        r.kontrollerad_at, 'zeus_drift_rapporter',
        case v_lage when 'fel' then 'kodkontrollen stoppades: ' || r.fel
                    when 'konfigurerad' then 'Vilar; uppdragens checkout kontrolleras vid nästa start'
                    when 'inaktuell' then case when r.olika_sedan is not null then 'workern kör inte önskad commit'
                                               else 'ingen kodkontroll inom ' || (g ->> 'rapport_min') || ' min' end
                    else case when r.olika_sedan is not null then 'uppdatering pågår' else 'önskad commit körs' end end);
    end if;
  end loop;
  if not exists (select 1 from jsonb_array_elements(delar) x where x ->> 'del' = 'worker') then
    delar := delar || zeus_drift_del('worker', 'saknas', null, null, 'agent_workers', 'ingen worker är registrerad')
                   || zeus_drift_del('commit', 'saknas', null, null, 'zeus_drift_rapporter', 'ingen worker är registrerad');
  end if;

  -- Migrationer: STATUS.json (senaste rapporten) mot supabase_migrations.
  select * into r from zeus_drift_rapporter where cardinality(migrationer_onskade) > 0 order by kontrollerad_at desc limit 1;
  if not found then
    delar := delar || zeus_drift_del('migrationer', 'saknas', null, null, 'zeus_drift_rapporter', 'ingen worker har rapporterat STATUS.json');
  elsif to_regclass('supabase_migrations.schema_migrations') is null then
    delar := delar || zeus_drift_del('migrationer', 'saknas', jsonb_build_object('onskade', cardinality(r.migrationer_onskade)),
      r.kontrollerad_at, 'supabase_migrations', 'migrationsloggen finns inte i databasen');
  else
    execute 'select coalesce(array_agg(name), ''{}'') from supabase_migrations.schema_migrations' into v_korda;
    v_saknas := zeus_drift_migrationer_saknas(r.migrationer_onskade, v_korda);
    v_lage := case when cardinality(v_saknas) > 0 then 'fel'
                   when r.kontrollerad_at < now() - make_interval(hours => (g ->> 'migrationer_h')::int) then 'inaktuell'
                   else 'ok' end;
    delar := delar || zeus_drift_del('migrationer', v_lage,
      jsonb_build_object('onskade', cardinality(r.migrationer_onskade), 'korda', cardinality(v_korda), 'saknas', to_jsonb(v_saknas[1:50])),
      r.kontrollerad_at, 'supabase_migrations, zeus_drift_rapporter',
      case v_lage when 'fel' then cardinality(v_saknas) || ' migrationer i STATUS.json syns inte i drift'
                  when 'inaktuell' then 'STATUS.json rapporterades för mer än ' || (g ->> 'migrationer_h') || ' h sedan'
                  else 'alla migrationer i STATUS.json finns i drift' end);
  end if;

  -- Senaste verifierade körning: leverans eller efterkontroll. Blockerat och
  -- avbrutet är inga fel och räknas inte.
  select * into u from zeus_utfall where steg in ('leverans', 'efterkontroll') and utfall in ('lyckad', 'misslyckad')
   order by created_at desc, id desc limit 1;
  if not found then
    delar := delar || zeus_drift_del('verifierad_korning', 'saknas', null, null, 'zeus_utfall', 'inga verifierade körningar än');
  else
    v_lage := case when u.utfall = 'misslyckad' then 'fel'
                   when u.created_at < now() - make_interval(days => (g ->> 'korning_d')::int) then 'inaktuell'
                   else 'ok' end;
    delar := delar || zeus_drift_del('verifierad_korning', v_lage,
      jsonb_build_object('task_id', u.task_id, 'steg', u.steg, 'utfall', u.utfall, 'commit', u.belagg ->> 'commit', 'utfall_id', u.id),
      u.created_at, 'zeus_utfall',
      case v_lage when 'fel' then 'senaste ' || u.steg || ' misslyckades: ' || coalesce(u.orsak, u.kategori)
                  when 'inaktuell' then 'ingen verifierad körning på ' || (g ->> 'korning_d') || ' dagar'
                  else 'senaste ' || u.steg || ' lyckades' end);
  end if;

  -- Deployment per projekt: senaste efterkontroll, och en återställning efter den.
  for b in select y.project_id, y.slug, y.url from zeus_projektbyggen y order by y.slug limit 50 loop
    select * into u from zeus_utfall where project_id = b.project_id and steg = 'efterkontroll'
     order by created_at desc, id desc limit 1;
    if b.url is null or u.id is null then
      delar := delar || zeus_drift_del('deployment', 'konfigurerad', jsonb_build_object('slug', b.slug, 'url', b.url),
        null, 'zeus_projektbyggen', case when b.url is null then 'inte publicerad än' else 'ingen efterkontroll än' end);
      continue;
    end if;
    select * into a from zeus_aterstallningar where project_id = b.project_id and created_at >= u.created_at - interval '1 hour'
     order by created_at desc limit 1;
    v_lage := case
      when u.utfall = 'lyckad' and u.created_at < now() - make_interval(days => (g ->> 'deployment_d')::int) then 'inaktuell'
      when u.utfall = 'lyckad' then 'ok'
      when a.status = 'klar' then 'ok'
      else 'fel' end;
    delar := delar || zeus_drift_del('deployment', v_lage,
      jsonb_build_object('slug', b.slug, 'url', b.url, 'commit', u.belagg ->> 'commit', 'task_id', u.task_id,
                         'aterstallning', case when a.id is null then null else jsonb_build_object(
                           'status', a.status, 'mal_commit', a.mal_commit, 'commit', a.aterstallnings_commit) end),
      coalesce(a.klar_at, u.created_at), 'zeus_utfall, zeus_aterstallningar',
      case when u.utfall = 'lyckad' then case v_lage when 'ok' then 'efterkontrollen lyckades'
                                              else 'ingen efterkontroll på ' || (g ->> 'deployment_d') || ' dagar' end
           when a.status = 'klar' then 'efterkontrollen misslyckades; återställd till ' || left(a.mal_commit, 12) || ' som verifierades'
           when a.status is not null then 'efterkontrollen misslyckades; återställningen: ' || a.status
           else 'efterkontrollen misslyckades: ' || coalesce(u.orsak, 'okänt') end);
  end loop;
  if not exists (select 1 from zeus_projektbyggen) then
    delar := delar || zeus_drift_del('deployment', 'saknas', null, null, 'zeus_projektbyggen', 'inga projekt är byggda');
  end if;

  -- Nattens självtester (040).
  select max(kord_at) into v_max from zeus_selftest_logg;
  if v_max is null then
    delar := delar || zeus_drift_del('sjalvtester', 'saknas', null, null, 'zeus_selftest_logg', 'inga självtester har körts');
  else
    select count(*) filter (where ok < totalt), count(*) into v_rod, v_tot
      from zeus_selftest_logg where kord_at > v_max - interval '1 hour';
    v_lage := case when v_rod > 0 then 'fel'
                   when v_max < now() - make_interval(hours => (g ->> 'sjalvtester_h')::int) then 'inaktuell'
                   else 'ok' end;
    delar := delar || zeus_drift_del('sjalvtester', v_lage, jsonb_build_object('roda', v_rod, 'totalt', v_tot),
      v_max, 'zeus_selftest_logg',
      case v_lage when 'fel' then v_rod || ' av ' || v_tot || ' självtester var röda'
                  when 'inaktuell' then 'senaste körningen är äldre än ' || (g ->> 'sjalvtester_h') || ' h'
                  else 'alla gröna' end);
  end if;

  return jsonb_build_object('version', 1, 'genererad_at', now(), 'granser', g,
    'sammanfattning', (select jsonb_object_agg(l, (select count(*) from jsonb_array_elements(delar) x where x ->> 'lage' = l))
                         from unnest(array['konfigurerad', 'ok', 'inaktuell', 'fel', 'saknas']) l),
    'delar', delar);
end $$;

-- Existing driftstatus signature/ACL are unchanged (107).
revoke all on function zeus_driftstatus() from public, anon, service_role;
grant execute on function zeus_driftstatus() to authenticated;

create or replace function zeus_selftest_molnhalsa_218()
returns table(test text,ok boolean,detalj text)
language plpgsql security definer set search_path=public as $$
declare msg text; a jsonb; b jsonb; wid uuid; task uuid; kr uuid; d date; n integer; mode text; ts timestamptz;
  ws uuid:=(select id from zeus_workspaces where slug='zeus');
begin
  test:='privata hälsokvitton: inga direkta API-skrivningar';
  ok:=not has_function_privilege('anon','zeus_moln_halsa_rapportera(bigint,integer,text,uuid)','execute')
      and not has_function_privilege('authenticated','zeus_moln_halsa_rapportera(bigint,integer,text,uuid)','execute')
      and has_function_privilege('service_role','zeus_moln_halsa_rapportera(bigint,integer,text,uuid)','execute')
      and not has_table_privilege('service_role','zeus_moln_halsa_kvitton','insert')
      and not has_table_privilege('authenticated','zeus_drift_historik_218','update');
  detalj:=case when ok then 'ok' else 'ACL' end;return next;

  msg:=null;
  begin
    perform set_config('request.jwt.claims','',true);
    insert into agent_tasks(goal,workspace_id,status) values('selftest-health-218',ws,'cancelled') returning id into task;
    perform set_config('zeus.moln_korning_fn','1',true);
    insert into zeus_moln_korningar(task_id,forsok) values(task,0) returning id into kr;
    update zeus_moln_korningar set status='avbruten',klar_at=now() where id=kr;
    a:=zeus_moln_halsa_rapportera(8000000000000001,1,repeat('a',40),kr);
    b:=zeus_moln_halsa_rapportera(8000000000000001,1,repeat('a',40),kr);
    if a is distinct from b then msg:='replay ändrade tidsbeviset';end if;
    begin
      perform zeus_moln_halsa_rapportera(8000000000000001,1,repeat('b',40),kr);
      msg:='annan commit släpptes igenom';
    exception when others then if sqlerrm not like '%annat innehåll%' then msg:=sqlerrm;end if;end;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm<>'zeus_selftest_rollback' then msg:=sqlerrm;end if;end;
  test:='idempotens behåller serverklocka och bunden commit';ok:=msg is null;detalj:=coalesce(msg,'ok');return next;

  test:='ett vilande dygn blir inte verifierat stabilt';
  ok:=not zeus_moln_halsa_tackning('2030-04-02','2030-04-03 00:00 Europe/Stockholm');
  detalj:=case when ok then 'ok' else 'tomt dygn godkändes' end;return next;

  foreach d in array array['2030-03-31'::date,'2030-10-27'::date,'2030-04-02'::date] loop
    foreach mode in array array['ok','sen','fel','saknat'] loop
      msg:=null;
      begin
        perform set_config('request.jwt.claims','',true);
        perform set_config('zeus.moln_korning_fn','1',true);
        ts:=d::timestamp at time zone 'Europe/Stockholm';
        insert into agent_tasks(goal,workspace_id,status) values('selftest-health-218',ws,'cancelled') returning id into task;
        insert into zeus_moln_korningar(task_id,forsok,begard_at)
        values(task,0,ts+interval '1 minute') returning id into kr;
        update zeus_moln_korningar set status='startad',github_run_id=8100000000000000,
          startad_at=ts+case when mode='sen' then interval '12 minutes' else interval '2 minutes' end
          where id=kr;
        update zeus_moln_korningar set status=case when mode='fel' then 'misslyckad' else 'klar' end,
          klar_at=ts+interval '13 minutes' where id=kr;
        if mode<>'saknat' then
          insert into zeus_moln_halsa_kvitton(korning_id,run_id,attempt,commit_sha,mottagen_at,timme)
          values(kr,8100000000000000,1,repeat('a',40),ts+interval '90 seconds',
            date_trunc('hour',(ts+interval '90 seconds') at time zone 'UTC') at time zone 'UTC');
        end if;
        if zeus_moln_halsa_tackning(d,(d+1)::timestamp at time zone 'Europe/Stockholm') is distinct from (mode='ok') then
          msg:='fel hälsoutfall för '||mode;
        end if;
        raise exception 'zeus_selftest_rollback';
      exception when others then if sqlerrm<>'zeus_selftest_rollback' then msg:=sqlerrm;end if;end;
      test:='Stockholmsdygn/DST '||d||' '||mode;ok:=msg is null;detalj:=coalesce(msg,'ok');return next;
    end loop;
  end loop;

  msg:=null;
  begin
    insert into agent_workers(name,enabled) values('selftest-health-218',false) returning id into wid;
    update agent_workers set last_seen_at='1970-01-01' where id=wid;
    if exists(select 1 from zeus_exekverare_puls where worker_id=wid) then msg:='sentineln loggades';end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm<>'zeus_selftest_rollback' then msg:=sqlerrm;end if;end;
  test:='lease-sentineln blir ingen ny hälsopuls';ok:=msg is null;detalj:=coalesce(msg,'ok');return next;

  test:='historiska dygn är oförändrade';
  ok:=not exists(select 1 from zeus_drift_historik_218 h join zeus_drift_dygn v using(dag)
                 where to_jsonb(h) is distinct from to_jsonb(v));
  detalj:=case when ok then 'ok' else 'historiken ändrades' end;return next;
end $$;
revoke all on function zeus_selftest_molnhalsa_218() from public,anon,authenticated;
grant execute on function zeus_selftest_molnhalsa_218() to service_role;
