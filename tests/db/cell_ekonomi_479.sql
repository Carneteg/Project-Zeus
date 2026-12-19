begin;
do $$
begin
  if (select count(*) from zeus_selftest_cell_ekonomi_479() where ok) <> 2
     or (select count(*) from zeus_selftest_beslutsko_ekonomi() where ok) <> 5 then
    raise exception '479 eller ekonomiprovet föll';
  end if;
end $$;

-- Mutation mot exakt föregående vy. Kör samma prov även efter återställning.
select pg_get_functiondef('zeus_selftest_cell_ekonomi_479()'::regprocedure) as prov \gset
\ir ../../supabase/rollback/479_cell_ekonomi.sql
:prov;
do $$
begin
  if (select count(*) from zeus_selftest_cell_ekonomi_479() where not ok) <> 2 then
    raise exception '479 missade den gamla vyn';
  end if;
end $$;
rollback;
