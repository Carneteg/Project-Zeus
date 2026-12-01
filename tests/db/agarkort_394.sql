-- Kör via tests/db/agarkort_394.sh (variablerna m320, mig och ater) mot kedjans kastbara PG16-bas, i en transaktion.
begin;

do $bas394$
begin
  if current_database() !~ '^zeus_selftest(_[a-zA-Z0-9_]+)?$' then
    raise exception '394-provet kräver en kastbar testdatabas';
  end if;
end $bas394$;

-- Driftens läge: 320 ovanpå kedjans 316 (kedjan prövar 320 bara i kastbara kopior).
\i :m320

create function pg_temp.lage394()
returns jsonb language sql stable as $lage394$
  select jsonb_build_object(
    'funktioner', (select jsonb_agg(jsonb_build_array(p.oid::regprocedure::text, md5(p.prosrc), p.proacl::text,
                     p.proconfig, p.prosecdef, p.proowner::regrole::text) order by p.oid::regprocedure::text)
                   from pg_proc p where p.oid in ('zeus_cockpit_rapportera_272(jsonb)'::regprocedure,
                     'zeus_merge_vakt()'::regprocedure, 'zeus_selftest_mergevakt_cockpit_ja_316()'::regprocedure,
                     'zeus_selftest_cockpit_fraga_320()'::regprocedure)),
    'sjalvtest394', to_regprocedure('zeus_selftest_agarkort_grans_394()') is not null,
    'sjalvandring', (select count(*) from zeus_sjalvandring),
    'arenden', (select count(*) from zeus_arende),
    'fragor', (select count(*) from zeus_agarbeslut),
    'rapporter', (select count(*) from zeus_merge_rapport));
$lage394$;

create function pg_temp.sjalvtest394(namn text, antal int)
returns text language plpgsql as $st394$
declare n int; ok int; rod text;
begin
  if to_regprocedure(namn || '()') is null then return null; end if;
  execute format('select count(*), count(*) filter (where ok), string_agg(case when not ok then test || '' = '' || detalj end, '' | '') from %I()', namn)
    into n, ok, rod;
  if n <> antal or ok <> antal then
    raise exception '%: %/% gröna (%): %', namn, ok, n, antal, rod;
  end if;
  return namn || ' ' || ok || '/' || n;
end $st394$;

create temp table fore394 as select pg_temp.lage394() as lage;
do $fore394$
begin
  if (select lage #>> '{funktioner,0,1}' from fore394) is null or (select (lage ->> 'sjalvtest394')::boolean from fore394) then
    raise exception '394-provet: före-läget är inte driftens (394 redan installerad?)';
  end if;
end $fore394$;
select pg_temp.sjalvtest394('zeus_selftest_mergevakt_cockpit_ja_316', 25);
select pg_temp.sjalvtest394('zeus_selftest_cockpit_fraga_320', 9);

\i :mig
\i :mig
select pg_temp.sjalvtest394('zeus_selftest_agarkort_grans_394', 7);
select pg_temp.sjalvtest394('zeus_selftest_mergevakt_cockpit_ja_316', 25);
select pg_temp.sjalvtest394('zeus_selftest_cockpit_fraga_320', 9);
select pg_temp.sjalvtest394('zeus_selftest_cockpit_atgarder_272', (select count(*)::int from zeus_selftest_cockpit_atgarder_272()));
select pg_temp.sjalvtest394('zeus_selftest_merge_auto_246', (select count(*)::int from zeus_selftest_merge_auto_246()));
select pg_temp.sjalvtest394('zeus_selftest_frys_agarbeslut_317', (select count(*)::int from zeus_selftest_frys_agarbeslut_317()));
do $efter394$
declare f jsonb := (select lage from fore394); e jsonb := pg_temp.lage394();
begin
  if not (e ->> 'sjalvtest394')::boolean
     or e - 'funktioner' - 'sjalvtest394' is distinct from f - 'funktioner' - 'sjalvtest394' then
    raise exception '394-provet: installationen eller självtesterna lämnade spår: % -> %', f, e;
  end if;
  -- Rättigheter, ägare och inställningar som före; bara källtexten ändras.
  if (select jsonb_agg(x - 1) from jsonb_array_elements(e -> 'funktioner') x)
     is distinct from (select jsonb_agg(x - 1) from jsonb_array_elements(f -> 'funktioner') x) then
    raise exception '394-provet: rättigheter eller ägare ändrades: % -> %', f -> 'funktioner', e -> 'funktioner';
  end if;
end $efter394$;

\i :ater
do $ater394$
begin
  if pg_temp.lage394() is distinct from (select lage from fore394) then
    raise exception '394-provet: återställningen gav inte före-läget: % -> %', (select lage from fore394), pg_temp.lage394();
  end if;
end $ater394$;
select pg_temp.sjalvtest394('zeus_selftest_mergevakt_cockpit_ja_316', 25);
select pg_temp.sjalvtest394('zeus_selftest_cockpit_fraga_320', 9);

rollback;
