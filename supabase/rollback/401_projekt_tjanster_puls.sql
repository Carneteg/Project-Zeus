-- Återställ 398: cron-jobbet, triggern på zeus_agarbeslut, tjänsteregistret och 398:s funktioner bort. 398 ersatte
-- ingen befintlig funktion, så inget återställs till en tidigare källa. Kan köras igen.
-- Ärenden (kalla projektpuls), ägarfrågor (bunt projektpuls:*), händelser och avstämningar som redan gjorts bevaras som
-- historik. OBS: tjänsteregistrets rader (vilka nycklar som är kopplade till vilka projekt) försvinner med tabellen;
-- hemligheterna själva ligger kvar i Vault och zeus_secrets. Miljövariabler som redan satts i projektens Vercel-projekt
-- tas inte bort (de tas bort i Vercel om det behövs).
do $cron398$
begin
  if to_regclass('cron.job') is not null then
    if exists (select 1 from cron.job where jobname = 'zeus-projektpuls') then
      perform cron.unschedule('zeus-projektpuls');
    end if;
  end if;
end $cron398$;

drop trigger if exists zeus_projektpuls_svar_398 on public.zeus_agarbeslut;
drop function if exists public.zeus_selftest_projektpuls_398();
drop function if exists public.zeus_projektpuls_svar_398();
drop function if exists public.zeus_projektpuls_398();
drop function if exists public.zeus_projektpuls_livstecken_398(uuid, interval);
drop function if exists public.zeus_projektpuls_projekt_398(uuid, uuid, text);
drop function if exists public.zeus_avstamning_agare_398(uuid, numeric);
drop function if exists public.zeus_projekt_tjanst_resultat_398(uuid, uuid, bigint, jsonb);
drop function if exists public.zeus_projekt_tjanst_varde_398(uuid, uuid, bigint);
drop function if exists public.zeus_projekt_tjanst_nyckel_398(uuid, uuid, bigint);
drop function if exists public.zeus_projekt_tjanst_lease_398(uuid, uuid, bigint);
drop function if exists public.zeus_projekt_tjanst_ta_398(bigint);
drop function if exists public.zeus_projekt_tjanst_koppla_398(uuid, uuid);
drop function if exists public.zeus_projekt_tjanst_fraga_398(uuid);
drop function if exists public.zeus_projekt_tjanst_begar_398(uuid, text, text, text);
drop function if exists public.zeus_projekt_tjanst_krav_398(uuid);
drop function if exists public.zeus_projekt_tjanst_lagg_398(uuid, text, text, text, text);
drop table if exists public.zeus_projekt_tjanst;
drop function if exists public.zeus_projekt_tjanst_text_398(text);
drop function if exists public.zeus_projekt_tjanst_env_398(text, text);
drop function if exists public.zeus_projekt_tjanst_kostnad_398(text);
drop function if exists public.zeus_projekt_tjanst_guard_398();
