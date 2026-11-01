-- 192: Kommandobryggan v3 skiva 1 (plan v3, Tobias 2026-11-01 "ja 192"): en beslutskö för allt
-- som väntar på ägaren, ekonomi per projektcell och Zeus för sig, och en sammanhållen händelselogg.
-- Inga värden ändras: Zeus tak och trappan läses ur inställningarna som förut (2 500 kr/månad,
-- trappan med 50 000-steget). Inga data tas bort.
--
--   zeus_agarbeslut.project_id/forfaller_at/prioritet   en fråga kan höra till ett projekt, ha ett
--                                                        förfallodatum och en prioritet
--   zeus_agarbeslut_projekt_fran_plan (trigger)         en fråga om en byggplan får planens projekt
--   zeus_agarbeslut_markera(...)                         bara Claude/agenter: sätt projekt, datum, prioritet
--   zeus_beslutsko                                       allt som väntar på ägaren, en rad per beslut
--   zeus_pilot_kostnader()                               pilotkörningarnas kostnad, bara ägaren och Zeus
--   zeus_kostnadsposter                                  samma poster som zeus_manad_kostnad, med projekt
--   zeus_cell_ekonomi                                    månadens kostnad, budget och netto per cell och Zeus
--   zeus_handelselogg                                    vem, när, vad och kostnad ur befintliga loggar
--   zeus_selftest_beslutsko_ekonomi()                    prov, allt rullas tillbaka
--
-- Vyerna är security_invoker: ägaren läser dem med samma RLS som tabellerna under.

alter table zeus_agarbeslut
  add column if not exists project_id uuid references board_projects(id) on delete set null,
  add column if not exists forfaller_at timestamptz,
  add column if not exists prioritet text not null default 'normal';
alter table zeus_agarbeslut drop constraint if exists zeus_agarbeslut_prioritet_check;
alter table zeus_agarbeslut add constraint zeus_agarbeslut_prioritet_check
  check (prioritet in ('hog', 'normal', 'lag'));
create index if not exists zeus_agarbeslut_projekt on zeus_agarbeslut (project_id) where project_id is not null;

create or replace function zeus_agarbeslut_projekt_fran_plan()
returns trigger language plpgsql security definer set search_path = public as $$
begin
  if new.project_id is null and new.byggplan_id is not null then
    select p.project_id into new.project_id from zeus_byggplaner p where p.id = new.byggplan_id;
  end if;
  return new;
end $$;
revoke all on function zeus_agarbeslut_projekt_fran_plan() from public, anon, authenticated;

drop trigger if exists zeus_agarbeslut_projekt_fran_plan on zeus_agarbeslut;
create trigger zeus_agarbeslut_projekt_fran_plan
  before insert or update of byggplan_id on zeus_agarbeslut
  for each row execute function zeus_agarbeslut_projekt_fran_plan();

-- Befintliga frågor om en byggplan får planens projekt.
update zeus_agarbeslut a set project_id = p.project_id
  from zeus_byggplaner p
 where a.byggplan_id = p.id and a.project_id is null;

create or replace function zeus_agarbeslut_markera(
  p_id uuid, p_project_id uuid default null, p_forfaller_at timestamptz default null,
  p_prioritet text default null
)
returns jsonb
language plpgsql security definer set search_path = public as $$
declare
  b zeus_agarbeslut;
begin
  if zeus_request_role() not in ('service_role', '') then
    raise exception 'zeus_spärr: bara Claude eller en agent markerar en fråga';
  end if;
  if p_prioritet is not null and p_prioritet not in ('hog', 'normal', 'lag') then
    raise exception 'zeus_spärr: prioriteten är hog, normal eller lag';
  end if;
  if p_project_id is not null and not exists (select 1 from board_projects where id = p_project_id) then
    raise exception 'zeus_spärr: projektet finns inte';
  end if;
  select * into b from zeus_agarbeslut where id = p_id for update;
  if not found then
    raise exception 'zeus_spärr: frågan finns inte';
  end if;
  if b.status <> 'vantar' then
    raise exception 'zeus_spärr: bara en väntande fråga markeras (status %)', b.status;
  end if;
  update zeus_agarbeslut
     set project_id = coalesce(p_project_id, project_id),
         forfaller_at = coalesce(p_forfaller_at, forfaller_at),
         prioritet = coalesce(p_prioritet, prioritet)
   where id = p_id;
  return jsonb_build_object('id', p_id, 'project_id', coalesce(p_project_id, b.project_id),
                            'forfaller_at', coalesce(p_forfaller_at, b.forfaller_at),
                            'prioritet', coalesce(p_prioritet, b.prioritet));
