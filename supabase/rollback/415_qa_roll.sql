-- Återställning av 415 (QA-rollen och rollernas väg till Växeln). Körs med psql -1.
-- Ger exakt före-lägets schema: cron-jobbet zeus-roller-svep, triggrarna zeus_qa_ur_uppdrag_415 på agent_tasks och
-- zeus_qa_ur_kvitto_415 på zeus_projekt_leveranskvitton, tabellen zeus_qa_prov (med index, policy och spärr) och 415:s
-- funktioner tas bort, liksom QA:s rad i zeus_rollmandat och inställningarna roller.kr_per_dygn och qa.automatisk.
-- 415 ersatte ingen funktion och ändrade inga rättigheter på befintliga objekt, så inget återskapas. Bevis:
-- tests/db/qa_415.sh jämför schemat (pg_dump --schema-only) före 415 och efter återställningen.
-- Återställ 416 och 417 först om de är installerade: de använder rollernas väg (zeus_roll_vack_415).
-- Data: proven i zeus_qa_prov försvinner med tabellen (läs ut dem med SELECT före återställningen om de ska sparas).
-- QA-uppdragen i agent_tasks, deras händelser i agent_events (roll_vackt, roll_vantar, qa_prov, qa_fel, qa_ur_kvitto),
-- raderna i roll-loggen och ärendena (kalla qa) står kvar; ett QA-uppdrag som blir klart efter återställningen ger inget prov.

do $kontroll415r$
begin
  if to_regprocedure('public.zeus_radslag_starta(uuid,text,jsonb,jsonb,text,text,text)') is not null
     or to_regclass('public.zeus_support_arende') is not null then
    raise exception 'zeus_spärr: återställning 415: 416 eller 417 är installerad och använder rollernas väg. Återställ dem först. Ingenting ändrat.';
  end if;
end $kontroll415r$;

do $cron415r$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-roller-svep') then
      perform cron.unschedule('zeus-roller-svep');
    end if;
  end if;
end $cron415r$;

drop trigger if exists zeus_qa_ur_uppdrag_415 on public.agent_tasks;
drop trigger if exists zeus_qa_ur_kvitto_415 on public.zeus_projekt_leveranskvitton;
drop table if exists public.zeus_qa_prov;
drop function if exists public.zeus_selftest_qa_415();
drop function if exists public.zeus_roller_svep_415();
drop function if exists public.zeus_qa_ur_kvitto_415();
drop function if exists public.zeus_qa_ur_uppdrag_415();
drop function if exists public.zeus_qa_kontroll_415(jsonb, jsonb);
drop function if exists public.zeus_qa_vack_415(uuid, text);
drop function if exists public.zeus_qa_rollpaket_415();
drop function if exists public.zeus_qa_underlag_415(uuid);
drop function if exists public.zeus_qa_prov_guard_415();
drop function if exists public.zeus_roll_svar_415(uuid);
drop function if exists public.zeus_roll_vack_415(uuid, text, text, text[], text, jsonb, text);
drop function if exists public.zeus_roll_kvar(uuid);

do $mandat415r$
begin
  perform set_config('zeus.rollmandat_fn', '1', true);
  delete from public.zeus_rollmandat where roll = 'qa' and handling = 'bedom_leverans';
  perform set_config('zeus.rollmandat_fn', '', true);
end $mandat415r$;

delete from public.zeus_installningar where nyckel in ('roller.kr_per_dygn', 'qa.automatisk');
