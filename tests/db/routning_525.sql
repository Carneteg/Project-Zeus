-- Prov för 525, på en bas där 525 redan är installerad. Återställningen ger läget före, migrationen körs igen och varje rad
-- jämförs. Rullas tillbaka. Fel ger RAISE.
begin;
-- 303:s och 326:s självtester kräver ordning utan hål. Finns de på basen ska 525 inte lägga till ett fel i dem.
create function pg_temp.hal525() returns bigint language sql as $f$
  select count(*) from (select ordning, row_number() over (partition by klass order by ordning) n from zeus_routing) x where ordning <> n $f$;
create function pg_temp.roda525() returns text[] language plpgsql as $f$
declare t text; r text[]; ut text[] := '{}';
begin
  foreach t in array array['zeus_selftest_leverantorsborttag_303', 'zeus_selftest_fable_koda_stor_326', 'zeus_selftest_l_stadning_333'] loop
    if to_regprocedure('public.' || t || '()') is not null then
      execute format('select coalesce(array_agg(%L || test), ''{}'') from %I() where ok is not true', t || ': ', t) into r;
      ut := ut || r;
    end if;
  end loop;
  return ut;
end $f$;
\ir ../../supabase/rollback/525_routning_utan_agentrader.sql
create temp table fore525 as select * from zeus_routing;
create temp table roda525 as select pg_temp.roda525() r, pg_temp.hal525() hal;
do $p$ begin
  if (select string_agg(model, ',' order by ordning) from zeus_routing where klass = 'koda-stor' and ordning <= 3)
     is distinct from 'claude-code,codex,jules' then raise exception '525: återställningen lade inte tillbaka raderna'; end if;
end $p$;
\ir ../../supabase/migrations/525_routning_utan_agentrader.sql
do $p$
declare v text[];
begin
  if exists (select 1 from zeus_selftest_routning_agentrader_525() where ok is not true) then raise exception '525: självtestet föll'; end if;
  if exists ((select id, klass, case when klass = 'koda-stor' then ordning - 3 else ordning end, provider, model, verktyg, updated_at from fore525
               where not (klass = 'koda-stor' and ordning <= 3) except select id, klass, ordning, provider, model, verktyg, updated_at from zeus_routing)
             union all (select id, klass, ordning, provider, model, verktyg, updated_at from zeus_routing
               except select id, klass, case when klass = 'koda-stor' then ordning - 3 else ordning end, provider, model, verktyg, updated_at from fore525)) then
    raise exception '525: en annan rad ändrades';
  end if;
  if pg_temp.hal525() > (select hal from roda525) then raise exception '525: hål i ordningen'; end if;
  select array(select unnest(pg_temp.roda525()) except select unnest(r) from roda525) into v;
  if cardinality(v) > 0 then raise exception '525: nya röda självtester: %', v; end if;
end $p$;
-- Återställningen fungerar även när ordningen har ändrats, och en andra återställning stoppar.
update zeus_routing set ordning = 99 where klass = 'koda-stor' and ordning = 1;
update zeus_routing set ordning = 1 where klass = 'koda-stor' and ordning = 2;
update zeus_routing set ordning = 2 where klass = 'koda-stor' and ordning = 99;
\ir ../../supabase/rollback/525_routning_utan_agentrader.sql
do $p$ begin
  if (select count(*) from zeus_routing) <> (select count(*) from fore525) or pg_temp.hal525() > (select hal from roda525) then
    raise exception '525: återställningen efter en ändrad ordning blev fel'; end if;
end $p$;
select '525: ok';
rollback;
