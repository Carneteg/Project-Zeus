-- 297: självtestet för 294 följer med 295.
--
-- 294 pausade cronjobbet zeus-kvitto-startvag-287, och dess självtest kräver i del 2 att jobbet är pausat. 295 slog
-- på jobbet igen med ett molnvillkorat kommando (ägarbeslut Tobias 2026-11-11: "installera 295, slå på jobbet igen
-- och kontrollera att molnet är på"). Sedan dess ger zeus_selftest_startvag_paus_294 2/3 i drift, fast läget är det
-- avsedda. Testkedjan såg det inte, eftersom den saknar pg_cron.
--
-- Den här migrationen ersätter bara självtestet. Del 2 godtar nu ett pausat jobb, eller ett aktivt jobb som kör
-- exakt `select public.zeus_kvitto_startvag_schemalagd_295()`. Varje annat aktivt kommando är rött: ett direkt anrop
-- till zeus_kvitto_startvag_287, en extra sats, en kommentar som bara nämner namnet, eller ett annat schema. Del 1 och 3 är oförändrade. Ingen funktion i drift, ingen spärr och inget jobb ändras.
--
-- Återställning: kör om självtestet ur 294.

do $ordning297$ begin
  if to_regprocedure('zeus_selftest_startvag_paus_294()') is null
     or to_regprocedure('zeus_kvitto_startvag_schemalagd_295(text)') is null then
    raise exception '297 kräver 294 och 295';
  end if;
end $ordning297$;

create or replace function zeus_selftest_startvag_paus_294()
returns table (test text, ok boolean, detalj text)
language plpgsql security definer set search_path = public as $$
declare
  n int;
  aktiv boolean;
  direkt boolean;
begin
  test := '1. inget orört startkort från 287 står kvar som ready_to_probe';
  select count(*) into n from zeus_modellanslutningar c
   where c.access_path = 'vaxel' and c.status = 'ready_to_probe' and c.version = 1
     and c.assumption like 'Startprov (287):%'
     and c.last_anrop_id is null and c.last_success_at is null and c.temporary_attempts = 0
     and not exists (select 1 from zeus_modellanslutning_prov p where p.connection_id = c.id)
     and not exists (select 1 from zeus_modellanslutning_begaran b where b.connection_id = c.id);
  ok := n = 0; detalj := n || ' kort'; return next;

  test := '2. cronjobbet zeus-kvitto-startvag-287 är pausat, eller kör det molnvillkorade anropet från 295';
  if to_regclass('cron.job') is null then
    ok := true; detalj := 'ingen pg_cron i den här databasen';
  else
    -- 297: 295 slog på jobbet igen med kommandot zeus_kvitto_startvag_schemalagd_295, som inte lägger något när
    -- molnet är av. Det läget är godkänt.
    -- Bara exakt det skyddade anropet godtas: en sats, schemat public, inga argument. En kommentar, en sats till
    -- eller ett annat schema räknas som ett annat kommando.
    execute $q$select bool_or(active),
                      bool_or(active and command !~* '^\s*select\s+public\.zeus_kvitto_startvag_schemalagd_295\(\s*\)\s*;?\s*$')
                 from cron.job where jobname = 'zeus-kvitto-startvag-287'$q$ into aktiv, direkt;
    ok := direkt is not true;
    detalj := case when aktiv is null then 'jobbet finns inte' when not aktiv then 'pausat'
                   when direkt then 'jobbet är aktivt med ett annat kommando än det molnvillkorade anropet' else 'aktivt med molnvillkoret från 295' end;
  end if;
  return next;

  test := '3. 287:s funktioner ligger kvar (pausen är ingen återställning)';
  ok := to_regprocedure('zeus_kvitto_startvag_287(text,timestamptz)') is not null
        and to_regprocedure('zeus_kvitto_startvag_kandidater_287(text,timestamptz)') is not null;
  detalj := case when ok then 'finns' else 'saknas' end; return next;
end $$;
revoke all on function zeus_selftest_startvag_paus_294() from public, anon, authenticated, service_role;