end $$;
revoke all on function zeus_agarbeslut_markera(uuid, uuid, timestamptz, text) from public, anon, authenticated;
grant execute on function zeus_agarbeslut_markera(uuid, uuid, timestamptz, text) to service_role;

-- Beslutskön: samma urval som dagens sida visar under "Vad väntar på dig", från alla köer.
-- niva: projekt när beslutet hör till ett projekt, annars zeus. svar: den RPC eller tabell som
-- dagens sida redan använder för att svara; vyn ändrar inget.
create or replace view zeus_beslutsko with (security_invoker = true) as
select 'agarbeslut'::text as kalla, a.id,
       case when a.project_id is null then 'zeus' else 'projekt' end as niva,
       a.project_id, bp.name as projekt, a.rubrik, a.forklaring as beskrivning,
       a.prioritet, a.forfaller_at, a.kostnad_sek as belopp_sek, a.skapad_at,
       'zeus_agarbeslut_svara'::text as svar
  from zeus_agarbeslut a left join board_projects bp on bp.id = a.project_id
 where a.status = 'vantar'
union all
select 'styrelse', r.id, case when r.project_id is null then 'zeus' else 'projekt' end,
       r.project_id, bp.name, r.title, r.recommendation, 'normal',
       (r.deadline::timestamp at time zone 'Europe/Stockholm') + interval '1 day',
       r.value_sek, r.created_at, 'board_requests'
  from board_requests r left join board_projects bp on bp.id = r.project_id
 where r.status = 'öppen'
union all
select 'godkannande', ap.id,
       case when coalesce(t.projekt_id, t.board_project_id) is null then 'zeus' else 'projekt' end,
       coalesce(t.projekt_id, t.board_project_id), bp.name, ap.action, ap.description, 'hog',
       ap.deadline, null::numeric, ap.created_at, 'agent_approvals'
  from agent_approvals ap
  left join agent_tasks t on t.id = ap.task_id
  left join board_projects bp on bp.id = coalesce(t.projekt_id, t.board_project_id)
 where ap.status = 'pending'
union all
select 'ide', i.ide_id, 'projekt', i.project_id, bp.name, i.titel, i.board_utlatande, 'normal',
       null::timestamptz, i.budget_bygge_sek, i.updated_at, 'zeus_ide_besluta'
  from zeus_ide_status i left join board_projects bp on bp.id = i.project_id
 where i.status = 'vantar_godkannande'
union all
select 'leveranssteg', s.steg_id, 'projekt', s.project_id, s.projekt, s.titel, s.forslag_motivering, 'normal',
       (s.senast::timestamp at time zone 'Europe/Stockholm') + interval '1 day',
       s.automation_kostnad_sek, s.uppdaterad_at, 'zeus_leveranssteg_besluta'
  from zeus_leveranssteg_status s
 where s.agarbeslutat = false and s.foreslaget_lage is not null and s.foreslaget_lage <> s.lage
   and s.status not in ('klar', 'kvitterad')
union all
select 'bestallning', b.bestallning_id, 'zeus', null::uuid, null::text, b.titel,
       'Utlåtande ' || coalesce(b.utlatande_kod, '–'), 'normal', null::timestamptz, b.budget_sek,
       b.updated_at, 'zeus_bygg_godkann'
  from zeus_bestallning_status b
 where b.status = 'vantar_godkannande'
union all
select 'eskalering', e.id, 'zeus', null::uuid, null::text, 'Eskalering: ' || e.kod, e.fraga, 'hog',
       null::timestamptz, null::numeric, e.created_at, 'zeus_eskalering_svara'
  from zeus_eskaleringar e
 where e.status = 'oppen'
union all
select 'budget', g.id, 'zeus', null::uuid, null::text, 'Mer pengar för ' || to_char(g.manad, 'YYYY-MM'),
       g.motivering, 'normal', null::timestamptz, g.begart_sek, g.skapad_at, 'zeus_budget_besluta'
  from zeus_budgetbegaran g
 where g.status = 'vantar';

