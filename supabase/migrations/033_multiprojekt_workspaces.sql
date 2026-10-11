-- 033: Zeus som administration för alla projekt (docs/specs/MULTIPROJEKT.md).
--
-- Bara METADATA om projekten: namn, mandat, länkar, budget, kostnader, status.
-- Projektens innehåll ligger kvar i deras egna repon och databaser.
--
-- Spärrarna är triggers och slutar i spärrat läge (fail-closed):
--   * ett anrop måste RESERVERA en uppskattad kostnad i zeus_vaxel_log innan
--     det körs; reservationen stoppas om arbetsytan saknar budget (0 kr), om
--     den skulle gå över månadsbudgeten, om modellen saknar pris eller är låst
--     bort, eller om uppdraget hör till en annan arbetsyta
--   * bara ägarens inloggning (eller en migration) får ändra budget, mandat
--     och status; exekveraren och växeln (service_role) kan inte höja sin
--     egen budget
--   * varje uppdrag har en arbetsyta som inte kan bytas; styrelsens uppdrag
--     får bara ligga där mandatet är 'autonom'
-- service_role går förbi RLS men aldrig förbi triggers.

-- ---------------------------------------------------------------- arbetsytor

create table zeus_workspaces (
  id uuid primary key default gen_random_uuid(),
  slug text not null unique check (slug ~ '^[a-z0-9][a-z0-9-]{1,39}$'),
  name text not null,
  purpose text,
  mandate text not null check (mandate in ('autonom', 'forslag', 'drift', 'godkannande')),
  phase text,
  rules text,
  monthly_budget_sek numeric(12,2) not null default 0 check (monthly_budget_sek >= 0),
  repo_url text,
  database_ref text,
  site_url text,
  status text not null default 'aktiv' check (status in ('aktiv', 'pausad', 'arkiverad')),
  is_test boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

comment on table zeus_workspaces is
  'Arbetsytor (projekt) som Zeus administrerar. Bara metadata. Budget 0 = allt spärrat.';

insert into zeus_workspaces (slug, name, purpose, mandate, rules) values
  ('zeus', 'Zeus', 'Board OS och egna projekt, inklusive elprissajten.', 'autonom',
   'Intäktstrappan och taken som databastriggers. Refraim AB används inte i elprisprojektet.'),
  ('refraim', 'Refraim', null, 'forslag',
   'Zeus föreslår, Tobias godkänner allt som går ut. Inget om Workz eller Simployer och inte Dag Thomas namn publikt. Mätningen är oberoende (väg A).'),
  ('mingle', 'Mingle', null, 'drift',
   'Får köra redan godkänd publicering och schemalagda flöden. Allt nytt kräver godkännande. Ideellt och gratis, så inget intäktsmål. Varumärket är det på minglemingle.se. Målgruppen är 30–65 år.'),
  ('aurefold', 'Aurefold', null, 'godkannande',
   'Ingenting publiceras, inget manus ändras och inget läggs in i kanon utan Tobias godkännande. Claude sköter kanon, Codex infrastrukturen och Kimi orkestreringen. Ett ärende är stängt först när det är loggat i Supabase.');

-- Vem gör anropet? '' = direkt SQL (migration, SQL-editorn), annars rollen i
-- API-anropets JWT: 'authenticated' (ägaren via Kommandobryggan) eller
-- 'service_role' (exekveraren, växeln).
create or replace function zeus_request_role()
returns text language sql stable set search_path = public as $$
  select coalesce(nullif(current_setting('request.jwt.claims', true), '')::jsonb ->> 'role', '')
$$;

create or replace function zeus_is_owner_or_sql()
returns boolean language sql stable set search_path = public as $$
  select zeus_request_role() = '' or public.is_admin()
$$;

create or replace function zeus_workspaces_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'INSERT' then
    if not zeus_is_owner_or_sql() then
      raise exception 'zeus_spärr: bara ägaren skapar arbetsytor';
    end if;
    return new;
  elsif tg_op = 'UPDATE' then
    if new.slug is distinct from old.slug then
      raise exception 'zeus_spärr: en arbetsytas slug kan inte ändras';
    end if;
    if (new.monthly_budget_sek is distinct from old.monthly_budget_sek
        or new.mandate is distinct from old.mandate
        or new.status is distinct from old.status
        or new.is_test is distinct from old.is_test)
       and not zeus_is_owner_or_sql() then
      raise exception 'zeus_spärr: bara ägaren ändrar budget, mandat och status';
    end if;
    new.updated_at := now();
    return new;
  else -- DELETE
    if not old.is_test then
      raise exception 'zeus_spärr: bara testprojekt kan tas bort, arkivera i stället';
    end if;
    if not zeus_is_owner_or_sql() then
      raise exception 'zeus_spärr: bara ägaren tar bort arbetsytor';
    end if;
    return old;
  end if;
end $$;

create trigger zeus_workspaces_guard
  before insert or update or delete on zeus_workspaces
  for each row execute function zeus_workspaces_guard();

-- ---------------------------------------------------------------- priser

create table zeus_model_prices (
  provider text not null check (provider in ('anthropic', 'openai', 'google', 'moonshot', 'typesafe')),
  model text not null,
  tier text not null check (tier in ('billig', 'mellan', 'topp', 'abonnemang')),
  sek_per_mtok_in numeric(10,2) check (sek_per_mtok_in >= 0),
  sek_per_mtok_out numeric(10,2) check (sek_per_mtok_out >= 0),
  aktiv boolean not null default false,
  kalla text,
  kontrollerad_den date,
  primary key (provider, model),
  -- En aktiv modell som debiteras per token måste ha båda priserna.
  check (tier = 'abonnemang' or not aktiv
         or (sek_per_mtok_in is not null and sek_per_mtok_out is not null))
);

comment on table zeus_model_prices is
  'Redigerbara modellpriser i kronor per miljon tokens. Kontrolleras en gång i månaden.';

-- Anthropics listpriser i USD omräknade med en ANTAGEN kurs på 11 kr/USD,
-- avsiktligt hellre för hög än för låg. Övriga leverantörer läggs in av
-- ägaren eller ChatGPT med sina exakta modell-id; utan pris går de inte att anropa.
insert into zeus_model_prices (provider, model, tier, sek_per_mtok_in, sek_per_mtok_out, aktiv, kalla, kontrollerad_den) values
  ('anthropic', 'claude-haiku-5-5',  'billig', 1.10,   5.50,  true, 'Anthropic listpris 0,10/0,50 USD × 11 kr/USD (antagen kurs)', '2026-10-11'),
  ('anthropic', 'claude-haiku-4-5',  'billig', 11.00,  55.00, true, 'Anthropic listpris 1/5 USD × 11 kr/USD (antagen kurs)', '2026-10-11'),
  ('anthropic', 'claude-sonnet-5-5', 'mellan', 22.00, 110.00, true, 'Anthropic listpris 2/10 USD × 11 kr/USD (antagen kurs)', '2026-10-11'),
  ('anthropic', 'claude-sonnet-5',   'mellan', 22.00, 110.00, true, 'Anthropic listpris 2/10 USD × 11 kr/USD (antagen kurs)', '2026-10-11'),
  ('anthropic', 'claude-opus-5-5',   'topp',   44.00, 220.00, true, 'Anthropic listpris 4/20 USD × 11 kr/USD (antagen kurs)', '2026-10-11'),
  ('anthropic', 'claude-opus-5',     'topp',   55.00, 275.00, true, 'Anthropic listpris 5/25 USD × 11 kr/USD (antagen kurs)', '2026-10-11');

-- ---------------------------------------------------------------- routning

create table zeus_routing (
  id uuid primary key default gen_random_uuid(),
  klass text not null check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten',
                                       'koda-stor', 'granska', 'research', 'bild/media')),
  ordning int not null check (ordning > 0),
  provider text not null,
  model text not null,
  updated_at timestamptz not null default now(),
  unique (klass, ordning),
  foreign key (provider, model) references zeus_model_prices (provider, model) on update cascade
);

