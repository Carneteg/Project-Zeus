-- Kör mot en kastbar PG16-bas efter 283, 357 och före 388:
-- psql -X -v ON_ERROR_STOP=1 -d zeus_selftest -f tests/db/rapportgrindar_388.sql
begin;

do $bas388$
begin
  if current_database() !~ '^zeus_selftest(_[a-zA-Z0-9_]+)?$' then
    raise exception '388-provet kräver en kastbar testdatabas';
  end if;
end $bas388$;

insert into public.zeus_tidslogg(datum, minuter, vad)
values (date_trunc('week', now() at time zone 'Europe/Stockholm')::date - 7, 420, 'Fixtur 388');

create function pg_temp.lage388()
returns jsonb language sql stable as $lage388$
  select jsonb_build_object(
    'vy', pg_get_viewdef(c.oid),
    'metadata', jsonb_build_array(c.oid, c.relowner, c.relacl, c.reloptions,
      obj_description(c.oid, 'pg_class'), (select jsonb_agg(jsonb_build_array(a.attname,
        format_type(a.atttypid, a.atttypmod)) order by a.attnum)
        from pg_attribute a where a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped)),
    'grindar', (select jsonb_agg(to_jsonb(g) order by g.fas, g.grind) from public.zeus_plan_grindar g),
    'tid', (select jsonb_agg(to_jsonb(t) order by t.vecka) from public.zeus_agartid_vecka t),
    'audit', (select bevis from public.zeus_audit where niva = 'zeus' and kontroll = 'planens_grindar'),
    'projektgrindar', pg_get_viewdef('public.zeus_fasgrind_status'::regclass),
    'trappans_lage', (select to_jsonb(b) - 'unlocks' from public.board_ladder_status() b),
    'trappans_rpc', pg_get_functiondef('public.board_ladder_status()'::regprocedure),
    'trappans_rpc_metadata', (select jsonb_build_array(p.oid, p.proowner, p.proacl, p.proconfig,
      p.prosecdef, p.provolatile) from pg_proc p where p.oid = 'public.board_ladder_status()'::regprocedure),
    'trappans_funktioner', jsonb_build_array(
      pg_get_functiondef('public.board_ladder_evaluate(date)'::regprocedure),
      pg_get_functiondef('public.board_step_threshold(integer)'::regprocedure)),
    'steg_fem', (select to_jsonb(i) from public.zeus_installningar i where nyckel = 'trappa.steg5_sek'),
    'steg_fem_logg', (select jsonb_agg(to_jsonb(l) order by l.id) from public.zeus_installning_logg l
      where tabell = 'zeus_installningar' and nyckel = '{"nyckel":"trappa.steg5_sek"}'),
    'kostnadstak', (select varde from public.zeus_installningar where nyckel = 'budget.manadstak_totalt_sek')
  ) from pg_class c where c.oid = 'public.zeus_plan_grindar'::regclass;
$lage388$;

create function pg_temp.trappsteg388()
returns jsonb language plpgsql as $trappsteg388$
declare
  tidigare_steg integer;
  fore_steg_fem jsonb;
  efter_steg_fem jsonb;
begin
  select step into strict tidigare_steg from public.board_ladder_state where id = 1;
  update public.board_ladder_state set step = 4 where id = 1;
  select to_jsonb(b) into strict fore_steg_fem from public.board_ladder_status() b;
  update public.board_ladder_state set step = 5 where id = 1;
  select to_jsonb(b) into strict efter_steg_fem from public.board_ladder_status() b;
  update public.board_ladder_state set step = tidigare_steg where id = 1;
  return jsonb_build_array(fore_steg_fem, efter_steg_fem);
end $trappsteg388$;

