-- 295 (#516): borttaget är idempotent, självtestet är grönt och rollbacken återställer exakt.
-- Körs i den isolerade CI-databasen; allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $guard295$ begin
  if current_database() !~ '^zeus_selftest(_|$)' then raise exception '295-prov kräver isolerad testdatabas'; end if;
end $guard295$;

create temp table fore295 (tabell text, antal bigint) on commit drop;
insert into fore295 select 'zeus_vaxel_log', count(*) from zeus_vaxel_log;

-- Redan applicerad i kedjan: självtestet ska vara grönt.
do $prov295$
declare n int; nfel int;
begin
  select count(*), count(*) filter (where ok is not true) into n, nfel from zeus_selftest_leverantorsborttag_295();
  if n <> 8 or nfel > 0 then raise exception '295: % av % rader ok efter installation', n - nfel, n; end if;
end $prov295$;

-- Omkörning av samma migration ändrar inget (kopian bevarar första före-tillståndet).
\ir ../../supabase/migrations/295_leverantorsborttag_516.sql
do $prov295b$
declare n int; nfel int;
begin
  select count(*), count(*) filter (where ok is not true) into n, nfel from zeus_selftest_leverantorsborttag_295();
  if n <> 8 or nfel > 0 then raise exception '295: % av % rader ok efter omkörning', n - nfel, n; end if;
end $prov295b$;

-- Rollbacken: allt kommer tillbaka, spärrarna med, och kopian plockas bort.
\ir ../../supabase/rollback/295_leverantorsborttag_516.sql
do $ater295$
begin
  if not exists (select 1 from zeus_providers where id = 'deepinfra')
     or not exists (select 1 from zeus_providers where id = 'nebius') then
    raise exception '295 rollback: leverantörerna kom inte tillbaka';
  end if;
  if to_regclass('zeus_leverantorsborttag_295') is not null then
    raise exception '295 rollback: kopiantabellen är kvar';
  end if;
  if to_regprocedure('zeus_selftest_leverantorsborttag_295()') is not null then
    raise exception '295 rollback: självtestfunktionen är kvar';
  end if;
  begin
    insert into zeus_providers (id, namn, api, region, nyckelformat) values ('composio', 'x', 'openai_chat', 'us', 'api_nyckel');
    raise exception '295 rollback: spärren tillåter främmande leverantör';
  exception when check_violation then null;
  end;
  if exists (select 1 from zeus_routing r
             where (select count(*) from zeus_routing x where x.klass = r.klass and x.ordning = r.ordning) > 1) then
    raise exception '295 rollback: ordningskonflikt i routingen';
  end if;
end $ater295$;

-- Historiken rörs aldrig: växelloggen är oförändrad genom borttag och återställning.
do $hist295$
begin
  if (select antal from fore295 where tabell = 'zeus_vaxel_log') is distinct from (select count(*) from zeus_vaxel_log) then
    raise exception '295: zeus_vaxel_log ändrades';
  end if;
end $hist295$;

-- Och borttaget ska kunna läggas igen efter en rollback (samma migration, tredje gången).
\ir ../../supabase/migrations/295_leverantorsborttag_516.sql
do $prov295c$
declare n int; nfel int;
begin
  select count(*), count(*) filter (where ok is not true) into n, nfel from zeus_selftest_leverantorsborttag_295();
  if n <> 8 or nfel > 0 then raise exception '295: % av % rader ok efter återapplicering', n - nfel, n; end if;
end $prov295c$;
raise notice '295: idempotent, självtest 8/8 tre gånger, rollback återställer och historik orörd';
rollback;