comment on table zeus_routing is
  'Kaskadordning per uppgiftsklass: ordning 1 prövas först. Justeras veckovis av växeln.';

insert into zeus_routing (klass, ordning, provider, model)
select k, o, 'anthropic', m
from unnest(array['klassa','sammanfatta','skriva','koda-liten','koda-stor','granska','research']) k
cross join (values (1, 'claude-haiku-5-5'), (2, 'claude-sonnet-5-5'), (3, 'claude-opus-5-5')) v(o, m);

create table zeus_model_locks (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references zeus_workspaces (id) on delete cascade,
  klass text check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten',
                              'koda-stor', 'granska', 'research', 'bild/media')),
  provider text not null,
  model text not null,
  created_at timestamptz not null default now(),
  foreign key (provider, model) references zeus_model_prices (provider, model) on update cascade
);
-- Ett lås per arbetsyta och klass; klass null = alla klasser.
create unique index zeus_model_locks_one on zeus_model_locks (workspace_id, coalesce(klass, '*'));

-- ---------------------------------------------------------------- uppdrag

alter table agent_tasks add column workspace_id uuid references zeus_workspaces (id);
alter table agent_schedules add column workspace_id uuid references zeus_workspaces (id);

update agent_tasks set workspace_id = (select id from zeus_workspaces where slug = 'zeus')
  where workspace_id is null;
