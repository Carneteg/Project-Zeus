-- Återställning av 375 (roll-loggen). Körs med psql -1.
-- Ger exakt före-läget: de fyra triggrarna på zeus_byggorder (två), zeus_granskningar och zeus_rokprov tas bort, tabellen
-- zeus_rollhandelse tas bort (med sin policy, sitt index, sina spärrtriggrar och sin identitetssekvens), och 375:s åtta
-- funktioner tas bort:
--   zeus_rollhandelse_kort(text)                                         7c8f2ef624f38f05a575dd1d32f44af6 -> finns inte
--   zeus_rollhandelse_lagg(uuid,text,text,text,text,text,text,text)      a7408f5710ea4f18cb210b21741f4656 -> finns inte
--   zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)          86cf6bc66c518ba1a5fc8fa995437fdc -> finns inte
--   zeus_rollhandelse_guard()                                            05dff56e2c16c1366e4bf9d1b048f17a -> finns inte
--   zeus_rollhandelse_fran_byggorder()                                   a9c839598584067c71602724a37757db -> finns inte
--   zeus_rollhandelse_fran_granskning()                                  2425553910a8ada7cdffe3d1d7695c40 -> finns inte
--   zeus_rollhandelse_fran_rokprov()                                     332e543455f26c63b27c344ce328d7ea -> finns inte
--   zeus_selftest_rollhandelse_375()                                     5ebc0d3bf969b2846c4fc85808887308 -> finns inte
-- Raderna i roll-loggen försvinner med tabellen. Ingen annan tabell, vy eller funktion läser dem i 375; om något utanför
-- 375 har börjat bero på tabellen (en vy, en främmande trigger eller en främmande nyckel) stoppar kontrollen överst.
-- Byggordrar, granskningar och rökprov ändras inte: triggrarna skrev bara i roll-loggen.

-- ================================================================ kontroll överst
do $kalla375r$
declare
  r record;
  tab regclass;
begin
  for r in select * from (values
      ('public.zeus_rollhandelse_kort(text)', '7c8f2ef624f38f05a575dd1d32f44af6'),
      ('public.zeus_rollhandelse_lagg(uuid,text,text,text,text,text,text,text)', 'a7408f5710ea4f18cb210b21741f4656'),
      ('public.zeus_rollhandelse_skriv(uuid,text,text,text,text,text,text)', '86cf6bc66c518ba1a5fc8fa995437fdc'),
      ('public.zeus_rollhandelse_guard()', '05dff56e2c16c1366e4bf9d1b048f17a'),
      ('public.zeus_rollhandelse_fran_byggorder()', 'a9c839598584067c71602724a37757db'),
      ('public.zeus_rollhandelse_fran_granskning()', '2425553910a8ada7cdffe3d1d7695c40'),
      ('public.zeus_rollhandelse_fran_rokprov()', '332e543455f26c63b27c344ce328d7ea'),
      ('public.zeus_selftest_rollhandelse_375()', '5ebc0d3bf969b2846c4fc85808887308')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception 'zeus_spärr: återställning 375: okänd källa för % (md5 %). Ingenting ändrat.', r.fn,
        md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
  -- Bara 375:s egna triggrar använder funktionerna, och bara 375:s egna objekt beror på tabellen.
  for r in select t.tgname, t.tgrelid::regclass::text as tabell from pg_trigger t
            where not t.tgisinternal
              and (t.tgname like 'zeus_rollhandelse%' or t.tgfoid in (select p.oid from pg_proc p
                     where p.pronamespace = 'public'::regnamespace and p.proname like 'zeus_rollhandelse%'))
              and (t.tgrelid::regclass::text, t.tgname) not in (('zeus_rollhandelse', 'zeus_rollhandelse_guard'),
                ('zeus_rollhandelse', 'zeus_rollhandelse_guard_truncate'), ('zeus_byggorder', 'zeus_rollhandelse_byggorder_ny'),
                ('zeus_byggorder', 'zeus_rollhandelse_byggorder_status'), ('zeus_granskningar', 'zeus_rollhandelse_granskning'),
                ('zeus_rokprov', 'zeus_rollhandelse_rokprov')) loop
    raise exception 'zeus_spärr: återställning 375: en okänd trigger % på % beror på 375. Ingenting ändrat.', r.tgname, r.tabell;
  end loop;
  tab := to_regclass('public.zeus_rollhandelse');
  if tab is not null and exists (
       select 1 from pg_depend d
        where d.refclassid = 'pg_class'::regclass and d.refobjid = tab and d.deptype = 'n'
          and not (d.classid = 'pg_constraint'::regclass
                   and (select c.conrelid from pg_constraint c where c.oid = d.objid) = tab)
          and not (d.classid = 'pg_policy'::regclass
                   and (select p.polrelid from pg_policy p where p.oid = d.objid) = tab)
          and not (d.classid = 'pg_trigger'::regclass
                   and (select t.tgrelid from pg_trigger t where t.oid = d.objid) = tab)
          and not (d.classid = 'pg_class'::regclass and d.objid in (select i.indexrelid from pg_index i
                     where i.indrelid = tab))) then
    raise exception 'zeus_spärr: återställning 375: något utanför 375 beror på zeus_rollhandelse. Ingenting ändrat.';
  end if;
end $kalla375r$;

-- ================================================================ triggrarna på befintliga tabeller
drop trigger if exists zeus_rollhandelse_byggorder_ny on public.zeus_byggorder;
drop trigger if exists zeus_rollhandelse_byggorder_status on public.zeus_byggorder;
drop trigger if exists zeus_rollhandelse_granskning on public.zeus_granskningar;
drop trigger if exists zeus_rollhandelse_rokprov on public.zeus_rokprov;

-- ================================================================ tabellen (med policy, index och spärrtriggrar)
drop table if exists public.zeus_rollhandelse;

-- ================================================================ 375:s funktioner
drop function if exists public.zeus_selftest_rollhandelse_375();
drop function if exists public.zeus_rollhandelse_fran_rokprov();
drop function if exists public.zeus_rollhandelse_fran_granskning();
drop function if exists public.zeus_rollhandelse_fran_byggorder();
drop function if exists public.zeus_rollhandelse_skriv(uuid, text, text, text, text, text, text);
drop function if exists public.zeus_rollhandelse_lagg(uuid, text, text, text, text, text, text, text);
drop function if exists public.zeus_rollhandelse_kort(text);
drop function if exists public.zeus_rollhandelse_guard();

-- ================================================================ kontroll efteråt
do $efter375r$
begin
  if to_regclass('public.zeus_rollhandelse') is not null
     or exists (select 1 from pg_proc p where p.pronamespace = 'public'::regnamespace
                  and (p.proname like 'zeus_rollhandelse%' or p.proname = 'zeus_selftest_rollhandelse_375'))
     or exists (select 1 from pg_trigger t where not t.tgisinternal and t.tgname like 'zeus_rollhandelse%') then
    raise exception 'zeus_spärr: återställning 375: en del av 375 finns kvar';
  end if;
end $efter375r$;
