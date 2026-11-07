-- 240: ägarens riktiga väg. zeus_selftest_importbygge_240() körs med session_user 'authenticator', som PostgREST
-- (Kommandobryggan), så att Proceed, planens godkännande och svaren på mergefrågan provas som ägaren gör dem. I direkt
-- SQL (natten, selftest.sh) provar samma självtest att planen nekas före Proceed och att falska ägarclaims nekas.
-- Mönstret är 237:s tests/db/projektimport_agare_237.sql. Körs som superuser; allt rullas tillbaka.
\set ON_ERROR_STOP 1
begin;
grant execute on function zeus_selftest_importbygge_240() to authenticator;
set local session authorization authenticator;
create temp table agare_240 on commit drop as select * from zeus_selftest_importbygge_240();
reset session authorization;
do $$
declare
  fel text;
begin
  select string_agg(test || ': ' || detalj, '; ') into fel from agare_240 where not ok or detalj <> 'ok';
  if fel is not null or (select count(*) from agare_240) <> 13 then
    raise exception 'ägarens väg 240: %', coalesce(fel, 'fel antal prov');
  end if;
  -- Räknat, inte skrivet: gröna prov av alla prov (selftest.sh läser raden).
  raise notice 'ägarens väg 240: %/%', (select count(*) from agare_240 where ok and detalj = 'ok'), (select count(*) from agare_240);
end $$;
rollback;