update agent_schedules set workspace_id = (select id from zeus_workspaces where slug = 'zeus')
  where workspace_id is null;

alter table agent_tasks alter column workspace_id set not null;
alter table agent_schedules alter column workspace_id set not null;
create index agent_tasks_workspace_pending on agent_tasks (workspace_id, created_at) where status = 'pending';

create or replace function zeus_task_workspace_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  ws zeus_workspaces;
begin
  if tg_op = 'UPDATE' then
    if new.workspace_id is distinct from old.workspace_id then
      raise exception 'zeus_spärr: ett uppdrag kan inte byta arbetsyta';
    end if;
    return new;
  end if;

  if new.workspace_id is null then
    -- Bara två källor får arbetsytan implicit, och båda är Zeus egna:
    -- styrelsen (Board OS finns bara i zeus) och schemat (bär sin arbetsyta).
    if new.source = 'board' then
      select id into new.workspace_id from zeus_workspaces where slug = 'zeus';
    elsif new.schedule_id is not null then
      select workspace_id into new.workspace_id from agent_schedules where id = new.schedule_id;
    end if;
  end if;
  if new.workspace_id is null then
    raise exception 'zeus_spärr: uppdraget saknar workspace_id';
  end if;

  select * into ws from zeus_workspaces where id = new.workspace_id;
  if not found then
    raise exception 'zeus_spärr: okänd arbetsyta';
  end if;
  if ws.status <> 'aktiv' then
    raise exception 'zeus_spärr: arbetsytan % är %, inga nya uppdrag', ws.slug, ws.status;
  end if;
  if (new.source = 'board' or new.board_project_id is not null) and ws.mandate <> 'autonom' then
    raise exception 'zeus_spärr: styrelsens uppdrag får bara ligga i en arbetsyta med mandatet autonom';
  end if;
  return new;
end $$;

create trigger zeus_task_workspace_guard
  before insert or update of workspace_id on agent_tasks
  for each row execute function zeus_task_workspace_guard();

-- Schemat lägger sin egen arbetsyta på uppdraget.
create or replace function dispatch_due_schedules()
returns void language plpgsql security definer set search_path = public as $$
declare
  s record; today date; now_t time; today_dow int; today_dom int;
  over_budget boolean; have_cap boolean;
