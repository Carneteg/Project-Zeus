begin;
do $$
begin
  if (select count(*) from zeus_selftest_projektstart_481() where ok)<>10
    then raise exception '481 föll'; end if;
end $$;
savepoint saknas;
drop trigger zeus_e_start_481 on agent_tasks;
do $$
begin
  if (select count(*) from zeus_selftest_projektstart_481() where not ok and test in ('uppdrag','ny karta'))<>2
    then raise exception 'missade borttagen uppdragsgrind'; end if;
end $$;
rollback to saknas;
drop trigger a001_start_481 on zeus_byggorder;
create trigger a001_start_481 after insert on zeus_byggorder
for each row execute function zeus_projektstart_grind_481();
do $$
begin
  if not exists(select from zeus_selftest_projektstart_481() where not ok and test='order')
    then raise exception 'missade flyttad ordergrind'; end if;
end $$;
rollback to saknas;
\ir ../../supabase/rollback/481_projektstart.sql
rollback;
