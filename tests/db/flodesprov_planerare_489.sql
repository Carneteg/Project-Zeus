-- 489 i X7:s driftlika bas (installerad efter 466 och 485 enligt x7_lage.py). Allt rullas tillbaka.
-- Prövar 489:s självtest, att 409:s och 439:s självtester är gröna med de flyttade kontrollsummorna, och att
-- återställningen (två gånger) ger exakt källorna före 489 och att 489 går att installera igen.
begin;
do $$
declare fel text; s text;
begin
  if to_regprocedure('public.zeus_selftest_flodesprov_planerare_489()') is null then
    raise exception '489 installerades inte i X7';
  end if;
  select string_agg(test, ', ') filter (where ok is not true) into fel from zeus_selftest_flodesprov_planerare_489();
  if fel is not null or (select count(*) from zeus_selftest_flodesprov_planerare_489()) <> 5 then
    raise exception '489 föll: %', fel;
  end if;
  foreach s in array array['planstopp_409', 'kritisk_omforsok_439'] loop
    if to_regprocedure('public.zeus_selftest_' || s || '()') is null then continue; end if;
    execute format('select string_agg(test::text, '', '') filter (where ok is not true) from public.%I()', 'zeus_selftest_' || s)
      into fel;
    if fel is not null then raise exception '489 bröt %: %', s, fel; end if;
  end loop;
end $$;
\ir ../../supabase/rollback/489_flodesprov_planerare.sql
\ir ../../supabase/rollback/489_flodesprov_planerare.sql
do $$
begin
  if md5(pg_get_functiondef('public.zeus_nasta_plan_lagg(uuid,text)'::regprocedure)) <> '68f7b4c4d22a6dcb7028a8c7be78d5b8'
     or to_regprocedure('public.zeus_flodesprov_instruktion_489()') is not null
     or (to_regprocedure('public.zeus_selftest_planstopp_409()') is not null
         and md5(pg_get_functiondef(to_regprocedure('public.zeus_selftest_planstopp_409()'))) <> '631a5cf2cdc943bf1de8117176b9ff8c') then
    raise exception '489: återställningen gav inte källorna före 489';
  end if;
end $$;
\ir ../../supabase/migrations/489_flodesprov_planerare.sql
rollback;
