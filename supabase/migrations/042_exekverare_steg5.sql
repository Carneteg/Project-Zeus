-- 042: Exekveraren steg 5 (spec 0.7, docs/PLAN.md fas 0).
--
--   Lås        zeus_exekverare_las: en rad, ett lån som förnyas med hjärtslag
--              och tappas när exekveraren slutar svara. claim_next_task_ws
--              tar låset; en annan exekverare får det först när lånet gått ut,
--              och dennes övergivna uppdrag läggs då i omförsökskedjan.
--   Omförsök   tillfälliga fel körs igen efter 30 s, 2 min och 8 min (data i
--              zeus_installningar). Fel som inte är tillfälliga, och det fjärde
--              misslyckandet, hamnar i felkön (zeus_felko) som syns i
--              Kommandobryggan. Ägaren kör igen eller avfärdar med ett klick.
--   Kostnad    varje försök räknas: cost_sek och tokens summeras över försöken,
--              så budgettaket (board_budget_status) och månadsnettot ser allt.
--   Idempotens zeus_sidoeffekter: varje sidoeffekt registreras med en nyckel
--              innan den utförs och görs aldrig två gånger.
--
-- Bakåtkompatibel med workern som kör i dag: omförsöken sker i en trigger när
-- workern skriver status failed, och låset förnyas av dess vanliga hjärtslag.
-- Den nya workern förnyar dessutom låset under pågående uppdrag och använder
-- sidoeffektsnycklarna.

-- ================================================================ inställningar (0.10)

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('exekverare.omforsok', '3', '3', 'heltal', 0, 5, null, 'omförsök',
   'Så många gånger körs ett uppdrag igen efter ett tillfälligt fel innan det hamnar i felkön (0.7).'),
  ('exekverare.omforsok_forsta_s', '30', '30', 'heltal', 5, 3600, null, 'sekunder',
   'Väntetid före första omförsöket. Varje nytt omförsök väntar fyra gånger längre (30 s, 2 min, 8 min).'),
  ('exekverare.las_s', '120', '120', 'heltal', 60, 900, null, 'sekunder',
   'Exekverarens lås gäller så här länge utan hjärtslag (exekveraren slår var 30:e sekund). Därefter får en annan exekverare ta över (0.7).'),
  ('exekverare.tillfalliga_fel',
   '"timeout|timed out|overloaded|rate.?limit|\\m429\\M|\\m50[0234]\\M|\\m529\\M|connection|temporar|tillfällig|econnreset|remotedisconnected|server disconnected|slutade svara"',
   '"timeout|timed out|overloaded|rate.?limit|\\m429\\M|\\m50[0234]\\M|\\m529\\M|connection|temporar|tillfällig|econnreset|remotedisconnected|server disconnected|slutade svara"',
   'text', null, null, null, null,
   'Fel som räknas som tillfälliga och körs igen (reguljärt uttryck, skiftlägesokänsligt). Övriga fel går direkt till felkön.');

-- ================================================================ uppdragens försök och felkö

alter table agent_tasks
  add column forsok int not null default 0,
  add column nasta_forsok_at timestamptz,
  add column i_felko boolean not null default false,
  add column felko_at timestamptz,
  add column felko_orsak text,
  add column tidigare_kostnad_sek numeric not null default 0,
  add column tidigare_tokens_in bigint not null default 0,
  add column tidigare_tokens_out bigint not null default 0;

comment on column agent_tasks.forsok is 'Antal körningar som misslyckats (0.7). Sätts bara av databasen.';
comment on column agent_tasks.tidigare_kostnad_sek is 'Kostnad för tidigare försök; ingår redan i cost_sek.';

create index agent_tasks_felko on agent_tasks (felko_at desc) where i_felko;

