-- 178: Idébevakningen får en egen uppdragsbudget.
--
-- Idébevakningen på GitHub (schema med [IDÉBEVAKNING] i målet) gör 12–15 modellanrop per körning och
-- förbrukade 8,3–8,8 kr innan sista anropet stoppades av standardbudgeten på 10 kr. Det hände
-- 2026-10-28, 10-29 och 10-30. Arbetet gjordes (idén lades in), men uppdraget hamnade i felkön
-- varje morgon. Tobias bad 2026-10-30 om ett eget tak för idébevakningen.
--
-- Ny inställning uppdrag.idebevakning_budget_sek (25 kr, ändras i Kommandobryggan, loggas och kan
-- ångras). Den gäller bara uppdrag som schemaläggaren skapar från ett schema vars mål innehåller
-- [IDÉBEVAKNING], med samma mål som schemat och utan egen budget. Allt annat behåller
-- standardbudgeten. Standardbudgeten (10 kr), 167:s pilot och zeus_uppdrag_budget_guard ändras inte:
-- en egen trigger körs efter vakten (triggrar körs i namnordning) och höjer bara den budget som
-- vakten just satte till standard. Ett schemats mål kan bara ändras av ägaren (007).

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('uppdrag.idebevakning_budget_sek', '25', '25', 'heltal', 0, 100, null, 'kr',
   'Budget för ett idébevakningsuppdrag från schema ([IDÉBEVAKNING]). Omförsök räknas in. Övriga uppdrag får standardbudgeten.')
on conflict (nyckel) do nothing;

create or replace function zeus_uppdrag_idebevakning_budget()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  standard numeric := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
  bevakning numeric := (zeus_installning('uppdrag.idebevakning_budget_sek') #>> '{}')::numeric;
begin
  if new.schedule_id is null or bevakning is null
     or new.budget_sek is distinct from standard
     or new.goal !~ '\[IDÉBEVAKNING\]' then
    return new;
  end if;
  if exists (select 1 from agent_schedules s
              where s.id = new.schedule_id and s.goal = new.goal
                and s.goal ~ '\[IDÉBEVAKNING\]') then
    new.budget_sek := bevakning;
  end if;
  return new;
end $$;
revoke all on function zeus_uppdrag_idebevakning_budget() from public, anon, authenticated, service_role;

-- Namnet sorterar efter zeus_uppdrag_budget_guard, så vakten har redan satt standardbudgeten.
drop trigger if exists zeus_uppdrag_budget_idebevakning on agent_tasks;
create trigger zeus_uppdrag_budget_idebevakning
  before insert on agent_tasks
  for each row execute function zeus_uppdrag_idebevakning_budget();

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_idebevakning_budget();  Allt rullas tillbaka.
create or replace function zeus_selftest_idebevakning_budget()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  standard numeric := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
  bevakning numeric := (zeus_installning('uppdrag.idebevakning_budget_sek') #>> '{}')::numeric;
  bev_sched uuid; annan_sched uuid; t1 uuid; t2 uuid; t3 uuid; t4 uuid;
  b1 numeric; b2 numeric; b3 numeric; b4 numeric;
  -- Schemat får bara skapas av ägaren (038); provet lånar ägarens anspråk och återställer dem.
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
begin
  begin
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_schedules (name, goal, run_at, enabled, workspace_id)
    values ('selftest-178-bevakning', '[TEXTLÄGE] [IDÉBEVAKNING] [GITHUB] selftest 178', '06:00', false, ws)
    returning id into bev_sched;
    insert into agent_schedules (name, goal, run_at, enabled, workspace_id)
    values ('selftest-178-annat', '[TEXTLÄGE] [UTSKICK] selftest 178', '07:00', false, ws)
    returning id into annan_sched;

    insert into agent_tasks (goal, schedule_id, workspace_id, status)
    values ('[TEXTLÄGE] [IDÉBEVAKNING] [GITHUB] selftest 178', bev_sched, ws, 'running') returning id, budget_sek into t1, b1;
    insert into agent_tasks (goal, schedule_id, workspace_id, status)
    values ('[TEXTLÄGE] [UTSKICK] selftest 178', annan_sched, ws, 'running') returning id, budget_sek into t2, b2;
    -- Ett mål som bara låtsas vara idébevakning utan att schemat är det får ingen höjning.
    insert into agent_tasks (goal, schedule_id, workspace_id, status)
    values ('[TEXTLÄGE] [IDÉBEVAKNING] låtsas 178', annan_sched, ws, 'running') returning id, budget_sek into t3, b3;
    -- Idébevakning utan schema (manuellt uppdrag) behåller standardbudgeten.
    insert into agent_tasks (goal, workspace_id, status)
    values ('[TEXTLÄGE] [IDÉBEVAKNING] manuellt 178', ws, 'running') returning id, budget_sek into t4, b4;

    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next; return;
    end if;
  end;

  test := 'idébevakning från schema får egen budget'; ok := b1 is not distinct from bevakning;
  detalj := case when ok then null else 'budget ' || coalesce(b1::text, 'null') || ', väntat ' || bevakning end; return next;

  test := 'annat schema behåller standardbudgeten'; ok := b2 is not distinct from standard;
  detalj := case when ok then null else 'budget ' || coalesce(b2::text, 'null') end; return next;

  test := 'mål som inte matchar schemat får ingen höjning'; ok := b3 is not distinct from standard;
  detalj := case when ok then null else 'budget ' || coalesce(b3::text, 'null') end; return next;

  test := 'idébevakning utan schema behåller standardbudgeten'; ok := b4 is not distinct from standard;
  detalj := case when ok then null else 'budget ' || coalesce(b4::text, 'null') end; return next;
end $$;
revoke all on function zeus_selftest_idebevakning_budget() from public, anon, authenticated, service_role;
