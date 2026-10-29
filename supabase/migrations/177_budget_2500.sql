-- 177: Zeus månadstak blir 2 500 kr.
--
-- Inför Zeus end-to-end-test visade den läsande driftkontrollen 2026-10-29 att 152,52 kr av 500 kr
-- redan var förbrukade i oktober.
--
-- Tobias beslut 2026-10-29:
--   * budget.manadstak_totalt_sek (146, gemensamt tak för alla arbetsytor): 500 → 2 500 kr;
--   * arbetsytan zeus: 500 → 1 500 kr; arbetsytan projekt: 600 → 1 000 kr.
--
-- Standardbudgeten per uppdrag (uppdrag.standardbudget_sek, 10 kr) ändras inte här. Tobias beslutade
-- 50 kr, men höjningen krockar med Rådets pilot i 167 (ej i drift), som räknar med att två
-- Råd-uppdrag med standardbudget ryms i 20 kr. Den tas i en egen migration när piloten sätter
-- uppdragens budget uttryckligen.
--
-- Arbetsytornas tak höjs bara, aldrig ned: projektets budget växer också när ett mandat eller en
-- budgethöjning godkänns (081, 133), och den tillökningen ska inte skrivas över.
-- 500 kr per köp och spärrarna i triggrarna ändras inte. Ändringarna loggas i zeus_installning_logg
-- respektive arbetsytornas logg (038) och kan ångras där.

update zeus_installningar set varde = '2500'::jsonb where nyckel = 'budget.manadstak_totalt_sek';
update zeus_workspaces set monthly_budget_sek = greatest(monthly_budget_sek, 1500) where slug = 'zeus';
update zeus_workspaces set monthly_budget_sek = greatest(monthly_budget_sek, 1000) where slug = 'projekt';

do $$
begin
  if (zeus_installning('budget.manadstak_totalt_sek') #>> '{}')::numeric is distinct from 2500 then
    raise exception 'zeus_spärr: budget.manadstak_totalt_sek är inte 2500 efter 177';
  end if;
end $$;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_budget_2500();  Ändrar inget.
create or replace function zeus_selftest_budget_2500()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v_tak numeric := (zeus_installning('budget.manadstak_totalt_sek') #>> '{}')::numeric;
  v_zeus numeric := (select monthly_budget_sek from zeus_workspaces where slug = 'zeus');
  v_proj numeric := (select monthly_budget_sek from zeus_workspaces where slug = 'projekt');
begin
  test := 'gemensamt månadstak är 2500 kr'; ok := coalesce(v_tak = 2500, false);
  detalj := case when ok then null else 'tak ' || coalesce(v_tak::text, 'saknas') end; return next;

  -- En arbetsyta som saknas (tom testdatabas) är inget fel; en som finns ska ha minst sitt tak.
  test := 'arbetsytan zeus har minst 1500 kr'; ok := v_zeus is null or v_zeus >= 1500;
  detalj := case when ok then null else 'budget ' || v_zeus::text end; return next;

  test := 'arbetsytan projekt har minst 1000 kr'; ok := v_proj is null or v_proj >= 1000;
  detalj := case when ok then null else 'budget ' || v_proj::text end; return next;
end $$;
revoke all on function zeus_selftest_budget_2500() from public, anon, authenticated, service_role;
