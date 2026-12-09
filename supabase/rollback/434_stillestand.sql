-- Återställ 434: svepet, diagnosen, episoderna, veckovyn och inställningarna bort.
-- Stoppar om episoder finns (de är driftdata; att ta bort dem kräver Tobias ja som radering av data). Info-ärendena
-- som svepet har lagt (kalla stillestand) står kvar som de är; nasta_at i 390:s rader rörs inte. Kan köras igen.
do $ater434$
declare
  v_finns boolean := false;
begin
  if to_regclass('public.zeus_stillestand') is not null then
    execute 'select exists (select 1 from public.zeus_stillestand)' into v_finns;
  end if;
  if v_finns then
    raise exception 'återställning 434: zeus_stillestand har episoder. Radering av data kräver Tobias ja; ingenting ändrat.';
  end if;
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-stillestand-434') then
      perform cron.unschedule('zeus-stillestand-434');
    end if;
  end if;
end $ater434$;
drop function if exists public.zeus_selftest_stillestand_434();
drop function if exists public.zeus_stillestand_svep_434(timestamptz);
drop view if exists public.zeus_stillestand_vecka;
drop table if exists public.zeus_stillestand;
drop function if exists public.zeus_stillestand_vakt_434();
drop function if exists public.zeus_stillestand_diagnos_434(uuid, timestamptz);
drop function if exists public.zeus_byggko_varfor_434(uuid);
delete from public.zeus_installningar where nyckel in ('stillestand.aktiv', 'stillestand.minuter');
