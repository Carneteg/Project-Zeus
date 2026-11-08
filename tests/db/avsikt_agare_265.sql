-- 265: ägarens riktiga väg. zeus_selftest_avsikt_265() körs med session_user 'authenticator', som PostgREST
-- (Kommandobryggan), så att svaret i beslutskön, zeus_avsikt_satt och Proceed provas som ägaren gör dem. I direkt SQL
-- (natten, selftest.sh) provar samma självtest att falska ägarclaims nekas. Mönstret är 237:s
-- tests/db/projektimport_agare_237.sql. Rollen authenticator skapas av selftest.sh. Körs som superuser; allt rullas tillbaka.
\set ON_ERROR_STOP 1
begin;
grant execute on function zeus_selftest_avsikt_265() to authenticator;
set local session authorization authenticator;
create temp table agare_265 on commit drop as select * from zeus_selftest_avsikt_265();
reset session authorization;
do $$
declare
  fel text;
begin
  select string_agg(test || ': ' || detalj, '; ') into fel from agare_265 where not ok or detalj <> 'ok';
  if fel is not null or (select count(*) from agare_265) <> 13 then
    raise exception 'ägarens väg 265: %', coalesce(fel, 'fel antal prov');
  end if;
  -- Räknat, inte skrivet: gröna prov av alla prov (selftest.sh läser raden).
  raise notice 'ägarens väg 265: %/%', (select count(*) from agare_265 where ok and detalj = 'ok'), (select count(*) from agare_265);
end $$;
rollback;
