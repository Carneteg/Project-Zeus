-- 237: ägarens riktiga väg. zeus_selftest_projektimport_237() körs med session_user 'authenticator', som PostgREST
-- (Kommandobryggan), så att Proceed, Adjust, målprofilen och importen provas som ägaren gör dem. I direkt SQL
-- (natten, selftest.sh) provar samma självtest att falska ägarclaims nekas. Mönstret är 239:s
-- tests/db/edge_agare_239.sql. Rollen authenticator skapas av selftest.sh. Körs som superuser; allt rullas tillbaka.
\set ON_ERROR_STOP 1
begin;
grant execute on function zeus_selftest_projektimport_237() to authenticator;
set local session authorization authenticator;
create temp table agare_237 on commit drop as select * from zeus_selftest_projektimport_237();
reset session authorization;
do $$
declare
  fel text;
begin
  select string_agg(test || ': ' || detalj, '; ') into fel from agare_237 where not ok or detalj <> 'ok';
  if fel is not null or (select count(*) from agare_237) <> 22 then
    raise exception 'ägarens väg 237: %', coalesce(fel, 'fel antal prov');
  end if;
  -- Räknat, inte skrivet: gröna prov av alla prov (selftest.sh läser raden).
  raise notice 'ägarens väg 237: %/%', (select count(*) from agare_237 where ok and detalj = 'ok'), (select count(*) from agare_237);
end $$;
rollback;
