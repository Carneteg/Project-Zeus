-- Återställning av 416 (rådslaget). Körs med psql -1.
-- Ger exakt före-lägets schema: triggrarna zeus_radslag_ur_uppdrag_416 på agent_tasks och zeus_radslag_ur_kort_416 på
-- zeus_agarbeslut, tabellen zeus_radslag (med index, policy och spärr) och 416:s funktioner tas bort, liksom raden
-- radslag i zeus_agarko_klass och inställningen radslag.pa. 416 ersatte ingen funktion och ändrade inga rättigheter på
-- befintliga objekt, så inget återskapas. Bevis: tests/db/radslag_416.sh jämför schemat (pg_dump --schema-only) före 416
-- och efter återställningen.
-- Återställ 417 först om den är installerad: supporten använder rådslaget.
-- Data: rådslagen i zeus_radslag försvinner med tabellen (läs ut dem med SELECT före återställningen om de ska sparas).
-- Uppdragen i agent_tasks, händelserna i agent_events (radslag_startat, radslag_vantar, radslag_avgjort, radslag_fel,
-- roll_vackt), ärendena (kalla radslag) och ägarkorten (bunt radslag:<id>) står kvar. Ett öppet kort med bunt radslag:
-- saknar klass efter återställningen; 404:s svep lägger då ett ärende om prefixet. Svara eller sätt kortet inaktuellt
-- före återställningen.

do $kontroll416r$
begin
  if to_regclass('public.zeus_support_arende') is not null then
    raise exception 'zeus_spärr: återställning 416: 417 är installerad och använder rådslaget. Återställ den först. Ingenting ändrat.';
  end if;
end $kontroll416r$;

drop trigger if exists zeus_radslag_ur_uppdrag_416 on public.agent_tasks;
drop trigger if exists zeus_radslag_ur_kort_416 on public.zeus_agarbeslut;
drop table if exists public.zeus_radslag;
drop function if exists public.zeus_selftest_radslag_416();
drop function if exists public.zeus_radslag_ur_kort_416();
drop function if exists public.zeus_radslag_ur_uppdrag_416();
drop function if exists public.zeus_radslag_avgor_416(uuid);
drop function if exists public.zeus_radslag_kontroll_416(jsonb, jsonb);
drop function if exists public.zeus_radslag_starta(uuid, text, jsonb, jsonb, text, text, text);
drop function if exists public.zeus_radslag_rollpaket_416();
drop function if exists public.zeus_radslag_familjer_416();
drop function if exists public.zeus_radslag_guard_416();

delete from public.zeus_agarko_klass where bunt_prefix = 'radslag';
delete from public.zeus_installningar where nyckel = 'radslag.pa';
