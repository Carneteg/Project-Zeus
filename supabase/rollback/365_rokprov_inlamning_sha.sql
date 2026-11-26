-- Återställning av 365 (rökprovets inlämning binder PR och SHA). Körs med psql -1.
-- Ger exakt före-läget: överlagringen zeus_byggorder_inlamnad(uuid, numeric, integer, text), granskningshindret
-- zeus_byggorder_granskningshinder(uuid, text, text) och självtestet zeus_selftest_rokprov_inlamning_365() tas bort.
-- 249:s zeus_byggorder_inlamnad(uuid, numeric) rörs inte (md5 c50088dfa5c6fd089043f77869633fc0 före och efter).
--   zeus_byggorder_inlamnad(uuid,numeric,integer,text)   f37084478774a6481c58af242cbe2476 -> finns inte
--   zeus_byggorder_granskningshinder(uuid,text,text)     2561f3286244aff7bc1347442402f745 -> finns inte
--   zeus_selftest_rokprov_inlamning_365()                3aefc038355724a2e0ea471130e1b4f1 -> finns inte
-- Rader som 365 har skrivit (ordrarnas PR och SHA, stoppade ordrar, ärenden med kalla granskningshinder, nätter med
-- avslut hinder och händelser) står kvar: de är driftens historik och läses av befintlig kod som förut. Molnet efter
-- PR #1104 anropar de två RPC:erna; efter en återställning nekar PostgREST de anropen (ingen funktion med de
-- parametrarna), och 249:s inlämning gäller som före 365.

-- ================================================================ kontroll överst
do $kalla365r$
declare
  r record;
begin
  if md5(pg_get_functiondef(to_regprocedure('public.zeus_byggorder_inlamnad(uuid,numeric)'))) is distinct from 'c50088dfa5c6fd089043f77869633fc0' then
    raise exception '365 återställning: 249:s zeus_byggorder_inlamnad(uuid,numeric) har en okänd källa. Ingenting ändrat.';
  end if;
  for r in select * from (values
      ('public.zeus_byggorder_inlamnad(uuid,numeric,integer,text)', 'f37084478774a6481c58af242cbe2476'),
      ('public.zeus_byggorder_granskningshinder(uuid,text,text)', '2561f3286244aff7bc1347442402f745'),
      ('public.zeus_selftest_rokprov_inlamning_365()', '3aefc038355724a2e0ea471130e1b4f1')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '365 återställning: % har en okänd källa (md5 %). Ingenting ändrat.', r.fn,
        md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $kalla365r$;

drop function if exists public.zeus_selftest_rokprov_inlamning_365();
drop function if exists public.zeus_byggorder_granskningshinder(uuid, text, text);
drop function if exists public.zeus_byggorder_inlamnad(uuid, numeric, integer, text);

-- ================================================================ kontroll efteråt
do $efter365r$
begin
  if to_regprocedure('public.zeus_byggorder_inlamnad(uuid,numeric,integer,text)') is not null
     or to_regprocedure('public.zeus_byggorder_granskningshinder(uuid,text,text)') is not null
     or to_regprocedure('public.zeus_selftest_rokprov_inlamning_365()') is not null then
    raise exception '365 återställning: en av 365:s funktioner finns kvar';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_byggorder_inlamnad(uuid,numeric)')
                   and md5(pg_get_functiondef(p.oid)) = 'c50088dfa5c6fd089043f77869633fc0'
                   and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.prosecdef
                   and p.proconfig = array['search_path=public']) then
    raise exception '365 återställning: 249:s zeus_byggorder_inlamnad(uuid,numeric) är inte som före 365';
  end if;
end $efter365r$;
