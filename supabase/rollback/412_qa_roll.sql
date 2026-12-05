-- Återställning av 412 (QA-rollen och rollernas väg till Växeln). Körs med psql -1.
-- Ger exakt före-lägets schema: cron-jobbet zeus-roller-svep, triggrarna zeus_qa_ur_uppdrag_412 på agent_tasks och
-- zeus_qa_ur_kvitto_412 på zeus_projekt_leveranskvitton, tabellen zeus_qa_prov (med index, policy och spärr) och 412:s
-- funktioner tas bort, liksom QA:s rad i zeus_rollmandat och inställningarna roller.kr_per_dygn och qa.automatisk.
-- 412 ersatte ingen funktion och ändrade inga rättigheter på befintliga objekt, så inget återskapas. Bevis:
-- tests/db/qa_412.sh jämför schemat (pg_dump --schema-only) före 412 och efter återställningen.
-- Återställ 413 och 414 först om de är installerade: de använder rollernas väg (zeus_roll_vack_412).
-- Data: proven i zeus_qa_prov försvinner med tabellen (läs ut dem med SELECT före återställningen om de ska sparas).
-- QA-uppdragen i agent_tasks, deras händelser i agent_events (roll_vackt, roll_vantar, qa_prov, qa_fel, qa_ur_kvitto),
-- raderna i roll-loggen och ärendena (kalla qa) står kvar; ett QA-uppdrag som blir klart efter återställningen ger inget prov.

do $kontroll412r$
begin
  if to_regprocedure('public.zeus_radslag_starta(uuid,text,jsonb,jsonb,text,text,text)') is not null
     or to_regclass('public.zeus_support_arende') is not null then
    raise exception 'zeus_spärr: återställning 412: 413 eller 414 är installerad och använder rollernas väg. Återställ dem först. Ingenting ändrat.';
  end if;
end $kontroll412r$;

do $cron412r$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-roller-svep') then
      perform cron.unschedule('zeus-roller-svep');
    end if;
  end if;
end $cron412r$;

drop trigger if exists zeus_qa_ur_uppdrag_412 on public.agent_tasks;
drop trigger if exists zeus_qa_ur_kvitto_412 on public.zeus_projekt_leveranskvitton;
drop table if exists public.zeus_qa_prov;
drop function if exists public.zeus_selftest_qa_412();
drop function if exists public.zeus_roller_svep_412();
drop function if exists public.zeus_qa_ur_kvitto_412();
drop function if exists public.zeus_qa_ur_uppdrag_412();
drop function if exists public.zeus_qa_kontroll_412(jsonb, jsonb);
drop function if exists public.zeus_qa_vack_412(uuid, text);
drop function if exists public.zeus_qa_rollpaket_412();
drop function if exists public.zeus_qa_underlag_412(uuid);
drop function if exists public.zeus_qa_prov_guard_412();
drop function if exists public.zeus_roll_svar_412(uuid);
drop function if exists public.zeus_roll_vack_412(uuid, text, text, text[], text, jsonb, text);
drop function if exists public.zeus_roll_kvar(uuid);

do $mandat412r$
begin
  perform set_config('zeus.rollmandat_fn', '1', true);
  delete from public.zeus_rollmandat where roll = 'qa' and handling = 'bedom_leverans';
  perform set_config('zeus.rollmandat_fn', '', true);
end $mandat412r$;

delete from public.zeus_installningar where nyckel in ('roller.kr_per_dygn', 'qa.automatisk');
