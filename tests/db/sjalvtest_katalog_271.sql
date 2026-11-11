-- Bara isolerad CI-kopia. Ingen produktionskörning och inga nya API-funktioner.
\set ON_ERROR_STOP on
begin;
do $$ begin
 if current_database() !~ '^zeus_selftest(_|$)' then raise exception '271 katalogprov kräver isolerad testdatabas';end if;
end $$;
create temp table before271 as select p.oid::regprocedure::text sig,p.proname,
 pg_get_functiondef(p.oid) definition,
 jsonb_build_array(pg_get_userbyid(p.proowner),p.proacl::text,p.proconfig,p.prosecdef,p.provolatile) meta
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public';
\ir ../../supabase/migrations/271_sjalvtester_isolerade_fixturer.sql
create temp table after271 as select p.oid::regprocedure::text sig,p.proname,
 pg_get_functiondef(p.oid) definition,
 jsonb_build_array(pg_get_userbyid(p.proowner),p.proacl::text,p.proconfig,p.prosecdef,p.provolatile) meta
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public';
do $$ declare changed text[];begin
 if exists(select 1 from before271 b full join after271 a using(sig)
   where b.sig is null or a.sig is null or b.meta is distinct from a.meta) then
  raise exception '271 ändrade katalogmedlemskap/ägare/ACL/config';end if;
 select array_agg(b.proname order by b.proname) into changed from before271 b join after271 a using(sig)
  where b.definition is distinct from a.definition;
 if changed is distinct from array['zeus_selftest_incidenter_261',
 'zeus_selftest_installningar','zeus_selftest_larande','zeus_selftest_larande_kontroll',
 'zeus_selftest_nyckel_till_arbetsyta_248','zeus_selftest_nyckelkontroll','zeus_selftest_nyckelsidan','zeus_selftest_nycklar']::text[] then
  raise exception '271 oväntat ändrade funktioner: %',changed;end if;
 raise notice '271 katalog: exakt åtta fixturekroppar, alla runtimefunktioner och226/227/229 orörda';
end $$;
\ir ../../supabase/migrations/271_sjalvtester_isolerade_fixturer.sql
do $$ begin
 if exists(select 1 from after271 a full join (select p.oid::regprocedure::text sig,pg_get_functiondef(p.oid) definition,
 jsonb_build_array(pg_get_userbyid(p.proowner),p.proacl::text,p.proconfig,p.prosecdef,p.provolatile) meta
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public') p using(sig)
 where a.sig is null or p.sig is null or a.definition is distinct from p.definition or a.meta is distinct from p.meta) then
 raise exception '271 omkörning ändrade kandidatens katalog';end if;
end $$;
do $$ declare r record;begin
 for r in select b.definition from before271 b join after271 a using(sig) where b.definition is distinct from a.definition loop
  execute r.definition;
 end loop;
 if exists(select 1 from before271 b full join (select p.oid::regprocedure::text sig,pg_get_functiondef(p.oid) definition,
 jsonb_build_array(pg_get_userbyid(p.proowner),p.proacl::text,p.proconfig,p.prosecdef,p.provolatile) meta
 from pg_proc p join pg_namespace n on n.oid=p.pronamespace where n.nspname='public') p using(sig)
 where b.sig is null or p.sig is null or b.definition is distinct from p.definition or b.meta is distinct from p.meta) then
 raise exception '271 exakt återställning misslyckades';end if;
 raise notice '271 idempotens och explicit återställning: hela före-katalogen exakt';
end $$;
rollback;