-- Är felet tillfälligt? Spärrar, avbrott och avvecklade scheman är det aldrig.
create or replace function zeus_tillfalligt_fel(p_fel text)
returns boolean language plpgsql stable set search_path = public as $$
begin
  if p_fel is null or p_fel ~* '(zeus_spärr|vaxel_spärr|budget_spärr|avbrutet av omstart|avvecklat schema)' then
    return false;
  end if;
  return p_fel ~* (zeus_installning('exekverare.tillfalliga_fel') #>> '{}');
exception when others then
  return false;  -- ett ogiltigt uttryck får aldrig stoppa statusskrivningen
end $$;

-- Körs före varje uppdatering av ett uppdrag.
create or replace function zeus_uppdrag_forsok_guard()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  aktiv boolean := old.status in ('claimed', 'running', 'waiting_approval');
  max_omforsok int;
  vanta int;
begin
  -- Försök, felkö och tidigare kostnad skrivs bara av databasen själv.
  if coalesce(current_setting('zeus.uppdrag_fn', true), '') <> '1' then
    new.forsok := old.forsok;
    new.nasta_forsok_at := old.nasta_forsok_at;
    new.i_felko := old.i_felko;
    new.felko_at := old.felko_at;
    new.felko_orsak := old.felko_orsak;
    new.tidigare_kostnad_sek := old.tidigare_kostnad_sek;
    new.tidigare_tokens_in := old.tidigare_tokens_in;
    new.tidigare_tokens_out := old.tidigare_tokens_out;
  end if;

  -- En körning som skriver sin kostnad läggs ovanpå de tidigare försöken.
  -- (Skriver workern exakt samma belopp som redan står räknas det som
  -- oförändrat; med kronor på fyra decimaler är det försumbart.)
  if aktiv then
    if new.cost_sek is not null and new.cost_sek is distinct from old.cost_sek then
      new.cost_sek := new.cost_sek + old.tidigare_kostnad_sek;
    end if;
    if new.tokens_in is not null and new.tokens_in is distinct from old.tokens_in then
      new.tokens_in := new.tokens_in + old.tidigare_tokens_in;
    end if;
    if new.tokens_out is not null and new.tokens_out is distinct from old.tokens_out then
      new.tokens_out := new.tokens_out + old.tidigare_tokens_out;
    end if;
  end if;

  -- Ett misslyckat försök: kör igen efter en väntetid, eller lägg i felkön.
  if aktiv and new.status = 'failed' then
    new.forsok := old.forsok + 1;
    max_omforsok := (zeus_installning('exekverare.omforsok') #>> '{}')::int;
    if zeus_tillfalligt_fel(new.error) and new.forsok <= max_omforsok then
      vanta := (zeus_installning('exekverare.omforsok_forsta_s') #>> '{}')::int * power(4, new.forsok - 1)::int;
      new.status := 'pending';
      new.nasta_forsok_at := now() + make_interval(secs => vanta);
      new.claimed_by := null;
      new.claimed_at := null;
      new.started_at := null;
      new.completed_at := null;
      new.tidigare_kostnad_sek := coalesce(new.cost_sek, 0);
      new.tidigare_tokens_in := coalesce(new.tokens_in, 0);
      new.tidigare_tokens_out := coalesce(new.tokens_out, 0);
      insert into agent_events (task_id, worker_id, event_type, data)
      values (new.id, old.claimed_by, 'task_retry_scheduled',
              jsonb_build_object('forsok', new.forsok, 'vantar_s', vanta, 'fel', left(new.error, 300)));
    else
      new.i_felko := true;
      new.felko_at := now();
      new.felko_orsak := case
        when new.error is null then 'Uppdraget kördes klart men lyckades inte. Det körs inte igen automatiskt.'
        when zeus_tillfalligt_fel(new.error) then 'Tillfälligt fel som kvarstod efter ' || max_omforsok || ' omförsök.'
        else 'Felet går inte att lösa genom att köra igen.'
      end;
      insert into agent_events (task_id, worker_id, event_type, data)
      values (new.id, old.claimed_by, 'task_to_felko',
              jsonb_build_object('forsok', new.forsok, 'orsak', new.felko_orsak, 'fel', left(new.error, 300)));
    end if;
  end if;
  return new;
end $$;

create trigger zeus_uppdrag_forsok_guard before update on agent_tasks
  for each row execute function zeus_uppdrag_forsok_guard();

-- ================================================================ låset

create table zeus_exekverare_las (
  id boolean primary key default true check (id),
  worker_id uuid references agent_workers (id) on delete set null,
  tagen_at timestamptz,
  giltig_till timestamptz
);
insert into zeus_exekverare_las (id) values (true);

-- Ta eller förnya låset. Sant om exekveraren håller det efteråt. Tar den över
-- från en exekverare som slutat svara läggs den andras uppdrag i
-- omförsökskedjan (fel: "slutade svara", som räknas som tillfälligt).
create or replace function zeus_exekverare_las_ta(p_worker_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
declare
  las zeus_exekverare_las;
  lan int := (zeus_installning('exekverare.las_s') #>> '{}')::int;
begin
  if not exists (select 1 from agent_workers where id = p_worker_id and enabled) then
    return false;
  end if;
  select * into las from zeus_exekverare_las where id for update;
  if las.worker_id is not null and las.worker_id <> p_worker_id and las.giltig_till > now() then
    return false;
  end if;
  if las.worker_id is not null and las.worker_id <> p_worker_id then
    perform set_config('zeus.uppdrag_fn', '', true);
    update agent_tasks
       set status = 'failed', completed_at = now(),
           error = '[övergivet] Exekveraren slutade svara mitt i uppdraget.'
     where claimed_by = las.worker_id and status in ('claimed', 'running');
    insert into agent_events (worker_id, event_type, data)
    values (p_worker_id, 'executor_lock_taken_over', jsonb_build_object('fran', las.worker_id));
  end if;
  update zeus_exekverare_las
     set worker_id = p_worker_id,
         tagen_at = case when las.worker_id is distinct from p_worker_id then now() else las.tagen_at end,
         giltig_till = now() + make_interval(secs => lan)
   where id;
  return true;
end $$;

create or replace function zeus_exekverare_las_slapp(p_worker_id uuid)
returns void language sql security definer set search_path = public as $$
  update zeus_exekverare_las set worker_id = null, tagen_at = null, giltig_till = null
  where id and worker_id = p_worker_id
$$;

-- Hjärtslag från exekveraren, även under pågående uppdrag. Sant = håller låset.
create or replace function zeus_exekverare_hjartslag(p_worker_id uuid)
returns boolean language plpgsql security definer set search_path = public as $$
begin
  update agent_workers set last_seen_at = now() where id = p_worker_id;
  return zeus_exekverare_las_ta(p_worker_id);
end $$;

-- Dagens worker skickar hjärtslag genom att skriva last_seen_at: det förnyar
-- låset den redan håller. Nödstopp (enabled = false) släpper låset.
create or replace function zeus_exekverare_las_guard()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if not new.enabled then
    update zeus_exekverare_las set worker_id = null, tagen_at = null, giltig_till = null
    where id and worker_id = new.id;
  elsif new.last_seen_at is distinct from old.last_seen_at then
    update zeus_exekverare_las
       set giltig_till = now() + make_interval(secs => (zeus_installning('exekverare.las_s') #>> '{}')::int)
     where id and worker_id = new.id;
  end if;
  return null;
end $$;

create trigger zeus_exekverare_las_guard after update of last_seen_at, enabled on agent_workers
  for each row execute function zeus_exekverare_las_guard();

-- claim tar låset och hoppar över uppdrag vars omförsök inte är dags än.
create or replace function claim_next_task_ws(p_worker_id uuid, p_workspaces text[])
returns setof agent_tasks
language plpgsql security definer set search_path = public as $$
declare
  v_task agent_tasks;
begin
  if p_workspaces is null or cardinality(p_workspaces) = 0 then
    raise exception 'zeus_spärr: exekveraren måste ange sina arbetsytor';
  end if;
  if not exists (select 1 from agent_workers where id = p_worker_id and enabled) then
    return;
  end if;
  if exists (select 1 from agent_workers
             where id <> p_worker_id and enabled
               and last_seen_at > now() - interval '2 minutes') then
    raise exception 'zeus_spärr: en annan exekverare är igång; det får bara finnas en';
  end if;
  if not zeus_exekverare_las_ta(p_worker_id) then
    raise exception 'zeus_spärr: en annan exekverare håller låset';
  end if;

  select t.* into v_task
  from agent_tasks t
  join zeus_workspaces w on w.id = t.workspace_id
  where t.status = 'pending'
    and (t.nasta_forsok_at is null or t.nasta_forsok_at <= now())
    and w.slug = any(p_workspaces)
    and w.status = 'aktiv'
  order by t.created_at
  limit 1
  for update of t skip locked;

  if not found then
    return;
  end if;

  update agent_tasks
  set status = 'claimed', claimed_by = p_worker_id, claimed_at = now()
  where id = v_task.id;

  return query select * from agent_tasks where id = v_task.id;
end $$;

-- ================================================================ felkön

create view zeus_felko with (security_invoker = true) as
select t.id, w.slug as arbetsyta, t.source as kalla, t.schedule_id,
       left(t.goal, 200) as mal, t.forsok, t.felko_orsak, left(t.error, 300) as senaste_fel,
       t.cost_sek, t.created_at, t.felko_at
from agent_tasks t
left join zeus_workspaces w on w.id = t.workspace_id
where t.i_felko and t.status = 'failed';

-- Ägarens knappar i felkön: kör igen (räknaren nollställs, kostnaden finns kvar)
-- eller avfärda (uppdraget avbryts).
create or replace function zeus_felko_atgard(p_task_id uuid, p_atgard text)
returns text language plpgsql security definer set search_path = public as $$
begin
  if not public.is_admin() then
    raise exception 'zeus_spärr: bara ägaren hanterar felkön';
  end if;
  if p_atgard not in ('kor_igen', 'avfarda') then
    raise exception 'zeus_spärr: okänd åtgärd %', p_atgard;
  end if;
  perform set_config('zeus.uppdrag_fn', '1', true);
  if p_atgard = 'kor_igen' then
    update agent_tasks
       set status = 'pending', i_felko = false, forsok = 0, nasta_forsok_at = null,
           claimed_by = null, claimed_at = null, started_at = null, completed_at = null,
           tidigare_kostnad_sek = coalesce(cost_sek, 0),
           tidigare_tokens_in = coalesce(tokens_in, 0),
           tidigare_tokens_out = coalesce(tokens_out, 0),
           felko_orsak = felko_orsak || ' Körs igen av ägaren.'
     where id = p_task_id and i_felko and status = 'failed';
  else
    update agent_tasks
       set status = 'cancelled', i_felko = false,
           felko_orsak = felko_orsak || ' Avfärdad av ägaren.'
     where id = p_task_id and i_felko and status = 'failed';
  end if;
  if not found then
    raise exception 'zeus_spärr: uppdraget ligger inte i felkön';
  end if;
  perform set_config('zeus.uppdrag_fn', '', true);
  insert into agent_events (task_id, event_type, data)
  values (p_task_id, 'felko_' || p_atgard, jsonb_build_object('aktor', zeus_owner_actor()));
  return p_atgard;
end $$;

-- ================================================================ sidoeffekter

create table zeus_sidoeffekter (
  nyckel text primary key check (length(nyckel) between 16 and 200),
  task_id uuid references agent_tasks (id) on delete set null,
  typ text not null,
  status text not null default 'påbörjad' check (status in ('påbörjad', 'klar')),
  resultat jsonb,
  skapad timestamptz not null default now(),
  klar_at timestamptz
);

create index zeus_sidoeffekter_task on zeus_sidoeffekter (task_id);

-- Registrera en sidoeffekt innan den utförs. forsta = true: utför den.
-- forsta = false: den är redan utförd (klar) eller kan vara det (påbörjad).
create or replace function zeus_sidoeffekt_borja(p_nyckel text, p_task_id uuid, p_typ text)
returns jsonb language plpgsql security definer set search_path = public as $$
declare
  r zeus_sidoeffekter;
begin
  insert into zeus_sidoeffekter (nyckel, task_id, typ) values (p_nyckel, p_task_id, p_typ)
  on conflict (nyckel) do nothing;
  if found then
    return jsonb_build_object('forsta', true);
  end if;
  select * into r from zeus_sidoeffekter where nyckel = p_nyckel;
  return jsonb_build_object('forsta', false, 'status', r.status, 'resultat', r.resultat, 'skapad', r.skapad);
end $$;

create or replace function zeus_sidoeffekt_klar(p_nyckel text, p_resultat jsonb default null)
returns void language plpgsql security definer set search_path = public as $$
begin
  update zeus_sidoeffekter set status = 'klar', resultat = p_resultat, klar_at = now()
  where nyckel = p_nyckel and status = 'påbörjad';
  if not found then
    raise exception 'zeus_spärr: sidoeffekten är inte påbörjad';
  end if;
end $$;

-- Sidoeffekten misslyckades innan den utfördes: släpp nyckeln så att den kan göras.
create or replace function zeus_sidoeffekt_slapp(p_nyckel text)
returns void language sql security definer set search_path = public as $$
  delete from zeus_sidoeffekter where nyckel = p_nyckel and status = 'påbörjad'
$$;

-- ================================================================ stabil drift: felkön räknas

create or replace view zeus_drift_dygn with (security_invoker = true) as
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
       coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                        then extract(hour from now() at time zone 'Europe/Stockholm') else 24 end as exekverare_ok,
       coalesce(vax.klara, 0) >= 1 and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05 as vaxel_ok,
       budget.ok as budget_ok,
       coalesce(felko.n, 0) = 0 as felko_ok,
       coalesce(st.ok, false)
         and coalesce(puls.timmar, 0) >= case when d.dag = (now() at time zone 'Europe/Stockholm')::date
                                              then extract(hour from now() at time zone 'Europe/Stockholm') else 24 end
         and coalesce(vax.klara, 0) >= 1
         and coalesce(vax.fel, 0)::numeric / greatest(coalesce(vax.klara, 0) + coalesce(vax.fel, 0), 1) < 0.05
         and coalesce(budget.ok, false)
         and coalesce(felko.n, 0) = 0 as stabil
from dagar d
left join st on st.dag = d.dag
left join puls on puls.dag = d.dag
left join vax on vax.dag = d.dag
left join budget on budget.dag = d.dag
left join felko on felko.dag = d.dag;

-- ================================================================ RLS och rättigheter

alter table zeus_exekverare_las enable row level security;
alter table zeus_sidoeffekter enable row level security;
create policy zeus_exekverare_las_owner_read on zeus_exekverare_las for select to authenticated using (is_admin());
create policy zeus_sidoeffekter_owner_read on zeus_sidoeffekter for select to authenticated using (is_admin());
revoke all on zeus_exekverare_las, zeus_sidoeffekter from anon;
revoke insert, update, delete on zeus_exekverare_las, zeus_sidoeffekter from authenticated;
revoke all on zeus_felko from anon;

revoke execute on function zeus_tillfalligt_fel(text) from public, anon, authenticated;
revoke execute on function zeus_uppdrag_forsok_guard() from public, anon, authenticated;
revoke execute on function zeus_exekverare_las_guard() from public, anon, authenticated;
revoke execute on function zeus_exekverare_las_ta(uuid) from public, anon, authenticated;
revoke execute on function zeus_exekverare_las_slapp(uuid) from public, anon, authenticated;
revoke execute on function zeus_exekverare_hjartslag(uuid) from public, anon, authenticated;
revoke execute on function zeus_sidoeffekt_borja(text, uuid, text) from public, anon, authenticated;
revoke execute on function zeus_sidoeffekt_klar(text, jsonb) from public, anon, authenticated;
revoke execute on function zeus_sidoeffekt_slapp(text) from public, anon, authenticated;
revoke execute on function zeus_felko_atgard(uuid, text) from public, anon;
revoke execute on function claim_next_task_ws(uuid, text[]) from public, anon, authenticated;
grant execute on function zeus_exekverare_las_ta(uuid) to service_role;
grant execute on function zeus_exekverare_las_slapp(uuid) to service_role;
grant execute on function zeus_exekverare_hjartslag(uuid) to service_role;
grant execute on function zeus_sidoeffekt_borja(text, uuid, text) to service_role;
grant execute on function zeus_sidoeffekt_klar(text, jsonb) to service_role;
grant execute on function zeus_sidoeffekt_slapp(text) to service_role;
grant execute on function zeus_felko_atgard(uuid, text) to authenticated;
grant execute on function claim_next_task_ws(uuid, text[]) to service_role;

-- ================================================================ självtester

-- 040:s självtest förutsatte att felkön saknades; nu prövas att grind 0 följer dygnen.
create or replace function zeus_selftest_matning()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text; pid uuid; tid uuid; wid uuid; v numeric; n int;
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    select netto_sek into v from zeus_manad_netto() where slug = 'zeus';
    insert into board_projects (name, status, workspace_id) values ('selftest-matning', 'pausad', ws_zeus) returning id into pid;
    insert into board_revenue (project_id, amount_sek, fees_sek, vat_sek, kind, source)
      values (pid, 1000, 50, 50, 'verifierad', 'selftest-kvitto');
    insert into board_revenue (project_id, amount_sek, kind) values (pid, 9999, 'antagen');
    insert into board_ledger (project_id, kind, amount_sek, purpose, status) values (pid, 'köp', 200, 'selftest', 'godkänd');
    update zeus_workspaces set monthly_budget_sek = 100 where id = ws_zeus;
    insert into agent_tasks (goal, workspace_id, status, cost_sek) values ('selftest', ws_zeus, 'cancelled', 30) returning id into tid;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
      values (ws_zeus, tid, 'klassa', 'anthropic', 'claude-haiku-5-5', 5);
    insert into agent_tasks (goal, workspace_id, status, cost_sek) values ('selftest', ws_zeus, 'cancelled', 7);
    -- 1000 − 100 avgifter/moms − 200 köp − 5 växeln − 7 uppdrag utan växel = 688.
    -- 30 räknas inte (uppdraget gick via växeln), 9999 antagen räknas inte.
    select (select netto_sek from zeus_manad_netto() where slug = 'zeus') - v into v;
    if v <> 688 then msg := 'nettot ändrades med ' || v || ', väntat 688'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'månadsnettot räknar verifierat − avgifter − köp − växeln − uppdrag utan växel (inget dubbelt)';
  ok := msg is null; detalj := coalesce(msg, 'ok (688 kr)'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into board_projects (name, status, workspace_id) values ('selftest-matning', 'pausad', ws_zeus) returning id into pid;
    insert into board_revenue (project_id, amount_sek, kind, source) values (pid, 1, 'verifierad', 'selftest-kvitto');
    select count(*) into n from zeus_plan_grindar where fas = 1 and uppfylld;
    if n <> 1 then msg := 'fas 1 räknades inte som uppfylld'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'första verifierade kronan uppfyller fas 1'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_workers (name, enabled) values ('selftest-puls', false) returning id into wid;
    update agent_workers set last_seen_at = now() where id = wid;
    update agent_workers set last_seen_at = now() + interval '1 second' where id = wid;
    select count(*) into n from zeus_exekverare_puls where worker_id = wid;
    if n <> 1 then msg := 'pulsen gav ' || n || ' rader för samma timme'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'exekverarens puls loggas en gång per timme'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    insert into zeus_tidslogg (minuter, vad) values (30, 'selftest');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'en agent kan inte logga Tobias tid'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into zeus_tidslogg (minuter, vad) values (30, 'selftest');
    select minuter into v from zeus_agartid_vecka where vecka = date_trunc('week', now() at time zone 'Europe/Stockholm')::date;
    if v < 30 then msg := 'veckans tid saknas'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ägaren loggar sin tid och den syns per vecka'; ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'grind 0 är uppfylld exakt när 14 stabila dygn ligger i rad';
  ok := (select uppfylld from zeus_plan_grindar where fas = 0) = (zeus_dygn_i_rad() >= 14);
  detalj := case when ok then 'ok (' || zeus_dygn_i_rad() || ' dygn i rad)' else 'grinden och dygnen stämmer inte' end; return next;

  test := 'mätfunktionerna är stängda för anon, självtestkörningen bara för service_role';
  ok := not has_function_privilege('anon', 'zeus_manad_netto(date)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_kor_sjalvtester()', 'execute')
    and not has_function_privilege('anon', 'zeus_kor_sjalvtester()', 'execute');
  detalj := case when ok then 'ok' else 'en funktion är öppen' end; return next;
end $$;

revoke execute on function zeus_selftest_matning() from public, anon, authenticated;

-- Kör: select * from zeus_selftest_exekverare();  Varje fall rullas tillbaka.
create or replace function zeus_selftest_exekverare()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  msg text; a uuid; b uuid; t uuid; got uuid; r agent_tasks; j jsonb; n int;
  ws_zeus uuid := (select id from zeus_workspaces where slug = 'zeus');
begin
  -- Varje fall stänger av andra exekverare i sin egen transaktion (rullas tillbaka).

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    insert into agent_workers (name) values ('selftest-a') returning id into a;
    insert into agent_workers (name) values ('selftest-b') returning id into b;
    if not zeus_exekverare_las_ta(a) then msg := 'A fick inte ett ledigt lås'; end if;
    if msg is null and zeus_exekverare_las_ta(b) then msg := 'B fick låset medan A höll det'; end if;
    if msg is null and not zeus_exekverare_hjartslag(a) then msg := 'A kunde inte förnya'; end if;
    if msg is null then
      begin
        perform claim_next_task_ws(b, array['zeus']);
        msg := 'B fick hämta uppdrag medan A höll låset';
      exception when others then
        if sqlerrm not like '%en annan exekverare%' then msg := sqlerrm; end if;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'låset: en exekverare åt gången, förnyas med hjärtslag, claim kräver låset';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    insert into agent_workers (name) values ('selftest-a') returning id into a;
    insert into agent_workers (name) values ('selftest-b') returning id into b;
    perform zeus_exekverare_las_ta(a);
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    update agent_tasks set status = 'running', claimed_by = a, claimed_at = now() where id = t;
    update zeus_exekverare_las set giltig_till = now() - interval '1 second' where id;
    if not zeus_exekverare_las_ta(b) then msg := 'B fick inte ta över ett utgånget lås'; end if;
    select * into r from agent_tasks where id = t;
    if msg is null and (r.status <> 'pending' or r.forsok <> 1 or r.claimed_by is not null) then
      msg := 'A:s övergivna uppdrag blev ' || r.status || ' med ' || r.forsok || ' försök';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'låset tappas när exekveraren slutar svara; dess uppdrag går till omförsök';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update agent_workers set enabled = false where name not like 'selftest%';
    insert into agent_workers (name) values ('selftest-a') returning id into a;
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    update agent_tasks set status = 'running', claimed_by = a where id = t;
    update agent_tasks set status = 'failed', error = 'APIConnectionError: Connection error.', cost_sek = 2 where id = t;
    select * into r from agent_tasks where id = t;
    if r.status <> 'pending' or r.forsok <> 1 or r.nasta_forsok_at < now() + interval '29 seconds'
       or r.nasta_forsok_at > now() + interval '31 seconds' then
      msg := 'första omförsöket: ' || r.status || ', ' || r.forsok || ' försök, ' || coalesce((r.nasta_forsok_at - now())::text, 'ingen tid');
    end if;
    select id into got from claim_next_task_ws(a, array['zeus']);
    if msg is null and got = t then msg := 'uppdraget hämtades före väntetiden'; end if;
    update agent_tasks set status = 'running', claimed_by = a where id = t;
    update agent_tasks set status = 'failed', error = 'Error code: 529 overloaded', cost_sek = 3 where id = t;
    select * into r from agent_tasks where id = t;
    if msg is null and (r.forsok <> 2 or r.nasta_forsok_at < now() + interval '119 seconds') then msg := 'andra väntetiden är inte 2 min'; end if;
    if msg is null and r.cost_sek <> 5 then msg := 'kostnaden summerades till ' || r.cost_sek || ', väntat 5'; end if;
    update agent_tasks set status = 'running', claimed_by = a where id = t;
    update agent_tasks set status = 'failed', error = 'timed out' where id = t;
    select * into r from agent_tasks where id = t;
    if msg is null and (r.forsok <> 3 or r.nasta_forsok_at < now() + interval '479 seconds') then msg := 'tredje väntetiden är inte 8 min'; end if;
    update agent_tasks set status = 'running', claimed_by = a where id = t;
    update agent_tasks set status = 'failed', error = 'timed out' where id = t;
    select * into r from agent_tasks where id = t;
    if msg is null and (r.status <> 'failed' or not r.i_felko or r.forsok <> 4) then msg := 'fjärde misslyckandet hamnade inte i felkön'; end if;
    select count(*) into n from zeus_felko where id = t;
    if msg is null and n <> 1 then msg := 'uppdraget syns inte i zeus_felko'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'tillfälliga fel körs igen efter 30 s, 2 min och 8 min, sedan felkön; kostnaden summeras';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    update agent_tasks set status = 'running' where id = t;
    update agent_tasks set status = 'failed', error = 'zeus_spärr: budget' where id = t;
    select * into r from agent_tasks where id = t;
    if not r.i_felko or r.status <> 'failed' then msg := 'en spärr försöktes igen'; end if;
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    update agent_tasks set status = 'running' where id = t;
    update agent_tasks set status = 'failed', result = 'Maximum 40 steps reached' where id = t;
    select * into r from agent_tasks where id = t;
    if msg is null and not r.i_felko then msg := 'ett misslyckat utfall (inget fel) försöktes igen'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'spärrar och misslyckade utfall går direkt till felkön, utan ny kostnad';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running' where id = t;
    update agent_tasks set status = 'failed', error = 'zeus_spärr: x', cost_sek = 4 where id = t;
    perform set_config('request.jwt.claims', owner_claims, true);
    update agent_tasks set forsok = 0, i_felko = false where id = t;
    select * into r from agent_tasks where id = t;
    if not r.i_felko or r.forsok <> 1 then msg := 'räknaren gick att ändra direkt'; end if;
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    begin
      perform zeus_felko_atgard(t, 'kor_igen');
      if msg is null then msg := 'service_role fick köra igen'; end if;
    exception when others then null;
    end;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_felko_atgard(t, 'kor_igen');
    select * into r from agent_tasks where id = t;
    if msg is null and (r.status <> 'pending' or r.i_felko or r.forsok <> 0 or r.tidigare_kostnad_sek <> 4) then
      msg := 'kör igen gav ' || r.status || ', felkö ' || r.i_felko;
    end if;
    perform set_config('request.jwt.claims', '', true);
    update agent_tasks set status = 'running' where id = t;
    update agent_tasks set status = 'failed', error = 'zeus_spärr: x', cost_sek = 1 where id = t;
    select * into r from agent_tasks where id = t;
    if msg is null and r.cost_sek <> 5 then msg := 'kostnaden efter kör igen blev ' || r.cost_sek || ', väntat 5'; end if;
    perform set_config('request.jwt.claims', owner_claims, true);
    perform zeus_felko_atgard(t, 'avfarda');
    select * into r from agent_tasks where id = t;
    if msg is null and (r.status <> 'cancelled' or r.i_felko) then msg := 'avfärda gav ' || r.status; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'felkön: bara ägaren kör igen eller avfärdar; räknaren går inte att ändra direkt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    j := zeus_sidoeffekt_borja('selftest-nyckel-0001', t, 'board_dispatch');
    if not (j->>'forsta')::boolean then msg := 'första registreringen gav inte forsta'; end if;
    j := zeus_sidoeffekt_borja('selftest-nyckel-0001', t, 'board_dispatch');
    if msg is null and ((j->>'forsta')::boolean or j->>'status' <> 'påbörjad') then msg := 'samma nyckel gick att börja två gånger'; end if;
    perform zeus_sidoeffekt_klar('selftest-nyckel-0001', '{"ok":true}');
    j := zeus_sidoeffekt_borja('selftest-nyckel-0001', t, 'board_dispatch');
    if msg is null and (j->>'status' <> 'klar' or j->'resultat' <> '{"ok":true}') then msg := 'det sparade resultatet kom inte tillbaka'; end if;
    perform zeus_sidoeffekt_borja('selftest-nyckel-0002', t, 'board_request');
    perform zeus_sidoeffekt_slapp('selftest-nyckel-0002');
    j := zeus_sidoeffekt_borja('selftest-nyckel-0002', t, 'board_request');
    if msg is null and not (j->>'forsta')::boolean then msg := 'en släppt nyckel gick inte att göra om'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'sidoeffekter: en nyckel utförs en gång, resultatet sparas, misslyckad start släpps';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  msg := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    insert into agent_tasks (goal, workspace_id) values ('selftest', ws_zeus) returning id into t;
    update agent_tasks set status = 'running' where id = t;
    update agent_tasks set status = 'failed', error = 'zeus_spärr: x' where id = t;
    select count(*) into n from zeus_drift_dygn where dag = (now() at time zone 'Europe/Stockholm')::date and felko_ok;
    if n <> 0 then msg := 'dygnet räknades som felfritt trots felkön'; end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'ett dygn med ett uppdrag i felkön är inte stabilt (grind 0)';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'exekverarens funktioner är stängda för webbläsaren; felkön bara för inloggade';
  ok := not has_function_privilege('anon', 'zeus_exekverare_hjartslag(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_exekverare_hjartslag(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_exekverare_las_ta(uuid)', 'execute')
    and not has_function_privilege('authenticated', 'zeus_sidoeffekt_borja(text,uuid,text)', 'execute')
    and not has_function_privilege('authenticated', 'claim_next_task_ws(uuid,text[])', 'execute')
    and not has_function_privilege('anon', 'zeus_felko_atgard(uuid,text)', 'execute')
    and has_function_privilege('authenticated', 'zeus_felko_atgard(uuid,text)', 'execute');
  detalj := case when ok then 'ok' else 'en funktion har fel rättigheter' end; return next;
end $$;

revoke execute on function zeus_selftest_exekverare() from public, anon, authenticated;