begin
  today := (now() at time zone 'Europe/Stockholm')::date;
  now_t := (now() at time zone 'Europe/Stockholm')::time;
  today_dow := extract(dow from today)::int;
  today_dom := extract(day from today)::int;
  select blocked into over_budget from public.board_budget_status();

  for s in
    select * from agent_schedules
    where enabled and run_at <= now_t
      and (last_run_on is null or last_run_on < today)
      and (run_dow is null or run_dow = today_dow)
      and (run_dom is null or run_dom = today_dom)
      and (not budget_gated or not over_budget)
  loop
    -- Stale worker code: wait rather than start something that would die
    -- mid-run. No last_run_on stamp, so it fires on the next tick after
    -- the restart.
    if s.requires_capability is not null then
      select exists (
        select 1 from agent_workers w
        where w.enabled and s.requires_capability = any(w.capabilities)
      ) into have_cap;
      if not have_cap then
        continue;
      end if;
    end if;

    if not exists (
      select 1 from agent_tasks t
      where t.schedule_id = s.id
        and t.status in ('pending','claimed','running','waiting_approval')
    ) then
      insert into agent_tasks (goal, schedule_id, workspace_id)
      values (s.goal, s.id, s.workspace_id);
    end if;

    update agent_schedules set last_run_on = today, last_run_at = now() where id = s.id;
  end loop;
end; $$;

-- Den gamla claim-funktionen tar bara zeus-uppdrag, så en worker med äldre
-- kod aldrig kör ett annat projekts uppdrag med Zeus kontext.
create or replace function claim_next_task(p_worker_id uuid)
returns setof agent_tasks language plpgsql security definer set search_path = public as $$
begin
  return query select * from claim_next_task_ws(p_worker_id, array['zeus']);
end; $$;

-- Den nya: exekveraren säger vilka arbetsytor den har kontext och
-- hemligheter för, och får bara uppdrag därifrån.
create or replace function claim_next_task_ws(p_worker_id uuid, p_workspaces text[])
returns setof agent_tasks language plpgsql security definer set search_path = public as $$
declare
  v_task agent_tasks;
begin
  if p_workspaces is null or cardinality(p_workspaces) = 0 then
    raise exception 'zeus_spärr: exekveraren måste ange sina arbetsytor';
  end if;

  select t.* into v_task
  from agent_tasks t
  join zeus_workspaces w on w.id = t.workspace_id
  where t.status = 'pending'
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
end; $$;

-- claim_next_task anropar den nya funktionen, som därför måste finnas först
-- när den gamla ersätts ovan; Postgres löser namnet vid körning, inte här.
revoke execute on function claim_next_task(uuid) from public, anon, authenticated;
revoke execute on function claim_next_task_ws(uuid, text[]) from public, anon, authenticated;

-- ---------------------------------------------------------------- växelns logg

create table zeus_vaxel_log (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references zeus_workspaces (id),
  task_id uuid references agent_tasks (id),
  klass text not null check (klass in ('klassa', 'sammanfatta', 'skriva', 'koda-liten',
                                       'koda-stor', 'granska', 'research', 'bild/media')),
  provider text not null,
  model text not null,
  tier text,
  steg int not null default 1 check (steg between 1 and 10),
  kritisk boolean not null default false,
  status text not null default 'reserverad' check (status in ('reserverad', 'klar', 'fel')),
  tokens_in bigint check (tokens_in >= 0),
  tokens_out bigint check (tokens_out >= 0),
  kostnad_sek numeric(12,4) not null check (kostnad_sek >= 0),
  godkand boolean,
  latency_ms int check (latency_ms >= 0),
  fel text,
  exekverare text,
  created_at timestamptz not null default now(),
  updated_at timestamptz
);

comment on table zeus_vaxel_log is
  'Ett rad per modellanrop. Reserveras med uppskattad kostnad FÖRE anropet (trigger: budget, pris, lås, isolering), uppdateras med verklig kostnad efteråt.';

create index zeus_vaxel_log_ws_month on zeus_vaxel_log (workspace_id, created_at);
create index zeus_vaxel_log_task on zeus_vaxel_log (task_id) where task_id is not null;

-- Månadens förbrukning i svensk kalendermånad. Alla rader räknas, även
-- reservationer som aldrig avslutades: hellre för högt än för lågt.
create or replace function zeus_workspace_month_spend(p_workspace uuid)
returns numeric language sql stable security definer set search_path = public as $$
  select coalesce(sum(kostnad_sek), 0)
  from zeus_vaxel_log
  where workspace_id = p_workspace
    and created_at >= (date_trunc('month', now() at time zone 'Europe/Stockholm')
                       at time zone 'Europe/Stockholm')