create temp table fore388 as select pg_temp.lage388() as lage, pg_temp.trappsteg388() as trappa;
do $fore388$
begin
  if (select count(*) from public.zeus_plan_grindar) <> 7
     or not exists (select 1 from public.zeus_plan_grindar where fas = 4 and grind like 'Målet: ≥ 75 000%')
     or not exists (select 1 from public.zeus_plan_grindar where fas is null and grind like '%300 min/vecka%') then
    raise exception '388: basen saknar de två äldre rapportgrindarna';
  end if;
  if not exists (select 1 from public.zeus_agartid_vecka
                  where vecka = date_trunc('week', now() at time zone 'Europe/Stockholm')::date - 7
                    and minuter >= 420) then
    raise exception '388: tidsloggens fixtur syns inte i veckovyn';
  end if;
end $fore388$;

\ir ../../supabase/migrations/388_projektstyrning_rapportgrindar.sql

create temp table efter388 as select pg_temp.lage388() as lage, pg_temp.trappsteg388() as trappa;
do $efter388$
declare
  fore jsonb := (select lage from fore388);
  efter jsonb := (select lage from efter388);
  trappa_fore jsonb := (select trappa from fore388);
  trappa_efter jsonb := (select trappa from efter388);
  vantade_grindar jsonb;
begin
  select jsonb_agg(rad order by (rad->>'fas')::integer, rad->>'grind') into vantade_grindar
    from jsonb_array_elements(fore->'grindar') rad
   where rad->>'fas' is not null and rad->>'grind' not like 'Målet: ≥ 75 000%';
  if efter->'grindar' is distinct from vantade_grindar or jsonb_array_length(efter->'grindar') <> 5 then
    raise exception '388: de fem återstående grindarna måste ge samma värden';
  end if;
  if ((efter->>'audit') like '% av 5 uppfyllda%') is not true
     or (efter->>'audit') ~ '75 000|300 min/vecka' then
    raise exception '388: audit ska redovisa fem grindar';
  end if;
  if (fore - array['vy', 'grindar', 'audit', 'trappans_rpc'])
     is distinct from (efter - array['vy', 'grindar', 'audit', 'trappans_rpc']) then
    raise exception '388: kolumner, ACL, tidslogg, kostnadstak, projektgrindar eller trappa har ändrats';
  end if;
  if (trappa_fore #- '{0,unlocks}' #- '{1,unlocks}') is distinct from (trappa_efter #- '{0,unlocks}' #- '{1,unlocks}')
     or trappa_efter #>> '{0,unlocks}' is distinct from
        'Intäktstrappans steg 5: styrelsen föreslår själv ett kvartalsmål, ägaren godkänner'
     or trappa_efter #>> '{1,unlocks}' is distinct from
        'Intäktstrappans steg 5 är nått. Styrelsen föreslår kvartalsmål, ägaren godkänner.' then
    raise exception '388: endast trappans två benämningar om kvartalsförslag ska ändras';
  end if;
  if (select count(*) = 2 and bool_and(ok is true) from public.zeus_selftest_rapportgrindar_388()) is not true then
    raise exception '388: självtestet ska ge 2/2';
  end if;
end $efter388$;

\ir ../../supabase/rollback/388_projektstyrning_rapportgrindar.sql
\ir ../../supabase/rollback/388_projektstyrning_rapportgrindar.sql

do $ater388$
begin
  if pg_temp.lage388() is distinct from (select lage from fore388)
     or pg_temp.trappsteg388() is distinct from (select trappa from fore388)
     or to_regprocedure('public.zeus_selftest_rapportgrindar_388()') is not null then
    raise exception '388: återställningen måste vara en exakt invers';
  end if;
end $ater388$;

\ir ../../supabase/migrations/388_projektstyrning_rapportgrindar.sql

do $igen388$
begin
  if pg_temp.lage388() is distinct from (select lage from efter388)
     or pg_temp.trappsteg388() is distinct from (select trappa from efter388) then
    raise exception '388: ny installation måste ge samma resultat';
  end if;
end $igen388$;

rollback;
\echo 388 OK: fem bevarade rapportgrindar, audit, ACL, tidslogg, trappa, återställning och ny installation.