-- Avstämda pilotkörningar (v5) räknas i zeus_manad_kostnad men tabellen är inte öppen för ägarens
-- webbläsare. Funktionen ger bara de fyra fälten kostnaden behöver, och bara till ägaren eller Zeus.
create or replace function zeus_pilot_kostnader()
returns table (post_id uuid, tid timestamptz, belopp_sek numeric, workspace_id uuid)
language sql stable security definer set search_path = public as $$
  select p.id, p.runner_avstamd_at, p.runner_faktisk_sek, b.workspace_id
    from zeus_v5_piloter p join zeus_bestallningar b on b.id = p.bestallning_id
   where p.runner_faktisk_sek is not null
     and (public.is_admin() or zeus_request_role() in ('service_role', ''))
$$;
revoke all on function zeus_pilot_kostnader() from public, anon;
grant execute on function zeus_pilot_kostnader() to authenticated, service_role;

-- Kostnadsposterna: exakt de poster zeus_manad_kostnad räknar (i_budget), plus GitHub-minuter för
-- molnkörningar som visas för sig och inte räknas mot taket. Projektet tas från posten, annars från
-- uppdraget, annars från byggordern som uppdraget kör.
create or replace view zeus_kostnadsposter with (security_invoker = true) as
with uppdrag as (
  select t.id, t.workspace_id,
         coalesce(t.projekt_id, t.board_project_id,
                  (select o.project_id from zeus_byggorder o where o.task_id = t.id limit 1)) as project_id
    from agent_tasks t
)
select 'ai'::text as kalla, v.id as post_id, v.created_at as tid, v.kostnad_sek as belopp_sek,
       v.workspace_id, u.project_id, true as i_budget
  from zeus_vaxel_log v left join uppdrag u on u.id = v.task_id
union all
select 'modul', m.id, m.created_at, m.kostnad_sek, m.workspace_id, coalesce(m.project_id, u.project_id), true
  from zeus_modul_anrop m left join uppdrag u on u.id = m.task_id
union all
select 'uppdrag', t.id, t.created_at, t.cost_sek, t.workspace_id, u.project_id, true
  from agent_tasks t join uppdrag u on u.id = t.id
 where t.cost_sek is not null
   and not exists (select 1 from zeus_vaxel_log v where v.task_id = t.id)
union all
select 'kop', l.id, l.created_at, l.amount_sek,
       coalesce(bp.workspace_id, case when l.project_id is null then (select id from zeus_workspaces where slug = 'zeus') end),
       l.project_id, true
  from board_ledger l left join board_projects bp on bp.id = l.project_id
 where l.kind = 'köp' and l.status in ('godkänd', 'bokförd')
union all
select 'pilot', p.post_id, p.tid, p.belopp_sek, p.workspace_id, null::uuid, true
  from zeus_pilot_kostnader() p
union all
select 'github', k.id, coalesce(k.klar_at, k.begard_at), k.kostnad_sek,
       coalesce(u.workspace_id, (select bp.workspace_id from board_projects bp where bp.id = o.project_id)),
       coalesce(o.project_id, u.project_id), false
  from zeus_moln_korningar k
  left join uppdrag u on u.id = k.task_id
  left join zeus_byggorder o on o.id = k.byggorder_id
 where k.kostnad_sek is not null;

-- Ekonomi per cell för innevarande månad (Europe/Stockholm, samma gräns som budgeten).
-- niva projekt: ett aktivt projekt. zeus: Zeus egen arbetsyta utan projekt. gemensamt: kostnad som
-- inte hör till något projekt eller Zeus. totalt: hela månaden mot taket (budget.manadstak_totalt_sek).
-- Netto = verifierad intäkt minus projektets kostnad totalt.
create or replace view zeus_cell_ekonomi with (security_invoker = true) as
with m as (
  select (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm') as start
),
zeus as (select id, monthly_budget_sek from zeus_workspaces where slug = 'zeus'),
k as (
  select p.*, p.tid >= m.start as denna_manad,
         case when p.project_id is not null then 'projekt'
              when p.workspace_id = (select id from zeus) then 'zeus'
              else 'gemensamt' end as niva
    from zeus_kostnadsposter p, m
),
per_projekt as (
  select project_id,
         coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0) as manad,
         coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0) as github,
         coalesce(sum(belopp_sek) filter (where i_budget), 0) as totalt
    from k where niva = 'projekt' group by project_id
)
select 'projekt'::text as niva, bp.id as project_id, bp.name as namn,
       (select f.budget_bygge_sek + coalesce(f.hojningar_sek, 0) from zeus_projekt_forlopp f where f.project_id = bp.id) as budget_sek,
       coalesce(pp.manad, 0) as forbrukat_manad_sek, coalesce(pp.github, 0) as github_manad_sek,
       coalesce(pp.totalt, 0) as forbrukat_totalt_sek,
       coalesce(bp.revenue_verified_sek, 0) as intakt_verifierad_sek,
       coalesce(bp.revenue_assumed_sek, 0) as intakt_antagen_sek,
       coalesce(bp.revenue_verified_sek, 0) - coalesce(pp.totalt, 0) as netto_sek,
       (select start from m) as manad_start
  from board_projects bp left join per_projekt pp on pp.project_id = bp.id
 where bp.closed_at is null and bp.status <> 'dödad'