$$;

create or replace function zeus_vaxel_reserve_guard()
returns trigger language plpgsql set search_path = public as $$
declare
  ws zeus_workspaces;
  pr zeus_model_prices;
  task_ws uuid;
  lk zeus_model_locks;
  spent numeric;
begin
  if new.workspace_id is null then
    raise exception 'vaxel_spärr: workspace_id saknas';
  end if;
  -- Låser arbetsytans rad så att två samtidiga reservationer inte båda
  -- ryms under budgeten var för sig.
  select * into ws from zeus_workspaces where id = new.workspace_id for update;
  if not found then
    raise exception 'vaxel_spärr: okänd arbetsyta';
  end if;
  if ws.status <> 'aktiv' then
    raise exception 'vaxel_spärr: arbetsytan % är %', ws.slug, ws.status;
  end if;
  if new.status <> 'reserverad' then
    raise exception 'vaxel_spärr: ett anrop reserveras innan det körs (status reserverad)';
  end if;
  if new.task_id is not null then
    select workspace_id into task_ws from agent_tasks where id = new.task_id;
    if task_ws is distinct from new.workspace_id then
      raise exception 'vaxel_spärr: isolering, uppdraget hör till en annan arbetsyta';
    end if;
  end if;

  select * into pr from zeus_model_prices where provider = new.provider and model = new.model;
  if not found or not pr.aktiv then
    raise exception 'vaxel_spärr: modellen %/% saknar aktivt pris', new.provider, new.model;
  end if;
  if pr.tier <> 'abonnemang' and new.kostnad_sek <= 0 then
    raise exception 'vaxel_spärr: reservationen måste uppskatta en kostnad över 0 kr';
  end if;
  new.tier := pr.tier;

  select * into lk from zeus_model_locks
  where workspace_id = ws.id and (klass = new.klass or klass is null)
  order by (klass is null)  -- klassens eget lås går före det allmänna
  limit 1;
  if found and (lk.provider, lk.model) is distinct from (new.provider, new.model) then
    raise exception 'vaxel_spärr: arbetsytan % är låst till %/%', ws.slug, lk.provider, lk.model;
  end if;

  if ws.monthly_budget_sek <= 0 then
    raise exception 'budget_spärr: arbetsytan % har ingen budget (0 kr). Ägaren sätter budget i Kommandobryggan.', ws.slug;
  end if;
  spent := zeus_workspace_month_spend(ws.id);
  if spent + new.kostnad_sek > ws.monthly_budget_sek then
    raise exception 'budget_spärr: arbetsytan % har förbrukat % av % kr; anropet skulle kosta upp till % kr',
      ws.slug, round(spent, 2), ws.monthly_budget_sek, round(new.kostnad_sek, 2);
  end if;

  new.created_at := now();
  new.updated_at := null;
  new.godkand := null;
  return new;
end $$;

create trigger zeus_vaxel_reserve_guard
  before insert on zeus_vaxel_log
  for each row execute function zeus_vaxel_reserve_guard();

create or replace function zeus_vaxel_update_guard()
returns trigger language plpgsql set search_path = public as $$
begin
  if tg_op = 'DELETE' then
    raise exception 'vaxel_spärr: loggen raderas inte';
  end if;
  if (new.workspace_id, new.task_id, new.klass, new.provider, new.model, new.steg, new.created_at)
     is distinct from
     (old.workspace_id, old.task_id, old.klass, old.provider, old.model, old.steg, old.created_at) then
    raise exception 'vaxel_spärr: ett loggat anrop kan inte flyttas eller skrivas om';
  end if;
  if old.status <> 'reserverad' then
    -- Avslutad rad: bara omdömet får sättas, och bara en gång.
    if (new.status, new.kostnad_sek, new.tokens_in, new.tokens_out, new.latency_ms, new.fel)
       is distinct from
       (old.status, old.kostnad_sek, old.tokens_in, old.tokens_out, old.latency_ms, old.fel) then
      raise exception 'vaxel_spärr: ett avslutat anrop ändras inte';
    end if;
    if old.godkand is not null and new.godkand is distinct from old.godkand then
      raise exception 'vaxel_spärr: omdömet är redan satt';
    end if;
  elsif new.status = 'reserverad' and new.kostnad_sek < old.kostnad_sek then
    raise exception 'vaxel_spärr: en reservation sänks inte innan anropet är klart';
  end if;
  new.updated_at := now();
  return new;
