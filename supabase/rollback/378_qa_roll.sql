-- Återställning av 378 (QA-rollen). Körs med psql -1, före en återställning av 376 eller 375.
-- Ger exakt före-lägets schema: agent_tasks_projekt_typ_check utan qa (081/097:s form), och 378:s tabell
-- zeus_rollmandat, fem triggrar och sju funktioner tas bort. 378 ersatte ingen funktion, så inget återskapas.
-- Bevis: tests/db/qa_roll_378.sh jämför schemaavtrycket före 378 och efter återställningen.
--   zeus_rollmandat_guard()                 9ce113013a0fcf9d7064fbc89799c2c6 -> finns inte
--   zeus_rollmandat_tillater(text,text)     38fa66ba235d9b9d14e3ba26805a7825 -> finns inte
--   zeus_uppdrag_qa_guard()                 a9bb165d1293219691eb2102690e5625 -> finns inte
--   zeus_qa_bedom(uuid)                     609f3f12f97b8683573ad1e298af9eae -> finns inte
--   zeus_qa_efter_kvitto()                  031f647693ed354f0aafe516ab14ce98 -> finns inte
--   zeus_qa_prova(uuid)                     318bc6ed0232200360493679d2acee68 -> finns inte
--   zeus_selftest_qa_378()                  cea8dcf1f541139c4fe79a36a5c39de3 -> finns inte
-- Data: QA-uppdragen (agent_tasks med projekt_typ qa) tas bort, eftersom kön utan typen qa inte kan bära dem; deras
-- utfall går att läsa ut med SELECT före återställningen och står kvar ordagrant i roll-loggen (zeus_rollhandelse,
-- 375), som aldrig ändras. Mandaten i zeus_rollmandat försvinner med tabellen.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kalla378r$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_rollmandat_guard()', '9ce113013a0fcf9d7064fbc89799c2c6'),
      ('public.zeus_rollmandat_tillater(text,text)', '38fa66ba235d9b9d14e3ba26805a7825'),
      ('public.zeus_uppdrag_qa_guard()', 'a9bb165d1293219691eb2102690e5625'),
      ('public.zeus_qa_bedom(uuid)', '609f3f12f97b8683573ad1e298af9eae'),
      ('public.zeus_qa_efter_kvitto()', '031f647693ed354f0aafe516ab14ce98'),
      ('public.zeus_qa_prova(uuid)', '318bc6ed0232200360493679d2acee68'),
      ('public.zeus_selftest_qa_378()', 'cea8dcf1f541139c4fe79a36a5c39de3')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.efter then
      raise exception 'zeus_spärr: återställning 378: okänd källa för % (md5 %). Ingenting ändrat.', r.fn,
        md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
  if to_regclass('public.zeus_rollmandat') is not null
     and exists (select 1 from pg_depend d join pg_rewrite w on w.oid = d.objid
                  where d.refobjid = to_regclass('public.zeus_rollmandat') and d.classid = 'pg_rewrite'::regclass
                    and w.ev_class <> to_regclass('public.zeus_rollmandat')) then
    raise exception 'zeus_spärr: återställning 378: en vy läser zeus_rollmandat. Ingenting ändrat.';
  end if;
end $kalla378r$;

-- ================================================================ bort
drop trigger if exists zeus_uppdrag_qa_guard on public.agent_tasks;
drop trigger if exists zeus_uppdrag_qa_guard_andra on public.agent_tasks;
do $bort378$
begin
  if to_regclass('public.zeus_projekt_leveranskvitton') is not null then
    drop trigger if exists zeus_qa_efter_kvitto on public.zeus_projekt_leveranskvitton;
  end if;
end $bort378$;
delete from public.agent_tasks where projekt_typ = 'qa';
alter table public.agent_tasks drop constraint if exists agent_tasks_projekt_typ_check;
alter table public.agent_tasks add constraint agent_tasks_projekt_typ_check
  check (projekt_typ is null or projekt_typ in ('bygg', 'marknad', 'komponent'));
drop function if exists public.zeus_selftest_qa_378();
drop function if exists public.zeus_qa_prova(uuid);
drop function if exists public.zeus_qa_efter_kvitto();
drop function if exists public.zeus_qa_bedom(uuid);
drop function if exists public.zeus_uppdrag_qa_guard();
drop function if exists public.zeus_rollmandat_tillater(text, text);
drop table if exists public.zeus_rollmandat;
drop function if exists public.zeus_rollmandat_guard();