union all
select 'zeus', null, 'Zeus', (select monthly_budget_sek from zeus),
       coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where i_budget), 0), 0, 0,
       -coalesce(sum(belopp_sek) filter (where i_budget), 0), (select start from m)
  from k where niva = 'zeus'
union all
select 'gemensamt', null, 'Utan projekt', null,
       coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where i_budget), 0), 0, 0,
       -coalesce(sum(belopp_sek) filter (where i_budget), 0), (select start from m)
  from k where niva = 'gemensamt'
union all
select 'totalt', null, 'Hela Zeus',
       (select (i.varde #>> '{}')::numeric from zeus_installningar i where i.nyckel = 'budget.manadstak_totalt_sek'),
       coalesce(sum(belopp_sek) filter (where i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where not i_budget and denna_manad), 0),
       coalesce(sum(belopp_sek) filter (where i_budget), 0),
       (select coalesce(sum(revenue_verified_sek), 0) from board_projects),
       (select coalesce(sum(revenue_assumed_sek), 0) from board_projects),
       (select coalesce(sum(revenue_verified_sek), 0) from board_projects)
         - coalesce(sum(belopp_sek) filter (where i_budget), 0),
       (select start from m)
  from k;

-- Händelseloggen: befintliga loggar i en ström. Läser bara; inget skrivs om.
create or replace view zeus_handelselogg with (security_invoker = true) as
select a.besvarad_at as tid, case when a.project_id is null then 'zeus' else 'projekt' end as niva,
       a.project_id, 'beslut'::text as typ, a.rubrik, 'Svar: ' || a.status || coalesce(' · ' || a.kommentar, '') as detalj,
       a.kostnad_sek, 'agaren'::text as aktor, a.id as kalla_id
  from zeus_agarbeslut a where a.besvarad_at is not null
union all
select a.verkstalld_at, case when a.project_id is null then 'zeus' else 'projekt' end, a.project_id,
       'verkstallt', a.rubrik, a.status || coalesce(' · ' || a.resultat, ''), null::numeric, a.fragat_av, a.id
  from zeus_agarbeslut a where a.verkstalld_at is not null
union all
select l.created_at, 'zeus', null::uuid, 'installning', l.tabell || ' ' || (l.nyckel #>> '{}'),
       l.handling || coalesce(' · ' || array_to_string(l.andrade_falt, ', '), ''), null::numeric,
       l.aktor, l.id
  from zeus_installning_logg l
union all
select r.answered_at, case when r.project_id is null then 'zeus' else 'projekt' end, r.project_id,
       'styrelse', r.title, r.status || coalesce(' · ' || r.answer, ''), r.value_sek, 'agaren', r.id
  from board_requests r where r.answered_at is not null
union all
select g.beslutad_at, 'zeus', null::uuid, 'budget', 'Mer pengar för ' || to_char(g.manad, 'YYYY-MM'),
       g.status || coalesce(' · ' || g.kommentar, ''), g.beviljat_sek, 'agaren', g.id
  from zeus_budgetbegaran g where g.beslutad_at is not null
union all
select e.besvarad_at, 'zeus', null::uuid, 'eskalering', 'Eskalering: ' || e.kod,
       coalesce(e.svar, '') || coalesce(' · ' || e.kommentar, ''), null::numeric, 'agaren', e.id
  from zeus_eskaleringar e where e.besvarad_at is not null
union all
select o.uppdaterad_at, 'projekt', o.project_id, 'byggorder', 'Del ' || o.del_nr || ': ' || o.titel,
       o.status || coalesce(' · ' || left(o.utfall, 300), ''), o.kostnad_sek, 'zeus', o.id
  from zeus_byggorder o where o.status in ('godkand', 'underkand', 'stoppad')
union all
select k.klar_at, case when coalesce(o.project_id, t.board_project_id) is null then 'zeus' else 'projekt' end,
       coalesce(o.project_id, t.board_project_id), 'molnkorning',
       'Molnkörning ' || coalesce(k.github_run_id::text, k.id::text),
       k.status || coalesce(' · ' || k.orsak, ''), k.kostnad_sek, 'molnet', k.id
  from zeus_moln_korningar k
  left join zeus_byggorder o on o.id = k.byggorder_id
  left join agent_tasks t on t.id = k.task_id
 where k.klar_at is not null;

revoke all on zeus_beslutsko, zeus_kostnadsposter, zeus_cell_ekonomi, zeus_handelselogg from public, anon, authenticated;
grant select on zeus_beslutsko, zeus_kostnadsposter, zeus_cell_ekonomi, zeus_handelselogg to authenticated;

-- Kör: select * from zeus_selftest_beslutsko_ekonomi();  Allt rullas tillbaka.
create or replace function zeus_selftest_beslutsko_ekonomi()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  agent_claims text := '{"role":"service_role"}';
  msg text;
  b uuid;
  p uuid;
  plan uuid;
  n int;
  s numeric;
begin
  perform set_config('zeus.moln_dispatch_av', '1', true);

  -- 1. Markera: bara Claude/agenter, bara väntande frågor, giltig prioritet; kön visar nivån.
  msg := null;
  begin
    insert into board_projects (name, thesis, status) values ('Självtest 192', 'Prov för beslutskön.', 'aktiv')
      returning id into p;
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('ovrigt', 'Prov 192', 'Självtest: en fråga i beslutskön.', 'inget', 'inget');
    if (select niva from zeus_beslutsko where kalla = 'agarbeslut' and id = b) <> 'zeus' then
      msg := 'en fråga utan projekt hamnade inte under Zeus';
    end if;
    if msg is null then
      perform zeus_agarbeslut_markera(b, p, now() + interval '2 days', 'hog');
      select count(*) into n from zeus_beslutsko
       where kalla = 'agarbeslut' and id = b and niva = 'projekt' and project_id = p
         and prioritet = 'hog' and forfaller_at is not null and projekt = 'Självtest 192';
      if n <> 1 then msg := 'markeringen syns inte i kön'; end if;
    end if;
    if msg is null then
      begin
        perform zeus_agarbeslut_markera(b, null, null, 'brådskande');
        msg := 'en okänd prioritet godtogs';
      exception when others then
        if sqlerrm not like '%prioriteten%' then msg := sqlerrm; end if;
      end;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', owner_claims, true);
      begin
        perform zeus_agarbeslut_markera(b, null, null, 'lag');
        msg := 'ägarens webbläsare kunde markera';
      exception when others then null;
      end;
    end if;
    if msg is null then
      perform zeus_agarbeslut_svara(b, 'ja', null);
      if exists (select 1 from zeus_beslutsko where kalla = 'agarbeslut' and id = b) then
        msg := 'en besvarad fråga låg kvar i kön';
      elsif not exists (select 1 from zeus_handelselogg where kalla_id = b and typ = 'beslut') then
        msg := 'svaret saknas i händelseloggen';
      end if;
    end if;
    if msg is null then
      perform set_config('request.jwt.claims', agent_claims, true);
      begin
        perform zeus_agarbeslut_markera(b, null, null, 'lag');
        msg := 'en besvarad fråga kunde markeras';
      exception when others then null;
      end;
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'markera: bara agenter, bara väntande, giltig prioritet; kön visar projekt och nivå; svaret loggas';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 2. En fråga om en byggplan får planens projekt.
  msg := null;
  begin
    insert into board_projects (name, thesis, status) values ('Självtest 192 plan', 'Prov för planens projekt.', 'aktiv')
      returning id into p;
    -- Planen läggs direkt, som 185:s egna funktioner gör (vakten släpper bara med flaggan).
    perform set_config('zeus.byggorder_fn', '1', true);
    insert into zeus_byggplaner (project_id, version, delar, total_sek, sha256, motivering)
    values (p, 1, '[]'::jsonb, 10, repeat('a', 64), 'Självtest av planens projekt.')
    returning id into plan;
    perform set_config('zeus.byggorder_fn', '', true);
    perform set_config('request.jwt.claims', agent_claims, true);
    b := zeus_agarbeslut_skapa('ovrigt', 'Prov plan', 'Självtest: en fråga om en byggplan.', 'inget', 'inget');
    update zeus_agarbeslut set byggplan_id = plan where id = b;
    if (select project_id from zeus_agarbeslut where id = b) is distinct from p then
      msg := 'frågan fick inte planens projekt';
    end if;
    raise exception 'zeus_selftest_rollback';
  exception when others then if sqlerrm <> 'zeus_selftest_rollback' then msg := sqlerrm; end if;
  end;
  test := 'en fråga om en byggplan får planens projekt';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 3. Kostnadsposterna stämmer exakt med budgetens summa, totalt och per arbetsyta.
  msg := null;
  select coalesce(sum(belopp_sek), 0) into s from zeus_kostnadsposter
   where i_budget and tid >= (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm');
  if s <> zeus_manad_kostnad(null) then
    msg := 'posterna ' || s || ' mot budgetens ' || zeus_manad_kostnad(null);
  end if;
  if msg is null then
    select string_agg(w.slug, ', ') into msg from zeus_workspaces w
     where zeus_manad_kostnad(w.id) <> (
       select coalesce(sum(k.belopp_sek), 0) from zeus_kostnadsposter k
        where k.i_budget and k.workspace_id = w.id
          and k.tid >= (date_trunc('month', now() at time zone 'Europe/Stockholm') at time zone 'Europe/Stockholm'));
    if msg is not null then msg := 'arbetsytor som inte stämmer: ' || msg; end if;
  end if;
  test := 'kostnadsposterna stämmer med zeus_manad_kostnad, totalt och per arbetsyta';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  -- 4. Cellerna delar upp månaden utan att tappa eller dubbelräkna något.
  msg := null;
  select coalesce(sum(forbrukat_manad_sek), 0) into s from zeus_cell_ekonomi where niva <> 'totalt';
  if s <> (select forbrukat_manad_sek from zeus_cell_ekonomi where niva = 'totalt') then
    msg := 'cellerna summerar till ' || s || ', totalen är ' || (select forbrukat_manad_sek from zeus_cell_ekonomi where niva = 'totalt');
  elsif (select forbrukat_manad_sek from zeus_cell_ekonomi where niva = 'totalt') <> zeus_manad_kostnad(null) then
    msg := 'totalen skiljer sig från budgetens summa';
  elsif (select count(*) from zeus_cell_ekonomi where niva in ('zeus', 'gemensamt', 'totalt')) <> 3 then
    msg := 'raderna för Zeus, utan projekt och totalt saknas';
  elsif (select budget_sek from zeus_cell_ekonomi where niva = 'totalt')
        is distinct from (select (varde #>> '{}')::numeric from zeus_installningar where nyckel = 'budget.manadstak_totalt_sek') then
    msg := 'taket är inte inställningens värde';
  end if;
  test := 'cellerna och Zeus summerar till månadens kostnad; taket kommer ur inställningen';
  ok := msg is null; detalj := coalesce(msg, 'ok'); return next;

  test := 'rättigheter: vyerna är security_invoker, ägaren läser, anon läser inte, webbläsaren markerar inte';
  ok := (select bool_and(coalesce(c.reloptions @> array['security_invoker=true'], false)) from pg_class c
          where c.relname in ('zeus_beslutsko', 'zeus_kostnadsposter', 'zeus_cell_ekonomi', 'zeus_handelselogg')
            and c.relnamespace = 'public'::regnamespace)
    and has_table_privilege('authenticated', 'zeus_beslutsko', 'select')
    and has_table_privilege('authenticated', 'zeus_cell_ekonomi', 'select')
    and has_table_privilege('authenticated', 'zeus_kostnadsposter', 'select')
    and has_table_privilege('authenticated', 'zeus_handelselogg', 'select')
    and not has_table_privilege('anon', 'zeus_beslutsko', 'select')
    and not has_table_privilege('anon', 'zeus_cell_ekonomi', 'select')
    and not has_table_privilege('authenticated', 'zeus_beslutsko', 'insert')
    and not has_function_privilege('authenticated', 'zeus_agarbeslut_markera(uuid,uuid,timestamptz,text)', 'execute')
    and not has_function_privilege('anon', 'zeus_agarbeslut_markera(uuid,uuid,timestamptz,text)', 'execute');
  detalj := case when ok then 'ok' else 'en rättighet är fel' end; return next;
end $$;

revoke all on function zeus_selftest_beslutsko_ekonomi() from public, anon, authenticated;
grant execute on function zeus_selftest_beslutsko_ekonomi() to service_role;
