-- 255: Totaltaket för projekten blir 10 000 kr i månaden.
--
-- Tobias beslut 2026-11-06 i chatten: "change the cap for zeus to 10 000 kr monthly", förtydligat
-- som totaltaket (svar "Total cap 10,000").
--   * budget.manadstak_totalt_sek (146, gemensamt tak för alla arbetsytor och kostnadsvägar):
--     2 500 → 10 000 kr (177 satte 2 500).
--
-- Det här är BK-C (docs/zeus/AUTONOMI.md: "att höja totaltaket ... Det är Tobias ram"), och beslutet
-- är Tobias eget. Delgränserna ändras inte här: växelns månadstak (vaxel.manadstak_sek), Board OS,
-- självbygget, taket per körning (245) och arbetsytornas budgetar ligger kvar. Taket höjs bara, aldrig
-- ned: står värdet redan högre lämnas det. Ändringen loggas av triggern zeus_installning_logga i
-- zeus_installning_logg och kan ångras med zeus_installning_angra. Raderar inget.

update zeus_installningar
   set varde = '10000'::jsonb
 where nyckel = 'budget.manadstak_totalt_sek'
   and coalesce((varde #>> '{}')::numeric, 0) < 10000;

do $$
begin
  if not exists (select 1 from zeus_installningar where nyckel = 'budget.manadstak_totalt_sek') then
    raise exception 'zeus_spärr: 255 kräver inställningen budget.manadstak_totalt_sek (146)';
  end if;
  if (zeus_installning('budget.manadstak_totalt_sek') #>> '{}')::numeric < 10000 then
    raise exception 'zeus_spärr: budget.manadstak_totalt_sek är under 10000 efter 255';
  end if;
end $$;

-- 177:s självtest kräver exakt 2500 och skulle falla efter höjningen. Det skrivs om till "minst 2500":
-- 177 höjde bara, och 255 höjer vidare. Arbetsytornas två fall är oförändrade.
create or replace function zeus_selftest_budget_2500()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v_tak numeric := (zeus_installning('budget.manadstak_totalt_sek') #>> '{}')::numeric;
  v_zeus numeric := (select monthly_budget_sek from zeus_workspaces where slug = 'zeus');
  v_proj numeric := (select monthly_budget_sek from zeus_workspaces where slug = 'projekt');
begin
  test := 'gemensamt månadstak är minst 2500 kr (255 höjde det till 10000)'; ok := coalesce(v_tak >= 2500, false);
  detalj := case when ok then null else 'tak ' || coalesce(v_tak::text, 'saknas') end; return next;

  test := 'arbetsytan zeus har minst 1500 kr'; ok := v_zeus is null or v_zeus >= 1500;
  detalj := case when ok then null else 'budget ' || v_zeus::text end; return next;

  test := 'arbetsytan projekt har minst 1000 kr'; ok := v_proj is null or v_proj >= 1000;
  detalj := case when ok then null else 'budget ' || v_proj::text end; return next;
end $$;
revoke all on function zeus_selftest_budget_2500() from public, anon, authenticated, service_role;

-- ================================================================ självtest

-- Kör: select * from zeus_selftest_totaltak_255();  Ändrar inget.
create or replace function zeus_selftest_totaltak_255()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  v_tak numeric := (zeus_installning('budget.manadstak_totalt_sek') #>> '{}')::numeric;
begin
  test := 'totaltaket är minst 10000 kr'; ok := coalesce(v_tak >= 10000, false);
  detalj := case when ok then null else 'tak ' || coalesce(v_tak::text, 'saknas') end; return next;
end $$;
revoke all on function zeus_selftest_totaltak_255() from public, anon, authenticated, service_role;
