-- Återställning av 423 (supportens bugg till verifierad rättning). Körs med psql -1.
-- Ger exakt före-lägets schema: cron-jobbet zeus-support-rattning-svep, triggrarna (zeus_support_arende, zeus_qa_prov),
-- tabellen zeus_support_rattning_423 (med policy och spärr) och 423:s funktioner tas bort. Bevis:
-- tests/db/support_rattning_423.sh jämför schemat (pg_dump --schema-only) före 423 och efter återställningen.
-- Stopp: finns rättningsrader raderar återställningen dem inte (radering kräver ägarens SQL-villkor); den stoppar i stället.
-- Planeringsuppdragen, händelserna, supportärendena och buggärendena står kvar.

do $kontroll423r$
declare
  v_finns boolean := false;
begin
  if to_regclass('public.zeus_support_rattning_423') is not null then
    execute 'select exists (select 1 from public.zeus_support_rattning_423)' into v_finns;
  end if;
  if v_finns then
    raise exception 'zeus_spärr: återställning 423: zeus_support_rattning_423 har rader; de raderas bara med ägarens SQL-villkor. Ingenting ändrat.';
  end if;
end $kontroll423r$;

do $cron423r$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-support-rattning-svep') then
      perform cron.unschedule('zeus-support-rattning-svep');
    end if;
  end if;
end $cron423r$;

drop trigger if exists zeus_support_rattning_ur_support_423 on public.zeus_support_arende;
drop trigger if exists zeus_support_rattning_ur_qa_423 on public.zeus_qa_prov;
drop function if exists public.zeus_selftest_support_rattning_423();
drop function if exists public.zeus_support_rattning_svep_423();
drop function if exists public.zeus_support_rattning_ur_qa_423();
drop function if exists public.zeus_support_rattning_ur_support_423();
drop function if exists public.zeus_support_rattning_verifiera_423(uuid);
drop function if exists public.zeus_support_rattning_planera_423(uuid);
drop table if exists public.zeus_support_rattning_423;
drop function if exists public.zeus_support_rattning_satt_423(uuid, uuid, jsonb);
drop function if exists public.zeus_support_rattning_ref_423(uuid);
drop function if exists public.zeus_support_rattning_guard_423();