end $$;

create trigger zeus_vaxel_update_guard
  before update or delete on zeus_vaxel_log
  for each row execute function zeus_vaxel_update_guard();

-- ---------------------------------------------------------------- vyer

create view zeus_workspace_oversikt with (security_invoker = true) as
select w.id, w.slug, w.name, w.purpose, w.phase, w.mandate, w.status,
       w.monthly_budget_sek,
       zeus_workspace_month_spend(w.id) as manadens_kostnad_sek,
       greatest(w.monthly_budget_sek - zeus_workspace_month_spend(w.id), 0) as kvar_sek,
       (select count(*) from agent_tasks t
         where t.workspace_id = w.id and t.status in ('pending','claimed','running','waiting_approval')) as aktiva_uppdrag,
       w.repo_url, w.database_ref, w.site_url
from zeus_workspaces w;

create view zeus_vaxel_statistik with (security_invoker = true) as
select l.workspace_id, l.klass, l.provider, l.model,
       count(*) as anrop,
       count(*) filter (where l.godkand) as godkanda,
       count(*) filter (where l.godkand = false) as underkanda,
       sum(l.kostnad_sek) as kostnad_sek,
       case when count(*) filter (where l.godkand) > 0
            then sum(l.kostnad_sek) / count(*) filter (where l.godkand) end as kostnad_per_godkant_sek,
       round(avg(l.latency_ms)) as snitt_ms
from zeus_vaxel_log l
where l.created_at > now() - interval '28 days' and l.status <> 'reserverad'
group by l.workspace_id, l.klass, l.provider, l.model;

-- ---------------------------------------------------------------- RLS

alter table zeus_workspaces enable row level security;
alter table zeus_model_prices enable row level security;
alter table zeus_routing enable row level security;
alter table zeus_model_locks enable row level security;
alter table zeus_vaxel_log enable row level security;

create policy zeus_workspaces_owner on zeus_workspaces for all to authenticated
  using (is_admin()) with check (is_admin());
create policy zeus_model_prices_owner on zeus_model_prices for all to authenticated
  using (is_admin()) with check (is_admin());
create policy zeus_routing_owner on zeus_routing for all to authenticated
  using (is_admin()) with check (is_admin());
create policy zeus_model_locks_owner on zeus_model_locks for all to authenticated
  using (is_admin()) with check (is_admin());
-- Loggen skrivs bara av exekveraren och växeln (service_role); ägaren läser.
create policy zeus_vaxel_log_owner_read on zeus_vaxel_log for select to authenticated
  using (is_admin());

revoke execute on function zeus_workspace_month_spend(uuid) from public, anon;
grant execute on function zeus_workspace_month_spend(uuid) to authenticated;

-- ---------------------------------------------------------------- självtest

