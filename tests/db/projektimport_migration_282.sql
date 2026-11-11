-- Bevisa faktisk katalogparitet, idempotens och återställning i kastbar CI-databas.
\set ON_ERROR_STOP on
do $ci282$
begin
  if current_database() not like 'zeus_selftest%' then
    raise exception '282 migrationsprov kräver isolerad självtestdatabas';
  end if;
end $ci282$;
begin;
-- selftest.sh har redan installerat282. Återställningen ska ge exakt verifierad bas.
\ir ../../supabase/rollback/282_projektimport_isolerad_fixtur.sql
create temp table before_functions282 as
select p.oid,jsonb_build_array(p.prosrc,p.proowner,p.proacl,p.proconfig,p.prosecdef,
  p.prorettype,p.proargtypes::text,p.proallargtypes,p.proargmodes,p.proargnames,p.provolatile,p.proparallel) as value
from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public';
create temp table cap282 as select varde from zeus_installningar where nyckel='budget.manadstak_totalt_sek';
\ir ../../supabase/migrations/282_projektimport_isolerad_fixtur.sql
create temp table after_functions282 as
select p.oid,jsonb_build_array(p.prosrc,p.proowner,p.proacl,p.proconfig,p.prosecdef,
  p.prorettype,p.proargtypes::text,p.proallargtypes,p.proargmodes,p.proargnames,p.provolatile,p.proparallel) as value
from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public';
do $only_target282$
declare changed oid[]; b jsonb; a jsonb;
begin
  select array_agg(coalesce(f.oid,t.oid) order by coalesce(f.oid,t.oid)) into changed
    from before_functions282 f full join after_functions282 t using(oid)
    where f.value is distinct from t.value;
  if changed is distinct from array['public.zeus_fore265_selftest_projektimport_237()'::regprocedure::oid] then
    raise exception '282: andra funktioner än den privata delegaten ändrades';
  end if;
  select value into b from before_functions282 where oid='public.zeus_fore265_selftest_projektimport_237()'::regprocedure;
  select value into a from after_functions282 where oid='public.zeus_fore265_selftest_projektimport_237()'::regprocedure;
  if (a-0) is distinct from (b-0) then
    raise exception '282: delegatens ACL/owner/search_path/signatur ändrades';
  end if;
  if (select varde from zeus_installningar where nyckel='budget.manadstak_totalt_sek')
       is distinct from (select varde from cap282) then
    raise exception '282: installationen ändrade budgetinställningen';
  end if;
end $only_target282$;
\ir ../../supabase/migrations/282_projektimport_isolerad_fixtur.sql
do $idempotent282$
begin
  if exists(select 1 from after_functions282 f full join (
      select p.oid,jsonb_build_array(p.prosrc,p.proowner,p.proacl,p.proconfig,p.prosecdef,
        p.prorettype,p.proargtypes::text,p.proallargtypes,p.proargmodes,p.proargnames,p.provolatile,p.proparallel) as value
      from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'
    ) t using(oid) where f.value is distinct from t.value) then
    raise exception '282: återapplicering var inte idempotent';
  end if;
end $idempotent282$;
\ir ../../supabase/rollback/282_projektimport_isolerad_fixtur.sql
do $restored282$
begin
  if exists(select 1 from before_functions282 f full join (
      select p.oid,jsonb_build_array(p.prosrc,p.proowner,p.proacl,p.proconfig,p.prosecdef,
        p.prorettype,p.proargtypes::text,p.proallargtypes,p.proargmodes,p.proargnames,p.provolatile,p.proparallel) as value
      from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public'
    ) t using(oid) where f.value is distinct from t.value) then
    raise exception '282: originaldefinitioner/ACL återställdes inte exakt';
  end if;
  raise notice '282: endast delegatkroppen ändrad; wrapper/ACL/owner/search_path oförändrade; idempotens och exakt återställning OK';
end $restored282$;
-- Återger den installerade282-versionen och tar bort all provdata/katalogmutation.
rollback;
