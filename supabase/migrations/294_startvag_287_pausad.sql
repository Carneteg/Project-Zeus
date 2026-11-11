-- 294: startvägen för kvittona (287) pausas och dess orörda startkort tas bort.
--
-- Ägarbeslut Tobias 2026-11-11 ("ok, då följer vi din rekommendation"), efter slutkvittot
-- docs/reviews/SLUTKVITTO-287-555-556-2026-11-11.md. Två fel i 287 är prövade:
--   1. Startvägen kan väcka eller lägga ett kort samtidigt som en reservation går igenom. 273:s claim ställer då
--      kortet i reconcile, och leverantörens alla modeller stängs i arbetsytan.
--   2. Ett väckt kort stänger vägen för vanliga anrop tills molnets kontrollprov har gått igenom. Med molnet av
--      (exekverare.molnet) tas inget prov, och korten står kvar.
--
-- Den här migrationen
--   * pausar cronjobbet zeus-kvitto-startvag-287 (det tas inte bort; 287:s funktioner ligger kvar),
--   * tar bort de startkort som 287 har lagt och som ingenting har rört: status ready_to_probe, version 1, 287:s
--     antagandetext, inget anrop, inget lyckat prov, inget försök, och ingen rad i provtabellen eller i
--     åtgärdsbegärandena. Vägen är därefter ospårad igen, som före 287, och öppen för allt utom bygge.
-- Kort som 287 har väckt från ett äldre kort (version över 1), och kort som ett prov eller en människa har rört,
-- lämnas orörda och räknas upp i ett meddelande: de sköts i Kommandobryggan.
--
-- Inga spärrar, tak, behörigheter eller larm ändras. 273, 279 och 287:s funktioner är oförändrade.
-- Jobbet slås på igen först när 287 är rättad och molnet är på (ägarbeslut).
--
-- Återställning: select cron.alter_job((select jobid from cron.job where jobname = 'zeus-kvitto-startvag-287'),
-- active := true); korten läggs då på nytt av 287 vid nästa körning. drop function zeus_selftest_startvag_paus_294().

do $ordning294$ begin
  if to_regprocedure('zeus_kvitto_startvag_287(text,timestamptz)') is null or to_regclass('zeus_modellanslutningar') is null then
    raise exception '294 kräver 287';
  end if;
end $ordning294$;

-- Jobbet pausas. I en databas utan pg_cron (testkedjan) finns varken tabellen eller funktionen, och steget hoppas över.
do $cron294$
declare j bigint;
begin
  if to_regclass('cron.job') is null or to_regprocedure('cron.alter_job(bigint,text,text,text,text,boolean)') is null then
    raise notice '294: ingen pg_cron i den här databasen; inget jobb att pausa';
    return;
  end if;
  for j in execute $q$select jobid from cron.job where jobname = 'zeus-kvitto-startvag-287'$q$ loop
    perform cron.alter_job(job_id := j, active := false);
  end loop;
end $cron294$;

-- De orörda startkorten tas bort. Villkoren står också i självtestet nedan.
do $kort294$
declare
  n int;
  kvar text;
begin
  delete from zeus_modellanslutningar c
   where c.access_path = 'vaxel' and c.status = 'ready_to_probe' and c.version = 1
     and c.assumption like 'Startprov (287):%'
     and c.last_anrop_id is null and c.last_success_at is null and c.temporary_attempts = 0
     and not exists (select 1 from zeus_modellanslutning_prov p where p.connection_id = c.id)
     and not exists (select 1 from zeus_modellanslutning_begaran b where b.connection_id = c.id);
  get diagnostics n = row_count;
  select string_agg(c.provider || '/' || c.model || ' (' || c.status || ')', ', ' order by c.provider, c.model) into kvar
    from zeus_modellanslutningar c where c.assumption like 'Startprov (287):%';
  raise notice '294: % orörda startkort borttagna; kvar med 287:s antagande: %', n, coalesce(kvar, 'inga');
end $kort294$;

-- ================================================================ självtest
-- Läser bara. Tre delar.
create or replace function zeus_selftest_startvag_paus_294()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  n int;
  aktiv boolean;
begin
  test := '1. inget orört startkort från 287 står kvar som ready_to_probe';
  select count(*) into n from zeus_modellanslutningar c
   where c.access_path = 'vaxel' and c.status = 'ready_to_probe' and c.version = 1
     and c.assumption like 'Startprov (287):%'
     and c.last_anrop_id is null and c.last_success_at is null and c.temporary_attempts = 0
     and not exists (select 1 from zeus_modellanslutning_prov p where p.connection_id = c.id)
     and not exists (select 1 from zeus_modellanslutning_begaran b where b.connection_id = c.id);
  ok := n = 0; detalj := n || ' kort'; return next;

  test := '2. cronjobbet zeus-kvitto-startvag-287 är pausat';
  if to_regclass('cron.job') is null then
    ok := true; detalj := 'ingen pg_cron i den här databasen';
  else
    execute $q$select bool_or(active) from cron.job where jobname = 'zeus-kvitto-startvag-287'$q$ into aktiv;
    ok := aktiv is not true;
    detalj := case when aktiv is null then 'jobbet finns inte' when aktiv then 'jobbet är aktivt' else 'pausat' end;
  end if;
  return next;

  test := '3. 287:s funktioner ligger kvar (pausen är ingen återställning)';
  ok := to_regprocedure('zeus_kvitto_startvag_287(text,timestamptz)') is not null
        and to_regprocedure('zeus_kvitto_startvag_kandidater_287(text,timestamptz)') is not null;
  detalj := case when ok then 'finns' else 'saknas' end; return next;
end $$;
revoke all on function zeus_selftest_startvag_paus_294() from public, anon, authenticated, service_role;
