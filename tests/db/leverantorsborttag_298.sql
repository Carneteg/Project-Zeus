-- 298 (#516): borttaget är idempotent, självtestet är grönt och rollbacken återställer exakt.
-- Körs i den isolerade CI-databasen; allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $guard298$ begin
  if current_database() !~ '^zeus_selftest(_|$)' then raise exception '298-prov kräver isolerad testdatabas'; end if;
end $guard298$;

create temp table fore298 (tabell text, antal bigint) on commit drop;
insert into fore298 select 'zeus_vaxel_log', count(*) from zeus_vaxel_log;

-- Redan applicerad i kedjan: självtestet ska vara grönt.
do $prov298$
declare n int; nfel int;
begin
  select count(*), count(*) filter (where ok is not true) into n, nfel from zeus_selftest_leverantorsborttag_298();
  if n <> 8 or nfel > 0 then
    raise exception '298: % av % rader ok efter installation: %', n - nfel, n,
      (select string_agg(test || ' — ' || coalesce(detalj, ''), ' | ') from zeus_selftest_leverantorsborttag_298() where ok is not true);
  end if;
end $prov298$;

-- Omkörning av samma migration ändrar inget (kopian bevarar första före-tillståndet).
\ir ../../supabase/migrations/298_leverantorsborttag_516.sql
do $prov298b$
declare n int; nfel int;
begin
  select count(*), count(*) filter (where ok is not true) into n, nfel from zeus_selftest_leverantorsborttag_298();
  if n <> 8 or nfel > 0 then raise exception '298: % av % rader ok efter omkörning: %', n - nfel, n, (select string_agg(test, ' | ') from zeus_selftest_leverantorsborttag_298() where ok is not true); end if;
end $prov298b$;

-- Rollbacken: allt kommer tillbaka, spärrarna med, och kopian plockas bort.
\ir ../../supabase/rollback/298_leverantorsborttag_516.sql
do $ater298$
begin
  if not exists (select 1 from zeus_providers where id = 'deepinfra')
     or not exists (select 1 from zeus_providers where id = 'nebius') then
    raise exception '298 rollback: leverantörerna kom inte tillbaka';
  end if;
  if to_regclass('zeus_leverantorsborttag_298') is not null then
    raise exception '298 rollback: kopiantabellen är kvar';
  end if;
  if to_regprocedure('zeus_selftest_leverantorsborttag_298()') is not null then
    raise exception '298 rollback: självtestfunktionen är kvar';
  end if;
  begin
    insert into zeus_providers (id, namn, api, region, nyckelformat) values ('composio', 'x', 'openai_chat', 'us', 'api_nyckel');
    raise exception '298 rollback: spärren tillåter främmande leverantör';
  exception when check_violation then null;
  end;
  if exists (select 1 from zeus_routing r
             where (select count(*) from zeus_routing x where x.klass = r.klass and x.ordning = r.ordning) > 1) then
    raise exception '298 rollback: ordningskonflikt i routingen';
  end if;
end $ater298$;

-- Historiken rörs aldrig: växelloggen är oförändrad genom borttag och återställning.
do $hist298$
begin
  if (select antal from fore298 where tabell = 'zeus_vaxel_log') is distinct from (select count(*) from zeus_vaxel_log) then
    raise exception '298: zeus_vaxel_log ändrades';
  end if;
end $hist298$;

-- Och borttaget ska kunna läggas igen efter en rollback (samma migration, tredje gången).
\ir ../../supabase/migrations/298_leverantorsborttag_516.sql
do $prov298c$
declare n int; nfel int;
begin
  select count(*), count(*) filter (where ok is not true) into n, nfel from zeus_selftest_leverantorsborttag_298();
  if n <> 8 or nfel > 0 then raise exception '298: % av % rader ok efter återapplicering: %', n - nfel, n, (select string_agg(test, ' | ') from zeus_selftest_leverantorsborttag_298() where ok is not true); end if;
end $prov298c$;
raise notice '298: idempotent, självtest 8/8 tre gånger, rollback återställer och historik orörd';
rollback;
