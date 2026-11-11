-- 293 (#516): borttaget är idempotent, självtestet är grönt och rollbacken återställer exakt.
-- Körs i den isolerade CI-databasen; allt rullas tillbaka.
\set ON_ERROR_STOP on
begin;
do $guard293$ begin
  if current_database() !~ '^zeus_selftest(_|$)' then raise exception '293-prov kräver isolerad testdatabas'; end if;
end $guard293$;

create temp table fore293 (tabell text, antal bigint) on commit drop;
insert into fore293 select 'zeus_vaxel_log', count(*) from zeus_vaxel_log;

-- Redan applicerad i kedjan: självtestet ska vara grönt.
do $prov293$
declare n int; nfel int;
begin
  select count(*), count(*) filter (where ok is not true) into n, nfel from zeus_selftest_leverantorsborttag_293();
  if n <> 8 or nfel > 0 then raise exception '293: % av % rader ok efter installation', n - nfel, n; end if;
end $prov293$;

-- Omkörning av samma migration ändrar inget (kopian bevarar första före-tillståndet).
\ir ../../supabase/migrations/293_leverantorsborttag_516.sql
do $prov293b$
declare n int; nfel int;
begin
  select count(*), count(*) filter (where ok is not true) into n, nfel from zeus_selftest_leverantorsborttag_293();
  if n <> 8 or nfel > 0 then raise exception '293: % av % rader ok efter omkörning', n - nfel, n; end if;
end $prov293b$;

-- Rollbacken: allt kommer tillbaka, spärrarna med, och kopian plockas bort.
\ir ../../supabase/rollback/293_leverantorsborttag_516.sql
do $ater293$
begin
  if not exists (select 1 from zeus_providers where id = 'deepinfra')
     or not exists (select 1 from zeus_providers where id = 'nebius') then
    raise exception '293 rollback: leverantörerna kom inte tillbaka';
  end if;
  if to_regclass('zeus_leverantorsborttag_293') is not null then
    raise exception '293 rollback: kopiantabellen är kvar';
  end if;
  if to_regprocedure('zeus_selftest_leverantorsborttag_293()') is not null then
    raise exception '293 rollback: självtestfunktionen är kvar';
  end if;
  begin
    insert into zeus_providers (id, namn, api, region, nyckelformat) values ('composio', 'x', 'openai_chat', 'us', 'api_nyckel');
    raise exception '293 rollback: spärren tillåter främmande leverantör';
  exception when check_violation then null;
  end;
  if exists (select 1 from zeus_routing r
             where (select count(*) from zeus_routing x where x.klass = r.klass and x.ordning = r.ordning) > 1) then
    raise exception '293 rollback: ordningskonflikt i routingen';
  end if;
end $ater293$;

-- Historiken rörs aldrig: växelloggen är oförändrad genom borttag och återställning.
do $hist293$
begin
  if (select antal from fore293 where tabell = 'zeus_vaxel_log') is distinct from (select count(*) from zeus_vaxel_log) then
    raise exception '293: zeus_vaxel_log ändrades';
  end if;
end $hist293$;

-- Och borttaget ska kunna läggas igen efter en rollback (samma migration, tredje gången).
\ir ../../supabase/migrations/293_leverantorsborttag_516.sql
do $prov293c$
declare n int; nfel int;
begin
  select count(*), count(*) filter (where ok is not true) into n, nfel from zeus_selftest_leverantorsborttag_293();
  if n <> 8 or nfel > 0 then raise exception '293: % av % rader ok efter återapplicering', n - nfel, n; end if;
end $prov293c$;
raise notice '293: idempotent, självtest 8/8 tre gånger, rollback återställer och historik orörd';
rollback;
