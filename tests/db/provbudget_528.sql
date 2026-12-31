\set ON_ERROR_STOP on
begin;
\ir ../../scripts/driftpaket/provbudget_528.sql
do $$
begin
  if (select count(*)=3 and count(*) filter(where ok)=3
      from public.zeus_selftest_provbudget_528()) is not true then
    raise exception 'Fel i driftprov för provbudget_528';
  end if;
end $$;
-- Kastbar databas. Ersätt endast mätvärden och kontrollera att taket fortfarande prövas.
create or replace function public.zeus_budget_beviljat_manad() returns numeric language sql
as $$ select current_setting('prov.tillagg')::numeric $$;
create or replace function public.zeus_budget_globalt_tak() returns numeric language sql
as $$ select current_setting('prov.globalt')::numeric $$;
do $$
declare r record;
begin
  for r in select * from (values (0,5000),(500,5000),(500,650)) v(extra,tak) loop
    perform set_config('prov.tillagg',r.extra::text,true);
    perform set_config('prov.globalt',r.tak::text,true);
    if (select count(*) from public.zeus_selftest_boardos() where ok)<>8 then
      raise exception '528: fel vid tillägg % och tak %',r.extra,r.tak;
    end if;
  end loop;
end $$;
\ir ../../supabase/rollback/528_provbudget.sql
do $$
begin
  if not exists(select from public.zeus_selftest_boardos() where not ok and test like 'ägaren ändrar%') then
    raise exception '528: ursprungligt fel uteblev';
  end if;
end $$;
rollback;