-- Kör: select * from zeus_selftest_multiprojekt();
-- Varje fall körs i en deltransaktion som rullas tillbaka; inget lämnas kvar.
create or replace function zeus_selftest_multiprojekt()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  z uuid; m uuid; a uuid; t uuid; w uuid; msg text; msg2 text; got uuid;
begin
  select id into z from zeus_workspaces where slug = 'zeus';
  select id into m from zeus_workspaces where slug = 'mingle';
  select id into a from zeus_workspaces where slug = 'aurefold';

  -- 1. utan workspace_id
  begin
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (null, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.01);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop utan workspace_id stoppas'; ok := msg is not null; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 2. budget 0 (alla fyra arbetsytor från start)
  begin
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.01);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop i arbetsyta med budget 0 stoppas'; ok := msg like 'budget_spärr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 3. inom budget går igenom, över budget stoppas
  msg2 := null;
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 2);
    begin
      insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
      values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 9);
      msg2 := 'släpptes igenom';
    exception when others then
      msg2 := sqlerrm;
    end;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop inom budget går igenom'; ok := msg is null; detalj := coalesce(msg, '2 av 10 kr reserverades'); return next;
  test := 'anrop över budget stoppas'; ok := msg2 like 'budget_spärr%'; detalj := coalesce(msg2, 'kördes inte'); return next;

  -- 4. isolering: ett mingle-uppdrag kan inte debiteras eller köras i aurefold
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id in (m, a);
    insert into agent_tasks (goal, workspace_id, status) values ('selftest', m, 'cancelled') returning id into t;
    insert into zeus_vaxel_log (workspace_id, task_id, klass, provider, model, kostnad_sek)
    values (a, t, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'mingle-uppdrag kan inte använda aurefolds arbetsyta'; ok := msg like '%isolering%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 5. exekveraren får bara uppdrag från sina egna arbetsytor
  begin
    select id into w from agent_workers order by last_seen_at desc nulls last limit 1;
    insert into agent_tasks (goal, workspace_id) values ('selftest', m) returning id into t;
    select id into got from claim_next_task_ws(w, array['aurefold']);
    msg := case when got = t then 'aurefolds exekverare fick ett mingle-uppdrag' end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'exekverare för aurefold får inte mingles uppdrag'; ok := msg is null; detalj := coalesce(msg, 'fick inget uppdrag från mingle'); return next;

  -- 6. uppdrag utan arbetsyta
  begin
    insert into agent_tasks (goal) values ('selftest');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'uppdrag utan workspace_id stoppas'; ok := msg like '%saknar workspace_id%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 7. styrelsens uppdrag utanför autonom
  begin
    insert into agent_tasks (goal, source, workspace_id) values ('selftest', 'board', m);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'styrelsens uppdrag stoppas utanför autonom'; ok := msg like '%autonom%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 8. exekveraren/växeln kan inte höja budgeten
  begin
    perform set_config('request.jwt.claims', '{"role":"service_role"}', true);
    update zeus_workspaces set monthly_budget_sek = 100 where id = z;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'service_role kan inte ändra budget'; ok := msg like '%bara ägaren%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 9. låst modell
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_model_locks (workspace_id, provider, model) values (m, 'anthropic', 'claude-haiku-5-5');
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'skriva', 'anthropic', 'claude-sonnet-5-5', 0.5);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'låst modell kan inte bytas'; ok := msg like '%låst%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 10. reservation först, kostnad över 0, känt pris
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek, status)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5, 'klar');
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'anrop utan reservation stoppas'; ok := msg like '%reserveras%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'reservation på 0 kr stoppas'; ok := msg like '%över 0 kr%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id = m;
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'openai', 'okand-modell', 0.5);
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'modell utan pris stoppas'; ok := msg like '%saknar aktivt pris%'; detalj := coalesce(msg, 'släpptes igenom'); return next;

  -- 11. loggen går inte att flytta eller radera
  begin
    perform set_config('request.jwt.claims', '', true);
    update zeus_workspaces set monthly_budget_sek = 10 where id in (m, a);
    insert into zeus_vaxel_log (workspace_id, klass, provider, model, kostnad_sek)
    values (m, 'klassa', 'anthropic', 'claude-haiku-5-5', 0.5) returning id into t;
    update zeus_vaxel_log set workspace_id = a where id = t;
    msg := null; raise exception 'zeus_selftest_rollback';
  exception when others then
    msg := nullif(sqlerrm, 'zeus_selftest_rollback');
  end;
  test := 'loggat anrop kan inte flyttas till en annan arbetsyta'; ok := msg like '%flyttas%'; detalj := coalesce(msg, 'släpptes igenom'); return next;
end $$;

revoke execute on function zeus_selftest_multiprojekt() from public, anon, authenticated;
