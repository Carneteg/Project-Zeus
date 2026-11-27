-- Återställning av 365 (rökprovets inlämning binder PR och SHA). Körs med psql -1.
-- Ordningen mot molnet: molnet efter PR #1104 skickar p_pr och p_head i varje projektbygge (inte bara i rökprovet). Finns
-- #1104 i drift ska #1104 därför återställas FÖRST och 365 sedan; annars hittar PostgREST ingen funktion med de
-- parametrarna, molnet ger runtime_fel och varje projektbygge stoppas vid inlämningen. Av samma skäl ska 365 vara i
-- drift innan #1104 mergas.
-- Ger exakt före-läget: överlagringen zeus_byggorder_inlamnad(uuid, numeric, integer, text), granskningshindret
-- zeus_byggorder_granskningshinder(uuid, text, text), hjälparen zeus_granskningshinder_365(uuid), de två triggrarna
-- (zeus_forsok_granskningshinder_365 på zeus_forsok, zeus_z_felko_granskningshinder_365 på agent_tasks) med sina
-- funktioner och självtestet zeus_selftest_rokprov_inlamning_365() tas bort.
-- 249:s zeus_byggorder_inlamnad(uuid, numeric) rörs inte (md5 c50088dfa5c6fd089043f77869633fc0 före och efter).
--   zeus_byggorder_inlamnad(uuid,numeric,integer,text)   f37084478774a6481c58af242cbe2476 -> finns inte
--   zeus_byggorder_granskningshinder(uuid,text,text)     4c9fdd52df49b1c17513b9eed79828bb -> finns inte
--   zeus_granskningshinder_365(uuid)                     248515bf83e1513d371171a6ef8de58e -> finns inte
--   zeus_forsok_granskningshinder_365()                  9a10e16b6a5a4919d34025c7a8687992 -> finns inte
--   zeus_felko_granskningshinder_365()                   28f249ebee21f2b6ecfeafd40c759760 -> finns inte
--   zeus_selftest_rokprov_inlamning_365()                a4ff07ceb06ca5fd27be578d02bf9201 -> finns inte
-- Rader som 365 har skrivit (ordrarnas PR och SHA, stoppade ordrar, ärenden med kalla granskningshinder och 339:s
-- ärenden med kalla stoppad_del, försök med signaturen system_ci och den ursprungliga i felsignatur_fore, avfärdade
-- uppdrag, nätter med avslut hinder och händelser, också granskningshinder_365_fel) står kvar: de är driftens historik
-- och läses av befintlig kod som förut. 339:s ärende gör att stoppvakten låter en redan stoppad del vara också efter
-- återställningen. Sandlådans ärende hos codex (signatur granskningshinder365:rokprov:<projekt>:del<nr>) står kvar som
-- ett vanligt ärende. 339-frågor som hindret har gjort inaktuella och 339-ärenden som har fått typen tekniskt_fel (den
-- tidigare typen står i underlaget som typ_fore_365, och ärendets text är omskriven) ändras inte tillbaka: delarna är fortfarande stoppade av hindret.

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
      ('public.zeus_byggorder_granskningshinder(uuid,text,text)', '4c9fdd52df49b1c17513b9eed79828bb'),
      ('public.zeus_granskningshinder_365(uuid)', '248515bf83e1513d371171a6ef8de58e'),
      ('public.zeus_forsok_granskningshinder_365()', '9a10e16b6a5a4919d34025c7a8687992'),
      ('public.zeus_felko_granskningshinder_365()', '28f249ebee21f2b6ecfeafd40c759760'),
      ('public.zeus_selftest_rokprov_inlamning_365()', 'a4ff07ceb06ca5fd27be578d02bf9201')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) is distinct from r.efter then
      raise exception '365 återställning: % har en okänd källa (md5 %). Ingenting ändrat.', r.fn,
        md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
end $kalla365r$;

drop trigger if exists zeus_z_felko_granskningshinder_365 on public.agent_tasks;
drop trigger if exists zeus_forsok_granskningshinder_365 on public.zeus_forsok;
drop function if exists public.zeus_selftest_rokprov_inlamning_365();
drop function if exists public.zeus_felko_granskningshinder_365();
drop function if exists public.zeus_forsok_granskningshinder_365();
drop function if exists public.zeus_byggorder_granskningshinder(uuid, text, text);
drop function if exists public.zeus_granskningshinder_365(uuid);
drop function if exists public.zeus_byggorder_inlamnad(uuid, numeric, integer, text);

-- ================================================================ kontroll efteråt
do $efter365r$
begin
  if to_regprocedure('public.zeus_byggorder_inlamnad(uuid,numeric,integer,text)') is not null
     or to_regprocedure('public.zeus_byggorder_granskningshinder(uuid,text,text)') is not null
     or to_regprocedure('public.zeus_selftest_rokprov_inlamning_365()') is not null
     or to_regprocedure('public.zeus_granskningshinder_365(uuid)') is not null
     or to_regprocedure('public.zeus_forsok_granskningshinder_365()') is not null
     or to_regprocedure('public.zeus_felko_granskningshinder_365()') is not null
     or exists (select 1 from pg_trigger t where not t.tgisinternal
                  and t.tgname in ('zeus_forsok_granskningshinder_365', 'zeus_z_felko_granskningshinder_365')) then
    raise exception '365 återställning: en av 365:s funktioner eller triggrar finns kvar';
  end if;
  if not exists (select 1 from pg_proc p where p.oid = to_regprocedure('public.zeus_byggorder_inlamnad(uuid,numeric)')
                   and md5(pg_get_functiondef(p.oid)) = 'c50088dfa5c6fd089043f77869633fc0'
                   and p.proacl::text = '{postgres=X/postgres,service_role=X/postgres}'
                   and pg_get_userbyid(p.proowner) = 'postgres' and p.prosecdef
                   and p.proconfig = array['search_path=public']) then
    raise exception '365 återställning: 249:s zeus_byggorder_inlamnad(uuid,numeric) är inte som före 365';
  end if;
end $efter365r$;
