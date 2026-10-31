-- 184: Idéanalyser av underlag får en egen uppdragsbudget.
--
-- Ett underlag med kompletteringar läses som en kedja (originalet och upp till 7 kompletteringar,
-- UNDERLAG_MAX_KEDJA i workern). 2026-10-31 stoppades analysen av polymorphic_spec (original och fem
-- kompletteringar) av standardbudgeten på 10 kr efter 7,22 kr; ett omförsök hade samma budget.
-- Tobias höjde det uppdraget till 25 kr med knappen från #361 och bad 2026-10-31 om en egen budget
-- för underlag ("ja, gör egen budget för underlag").
--
-- Ny inställning ide.underlag_budget_sek (25 kr, ändras i Kommandobryggan, loggas och kan ångras).
-- Den gäller bara nya uppdrag med [IDÉUNDERLAG] som skapas av zeus_ide_underlag_skicka (110), det vill
-- säga när zeus.ideunderlag_fn = '1' är satt i transaktionen; zeus_uppdrag_ideunderlag_guard nekar
-- redan alla andra försök att skapa sådana uppdrag. Standardbudgeten (10 kr) och
-- zeus_uppdrag_budget_guard ändras inte: en egen trigger körs efter vakten (triggrar körs i
-- namnordning) och höjer bara den budget som vakten just satte till standard. Befintliga uppdrag
-- ändras inte.

insert into zeus_installningar (nyckel, varde, standard, typ, min, max, monster, enhet, beskrivning) values
  ('ide.underlag_budget_sek', '25', '25', 'heltal', 0, 100, null, 'kr',
   'Budget för analysen av ett idéunderlag eller en komplettering ([IDÉUNDERLAG]). Omförsök räknas in. Övriga uppdrag får standardbudgeten.')
on conflict (nyckel) do nothing;

create or replace function zeus_uppdrag_underlag_budget()
returns trigger language plpgsql security definer set search_path = public as $$
declare
  standard numeric := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
  underlag numeric := (zeus_installning('ide.underlag_budget_sek') #>> '{}')::numeric;
begin
  if underlag is null
     or new.budget_sek is distinct from standard
     or new.goal !~ '\[IDÉUNDERLAG\]'
     or coalesce(current_setting('zeus.ideunderlag_fn', true), '') <> '1' then
    return new;
  end if;
  new.budget_sek := underlag;
  return new;
end $$;
revoke all on function zeus_uppdrag_underlag_budget() from public, anon, authenticated, service_role;

-- Namnet sorterar efter zeus_uppdrag_budget_guard, så vakten har redan satt standardbudgeten.
drop trigger if exists zeus_uppdrag_budget_ideunderlag on agent_tasks;
create trigger zeus_uppdrag_budget_ideunderlag
  before insert on agent_tasks
  for each row execute function zeus_uppdrag_underlag_budget();

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_underlag_budget();  Allt rullas tillbaka.
create or replace function zeus_selftest_underlag_budget()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  ws uuid := (select id from zeus_workspaces where slug = 'zeus');
  standard numeric := (zeus_installning('uppdrag.standardbudget_sek') #>> '{}')::numeric;
  underlag numeric := (zeus_installning('ide.underlag_budget_sek') #>> '{}')::numeric;
  b1 numeric; b2 numeric; b3 numeric; nekad boolean := false;
  -- En egen budget får bara ägaren sätta (zeus_uppdrag_budget_guard); provet lånar ägarens anspråk.
  owner_claims text := '{"role":"authenticated","email":"tobias.carneteg@gmail.com","sub":"00000000-0000-0000-0000-000000000000"}';
  old_claims text := current_setting('request.jwt.claims', true);
  old_flagga text := current_setting('zeus.ideunderlag_fn', true);
begin
  begin
    perform set_config('zeus.ideunderlag_fn', '1', true);
    insert into agent_tasks (goal, workspace_id, status, source)
    values ('[TEXTLÄGE] [IDÉUNDERLAG] selftest 184', ws, 'running', 'ide_underlag') returning budget_sek into b1;
    -- Andra uppdrag i samma transaktion behåller standardbudgeten.
    insert into agent_tasks (goal, workspace_id, status)
    values ('[TEXTLÄGE] selftest 184 annat', ws, 'running') returning budget_sek into b2;
    -- En budget som ägaren satt själv ändras inte.
    perform set_config('request.jwt.claims', owner_claims, true);
    insert into agent_tasks (goal, workspace_id, status, source, budget_sek)
    values ('[TEXTLÄGE] [IDÉUNDERLAG] selftest 184 egen', ws, 'running', 'ide_underlag', 40) returning budget_sek into b3;
    -- Utan funktionens flagga nekas [IDÉUNDERLAG] fortfarande (zeus_uppdrag_ideunderlag_guard).
    perform set_config('zeus.ideunderlag_fn', '', true);
    begin
      insert into agent_tasks (goal, workspace_id, status)
      values ('[TEXTLÄGE] [IDÉUNDERLAG] selftest 184 utan flagga', ws, 'running');
    exception when others then
      nekad := sqlerrm like 'zeus_spärr:%';
    end;
    raise exception 'zeus_selftest_rollback';
  exception when others then
    perform set_config('request.jwt.claims', coalesce(old_claims, ''), true);
    perform set_config('zeus.ideunderlag_fn', coalesce(old_flagga, ''), true);
    if sqlerrm <> 'zeus_selftest_rollback' then
      test := 'självtestet kunde köras'; ok := false; detalj := sqlerrm; return next; return;
    end if;
  end;

  test := 'underlag från zeus_ide_underlag_skicka får egen budget'; ok := b1 is not distinct from underlag;
  detalj := case when ok then null else 'budget ' || coalesce(b1::text, 'null') || ', väntat ' || underlag end; return next;

  test := 'annat uppdrag behåller standardbudgeten'; ok := b2 is not distinct from standard;
  detalj := case when ok then null else 'budget ' || coalesce(b2::text, 'null') end; return next;

  test := 'ägarens egen budget ändras inte'; ok := b3 is not distinct from 40;
  detalj := case when ok then null else 'budget ' || coalesce(b3::text, 'null') end; return next;

  test := 'utan flaggan nekas [IDÉUNDERLAG] som förut'; ok := nekad;
  detalj := case when ok then null else 'uppdraget skapades' end; return next;
end $$;
revoke all on function zeus_selftest_underlag_budget() from public, anon, authenticated, service_role;
