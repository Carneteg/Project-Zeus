-- 396. Ta bort endast denna ändringssignal och dess prenumerationspolicy.
begin;
do $$
declare
  kalla record;
begin
  for kalla in select n.nspname, c.relname from pg_catalog.pg_trigger t
               join pg_catalog.pg_class c on c.oid = t.tgrelid
               join pg_catalog.pg_namespace n on n.oid = c.relnamespace
               where n.nspname = 'public' and t.tgname = 'zeus_agarvy_396'
                 and t.tgfoid = to_regprocedure('public.zeus_agarvy_signal_396()') loop
    execute format('drop trigger zeus_agarvy_396 on %I.%I', kalla.nspname, kalla.relname);
  end loop;
end $$;
drop function if exists public.zeus_agarvy_signal_396();
drop policy if exists zeus_agarvy_las_396 on realtime.messages;
commit;
