-- Kör via tests/db/agarkort_395.sh (variablerna m320, mig och ater) mot kedjans kastbara PG16-bas, i en transaktion.
begin;

do $bas395$
begin
  if current_database() !~ '^zeus_selftest(_[a-zA-Z0-9_]+)?$' then
    raise exception '395-provet kräver en kastbar testdatabas';
  end if;
end $bas395$;

-- Driftens läge: 320 ovanpå kedjans 316 (kedjan prövar 320 bara i kastbara kopior).
\i :m320

create function pg_temp.lage395()
returns jsonb language sql stable as $lage395$
  select jsonb_build_object(
    'funktioner', (select jsonb_agg(jsonb_build_array(p.oid::regprocedure::text, md5(p.prosrc), p.proacl::text,
                     p.proconfig, p.prosecdef, p.proowner::regrole::text) order by p.oid::regprocedure::text)
                   from pg_proc p where p.oid in ('zeus_cockpit_rapportera_272(jsonb)'::regprocedure,
                     'zeus_merge_vakt()'::regprocedure, 'zeus_selftest_mergevakt_cockpit_ja_316()'::regprocedure,
                     'zeus_selftest_cockpit_fraga_320()'::regprocedure)),
    'sjalvtest395', to_regprocedure('zeus_selftest_agarkort_grans_395()') is not null,
    'sjalvandring', (select count(*) from zeus_sjalvandring),
    'arenden', (select count(*) from zeus_arende),
    'fragor', (select count(*) from zeus_agarbeslut),
    'rapporter', (select count(*) from zeus_merge_rapport));
$lage395$;

create function pg_temp.sjalvtest395(namn text, antal int)
returns text language plpgsql as $st395$
declare n int; ok int; rod text;
begin
  if to_regprocedure(namn || '()') is null then return null; end if;
  execute format('select count(*), count(*) filter (where ok), string_agg(case when not ok then test || '' = '' || detalj end, '' | '') from %I()', namn)
    into n, ok, rod;
  if n <> antal or ok <> antal then
    raise exception '%: %/% gröna (%): %', namn, ok, n, antal, rod;
  end if;
  return namn || ' ' || ok || '/' || n;
end $st395$;

create temp table fore395 as select pg_temp.lage395() as lage;
do $fore395$
begin
  if (select lage #>> '{funktioner,0,1}' from fore395) is null or (select (lage ->> 'sjalvtest395')::boolean from fore395) then
    raise exception '395-provet: före-läget är inte driftens (395 redan installerad?)';
  end if;
end $fore395$;
select pg_temp.sjalvtest395('zeus_selftest_mergevakt_cockpit_ja_316', 25);
select pg_temp.sjalvtest395('zeus_selftest_cockpit_fraga_320', 9);

\i :mig
\i :mig
select pg_temp.sjalvtest395('zeus_selftest_agarkort_grans_395', 7);
select pg_temp.sjalvtest395('zeus_selftest_mergevakt_cockpit_ja_316', 25);
select pg_temp.sjalvtest395('zeus_selftest_cockpit_fraga_320', 9);
select pg_temp.sjalvtest395('zeus_selftest_cockpit_atgarder_272', (select count(*)::int from zeus_selftest_cockpit_atgarder_272()));
select pg_temp.sjalvtest395('zeus_selftest_merge_auto_246', (select count(*)::int from zeus_selftest_merge_auto_246()));
select pg_temp.sjalvtest395('zeus_selftest_frys_agarbeslut_317', (select count(*)::int from zeus_selftest_frys_agarbeslut_317()));
do $efter395$
declare f jsonb := (select lage from fore395); e jsonb := pg_temp.lage395();
begin
  if not (e ->> 'sjalvtest395')::boolean
     or e - 'funktioner' - 'sjalvtest395' is distinct from f - 'funktioner' - 'sjalvtest395' then
    raise exception '395-provet: installationen eller självtesterna lämnade spår: % -> %', f, e;
  end if;
  -- Rättigheter, ägare och inställningar som före; bara källtexten ändras.
  if (select jsonb_agg(x - 1) from jsonb_array_elements(e -> 'funktioner') x)
     is distinct from (select jsonb_agg(x - 1) from jsonb_array_elements(f -> 'funktioner') x) then
    raise exception '395-provet: rättigheter eller ägare ändrades: % -> %', f -> 'funktioner', e -> 'funktioner';
  end if;
end $efter395$;

\i :ater
do $ater395$
begin
  if pg_temp.lage395() is distinct from (select lage from fore395) then
    raise exception '395-provet: återställningen gav inte före-läget: % -> %', (select lage from fore395), pg_temp.lage395();
  end if;
end $ater395$;
select pg_temp.sjalvtest395('zeus_selftest_mergevakt_cockpit_ja_316', 25);
select pg_temp.sjalvtest395('zeus_selftest_cockpit_fraga_320', 9);

rollback;
