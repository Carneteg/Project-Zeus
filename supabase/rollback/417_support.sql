-- Återställning av 417 (supporten). Körs med psql -1.
-- Ger exakt före-lägets schema: cron-jobbet zeus-support-svep, triggrarna (agent_tasks, zeus_radslag, zeus_agarbeslut, zeus_arende), tabellen
-- zeus_support_arende (med index, policy och spärr) och 417:s funktioner tas bort, liksom raden support i
-- zeus_agarko_klass och inställningen support.pa. Rollvillkoret på zeus_rollhandelse.roll får tillbaka 375:s lista. Bevis: tests/db/support_417.sh
-- jämför schemat (pg_dump --schema-only) före 417 och efter återställningen.
-- Stopp: finns rader i roll-loggen för supportagent eller supportchef kan villkoret inte återställas utan att radera
-- dem. Återställningen raderar inga sådana rader (radering kräver ägarens SQL-villkor); den stoppar i stället.
-- Data: supportärendena försvinner med tabellen (läs ut dem med SELECT före återställningen om de ska sparas).
-- Uppdragen, händelserna, ärendena (kalla support), rådslagen och ägarkorten (bunt support:<id>) står kvar.

do $kontroll417r$
begin
  if exists (select 1 from public.zeus_rollhandelse where roll in ('supportagent', 'supportchef')) then
    raise exception 'zeus_spärr: återställning 417: roll-loggen har rader för supportagent eller supportchef; de raderas bara med ägarens SQL-villkor. Ingenting ändrat.';
  end if;
end $kontroll417r$;

do $cron417r$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-support-svep') then
      perform cron.unschedule('zeus-support-svep');
    end if;
  end if;
end $cron417r$;

drop trigger if exists zeus_support_ur_uppdrag_417 on public.agent_tasks;
drop trigger if exists zeus_support_ur_radslag_417 on public.zeus_radslag;
drop trigger if exists zeus_support_ur_kort_417 on public.zeus_agarbeslut;
drop trigger if exists zeus_support_ur_arende_417 on public.zeus_arende;
drop table if exists public.zeus_support_arende;
drop function if exists public.zeus_selftest_support_417();
drop function if exists public.zeus_support_svep_417();
drop function if exists public.zeus_support_ur_arende_417();
drop function if exists public.zeus_support_ur_kort_417();
drop function if exists public.zeus_support_ur_radslag_417();
drop function if exists public.zeus_support_till_projektvd_417(uuid, text);
drop function if exists public.zeus_support_avsluta_417(uuid, text, text);
drop function if exists public.zeus_support_ur_uppdrag_417();
drop function if exists public.zeus_support_agarkort_417(uuid);
drop function if exists public.zeus_support_chef_vack_417(uuid);
drop function if exists public.zeus_support_radslag_417(uuid);
drop function if exists public.zeus_support_ta_emot(uuid, text, text, boolean);
drop function if exists public.zeus_support_agent_vack_417(uuid);
drop function if exists public.zeus_support_satt_417(uuid, jsonb);
drop function if exists public.zeus_support_svar_ok_417(text);
drop function if exists public.zeus_support_rollpaket_417(text);
drop function if exists public.zeus_support_guard_417();

alter table public.zeus_rollhandelse drop constraint zeus_rollhandelse_roll_check;
alter table public.zeus_rollhandelse add constraint zeus_rollhandelse_roll_check
  check (roll in ('pm', 'em', 'utvecklare', 'qa', 'granskare', 'drift', 'ekonomi'));

delete from public.zeus_agarko_klass where bunt_prefix = 'support';
delete from public.zeus_installningar where nyckel = 'support.pa';
