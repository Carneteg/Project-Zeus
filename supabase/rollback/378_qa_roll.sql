-- Återställning av 378 (QA-rollen). Körs med psql -1, före en återställning av 377, 376 eller 375 (377:s återställning
-- stoppar så länge QA:s rad står i zeus_rollmandat).
-- Ger exakt före-lägets schema: agent_tasks_projekt_typ_check utan qa (081/097:s form), och 378:s tre triggrar och fem
-- funktioner tas bort. 378 ersatte ingen funktion, så inget återskapas. I 377:s zeus_rollmandat tas bara QA:s rad
-- ('qa', 'bedom_leverans') bort; tabellen, spärren och projektledarens rader är 377:s och står kvar.
-- Bevis: tests/db/qa_roll_378.sh jämför schemaavtrycket före 378 och efter återställningen.
--   zeus_uppdrag_qa_guard()                 a9bb165d1293219691eb2102690e5625 -> finns inte
--   zeus_qa_bedom(uuid)                     609f3f12f97b8683573ad1e298af9eae -> finns inte
--   zeus_qa_efter_kvitto()                  031f647693ed354f0aafe516ab14ce98 -> finns inte
--   zeus_qa_prova(uuid)                     318bc6ed0232200360493679d2acee68 -> finns inte
--   zeus_selftest_qa_378()                  56136ed36a672f2890a9e7abc849dfb9 -> finns inte
-- Data: QA-uppdragen (agent_tasks med projekt_typ qa) tas bort, eftersom kön utan typen qa inte kan bära dem; deras
-- utfall går att läsa ut med SELECT före återställningen och står kvar ordagrant i roll-loggen (zeus_rollhandelse,
-- 375), som aldrig ändras.

-- ================================================================ kontroll överst (inget ändras vid ett stopp)
do $kalla378r$
declare
  r record;
begin
  for r in select * from (values
      ('public.zeus_uppdrag_qa_guard()', 'a9bb165d1293219691eb2102690e5625'),
      ('public.zeus_qa_bedom(uuid)', '609f3f12f97b8683573ad1e298af9eae'),
      ('public.zeus_qa_efter_kvitto()', '031f647693ed354f0aafe516ab14ce98'),
      ('public.zeus_qa_prova(uuid)', '318bc6ed0232200360493679d2acee68'),
      ('public.zeus_selftest_qa_378()', '56136ed36a672f2890a9e7abc849dfb9')) x(fn, efter) loop
    if to_regprocedure(r.fn) is not null and md5(pg_get_functiondef(to_regprocedure(r.fn))) <> r.efter then
      raise exception 'zeus_spärr: återställning 378: okänd källa för % (md5 %). Ingenting ändrat.', r.fn,
        md5(pg_get_functiondef(to_regprocedure(r.fn)));
    end if;
  end loop;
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
do $mandat378r$
begin
  if to_regclass('public.zeus_rollmandat') is not null then
    perform set_config('zeus.rollmandat_fn', '1', true);
    delete from public.zeus_rollmandat where roll = 'qa' and handling = 'bedom_leverans';
    perform set_config('zeus.rollmandat_fn', '', true);
  end if;
end $mandat378r$;
