-- Återställning av 376 (leveranskvittot). Körs med psql -1.
-- Ger exakt före-läget för schemat: tabellen zeus_projekt_leveranskvitton med index, policy, spärr och trigger, och
-- 376:s sex funktioner tas bort. 376 ersatte ingen funktion och ändrade inga rättigheter på befintliga objekt, så
-- inget återskapas. Bevis: tests/db/leveranskvitto_376.sh jämför schemaavtrycket (pg_dump --schema-only) före 376 och
-- efter återställningen.
--   zeus_projekt_leveranskvitto_guard()                                     d332dcd4650a3ccda69c5dcf3fef54aa -> finns inte
--   zeus_projekt_leveranskvitto_bedom(uuid)                                 67c4b9a1dc643770166fa086c156b749 -> finns inte
--   zeus_projekt_publicerad_moln(uuid,text,text,text,text)                  fb9899932d24ee800978ff7ce3fba0cc -> finns inte
--   zeus_projekt_webblasarprov_moln(uuid,text,boolean,integer,text[])       71b8b270758d40e768aac9b5cefed94c -> finns inte
--   zeus_projekt_leveranskvitto_prova(uuid)                                 e156f0cf78c86470a76aabc2124f1826 -> finns inte
--   zeus_selftest_leveranskvitto_376()                                      30548708dff6b2e849cb5f2ce435f8b2 -> finns inte
-- Data: kvittona i zeus_projekt_leveranskvitton försvinner med tabellen (de är bevis, inte driftläge; läs ut dem med
-- SELECT före återställningen om de ska sparas). Det som 376:s funktioner har skrivit i andra tabeller står kvar och
-- ändras inte tillbaka: en adress i zeus_projektbyggen.url (med publicerad_at) som zeus_projekt_publicerad_moln har
-- registrerat, och de besöksrader i zeus_projekt_besok som webbläsarprovet gav (utm_source zeus-leveranskvitto).
-- Molnet med 376:s cloud/projektpr.py anropar de borttagna funktionerna; deras fel loggas och stoppar ingen order,
-- men inget kvitto och ingen adress registreras förrän molnet också återställs.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kalla376r$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_projekt_leveranskvitto_guard()', 'd332dcd4650a3ccda69c5dcf3fef54aa'),
      ('public.zeus_projekt_leveranskvitto_bedom(uuid)', '67c4b9a1dc643770166fa086c156b749'),
      ('public.zeus_projekt_publicerad_moln(uuid,text,text,text,text)', 'fb9899932d24ee800978ff7ce3fba0cc'),
      ('public.zeus_projekt_webblasarprov_moln(uuid,text,boolean,integer,text[])', '71b8b270758d40e768aac9b5cefed94c'),
      ('public.zeus_projekt_leveranskvitto_prova(uuid)', 'e156f0cf78c86470a76aabc2124f1826'),
      ('public.zeus_selftest_leveranskvitto_376()', '30548708dff6b2e849cb5f2ce435f8b2')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.efter then
      raise exception 'zeus_spärr: återställning 376: okänd källa för % (md5 %). Ingenting ändrat.', r.fn,
        md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
  if to_regclass('public.zeus_projekt_leveranskvitton') is not null
     and exists (select 1 from pg_depend d join pg_rewrite w on w.oid = d.objid
                  where d.refobjid = to_regclass('public.zeus_projekt_leveranskvitton') and d.classid = 'pg_rewrite'::regclass
                    and w.ev_class <> to_regclass('public.zeus_projekt_leveranskvitton')) then
    raise exception 'zeus_spärr: återställning 376: en vy läser zeus_projekt_leveranskvitton. Ingenting ändrat.';
  end if;
end $kalla376r$;

-- ================================================================ bort
drop function if exists public.zeus_selftest_leveranskvitto_376();
drop function if exists public.zeus_projekt_leveranskvitto_prova(uuid);
drop function if exists public.zeus_projekt_webblasarprov_moln(uuid, text, boolean, integer, text[]);
drop function if exists public.zeus_projekt_publicerad_moln(uuid, text, text, text, text);
drop function if exists public.zeus_projekt_leveranskvitto_bedom(uuid);
drop table if exists public.zeus_projekt_leveranskvitton;
drop function if exists public.zeus_projekt_leveranskvitto_guard();
