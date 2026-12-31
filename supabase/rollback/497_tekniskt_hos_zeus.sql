-- 497: de ändrade källorna tillbaka till före 497; de nya funktionerna, triggrarna och källtabellen bort.
-- Stoppar om en senare migration har ändrat någon av källorna. Kör i en transaktion.
-- Ärenden som 497 har flyttat ligger kvar hos sin tekniska mottagare: varje flytt står i agent_events
-- (tekniskt_arende_497, fran och till). Inga rader raderas.
do $ater497$
declare r record;
begin
  if to_regclass('public.zeus_kalla_497') is null then
    return;
  end if;
  for r in select * from public.zeus_kalla_497 loop
    if md5(pg_get_functiondef(('public.' || r.fn)::regprocedure)) <> r.efter then
      raise exception '497: senare ändring i %, återställ den först', r.fn;
    end if;
    execute r.fore;
  end loop;
end $ater497$;
drop trigger if exists zeus_agarbeslut_t_kort_497 on public.zeus_agarbeslut;
drop trigger if exists zeus_utredning_svar_497 on public.zeus_agarbeslut;
drop trigger if exists zeus_svar_ej_verkstallt_497 on public.zeus_agarbeslut;
drop function if exists public.zeus_selftest_tekniskt_hos_zeus_497();
drop function if exists public.zeus_agarkort_kontroll_497();
drop function if exists public.zeus_utredning_svar_497();
drop function if exists public.zeus_svar_ej_verkstallt_497();
drop function if exists public.zeus_kort_arende_497(text);
drop function if exists public.zeus_svar_signatur_497(uuid,text,text);
drop function if exists public.zeus_nasta_steg_hinder_497(uuid);
drop function if exists public.zeus_overlamning_tid_497(uuid);
drop function if exists public.zeus_agarens_merge_497(uuid);
drop function if exists public.zeus_teknisk_mottagare_497(uuid,text,text,text);
drop function if exists public.zeus_teknisk_kalla_497(text);
drop function if exists public.zeus_agarens_skal_497(zeus_arende);
drop function if exists public.zeus_styrarende_497(zeus_arende);
drop table if exists public.zeus_kalla_497;
